# Windows platform: ownership translation and native adapters

## Source and scope

This module translates `crates/gpui_windows/src/platform.rs`, rank 170 in `top200.txt`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb` (Git blob `8145ae9612eeef67d480579fb29a313cd0ed62de`). The production scope is lines 1–1933: all 113 functions, including the two screen-capture feature methods and the native window procedure. The trailing inline Rust test module at lines 1934–2060 is excluded from the production count.

`windowsplatform_translation.json` maps every source function to executable V symbols. The exact 92 production comment tokens are retained in `windowsplatform/source_comments.v`, with their source line numbers. The PowerShell restart script is retained in `tasks.v`. Independent V behavior tests exercise the translated algorithms and ownership; they do not claim to execute Windows APIs on the Linux validation host.

## What executes in V

The module implements platform construction and destruction; creation-context transfer and weak window userdata; initial and requested windowing transitions; window tracking and active-window lookup; callback removal, invocation, replacement and restoration; keyboard accelerator routing; system power and shutdown messages; and the complete foreground task drain, including its ten-millisecond budget, one paint message, input draining, wake repost and second queue pop after clearing the wake flag.

The vsync worker, device-loss short circuit, invalidation reset, presentability transitions, frame-signal record/discard decision, redraw scheduling, recovery delays and synchronous broadcast order are local V logic. Native dialog option selection, cancellation handling, result iteration, filename decoding, Explorer fallback, credential size checking, UTF-16 conversion, restart argument quoting, menu conversion and jump-list state updates are also local. Each executor closure is represented by an owned `JobPayload` and the corresponding branch of `execute_payload`.

Methods that are no-ops in the pinned source remain no-ops: `activate`, `hide` and thermal-state callback registration. The latter still consumes and releases its callback. `hide_other_apps` and `unhide_other_apps` retain the source's unimplemented panic. The auxiliary executable and URL-scheme methods retain their explicit unimplemented errors. These are source behavior, not silently successful native placeholders.

## Ownership model

| Rust owner or borrow | V representation |
| --- | --- |
| Outer `WindowsPlatform` | Non-clonable `Platform` implementing `Owned, Drop` |
| `Rc<WindowsPlatformInner>` and its weak userdata | Real `sync.arc.Arc[windowsplatform.InnerCell]` and `sync.arc.Weak[windowsplatform.InnerCell]`, wrapped by `Inner`/`WeakInner` |
| `Arc<RwLock<SmallVec<TrackedWindow>>>` | `WindowCollection`/`WeakWindows`, ordinary owned `WindowsData`, and `sync.RwMutex` |
| `RefCell` state | Ordinary owned payload plus a private mutex and a non-clonable lifetime guard |
| `Arc<AtomicBool>` | `Flag` over an actual Arc allocation and `sync.stdatomic` operations |
| COM, executor, frame-signal and other imported owners | `Object`, an Arc-backed native lease whose final release invokes `NativeResource.drop` |
| `&str`, `&Path`, byte slice, and optional borrowed suggested filename | `&string`, `&NativeString`, `&[]u8`, and `?&string`; deferred jobs own explicit copies |
| Owned task/future and detached task | `Task`, owned result cell, cancellation flag, owned `Job`, and scheduling lease; `Task.detach` consumes the task |
| Power request and retained reason pointer | `PowerRequest` owns the original UTF-16 allocation until `PowerClearRequest` and `CloseHandle` finish |

All Arc and Weak type arguments are fully qualified. No owned payload is stored in a V `shared` field. Mutexes are initialized after their cell reaches its final Arc allocation. Guards carry explicit apostrophe lifetimes and unlock explicitly at the intended boundary. `Object.native_handle['a]()` returns a checked borrow tied to the object's lifetime; it does not create an unowned native pointer.

The window registry uses real read/write guards. Native lookup, presentability, redraw and window-broadcast loops retain a read guard, matching the Rust `read()` scope; writers cannot remove or reuse a tracked handle during those operations. Recovery releases its first registry read guard before the 200 ms delay, then acquires a fresh one for force-update. Multiple readers remain possible during synchronous window dispatch. The externally available `snapshot()` is for inspection and is not substituted for those production lock scopes.

Dropping the platform signals vsync to stop and never joins the worker. The worker may be blocked in a synchronous message to the UI thread; it releases its own device reference when it exits. The atomic operations use the stronger sequentially consistent operations exposed by the V standard library. The source's acquire/release and relaxed behavior is preserved without weakening synchronization.

Callback slots move their owner out before invoking user code. The original callback is restored afterward, including an error from the typed callback bridge. If the callback installed a replacement in its slot, restoration drops that replacement, as the source `Cell.set(Some(original))` does. Callback invocation does not hold the mutable inner-state mutex.

Explicit cleanup is used at native-reply, callback-event and task boundaries where the current compiler can omit implicit cleanup of a borrowed or partially inspected aggregate. Device recovery replaces the owned one-element device slot through `mut []Object`, avoiding erroneous generated destruction of a reassigned `mut Object` parameter. This retains the old-device release and replacement-before-broadcast order. The compiler is unmodified; exact native release counters and address/undefined-behavior sanitizers validate these paths.

## Native adapter contract

`Backend` is the only external dependency boundary. Its default operations return a named missing-dependency error, or panic for native callbacks whose signature cannot carry a result. A nonzero `NativeResource` requires a real release function. A zero-id `NativeResource{}` is a valid empty lease for dependency-free ownership examples.

`NativeOp`, `NativeCall` and `NativeReply` describe individual imported operations. They must not be implemented by delegating the translated local loops or decisions back to Rust. Owned object outputs belong in `NativeReply.objects`, windows in `windows`, and wide paths in `native_strings`. Status-only operations return no owners. A native handle's lease must own all dependencies needed by its release function; borrowed request storage may not be retained past the call unless explicitly described below.

The special callbacks have additional requirements:

- **`create_window`** receives a `PlatformWindowSpec` selected in V: `WS_EX_TOOLWINDOW` (`0x80`), class `Zed::PlatformWindow`, zero style and dimensions, and no parent/menu/instance. It creates the hidden top-level window and invokes the local `window_procedure` synchronously for `nc_create`, borrowing the supplied creation context. It must not independently construct the inner state. Top-level behavior is necessary for system broadcasts even when no editor window exists.
- **Window userdata hooks** install an owned `WeakInner`, clone it for lookup, and atomically clear/return the owned weak reference for destruction. `window_procedure` performs creation, weak upgrade, dispatch, default handling, and `nc_destroy` cleanup. The actual C/Win32 ABI shim must abort on an escaping V panic, matching the Rust debug unwind barrier.
- **`spawn_vsync`** consumes the worker and runs its V `run()` method on the `VSyncProvider` thread. The adapter owns that worker until termination. It must not join the thread during platform teardown.
- **`schedule`** receives a `WeakJob` and a foreground/background queue choice, and returns an owned cancellation/scheduling lease. The task retains the strong job owner. Execution upgrades the weak job and calls the local `Job.execute()`. Cancellation prevents queued work from starting. **`detach`** takes ownership of both the strong job and scheduling lease until completion. A queue wrapper should move a job out of an owned slot before invoking and dropping it; it must not double-drop a partially moved field.
- **`recover_devices`** implements the imported retry helper and calls the supplied V device factory. The V factory supplies the creation error context; the V recovery function performs replacement, delays and synchronous notifications.
- **`power_create`** receives reason-context version `0`, simple-string flag `1`, and a borrow of the original NUL-terminated UTF-16 array. The Windows request retains the array's backing pointer. The adapter must use that allocation directly and must not replace it with a temporary copy. The allocation remains valid through clear/close on normal destruction and close after `PowerSetRequest` failure.
- **`show_dialog`** implements the imported owner-window/executor integration and invokes `DialogRequest.run` with the selected native owner. The open/save algorithms remain in V. Owner objects are retained by the pending job and released on cancellation or completion.

`NativeCall` ownership is transferred into the call wrapper, then borrowed by the native callback. A native API that retains a callback, object or other request member must clone or otherwise retain its lease explicitly. The wrapper releases the temporary request on every return path. Platform callbacks and inner state remain subject to the source's UI-thread affinity; the adapters must marshal native messages and executor work accordingly.

### Encoding, statuses and native allocations

`NativeString` contains UTF-16 code units, including unpaired surrogates. Windows paths and process arguments are not forced through UTF-8. Restart quoting preserves every code unit and implements Windows argv backslash/quote rules. Credential usernames and file-dialog display names use strict UTF-16 decoding, as the source conversions do. The explicit lossy conversion is used only where the source calls a lossy path/display conversion.

`FailureKind.not_found_hresult` is the credential-read missing-entry case; `cancelled_hresult` is the dialog cancellation case. Explorer's fallback checks `file_not_found_raw`, corresponding to raw error code 2, and does not conflate it with an HRESULT-normalized value. Package identity reports `insufficient_buffer` or `no_package` through `NativeReply.status`.

Credential-read replies own an allocation lease that calls `CredFree`. Both absent pointers decode to empty values, and username decoding failure still frees the allocation. The SDK credential blob limit is 2560 bytes (`5 * 512`); oversized writes fail before scheduling. Generic credentials use type 1 and local-machine persistence 2. These values are defined in Microsoft's [Win32 SDK wincred.h](https://github.com/microsoft/win32metadata/blob/main/generation/WinSDK/RecompiledIdlHeaders/um/wincred.h).

Shell display-name replies own their COM-task allocation lease. V releases those allocations after copying the decoded path, including decoding failures. This makes native allocation lifetime explicit rather than reproducing an incidental raw-pointer leak on a conversion error. Standard cursors and the shared icon are raw borrowed handles, not independently destroyed leases.

## Validation and limits

The final manifest records the exact compiler revision, commands, gate outcomes and SHA-256 values. Production validation uses current unmodified upstream V with ownership checking and compiles every body using `-no-skip-unused -shared`. The focused suite has 17 groups covering pure UTF-16 rules, power-request pointer lifetime, construction failures, callback reentrancy/restoration, weak userdata, headless transitions, vsync/recovery, registry read-lock scope, foreground fairness/race handling, shutdown, deferred restart/cancellation, credentials, dialogs, menus, notifications, cursor handling and native getters.

Every fixture-owned native resource and callback has an exact final-release assertion. The sanitizer gate uses `-gc none`, AddressSanitizer and UndefinedBehaviorSanitizer. LeakSanitizer is disabled because the V runtime and test harness have process-lifetime allocations; resource retention is checked independently through the exact counters. These tests validate the translated logic and ownership against typed native fixtures. An actual Win32/COM binding and a Windows runtime integration run remain external integration work.
