import 'dart:async';
import '../../core/contracts.dart';
import '../data/demo_sigil_verifier.dart';
import 'matrix_geometry.dart';
import 'sigil_key.dart';
import 'stroke_tracker.dart';

enum MirrorLocalPhase { locked, active, between, verifying, rejected, refog, glow }
enum EnrollmentStep { none, first, confirm }

/// Pure Dart implementation of the exact B0 MirrorPort.
/// The scene owner remains CORE; this class cannot navigate.
final class MirrorController implements MirrorPort {
  late MirrorEventSink _emit;
  late MirrorConfig _config;
  late DemoClock _clock;
  late DemoSigilStore _store;
  final _listeners = <void Function()>{};
  bool _bound = false, _disposed = false, _live = false, _enabled = false;
  bool _busy = false, _accepted = false;
  int _epoch = 0, _life = 0, _attemptId = 0, _timerGeneration = 0;
  int? _pointer;
  int _nodes = 0;
  DemoViewport? _viewport;
  MatrixGeometry? _geometry;
  StrokeTracker? _tracker;
  MatrixPoint? _preview;
  final _strokes = <List<int>>[];
  List<int>? _current;
  List<List<int>> _visual = const [];
  SigilKey? _first;
  Duration? _idleDeadline, _absoluteDeadline;
  CancelHandle? _timer, _ioTimer;
  MirrorLocalPhase _phase = MirrorLocalPhase.locked;
  EnrollmentStep _enrollment = EnrollmentStep.none;
  DemoStoreStatus _status = DemoStoreStatus.unavailable;
  String _feedback = '';

  MirrorLocalPhase get phase => _phase;
  EnrollmentStep get enrollment => _enrollment;
  DemoStoreStatus get storeStatus => _status;
  DemoViewport? get viewport => _viewport;
  MatrixGeometry? get geometry => _geometry;
  MirrorConfig get config => _config;
  bool get busy => _busy;
  int get sceneToken => _life;
  String get feedback => _feedback;
  MatrixPoint? get preview => _preview;
  bool get hasPointer => _pointer != null;
  bool get hasAttempt => _nodes > 0;
  List<List<int>> get visibleStrokes =>
      _phase == MirrorLocalPhase.refog || _phase == MirrorLocalPhase.glow
      ? _visual : SigilKey(_strokes).strokes;
  List<int>? get activeStroke => _current == null ? null : List.unmodifiable(_current!);
  bool get interactive => _live && _enabled && !_busy && !_disposed &&
      (_phase == MirrorLocalPhase.locked || _phase == MirrorLocalPhase.active ||
       _phase == MirrorLocalPhase.between);
  bool get canDraw => interactive && (_geometry?.enabled ?? false) &&
      (_enrollment != EnrollmentStep.none || _status == DemoStoreStatus.valid);
  bool get canFinish => canDraw && !hasPointer && hasAttempt;
  bool get canClear => canDraw && (hasPointer || hasAttempt);
  bool get canRegister => interactive && _phase == MirrorLocalPhase.locked &&
      _enrollment == EnrollmentStep.none && _status == DemoStoreStatus.absent;
  bool get canReset => interactive && _phase == MirrorLocalPhase.locked &&
      _enrollment == EnrollmentStep.none && _status != DemoStoreStatus.absent;

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);
  void _notify() {
    if (_disposed) return;
    for (final listener in List.of(_listeners)) {
      if (_listeners.contains(listener)) listener();
    }
  }

  @override
  void bind(MirrorEventSink emit, MirrorConfig config, DemoClock clock,
      DemoSigilStore store) {
    if (_bound) throw StateError('MirrorPort already bound');
    _emit = emit; _config = config; _clock = clock; _store = store;
    _bound = true;
  }

  @override
  void updateViewport(DemoViewport viewport) {
    if (_disposed) return;
    final old = _viewport;
    _viewport = viewport;
    if (old == null || !old.sameGeometry(viewport)) {
      _geometry = MatrixGeometry.forViewport(viewport, _config);
      _tracker = StrokeTracker(_geometry!);
      // CORE normally invalidates epoch before this command. Defensive local
      // cancellation also prevents stale acceptance if called independently.
      if (_live && (_phase != MirrorLocalPhase.locked || hasPointer)) {
        final enabled = _enabled;
        _invalidate();
        _live = true;
        _enabled = enabled;
        _emit(MirrorStateChanged(_epoch, ScenePhase.locked));
        if (!_busy) _refresh();
      }
    }
    _notify();
  }

  @override
  void enterLocked(int epoch) {
    if (_disposed) return;
    _invalidate();
    _epoch = epoch;
    _attemptId = 0;
    _live = true;
    if (!_busy) _refresh();
    _notify();
  }

  @override
  void setInputEnabled(bool enabled) {
    if (_disposed || _enabled == enabled) return;
    _enabled = enabled;
    // CORE disables input after accepting this pair, before opening handoff.
    if (!enabled && _accepted && _phase == MirrorLocalPhase.glow) {
      _visual = const [];
    }
    _notify();
  }

  @override
  void cancel(int epoch, RelockReason reason) {
    if (_disposed || epoch != _epoch) return;
    _invalidate();
    _notify();
  }

  void _invalidate() {
    _life++;
    _live = false;
    _enabled = false;
    _cancelTimer();
    _ioTimer?.cancel(); _ioTimer = null;
    _clearInput();
    _visual = const [];
    _first = null;
    _enrollment = EnrollmentStep.none;
    _phase = MirrorLocalPhase.locked;
    _status = DemoStoreStatus.unavailable;
    _feedback = '';
    _accepted = false;
    // In-flight IO is not cancellable. Keep busy until it actually finishes.
  }

  @override
  void dispose() {
    if (_disposed) return;
    _invalidate();
    _disposed = true;
    _listeners.clear();
  }

  void _cancelTimer() {
    _timerGeneration++;
    _timer?.cancel();
    _timer = null;
  }

  void _at(Duration deadline, void Function() callback) {
    _cancelTimer();
    final generation = _timerGeneration, life = _life;
    void fire() {
      if (!_live || _disposed || life != _life ||
          generation != _timerGeneration) return;
      final left = deadline - _clock.now();
      if (left > Duration.zero) {
        _timer = _clock.schedule(left, fire);
      } else {
        _timer = null;
        callback();
      }
    }
    final left = deadline - _clock.now();
    // Schedule even zero durations, so no recursive synchronous scene change.
    _timer = _clock.schedule(left > Duration.zero ? left : Duration.zero, fire);
  }

  Duration _motion(Duration duration) =>
      (_viewport?.reducedMotion ?? false) ? Duration.zero : duration;

  Duration? get _deadline {
    final idle = _idleDeadline, absolute = _absoluteDeadline;
    if (idle == null || absolute == null) return null;
    return idle < absolute ? idle : absolute;
  }

  bool _expired() {
    final deadline = _deadline;
    if (deadline != null && _clock.now() >= deadline) {
      _refog('Время ввода истекло');
      return true;
    }
    return false;
  }

  void _armInputTimer() {
    final deadline = _deadline;
    if (deadline != null) _at(deadline, () => _expired());
  }

  void _clearInput() {
    _pointer = null;
    _tracker?.reset();
    _preview = null;
    _current = null;
    _strokes.clear();
    _nodes = 0;
    _idleDeadline = null;
    _absoluteDeadline = null;
  }

  void pointerDown(int id, MatrixPoint point) {
    if (!interactive) return;
    if (_pointer != null) {
      if (_pointer != id) clearAttempt();
      return;
    }
    if (!canDraw || !(_geometry?.containsSurface(point) ?? false) || _expired()) return;
    _pointer = id;
    _current = null;
    _tracker?.reset();
    _phase = MirrorLocalPhase.active;
    _sample(point);
    _notify();
  }

  void pointerMove(int id, MatrixPoint point) {
    if (!canDraw || id != _pointer || _expired()) return;
    _sample(point);
    _notify();
  }

  void pointerUp(int id, MatrixPoint point) {
    if (!canDraw || id != _pointer || _expired()) return;
    _sample(point);
    if (_pointer != id) return; // sample may have cancelled entire attempt
    _pointer = null;
    _current = null;
    _preview = null;
    _tracker?.reset();
    _phase = hasAttempt ? MirrorLocalPhase.between : MirrorLocalPhase.locked;
    _notify();
  }

  void pointerCancel(int id) {
    if (id == _pointer) clearAttempt();
  }

  /// Additional contact anywhere on MIRROR (including the controls).
  void rejectAdditionalPointer(int id) {
    if (_pointer != null && _pointer != id) clearAttempt();
  }

  void _sample(MatrixPoint point) {
    if (_expired()) return;
    final hits = _tracker?.sample(point) ?? const <int>[];
    for (final id in hits) {
      if (_expired()) return;
      if (_nodes >= _config.maxNodes ||
          (_current?.length ?? 0) >= _config.maxNodesPerStroke ||
          (_current == null && _strokes.length >= _config.maxStrokes)) {
        _refog('Слишком длинная попытка');
        return;
      }
      final first = _nodes == 0;
      if (_current == null) {
        _current = <int>[];
        _strokes.add(_current!);
      }
      _current!.add(id);
      _nodes++;
      final now = _clock.now();
      if (first) {
        _attemptId++;
        _accepted = false;
        _feedback = '';
        _absoluteDeadline = now + _config.maxAttemptDuration;
        _emit(MirrorStateChanged(_epoch, ScenePhase.input));
        if (!_live || _pointer == null) return;
      }
      _idleDeadline = now + _config.idleInputTimeout;
      _armInputTimer();
    }
    if (_pointer != null && (_current?.isNotEmpty ?? false)) _preview = point;
  }

  void clearAttempt() {
    if (!interactive) return;
    if (hasAttempt) {
      _refog('');
    } else {
      _clearInput();
      _phase = MirrorLocalPhase.locked;
      _notify();
    }
  }

  void beginEnrollment() {
    if (!canRegister) return;
    _enrollment = EnrollmentStep.first;
    _feedback = 'Нарисуйте учебную сигилу и нажмите «Готово»';
    _notify();
  }

  void cancelEnrollment() {
    if (!interactive || _enrollment == EnrollmentStep.none) return;
    _first = null;
    _enrollment = EnrollmentStep.none;
    clearAttempt();
    _feedback = '';
    _notify();
  }

  void finish() {
    if (!canFinish || _expired()) return;
    final snapshot = SigilKey(_strokes);
    _cancelTimer();
    _idleDeadline = null;
    _absoluteDeadline = null;
    _phase = MirrorLocalPhase.verifying;
    _preview = null;
    _notify();
    if (!validSigil(snapshot, _config)) {
      _reject('Сигила не принята');
      return;
    }
    switch (_enrollment) {
      case EnrollmentStep.first:
        _first = snapshot;
        _enrollment = EnrollmentStep.confirm;
        _refog('Повторите учебную сигилу');
        return;
      case EnrollmentStep.confirm:
        if (_first == null || !equalSigil(_first!, snapshot)) {
          _reject('Образцы не совпали. Повторите подтверждение');
          return;
        }
        _first = null;
        _enrollment = EnrollmentStep.none;
        _performIo(() => _store.persist(snapshot), (result) {
          _status = _validatedStatus(result);
          if (_status == DemoStoreStatus.valid && equalSigil(result.key!, snapshot)) {
            _refog('Учебная сигила сохранена. Введите её для открытия');
          } else {
            _status = DemoStoreStatus.unavailable;
            _reject('Хранилище недоступно');
            _refresh();
          }
        }, onTimeout: () => _reject('Хранилище недоступно'), refreshIfStale: true);
        return;
      case EnrollmentStep.none:
        _performIo(_store.read, (result) {
          _status = _validatedStatus(result);
          if (verifyDemo(snapshot, result, _config) == DemoVerifyOutcome.accepted) {
            _glow(snapshot);
          } else {
            _reject('Сигила не принята');
          }
        }, onTimeout: () => _reject('Проверка недоступна'), refreshIfStale: true);
    }
  }

  void resetConfirmed() {
    if (!canReset) return;
    _first = null;
    _enrollment = EnrollmentStep.none;
    _performIo(_store.reset, (result) {
      _status = _validatedStatus(result);
      _feedback = _status == DemoStoreStatus.absent
          ? 'Демонстрационные данные сброшены' : 'Сброс не подтверждён';
      if (_status != DemoStoreStatus.absent) _refresh();
    }, onTimeout: () {
      _status = DemoStoreStatus.unavailable;
      _feedback = 'Сброс не подтверждён';
      _notify();
    }, refreshIfStale: true);
  }

  DemoStoreStatus _validatedStatus(DemoStoreResult result) {
    if (result.status == DemoStoreStatus.valid &&
        (result.key == null || !validSigil(result.key!, _config))) {
      return DemoStoreStatus.malformed;
    }
    return result.status;
  }

  void _refresh() {
    if (!_live || _disposed || _busy) return;
    _performIo(_store.read, (result) {
      _status = _validatedStatus(result);
    }, onTimeout: () {
      _status = DemoStoreStatus.unavailable;
      _feedback = 'Хранилище недоступно';
      _notify();
    }, refreshIfStale: false);
  }

  /// Timeout is not cancellation of IO. No concurrent read/commit/reset.
  /// Late writes require a fresh actual read before another attempt.
  void _performIo(Future<DemoStoreResult> Function() operation,
      void Function(DemoStoreResult) onResult,
      {required void Function() onTimeout, required bool refreshIfStale}) {
    if (_busy || !_live || _disposed) return;
    _busy = true;
    final life = _life, deadline = _clock.now() + _config.verifyTimeout;
    var expired = false;
    bool current() => !_disposed && _live && life == _life;
    void timeout() {
      if (!current() || expired) return;
      final left = deadline - _clock.now();
      if (left > Duration.zero) {
        _ioTimer = _clock.schedule(left, timeout);
        return;
      }
      expired = true;
      onTimeout();
    }
    _ioTimer = _clock.schedule(_config.verifyTimeout, timeout);
    _notify();
    unawaited(() async {
      DemoStoreResult result;
      try {
        result = await operation();
      } catch (_) {
        result = const DemoStoreResult(DemoStoreStatus.unavailable);
      }
      _ioTimer?.cancel(); _ioTimer = null;
      if (current() && _clock.now() >= deadline) timeout();
      final same = current();
      _busy = false;
      if (same && !expired) {
        onResult(result);
      } else if (_live && !_disposed) {
        if (refreshIfStale || !same) {
          _refresh();
        } else {
          // A delayed read is actual state, never an accepted attempt.
          _status = _validatedStatus(result);
        }
      }
      _notify();
    }());
  }

  void _reject(String message) {
    _cancelTimer();
    _phase = MirrorLocalPhase.rejected;
    _feedback = message;
    _preview = null;
    _notify();
    _at(_clock.now() + _motion(_config.feedback), () => _refog(message));
  }

  void _refog(String message) {
    _cancelTimer();
    _visual = SigilKey(_strokes).strokes;
    final hadInput = hasAttempt;
    _clearInput();
    _feedback = message;
    if (!hadInput) {
      _phase = MirrorLocalPhase.locked;
      _visual = const [];
      _notify();
      return;
    }
    _phase = MirrorLocalPhase.refog;
    final life = _life;
    _emit(MirrorStateChanged(_epoch, ScenePhase.refog));
    if (!_live || life != _life) return;
    _notify();
    _at(_clock.now() + _motion(_config.reFog), () {
      _visual = const [];
      _phase = MirrorLocalPhase.locked;
      _emit(MirrorStateChanged(_epoch, ScenePhase.locked));
      _notify();
    });
  }

  void _glow(SigilKey snapshot) {
    _visual = snapshot.strokes;
    _clearInput();
    _phase = MirrorLocalPhase.glow;
    _notify();
    _at(_clock.now() + _motion(_config.successGlow), () {
      if (_accepted || !_live || _phase != MirrorLocalPhase.glow) return;
      _accepted = true; // before reentrant CORE callback
      _emit(InputAccepted(_epoch, _attemptId, DemoMode.demo, syntheticDemoProfileId));
      _notify();
    });
  }
}
