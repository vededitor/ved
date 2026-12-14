// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

import log
import sync.arc

pub enum OsWatcherKind {
	native
	poll
}

pub fn (kind OsWatcherKind) is_recursive(platform Platform) bool {
	return kind == .poll || platform in [.macos, .windows]
}

pub struct UserCallback implements IClone {
pub:
	resource arc.Arc[NativeResource]
	call     fn (&NativeResource, &NotifyEvent) ! = unavailable_callback
}

fn unavailable_callback(_ &NativeResource, _ &NotifyEvent) ! {
	return error('connect notify callback')
}

pub type Callback = PathCallback | UserCallback

pub fn (callback &Callback) clone() Callback {
	return match callback {
		PathCallback {
			Callback(PathCallback{ pending: callback.pending.clone(), root: callback.root.clone(), watched_root: callback.watched_root.clone(), case_insensitive: callback.case_insensitive })
		}
		UserCallback { Callback(UserCallback{ resource: callback.resource.clone(), call: callback.call }) }
	}
}

fn (callback &Callback) invoke(event &NotifyEvent) ! {
	match callback {
		PathCallback { callback.receive(event)! }
		UserCallback { callback.call(callback.resource.get(), event)! }
	}
}

struct WatcherRegistrationState implements IClone {
	callback Callback
	key      WatchKey
}

struct WatcherEntry implements IClone {
	id           u32
	registration WatcherRegistrationState
}

pub struct WatcherState {
mut:
	watchers          []WatcherEntry
	paths             WatchPaths
	cooldown_until    ?u64
	last_registration u32
}

pub fn (state &WatcherState) is_native_watch_limit_cooldown_active(now u64) bool {
	if until := state.cooldown_until { return until > now }
	return false
}

pub fn (mut state WatcherState) start_native_watch_limit_cooldown(path &string, now u64, seconds u64) {
	should_log := !state.is_native_watch_limit_cooldown_active(now)
	state.cooldown_until = now + seconds * 1000
	if should_log {
		log.warn('OS file watch limit reached while watching ${*path}; skipping new native file watcher registrations for ${seconds} seconds')
	}
}

struct StateCell {
mut:
	gate  MutexResource
	state WatcherState
}

struct BackendCell {
mut:
	gate        MutexResource
	initialized bool
	backend     Backend
}

pub struct OsServices implements IClone {
pub:
	scheduler   Scheduler
	channel     EventChannel
	diagnostics Diagnostics
	factory     BackendFactory
	rules       PathRules
	probe       SystemProbe = new_system_probe()
}

pub fn placeholder_os_services() OsServices {
	return OsServices{ scheduler: placeholder_scheduler(), channel: placeholder_event_channel(), diagnostics: placeholder_diagnostics(), factory: placeholder_backend_factory() }
}

struct OsWatcherInner implements Drop {
	kind      OsWatcherKind
	recursive bool
	rules     PathRules
	interval  u64
	cooldown  u64
mut:
	state         arc.Arc[StateCell]
	backend       arc.Arc[BackendCell]
	channel       EventChannel
	dispatch_task Task
	diagnostics   Diagnostics
	factory       BackendFactory
	scheduler     Scheduler
}

fn (mut inner OsWatcherInner) drop() {
	inner.dispatch_task.resource.drop()
	inner.backend.drop()
	inner.channel.resource.drop()
	inner.state.drop()
	inner.diagnostics.resource.drop()
	inner.factory.resource.drop()
	inner.scheduler.resource.drop()
}

pub struct OsWatcher implements IClone {
	inner arc.Arc[OsWatcherInner]
}

pub fn new_os_watcher(kind OsWatcherKind, services OsServices) !OsWatcher {
	return construct_os_watcher(kind, services, placeholder_backend(), false)
}

pub fn with_backend(kind OsWatcherKind, services OsServices, backend Backend) !OsWatcher {
	return construct_os_watcher(kind, services, backend, true)
}

fn construct_os_watcher(kind OsWatcherKind, services OsServices, backend Backend, initialized bool) !OsWatcher {
	state := arc.new(StateCell{ gate: new_mutex_resource() })
	job := arc.new(DispatchJob{ kind: kind, state: state.clone(), channel: services.channel.clone(), scheduler: services.scheduler.clone(), rules: services.rules, diagnostics: services.diagnostics.clone() })
	task := services.scheduler.spawn_dispatch(services.scheduler.resource.get(), job)!
	return OsWatcher{ inner: arc.new(OsWatcherInner{ kind: kind, recursive: kind.is_recursive(services.rules.platform), rules: services.rules, interval: poll_interval(&services.probe), cooldown: native_watch_limit_cooldown(&services.probe), state: state, backend: arc.new(BackendCell{ gate: new_mutex_resource(), initialized: initialized, backend: backend }), channel: services.channel.clone(), dispatch_task: task, diagnostics: services.diagnostics.clone(), factory: services.factory.clone(), scheduler: services.scheduler.clone() }) }
}

pub struct EventSink implements IClone {
	kind        OsWatcherKind
	channel     EventChannel
	diagnostics Diagnostics
}

pub fn (watcher &OsWatcher) event_sink() EventSink {
	inner := watcher.inner.get()
	return EventSink{ kind: inner.kind, channel: inner.channel.clone(), diagnostics: inner.diagnostics.clone() }
}

pub fn (sink &EventSink) send(event EventResult) {
	if event.ok {
		sink.diagnostics.record(sink.diagnostics.resource.get(), &Diagnostic{ kind: sink.kind, operation: 'event', paths: event.event.paths.clone(), detail: event.event.kind.str(), rescan: event.event.rescan })
	} else {
		sink.diagnostics.record(sink.diagnostics.resource.get(), &Diagnostic{ kind: sink.kind, operation: 'error', paths: event.failure.paths.clone(), detail: event.failure.message.clone() })
	}
	enqueue(&sink.channel, event)
}

pub fn enqueue(channel &EventChannel, event EventResult) {
	if event.ok && event.event.kind == .access { return }
	channel.send(channel.resource.get(), event) or {}
}

pub fn (watcher &OsWatcher) is_recursive() bool { return watcher.inner.get().recursive }

pub struct RegistrationOutcome implements Copy {
pub:
	id ?u32
}

pub fn (watcher &OsWatcher) add(raw_path string, case_insensitive bool, callback Callback) !RegistrationOutcome {
	inner := watcher.inner.get()
	path := inner.rules.sanitized(&raw_path, true)!
	key := for_registration(&path, case_insensitive, &inner.rules)!
	mut cell := unsafe { inner.state.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	mut new_path := false
	mut covered := false
	mut ancestor := WatchKey{}
	if cell.state.paths.contains(&key) {
		watcher.rewatch_if_stale(mut cell.state, &path, &key)!
	} else {
		new_path = true
		parent := cell.state.paths.covering_ancestor(&path, inner.recursive, &inner.rules)!
		if parent.found {
			covered = true
			ancestor = parent.key.clone()
		} else {
			now := inner.scheduler.now(inner.scheduler.resource.get())
			if inner.kind == .native && cell.state.is_native_watch_limit_cooldown_active(now) {
				inner.diagnostics.record(inner.diagnostics.resource.get(), &Diagnostic{ kind: inner.kind, operation: 'watch_skipped', paths: [path.clone()], detail: 'Native watch limit cooldown is active; registration will be retried' })
				return RegistrationOutcome{}
			}
			result := watcher.watch_backend(&path)
			if !result.ok {
				if inner.kind == .native && is_max_files_watch_error(&result.failure) {
					cell.state.start_native_watch_limit_cooldown(&path, now, inner.cooldown)
					return RegistrationOutcome{}
				}
				return error(result.failure.message)
			}
		}
	}
	id := cell.state.last_registration
	cell.state.last_registration++
	cell.state.watchers << WatcherEntry{ id: id, registration: WatcherRegistrationState{ callback: callback, key: key.clone() } }
	if !new_path {
		if index := cell.state.paths.get_mut(&key) {
			cell.state.paths.entries[index].registration.watcher_ids << id
		}
	} else {
		if covered {
			cell.state.paths.add_covered(&ancestor, CoveredEntry{ depth: path_depth(&path, &inner.rules), key: key.clone() }, &inner.rules)
		}
		cell.state.paths.insert(key, PathRegistrationState{ path: path, watcher_ids: [id], watched: !covered, ancestor: ancestor }, &inner.rules)
	}
	return RegistrationOutcome{ id: id }
}

fn (watcher &OsWatcher) rewatch_if_stale(mut state WatcherState, path &string, key &WatchKey) ! {
	index := state.paths.get_mut(key) or { return }
	if !state.paths.entries[index].registration.stale { return }
	old := watcher.unwatch_backend(path)
	if !old.ok { log.error(old.failure.message) }
	result := watcher.watch_backend(path)
	if !result.ok { return error(result.failure.message) }
	state.paths.entries[index].registration.stale = false
}

pub fn (watcher &OsWatcher) rewatch(path &string, key &WatchKey) ! {
	inner := watcher.inner.get()
	mut cell := unsafe { inner.state.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	watcher.rewatch_if_stale(mut cell.state, path, key)!
}

pub fn (watcher &OsWatcher) remove(id u32) {
	inner := watcher.inner.get()
	mut cell := unsafe { inner.state.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	mut found := -1
	for index, entry in cell.state.watchers {
		if entry.id == id {
			found = index
			break
		}
	}
	if found < 0 { return }
	key := cell.state.watchers[found].registration.key.clone()
	cell.state.watchers.delete(found)
	index := cell.state.paths.get_mut(&key) or { return }
	for position := cell.state.paths.entries[index].registration.watcher_ids.len - 1; position >= 0; position-- {
		if cell.state.paths.entries[index].registration.watcher_ids[position] == id {
			cell.state.paths.entries[index].registration.watcher_ids.delete(position)
		}
	}
	if cell.state.paths.entries[index].registration.watcher_ids.len > 0 { return }
	if cell.state.paths.entries[index].registration.watched {
		watcher.release_watch(mut cell.state, key)
		return
	}
	ancestor := cell.state.paths.entries[index].registration.ancestor.clone()
	depth := path_depth(&cell.state.paths.entries[index].registration.path, &inner.rules)
	cell.state.paths.remove(&key, &inner.rules) or {}
	parent := cell.state.paths.get_mut(&ancestor) or { return }
	retained := cell.state.paths.entries[parent].registration.watcher_ids.len == 0
	if !cell.state.paths.entries[parent].registration.watched { return }
	mut blocked := false
	for at := cell.state.paths.entries[parent].registration.covered.len - 1; at >= 0; at-- {
		entry := &cell.state.paths.entries[parent].registration.covered[at]
		if entry.depth == depth && key_equal(&entry.key, &key) {
			blocked = at == 0
			cell.state.paths.entries[parent].registration.covered.delete(at)
		}
	}
	if retained && blocked { watcher.release_watch(mut cell.state, ancestor) }
}

fn (watcher &OsWatcher) release_watch(mut state WatcherState, key WatchKey) {
	inner := watcher.inner.get()
	mut released := state.paths.remove(&key, &inner.rules) or { return }
	if !released.watched {
		state.paths.insert(key, released, &inner.rules)
		return
	}
	mut pending := released.covered.clone()
	released.covered.clear()
	for pending.len > 0 {
		entry := pending[0].clone()
		pending.delete(0)
		index := state.paths.get_mut(&entry.key) or { continue }
		path := state.paths.entries[index].registration.path.clone()
		mut watched := false
		mut ancestor := WatchKey{}
		parent := state.paths.covering_ancestor(&path, inner.recursive, &inner.rules) or {
			log.error(err.msg())
			pending.insert(0, entry)
			released.covered = pending
			state.paths.insert(key, released, &inner.rules)
			return
		}
		if parent.found {
			state.paths.add_covered(&parent.key, entry.clone(), &inner.rules)
			ancestor = parent.key.clone()
		} else if watcher.watch_replacement(mut state, &path) {
			watched = true
		} else {
			pending.insert(0, entry)
			released.covered = pending
			state.paths.insert(key, released, &inner.rules)
			return
		}
		if current := state.paths.get_mut(&entry.key) {
			state.paths.entries[current].registration.watched = watched
			state.paths.entries[current].registration.covered.clear()
			state.paths.entries[current].registration.ancestor = ancestor
			state.paths.entries[current].registration.stale = false
		}
	}
	result := watcher.unwatch_backend(&released.path)
	if !result.ok { log.error(result.failure.message) }
}

fn (watcher &OsWatcher) watch_replacement(mut state WatcherState, path &string) bool {
	inner := watcher.inner.get()
	now := inner.scheduler.now(inner.scheduler.resource.get())
	if inner.kind == .native && state.is_native_watch_limit_cooldown_active(now) { return false }
	result := watcher.watch_backend(path)
	if result.ok { return true }
	if inner.kind == .native && is_max_files_watch_error(&result.failure) {
		state.start_native_watch_limit_cooldown(path, now, inner.cooldown)
	}
	log.error('failed to restore watch for ${*path}; retaining its covering watch: ${result.failure.message}')
	return false
}

pub fn (watcher &OsWatcher) ensure_backend() ! {
	inner := watcher.inner.get()
	mut cell := unsafe { inner.backend.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	if !cell.initialized {
		backend := inner.factory.create(inner.factory.resource.get(), inner.kind, watcher.event_sink(), inner.interval, inner.kind == .native) or {
			if err is WatchFailure {
				watcher.record_backend_error(&err)
			} else {
				watcher.record_backend_error(&WatchFailure{ notify: false, message: err.msg() })
			}
			return err
		}
		cell.backend = backend
		cell.initialized = true
	}
}

pub fn (watcher &OsWatcher) record_backend_error(failure &WatchFailure) {
	inner := watcher.inner.get()
	inner.diagnostics.record(inner.diagnostics.resource.get(), &Diagnostic{ kind: inner.kind, operation: 'backend_error', paths: failure.paths.clone(), detail: failure.message.clone() })
}

fn (watcher &OsWatcher) watch_backend(path &string) OperationResult {
	watcher.ensure_backend() or {
		if err is WatchFailure {
			return OperationResult{ ok: false, failure: WatchFailure{ kind: err.kind, notify: err.notify, message: err.message.clone(), paths: err.paths.clone() } }
		}
		return OperationResult{ ok: false, failure: WatchFailure{ notify: false, message: err.msg() } }
	}
	inner := watcher.inner.get()
	mut cell := unsafe { inner.backend.get() }
	cell.gate.mutex.lock()
	result := cell.backend.backend_watch(path, inner.recursive)
	cell.gate.mutex.unlock()
	inner.diagnostics.record(inner.diagnostics.resource.get(), &Diagnostic{
		kind:      inner.kind
		operation: if result.ok {
			'watch'
		} else {
			'watch_error'
		}
		paths:     [path.clone()]
		detail:    if result.ok {
			'recursive=${inner.recursive}'
		} else {
			result.failure.message.clone()
		}
	})
	return result
}

fn (watcher &OsWatcher) unwatch_backend(path &string) OperationResult {
	inner := watcher.inner.get()
	mut cell := unsafe { inner.backend.get() }
	cell.gate.mutex.lock()
	result := if cell.initialized { cell.backend.backend_unwatch(path) } else { OperationResult{} }
	cell.gate.mutex.unlock()
	inner.diagnostics.record(inner.diagnostics.resource.get(), &Diagnostic{
		kind:      inner.kind
		operation: if result.ok {
			'unwatch'
		} else {
			'unwatch_error'
		}
		paths:     [path.clone()]
		detail:    if result.ok {
			''.clone()
		} else {
			result.failure.message.clone()
		}
	})
	if !result.ok && result.failure.kind == .watch_not_found { return OperationResult{} }
	return result
}
