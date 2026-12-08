// SPDX-License-Identifier: GPL-3.0-or-later
module schedulerexecutor

import sync
import sync.arc

pub enum RendezvousDisposition { pending delivered cancelled detached taken }
struct RendezvousShared[T] implements Drop {
mut:
	mutex &sync.Mutex = sync.new_mutex()
	disposition RendezvousDisposition
	tasks []Task[T]
	wakers []Waker
}
fn (mut shared RendezvousShared[T]) drop() {
	shared.tasks.clear()
	shared.wakers.clear()
	shared.mutex.destroy()
	unsafe { shared.tasks.free(); shared.wakers.free(); free(shared.mutex) }
}
pub struct RendezvousReceiver[T] implements Drop {
	owner arc.Arc[RendezvousShared[T]]
mut:
	dropped bool
}
pub struct RendezvousSender[T] {
	owner arc.Arc[RendezvousShared[T]]
}
pub struct TaskDelivery[T] {
pub:
	ready bool
pub mut:
	tasks []Task[T]
}
pub fn (receiver &RendezvousReceiver[T]) poll_take(context &PollContext) TaskDelivery[T] {
	// The Arc protects storage; the mutex serializes every interior access.
	mut state := unsafe { receiver.owner.get() }
	state.mutex.lock()
	match state.disposition {
		.delivered {
			state.disposition = .taken
			task := state.tasks.pop()
			state.mutex.unlock()
			return TaskDelivery[T]{ ready: true, tasks: [task] }
		}
		.pending {
			state.wakers.clear()
			state.wakers << context.waker.clone()
			state.mutex.unlock()
			return TaskDelivery[T]{}
		}
		else { state.mutex.unlock(); panic('a rendezvous task was polled after its receiver was consumed') }
	}
}
pub fn (receiver &RendezvousReceiver[T]) is_ready() bool {
	mut state := unsafe { receiver.owner.get() }
	state.mutex.lock()
	ready := state.disposition == .delivered && state.tasks[0].is_ready()
	state.mutex.unlock()
	return ready
}
fn take_receiver[T](receiver RendezvousReceiver[T]) RendezvousReceiver[T] { return receiver }
pub fn (receiver RendezvousReceiver[T]) detach() {
	mut owned := take_receiver(receiver)
	defer { owned.drop() }
	mut state := unsafe { owned.owner.get() }
	state.mutex.lock()
	match state.disposition {
		.delivered {
			state.disposition = .taken
			task := state.tasks.pop()
			state.mutex.unlock()
			task.detach()
		}
		.pending { state.disposition = .detached; state.wakers.clear(); state.mutex.unlock() }
		else { state.mutex.unlock(); panic('a rendezvous task was detached after its receiver was consumed') }
	}
}
pub fn (mut receiver RendezvousReceiver[T]) drop() {
	if receiver.dropped { return }
	receiver.dropped = true
	mut state := unsafe { receiver.owner.get() }
	state.mutex.lock()
	if state.disposition == .pending {
		state.disposition = .cancelled
		state.wakers.clear()
		state.mutex.unlock()
	} else if state.disposition == .delivered {
		state.disposition = .cancelled
		task := state.tasks.pop()
		state.mutex.unlock()
		drop_owned(task)
	} else { state.mutex.unlock() }
	receiver.owner.drop()
}
fn take_sender[T](sender RendezvousSender[T]) RendezvousSender[T] { return sender }
pub fn (sender RendezvousSender[T]) deliver(task Task[T]) {
	mut owned := take_sender(sender)
	defer { owned.owner.drop() }
	mut state := unsafe { owned.owner.get() }
	state.mutex.lock()
	match state.disposition {
		.pending {
			state.disposition = .delivered
			state.tasks << task
			mut wake := []Waker{}
			if state.wakers.len > 0 { wake << state.wakers.pop() }
			state.mutex.unlock()
			if wake.len > 0 { wake[0].wake() }
		}
		.cancelled { state.mutex.unlock(); drop_owned(task) }
		.detached { state.mutex.unlock(); task.detach() }
		else { state.mutex.unlock(); panic('a rendezvous task was delivered twice') }
	}
}
pub fn rendezvous[T]() (Task[T], RendezvousSender[T]) {
	mut owner := arc.new(RendezvousShared[T]{})
	receiver := RendezvousReceiver[T]{ owner: owner.clone() }
	sender := RendezvousSender[T]{ owner: owner.clone() }
	// Both endpoints retain the shared state independently. Release the
	// constructor's temporary owner before returning those two owners.
	owner.drop()
	return Task[T]{ kind: .rendezvous, receivers: [receiver] }, sender
}
