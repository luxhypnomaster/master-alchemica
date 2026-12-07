enum ScenePhase { locked, input, refog, opening, workspace }
enum DemoMode { demo }
enum RelockReason { explicit, background, sceneLost, geometryChanged, cancelled, disposed }
enum OpeningOutcome { completed, unavailable, failed, cancelled }
enum OpeningResolution { none, completed, unavailableFallback, failedFallback, timeoutFallback }

sealed class MirrorEvent {
  const MirrorEvent(this.epoch);
  final int epoch;
}

final class MirrorStateChanged extends MirrorEvent {
  const MirrorStateChanged(super.epoch, this.phase);
  final ScenePhase phase;
}

final class InputAccepted extends MirrorEvent {
  const InputAccepted(super.epoch, this.attemptId, this.mode, this.demoProfileId);
  final int attemptId;
  final DemoMode mode;
  final String demoProfileId;
}

final class OpeningRequest {
  const OpeningRequest(this.epoch, this.attemptId, this.reducedMotion);
  final int epoch;
  final int attemptId;
  final bool reducedMotion;
}

final class OpeningFinished {
  const OpeningFinished(this.epoch, this.attemptId, this.outcome);
  final int epoch;
  final int attemptId;
  final OpeningOutcome outcome;
}

final class Relock {
  const Relock(this.reason);
  final RelockReason reason;
}
