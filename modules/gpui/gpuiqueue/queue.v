// SPDX-License-Identifier: Apache-2.0
//! Provides a thread-safe queue with weighted random selection between priorities.
//!
//! Items within each priority are received in FIFO order. Receivers can be cloned
//! to share work, and queued items remain available after the sender is dropped.
module gpuiqueue

import sync.arc

struct PriorityQueues[T] {
mut:
	high_priority   []T
	medium_priority []T
	low_priority    []T
}

fn (queues &PriorityQueues[T]) is_empty() bool {
	return queues.high_priority.len == 0 && queues.medium_priority.len == 0 && queues.low_priority.len == 0
}

@[heap]
struct PriorityQueueState[T] {
	// std's Wasm atomic backend unlocks and notifies without acquiring another
	// lock. parking_lot can park during those operations, even after try_lock.
	native NativeQueue
mut:
	queues PriorityQueues[T]
}

pub struct SendError[T] implements Owned {
pub:
	item T
}

// The formatter callback is the std::fmt::Debug dependency for arbitrary T.
pub fn (failure &SendError[T]) fmt(debug_item fn (&T) string) string {
	return 'SendError(${debug_item(&failure.item)})'
}

// Convenience V display; use fmt to supply the native payload Debug formatter.
pub fn (failure &SendError[T]) str() string { return 'SendError(${failure.item})' }

pub struct RecvError implements Owned {}

pub fn (_ &RecvError) msg() string { return 'priority queue disconnected' }

pub fn (_ &RecvError) code() int { return 1 }

// An explicit sum representation preserves Result<Option<T>, RecvError>:
// empty is Ok(None), item is Ok(Some(T)), and disconnected is Err(RecvError).
pub enum ReceiveStatus {
	empty
	item
	disconnected
}

pub struct ReceiveResult[T] implements Owned {
pub:
	status ReceiveStatus
	item   ?T
}

struct QueueGuard['a, T] implements Owned, Drop {
	state &'a PriorityQueueState[T]
mut:
	held_lock NativeLock
}

struct GuardResult['a, T] implements Owned {
	status ReceiveStatus
	guard  ?QueueGuard['a, T]
}

fn (state &PriorityQueueState[T]) send(priority Priority, item T) ?SendError[T] {
	if C.gpq_receivers(state.native.ptr) == 0 { return SendError[T]{item} }
	mut native_lock := acquire_lock(&state.native, false)
	defer { native_lock.drop() }
	mut shared_state := unsafe { state }
	push(mut shared_state.queues, priority, item)
	C.gpq_notify_one(state.native.ptr)
	return none
}

fn (state &PriorityQueueState[T]) spin_send(priority Priority, item T) ?SendError[T] {
	if C.gpq_receivers(state.native.ptr) == 0 { return SendError[T]{item} }
	mut native_lock := acquire_lock(&state.native, true)
	defer { native_lock.drop() }
	mut shared_state := unsafe { state }
	push(mut shared_state.queues, priority, item)
	C.gpq_notify_one(state.native.ptr)
	return none
}

fn push[T](mut queues PriorityQueues[T], priority Priority, item T) {
	match priority {
		.realtime_audio {
			panic('Realtime audio priority runs on a dedicated thread and is never queued')
		}
		.high { queues.high_priority << item }
		.medium { queues.medium_priority << item }
		.low { queues.low_priority << item }
	}
}

fn (state &'a PriorityQueueState[T]) recv['a]() GuardResult['a, T] {
	mut native_lock := acquire_lock(&state.native, false)
	// Re-checked after every wake: dropping the last sender wakes waiting receivers
	// so they can end instead of blocking forever on a queue nothing can fill.
	for state.queues.is_empty() {
		if C.gpq_senders(state.native.ptr, 1) == 0 {
			native_lock.drop()
			return GuardResult['a, T]{ status: .disconnected }
		}
		C.gpq_wait(state.native.ptr)
	}
	return GuardResult['a, T]{ status: .item, guard: QueueGuard['a, T]{state, native_lock} }
}

fn (state &'a PriorityQueueState[T]) try_recv['a]() GuardResult['a, T] {
	return state.try_recv_mode(false)
}

fn (state &'a PriorityQueueState[T]) spin_try_recv['a]() GuardResult['a, T] {
	return state.try_recv_mode(true)
}

fn (state &'a PriorityQueueState[T]) try_recv_mode['a](spin bool) GuardResult['a, T] {
	mut native_lock := acquire_lock(&state.native, spin)
	sender_count := C.gpq_senders(state.native.ptr, 0)
	if state.queues.is_empty() {
		native_lock.drop()
		return GuardResult['a, T]{ status: if sender_count == 0 { .disconnected } else { .empty } }
	}
	return GuardResult['a, T]{ status: .item, guard: QueueGuard['a, T]{state, native_lock} }
}

pub struct PriorityQueueSender[T] implements Owned, Drop {
	state arc.Arc[PriorityQueueState[T]]
mut:
	active bool = true
}

fn new_sender[T](state arc.Arc[PriorityQueueState[T]]) PriorityQueueSender[T] {
	return PriorityQueueSender[T]{ state: state }
}

/// Enqueues an item at the given priority, waiting for the queue lock if necessary.
///
/// # Errors
///
/// Returns the item in a [`SendError<T>`] if all receivers have been dropped.
///
/// # Panics
///
/// Panics if `priority` is [`Priority::RealtimeAudio`] and a receiver still exists.
pub fn (sender &PriorityQueueSender[T]) send(priority Priority, item T) ?SendError[T] {
	assert sender.active
	return sender.state.get().send(priority, item)
}

/// Enqueues an item at the given priority, spinning until the queue lock is acquired.
///
/// # Errors
///
/// Returns the item in a [`SendError<T>`] if all receivers have been dropped.
///
/// # Panics
///
/// Panics if `priority` is [`Priority::RealtimeAudio`] and a receiver still exists.
pub fn (sender &PriorityQueueSender[T]) spin_send(priority Priority, item T) ?SendError[T] {
	assert sender.active
	return sender.state.get().spin_send(priority, item)
}

@[markused]
pub fn (mut sender PriorityQueueSender[T]) drop() {
	if !sender.active { return }
	sender.active = false
	state := sender.state.get()
	previous := C.gpq_drop_sender(state.native.ptr)
	if previous == 1 {
		// A receiver checks the sender count and starts waiting under the queue lock,
		// atomically. Acquiring that lock once, even with nothing to do under it,
		// means any receiver that saw a live sender is already waiting, so the
		// notification below reaches it; without this, a receiver between its check
		// and its wait would miss the wake-up and block forever.
		C.gpq_lock(state.native.ptr)
		C.gpq_unlock(state.native.ptr)
		C.gpq_notify_all(state.native.ptr)
	}
	sender.state.drop()
}

pub struct PriorityQueueReceiver[T] implements Owned, Drop {
	state arc.Arc[PriorityQueueState[T]]
mut:
	rand         SmallRng
	disconnected bool
	active       bool = true
}

pub fn (receiver &PriorityQueueReceiver[T]) clone() PriorityQueueReceiver[T] {
	assert receiver.active
	C.gpq_add_receiver(receiver.state.get().native.ptr)
	return PriorityQueueReceiver[T]{ state: receiver.state.clone(), rand: small_rng(0), disconnected: receiver.disconnected }
}

/// Creates an empty priority queue and returns its sender and receiver.
///
/// # Examples
///
/// ```
/// use gpui::{Priority, queue::PriorityQueueReceiver};
///
/// let (sender, mut receiver) = PriorityQueueReceiver::new();
/// sender.send(Priority::Medium, 42).unwrap();
/// assert_eq!(receiver.pop().unwrap(), 42);
/// ```
pub fn new_priority_queue[T]() (PriorityQueueSender[T], PriorityQueueReceiver[T]) {
	state := arc.new(PriorityQueueState[T]{ native: NativeQueue{C.gpq_new()} })
	sender := new_sender(state.clone())
	receiver := PriorityQueueReceiver[T]{ state: state, rand: small_rng(0) }
	return sender, receiver
}

/// Returns whether the queue currently contains no elements.
pub fn (receiver &PriorityQueueReceiver[T]) is_empty() bool {
	state := receiver.state.get()
	mut native_lock := acquire_lock(&state.native, false)
	defer { native_lock.drop() }
	return state.queues.is_empty()
}

/// Returns the number of queued elements across all priorities.
pub fn (receiver &PriorityQueueReceiver[T]) len() int {
	state := receiver.state.get()
	mut native_lock := acquire_lock(&state.native, false)
	defer { native_lock.drop() }
	return state.queues.high_priority.len + state.queues.medium_priority.len + state.queues.low_priority.len
}

/// Tries to pop one element from the priority queue without blocking.
///
/// This will early return if there are no elements in the queue.
///
/// This method is best suited if you only intend to pop one element, for better performance
/// on large queues see [`Self::try_iter`]
///
/// # Errors
///
/// If the sender was dropped
pub fn (mut receiver PriorityQueueReceiver[T]) try_pop() ReceiveResult[T] {
	return receiver.pop_inner(false)
}

/// Pops an item if available, spinning until the queue lock is acquired.
///
/// Returns `Ok(None)` if the queue is empty and the sender still exists.
/// Does not wait for new items to arrive.
///
/// # Errors
///
/// Returns [`RecvError`] if the queue is empty and the sender has been dropped.
pub fn (mut receiver PriorityQueueReceiver[T]) spin_try_pop() ReceiveResult[T] {
	return receiver.pop_mode(false, true)
}

/// Pops an element from the priority queue blocking if necessary.
///
/// This method is best suited if you only intend to pop one element, for better performance
/// on large queues see [`Self::iter`].
///
/// # Errors
///
/// If the sender was dropped
pub fn (mut receiver PriorityQueueReceiver[T]) pop() !T {
	result := receiver.pop_inner(true)
	if result.status == .disconnected { return RecvError{} }
	return result.item or { panic('blocking queue pop returned no item') }
}

/// Returns an iterator over the elements of the queue
/// this iterator will end when all elements have been consumed and will not wait for new ones.
pub fn (receiver PriorityQueueReceiver[T]) try_iter() TryIter[T] {
	return TryIter[T]{ receiver: receiver }
}

/// Returns an iterator over the elements of the queue
/// this iterator will wait for new elements if the queue is empty.
pub fn (receiver PriorityQueueReceiver[T]) iter() Iter[T] { return Iter[T]{ receiver: receiver } }

// algorithm is the loaded die from biased coin from
// https://www.keithschwarz.com/darts-dice-coins/
fn (mut receiver PriorityQueueReceiver[T]) pop_inner(block bool) ReceiveResult[T] {
	return receiver.pop_mode(block, false)
}

fn (mut receiver PriorityQueueReceiver[T]) pop_mode(block bool, spin bool) ReceiveResult[T] {
	assert receiver.active
	state := receiver.state.get()
	guards := if block {
		state.recv()
	} else if spin {
		state.spin_try_recv()
	} else {
		state.try_recv()
	}
	mut guard := guards.guard or { return ReceiveResult[T]{ status: guards.status } }
	defer { guard.drop() }
	mut shared_state := unsafe { guard.state }
	high := if shared_state.queues.high_priority.len > 0 { Priority.high.weight() } else { u32(0) }
	medium := if shared_state.queues.medium_priority.len > 0 {
		Priority.medium.weight()
	} else {
		u32(0)
	}
	low := if shared_state.queues.low_priority.len > 0 { Priority.low.weight() } else { u32(0) }
	mut mass := high + medium + low //%
	if high > 0 {
		if receiver.rand.random_ratio(high, mass) {
			return ReceiveResult[T]{ status: .item, item: shared_state.queues.high_priority.pop_left() }
		}
		mass -= high
	}
	if medium > 0 {
		if receiver.rand.random_ratio(medium, mass) {
			return ReceiveResult[T]{ status: .item, item: shared_state.queues.medium_priority.pop_left() }
		}
		mass -= medium
	}
	if low > 0 && receiver.rand.random_ratio(low, mass) {
		return ReceiveResult[T]{ status: .item, item: shared_state.queues.low_priority.pop_left() }
	}
	return ReceiveResult[T]{ status: .empty }
}

@[markused]
pub fn (mut receiver PriorityQueueReceiver[T]) drop() {
	if !receiver.active { return }
	receiver.active = false
	C.gpq_drop_receiver(receiver.state.get().native.ptr)
	receiver.state.drop()
}

pub struct Iter[T] implements Owned {
mut:
	receiver PriorityQueueReceiver[T]
}

pub fn (mut iterator Iter[T]) next() ?T {
	return iterator.receiver.pop() or { return none }
}

pub struct TryIter[T] implements Owned {
mut:
	receiver PriorityQueueReceiver[T]
	ended    bool
}

pub fn (mut iterator TryIter[T]) next() ?ReceiveResult[T] {
	if iterator.ended { return none }
	result := iterator.receiver.try_pop()
	iterator.ended = result.status == .disconnected
	if result.status == .empty { return none }
	return result
}

@[markused]
fn (mut guard QueueGuard['a, T]) drop['a]() { guard.held_lock.drop() }
