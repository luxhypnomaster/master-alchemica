import 'dart:async';
import 'package:master_alchemist_pro/core/contracts.dart';
import 'package:master_alchemist_pro/mirror/domain/attempt_controller.dart';
import 'package:master_alchemist_pro/mirror/domain/matrix_geometry.dart';

class FakeHandle implements CancelHandle {
  FakeHandle(this.at, this.callback);
  final Duration at;
  final void Function() callback;
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
}

class FakeClock implements DemoClock {
  Duration time = Duration.zero;
  final scheduled = <FakeHandle>[];
  @override
  Duration now() => time;
  @override
  CancelHandle schedule(Duration delay, void Function() callback) {
    final h = FakeHandle(time + delay, callback);
    scheduled.add(h);
    return h;
  }
  int get pending => scheduled.where((h) => !h.cancelled).length;
  void advance(Duration delta) {
    final target = time + delta;
    while (true) {
      final ready = scheduled.where((h) => !h.cancelled && h.at <= target)
          .toList()..sort((a,b) => a.at.compareTo(b.at));
      if (ready.isEmpty) break;
      final h = ready.first;
      time = h.at > time ? h.at : time;
      h.cancelled = true;
      h.callback();
    }
    time = target;
  }
}

class MemoryStore implements DemoSigilStore {
  MemoryStore([this.key]);
  SigilKey? key;
  DemoStoreStatus? forcedStatus;
  Completer<DemoStoreResult>? delayedRead, delayedPersist;
  int reads = 0, writes = 0, resets = 0;
  DemoStoreResult get result => forcedStatus == null
      ? (key == null ? const DemoStoreResult(DemoStoreStatus.absent)
          : DemoStoreResult(DemoStoreStatus.valid, key: key))
      : DemoStoreResult(forcedStatus!);
  @override
  Future<DemoStoreResult> read() async {
    reads++;
    return delayedRead == null ? result : await delayedRead!.future;
  }
  @override
  Future<DemoStoreResult> persist(SigilKey value) async {
    writes++;
    if (delayedPersist != null) return await delayedPersist!.future;
    key = value;
    return result;
  }
  @override
  Future<DemoStoreResult> reset() async {
    resets++;
    key = null;
    forcedStatus = null;
    return result;
  }
}

DemoViewport viewport({double width = 400, double height = 700,
    bool reduced = false, int revision = 1}) => DemoViewport(
  width: width, height: height,
  safeInsets: const ViewportInsets(0,0,0,0),
  header: ViewportRect(0,0,width,48),
  footer: ViewportRect(0,height-48,width,48),
  orientation: width > height ? ViewportOrientation.landscape : ViewportOrientation.portrait,
  textScale: 1, reducedMotion: reduced, geometryRevision: revision,
);

Future<void> flushIo() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.value();
  }
}

class Harness {
  Harness({SigilKey? key, MirrorConfig config = const MirrorConfig(),
      bool reduced = false}) : store = MemoryStore(key) {
    controller.bind(events.add, config, clock, store);
    controller.updateViewport(viewport(reduced: reduced));
    controller.enterLocked(1);
    controller.setInputEnabled(true);
  }
  final clock = FakeClock();
  final MemoryStore store;
  final events = <MirrorEvent>[];
  final controller = MirrorController();
  List<InputAccepted> get accepted => events.whereType<InputAccepted>().toList();
  MatrixPoint node(int id) => controller.geometry!.centers[id];
  void stroke(List<int> ids, [int pointer = 1]) {
    controller.pointerDown(pointer, node(ids.first));
    for (final id in ids.skip(1)) {
      controller.pointerMove(pointer, node(id));
    }
    controller.pointerUp(pointer, node(ids.last));
  }
  void dispose() => controller.dispose();
}
