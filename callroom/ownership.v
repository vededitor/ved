// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync
import sync.arc

struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if mutex.initialized {
		mutex.value.destroy()
		mutex.initialized = false
	}
}

struct RoomData implements Owned {
mut:
	id                   u64
	channel_id           ?u64
	live_kit             []LiveKitRoom
	diagnostics          []arc.Arc[callroom.Resource]
	status               RoomStatus
	shared_projects      []arc.Weak[callroom.Resource]
	joined_projects      []arc.Weak[callroom.Resource]
	local                LocalParticipant
	remote               []RemoteParticipant
	pending              []arc.Arc[callroom.User]
	participant_ids      []u64
	pending_calls        u64
	leave_when_empty     bool
	client               arc.Arc[callroom.Resource]
	users                arc.Arc[callroom.Resource]
	empty_followers      []u64
	follows              []Followers
	client_subscriptions []Resource
	subscriptions        []Resource
	completed_senders    []WatchSender
	completed_receivers  []arc.Arc[callroom.Watch]
	pending_updates      []Task
	maintain             []Task
	created              u64
}

pub struct RoomCell implements Owned, Drop {
pub:
	entity_id u64
	host      Host
mut:
	mutex NativeMutex
	// A fixed one-element owned slot lets Drop move the complete payload out
	// before invoking the source on-release logic. Guards never resize it.
	states   []RoomData
	released bool
}

@[markused]
fn (mut cell RoomCell) drop() {
	if cell.released { return }
	cell.released = true
	if cell.states.len > 0 {
		mut state := cell.states.pop()
		if state.status.is_online() {
			task := leave_state(mut state, &cell.host)
			detach_log(task, &cell.host)
		}
		drop_owned(state)
	}
	// The payload was moved out and destroyed above; only the empty slot's
	// allocation remains. This is the destructor for that unique allocation.
	unsafe { cell.states.free() }
	cell.mutex.drop()
}

struct RoomGuard['a] implements Owned, Drop {
mut:
	cell   &'a RoomCell
	data   &'a RoomData
	locked bool = true
}

fn (cell &'a RoomCell) borrow_mut['a]() RoomGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return RoomGuard{ cell: cell, data: unsafe { &inner.states[0] } }
}

@[markused]
fn (mut guard RoomGuard) drop() {
	if guard.locked {
		mut cell := unsafe { guard.cell }
		cell.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct RoomView['a] implements Owned, Drop {
mut:
	guard RoomGuard['a]
}

@[markused]
fn (mut view RoomView) drop() { view.guard.drop() }

pub fn view(owner &'a arc.Arc[callroom.RoomCell]) RoomView['a] {
	return RoomView{ guard: owner.get().borrow_mut() }
}

struct Watch implements Owned {
mut:
	mutex     NativeMutex
	completed bool
	closed    bool
}

struct WatchGuard['a] implements Owned, Drop {
mut:
	data   &'a Watch
	locked bool = true
}

fn (watch &'a Watch) borrow_mut['a]() WatchGuard['a] {
	mut inner := unsafe { watch }
	inner.mutex.value.lock()
	return WatchGuard{ data: inner }
}

@[markused]
fn (mut guard WatchGuard) drop() {
	if guard.locked {
		guard.data.mutex.value.unlock()
		guard.locked = false
	}
}

struct WatchSender implements Owned, Drop {
mut:
	signal   arc.Arc[callroom.Watch]
	released bool
}

@[markused]
fn (mut sender WatchSender) drop() {
	if sender.released { return }
	sender.released = true
	{
		mut guard := sender.signal.get().borrow_mut()
		guard.data.closed = true
		drop_owned(guard)
	}
	sender.signal.drop()
}

fn (sender &WatchSender) send() {
	mut guard := sender.signal.get().borrow_mut()
	guard.data.completed = true
	drop_owned(guard)
}

fn new_watch() arc.Arc[callroom.Watch] {
	owner := arc.new(Watch{})
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

pub struct Failure implements Owned {
pub:
	message string
}

pub struct TaskResult implements IClone {
pub:
	done      bool
	cancelled bool
	rooms     []arc.Arc[callroom.RoomCell]
	resources []arc.Arc[callroom.Resource]
	id        ?u64
	text      ?string
	errors    []arc.Arc[callroom.Failure]
}

fn (result &TaskResult) clone() TaskResult {
	mut rooms := []arc.Arc[callroom.RoomCell]{}
	for i := 0; i < result.rooms.len; i++ { rooms << result.rooms[i].clone() }
	mut resources := []arc.Arc[callroom.Resource]{}
	for i := 0; i < result.resources.len; i++ { resources << result.resources[i].clone() }
	mut errors := []arc.Arc[callroom.Failure]{}
	for i := 0; i < result.errors.len; i++ { errors << result.errors[i].clone() }
	return TaskResult{
		done:      result.done
		cancelled: result.cancelled
		rooms:     rooms
		resources: resources
		id:        result.id
		text:      if text := result.text {
			?string(text.clone())
		} else {
			?string(none)
		}
		errors:    errors
	}
}

fn (result &TaskResult) ensure() ! {
	if result.errors.len > 0 { return error(result.errors[0].get().message.clone()) }
	if result.cancelled { return error('room task cancelled') }
}

fn failed_result(message string) TaskResult {
	return TaskResult{ done: true, errors: [arc.new(Failure{ message: message })] }
}

struct Control implements Owned {
mut:
	mutex     NativeMutex
	cancelled bool
	done      bool
	results   []TaskResult
}

struct ControlGuard['a] implements Owned, Drop {
mut:
	data   &'a Control
	locked bool = true
}

fn (control &'a Control) borrow_mut['a]() ControlGuard['a] {
	mut inner := unsafe { control }
	inner.mutex.value.lock()
	return ControlGuard{ data: inner }
}

@[markused]
fn (mut guard ControlGuard) drop() {
	if guard.locked {
		guard.data.mutex.value.unlock()
		guard.locked = false
	}
}

fn new_control() arc.Arc[callroom.Control] {
	owner := arc.new(Control{})
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

fn (control &Control) checkpoint() ! {
	guard := control.borrow_mut()
	cancelled := guard.data.cancelled
	drop_owned(guard)
	if cancelled { return error('room task cancelled') }
}

fn (control &Control) finish(result TaskResult) {
	mut guard := control.borrow_mut()
	guard.data.done = true
	guard.data.results << result
	drop_owned(guard)
}

fn (control &Control) finishing() {
	mut guard := control.borrow_mut()
	guard.data.done = true
	drop_owned(guard)
}

fn (control &Control) poll() TaskResult {
	guard := control.borrow_mut()
	if guard.data.results.len > 0 {
		result := guard.data.results[0].clone()
		drop_owned(guard)
		return result
	}
	result := TaskResult{ cancelled: guard.data.cancelled }
	drop_owned(guard)
	return result
}

struct TaskLease implements Owned, Drop {
	control arc.Arc[callroom.Control]
mut:
	native   Resource
	released bool
}

@[markused]
fn (mut lease TaskLease) drop() {
	if lease.released { return }
	lease.released = true
	{
		mut guard := lease.control.get().borrow_mut()
		if !guard.data.done { guard.data.cancelled = true }
		drop_owned(guard)
	}
	lease.native.drop()
	lease.control.drop()
}

pub struct Task implements Owned, Drop {
mut:
	lease    arc.Arc[callroom.TaskLease]
	released bool
}

@[markused]
fn (mut task Task) drop() {
	if !task.released {
		task.released = true
		task.lease.drop()
	}
}

fn ready_task(result TaskResult) Task {
	control := new_control()
	control.get().finish(result)
	return Task{ lease: arc.new(TaskLease{ control: control }) }
}

fn failed_task(message string) Task { return ready_task(failed_result(message)) }

pub fn (task &Task) poll() TaskResult { return task.lease.get().control.get().poll() }

pub fn (task &Task) await_result(host &Host) !TaskResult {
	for {
		result := task.poll()
		if result.done {
			result.ensure() or {
				drop_owned(result)
				return err
			}
			return result
		}
		if result.cancelled {
			drop_owned(result)
			return error('room task cancelled')
		}
		drop_owned(result)
		host.wait_io()!
	}
	return error('unreachable room task wait')
}

fn remote_index(data &RoomData, user_id u64) int {
	for i := 0; i < data.remote.len; i++ { if data.remote[i].user_id == user_id { return i } }
	return -1
}

fn sort_remote(mut participants []RemoteParticipant) {
	participants.sort(a.user_id < b.user_id)
}

fn take_remote(mut data RoomData, index int) ?RemoteParticipant {
	mut found := []RemoteParticipant{}
	mut retained := []RemoteParticipant{}
	for data.remote.len > 0 {
		position := data.remote.len - 1
		item := data.remote.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.remote = retained
	if found.len == 0 { return none }
	return found.pop()
}
