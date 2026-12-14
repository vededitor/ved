# Kernel adapters

The unavailable GPUI async task host drives `KernelTasks.poll` with nonblocking
socket adapters. It contains the complete receive/routing/supervision state
machines, two bounded queues of capacity 100, parse/serde error recovery and
transport failure shutdown. `SessionHooks` are retained by real `sync.arc.Arc`
ownership; the UI host supplies dispatching route/error/notify callbacks.
The task host must schedule polling while its session is live and close the
channels when their owners finish. ZMQ framing and OS process launch stay at
the typed socket/command boundary.

`Discovery` provides project/toolchain/environment inputs and a command adapter;
local probes, remote trust, PATH and VIRTUAL_ENV construction, environment
labels and Windows UNC discovery remain implemented here. Command probing is
synchronous at this boundary; the host may use up to four workers, as in the
Rust source. Native kernel lifecycle methods use the `RunningKernel` interface.
Rust `type_name` is `kernel_type_name` because V reserves the sum type method.
