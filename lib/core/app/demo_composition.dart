import 'package:flutter/widgets.dart';
import '../contracts.dart';
import '../platform/demo_directory.dart';
import '../platform/system_clock.dart';

/// Independent layer builders keep SIGIL and PRESENCE on pure Dart contracts.
typedef PresenceLayerBuilder = Widget Function(BuildContext, ScenePhase);

final class DemoComposition {
  DemoComposition({
    required this.mirror, required this.presence, required this.store,
    required this.clock, required this.directory,
    required this.mirrorLayer, required this.presenceLayer,
    this.mirrorConfig = const MirrorConfig(),
  });
  factory DemoComposition.baseline() => DemoComposition(
    mirror: _UnavailableMirror(), presence: _UnavailablePresence(),
    store: _UnavailableStore(), clock: SystemDemoClock(),
    directory: AppPrivateDemoDirectory(),
    mirrorLayer: (_) => const Center(
      child: Text('DEMO — модуль сигилы не подключён',
          textAlign: TextAlign.center),
    ),
    presenceLayer: (_, _) => const SizedBox.expand(),
  );
  final MirrorPort mirror;
  final PresencePort presence;
  final WidgetBuilder mirrorLayer;
  final PresenceLayerBuilder presenceLayer;
  final DemoSigilStore store;
  final DemoClock clock;
  final DemoDirectoryProvider directory;
  final MirrorConfig mirrorConfig;
}

final class _UnavailableStore implements DemoSigilStore {
  @override
  Future<DemoStoreResult> read() async =>
      const DemoStoreResult(DemoStoreStatus.unavailable);
  @override
  Future<DemoStoreResult> persist(SigilKey key) => read();
  @override
  Future<DemoStoreResult> reset() => read();
}

/// Deliberately cannot emit InputAccepted, even in debug mode.
final class _UnavailableMirror implements MirrorPort {
  @override
  void bind(MirrorEventSink emit, MirrorConfig config, DemoClock clock,
      DemoSigilStore store) {}
  @override
  void updateViewport(DemoViewport viewport) {}
  @override
  void enterLocked(int epoch) {}
  @override
  void setInputEnabled(bool enabled) {}
  @override
  void cancel(int epoch, RelockReason reason) {}
  @override
  void dispose() {}
}

final class _UnavailablePresence implements PresencePort {
  OpeningFinishedSink? _emit;
  @override
  void bind(OpeningFinishedSink emit, DemoClock clock) => _emit = emit;
  @override
  void updateContext(PresenceContext context) {}
  @override
  void requestOpening(OpeningRequest request) => _emit?.call(
      OpeningFinished(request.epoch, request.attemptId, OpeningOutcome.unavailable));
  @override
  void cancelOpening(int epoch, RelockReason reason) {}
  @override
  void deactivate(int epoch) {}
  @override
  void dispose() => _emit = null;
}
