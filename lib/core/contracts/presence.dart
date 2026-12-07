import 'clock.dart';
import 'scene.dart';
import 'viewport.dart';

enum PresenceVisibility { visible, hidden }
enum PresenceActivityMode { idleHome, activeWork, session, hidden }

final class PresenceContext {
  const PresenceContext(this.epoch, this.visibility, this.activityMode,
      this.reducedMotion, this.lastInteractionMonotonic, this.viewport);
  final int epoch;
  final PresenceVisibility visibility;
  final PresenceActivityMode activityMode;
  final bool reducedMotion;
  final Duration lastInteractionMonotonic;
  final DemoViewport viewport;
}

typedef OpeningFinishedSink = void Function(OpeningFinished event);

abstract interface class PresencePort {
  void bind(OpeningFinishedSink emit, DemoClock clock);
  void updateContext(PresenceContext context);
  void requestOpening(OpeningRequest request);
  void cancelOpening(int epoch, RelockReason reason);
  void deactivate(int epoch);
  void dispose();
}
