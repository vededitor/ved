module watchchannel

// Original production comments, kept verbatim for source correspondence.

// crates/watch/src/watch.rs:1
//! Provides single-producer, multiple-consumer channels that retain the latest value.

// crates/watch/src/watch.rs:2
//!

// crates/watch/src/watch.rs:3
//! Both [`channel`] and [`snapshot::channel`] coalesce publications: receivers

// crates/watch/src/watch.rs:4
//! observe the latest value, not a queue of every value sent. Each receiver tracks

// crates/watch/src/watch.rs:5
//! changes independently. The initial value is considered seen, every send counts

// crates/watch/src/watch.rs:6
//! as a change even if the value is equal, and an unseen final publication is

// crates/watch/src/watch.rs:7
//! delivered before reporting that the sender was dropped.

// crates/watch/src/watch.rs:8
//!

// crates/watch/src/watch.rs:9
//! # Choosing an implementation

// crates/watch/src/watch.rs:10
//!

// crates/watch/src/watch.rs:11
//! Use [`channel`] for short-lived reads, low contention, bursty updates, or

// crates/watch/src/watch.rs:12
//! frequent receiver creation and destruction. It stores the value behind a

// crates/watch/src/watch.rs:13
//! reader/writer lock. [`Receiver::borrow`] returns a read guard and marks the

// crates/watch/src/watch.rs:14
//! current version as seen. Holding that guard prevents publication, so release

// crates/watch/src/watch.rs:15
//! it promptly and do not hold it across an await.

// crates/watch/src/watch.rs:16
//!

// crates/watch/src/watch.rs:17
//! Use [`snapshot::channel`] when readers need to retain values without delaying

// crates/watch/src/watch.rs:18
//! publication, or channel synchronization must not block a thread. It atomically publishes

// crates/watch/src/watch.rs:19
//! immutable snapshots. [`snapshot::Receiver::snapshot`] marks the captured

// crates/watch/src/watch.rs:20
//! version as seen and returns an owned handle that can outlive the receiver.

// crates/watch/src/watch.rs:21
//! Stable subscriptions suit this implementation better than frequent receiver

// crates/watch/src/watch.rs:22
//! creation and destruction.

// crates/watch/src/watch.rs:23
//!

// crates/watch/src/watch.rs:24
//! # Performance tradeoffs

// crates/watch/src/watch.rs:25
//!

// crates/watch/src/watch.rs:26
//! | Operation | Lock-based channel | Snapshot channel |

// crates/watch/src/watch.rs:27
//! | --- | --- | --- |

// crates/watch/src/watch.rs:28
//! | Read | Acquires a read lock | Acquires a reference-counted snapshot |

// crates/watch/src/watch.rs:29
//! | Send | Replaces the value in place; visits pending waiters | Allocates a snapshot; visits all registered receivers |

// crates/watch/src/watch.rs:30
//! | Pending wait or cancellation | Updates a shared waiter tree under a lock | Updates a per-receiver atomic waker |

// crates/watch/src/watch.rs:31
//! | Create or drop a receiver | Constant-time bookkeeping, excluding final destruction | Copies the receiver registry; retries under contention |

// crates/watch/src/watch.rs:32
//! | Retain a value | Delays writers | Keeps that version alive without delaying writers |

// crates/watch/src/watch.rs:147
// The sender produced a new value. Avoid unregistering the pending

// crates/watch/src/watch.rs:148
// waker, because the sender has already done so.

// crates/watch/src/watch.rs:157
// Unregister the pending waker. This should happen automatically

// crates/watch/src/watch.rs:158
// when the waker gets awoken by the sender, but if this future was

// crates/watch/src/watch.rs:159
// polled again without an explicit call to `wake` (e.g., a spurious

// crates/watch/src/watch.rs:160
// wake by the executor), we need to remove it manually.

// crates/watch/src/watch.rs:165
// Register the waker for this future.

// crates/watch/src/watch.rs:177
// If this future gets dropped before the waker has a chance of being

// crates/watch/src/watch.rs:178
// awoken, we need to clear it to avoid a memory leak.

// crates/watch/src/watch.rs:200
/// Creates a new [`Receiver`] holding an initial value that will never change.
