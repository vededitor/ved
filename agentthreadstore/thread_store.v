// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/agent/src/thread_store.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module agentthreadstore

import sync
import sync.arc

pub struct DateTime implements Copy {
pub:
	seconds i64
	nanoseconds u32
}

pub struct DbThreadMetadata implements IClone {
pub:
	id string
	title string
	updated_at DateTime
	created_at ?DateTime
	folder_paths []string
	parent_session_id ?string
}

// The database owns the wire representation of all sibling DbThread fields.
// This payload is opaque here, just as the Rust store passes DbThread unchanged.
pub struct DbThread implements IClone {
pub:
	payload string
}

struct ReloadSignal {
	done arc.Atomic[bool]
}

pub struct ReloadTask {
	signal arc.Arc[ReloadSignal]
}

pub fn (task &ReloadTask) clone() ReloadTask { return ReloadTask{signal: task.signal.clone()} }
pub fn (task &ReloadTask) completed() bool { return task.signal.get().done.load() }

@[heap]
struct StoreState implements Drop {
mut:
	threads []DbThreadMetadata
	reload ?ReloadTask
	lock sync.Mutex
	dropped bool
}

fn (mut state StoreState) drop() {
	if state.dropped { return }
	state.dropped = true
	drop_owned(state.threads)
	drop_owned(state.reload)
	state.lock.destroy()
}

pub struct ThreadStore {
	state arc.Arc[StoreState]
}

pub fn (store &ThreadStore) clone() ThreadStore { return ThreadStore{state: store.state.clone()} }

pub interface Host {
mut:
	connect() !
	list_threads() ![]DbThreadMetadata
	load_thread(id &string) !LoadedThread
	save_thread(id &string, record &DbThread, folder_paths &[]string) !
	delete_thread(id &string) !
	delete_threads() !
	schedule_reload(job ReloadJob)
	set_global(store ThreadStore)
	get_global() ?ThreadStore
	notify()
}

pub fn init_global(mut host Host) { host.set_global(new(mut host)) }

pub fn global(mut host Host) ThreadStore {
	return host.get_global() or { panic('GlobalThreadStore is not initialized') }
}

pub fn try_global(mut host Host) ?ThreadStore { return host.get_global() }

pub fn new(mut host Host) ThreadStore {
	mut state := StoreState{}
	state.lock.init()
	store := ThreadStore{state: arc.new(state)}
	store.reload(mut host)
	return store
}

/// Resolves when the most recently initiated reload has completed.
/// Callers that need to read `entries()` and can't tolerate the initial
/// empty state must await this before reading.
pub fn (store &ThreadStore) reload_task() ReloadTask {
	mut state := unsafe { &StoreState(store.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	if task := state.reload { return task.clone() }
	panic('reload task was not initialized')
}

pub fn (store &ThreadStore) thread_from_session_id(session_id &string) ?DbThreadMetadata {
	mut state := unsafe { &StoreState(store.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	for record in state.threads {
		if record.id == *session_id { return record.clone() }
	}
	return none
}

pub struct LoadedThread {
pub:
	value ?DbThread
}

pub struct LoadTask {
	id string
}

pub fn (_ &ThreadStore) load_thread(id string) LoadTask { return LoadTask{id: id} }
pub fn (task LoadTask) run(mut host Host) !LoadedThread {
	host.connect()!
	return host.load_thread(&task.id)
}

pub enum MutationKind { save delete_one delete_all }

pub struct MutationTask {
	kind MutationKind
	id string
	record DbThread
	folder_paths []string
	store arc.Weak[StoreState]
}

pub fn (store &ThreadStore) save_thread(id string, record DbThread, folder_paths []string) MutationTask {
	return MutationTask{kind: .save, id: id, record: record, folder_paths: folder_paths, store: store.state.downgrade()}
}

pub fn (store &ThreadStore) delete_thread(id string) MutationTask {
	return MutationTask{kind: .delete_one, id: id, store: store.state.downgrade()}
}

pub fn (store &ThreadStore) delete_threads() MutationTask {
	return MutationTask{kind: .delete_all, store: store.state.downgrade()}
}

pub fn (task MutationTask) run(mut host Host) ! {
	host.connect()!
	match task.kind {
		.save { host.save_thread(&task.id, &task.record, &task.folder_paths)! }
		.delete_one { host.delete_thread(&task.id)! }
		.delete_all { host.delete_threads()! }
	}
	state := task.store.upgrade() or { return error('record store was released') }
	store := ThreadStore{state: state}
	store.reload(mut host)
}

pub fn (store &ThreadStore) reload(mut host Host) {
	task, job := store.spawn_reload()
	mut state := unsafe { &StoreState(store.state.get()) }
	state.lock.lock()
	state.reload = task
	state.lock.unlock()
	host.schedule_reload(job)
}

pub struct ReloadJob {
	store arc.Weak[StoreState]
	signal arc.Weak[ReloadSignal]
}

pub fn (store &ThreadStore) spawn_reload() (ReloadTask, ReloadJob) {
	signal := arc.new(ReloadSignal{done: arc.new_atomic(false)})
	job := ReloadJob{store: store.state.downgrade(), signal: signal.downgrade()}
	return ReloadTask{signal: signal}, job
}

// Native foreground scheduling executes this job. The weak signal cancels work
// when every clone of the source Shared<Task<()>> has been dropped.
pub fn (job ReloadJob) run(mut host Host) {
	signal := job.signal.upgrade() or { return }
	defer { signal.get().done.store(true) }
	host.connect() or { return }
	threads := host.list_threads() or { return }
	owner := job.store.upgrade() or { return }
	mut state := unsafe { &StoreState(owner.get()) }
	state.lock.lock()
	state.threads.clear()
	for record in threads {
		if record.parent_session_id != none { continue }
		state.threads << record.clone()
	}
	state.lock.unlock()
	host.notify()
}

pub fn (store &ThreadStore) is_empty() bool {
	mut state := unsafe { &StoreState(store.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	return state.threads.len == 0
}

pub fn (store &ThreadStore) entries() []DbThreadMetadata {
	mut state := unsafe { &StoreState(store.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	mut entries := []DbThreadMetadata{cap: state.threads.len}
	for record in state.threads { entries << record.clone() }
	return entries
}

pub fn (store &ThreadStore) entry_ids() []string {
	mut state := unsafe { &StoreState(store.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	mut ids := []string{cap: state.threads.len}
	for record in state.threads { ids << record.id.clone() }
	return ids
}

pub struct MissingHost {}
fn missing() IError { return error('Thread database/GPUI executor adapter is not connected') }
pub fn (_ &MissingHost) connect() ! { return missing() }
pub fn (_ &MissingHost) list_threads() ![]DbThreadMetadata { return missing() }
pub fn (_ &MissingHost) load_thread(_ &string) !LoadedThread { return missing() }
pub fn (_ &MissingHost) save_thread(_ &string, _ &DbThread, _ &[]string) ! { return missing() }
pub fn (_ &MissingHost) delete_thread(_ &string) ! { return missing() }
pub fn (_ &MissingHost) delete_threads() ! { return missing() }
pub fn (_ &MissingHost) schedule_reload(_ ReloadJob) { panic(missing().msg()) }
pub fn (_ &MissingHost) set_global(_ ThreadStore) { panic(missing().msg()) }
pub fn (_ &MissingHost) get_global() ?ThreadStore { panic(missing().msg()) }
pub fn (_ &MissingHost) notify() { panic(missing().msg()) }
