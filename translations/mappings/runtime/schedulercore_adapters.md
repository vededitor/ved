# Scheduler core (rank 981)

Pinned source: `crates/scheduler/src/scheduler.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (Apache-2.0).

All 17 source functions/declarations are mapped. Priorities preserve realtime/high/medium/low distinctions and 0/60/30/10 weights; the default background priority is medium. Runnable metadata retains source location and a monotonic spawn time. Session ids remain u16. Timer polling forwards the borrowed waker context and maps both delivery and receiver cancellation to readiness. A tiny C11 atomic storage adapter preserves the process-wide relaxed test-scheduler-created flag; scheduling policy remains V code.

The source Scheduler trait is a typed required interface with forwarding wrappers and the default as_test/medium-priority implementations. ClockHandle uses a real Arc. The existing `schedulerexecutor` module supplies owned tasks, rendezvous delivery, local executor affinity, weak dispatch ownership and cancellation/detachment state machines.

`spawn_dedicated_thread` returns the rendezvous before the platform runs its body. The body creates an unbounded runnable queue and a local executor, starts the owned closure, delivers the root task, releases its local executor owner and drains runnables until the queue closes. Cancellation/detachment before delivery is handled by the existing rendezvous implementation. The supplied session id must be unique among live sessions.

The local `spawn_root_task` adapter spells out the existing executor's public spawn steps, including its thread-affinity future wrapper and initial dispatch. It explicitly releases its temporary Schedule before the receive loop. This is required with the validated compiler: the sibling executor's returning helper otherwise retains that temporary sender owner. The regression checks actual queue closure after completion and cancellation, so this lifetime behavior is exercised rather than inferred from compilation.

`ThreadPlatform`, QueueFactory, DedicatedFactory and TaskFactory represent imported OS/web-worker, flume and async_task operations. The platform must start a distinct native thread/web worker and return immediately, apply the diagnostic name, and report spawn failures. The wasm-without-threads case preserves the source panic. MissingThreadPlatform fails explicitly. No fake executor completion is reported. Generic factory/queue contracts must retain senders until the final task/executor owner drops.

The deterministic native-adapter regression instantiates the generic dedicated-thread path and checks asynchronous delivery, queue draining and cancellation before delivery. Scalar tests cover priorities, process state, timer cancellation and metadata. All 78 original production comment tokens are preserved. Validation is recorded in `docs/top1000_tail20_schedulercore_validation.json`.
