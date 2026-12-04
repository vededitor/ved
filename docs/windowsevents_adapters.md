# Windows event dispatcher: ownership and native contracts

`windowsevents` translates rank 189, `crates/gpui_windows/src/events.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 1857 production lines, 75 functions and 108 actual comment tokens are included. There is no trailing inline test module to exclude. The source comments are retained in `source_comments.v` with their original line numbers.

## Local behavior

`Window.handle_msg` keeps the source Win32 message switch, each handled/default-procedure outcome, eager mouse activation, double-click treatment, and validation-number checks. `handle_keydown_msg` remains a separate public entry point because the original file exposes it to the platform's earlier keyboard dispatch rather than adding it to this switch.

The V code executes the window move/display-center checks; minimum track-size calculation; minimize/restore callback transfer; resize failure invalidation; DPI/maximized work-area geometry; custom-titlebar client adjustment and resize hit testing; parent reactivation and close routing; system-theme changes; cursor visibility policy; and paired nonclient control buttons. It also performs synthetic mouse-move suppression, pressed-button priority, coordinate scaling, click-count routing, wheel axis/sign selection, key-up handling, modifier/capslock deduplication, surrogate pairing, UTF-16 validation, dead-key and modifier-sensitive character preference, IME caret placement, composition/result insertion, and the unconverted-text cursor-adjacency check.

The cross-window draw coordinator, forced-render recovery, direct-manipulation event sequence, frame-signal transfer, callback restoration, IME enable update, and paint-region validation all execute in V. Native focus/display/visibility notifications create an owned `DeferredTask`; `run` performs the source closure locally when the foreground executor delivers it. Visibility is read at delivery and duplicate final states are suppressed. `run` is idempotent so a bridge cannot accidentally deliver a queued notification twice.

## Ownership and reentrancy

`Window` is an `IClone` owner of `sync.arc.Arc[windowsevents.WindowCell]`, corresponding to Rust's `Rc<WindowsWindowInner>`. The shared draw coordinator and cursor/device flags use genuine Arcs. Atomic flags preserve the original shared state; V's sequentially consistent atomic operations are stronger than the Rust relaxed/release operations. Entry points and callback delivery retain the original UI-thread contract.

The window cell has an ordinary owned payload and a private mutex initialized at its final allocated address. There are no owning `shared` fields. Lifetime guards borrow that payload, unlock in `Drop`, and are explicitly released at every exit. No state mutex spans a user/native callback, accessibility provider conversion, IME call, renderer operation, or callback-resource release. A draw guard holds an explicit lifetime borrow of the coordinator and resets its drawing flag on success, failure, or an absent frame callback.

Each mutable callback is an owning native-resource closure. The dispatcher moves the callback out before invoking it, and restores it afterward, including on a missing-dependency error. A reentrant event therefore sees the same temporarily absent callback as the Rust `Cell::take` implementation. If callback code installs a replacement while running, restoration replaces and drops that temporary replacement, matching `Cell::set`. Close callbacks are taken once and are not restored. Minimize/restore transfers the actual frame-callback owner.

`InputHandler` uses the same take/restore rule. The two source generic callback helpers are specialized to their actual call sites: ordinary input-handler operations and the two-step selected-range/bounds query with the captured scale factor. Both steps and coordinate calculation remain in V. An absent handler is distinct from an operation whose optional selection/bounds is absent.

`ImeContext` is `Owned` and has an idempotent `Drop` that calls `ImmReleaseContext` and releases its backend owner. It is never cloned. Its `deref` method returns an explicit lifetime borrow of the native HIMC value. Accessibility borrowing is represented by a private borrow flag, with try-borrow behavior for activation; the flag is released before raising events or converting a provider result, so native reentrant `WM_GETOBJECT` is permitted at the same point as Rust.

A deferred task owns a Window clone and therefore keeps all callbacks and native state alive until delivery or cancellation. Dropping an unrun task releases its owner. A backend must not retain arbitrary raw pointers to borrowed `Window`, `NativeCall`, `CallbackEvent`, or `InputRequest` values after the call returns.

## External dependencies

The missing modules and Win32 APIs are represented by typed contracts, with explicit missing-dependency errors. `Backend.call` receives `NativeCall` and returns `NativeReply`; its operations are individual SDK or imported-module operations, not replacements for source-local event algorithms.

| Contract | Required behavior |
| --- | --- |
| Win32 message/window APIs | Forward HWND/message/WPARAM/LPARAM and supplied flags. `def_window_proc` returns LRESULT in `integer`; successful native boolean/count results use the corresponding fields. |
| Pointer-backed SDK structures | `read_rect` and `read_calc_rect` copy the referenced RECT into the typed reply. `write_calc_top` writes the supplied top coordinate; `write_minmax` writes the supplied minimum tracking point. All geometry is calculated in V. |
| Monitor/display APIs | `monitor_from_window` returns the monitor handle in `count`; zero represents an invalid handle. `new_display` returns `found` and the imported display record. `monitor_info` returns `found` and the work-area RECT. |
| Coordinate/cursor/capture APIs | `screen_to_client` returns the transformed point. `set_cursor.other` is the optional HCURSOR encoded as zero/nonzero; `target` identifies the source window for bridge bookkeeping. Track flags and default hover time are supplied explicitly. |
| Keyboard APIs | `get_key_state` preserves the signed native value in `integer`; `get_keyboard_state` returns exactly 256 bytes. `to_unicode` receives the actual keyboard-state copy, scan code and flags, returning its signed result plus the initialized u16 buffer. V computes key-character filtering and modified/unmodified comparison. `get_keystroke_key` is the imported keyboard module helper; return `found`, key text and the modified modifier set. |
| IME APIs | `ime_get_context.count` is zero or a valid HIMC. The release operation balances every acquired context. For `ime_composition_query`, `index` is the GCS selector; `boolean=false` requests length/cursor, while `boolean=true` provides the zero-initialized destination and requested byte count. Return the signed native result in `integer` and the resulting bytes. UTF-16 decoding, composition dispatch, caret selection, and attribute checks remain local. |
| Imported renderer/click/system settings | Forward the renderer resize/device-loss/mark-drawable calls and ClickState update/system-update calls. Click update returns the new count in `count`. Border update returns the offsets in `size`. System settings update returns `found=true` and both wheel amounts if it updates them. |
| Direct manipulation and dispatcher | Forward update/scale/pointer calls. Drain returns the ordered imported input events. `receiver_next` returns `found=false`, `found=true,failed=true`, or an owning runnable handle. Execution borrows that live wrapper; its V owner is released after execution. The drain loop and input callback sequence are local. |
| Input handler | `InputHandler.call` implements the imported text-input methods for the supplied request kind. Optional range/bounds fields distinguish unavailable values. `accepted` answers the text-input query. The callback receives a borrowed Window for permitted synchronous reentry. |
| Accessibility | State owns an adapter handle. Focus update returns an optional event-set owner; getobject returns an optional provider-result owner. Raising/conversion runs after the private borrow flag is cleared. `a11y_into_result.integer` is the LRESULT. The bridge must preserve native ownership when converting or raising the borrowed wrapper. |
| Foreground executor | `Backend.defer_task` consumes the task and schedules its `run()` on the UI thread, after the current GPUI update. Keep its owner until delivery, or drop it on cancellation. The task contains the translated closure body. |

`NativeResource` stores the release context; its callback releases it once. `NativeHandle.raw` can hold an SDK identity separate from that context. For owning handles, the bridge transfers one retained native resource into the V wrapper; V Arc clones share that resource. Handles passed in raw WPARAM/LPARAM fields remain borrowed for the original call's lifetime.

The `Snapshot` constructor/setter represents state supplied by the untranslated window module. In particular, visibility observation uses `last_visibility=some(initial_visibility)` when registered, just as the window module's `on_visibility_change` method does. Wheel settings, display/border fields, fullscreen state and frame signals must reflect the corresponding imported state. Callbacks and input-handler owners are configured separately so snapshot updates cannot overwrite them.

Source calls that explicitly log and continue retain that behavior. A malformed adapter returning a short keyboard/IME buffer or an unaddressable length is rejected or treated as a failed native conversion; no undefined pointer read is attempted. Device-loss renderer failure remains a panic, as in Rust.

## SDK constants

The numeric constants were checked against Microsoft's published SDK headers, rather than inferred from message names:

- [WinUser.h](https://github.com/microsoft/win32metadata/blob/main/generation/WinSDK/RecompiledIdlHeaders/um/WinUser.h), blob `8680905507fffbb0161e96e12194e1bef95d242a`.
- [imm.h](https://github.com/microsoft/win32metadata/blob/main/generation/WinSDK/RecompiledIdlHeaders/um/imm.h), blob `377e71b8272a43b2b4cf965cc90490a6f797dbba`.

The GPUI private-message offsets are copied from the pinned Zed source. `constants.v` contains only the used values and these private offsets.

## Validation

The full production module is compiled with unmodified upstream V and `-ownership`, including unused functions. Focused Linux native-contract fixtures exercise actual translated V control flow, callback reentry/restoration, two-window draw exclusion and forced recovery, queued-window lifetime, geometry and hit-test branches, keyboard/IME rules, native context release, accessibility reentry, and exact callback/native owner release counts. AddressSanitizer runs the same cases. The fixtures do not claim native Win32 or UI Automation execution on Linux; connecting the documented native contracts remains platform integration work.
