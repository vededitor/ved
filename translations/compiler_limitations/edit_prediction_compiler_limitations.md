# Edit prediction ownership lowering

The compiler is the unchanged V `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`
ownership binary, SHA256
`9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`.
No compiler source, generated C or ownership diagnostic is patched or disabled.

Production operations use ordinary functions with explicit receivers. Required
`IClone`, final `Drop`, and `IError` hooks are the only method adapters. This
preserves function cleanup and owned-return metadata at module boundaries.
Owning options use zero-or-one arrays, and identity maps use vectors. Native
Arc views are not returned as unchecked borrowed pointers; snapshot accessors
return retained owners. Shared file-context/store/task cores explicitly clear
owned descendants under their locks when their last Arc is released.

The complete native build found out-of-scope C cleanup for owner locals created
inside branches that ended in `continue`. The settlement worker now passes the
prepared result directly into an ordinary consuming helper. Its local capture
preparation runs in a separate lexical function; TTL/quietness and removal
ordering are unchanged.

The first sanitizer run found duplicate cleanup of the owning `retired` request
local in the authentication-retry branch. Generated C emitted two consecutive
field-cleanup/free sequences before returning from that branch. The branch was
lowered to `retry_http_task`, which owns the local in its top-level lexical
scope. The transport reply is passed directly into `handle_http_reply`, an
ordinary consuming helper with explicit deferred `drop_owned(reply)`, so a
callback-produced owning reply has a visible cleanup boundary.

Test fixtures also encountered unqualified cleanup names for directly assigned
owning globals. Their owning strings/weak handles live in a fixture state
record, and ignored consuming callback inputs are explicitly dropped. This
changes fixture representation only. Native resources are verified with exact
retention/release counts, independently of AddressSanitizer.

Final validation uses an unpruned `-no-skip-unused -shared` build and checks every
mapped symbol. ASan runs with `-gc none`, no PIE and leak detection disabled for
the documented V standard-library allocation policy. It checks invalid access
and frees, and the runner also rejects V's guarded duplicate-free diagnostics.
It is not a claim of a whole-runtime allocation-leak audit. The final JSON
record reports the actual gate results and source hashes.
