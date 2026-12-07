import '../../core/contracts.dart';
import '../domain/sigil_key.dart';

enum DemoVerifyOutcome { accepted, rejected, ambiguous, unavailable }

const syntheticDemoProfileId = 'local-demo-v1';

DemoVerifyOutcome verifyDemo(SigilKey attempt, DemoStoreResult stored,
    MirrorConfig config) {
  if (!validSigil(attempt, config)) return DemoVerifyOutcome.rejected;
  if (stored.status == DemoStoreStatus.absent) return DemoVerifyOutcome.rejected;
  if (stored.status != DemoStoreStatus.valid || stored.key == null ||
      !validSigil(stored.key!, config)) return DemoVerifyOutcome.unavailable;
  return equalSigil(attempt, stored.key!)
      ? DemoVerifyOutcome.accepted : DemoVerifyOutcome.rejected;
}
