# GPUI weighted priority queue translation

Pinned source: `crates/gpui/src/queue.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (rank 724).

The port implements all 25 production functions and preserves 77 original
production comment tokens. It maintains three FIFO queues, seeded weighted
selection, blocking/nonblocking/spinning variants, shared receiver clones,
last-sender wakeups, disconnected-result distinctions and iterator behavior.

## Ownership and concurrency

`PriorityQueueSender[T]` and `PriorityQueueReceiver[T]` are `Owned, Drop`
endpoints. They hold real `sync.arc.Arc` owners of one queue state. Receiver
`clone()` increments the atomic receiver count and shares the same allocation;
it resets that receiver's RNG to seed zero as the Rust source does. Senders
are not cloneable. Owned items move into the queue or return in `SendError[T]`.
Popping moves an item out of the array. Iteration consumes its receiver.

The native state owns a real mutex, condition variable and atomic endpoint
counts. POSIX targets use pthreads; Windows uses SRW locks and condition
variables. Native allocation and lock guards have concrete `Drop` owners.
Generic lock transfer uses explicit defer/guard cleanup as well as those
owners so no generic specialization can omit a required unlock. A V panic
aborts instead of unwinding, so locks do not poison; acquiring them corresponds
to Rust's poison-recovered guard. The small `native_sync.h` adapter contains
only native synchronization/allocation operations, not queue selection logic.

Sender destruction performs the original lock/unlock handshake before
broadcasting. It therefore cannot miss a receiver between its sender-count
check and condition wait. Native handles remain alive until the last Arc
owner drops; queued item destructors and native resource counters verify
final release. The count memory orderings match the source (relaxed reads,
acquire shutdown check, acquire-release increments/decrements).

## Typed dependency representations

The scheduler Priority adapter uses the pinned scheduler's 60/30/10 weights
and rejects realtime audio in a live queue. `SmallRng` reproduces rand's
xoshiro256++ stream on 64-bit targets and xoshiro128++ on 32-bit targets,
matching the pinned Cargo.lock rand 0.9.4 dependency, including SplitMix64
initialization, Bernoulli ratio conversion and the
probability-one shortcut that does not consume RNG state. Both zero-seed
streams are checked against rand's published reference vectors:

- [64-bit implementation](https://github.com/rust-random/rand/blob/0.9.4/src/rngs/xoshiro256plusplus.rs)
- [32-bit implementation](https://github.com/rust-random/rand/blob/0.9.4/src/rngs/xoshiro128plusplus.rs)
- [Bernoulli ratios](https://github.com/rust-random/rand/blob/0.9.4/src/distr/bernoulli.rs)
- [Pinned scheduler Priority](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/scheduler/src/scheduler.rs)

V represents `Result<(), SendError<T>>` as `?SendError[T]`: `none` means
success; a present error owns the unsent item. `ReceiveResult[T]` represents
`Result<Option<T>, RecvError>` explicitly with `.empty`, `.item`, and
`.disconnected`, plus an optional item. Blocking `pop()` uses V `!T`.
`SendError.fmt()` accepts the typed payload Debug formatter and produces the
source tuple shape; `str()` supplies a convenient V display.

The source's `TryIter.next()` only latches `ended` on disconnection. An empty
live queue yields `none` but may yield a later newly sent item. That observed
source behavior is retained even though Rust also declares `FusedIterator`.
A disconnect is returned once, and subsequent calls yield `none`.

## Validation scope

Focused tests cover FIFO drain after shutdown, empty/disconnected results,
unsent item recovery, shared receiver identity, weighted scheduling, both RNG
streams, concurrent blocked receivers waking on sender drop, producer thread
ownership, iterator transitions, exactly-once payload destruction, and native
handle release, actual condition-wait shutdown, SendError payload release,
and scope cleanup of iterator-owned endpoints. Imported fixtures reject sender/receiver/item use after move
and verify cloned receiver operation.

The native runtime is validated on the current Linux host. The Windows branch
and an actual 32-bit executable are not host-tested; the 32-bit RNG algorithm
is exercised directly by its reference-vector test. A native editor can use
this queue without a placeholder executor or fake scheduler.
