# Windows dialog translation — rank 895

The module translates the complete dialog scheduling and cancellation logic into
an owning V state machine. `show_dialog[T, C]` consumes an optional owner (a
zero-or-one array), an owned callback context, and a one-shot dialog function.
It returns an owning `Receiver[T]`. The foreground executor owns the detached
`DialogTask` and resumes `poll()` without blocking the UI thread. The native
executor consumes `NativeJob` on a dedicated thread named
`windows-native-dialog` and calls its consuming `run()` method exactly once.
The task keeps the owner's serialization guard until the native result channel
completes, including when its caller drops or cancels its receiver. Cancellation
while queued drops the task without starting a native dialog. Owner closure
before submission immediately sends `dialog owner has closed`; closure before
foreground launch takes the source's early-return/channel-closed branch.

These executor callbacks are typed integration placeholders for GPUI's
foreground executor and the operating system's thread builder. They must retain
a detached task until `poll()` completes, arrange wakeups on channel/lock changes,
and report native thread creation failures. V has no direct equivalent of Rust's
`Send` bound here: the native binding must accept only callback contexts/results
that may be transferred between these threads, while keeping TLS and HWND use on
the documented threads. No fake production executor or
successful native dialog is supplied. Tests use explicitly separate deterministic
queues to control all asynchronous interleavings.

## Ownership and synchronization

`DialogOwner` owns shared atomics for closure and serialization; `clone()` makes
the equivalent of Rust's extra Rc owner explicit. The source's asynchronous mutex
is represented by a nonblocking atomic acquisition and a unique owning guard.
`when_idle()` owns a cloned owner and completes once it can acquire and immediately
release the same lock. The atomic operations use V's stronger sequentially
consistent ordering in place of the source's release/acquire operations.

The one-shot channel is implemented in V. Its heap state is shared through
`sync.arc.Arc`, with a mutex protecting result transfer and endpoint liveness.
The sender and receiver are move-only owning handles. Dropping a receiver marks
cancellation and destroys an unused result; dropping a sender closes the channel.
The result payload transfers exactly once. The channel state's Drop frees any
remaining result and destroys its mutex. Narrow unsafe mutable Arc access is
confined to mutex-protected state access (and one-time initialization before
sharing). Weak-reference tests check that both consumed and discarded generic
payloads are released, as is the final channel allocation.

The current unmodified compiler can omit local cleanup inside generic receiver
functions, including resource guards and nested generic Arc fields. Therefore
COM/timer guards use explicit deferred, idempotent drops; channel endpoints,
results and jobs have explicit owning destructors, and the generic worker defers
its job destructor. Element drops are explicit where nested generic field cleanup
was omitted in generated C. These guards preserve normal move checking and do
not require compiler patches or manualfree function annotations. Tests check
cleanup ordering and Weak expiry for completed, cancelled and rejected payloads.

`NativeJob.run` creates the COM apartment and cancellation timer, checks
cancellation before invoking the callback, checks it again after either a success
or error, and delivers the result. The owned context is the V representation of
an `FnOnce` capture. Cancellation supersedes a callback error just as in Rust.
RAII cleanup clears the thread's cancellation slot and kills the timer before
uninitializing COM. Cancellation requested while a worker runs does not release
the owner guard until its native completion arrives.

## Native API boundary

`NativeApi` contains required function pointers for the missing Win32 operations:

- `co_initialize` calls `CoInitializeEx(None, COINIT_APARTMENTTHREADED)` and returns
  its HRESULT as a V error; `co_uninitialize` calls `CoUninitialize`.
- `set_timer(100)` calls `SetTimer(None, 0, 100, ...)`, registering a native wrapper
  that invokes `cancel_dialog` with this API table. It returns zero on failure;
  `last_error` supplies the thread error. `kill_timer` uses `KillTimer(None, id)`.
- `thread_slot` returns the dedicated thread's `CancellationSlot`; the slot must
  live through the timer lifetime and may be accessed only by that native thread.
  This is the typed boundary to Rust's `thread_local! RefCell<Option<Cancellation>>`.
- `current_thread_id` and `enumerate_windows` call `GetCurrentThreadId` and
  `EnumThreadWindows`. Enumeration invokes `close_dialog` for each window and
  continues when it returns true.
- `class_name(hwnd, 32)` returns the UTF-16 code units reported by `GetClassNameW`
  from its 32-unit buffer, excluding the terminator. Only the exact `#32770` class
  is closed. `post_close` posts `WM_CLOSE` with zero WPARAM/LPARAM.
- `log_error` replaces the source's `ResultExt::log_err` for timer, enumeration,
  and close-post errors.

`task_dialog_callback` preserves the TDN_BUTTON_CLICKED/IDCANCEL policy: absent
an offered cancel button, Esc/X cancellation is rejected with S_FALSE unless an
internal cancellation or owner closure was requested. All other callbacks return
S_OK. Win32 integer handles and timer IDs use current V's pointer-sized `uint`;
the user-data cancel flag uses pointer-sized `int`.

The module compiles and its logic is tested on the current host. The production
Windows executor, TLS, COM and message-pump bindings still need to be supplied by
the native platform integration. The tests do not claim to open Windows dialogs.
