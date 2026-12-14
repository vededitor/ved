# Linux sandbox supervisor (#546)

The port implements copy-on-write policy snapshots, bounded leader/follower
receiver accounting, serialized per-handler prompt queues, identical-request
decision sharing, cancellation/retry behavior, remembered-rule ordering,
authorization/denial routing, the control/poll loop, sandbox lifecycle and
inspection of open-file access flags.

`sync.arc` retains shared policy, sandbox, execution, prompt and protocol state.
Executions keep their sandbox alive after DestroySandbox. Real pthread
conditions protect prompt queues and reply slots; waiting releases the lock
atomically. Decisions are recorded before queue waiters are notified.
Snapshots retain the prior immutable policy allocation after replacement.
The mount-root descriptor is a synchronized once-only slot; its accessor
returns a lifetime-bound borrow of the owning execution.

`Native` is a typed boundary for the missing protocol codec, seccomp broker,
process-tree reader, policy evaluator, DNS/network service, and syscall/thread
operations. It must evaluate complete AccessData payloads and preserve the
filesystem/network wire descriptions. Unconnected adapters must return errors;
they do not authorize sandbox operations. `ReceiverWork.run` contains the actual
receiver loop and may be scheduled by a host thread implementation. The native
DNS service owns its per-sandbox names store; no local resolver is invented.

The main thread polls listener hangups only. Receivers consume notifications,
start a replacement before potentially blocking handling, stop extra idle
workers, and roll counters back on spawn failure. The optional Linux 6.6
SET_FLAGS ioctl retains its source request and flag values; unsupported-kernel
failure is deliberately nonfatal.

Policy checks for open descriptors retain the source rules: skip relative
symlinks, directories, malformed/missing octal flags, and O_PATH descriptors;
then inspect read/write access separately. Native.fd_entries supplies the
process filesystem observations rather than invented filesystem results.

Focused tests exercise concurrent identical prompts and one shared answer,
remembered-policy visibility, old-snapshot retention, lifecycle/error cases,
receiver count rollback/capping, and descriptor flag classification. Source
comments are preserved beside translated logic and in the exact comment ledger.
