module windowsplatform

// Verbatim production Rust comment ledger. Source positions refer to the pinned
// crates/gpui_windows/src/platform.rs; executable translations are mapped in docs.

// Rust line 45
/// Whether the window was presentable at the last vsync. Only the vsync

// Rust line 46
/// thread uses it.

// Rust line 59
/// The windowing mode to start in, applied when `run` starts. Windowed when unset.

// Rust line 61
/// Set to stop the current `VSyncProvider` thread, which runs while windowed.

// Rust line 63
// The below members will never change throughout the entire lifecycle of the app.

// Rust line 64
/// Created with `headless()`: never windowed, and without a real text system.

// Rust line 71
/// Flag to instruct the `VSyncProvider` thread to invalidate the directx devices

// Rust line 72
/// as resizing them has failed, causing us to have lost at least the render target.

// Rust line 86
// The below members will never change throughout the entire lifecycle of the app.

// Rust line 96
// NOTE: standard cursor handles don't need to close.

// Rust line 98
/// Shared with each window so `WM_SETCURSOR` can read it directly.

// Rust line 100
/// Shared with each window to coordinate draws across windows on the UI

// Rust line 101
/// thread; see [`DrawCoordinator`].

// Rust line 143
// `PowerCreateRequest` retains a pointer into the reason string for the

// Rust line 144
// lifetime of the handle, so the UTF-16 buffer must outlive the request.

// Rust line 191
// A platform that can become windowed needs the real text system from the start: the app

// Rust line 192
// keeps the one it's created with.

// Rust line 217
// A hidden top-level window rather than a message-only one, since only

// Rust line 218
// top-level windows receive system broadcasts such as `WM_DISPLAYCHANGE`

// Rust line 219
// and `WM_ENDSESSION`, which the app needs even with no windows open.

// Rust line 391
/// Connects in the initial windowing mode, before the app finishes launching.

// Rust line 392
///

// Rust line 393
/// # Panics

// Rust line 394
///

// Rust line 395
/// Panics if DirectX can't be initialized, since the app can't start. Starts headless if this

// Rust line 396
/// process can't show windows, for example when started over SSH.

// Rust line 414
/// Creates the DirectX devices that windows draw with, and starts vsync.

// Rust line 422
/// Stops vsync and releases the DirectX devices. No window may be open.

// Rust line 425
// Not joined: the thread can be sending this thread a message. It exits after its

// Rust line 426
// next vsync, and drops its reference to the devices then.

// Rust line 486
// Hidden, minimized or cloaked windows may not

// Rust line 487
// paint until shown, so don't latch a signal.

// Rust line 504
// `Start-Process` accepts a single native command line, so quote each argument according to

// Rust line 505
// the Windows argv parsing rules before passing the complete string through the environment.

// Rust line 675
// Defer spawning to the foreground executor so it runs after the

// Rust line 676
// current `AppCell` borrow is released. On Windows, `Command::spawn()`

// Rust line 677
// can pump the Win32 message loop (via `CreateProcessW`), which

// Rust line 678
// re-enters message handling possibly resulting in another mutable

// Rust line 679
// borrow of the `AppCell` ending up with a double borrow panic

// Rust line 712
// todo(windows)

// Rust line 717
// todo(windows)

// Rust line 827
// The FOS_PICKFOLDERS flag toggles between "only files" and "only folders".

// Rust line 876
// SAFETY: self.handle is the platform window receiving WM_POWERBROADCAST.

// Rust line 914
// If the process has package identity, it's automatally granted an AUMID by the system.

// Rust line 920
// SAFETY: `identifier_utf16` outlives the call and is null-terminated.

// Rust line 999
// todo(windows)

// Rust line 1054
// CredWriteW rejects larger blobs with the opaque RPC error

// Rust line 1055
// 0x800706F7 "The stub received bad data", so fail with a clear

// Rust line 1056
// message instead.

// Rust line 1110
// ERROR_NOT_FOUND means the credential doesn't exist.

// Rust line 1111
// Return Ok(None) to match macOS and Linux behavior.

// Rust line 1122
// SAFETY: `CredReadW` succeeded, so this points to a valid `CREDENTIALW` until `CredFree` below.

// Rust line 1208
/// Calls `project` to project to the corresponding callback field, removes it from callbacks, calls `f` with the callback and then puts the callback back.

// Rust line 1268
// Broadcasts can be delivered while the app is mid-update, e.g. inside a

// Rust line 1269
// COM call, so report the change from the message loop instead.

// Rust line 1301
// Shutdown couldn't run synchronously, since the AppCell is already borrowed.

// Rust line 1302
// Windows may terminate the application as soon as we return from this handler, but if we post a WM_QUIT message now,

// Rust line 1303
// we may get to gracefully shut down the app before we're terminated by the OS.

// Rust line 1332
// we spent our budget on gpui tasks, we likely have a lot of work queued so drain system events first to stay responsive

// Rust line 1333
// then quit out of foreground work to allow us to process other gpui events first before returning back to foreground task work

// Rust line 1334
// if we don't we might not for example process window quit events

// Rust line 1345
// We need to process a paint message here as otherwise we will re-enter `run_foreground_task` before painting if we have work remaining.

// Rust line 1346
// The reason for this is that windows prefers custom application message processing over system messages.

// Rust line 1353
// Allow the main loop to process other gpui events before going back into `run_foreground_task`

// Rust line 1373
// Someone could enqueue a Runnable here. The flag is still true, so they will not PostMessage.

// Rust line 1374
// We need to check for those Runnables after we clear the flag.

// Rust line 1444
// The platform may have switched to headless while the device was being recovered.

// Rust line 1477
// SAFETY: notification was returned by RegisterSuspendResumeNotification.

// Rust line 1502
/// Flag to instruct the `VSyncProvider` thread to invalidate the directx devices

// Rust line 1503
/// as resizing them has failed, causing us to have lost at least the render target.

// Rust line 1505
/// Shared with [`WindowsPlatformState::draw_coordinator`] and every other window.

// Rust line 1590
// On some systems, the above call mysteriously fails with "file not

// Rust line 1591
// found" even though the file is there.  In these cases, ShellExecute()

// Rust line 1592
// seems to work as a fallback (although it won't select the file).

// Rust line 1735
/// Checks that this process can show windows in the session `environment` names.

// Rust line 1754
/// Whether this process's window station has a visible desktop. A service's, or an SSH login's,

// Rust line 1755
/// doesn't.

// Rust line 1765
// SAFETY: `flags` is valid for writes of the size passed.

// Rust line 1784
// Here we wait a bit to ensure the system has time to recover from the device lost state.

// Rust line 1785
// If we don't wait, the final drawing result will be blank.

// Rust line 1902
/// Copies the username and secret out of a credential returned by `CredReadW`.

// Rust line 1903
///

// Rust line 1904
/// Both `UserName` and `CredentialBlob` are optional in Credential Manager and

// Rust line 1905
/// come back as null pointers when absent, so they are treated as empty here.

// Rust line 1906
///

// Rust line 1907
/// # Safety

// Rust line 1908
///

// Rust line 1909
/// A non-null `UserName` must point to a NUL-terminated wide string and a

// Rust line 1910
/// non-null `CredentialBlob` must be readable for `CredentialBlobSize` bytes,

// Rust line 1911
/// as is the case for credentials returned by `CredReadW`.

// Rust line 1916
// SAFETY: guaranteed by the caller.

// Rust line 1922
// SAFETY: guaranteed by the caller.
