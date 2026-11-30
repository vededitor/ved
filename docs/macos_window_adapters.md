# macOS window translation and native attachment

`macoswindow` translates rank 52, `crates/gpui_macos/src/window.rs`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The source crate declares Apache-2.0. The V files preserve that license and identify this modified translation. Exact source and license references are recorded in `macos_window_upstream.json`.

## Scope and traceability

The production section is Rust lines 1–4337. All 206 production function bodies are mapped, including `unsafe`/`extern "C"` functions and callback closures. The nested test-support `render_to_image` body and trailing inline test module are excluded. All 289 production comments are preserved verbatim in `macoswindow/source_comments.v`, including source-line markers. Every one of the 428 production macro invocations has a source-line/name record and executable V destination in `macos_window_translation_map.json`.

The native registration table preserves 72 source `add_method` statements. The common window builder registers its methods for GPUIWindow and GPUIPanel, producing 101 registrations across six native classes. `NativeCallback` enumerates all 55 distinct callback bodies. `dispatch_native_callback` and `dispatch_window_callback` route every variant to its implementation. Native bridges must register the exact selector and ABI signature in `class_registrations()`; V function names are not Objective-C selectors.

| V files | Production responsibility |
| --- | --- |
| `registration.v`, `dispatch.v` | Classes, protocols, ivars, selector signatures and exhaustive native callback dispatch |
| `window.v`, `state.v` | Construction, screen coordinates, traffic lights, simple fullscreen, presentation options and teardown |
| `platform.v`, `tasks.v` | PlatformWindow API, callbacks, prompts, consumed foreground continuations and synthetic drag timer |
| `frames.v` | Display links, frame transactions, activation, resize, screen, fullscreen and close callbacks |
| `input.v`, `text_input.v` | Key equivalents, IME, mouse conversion, cursors, text ranges and replacements |
| `drag.v`, `native_views.v` | Native drag construction, lazy icons, file drops, blur/layer behavior and native tabs/views |
| `restoration.v`, `debug.v` | Restoration, archive filtering, accessibility, owned native handle and debug snapshots |
| `ownership.v`, `native.v`, `types.v` | Explicit owners, shared state, external contracts and safe callback extraction |

## External host boundary

Cocoa, Objective-C dispatch, Metal, accesskit, native-view management, display lookup and display-link implementations are external dependencies. They are represented by `Host.call`, `Host.schedule`, retained `NativeHandle` values and typed request/reply fields. The default host returns an error for every missing operation and executor. It does not simulate a successful native window.

`NativeCall.domain` selects Cocoa, renderer, display link, native views, platform, accessibility or clock. `name` carries the native selector or named sibling API. Typed fields carry geometry, numbers, strings, bytes, flags, scene data, input events, native object owners, callback owners, prompt senders and strong/weak state captures. `NativeReply` returns typed values and actual owned native leases. `WindowStyle`, `DragOperation`, `WindowAppearance`, cursors and callback identifiers are V enums: the bridge converts them to native ABI constants rather than casting V's logical representation to AppKit bits.

The bridge implements external primitives. Construction, fullscreen, traffic lights, callback extraction, IME, drag events, frame scheduling, visibility coalescing, archive filtering and teardown remain in V. There is no runtime Rust evaluator, source-body placeholder or `unsafe` ownership bypass.

A linked macOS Cocoa/Metal bridge is not included. Linux builds and deterministic tests execute translated logic through a native host fixture; they do not open an AppKit window on Linux.

## Ownership and UI-thread requirements

The source `Rc<Mutex<MacWindowState>>` becomes an `Arc`-owned `WindowCore` containing V `shared WindowState`. Reads and mutations take the appropriate lock. Strong and weak handles use real `sync.arc` owners. Scalar native IDs identify objects but do not replace their ownership. The final core owner explicitly clears owning fields inside shared storage because the pinned compiler does not destroy those descendants automatically. Native releases do not depend on garbage-collection timing.

`MacWindow` is consumed and cannot be cloned. Its scope-exit drop invokes the window destructor. Each native `windowState` ivar owns a `WindowRef`. The bridge stores an owning `StateIvar`, clears it before superclass deallocation, and never resurrects a dying object by acquiring a lease in `dealloc`. The exhaustive dispatcher borrows the callback receiver's identity and clears its ivar first.

`NativeHandle` owns a reference-counted `NativeResource`. Its host release function runs once when the final V strong owner disappears. Weak upgrade succeeds only while a strong owner exists. Object-returning host operations return real retained native owners; native callback object arguments hold explicit leases.

### Cocoa allocation and autorelease accounting

The source raw `alloc/init` obligation and bridge lease are separate. For native window and GPUIView allocation calls, preserve the original source `+1` and acquire an additional retained lease for the `NativeHandle`. Explicit GPUIView `autorelease` in construction and native-window `autorelease` in teardown balance the original allocation references. Final handle release balances only the additional lease. A source `Retained` result can transfer its returned `+1` into a handle where that is the API's contract.

The state retains native window/view leases, and native ivars retain state. Deferred teardown breaks the cycle: close is dispatched, state-held view/window leases are cleared, and the task's independent window lease remains alive through autorelease. The bridge releases ivars during actual native deallocation. No scalar identity substitutes for a live owner.

### Executor, callbacks and prompts

All native APIs and foreground tasks run on the macOS UI thread. `Host.schedule` consumes a `Task` and retains it until execution or cancellation; `run_task` consumes the captures. A rejected schedule means that no task was accepted or retained. Native calls complete synchronously. A host that defers an operation must retain the complete owning request, including leases, rather than only the target ID.

Ordinary foreground tasks retain `WindowRef` more strongly than Rust's raw native pointer plus closed-flag captures. This deliberate strengthening keeps state and bridge leases valid until queued work is consumed. Source closed checks remain on guarded continuations. Synthetic drag and native display-link callbacks use weak state and preserve generation, pressed-button and failed-upgrade checks. Frame wakers hold weak native frame-source leases. The host preserves UI ordering and the source's 16 ms timer delay.

Callback owners are removed under lock, invoked unlocked, and restored where the source restores them. Reentrant text commands observe the same taken callback/input-handler state. The close callback is consumed once. Reusable callbacks are restored before propagating a callback failure.

Prompt completion uses a shared atomic result with pending, canceled and answered states. Final sender cancellation changes only pending to canceled; completion changes only pending to an answer. Later completion cannot overwrite the first answer.

### Failure paths and native handle leases

Rust Drop cannot stop halfway through native cleanup. The V host is fallible, so `destroy_window` and `run_teardown` collect errors, attempt all remaining cleanup, and return the first error. Renderer/frame invalidation, delegate/input removal, close, lease clearing and autorelease are attempted even when an earlier native step fails. Scheduling rejection runs teardown immediately on the required UI thread. Native errors must accurately describe whether an operation occurred; a bridge that cannot release its own reference cannot be repaired with an ID placeholder.

The source borrowed window handle becomes `WindowHandleLease`, which owns the actual native view. The pinned compiler accepted moving the source window despite an explicit lifetime-parameterized returned view. That unsupported borrowed shape is not exposed. The lease keeps the AppKit object alive independently, and the ownership gate rejects using a moved lease.

## Reproduction

```sh
python3 scripts/record_macos_window_translation.py ../upstream/crates/gpui_macos/src/window.rs
../v/v_ownership -ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared -path "$PWD|@vlib|@vmodules" -o build/libmacoswindow.so macoswindow
V_COMPILER=../v/v_ownership bash scripts/test_macoswindow.sh
V_COMPILER=../v/v_ownership python3 scripts/check_macoswindow_ownership.py
V_COMPILER=../v/v_ownership bash scripts/sanitize_ranks_50_52_54.sh macoswindow
```

Use the pinned unmodified compiler and the shared batch guide's `TMPDIR`. The focused tests execute production behavior and exactly-once native release. `macos_window_compiler_limitations.md` records supported lowerings and narrowly reproduced compiler limitations.
