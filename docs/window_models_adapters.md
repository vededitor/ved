# GPUI window models and ownership boundaries

This part translates production models from the pinned `crates/gpui/src/window.rs`: the initial helpers before `default_bounds`, and the window-handle, ID, and quad helpers after `impl Window`. The exact revision, hash, source inventory, and original production comments are recorded by `window_upstream.json`, `window_source_inventory.json`, and `window_comment_preservation.json`. This source is Apache-2.0.

`window_models_map.json` maps 140 production entries: 139 bodies and the `Focusable::focus_handle` trait declaration. Three conditional test-support helpers are explicitly excluded. `default_bounds` belongs to the core translation. The upstream trailing test modules are outside production scope.

## Owning state and shared identity

The V code is compiled with `-ownership`. Collections and captured payloads implement `IClone`; readonly accessors clone values before a later mutation removes or replaces the original. Registry IDs represent the source's `Rc<RefCell<...>>` and `Arc<RwLock<...>>` identities. The `App` owns the model registry in `cx.models`; copying a `WindowInvalidator` copies its registry ID, so both handles access the same dirty state.

The adapter executes on the native UI thread. It must serialize mutable access to the owning `App`, as the Rust window APIs do. A copied `App` is a separate captured snapshot, not a second mutable owner of the same native application. Calls that can reenter must observe published model state before running subsequent work. Invalidator wakers and notifications are ordered `HostEffect` records; the host must deliver them in order and may reenter only after the state update has been committed.

### Focus leases

`FocusHandle` implements `Owned`. `new` starts one lease. `for_id` and `retain(mut cx)` acquire another lease only while the count is nonzero. `release(mut cx)` releases exactly one lease, marks the value as no longer owning it, and appends a dropped handle only for the final one-to-zero transition. A weak upgrade validates both registry identity and liveness and cannot resurrect a zero-count entry. The application processes the dropped-ID queue as the external GPUI app does.

The source's strong `Clone` corresponds to **`retain(mut cx)`**. V's explicit `clone()` on a `FocusHandle` captures only a nonowning descriptor for copied dispatch trees and native tab-stop data. It deliberately does not increment a hidden count. A `Frame` or `TabStopMap` snapshot therefore neither acquires nor releases native focus ownership. The actual native tab-stop collection owns its references; adapters must maintain those leases separately. This distinction avoids treating generic data serialization or map cloning as ownership acquisition.

An acquired lease returned by `Window.focused`, a weak upgrade, or `for_id` must be explicitly released after use. The compiler's owned-value rules prevent accidental value duplication; the explicit release operation provides the context needed to update the correct shared registry. `FocusHandle.clone()` is never a replacement for Rust strong cloning.

`FocusId` ancestry queries inspect the rendered dispatch tree. Focused-ID queries first check that the focused registry entry is live, matching the source's temporary `focused()` upgrade without acquiring and immediately dropping a redundant lease. `FocusableEntity.focus_handle` calls the real external `Entity<V>::read`/view focus operation through `entity.focus_handle`, then acquires the returned ID. It does not manufacture a focus target.

### Arena scopes

`ArenaRuntime` is the state of one native UI thread, including the fallback arena, the current app-specific arena, and the scope depth for each arena. It is explicit instead of relying on unsafe native thread-local pointers. When a host interleaves multiple Apps on one UI thread, it must carry this same runtime between those App contexts. Creating an independent `current_arena` per App would lose the source's nested-draw protection.

`initialize_models` initializes the focus registry and arena identities. `ElementArenaScope.enter` increments the selected arena's depth and remembers the previous current arena. `exit` validates the entered identity, restores the previous current arena, balances the scope, and returns an `Owned` one-use `ArenaClearNeeded` token. Clearing that token checks that it belongs to the App's arena. The token cannot be reused.

Every draw path uses a V `defer` to call `scope.drop(mut cx, true)` if execution exits before `exit`; completed scopes ignore that second cleanup. This restores identity and balances depth on errors. An explicit unexited non-unwinding drop produces the source's diagnostic. A normal return without `exit` must not silently skip cleanup.

Actual element allocation and physical clearing belong to the external `Arena` module. `arena.begin_scope`, `arena.end_scope`, and `arena.clear` effects preserve their order and selected identity. The native arena must defer a nested clear while its scope depth remains nonzero, so an outer draw's live allocations survive. Model tests cover nested distinct IDs, restoration to the previous arena, same-arena deferred clearing, and idempotent error cleanup. Arena callbacks receive the actual selected ID and execute once; unavailable thread storage fails explicitly.

## Frame and input algorithms

`Frame.hit_test` walks front-to-back, clips each hitbox to its content mask, stops at a full mouse blocker, and fixes the hover prefix at the first scroll-permitting mouse blocker. IDs behind that prefix can still handle scrolling. Pointer capture overrides keyboard hover suppression; ordinary keyboard modality suppresses hover styling. Window-wide cursor requests terminate the reverse cursor fold exactly as in the source, including when a more recent hovered request has already been encountered.

`Frame.finish` transfers only previously stored element-state keys that were accessed by the new frame. The readonly clone followed by deletion is the owning V equivalent of removing the entry from the prior map and inserting it into the new map. Unaccessed old state remains in the old frame until it is cleared. Captured frame snapshots retain their own values. `Frame.clear` intentionally keeps `window_active`, as the source does.

Production frame owners call `clear_with_callbacks(mut cx)`. It releases each stored mouse, key, modifier, and action callback reference before clearing the frame. Listener fields are emptied during release so cleanup is idempotent. A cached mouse-listener move leaves `None` in the old frame; native dispatch-subtree reuse reconciles callback multiplicities before and after the operation so copied listeners retain additional references while moves do not. Delegating wrapper callbacks retain the delegated closure until the wrapper's last owner is dropped. Captured `Frame.clone()` data is nonowning metadata for callback IDs and must not be explicitly released as another frame owner. The render frame swap transfers ownership by clone-and-replace, without retaining an extra callback lease.

The same owning clear drops each remaining native element-state box or releases its native entity lease through the renderer's `drop_element_state` adapter. State already transferred by `Frame.finish` is absent from the old frame and is released only by its new owner. Plain serialized V values require only ordinary V destruction. Captured snapshots of native handles are descriptors and do not represent another destructor obligation.

Remaining `Some` input handlers are released after element states, callbacks, and scene state, matching the source's destruction order. Handlers moved into reused paint ranges or installed on the native platform leave `None` in the old frame and are not released by that clear. The input adapter removes an exclusive callback record when its handler is released while preserving records still needed by an installed native owner.

The renderer supplies the `Scene`, `ElementStateBox`, geometry, tooltip, and deferred-draw data. The input module supplies dispatch-tree and tab-stop snapshots. Native Scene realization, keymap matching, and native tab-stop ownership remain external; source-local traversal and retention execute in V.

## Clock and task lifetime

All translated `Instant` and `Duration` values use signed 64-bit nanoseconds from the same monotonic native clock. A host must not mix wall-clock samples with these values. The valid range is limited to signed 64-bit nanoseconds. Runtime intervals must be nonnegative, as Rust `Duration` values are.

`FramePacer` implements the one-millisecond early tolerance, bounded quarter-interval delivery correction, and cadence restart after a larger delay. `minimum_frame_interval` chooses the longest eligible interval; the core adapter supplies the exact serious-or-critical thermal and low-power predicates. `InputRateTracker` keeps the inclusive rolling boundary, the source's truncated millisecond rate calculation, and its one-second sustain period.

Pending-input timeout status computes a saturating remaining duration. Pausing cancels the replaced timer; rejecting a second pause cancels the unused replacement subscription. Resuming the matching owner cancels the old release subscription. A wrong-owner or already-running resume cancels the newly created timer and keeps the existing state. These cancellation effects represent Rust drops of native `Task` and `Subscription` objects, rather than leaving orphaned callbacks alive.

## Window and element identities

`WindowId` and other opaque slotmap keys are stored as their `u64` representation. Window handles preserve the declared native type key and type name. Construction does not validate the current root; downcast checks the declared type. Reads and typed updates inspect the current live `CoreHost.window_roots` descriptor and reject a missing window or a changed root type.

`WindowHandle.read` returns a borrowed native entity descriptor after validation. `WindowHandle.entity(mut cx)` additionally acquires an owned native entity lease. `NativeEntitySnapshot` implements `Owned`; its `clone()` creates nonowning metadata, `retain(mut cx)` emits the native `entity.retain` operation and returns an owned lease, and `release(mut cx)` emits one corresponding `entity.release` operation. Releasing a descriptor or an already released lease does nothing. `Window.root` similarly retains the returned entity, and replacing the root retains the new view for the window and releases the previous window-owned view; the builder's returned lease belongs to its caller.

Arbitrary concrete view payloads remain owned by their native entity module. Reading or updating those payloads uses `app.read_window_root` or `app.update_window_root` with a registered callback identity. The native adapter must atomically borrow and revalidate the actual window/root before invoking that callback exactly once. `AnyWindowHandle.update` forwards the real external update operation. `is_active` uses the actual native sample and returns no value for a closed, borrowed, or failed window.

Raw platform window and display handles are returned only by required native adapters. Their lifetime is managed by the host for the duration of use; no fake integer handle or synthetic success substitutes for the platform operation.

Element IDs retain every tagged source variant, including nested named children, code locations, UUIDs, opaque 20-byte IDs, and negative-i32-to-u64 conversion. Strings and paths are owned V values. `ElementIdStack` caches length-prefixed canonical prefix keys, so string punctuation or variant combinations cannot collide. This preserves tagged equality and prefix reuse without claiming byte compatibility with Rust's external `PathHash` or `Hasher`. These canonical keys are internal map identities, not an external wire format.

`PaintQuad` constructors reproduce transparent defaults, one-pixel outlines, border style, bounds, and explicit replacements. Builder setters use `with_...` names to distinguish them from data fields in V.

## Validation

`gpuiwindow/models_test.v` exercises cadence deadlines, thermal/power selection, rate boundaries, timer/subscription cancellation, ID display and path retention, shared invalidator state, focus lease counts and weak resurrection prevention, focus ancestry, hover/scroll occlusion, cursor folding, retained element-state transfer, callback ownership across old and reused frames, nested arena identity and cleanup, typed window-handle validation, required native operations, and quad defaults. Native callbacks in tests are explicit fixtures; production code reports missing adapters.
