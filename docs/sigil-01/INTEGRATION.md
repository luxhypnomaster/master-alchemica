# SIGIL-01 / MA-CP-014 — source integration
Base: cacf5637cfad064c7618540105af3ec375fc7918. C-MIR-01 actual B0 ports.
All material here is synthetic DEMO only. No real credentials, real profiles, IAM, MFA, TOTP, clinical data or network.

CORE is the single writer for composition. Create one MirrorController, one
DemoSigilFileStore(directory, config: config) and inject both into the existing
DemoComposition with the same MirrorConfig. Use its existing DemoDirectoryProvider
(AppPrivateDemoDirectory), clock, PresencePort and PresenceLayerBuilder.
Mirror layer: (_) => MirrorScene(controller: mirror). Public imports:
lib/mirror/mirror_scene.dart (exports MirrorController and DemoSigilFileStore).
No port duplication, no CORE changes. The B0 baseline composition deliberately
remains fail-closed until CORE integrates both modules. This is not a runnable
integrated APK; no bypass has been introduced.

Matrix: ten nodes, circular geometry in existing safe viewport; actual trajectory
segment intersections with r/r+h latch; immutable ordered B0 SigilKey, exact
comparison, no automatic submit, monotonic deadlines, explicit two-sample
enrollment and confirmed reset. Demo file adapter only uses the CORE directory;
versioned single synthetic record, serialized IO and same-directory atomic rename.
In-flight IO cannot be cancelled by a timer; UI remains busy until actual completion
and readback when stale. No production security claim. No source material/keys/logs.

Synthetic procedural fog, colored digits, mask and glow are temporary visual
references, not the approved graphical package. Moon, background, branding and
workspace belong to CORE; opening clip and revealed layer belong to PRESENCE.
No closed assets, no dependencies or asset manifest changes. Device target:
MA-TAB TB375FC and MA-PHONE SM-S918N. Physical sizing, performance and final
appearance still require acceptance.

Verification: Flutter/Dart CLI unavailable in current execution environment;
no analyze, test execution, pub resolution, CI, build or APK. Test source under
test/mirror, run when authorized toolchain is available:
flutter test test/mirror
Scope limited to the approved source-only branch. The integration step must not
be interpreted as permission for CI/build or main changes.
