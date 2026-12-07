# CORE-01 r1 — DEMO-01 / C-MIR-01

MA-CP-013. Source-only candidate; not an accepted B0, not a build or security boundary.
Parent: 4aee8b240f788ce275bcb4a0dd43abe74feccd57.
No real user, production authentication, network, clinical data or proprietary assets.
The baseline intentionally cannot unlock: no embedded key, no debug bypass. SIGIL owns verification and persistence; PRESENCE owns playback. Both owners derive from the same reviewed B0.

## Integration
- Import lib/core/contracts.dart for pure contracts. MirrorPort.bind(emit, config, clock, store), updateViewport(view), enterLocked(epoch), setInputEnabled(enabled), cancel(epoch, reason), dispose(). SIGIL must preserve final glow until phase handoff and ignore callbacks after cancellation.
- PresencePort.bind(emit, clock), updateContext(context), requestOpening(request), cancelOpening(epoch, reason), deactivate(epoch), dispose(). Hidden activity stops idle scheduling; opening can be visible with hidden activity. Only CORE requests opening. A cancelled result never enters workspace.
- DemoComposition takes pure MirrorPort and PresencePort plus independent mirrorLayer (WidgetBuilder) and presenceLayer (Widget Function(BuildContext, ScenePhase)). Integration root constructs the actual module instances, injects a SIGIL-owned DemoSigilStore using AppPrivateDemoDirectory, and retains them for the shell lifetime. No sibling-module imports, no routes from either module. Owners import only core/contracts.dart.
- DemoMode.demo represents DEMO only. SigilKey deep-copies both list levels. Store result valid carries readback key; absent means absent or confirmed reset. SIGIL owns validation, IO serialization, verify deadlines and data retention.
- DemoViewport dimensions already exclude SafeArea; safeInsets informational. Reserved header/footer, geometryRevision, 600dp layout threshold. Matrix hit testing is SIGIL scope.
- OpeningResolution is explicit: completed/unavailableFallback/failedFallback/timeoutFallback; no claim of actual media or visual PASS. 8 s watchdog, monotonic deadline wins late completion. Relock invalidates epoch before cancellation. A terminal callback before actual request dispatch is ignored. On fallback the presence layer stays hidden and the CORE background is static.
- Only CORE owns root pubspec/lock/Android. No video_player in B0. Declared path_provider ^2.1.5 and flutter_lints ^6.0.0 are source constraints, NOT resolved versions.
- Android identity ru.sulfi.master_alchemist_pro, min24, target/compile36, NDK/Gradle/AGP/Kotlin reference settings from §14.5. No signing config. Standard Gradle 9.3.1 wrapper scripts/JAR copied byte-for-byte from public upstream gradle/gradle tag v9.3.1; blob SHA equality checked, shell script mode 100755. Not executed. Resolve pubspec.lock with actual toolchain before build; do not fake a lockfile. No compilation/SDK compatibility implied.
- Neutral black placeholder, textual DEMO mark; final moon/sulfur artwork and media are not supplied. No final visual acceptance.

Source-only verification pending actual Flutter/Dart runtime and device acceptance. See reports/core-01/RESULT.md.

Gradle wrapper upstream: https://github.com/gradle/gradle/tree/v9.3.1 (Apache-2.0). Exact Git blob IDs:
- android/gradlew: 61b77d7f371ff8d139d0a518d103a6492dc59696 (100755)
- android/gradlew.bat: bd8a8c0556a94aa0c97aa4ddd44bd20756205bb1 (100644)
- android/gradle/wrapper/gradle-wrapper.jar: 61285a659d17295f1de7c53e24fdf13ad755c379 (100644)
