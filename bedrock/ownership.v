// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import sync
import sync.arc

pub enum NativeAction {
	cancel_task
	release_services
	unsubscribe_settings
}

fn no_native_resource(_ NativeAction, _ u64) {}

// Rust Arc<dyn HttpClient>, Arc<dyn CredentialsProvider> and Arc<dyn Fs>
// share one host service bundle. Its final owner releases the actual host
// registration; IDs route callbacks and never substitute for ownership.
pub struct NativeServices implements Owned, Drop {
pub:
	id        u64
	lifecycle fn (NativeAction, u64) = no_native_resource
}

@[markused]
fn (mut services NativeServices) drop() {
	if services.id != 0 { services.lifecycle(.release_services, services.id) }
}

struct StateMutex implements Drop {
mut:
	mutex sync.Mutex
}

@[markused]
fn (mut mutex StateMutex) drop() { mutex.mutex.destroy() }

struct StateCell {
mut:
	mutex StateMutex
	state State
}

pub struct StateHandle implements Owned, IClone, Drop {
	inner arc.Arc[StateCell]
}

pub struct WeakState implements Owned, IClone, Drop {
	inner arc.Weak[StateCell]
}

pub fn new_state_handle(state State) StateHandle {
	owner := arc.new(StateCell{ state: state })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.mutex.init()
	}
	return StateHandle{ inner: owner }
}

pub fn (handle &StateHandle) downgrade() WeakState {
	return WeakState{ inner: handle.inner.downgrade() }
}

pub fn (weak &WeakState) upgrade() ?StateHandle {
	if owner := weak.inner.upgrade() { return StateHandle{ inner: owner } }
	return none
}

// Mutation is scoped to this lock. The only unsafe operation obtains mutable
// access to an Arc payload. This helper is module-private: every call site
// returns a known owned result or scalar, and public APIs expose no callback.
fn (handle &StateHandle) update[T](operation fn (mut State) T) T {
	mut cell := unsafe { handle.inner.get() }
	cell.mutex.mutex.lock()
	defer { cell.mutex.mutex.unlock() }
	return operation(mut cell.state)
}

pub fn (handle &StateHandle) snapshot() StateSnapshot {
	return handle.update[StateSnapshot](fn (mut state State) StateSnapshot {
		return state.snapshot()
	})
}

// Explicit lifetime view of an independently-owned snapshot. It cannot escape
// the snapshot owner; use snapshot.clone() for a retained independent copy.
pub fn (snapshot &^a StateSnapshot) settings_view[^a]() &^a Settings { return &snapshot.settings }

struct TaskControl {
	finished  arc.Atomic[bool]
	cancelled arc.Atomic[bool]
}

pub struct TaskTicket implements Owned, IClone, Drop {
pub:
	id u64
mut:
	control ?arc.Weak[TaskControl]
}

pub fn (ticket &TaskTicket) is_alive() bool {
	if weak := ticket.control {
		if mut owner := weak.upgrade() {
			defer { owner.drop() }
			return !owner.get().finished.load() && !owner.get().cancelled.load()
		}
	}
	return false
}

struct TaskOwner implements Owned, IClone, Drop {
	id    u64
	lease arc.Arc[TaskLease]
}

struct TaskLease implements Owned, Drop {
	id       u64
	control  arc.Arc[TaskControl]
	services arc.Arc[NativeServices]
}

fn (task &TaskOwner) ticket() TaskTicket {
	return TaskTicket{ id: task.id, control: task.lease.get().control.downgrade() }
}

fn (task &TaskOwner) finish() { task.lease.get().control.get().finished.store(true) }

@[markused]
fn (mut task TaskLease) drop() {
	if !task.control.get().finished.load() {
		task.control.get().cancelled.store(true)
		task.services.get().lifecycle(.cancel_task, task.id)
	}
	task.control.drop()
	task.services.drop()
}

@[markused]
fn (mut handle StateHandle) drop() { handle.inner.drop() }

@[markused]
fn (mut weak WeakState) drop() { weak.inner.drop() }

@[markused]
fn (mut task TaskOwner) drop() { task.lease.drop() }

// A read of a pending task returns its weak control ticket, not another strong
// task lease. Inspecting deadlines cannot accidentally extend native work.
struct TaskInfo implements IClone, Drop {
	id    u64
	token TaskTicket
}

fn (task &TaskOwner) info() TaskInfo { return TaskInfo{ id: task.id, token: task.ticket() } }

fn (info &TaskInfo) ticket() TaskTicket { return info.token.clone() }

fn (info &TaskInfo) finish() {
	if weak := info.token.control {
		if mut owner := weak.upgrade() {
			owner.get().finished.store(true)
			owner.drop()
		}
	}
}

@[markused]
fn (mut ticket TaskTicket) drop() {
	if mut control := ticket.control { control.drop() }
	ticket.control = none
}

@[markused]
fn (mut info TaskInfo) drop() { info.token.drop() }
