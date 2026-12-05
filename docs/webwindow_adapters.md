# Web window translation and native adapter contract

## Source and implemented behavior

`webwindow` translates rank 371, `crates/gpui_web/src/window.rs`, from Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb` (blob
`dd5aba33982304cada3df4c808c68e10f720d40f`, Apache-2.0). The primary translation
covers production lines 1–1054, all 82 named functions, their local closures, and
all 68 comment tokens. `docs/webwindow_translation.json` maps every function and
comment to its implementation. The comments remain beside the corresponding
fields and control flow.

The module implements canvas creation and its error boundaries, renderer/IME/
viewport setup, resize observers, device-pixel and Safari geometry, maximum
texture clamping, scale changes, synchronous presentation after resize, deferred
drawable-size application, requestAnimationFrame scheduling, callback
registration, visibility/activity/fullscreen tracking, appearance changes,
viewport notifications, text-input focus, software-keyboard restoration, platform
properties and window destruction. Unsupported browser operations retain the
source's no-op, warning or absent-result behavior.

Native DOM, JavaScript, WGPU and neighboring GPUI modules are not linked into this
standalone translation. Their typed `Host` functions are explicit integration
boundaries, with panic defaults identifying unconnected adapters. No local resize,
event callback, keyboard, frame scheduling or destruction branch is replaced by
a success stub. Native integration must supply the contracts below before this
module can operate a browser window.

## Owned native values and shared state

`NativeHandle` owns a real `sync.arc.Arc[NativeLease]`; cloning increments the
strong count, `downgrade` produces a real weak reference, and releasing the last
strong owner calls the native release hook exactly once. Empty handles represent
absent optional native objects. A native lease can own explicit `WindowClosure`
captures and dependent native objects through `native_callback` and
`native_handle_with_owners`. This makes the lifetime of browser closures and GPU
surface ownership observable without hidden captured V closures.

`WindowRef` translates `Rc<WebWindowInner>` with a real `Arc`. Private shared state
and short lock scopes translate Rust's `RefCell` and `Cell` access. The browser
integration remains event-loop driven: these locks protect state access rather
than changing callback execution order. User callbacks run with the callback and
input-handler locks released.

The callback slot is removed before invocation and restored afterwards. A
recursive call made while that slot is empty is absent. A replacement installed
during the call is destroyed when the original callback is restored, matching
this Rust implementation. An input-handler operation uses the same procedure.
`CallbackResult` carries the complete local result set: unit, dispatch result,
boolean and optional window-control area. The missing-module generic input
handler result crosses the boundary as an owning native value plus an explicit
presence discriminator. A registered close callback remains an owning capture;
window destruction does not invoke it, as in the source.

Browser closures use strong captures for RAF, resize, DPR, visibility, fullscreen
and appearance. Safe-area and delayed keyboard callbacks use weak captures. The
frame waker is also weak. Successful upgrades move into named consuming helpers
so that their temporary strong owners are released after invocation.

`WebWindow.drop` cancels a pending RAF before freeing its closure, clears the
stored RAF function so an outliving waker or inner reference cannot reschedule,
disconnects both observers before releasing their callbacks, removes the DPR
listener to break its strong reference cycle, removes the canvas and IME input,
clears the active-window value, and marks the shared lifecycle closed. All owned
fields then release. Repeated explicit release is harmless.

Native handle views use explicit apostrophe lifetimes:
`NativeHandle.borrow['a]` returns `&'a NativeLease`, and
`WebWindow.window_handle['a]` returns `WindowHandle['a]` tied to its window. The
raw-window-handle boundary is a borrowed canvas view; it does not create an
unchecked pointer or extend the owner lifetime. The source's always-present
`display` and frame-waker results return owning handles directly.

## Host requirements

| Host group | Required native behavior and ownership |
| --- | --- |
| Document, body and element operations | Return a new owning handle or an empty handle for absence. `create_element` and `as_canvas` preserve their error boundary; `as_canvas` consumes its element. Styling and append hooks borrow their inputs only for the call. |
| Native error values | `IError.msg()` must already contain the source representation: JavaScript errors use the original `JsValue` debug formatting; viewport errors use the alternate/full-chain `anyhow` formatting. The V implementation adds the exact source prefix but does not reinterpret or truncate that payload. |
| Renderer creation and GPU methods | `renderer_new` consumes the surface, retaining it for the renderer lifetime or releasing it on failure. Renderer operations borrow the renderer/scene. `renderer_atlas` returns a new owning clone; GPU specification values own their returned strings. |
| IME and viewport | Return owning native objects. Configuration calls borrow the provided configuration; the caller releases its owning argument afterwards. `show_virtual_keyboard` and `focus_ime_mirror` consume an owning `WindowRef`; adapters release or explicitly retain that reference. |
| Closure construction | `make_closure` consumes `WindowClosure` and retains all of its captures until the returned native closure is destroyed. Use `native_callback` or an equivalent owning bridge. |
| Callback invocation | Invoke `invoke_native_callback` with a consumed native clone. The executing callback remains owned while it unregisters/replaces its own DPR listener or schedules another frame. |
| Resize observers | Observer construction borrows the closure and retains whatever native ownership the browser requires. Disconnect precedes callback release. `ResizeEntry` preserves validity, device inline/block values and CSS content-rectangle values; invalid entries remain no-ops. |
| Event registration | `listen` consumes its target and closure. `register_event_listeners` is the sibling `WebEventListeners::register` boundary; it retains its own listeners and arranges the translated visibility, appearance and fullscreen registration methods along with the sibling module's other handlers. Its native handle releases those listeners. |
| Media-query listeners | Adding/removing a listener borrows its query and callback. `MqlHandle` retains both owners, removes the listener before releasing them and guards repeated cleanup. An unsuccessful query preserves the source's fallback or early return. |
| RAF and timers | Scheduling borrows RAF's native function and returns its request identifier or an error. RAF's invocation clears the stored identifier before user code runs. Timeout scheduling consumes the restore callback, retaining it until execution or releasing it on failure/cancellation. A delayed callback after window destruction is inert. |
| Logging and reflection | Reflection preserves absence, cast failure and descriptor-undefined distinctions. Logging borrows complete formatted messages. Visibility reflection failures default to visible, focus failures to active, and appearance failures to light. |

Floating-point CSS and DPR values use shortest ordinary decimal formatting with a
trailing `.0` removed. This preserves Rust `Display` for the source's number
strings, including very small CSS dimensions and large integral ratios rather
than introducing scientific notation. Rust's floating-to-`u32` saturation and
Safari's conversion/rounding order are implemented explicitly.

## Compiler boundary details

The ownership checks use the current unmodified V compiler, revision
`4399ee9ac51b7d200bcb90e54b2765259e325021`. No compiler patch or `unsafe` block is
used by this module.

The generated C for `drop_owned(handle.owners.pop())` omitted `Arc.drop` on this
compiler. `release_native_owner` therefore consumes that Arc and explicitly
calls its destructor. Opaque native function-pointer borrows also caused omitted
scope cleanup in a few paths; input operations/configuration and temporary
documents in title/fullscreen handling now use explicit consuming cleanup at the
same source scope boundary. Release counters and weak expiry validate the
resulting behavior independently of compiler acceptance.

Optional owning native values are represented by zero-or-one owning arrays.
Native closure captures are typed owner records. These choices avoid relying on
implicit ownership of erased closure environments or optional payload temporaries.
Test registry map entries are borrowed through named mutable helpers, avoiding
owned array extraction that would change the weak registry's ownership.

## Verification

The focused behavior file contains 21 groups covering native shutdown, canvas
styling/errors, constructor failures, optional observer failures, device-pixel
clamping and synchronous draw order, Safari rounding and zero-size behavior, DPR
rearming, callback and input-handler reentry, RAF retry/coalescing, visibility and
reflection fallbacks, document-driven fullscreen, appearance fallback, touch and
desktop keyboard behavior, weak delayed callbacks, viewport errors, native result
ownership, decimal CSS formatting and outliving frame wakers. Every group with
native owners checks release counters; delayed callbacks and window shutdown also
check real weak expiry. These 21 groups have passed both the normal ownership build and ASAN/UBSAN.

Three imported negative fixtures passed, rejecting a moved native handle, moving a directly
borrowed handle, and escaping a local native lease borrow. The imported positive
control passed native clone counts, borrowing while owned, last-owner weak expiry
and the public browser-controls result. Exact diagnostics and the final normal /
ASAN / UBSAN result are recorded in `build/webwindow_validation.json` by:

```sh
TMPDIR="$PWD/build/tmp" \
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
python3 scripts/validate_top400_after300_batch9.py ../zed-source \
  --module webwindow --sanitizers --output build/webwindow_validation.json
```

The validator compiles every production declaration with `-ownership -nocache -b
c -cc gcc -gc none -no-parallel -W -no-skip-unused`. Test/fixture builds additionally
use the recorded `-enable-globals` override for a native-only test registry;
production and combined builds do not enable globals. Test lookup tables retain
weak references, so they cannot keep a native capture or window alive. ASAN uses
`detect_leaks=0`; the explicit native release and weak-expiry checks cover native
ownership behavior that this sanitizer setting alone would not establish.
