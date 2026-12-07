# SIGIL-01 / MA-CP-014 — source-only result
Base B0 cacf5637cfad064c7618540105af3ec375fc7918.
Branch feat/pro-demo-mirror. Status IMPLEMENTED_UNVERIFIED (source candidate).
Head is the commit containing this report; exact SHA is recorded in coordinator
handoff after independent ref readback. No attempt to embed a self-referential SHA.

Implemented: exact B0 MirrorPort, SigilKey and store contract; geometry/latch and
multi-stroke input; exact verification, enrollment/confirmation/reset; serialized
app-private file store, monotonic timers, cancellation/epoch and late IO; Flutter
pointer layer, controls and synthetic fog/mask/glow; targeted test source. CORE
composition, approved art, actual PRESENCE and physical APK remain external.
No new dependencies, no common source/workflow/Android changes, no secrets.

## MIR-T evidence
All Dart/Flutter test executions NOT_RUN (CLI unavailable); rows below describe
test source, not PASS. Actual device/visual checks also NOT_RUN. Integration
test uses actual B0 SceneController with fake PRESENCE; no claim of real playback.
T01: contract_test cold start/relock; clean install/device NOT_RUN.
T02: matrix_geometry_test and mirror_widget_test; real stylus/phone/tablet NOT_RUN.
T03: attempt_controller_test/widget: three strokes, no bridge/up-submit.
T04: sigil_key_test/attempt_controller_test: deep immutable, order/direction/boundary.
T05: matrix_geometry_test and attempt_controller_test: re-entry, jitter, fast center,
tangent, additional contact. Physical crossing/preview acceptance NOT_RUN.
T06: sigil_key_test, attempt_controller_test and widget: explicit finish, limits,
prefix/duplicates/deadline. Test execution NOT_RUN.
T07: attempt_controller_test/store_test: two samples, mismatch, roundtrip, reset,
late persist/readback; actual Android persistence NOT_RUN.
T08: sigil_key_test/store_test: absent/malformed/schema/unavailable, wrong key;
multi-profile collision OUT_OF_SCOPE.
T09: attempt_controller_test: idle rearm/absolute/exact deadline/stroke limits.
T10: mirror_widget_test: painter present, preview ends, reduced-motion semantics;
artwork and frame visual correctness NOT_RUN.
T11: contract_test with fake PRESENCE; real clip/fallback integration NOT_RUN.
T12: attempt_controller_test/contract_test: multi-pointer, cancel, stale read/write,
geometry during glow. Actual lifecycle/device NOT_RUN.
T13: matrix_geometry_test portrait/landscape constraints; two physical devices NOT_RUN.
T14: attempt_controller_test 100 cancelled cycles source; actual execution,
20 visual cycles per device and 60fps measurement NOT_RUN.
T15: source-only offline design, no IAM/TOTP/network API; physical offline test
NOT_RUN; real TOTP OUT_OF_SCOPE.
T16: contract_test uses B0 scene, fake presence; integrated build/install NOT_RUN.

Remaining: CORE composition, approved art, real PRESENCE integration, authorized
Flutter/Dart analyzer/test run and actual device acceptance. No CI/build/Codex.
