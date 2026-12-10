# Child process and Windows job adapters

Rank 779 translates both Unix and Windows production branches. The V Child owns
the native Process and JobObject. It borrows process accessors, consumes itself
for output collection, and keeps the job alive until the adapter has drained
stdout/stderr and waited for the process. Destruction closes the process then the
job once. Windows job creation applies KILL_ON_JOB_CLOSE; assignment opens the
process with SET_QUOTA | TERMINATE and closes that temporary handle on every
assignment outcome. Creation/assignment failures are logged and retain a usable
direct child. Killing uses the job when present and the direct process otherwise.
Queries retain the distinction between an unavailable job and an empty job.
The original spawn-to-assignment race and descriptor/thread-safety documentation
are preserved verbatim in the comments ledger.

`ProcessHost`, `Process` callback entries and `JobApi` are explicit boundaries for
smol, command redaction, Unix process creation, and Win32 APIs. The Unix host must
honor `Command.new_session` with setsid before exec and apply the requested stdin,
stdout and stderr modes. Its process-group kill callback is invoked with SIGKILL;
the source intentionally ignores killpg's result. Windows native entrypoints must
use the buffer sizes and information classes described in the retained comments.
The default host/API reports explicit missing-adapter errors. Real OS subprocess
execution and Windows syscall integration are not supplied or claimed here.
Static callbacks are native entrypoints over an owned handle, without borrowed
closure captures. `Process` and `JobObject` implement Owned and Drop even though
their handles are scalar, and all drops are idempotent. V does not accept nested
`!?bool`, so query results use `!Activity { available, running }`.

Behavior tests exercise exact access/limit flags, session/stdio propagation,
output lifetime, setup and assignment failure cleanup, direct-child fallback,
descendant activity, query error propagation, and ignored Unix kill errno.
Ownership fixtures reject duplicate job ownership and a borrowed Process escaping
its Child while permitting repeated shared job queries.
