# Rank 52 validation

The translation targets Zed `1ee5d079e0c70319134f3579db345be210b808bb`, `crates/gpui_macos/src/window.rs`. Its exact 173156-byte, 4389-line input has SHA-256 `3baeb7ff7e597fe9b2300085ee144a8f80298cbcad68074490324ffef875ec79`. The compiler is unmodified V `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`.

## Observed gates

| Gate | Result |
| --- | --- |
| Complete native shared module with `-no-skip-unused -ownership -enable-globals -nocache -no-parallel` | Passed; all production declarations compiled |
| Standalone `examples/macoswindow` compile and execution with ownership flags | Passed |
| Normal behavior/native lifecycle suite | 19 tests passed, exit 0; no guarded duplicate-free diagnostic |
| GCC AddressSanitizer, `-gc none`, all 19 focused tests | Passed, exit 0; no invalid access, invalid free or guarded duplicate-free diagnostic |
| Exact-line ownership misuse fixtures | All 7 intended failures rejected at their specified misuse lines; no unrelated compiler errors |
| Borrow/clone/retained-handle positive control | Compiled, exit 0 |
| V formatter verification | Passed |
| Exact pinned source inventory and declaration audit | All 206 production bodies matched; one test-support helper excluded |
| Comment and macro audit | All 289 production comments and all 428 source-line/name macro records matched |
| Native selector audit | All 72 source statements matched exact selector/callback/signature tuples; 101 expanded registrations and 55 distinct callback bodies |

The standalone example exercises production registration data, coordinate conversion and drag-button masks:

```text
macoswindow: 6 classes, 101 selectors, mouse=(12.0, 75.0), left drag pressed=true
```

## Focused behavior coverage

The tests call the translated production functions through a typed native fixture. They cover:

1. All six class registrations, 101 selectors, coordinate conversion, mouse masks and POSIX trailing-separator/dot path-extension boundaries.
2. Actual window-constructor style/position decisions, two native state ivars, deferred teardown, failed weak upgrade and exactly-once native window/view/renderer release.
3. Simple fullscreen's saved frame and shared application presentation-option reference count.
4. Traffic-light placement and restoration after a fullscreen failure.
5. Coalesced visibility notifications and closed-window suppression of queued resize work.
6. First versus subsequent activation frame behavior, callback restoration and spurious key-status handling.
7. Key-equivalent de-duplication, IME routing, reentrant command dispatch and held-character text replacement.
8. Control-click conversion, first-mouse behavior, modifier de-duplication and synthetic-drag timer cancellation.
9. Text selections, native-screen coordinate conversion and adjusted substring ranges.
10. Outbound path validation, lazy native drag images and inbound/end file-drop state.
11. Prompt answer completion exactly once, final-sender cancellation and initial focus selection.
12. True scope-exit window destruction and native final-owner release; weak references expire after the deferred task is consumed.
13. Cleanup continuation after renderer, frame invalidation, delegate, close and executor failures; scheduling rejection still attempts close/autorelease.
14. A returned native-view lease keeps the view alive after the window has been destroyed and releases it once at lease scope exit.
15. Frame-waker upgrades preserve the exact native owner count on success and an injected native wake error, followed by one final frame-source release.
16. Native callback dispatch preserves the exact state-owner count on success and an argument error, and its ivar/state/native resources eventually release.
17. Every native lease created by screen/display/content-size/fullscreen/traffic-light paths is matched by one release, including injected native errors after owner acquisition. Constructor and traffic-light tests also require complete creation/release balance.
18. Auxiliary native leases balance across repeated frame callbacks, the legacy display-link path, input and keyboard-source calls, key/main-window cursor lookup and error paths, cursor bounds errors, layer/filter/sublayer recursion, and titlebar views.
19. Repeated debug snapshots and malformed display-link debug replies release both layer and frame snapshots; frame strong counts remain unchanged and every created native lease is released.

## Ownership fixtures

`scripts/check_macoswindow_ownership.py` rejects use after consuming a native owner, `MacWindow`, task, shared window state or native-view lease. It also rejects moving a native owner or whole window while a direct live borrow remains. Each negative fixture must fail for the expected ownership diagnostic on its exact marked line; an unrelated parser/type error does not count as success. The positive control uses real borrows, explicit owner clones, weak upgrade and the retained native handle.

The initial borrowed-return handle experiment was accepted incorrectly by the pinned checker. That experiment was replaced with an actual owning `WindowHandleLease`; it is documented as a compiler limitation, not counted as a passing borrow rejection. Returned owner-array cleanup also needs the supported explicit consuming-parameter lowering described in `macos_window_compiler_limitations.md`.

## Artifacts and limits

Reproducible commands are in `macos_window_adapters.md`. Machine-readable source data is in the upstream, inventory, translation-map, selector-registration and comment-ledger JSON files. `macos_window_ownership_validation.json` contains the exact diagnostic locations and outcomes. Local build evidence is under `build/macoswindow/` and `build/sanitizers/macoswindow_behavior_test.log`; build outputs are not repository deliverables.

AddressSanitizer leak detection is disabled for V's documented standard-library GC allocation policy; this is not an allocation leak audit. The pinned compiler leaves some value-only temporary arrays and escaped ordinary data to default GC, separately from the repaired native-owner snapshots. Native object/state lifetime is separately verified with exact strong counts and release callbacks. The tests establish the translated control flow and ownership behavior for the exercised paths; they are not a macOS GUI integration run. Cocoa, Metal, accesskit and other external services still need the real native bridge described by the adapter contract. Missing production adapters return errors.
