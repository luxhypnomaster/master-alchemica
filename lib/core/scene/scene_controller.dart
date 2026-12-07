import '../contracts.dart';

/// Global scene owner. Pure Dart; ports never own navigation.
/// All entry points and port callbacks run on the same isolate.
final class SceneController {
  SceneController({
    required this.clock, required this.mirror, required this.presence,
    required DemoSigilStore store, required this.onChanged,
    MirrorConfig config = const MirrorConfig(),
  }) {
    _lastInteraction = clock.now();
    mirror.bind(onMirrorEvent, config, clock, store);
    presence.bind(onOpeningFinished, clock);
  }

  static const openingWatchdog = Duration(seconds: 8);
  final DemoClock clock;
  final MirrorPort mirror;
  final PresencePort presence;
  final void Function() onChanged;
  ScenePhase _phase = ScenePhase.locked;
  int _epoch = 1;
  bool _active = false, _disposed = false, _resetting = false;
  bool _mirrorReady = false, _requestDispatched = false;
  DemoViewport? _viewport;
  OpeningRequest? _opening;
  Duration? _deadline;
  CancelHandle? _watchdog;
  OpeningResolution _resolution = OpeningResolution.none;
  late Duration _lastInteraction;
  PresenceActivityMode _activity = PresenceActivityMode.idleHome;

  ScenePhase get phase => _phase;
  int get epoch => _epoch;
  bool get active => _active && !_disposed;
  bool get inputEnabled => active && !_resetting && _mirrorReady && _viewport != null &&
      (_phase == ScenePhase.locked || _phase == ScenePhase.input);
  DemoViewport? get viewport => _viewport;
  OpeningResolution get resolution => _resolution;
  bool get _live => active && !_resetting && _viewport != null;

  void setViewport(DemoViewport next) {
    if (_disposed) return;
    final previous = _viewport;
    final geometryChanged = previous == null || !previous.sameGeometry(next);
    if (!geometryChanged && previous!.textScale == next.textScale &&
        previous.reducedMotion == next.reducedMotion) return;
    _viewport = next.withRevision(geometryChanged
        ? (previous?.geometryRevision ?? 0) + 1
        : previous!.geometryRevision);
    if (previous != null && geometryChanged &&
        (_phase == ScenePhase.input || _phase == ScenePhase.opening ||
         _phase == ScenePhase.refog)) {
      _reset(RelockReason.geometryChanged);
      return;
    }
    if (active && previous == null) {
      _reset(RelockReason.sceneLost);
      return;
    }
    if (active) {
      if (!_tryPort(() => mirror.updateViewport(_viewport!))) {
        _reset(RelockReason.sceneLost);
        return;
      }
      _publish();
    }
  }

  void resume() {
    if (_disposed || _active) return;
    _active = true;
    _reset(RelockReason.sceneLost);
  }

  void suspend([RelockReason reason = RelockReason.background]) {
    if (_disposed || !_active) return;
    _active = false;
    _reset(reason);
  }

  void relock(Relock event) {
    if (_disposed) return;
    _reset(event.reason);
  }

  void noteInteraction([PresenceActivityMode? mode]) {
    if (!_live || _phase != ScenePhase.workspace) return;
    if (mode == PresenceActivityMode.hidden) return;
    _lastInteraction = clock.now();
    if (mode != null) _activity = mode;
    _publishContext();
  }

  void onMirrorEvent(MirrorEvent event) {
    if (!_live || !_mirrorReady || event.epoch != _epoch) return;
    if (event is MirrorStateChanged) {
      final next = event.phase;
      if (next == _phase) return;
      final allowed =
          (_phase == ScenePhase.locked && next == ScenePhase.input) ||
          (_phase == ScenePhase.input &&
              (next == ScenePhase.refog || next == ScenePhase.locked)) ||
          (_phase == ScenePhase.refog && next == ScenePhase.locked);
      if (!allowed) return;
      _phase = next;
      _safe(() => mirror.setInputEnabled(inputEnabled));
      _publish();
      return;
    }
    if (event is! InputAccepted || _phase != ScenePhase.input ||
        _opening != null || event.attemptId <= 0 ||
        event.mode != DemoMode.demo || event.demoProfileId.trim().isEmpty) {
      return;
    }
    final request = OpeningRequest(_epoch, event.attemptId,
        _viewport!.reducedMotion);
    // Reserve BEFORE any external call (including synchronous callback).
    _opening = request;
    _phase = ScenePhase.opening;
    _deadline = clock.now() + openingWatchdog;
    _safe(() => mirror.setInputEnabled(false));
    _publish();
    if (!_matches(request)) return;
    try {
      final timer = clock.schedule(_deadline! - clock.now(),
          () => _timeout(request));
      if (!_matches(request)) {
        _safe(timer.cancel);
        return;
      }
      _watchdog = timer;
      if (clock.now() >= _deadline!) {
        _timeout(request);
        return;
      }
      _requestDispatched = true;
      presence.requestOpening(request);
    } catch (_) {
      if (_matches(request)) {
        if (clock.now() >= _deadline!) {
          _timeout(request);
        } else {
          _finish(request, OpeningResolution.failedFallback, stop: true);
        }
      }
    }
  }

  bool _matches(OpeningRequest request) =>
      _live && _phase == ScenePhase.opening &&
      identical(_opening, request) && request.epoch == _epoch;

  void onOpeningFinished(OpeningFinished event) {
    final request = _opening;
    if (request == null || !_requestDispatched || !_matches(request) ||
        request.epoch != event.epoch || request.attemptId != event.attemptId) {
      return;
    }
    if (event.outcome == OpeningOutcome.cancelled) {
      _reset(RelockReason.cancelled);
      return;
    }
    if (clock.now() >= _deadline!) {
      _timeout(request);
      return;
    }
    switch (event.outcome) {
      case OpeningOutcome.completed:
        _finish(request, OpeningResolution.completed);
      case OpeningOutcome.unavailable:
        _finish(request, OpeningResolution.unavailableFallback, stop: true);
      case OpeningOutcome.failed:
        _finish(request, OpeningResolution.failedFallback, stop: true);
      case OpeningOutcome.cancelled:
        break;
    }
  }

  void _timeout(OpeningRequest request) {
    if (!_matches(request)) return;
    final remaining = _deadline! - clock.now();
    if (remaining > Duration.zero) {
      try {
        final timer = clock.schedule(remaining, () => _timeout(request));
        if (_matches(request)) {
          _watchdog = timer;
        } else {
          _safe(timer.cancel);
        }
      } catch (_) {
        _finish(request, OpeningResolution.failedFallback, stop: true);
      }
      return;
    }
    _finish(request, OpeningResolution.timeoutFallback, stop: true);
  }

  void _closeRequest() {
    _opening = null;
    _requestDispatched = false;
    _deadline = null;
    final timer = _watchdog;
    _watchdog = null;
    _safe(() => timer?.cancel());
  }

  void _finish(OpeningRequest request, OpeningResolution outcome,
      {bool stop = false}) {
    if (!_matches(request)) return;
    // Close callback window before stopping playback.
    _closeRequest();
    if (stop) {
      _safe(() => presence.cancelOpening(request.epoch, RelockReason.cancelled));
      if (_live && _epoch == request.epoch && _phase == ScenePhase.opening) {
        _safe(() => presence.deactivate(request.epoch));
      }
    }
    if (!_live || _epoch != request.epoch || _phase != ScenePhase.opening) {
      return;
    }
    _resolution = outcome;
    _phase = ScenePhase.workspace;
    _activity = PresenceActivityMode.idleHome;
    _lastInteraction = clock.now();
    _publish();
  }

  void _reset(RelockReason reason) {
    if (_resetting) return;
    _resetting = true;
    final previous = _epoch;
    // Invalidate BEFORE calling either port.
    _epoch++;
    _phase = ScenePhase.locked;
    _mirrorReady = false;
    _resolution = OpeningResolution.none;
    _activity = PresenceActivityMode.idleHome;
    _closeRequest();
    _safe(() => mirror.setInputEnabled(false));
    _safe(() => mirror.cancel(previous, reason));
    _safe(() => presence.cancelOpening(previous, reason));
    _safe(() => presence.deactivate(previous));
    if (active && _viewport != null) {
      _mirrorReady = _tryPort(() => mirror.updateViewport(_viewport!)) &&
          _tryPort(() => mirror.enterLocked(_epoch));
    }
    _resetting = false;
    if (!_tryPort(() => mirror.setInputEnabled(inputEnabled))) {
      _mirrorReady = false;
    }
    _publish();
  }

  void _publishContext() {
    final view = _viewport;
    if (view == null || _disposed) return;
    final revealed = active && _phase == ScenePhase.workspace &&
        _resolution == OpeningResolution.completed;
    final visible = active && (_phase == ScenePhase.opening || revealed);
    final mode = revealed ? _activity : PresenceActivityMode.hidden;
    _safe(() => presence.updateContext(PresenceContext(
        _epoch, visible ? PresenceVisibility.visible : PresenceVisibility.hidden,
        mode, view.reducedMotion, _lastInteraction, view)));
  }

  void _publish() {
    if (_disposed) return;
    _publishContext();
    onChanged();
  }

  void dispose() {
    if (_disposed) return;
    _active = false;
    _disposed = true;
    _reset(RelockReason.disposed);
    _safe(mirror.dispose);
    _safe(presence.dispose);
  }

  // Cancellation/notification failure must not undo the already locked state.
  // No keys or raw traces are logged. Port runtime failures are addressed at
  // integration; no fallback is permitted before a valid accepted pair.
  bool _tryPort(void Function() operation) {
    try {
      operation();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _safe(void Function() operation) {
    _tryPort(operation);
  }
}
