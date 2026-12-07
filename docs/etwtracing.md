# ETW tracing (`etwtracing`)

Rank 633 translates `crates/etw_tracing/etw_tracing.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob `c276f65ea1b5b164ebb1e40931fd677ebab4c81f`. The map covers all 627 source lines, 21 function declarations and six comments, including the nested recursive COM error formatter and both declarations of the generic context trait.

The original file is Windows-gated. This translation keeps its algorithms portable and separates Windows/GPUI services behind typed interfaces. Calling `init` for a non-Windows host registers no actions; launching against an unsupported runtime returns an explicit error. The tests use deterministic adapters and in-process synchronization. No real elevation, tracing session, COM call or IPC endpoint is executed by this module's validation.

## Recording and UI behavior

All four actions, session states and notification branches are implemented. Start queues an owned job without reserving a pending global session, matching the source. A successful launch installs its handle before announcing the start and scheduling the final-status read. The final read releases its reader, clears the global handle and removes the socket before delivering the status notification. Receiving `Started` at this stage reports an unexpected ending. There is no added generation check that would alter overlapping queued-start behavior.

The save flow enters `ChoosingOutputPath` before creating its owned dialog job. Dialog cancellation, including a dropped result channel, resumes only a session still choosing a path. A dialog error resumes first and then reports the failure. Save is accepted only while choosing a path; Cancel is accepted while recording or choosing. Successful command transmission sets `Stopping`, while serialization, write or flush failure returns the session to `Recording`. A late dialog completion never resets a stopping session. Saved-trace notifications retain an owned path for the reveal-and-dismiss callback; repeated clicks keep that capture valid.

`AppState` is the explicit host-owned replacement for the GPUI global. `UiApi` accepts owned `StartJob`, `MonitorJob` and `SaveDialogJob` values for the native executor. An adapter must run launch and final-status reads on its background executor and apply the UI completion methods on the UI thread, preserving the source ordering. It may cancel a queued job by dropping its owner; the job releases all retained resources. Public APIs use normal ownership transfers and a named lifetime for `Notification.text`.

## Native owners, WPR and IPC

`Runtime` owns the erased native backend through an Arc. Each `Resource` owns exactly one acquired native reference through private Arc state; explicit clones retain that reference, and final Drop calls the backend release operation once. Admission of a native backend or a native resource is explicitly unsafe because the adapter must own its captures, honor native reference provenance, avoid retaining V argument borrows and provide thread-safe native operations. The implementation uses no unsafe lifetime escape or interior mutation to bypass V ownership. A runtime adds no global lock around blocking operations, allowing a status read to wait while another resource sends Save or Cancel. The native backend must synchronize its individual resources without blocking that progress.

The session handle retains the listener for the recording lifetime. Its Drop attempts socket removal before dropping the writer and listener. Failed launch attempts release every acquired owner, but do not run the successful-handle socket removal a second time. The split operation transfers native socket ownership to independently owned halves; the remaining stream wrapper is released without closing those halves.

The WPR implementation builds the four built-in profiles in source order, then always creates the heap XML profile, even without a heap PID. XML text, whitespace and PID insertion are preserved. It cancels a leftover recording before starting, then installs an owned cancellation guard only after Start succeeds. Early status-send, command-read and Save/Cancel errors trigger the guard. A failed explicit Cancel is retried by guard cleanup. Successful Save or Cancel disarms the guard before the final status is sent; a failed final send is logged and does not turn the completed recording into an error. The outer recording function sends an error status only after a successful connection and preserves the original error. It does not invent a COM uninitialization absent from the source.

COM error formatting preserves HRESULT context, optional WPR fields, parsing details, recursive inner-control errors and final automation error information. All three parsing-string getters are evaluated before their outputs are appended. Missing interfaces/getters are skipped. A successful inner-error getter prints the cause marker even when that child has no control-error interface. `wpr_context[T]` transfers successful owned results and performs the original failing-result cast, including its panic contract.

`send_json` implements serialization, JSON plus a single newline, then flush with the original error contexts. `recv_json` distinguishes an empty read from a nonempty whitespace line and trims the exact Rust Unicode whitespace set before parsing. The serde codec, Windows path join and Rust-compatible Debug formatting are typed standard-library boundaries. COM/WPR, ShellExecute, filesystem, process and socket operations are native boundaries; GPUI notifications, dialogs and executor scheduling are sibling-module boundaries. These adapters are required for a real Windows integration. Path values use the V/native adapter's string representation, so an integration must provide source-compatible path display, serialization and conversion semantics.

## Validation and public example

The batch gate compiles all production functions using the latest unmodified V compiler with `-ownership` and `-no-skip-unused`. Fourteen behavior groups cover WPR formatting/guard errors, XML/profile ordering, launch and final-status paths, UI state transitions, newline IPC, concurrent read/write progress and retained native-owner cleanup. Three imported negative fixtures check a moved notification, an escaping notification borrow and unchecked native admission. The imported positive control uses a named borrow and then transfers the owner. All runnable checks are repeated with AddressSanitizer and UndefinedBehaviorSanitizer; deterministic final-release counters supplement those checks for custom Drop and retained jobs.

```v
import etwtracing

profile := etwtracing.heap_tracing_profile(u32(1234))
assert profile.contains('<HeapProcessId Value="1234"/>')
assert profile.contains('<FileCompression Value="true"/>')

note := etwtracing.notification('Trace prepared'.to_owned())
assert *note.text() == 'Trace prepared'
```
