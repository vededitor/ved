// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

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

pub struct Factory implements Owned {
pub:
	native Resource
	call   fn (&Resource, &string, arc.Arc[contextserverstore.Configuration]) !arc.Arc[contextserverstore.Server] = missing_factory
}

struct Downstream implements Owned {
	project_id u64
	client     arc.Arc[contextserverstore.Resource]
}

struct StoreData implements Owned {
mut:
	kind              StoreKind
	headless          bool
	project_id        u64
	downstream        []Downstream
	upstream          []arc.Arc[contextserverstore.Resource]
	registry          arc.Arc[contextserverstore.Resource]
	worktrees         arc.Arc[contextserverstore.Resource]
	project           []arc.Weak[contextserverstore.Resource]
	settings          []SettingsEntry
	servers           []ServerState
	server_ids        []string
	update_tasks      []Task
	update_scheduling bool
	factories         []Factory
	directories       []WorkingDirectory
	needs_update      bool
	ai_disabled       bool
	maintain_loop     bool
	subscriptions     []Resource
}

pub struct StoreCell implements Owned {
pub:
	id   u64
	host Host
mut:
	mutex NativeMutex
	data  StoreData
}

struct StoreGuard['a] implements Owned, Drop {
mut:
	cell   &'a StoreCell
	data   &'a StoreData
	locked bool = true
}

fn (cell &'a StoreCell) borrow_mut['a]() StoreGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return StoreGuard{ cell: cell, data: &inner.data }
}

@[markused]
fn (mut guard StoreGuard) drop() {
	if guard.locked {
		mut cell := unsafe { guard.cell }
		cell.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct StoreView['a] implements Owned {
	guard StoreGuard['a]
}

pub fn view(owner &'a arc.Arc[contextserverstore.StoreCell]) StoreView['a] {
	return StoreView{ guard: owner.get().borrow_mut() }
}

pub fn (view &'a StoreView) settings_for_server['a](id &string) ?&'a Settings {
	for i := 0; i < view.guard.data.settings.len; i++ {
		if view.guard.data.settings[i].id == *id { return &view.guard.data.settings[i].settings }
	}
	return none
}

pub fn (view &'a StoreView) server_ids['a]() &'a []string { return &view.guard.data.server_ids }

struct Control implements Owned {
mut:
	mutex     NativeMutex
	cancelled bool
	done      bool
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

fn new_control() arc.Arc[contextserverstore.Control] {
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
	if cancelled { return error('context server task cancelled') }
}

fn (control &Control) finish() {
	mut guard := control.borrow_mut()
	guard.data.done = true
	drop_owned(guard)
}

struct TaskLease implements Owned, Drop {
	control arc.Arc[contextserverstore.Control]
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
	lease    arc.Arc[contextserverstore.TaskLease]
	released bool
}

@[markused]
fn (mut task Task) drop() {
	if !task.released {
		task.released = true
		task.lease.drop()
	}
}

fn ready_task() Task {
	control := new_control()
	control.get().finish()
	return Task{ lease: arc.new(TaskLease{ control: control }) }
}

fn server_index(data &StoreData, id &string) int {
	for i := 0; i < data.servers.len; i++ { if data.servers[i].id == *id { return i } }
	return -1
}

fn settings_index(entries &[]SettingsEntry, id &string) int {
	for i := 0; i < entries.len; i++ { if entries[i].id == *id { return i } }
	return -1
}

fn take_state(mut data StoreData, id &string) ?ServerState {
	mut found := []ServerState{}
	mut retained := []ServerState{}
	for data.servers.len > 0 {
		item := data.servers.pop()
		if item.id == *id { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	data.servers = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn clear_tasks(mut tasks []Task) {
	for tasks.len > 0 {
		task := tasks.pop()
		drop_owned(task)
	}
}
