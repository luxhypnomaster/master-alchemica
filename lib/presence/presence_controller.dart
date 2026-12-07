import 'dart:math';
import 'package:flutter/foundation.dart';
import '../core/contracts.dart';
import 'clip_catalog.dart';
import 'clip_player.dart';

/// Sole PRESENCE orchestration object. CORE remains sole scene owner.
/// Timer and playback operations use the existing B0 clock/context.
final class PresenceController extends ChangeNotifier implements PresencePort {
  PresenceController({required this.catalog, required this.player, Random? random})
      : _random = random ?? Random();
  final ClipCatalog catalog;
  final ClipPlayerPort player;
  final Random _random;
  OpeningFinishedSink? _emit;
  DemoClock? _clock;
  PresenceContext? _context;
  OpeningRequest? _opening;
  CancelHandle? _timer;
  int _epoch = 0, _lastAttempt = 0, _generation = 0;
  bool _disposed = false, _revealed = false, _playingIdle = false;
  String? _still, _lastClip;
  bool _idleSynthetic = false;
  Duration? _lastLong, _nextAllowed;
  final Set<String> _quarantined = {};
  final Map<String, Duration> _clipNext = {};

  String? get stillAsset => _still;
  bool get isOpening => _opening != null;
  bool get isRevealed => _revealed;
  bool get isIdlePlaying => _playingIdle;
  bool get isSynthetic {
    final view = _context?.viewport;
    return _idleSynthetic || (view != null && (catalog.opening(view)?.synthetic ?? false));
  }

  @override
  void bind(OpeningFinishedSink emit, DemoClock clock) {
    if (_disposed || _clock != null) throw StateError('Presence already bound or disposed');
    _emit = emit;
    _clock = clock;
  }

  void _notify() { if (!_disposed) notifyListeners(); }
  void _stop() {
    _generation++;
    final timer = _timer;
    _timer = null;
    timer?.cancel();
    _playingIdle = false;
    _idleSynthetic = false;
    player.stop();
  }

  void _clearEpoch(int epoch) {
    _stop();
    _opening = null;
    _epoch = epoch;
    _lastAttempt = 0;
    _revealed = false;
    _still = null;
    _lastClip = null;
    _lastLong = null;
    _nextAllowed = null;
    _quarantined.clear();
    _clipNext.clear();
  }

  bool _visible(PresenceContext c) => c.visibility == PresenceVisibility.visible;
  bool _idle(PresenceContext c) => _revealed && _visible(c) &&
      c.activityMode == PresenceActivityMode.idleHome && !c.reducedMotion;

  @override
  void updateContext(PresenceContext context) {
    if (_disposed || context.epoch < _epoch) return;
    final previous = _context;
    if (context.epoch > _epoch) _clearEpoch(context.epoch);
    _context = context;
    final geometryChanged = previous != null &&
        previous.viewport.geometryRevision != context.viewport.geometryRevision;
    final motionChanged = previous != null &&
        previous.reducedMotion != context.reducedMotion;
    if (_opening != null) {
      // Opening is visible but activityMode is hidden by the B0 contract.
      if (!_visible(context) || geometryChanged || motionChanged) {
        cancelOpening(context.epoch, RelockReason.cancelled);
      }
      return;
    }
    if (!_visible(context)) {
      _stop();
      _revealed = false;
      _still = null;
      _notify();
      return;
    }
    if (!_revealed) return;
    if (geometryChanged) {
      _stop();
      _still = catalog.opening(context.viewport)?.forViewport(context.viewport)?.endStill;
      _notify();
    }
    final changed = previous == null ||
        previous.epoch != context.epoch || geometryChanged || motionChanged ||
        previous.visibility != context.visibility ||
        previous.activityMode != context.activityMode ||
        previous.lastInteractionMonotonic != context.lastInteractionMonotonic;
    if (!_idle(context)) {
      if (_timer != null || _playingIdle) { _stop(); _notify(); }
      return;
    }
    if (changed) {
      _stop();
      _notify();
      _schedule(const Duration(seconds: 30), const Duration(seconds: 75));
    } else if (_timer == null && !_playingIdle) {
      _schedule(const Duration(seconds: 30), const Duration(seconds: 75));
    }
  }

  @override
  void requestOpening(OpeningRequest request) {
    final c = _context;
    if (_disposed || _clock == null || c == null || request.epoch != _epoch ||
        request.epoch != c.epoch || !_visible(c) ||
        c.activityMode != PresenceActivityMode.hidden ||
        request.attemptId <= _lastAttempt || _opening != null || _revealed) return;
    _lastAttempt = request.attemptId;
    _stop();
    _opening = request;
    final token = _generation;
    final clip = catalog.opening(c.viewport);
    final variant = clip?.forViewport(c.viewport);
    if (variant == null) {
      _finishOpening(request, token, OpeningOutcome.unavailable, null);
      return;
    }
    _still = variant.startStill;
    _notify();
    // Reduced motion is a separate verified still path, never simulated video.
    if (request.reducedMotion || c.reducedMotion) {
      _reduced(request, token, variant);
    } else {
      _playOpening(request, token, variant);
    }
  }

  Future<void> _reduced(OpeningRequest request, int token, ClipVariant v) async {
    try {
      final ok = await player.verifyStill(v.endStill);
      _finishOpening(request, token,
          ok ? OpeningOutcome.completed : OpeningOutcome.unavailable,
          ok ? v.endStill : null);
    } catch (_) {
      _finishOpening(request, token, OpeningOutcome.failed, null);
    }
  }

  Future<void> _playOpening(OpeningRequest request, int token, ClipVariant v) async {
    try {
      // Required handoff frames must exist and decode before starting video.
      if (!await player.verifyStill(v.startStill) ||
          token != _generation || _disposed) {
        _finishOpening(request, token, OpeningOutcome.unavailable, null);
        return;
      }
      if (!await player.verifyStill(v.endStill) ||
          token != _generation || _disposed) {
        _finishOpening(request, token, OpeningOutcome.unavailable, null);
        return;
      }
      final result = await player.play(v);
      final outcome = switch (result) {
        PlaybackResult.completed => OpeningOutcome.completed,
        PlaybackResult.unavailable => OpeningOutcome.unavailable,
        PlaybackResult.failed => OpeningOutcome.failed,
        PlaybackResult.cancelled => OpeningOutcome.cancelled,
      };
      _finishOpening(request, token, outcome,
          outcome == OpeningOutcome.completed ? v.endStill : null);
    } catch (_) {
      _finishOpening(request, token, OpeningOutcome.failed, null);
    }
  }

  void _finishOpening(OpeningRequest r, int token, OpeningOutcome outcome, String? still) {
    if (_disposed || token != _generation || !identical(_opening, r) ||
        r.epoch != _epoch) return;
    _opening = null; // close the callback window before stopping or notifying CORE
    _stop();
    _revealed = outcome == OpeningOutcome.completed;
    _still = _revealed ? still : null;
    _notify();
    _emit?.call(OpeningFinished(r.epoch, r.attemptId, outcome));
  }

  @override
  void cancelOpening(int epoch, RelockReason reason) {
    if (_disposed || epoch != _epoch) return;
    final r = _opening;
    if (r != null) _finishOpening(r, _generation, OpeningOutcome.cancelled, null);
  }

  @override
  void deactivate(int epoch) {
    if (_disposed || epoch != _epoch) return;
    cancelOpening(epoch, RelockReason.cancelled);
    _stop();
    _revealed = false;
    _still = null;
    _notify();
  }

  Duration _randomDelay(Duration min, Duration max) => min +
      Duration(milliseconds: _random.nextInt((max - min).inMilliseconds + 1));

  void _schedule(Duration min, Duration max) {
    final c = _context, clock = _clock;
    if (_disposed || c == null || clock == null || !_idle(c) ||
        _still == null || _timer != null || _playingIdle) return;
    final candidates = _matching(c);
    if (candidates.isEmpty) return; // still, no endless retry
    var due = clock.now() + _randomDelay(min, max);
    final allowed = _nextAllowed;
    if (allowed != null && due < allowed) due = allowed;
    // If only long-idle or cooling down clips are available, sleep until eligible.
    Duration? earliest;
    for (final clip in candidates) {
      final ready = _eligibleAt(clip, c);
      if (earliest == null || ready < earliest) earliest = ready;
    }
    if (earliest != null && due < earliest) due = earliest;
    final token = _generation;
    _timer = clock.schedule(due - clock.now(), () {
      if (_disposed || token != _generation) return;
      _timer = null;
      _startIdle();
    });
  }

  List<PresenceClip> _matching(PresenceContext c) => catalog.clips.where((clip) {
    final v = clip.forViewport(c.viewport);
    return clip.kind != ClipKind.opening && !_quarantined.contains(clip.id) &&
        v != null && v.startStill == _still && v.endStill == _still;
  }).toList();

  Duration _eligibleAt(PresenceClip clip, PresenceContext c) {
    var at = _clipNext[clip.id] ?? Duration.zero;
    if (clip.kind == ClipKind.longIdle) {
      final idle = c.lastInteractionMonotonic + const Duration(seconds: 180);
      if (idle > at) at = idle;
      final long = _lastLong;
      if (long != null && long + const Duration(seconds: 180) > at) {
        at = long + const Duration(seconds: 180);
      }
    }
    return at;
  }

  void _startIdle() {
    final c = _context, clock = _clock;
    if (_disposed || c == null || clock == null || !_idle(c)) return;
    final now = clock.now();
    var choices = _matching(c).where((clip) => now >= _eligibleAt(clip, c)).toList();
    if (choices.isEmpty) {
      _schedule(const Duration(seconds: 45), const Duration(seconds: 120));
      return;
    }
    if (choices.length > 1) choices = choices.where((x) => x.id != _lastClip).toList();
    final total = choices.fold<int>(0, (sum, clip) => sum + clip.weight);
    var roll = _random.nextInt(total);
    var selected = choices.last;
    for (final clip in choices) {
      roll -= clip.weight;
      if (roll < 0) { selected = clip; break; }
    }
    final variant = selected.forViewport(c.viewport)!;
    _lastClip = selected.id;
    if (selected.kind == ClipKind.longIdle) _lastLong = now;
    _clipNext[selected.id] = now + selected.cooldown;
    _playingIdle = true;
    _idleSynthetic = selected.synthetic;
    final token = ++_generation;
    // One timer also bounds optional idle playback, including prepare.
    _timer = clock.schedule(selected.duration + const Duration(seconds: 2), () {
      _idleFinished(token, selected, PlaybackResult.failed);
    });
    _notify();
    _playIdle(token, selected, variant);
  }

  Future<void> _playIdle(int token, PresenceClip clip, ClipVariant v) async {
    try {
      final result = await player.play(v);
      _idleFinished(token, clip, result);
    } catch (_) {
      _idleFinished(token, clip, PlaybackResult.failed);
    }
  }

  void _idleFinished(int token, PresenceClip clip, PlaybackResult outcome) {
    if (_disposed || token != _generation || !_playingIdle) return;
    _stop();
    if (outcome != PlaybackResult.completed && outcome != PlaybackResult.cancelled) {
      _quarantined.add(clip.id);
    }
    _nextAllowed = _clock!.now() + const Duration(seconds: 45);
    _notify();
    _schedule(const Duration(seconds: 45), const Duration(seconds: 120));
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _opening = null;
    _emit = null;
    _stop();
    player.dispose();
    super.dispose();
  }
}
