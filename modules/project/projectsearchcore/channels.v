// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

import sync.arc

#include "@VMODROOT/modules/project/projectsearchcore/queue_lock.h"

fn C.zpsc_lock()
fn C.zpsc_unlock()

pub enum PollState {
	pending
	ready
	closed
	failed
}

// The executor owns a Waker for the lifetime of its task. A native wake callback
// must be thread-safe and enqueue a later poll instead of recursively polling.
// Channels keep Weak registrations, so they cannot retain a Task -> Channel
// ownership cycle after its executor owner is cancelled.
pub interface Wake {
	wake()
}

struct WakeOwner implements Drop {
mut:
	native []Wake
}

@[markused]
fn (mut owner WakeOwner) drop() {
	for owner.native.len > 0 { drop_owned(owner.native.pop()) }
	unsafe { owner.native.free() }
}

pub struct Waker implements Owned, IClone, Drop {
	owner arc.Arc[WakeOwner] @[required]
}

pub fn waker(native Wake) Waker { return Waker{ owner: arc.new(WakeOwner{ native: [native] }) } }

pub fn (wake &Waker) clone() Waker { return Waker{ owner: wake.owner.clone() } }

pub fn (wake &Waker) wake() { wake.owner.get().native[0].wake() }

pub fn (wake &Waker) same(other &Waker) bool { return arc.ptr_eq(&wake.owner, &other.owner) }

@[markused]
pub fn (mut wake Waker) drop() { wake.owner.drop() }

struct WaitingWake {
	endpoint u64
	identity u64
	owner    arc.Weak[WakeOwner] @[required]
}

fn wake_identity(wake &Waker) u64 { return u64(wake.owner.get()) }

// Readiness checks and registration happen under the same queue lock. Moving
// registrations into local lists keeps upgrades, callbacks and release outside
// the lock, including callbacks that reenter another channel.
fn register_wake(mut waiting []WaitingWake, endpoint u64, wake &Waker) {
	id := wake_identity(wake)
	for entry in waiting { if entry.endpoint == endpoint && entry.identity == id { return } }
	waiting << WaitingWake{ endpoint: endpoint, identity: id, owner: wake.owner.downgrade() }
}

fn retire_wake(mut waiting []WaitingWake, endpoint u64, wake &Waker, mut retired []WaitingWake) {
	mut retained := []WaitingWake{}
	id := wake_identity(wake)
	for waiting.len > 0 {
		entry := waiting.pop()
		if entry.endpoint == endpoint && entry.identity == id {
			retired << entry
		} else {
			retained << entry
		}
	}
	take_wakes(mut retained, mut waiting)
	drop_owned(retained)
}

fn retire_endpoint(mut waiting []WaitingWake, endpoint u64, mut retired []WaitingWake) {
	mut retained := []WaitingWake{}
	for waiting.len > 0 {
		entry := waiting.pop()
		if entry.endpoint == endpoint {
			retired << entry
		} else {
			retained << entry
		}
	}
	take_wakes(mut retained, mut waiting)
	drop_owned(retained)
}

fn take_wakes(mut waiting []WaitingWake, mut callbacks []WaitingWake) {
	for waiting.len > 0 { callbacks << waiting.pop() }
}

fn notify_wakes(mut callbacks []WaitingWake) {
	for callback in callbacks {
		mut owner := callback.owner.upgrade() or { continue }
		owner.get().native[0].wake()
		owner.drop()
	}
	clear_owned(mut callbacks)
}

// The two stacks move elements without cloning payloads. The lock protects
// interior mutability; Arc owns the allocation and endpoint counts close it.
struct QueueState[T] {
mut:
	input         []T
	output        []T
	writers       int = 1
	readers       int = 1
	capacity      int
	next_endpoint u64 = 2
	readable      []WaitingWake
	writable      []WaitingWake
}

pub struct Sender[T] implements Drop {
mut:
	owner    arc.Arc[QueueState[T]]
	open     bool = true
	endpoint u64
}

pub struct Receiver[T] implements Drop {
mut:
	owner    arc.Arc[QueueState[T]]
	open     bool = true
	endpoint u64
}

pub struct ChannelPoll[T] {
pub:
	state PollState
pub mut:
	values []T
}

pub fn channel[T](capacity int) (Sender[T], Receiver[T]) {
	owner := arc.new(QueueState[T]{ capacity: capacity })
	sender := Sender[T]{ owner: owner.clone(), endpoint: 0 }
	return sender, Receiver[T]{ owner: owner, endpoint: 1 }
}

pub fn (sender &Sender[T]) clone[T]() Sender[T] {
	C.zpsc_lock()
	defer { C.zpsc_unlock() }
	mut state := unsafe { sender.owner.get() }
	if sender.open { state.writers++ }
	id := state.next_endpoint
	state.next_endpoint++
	return Sender[T]{ owner: sender.owner.clone(), open: sender.open, endpoint: id }
}

pub fn (receiver &Receiver[T]) clone[T]() Receiver[T] {
	C.zpsc_lock()
	defer { C.zpsc_unlock() }
	mut state := unsafe { receiver.owner.get() }
	if receiver.open { state.readers++ }
	id := state.next_endpoint
	state.next_endpoint++
	return Receiver[T]{ owner: receiver.owner.clone(), open: receiver.open, endpoint: id }
}

pub fn (sender &Sender[T]) is_closed[T]() bool {
	C.zpsc_lock()
	defer { C.zpsc_unlock() }
	return !sender.open || sender.owner.get().readers == 0
}

pub fn (sender &Sender[T]) try_send[T](mut value []T, wake &Waker) PollState {
	assert value.len == 1
	mut callbacks := []WaitingWake{}
	mut retired := []WaitingWake{}
	mut result := PollState.ready
	C.zpsc_lock()
	mut state := unsafe { sender.owner.get() }
	if !sender.open || state.readers == 0 {
		retire_wake(mut state.writable, sender.endpoint, wake, mut retired)
		result = .closed
	} else if state.capacity > 0 && state.input.len + state.output.len >= state.capacity {
		register_wake(mut state.writable, sender.endpoint, wake)
		result = .pending
	} else {
		retire_wake(mut state.writable, sender.endpoint, wake, mut retired)
		state.input << value.pop()
		take_wakes(mut state.readable, mut callbacks)
	}
	C.zpsc_unlock()
	notify_wakes(mut callbacks)
	clear_owned(mut retired)
	drop_owned(callbacks)
	drop_owned(retired)
	return result
}

pub fn (sender &Sender[T]) send_unbounded[T](value T) bool {
	mut slot := [value]
	mut callbacks := []WaitingWake{}
	mut sent := false
	C.zpsc_lock()
	mut state := unsafe { sender.owner.get() }
	if sender.open && state.readers > 0 && (state.capacity == 0 || state.input.len + state.output.len < state.capacity) {
		state.input << slot.pop()
		take_wakes(mut state.readable, mut callbacks)
		sent = true
	}
	C.zpsc_unlock()
	notify_wakes(mut callbacks)
	drop_owned(callbacks)
	drop_owned(slot)
	return sent
}

pub fn (receiver &Receiver[T]) poll[T](wake &Waker) ChannelPoll[T] {
	mut callbacks := []WaitingWake{}
	mut retired := []WaitingWake{}
	mut result := ChannelPoll[T]{}
	C.zpsc_lock()
	mut state := unsafe { receiver.owner.get() }
	if !receiver.open {
		retire_wake(mut state.readable, receiver.endpoint, wake, mut retired)
		result = ChannelPoll[T]{ state: .closed }
	} else {
		if state.output.len == 0 {
			for state.input.len > 0 { state.output << state.input.pop() }
		}
		if state.output.len > 0 {
			retire_wake(mut state.readable, receiver.endpoint, wake, mut retired)
			result = ChannelPoll[T]{ state: .ready, values: [state.output.pop()] }
			take_wakes(mut state.writable, mut callbacks)
		} else if state.writers == 0 {
			retire_wake(mut state.readable, receiver.endpoint, wake, mut retired)
			result = ChannelPoll[T]{ state: .closed }
		} else {
			register_wake(mut state.readable, receiver.endpoint, wake)
		}
	}
	C.zpsc_unlock()
	notify_wakes(mut callbacks)
	clear_owned(mut retired)
	drop_owned(callbacks)
	drop_owned(retired)
	return result
}

pub fn (receiver &Receiver[T]) is_empty[T]() bool {
	C.zpsc_lock()
	defer { C.zpsc_unlock() }
	return receiver.owner.get().input.len + receiver.owner.get().output.len == 0
}

pub fn (mut sender Sender[T]) close[T]() {
	if !sender.open { return }
	mut callbacks := []WaitingWake{}
	mut retired := []WaitingWake{}
	C.zpsc_lock()
	mut state := unsafe { sender.owner.get() }
	state.writers--
	sender.open = false
	retire_endpoint(mut state.writable, sender.endpoint, mut retired)
	if state.writers == 0 { take_wakes(mut state.readable, mut callbacks) }
	C.zpsc_unlock()
	notify_wakes(mut callbacks)
	clear_owned(mut retired)
	drop_owned(callbacks)
	drop_owned(retired)
}

pub fn (mut receiver Receiver[T]) close[T]() {
	if !receiver.open { return }
	mut callbacks := []WaitingWake{}
	mut retired := []WaitingWake{}
	C.zpsc_lock()
	mut state := unsafe { receiver.owner.get() }
	state.readers--
	receiver.open = false
	retire_endpoint(mut state.readable, receiver.endpoint, mut retired)
	// Destructors can themselves close endpoints; release the lock before
	// dropping the drained payloads to avoid recursive locking.
	mut input := []T{}
	mut output := []T{}
	if state.readers == 0 {
		for state.input.len > 0 { input << state.input.pop() }
		for state.output.len > 0 { output << state.output.pop() }
		take_wakes(mut state.writable, mut callbacks)
	}
	C.zpsc_unlock()
	notify_wakes(mut callbacks)
	clear_owned(mut retired)
	drop_owned(callbacks)
	drop_owned(retired)
	clear_owned(mut input)
	clear_owned(mut output)
	drop_owned(input)
	drop_owned(output)
}

pub fn (mut sender Sender[T]) drop[T]() {
	sender.close()
	sender.owner.drop()
}

pub fn (mut receiver Receiver[T]) drop[T]() {
	receiver.close()
	receiver.owner.drop()
}

pub struct Poll[T] {
pub:
	state        PollState
	failure      string
	invalid_data bool
pub mut:
	values []T
}

pub fn pending[T]() Poll[T] { return Poll[T]{} }

pub fn ready[T](value T) Poll[T] { return Poll[T]{ state: .ready, values: [value] } }

pub fn failed[T](message string) Poll[T] { return Poll[T]{ state: .failed, failure: message } }

pub interface Future[T] {
mut:
	poll(wake &Waker) Poll[T]
	cancel()
}

pub struct Job[T] implements Drop {
mut:
	futures []Future[T]
}

pub fn job[T](future Future[T]) Job[T] { return Job[T]{ futures: [future] } }

pub fn (mut task Job[T]) poll[T](wake &Waker) Poll[T] { return task.futures[0].poll(wake) }

pub fn (mut task Job[T]) drop[T]() {
	for mut future in task.futures { future.cancel() }
	clear_owned(mut task.futures)
	unsafe { task.futures.free() }
}

// V array.clear only resets length. Rust Vec::clear/Option::take must run the
// destructors, including channel closure and native future cancellation.
pub fn clear_owned[T](mut values []T) {
	for values.len > 0 { drop_owned(values.pop()) }
}
