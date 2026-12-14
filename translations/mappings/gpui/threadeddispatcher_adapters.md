# Threaded dispatcher (#506)

The port retains real concurrent workers, a real-time timer thread, priority
queues, main-thread identity checks, count-bounded main turns, readiness polling,
timer insertion ordering, and the lock ordering that prevents lost wakes. Idle
and timer state use real `sync.arc.Arc` shared owners. A lifetime-bound `Drop`
guard decrements in-flight work on normal/error exits. V panics abort the process;
Rust panic unwinding cannot be reproduced by V's runtime.

The existing `gpuiqueue` port supplies the sibling priority queue. A typed
`RunnableBody` boundary supplies the scheduler's runnable and profiler hooks;
its cancellation hook must drop any timer completion sender. Dispatcher code
owns and consumes the `Runnable` wrapper. Thread names and non-POSIX thread
backends need platform integration. The pthread mutex/condition shim contains
only synchronization primitives; scheduling logic remains V.

Timers use a sorted array with the same reversed deadline/sequence ordering as
Rust's max-heap. Inserting is linear rather than logarithmic. Worker and timer
threads intentionally live for the process lifetime, as in the source.
