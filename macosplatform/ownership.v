// SPDX-License-Identifier: Apache-2.0
module macosplatform

import sync
import sync.arc

// The concrete owner makes the Arc destructor an explicit native boundary.
// It still clones and weakens the same atomic Arc allocation; no state copy or
// reference-count emulation is involved.
pub struct Platform implements IClone, Drop {
mut:
	inner arc.Arc[macosplatform.PlatformCell]
}

pub fn (owner &Platform) clone() Platform { return Platform{ inner: owner.inner.clone() } }

@[markused]
fn (mut owner Platform) drop() { owner.inner.drop() }

fn (owner &'a Platform) get['a]() &'a PlatformCell { return owner.inner.get() }

pub fn (owner &Platform) downgrade() arc.Weak[macosplatform.PlatformCell] {
	return owner.inner.downgrade()
}

pub struct ErrorOwner implements IClone, Drop {
mut:
	inner arc.Arc[macosplatform.Failure]
}

fn (owner &ErrorOwner) clone() ErrorOwner { return ErrorOwner{ inner: owner.inner.clone() } }

@[markused]
fn (mut owner ErrorOwner) drop() { owner.inner.drop() }

pub fn (owner &'a ErrorOwner) get['a]() &'a Failure { return owner.inner.get() }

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

struct PlatformData implements Owned {
mut:
	background                 arc.Arc[macosplatform.Resource]
	foreground                 arc.Arc[macosplatform.Resource]
	text_system                arc.Arc[macosplatform.Resource]
	renderer                   arc.Arc[macosplatform.Resource]
	keyboard_mapper            arc.Arc[macosplatform.Resource]
	cursor_visible             arc.Atomic[bool]
	notifications              arc.Arc[macosplatform.Resource]
	headless                   bool
	policy                     ActivationPolicy
	application_created        bool
	general_pasteboard         []arc.Arc[macosplatform.Resource]
	find_pasteboard            []arc.Arc[macosplatform.Resource]
	callbacks                  []CallbackEntry
	thermal_observer           []arc.Arc[macosplatform.Resource]
	power_observer             []arc.Arc[macosplatform.Resource]
	power_observers_registered bool
	menu_actions               []Action
	dock_menu                  []arc.Arc[macosplatform.Resource]
	menus                      []Menu
	menus_set                  bool
}

pub struct PlatformCell implements Owned, Drop {
pub:
	host    Host
	classes arc.Arc[macosplatform.Classes]
mut:
	data     PlatformData
	mutex    NativeMutex
	released bool
}

@[markused]
fn (mut cell PlatformCell) drop() {
	if cell.released { return }
	cell.released = true
	cell.classes.drop()
	release_platform_data(mut cell.data)
	cell.mutex.drop()
}

fn release_platform_data(mut data PlatformData) { drop_owned(data) }

struct PlatformGuard['a] implements Owned, Drop {
mut:
	cell   &'a PlatformCell
	data   &'a PlatformData
	locked bool = true
}

fn (cell &'a PlatformCell) borrow_mut['a]() PlatformGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return PlatformGuard{ cell: cell, data: &inner.data }
}

@[markused]
fn (mut guard PlatformGuard) drop() {
	if guard.locked {
		mut inner := unsafe { guard.cell }
		inner.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct PlatformView['a] implements Owned, Drop {
mut:
	guard PlatformGuard['a]
}

@[markused]
fn (mut view PlatformView) drop() { view.guard.drop() }

pub fn view(owner &'a Platform) PlatformView['a] {
	return PlatformView{ guard: owner.get().borrow_mut() }
}

pub fn (view &PlatformView) headless() bool { return view.guard.data.headless }

pub fn (view &PlatformView) activation_policy() ActivationPolicy { return view.guard.data.policy }

pub fn (view &PlatformView) application_created() bool {
	return view.guard.data.application_created
}

pub fn (view &'a PlatformView) menu_actions['a]() &'a []Action {
	return &view.guard.data.menu_actions
}

pub struct Failure implements Owned {
pub:
	message string
}

pub struct TaskResult implements IClone {
pub:
	done                bool
	cancelled           bool
	boolean             bool
	paths               []string
	paths_present       bool
	credentials_present bool
	username            string
	password            []u8
	objects             []arc.Arc[macosplatform.Resource]
	errors              []ErrorOwner
}

fn (value &TaskResult) clone() TaskResult {
	mut errors := []ErrorOwner{}
	for i := 0; i < value.errors.len; i++ { errors << value.errors[i].clone() }
	return TaskResult{ done: value.done, cancelled: value.cancelled, boolean: value.boolean, paths: value.paths.clone(), paths_present: value.paths_present, credentials_present: value.credentials_present, username: value.username.clone(), password: value.password.clone(), objects: clone_objects(&value.objects), errors: errors }
}

fn failure(message string) TaskResult {
	return TaskResult{ done: true, errors: [ErrorOwner{ inner: arc.new(Failure{ message: message }) }] }
}

fn (result &TaskResult) ensure() ! {
	if result.errors.len > 0 { return error(result.errors[0].get().message.clone()) }
	if result.cancelled { return error('platform task cancelled') }
}

struct Signal implements Owned {
mut:
	mutex           NativeMutex
	completed       bool
	cancelled       bool
	sender_closed   bool
	receiver_closed bool
	results         []TaskResult
}

struct SignalGuard['a] implements Owned, Drop {
mut:
	data   &'a Signal
	locked bool = true
}

fn (signal &'a Signal) borrow_mut['a]() SignalGuard['a] {
	mut inner := unsafe { signal }
	inner.mutex.value.lock()
	return SignalGuard{ data: inner }
}

@[markused]
fn (mut guard SignalGuard) drop() {
	if guard.locked {
		guard.data.mutex.value.unlock()
		guard.locked = false
	}
}

fn new_signal() arc.Arc[macosplatform.Signal] {
	owner := arc.new(Signal{})
	mut inner := unsafe { owner.get() }
	inner.mutex.value.init()
	inner.mutex.initialized = true
	return owner
}

fn (signal &Signal) finish(result TaskResult) {
	mut guard := signal.borrow_mut()
	if guard.data.completed || guard.data.receiver_closed {
		drop_owned(guard)
		drop_owned(result)
		return
	}
	guard.data.completed = true
	guard.data.results << result
	drop_owned(guard)
}

fn (signal &Signal) poll() TaskResult {
	guard := signal.borrow_mut()
	if guard.data.results.len > 0 {
		result := guard.data.results[0].clone()
		drop_owned(guard)
		return result
	}
	cancelled := guard.data.cancelled
	closed := guard.data.sender_closed
	drop_owned(guard)
	if closed { return failure('oneshot sender was dropped') }
	return TaskResult{ cancelled: cancelled }
}

struct Sender implements Owned, Drop {
mut:
	signal   arc.Arc[macosplatform.Signal]
	released bool
}

@[markused]
fn (mut sender Sender) drop() {
	if sender.released { return }
	sender.released = true
	mut guard := sender.signal.get().borrow_mut()
	guard.data.sender_closed = true
	drop_owned(guard)
	sender.signal.drop()
}

fn (sender &Sender) send(result TaskResult) { sender.signal.get().finish(result) }

pub struct Receiver implements Owned, Drop {
mut:
	signal   arc.Arc[macosplatform.Signal]
	released bool
}

@[markused]
fn (mut receiver Receiver) drop() {
	if receiver.released { return }
	receiver.released = true
	mut guard := receiver.signal.get().borrow_mut()
	guard.data.receiver_closed = true
	drop_owned(guard)
	receiver.signal.drop()
}

pub fn (receiver &Receiver) poll() TaskResult { return receiver.signal.get().poll() }

pub fn (receiver &Receiver) await_result(host &Host) !TaskResult {
	return await_signal(&receiver.signal, host)
}

fn await_signal(signal &arc.Arc[macosplatform.Signal], host &Host) !TaskResult {
	for {
		result := signal.get().poll()
		if result.done {
			result.ensure() or {
				drop_owned(result)
				return err
			}
			return result
		}
		if result.cancelled {
			drop_owned(result)
			return error('platform task cancelled')
		}
		drop_owned(result)
		host.wait_io()!
	}
	return error('unreachable signal wait')
}

struct TaskLease implements Owned, Drop {
mut:
	signal   arc.Arc[macosplatform.Signal]
	native   Resource
	released bool
}

@[markused]
fn (mut lease TaskLease) drop() {
	if lease.released { return }
	lease.released = true
	mut guard := lease.signal.get().borrow_mut()
	if !guard.data.completed { guard.data.cancelled = true }
	drop_owned(guard)
	lease.native.drop()
	lease.signal.drop()
}

pub struct Task implements Owned, Drop {
mut:
	lease    arc.Arc[macosplatform.TaskLease]
	released bool
}

@[markused]
fn (mut task Task) drop() {
	if !task.released {
		task.released = true
		task.lease.drop()
	}
}

pub fn (task &Task) poll() TaskResult { return task.lease.get().signal.get().poll() }

pub fn (task &Task) await_result(host &Host) !TaskResult {
	return await_signal(&task.lease.get().signal, host)
}

fn ready_task(result TaskResult) Task {
	signal := new_signal()
	signal.get().finish(result)
	return Task{ lease: arc.new(TaskLease{ signal: signal }) }
}

fn failed_task(message string) Task { return ready_task(failure(message)) }
