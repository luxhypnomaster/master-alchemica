import 'clock.dart';
import 'demo_storage.dart';
import 'scene.dart';
import 'viewport.dart';

final class MirrorConfig {
  const MirrorConfig({
    this.idleInputTimeout = const Duration(seconds: 20),
    this.maxAttemptDuration = const Duration(seconds: 120),
    this.reFog = const Duration(milliseconds: 900),
    this.successGlow = const Duration(milliseconds: 450),
    this.feedback = const Duration(milliseconds: 650),
    this.verifyTimeout = const Duration(seconds: 2),
    this.maxStrokes = 32, this.maxNodes = 128, this.maxNodesPerStroke = 128,
    this.minDistinctNodes = 2,
    this.minHitRadius = 24, this.hitRadiusFactor = .20,
    this.maxHitRadiusFactor = .28, this.maxLatchMargin = 4,
    this.latchMarginFactor = .02,
  });
  final Duration idleInputTimeout, maxAttemptDuration, reFog, successGlow,
      feedback, verifyTimeout;
  final int maxStrokes, maxNodes, maxNodesPerStroke, minDistinctNodes;
  final double minHitRadius, hitRadiusFactor, maxHitRadiusFactor,
      maxLatchMargin, latchMarginFactor;
}

typedef MirrorEventSink = void Function(MirrorEvent event);

/// Implemented by SIGIL. Binding provides only synthetic demo dependencies.
/// Calls are synchronous commands; async completions must retain their own epoch.
abstract interface class MirrorPort {
  void bind(MirrorEventSink emit, MirrorConfig config, DemoClock clock,
      DemoSigilStore store);
  void updateViewport(DemoViewport viewport);
  void enterLocked(int epoch);
  void setInputEnabled(bool enabled);
  void cancel(int epoch, RelockReason reason);
  void dispose();
}
