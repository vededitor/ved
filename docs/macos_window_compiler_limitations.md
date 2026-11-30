# Ownership lowering for the pinned compiler

This module uses unmodified V commit `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4` with `-ownership -enable-globals -nocache -no-parallel`. The limitations below describe observed compiler behavior, not intended language rules. No compiler patches, `unsafe` ownership bypasses or disabled ownership checks are used.

## Ordinary functions with explicit receivers

The previous translation batch demonstrated missing local/parameter cleanup and owning return metadata on imported-module methods. This module uses ordinary functions with explicit borrowed `&WindowRef`, `&Runtime`, or mutable state parameters. `Clone`/`Drop` methods are thin required hooks forwarding ordinary functions; their exact native-resource counts are covered by runtime tests. The source map records the public function plus helpers for split bodies and continuations.

## Owning optional values and map lookups

The pinned compiler's extracted owning `Option` fields and conditional owning map lookups can alias and destroy the underlying value. Missing owning values are therefore represented by zero-or-one arrays. All source option branches remain explicit, including optional results with a present-but-empty payload. Ordinary copy-valued optional enums/ranges/geometry remain V options. Native leases are cloned only when a new independent owner is required.

## Self-spread reassignment destroys retained fields

`request = Request{...request, state: [value]}` on an owning aggregate prematurely destroyed an unchanged prompt sender and owned string. The first prompt test failed inside `Arc.clone` because the sender's inner pointer had already been cleared. A narrow independent reproduction verified that replacing the spread reassignment with `request.state << value` preserves a strong count of two during a clone, returns to one afterward, and releases the final native probe exactly once. The module mutates only the request's owning state array instead of rebuilding the same owner with a self-spread.

The reproduction is `macos_window_ownership_repros/request_spread.v.txt`. Copy it to a temporary `.v` file; compile once with `-d old_shape` to observe the pinned defect and once without it for the supported append form. It uses the real Arc and Drop implementation.

## Shared fields need explicit final-owner cleanup

An Arc-owned core containing `state shared WindowState` did not automatically release the shared field's owning descendants. A narrow probe with one native owner showed a missing release without an explicit core destructor and one release with it. `WindowCore` therefore explicitly clears every owning state field under the shared lock and drops its atomic closed flag and runtime in its final-owner destructor. The shared storage allocation follows the standard library's GC policy; native/resource release is deterministic.

The standalone probe is `macos_window_ownership_repros/shared_state_cleanup.v.txt`. This lowering handles native owners, input/callback owners, weak task captures, accessibility adapters and renderer/frame resources. The true scope-exit test verifies final release rather than relying on an explicit cleanup-only test.

## Returned owner-array snapshots

Generated C omitted cleanup for a named `states := upgrade_window_state(weak)` result that was only borrowed or inspected before return. This retained one Arc and made a weak-upgrade assertion itself prolong the tested window lifetime. The same emitted-C omission affected native screen/view/container snapshots, traffic-light button groups, frame callbacks, input contexts, cursor windows, drag pasteboards, layer trees, constructor content/main/sheet snapshots and attributed substring results. The direct native-resource holders were repaired with explicit consuming boundaries, and tests compare every created native lease with its final release across successful and failed native calls. Calling `drop_owned(states)` on this exact result produced a spurious use-after-move diagnostic for `states[0]` at the consuming call.

The supported form passes the fresh result directly to a consuming ordinary function. That function explicitly consumes its owned array parameter with `drop_owned`; fallible continuations use a deferred consuming call, so normal, empty and error paths release the snapshot. An ordinary parameter without this explicit consuming call also omitted cleanup. For multiple independently owned arrays, an explicitly owning aggregate and a consuming wrapper around a borrowed body avoid the observed duplicate cleanup from combined deferred drops. The cursor key/main-window snapshot uses that aggregate shape. This preserves the source's temporary upgraded owner until the callback completes. Consumer helpers are not substitutes for the weak check: failure still returns without running a callback.

## Returned borrowed native handle

The original translation tried a lifetime-parameterized `WindowHandleView['a]` containing `&'a WindowRef`. The negative fixture obtained it from `&window.state`, consumed `window`, and then read the view. The pinned checker accepted that misuse despite the explicit lifetime declaration. This API was removed, rather than marking the unsupported rejection as a passing test.

`window_handle` now returns a `WindowHandleLease` containing a real retained native-view owner. The handle stays valid independently of the original window. Its move is checked, and the runtime test closes/drops the window while retaining the lease, verifies the view remains alive, and then verifies exactly one final view release when the lease leaves scope. Direct live borrows of native owners and whole windows still have exact-line negative checks.

## Validation interpretation

The native shared build uses `-no-skip-unused` to compile every production body. A shared build without that option is not a complete-body check. Focused behavior tests exercise native ownership, weak expiry, callback reentrancy, sender cancellation and teardown error paths. The ownership script requires the intended diagnostic at the exact misuse line and rejects unrelated compiler errors; a valid borrowed/cloned/retained-handle control must compile. The GCC AddressSanitizer run checks invalid accesses and frees, and its wrapper rejects V guarded duplicate-free diagnostics. Leak detection is disabled only for the documented standard-library GC allocation policy; native owner lifetime is checked separately with exact release counters.

### Allocation-audit boundary

`ASAN_OPTIONS=detect_leaks=0` is not an allocation leak audit. The pinned compiler also leaves some value-only temporary arrays and escaped ordinary data to V's default GC; these are distinct from native leases with required release callbacks. A `-gc none` sanitizer pass checks invalid memory access and invalid freeing, while exact creation/release counters separately prove the exercised native owners are balanced. This translation does not claim zero heap allocation leaks under `-gc none`.
