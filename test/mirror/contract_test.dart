import 'package:flutter_test/flutter_test.dart';
import 'package:master_alchemist_pro/core/contracts.dart';
import 'package:master_alchemist_pro/core/scene/scene_controller.dart';
import 'package:master_alchemist_pro/mirror/domain/attempt_controller.dart';
import 'support.dart';

class RecordingPresence implements PresencePort {
  late OpeningFinishedSink finish;
  final requests=<OpeningRequest>[];
  @override
  void bind(OpeningFinishedSink emit,DemoClock clock) => finish=emit;
  @override
  void updateContext(PresenceContext context) {}
  @override
  void requestOpening(OpeningRequest request) => requests.add(request);
  @override
  void cancelOpening(int epoch,RelockReason reason) {}
  @override
  void deactivate(int epoch) {}
  @override
  void dispose() {}
}

void main() {
  test('MIR-T01/T11/T12/T16 actual B0 controller and MIRROR port', () async {
    final clock=FakeClock(), mirror=MirrorController(), presence=RecordingPresence();
    final store=MemoryStore(SigilKey([[1,2]]));
    final core=SceneController(clock:clock,mirror:mirror,presence:presence,
        store:store,onChanged:(){});
    addTearDown(core.dispose);
    core.setViewport(viewport());
    core.resume();
    await flushIo();
    expect(core.phase,ScenePhase.locked);
    expect(presence.requests,isEmpty);
    void draw() {
      final g=mirror.geometry!;
      mirror.pointerDown(1,g.centers[1]);
      mirror.pointerMove(1,g.centers[2]);
      mirror.pointerUp(1,g.centers[2]);
      mirror.finish();
    }
    draw();
    await flushIo();
    expect(core.phase,ScenePhase.input);
    expect(presence.requests,isEmpty);
    clock.advance(const Duration(milliseconds:450));
    expect(core.phase,ScenePhase.opening);
    final first=presence.requests.single;
    core.relock(const Relock(RelockReason.explicit));
    await flushIo();
    presence.finish(OpeningFinished(first.epoch,first.attemptId,OpeningOutcome.completed));
    expect(core.phase,ScenePhase.locked);
    draw();
    await flushIo();
    clock.advance(const Duration(milliseconds:450));
    expect(presence.requests.length,2);
    final second=presence.requests.last;
    presence.finish(OpeningFinished(second.epoch,second.attemptId,OpeningOutcome.completed));
    expect(core.phase,ScenePhase.workspace);
    expect(mirror.canDraw,isFalse);
    core.relock(const Relock(RelockReason.explicit));
    await flushIo();
    expect(core.phase,ScenePhase.locked);
    expect(mirror.visibleStrokes,isEmpty);
  });
  test('MIR-T12 B0 viewport change while glow invalidates epoch', () async {
    final clock=FakeClock(), mirror=MirrorController(), presence=RecordingPresence();
    final core=SceneController(clock:clock,mirror:mirror,presence:presence,
        store:MemoryStore(SigilKey([[1,2]])),onChanged:(){});
    addTearDown(core.dispose);
    core.setViewport(viewport());
    core.resume();
    await flushIo();
    final g=mirror.geometry!;
    mirror.pointerDown(1,g.centers[1]);
    mirror.pointerUp(1,g.centers[2]);
    mirror.finish();
    await flushIo();
    expect(mirror.phase,MirrorLocalPhase.glow);
    final epoch=core.epoch;
    core.setViewport(viewport(width:700,height:400));
    await flushIo();
    clock.advance(const Duration(seconds:1));
    expect(core.epoch,greaterThan(epoch));
    expect(core.phase,ScenePhase.locked);
    expect(presence.requests,isEmpty);
  });
}
