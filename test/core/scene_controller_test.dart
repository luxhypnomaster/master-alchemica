import 'package:flutter_test/flutter_test.dart';
import 'package:master_alchemist_pro/core/contracts.dart';
import 'package:master_alchemist_pro/core/scene/scene_controller.dart';

final class _Timer implements CancelHandle {
  _Timer(this.at, this.callback);
  final Duration at;
  final void Function() callback;
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
}

final class _Clock implements DemoClock {
  Duration time = Duration.zero;
  final timers = <_Timer>[];
  @override
  Duration now() => time;
  @override
  CancelHandle schedule(Duration delay, void Function() callback) {
    final timer = _Timer(time + delay, callback);
    timers.add(timer);
    return timer;
  }
  void advance(Duration delta, {bool fire = true}) {
    time += delta;
    if (!fire) return;
    for (final timer in List<_Timer>.of(timers)) {
      if (!timer.cancelled && timer.at <= time) {
        timer.cancelled = true;
        timer.callback();
      }
    }
    timers.removeWhere((timer) => timer.cancelled);
  }
  int get pending => timers.where((timer) => !timer.cancelled).length;
}

final class _Store implements DemoSigilStore {
  @override
  Future<DemoStoreResult> read() async =>
      const DemoStoreResult(DemoStoreStatus.unavailable);
  @override
  Future<DemoStoreResult> persist(SigilKey key) => read();
  @override
  Future<DemoStoreResult> reset() => read();
}

final class _Mirror implements MirrorPort {
  late MirrorEventSink emit;
  bool enabled = false;
  bool reenterOnCancel = false;
  @override
  void bind(MirrorEventSink emit, MirrorConfig config, DemoClock clock,
      DemoSigilStore store) => this.emit = emit;
  @override
  void updateViewport(DemoViewport viewport) {}
  @override
  void enterLocked(int epoch) {}
  @override
  void setInputEnabled(bool enabled) => this.enabled = enabled;
  @override
  void cancel(int epoch, RelockReason reason) {
    if (reenterOnCancel) {
      emit(MirrorStateChanged(epoch, ScenePhase.input));
      emit(InputAccepted(epoch, 1, DemoMode.demo, 'synthetic'));
    }
  }
  @override
  void dispose() {}
}

final class _Presence implements PresencePort {
  late OpeningFinishedSink emit;
  final requests = <OpeningRequest>[];
  bool reenterOnStop = false;
  OpeningOutcome? synchronousOutcome;
  bool preDispatchCompletion = false;
  @override
  void bind(OpeningFinishedSink emit, DemoClock clock) => this.emit = emit;
  @override
  void updateContext(PresenceContext context) {
    if (preDispatchCompletion && context.visibility == PresenceVisibility.visible && requests.isEmpty) {
      emit(OpeningFinished(context.epoch, 1, OpeningOutcome.completed));
    }
  }
  @override
  void requestOpening(OpeningRequest request) {
    requests.add(request);
    final result = synchronousOutcome;
    if (result != null) {
      emit(OpeningFinished(request.epoch, request.attemptId, result));
    }
  }
  @override
  void cancelOpening(int epoch, RelockReason reason) {
    if (reenterOnStop && requests.isNotEmpty) {
      final last = requests.last;
      emit(OpeningFinished(last.epoch, last.attemptId, OpeningOutcome.completed));
    }
  }
  @override
  void deactivate(int epoch) {}
  @override
  void dispose() {}
}

DemoViewport view({double width = 400, bool reduced = false}) => DemoViewport(
  width: width, height: 800, safeInsets: const ViewportInsets(0,0,0,0),
  header: ViewportRect(0,0,width,48), footer: ViewportRect(0,752,width,48),
  orientation: ViewportOrientation.portrait, textScale: 1,
  reducedMotion: reduced, geometryRevision: 0,
);

void main() {
  late _Clock clock;
  late _Mirror mirror;
  late _Presence presence;
  late SceneController scene;
  setUp(() {
    clock = _Clock();
    mirror = _Mirror();
    presence = _Presence();
    scene = SceneController(clock: clock, mirror: mirror, presence: presence,
      store: _Store(), onChanged: () {});
    scene.setViewport(view());
    scene.resume();
  });
  tearDown(() => scene.dispose());

  void accept() {
    mirror.emit(MirrorStateChanged(scene.epoch, ScenePhase.input));
    mirror.emit(InputAccepted(scene.epoch, 1, DemoMode.demo, 'synthetic'));
  }
  void finish(OpeningOutcome outcome, {int? epoch, int attempt = 1}) =>
      presence.emit(OpeningFinished(epoch ?? scene.epoch, attempt, outcome));

  test('T01 cold start and unsolicited callbacks remain locked', () {
    expect(scene.phase, ScenePhase.locked);
    mirror.emit(InputAccepted(scene.epoch, 1, DemoMode.demo, 'synthetic'));
    finish(OpeningOutcome.completed);
    expect(scene.phase, ScenePhase.locked);
    expect(presence.requests, isEmpty);
  });

  test('T02 enrollment return does not open; valid pair opens once', () {
    mirror.emit(MirrorStateChanged(scene.epoch, ScenePhase.input));
    mirror.emit(MirrorStateChanged(scene.epoch, ScenePhase.locked));
    expect(presence.requests, isEmpty);
    accept();
    expect(scene.phase, ScenePhase.opening);
    expect(mirror.enabled, isFalse);
    mirror.emit(InputAccepted(scene.epoch, 1, DemoMode.demo, 'synthetic'));
    finish(OpeningOutcome.completed, attempt: 2);
    expect(scene.phase, ScenePhase.opening);
    expect(presence.requests, hasLength(1));
    finish(OpeningOutcome.completed);
    expect(scene.phase, ScenePhase.workspace);
    expect(clock.pending, 0);
  });

  test('T03 matching callback before request dispatch is ignored', () {
    presence.preDispatchCompletion = true;
    accept();
    expect(presence.requests, hasLength(1));
    expect(scene.phase, ScenePhase.opening);
    finish(OpeningOutcome.completed);
    expect(scene.phase, ScenePhase.workspace);
  });

  test('T03 timeout tie defeats completion, reentrant stop ignored', () {
    presence.reenterOnStop = true;
    accept();
    clock.advance(const Duration(seconds: 8), fire: false);
    finish(OpeningOutcome.completed);
    expect(scene.resolution, OpeningResolution.timeoutFallback);
    expect(scene.phase, ScenePhase.workspace);
    expect(clock.pending, 0);
  });

  test('T03 synchronous terminal callback and duplicate ignored', () {
    presence.synchronousOutcome = OpeningOutcome.completed;
    accept();
    finish(OpeningOutcome.failed);
    expect(scene.resolution, OpeningResolution.completed);
    expect(presence.requests, hasLength(1));
    expect(clock.pending, 0);
  });

  test('T04 suspend and resume invalidate epoch before reentrant cancel', () {
    mirror.reenterOnCancel = true;
    presence.reenterOnStop = true;
    accept();
    final stale = scene.epoch;
    scene.suspend();
    scene.suspend();
    finish(OpeningOutcome.completed, epoch: stale);
    expect(scene.phase, ScenePhase.locked);
    expect(scene.epoch, greaterThan(stale));
    expect(clock.pending, 0);
    scene.resume();
    expect(scene.phase, ScenePhase.locked);
  });

  test('T04 explicit relock and geometry change close stale scene', () {
    accept();
    final previous = scene.epoch;
    scene.setViewport(view(width: 350));
    expect(scene.phase, ScenePhase.locked);
    finish(OpeningOutcome.completed, epoch: previous);
    expect(scene.phase, ScenePhase.locked);
    accept();
    finish(OpeningOutcome.completed);
    scene.relock(const Relock(RelockReason.explicit));
    expect(scene.phase, ScenePhase.locked);
  });

  test('T05 failed and unavailable are explicit fallback; cancelled locks', () {
    for (final outcome in [OpeningOutcome.failed, OpeningOutcome.unavailable]) {
      accept();
      finish(outcome);
      expect(scene.phase, ScenePhase.workspace);
      expect(scene.resolution, isNot(OpeningResolution.completed));
      scene.relock(const Relock(RelockReason.explicit));
    }
    accept();
    finish(OpeningOutcome.cancelled);
    expect(scene.phase, ScenePhase.locked);
    expect(scene.resolution, OpeningResolution.none);
  });

  test('T05 watchdog fires without callback', () {
    accept();
    clock.advance(const Duration(seconds: 8));
    expect(scene.resolution, OpeningResolution.timeoutFallback);
    expect(clock.pending, 0);
  });

  test('T07 reduced motion conveyed; no implicit success', () {
    scene.setViewport(view(reduced: true));
    accept();
    expect(presence.requests.last.reducedMotion, isTrue);
    expect(scene.phase, ScenePhase.opening);
  });

  test('T08 immutable key retains ordered stroke boundaries', () {
    final original = [[1,2], [0]];
    final key = SigilKey(original);
    original[0][0] = 9;
    original.add([3]);
    expect(key.strokes, [[1,2],[0]]);
    expect(() => key.strokes[0].add(5), throwsUnsupportedError);
    expect(() => key.strokes.add([5]), throwsUnsupportedError);
  });

  test('T09 one hundred cycles, no pending watchdogs', () {
    for (var i = 0; i < 100; i++) {
      accept();
      finish(OpeningOutcome.completed);
      scene.relock(const Relock(RelockReason.explicit));
      expect(scene.phase, ScenePhase.locked);
      expect(clock.pending, 0);
    }
    accept();
    scene.dispose();
    expect(clock.pending, 0);
    expect(scene.phase, ScenePhase.locked);
  });
}
