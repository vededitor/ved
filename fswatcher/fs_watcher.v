// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

import log
import sync.arc

struct PendingEventsCell {
mut:
	gate  MutexResource
	paths []PathEvent
}

pub struct PendingEvents implements IClone {
	inner  arc.Arc[PendingEventsCell]
	signal SignalChannel
	rules  PathRules
}

pub fn new_pending_events(signal SignalChannel, rules PathRules) PendingEvents {
	return PendingEvents{ inner: arc.new(PendingEventsCell{ gate: new_mutex_resource() }), signal: signal, rules: rules }
}

fn (pending &PendingEvents) push(events []PathEvent) {
	mut cell := unsafe { pending.inner.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	if enqueue_path_events(mut cell.paths, events, &pending.rules) {
		pending.signal.send(pending.signal.resource.get()) or {}
	}
}

pub fn (pending &PendingEvents) take() []PathEvent {
	mut cell := unsafe { pending.inner.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	paths := cell.paths.clone()
	cell.paths.clear()
	return paths
}

pub struct PathCallback implements IClone {
	pending          PendingEvents
	root             string
	watched_root     string
	case_insensitive bool
}

fn (callback &PathCallback) receive(event &NotifyEvent) ! {
	mut cell := unsafe { callback.pending.inner.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	if push_notify_event(mut cell.paths, &callback.root, callback.case_insensitive, &callback.watched_root, event, &callback.pending.rules)! {
		callback.pending.signal.send(callback.pending.signal.resource.get()) or {}
	}
}

pub struct FsWatcherRegistration implements IClone {
pub:
	id         u32
	os_watcher OsWatcher
}

pub struct RegistrationAttempt implements IClone {
	// Use registration_clone() to obtain another owner of the optional payload.
	// Keeping it private avoids optional-owned field projections at call sites.
	registration ?FsWatcherRegistration
pub:
	registered bool
}

pub fn (attempt &RegistrationAttempt) registration_clone() ?FsWatcherRegistration {
	if value := attempt.registration { return value.clone() }
	return none
}

struct FsRegistrationEntry implements IClone {
	key          WatchKey
	registration FsWatcherRegistration
}

struct RegistrationsCell {
mut:
	gate    MutexResource
	entries []FsRegistrationEntry
}

struct PendingTaskEntry implements IClone {
	path string
	task Task
}

struct PendingTasksCell {
mut:
	gate    MutexResource
	entries []PendingTaskEntry
}

struct FsWatcherOwner implements Drop {
	rules    PathRules
	interval u64
mut:
	native        OsWatcher
	poll          OsWatcher
	fs            FileSystem
	scheduler     Scheduler
	pending       PendingEvents
	registrations arc.Arc[RegistrationsCell]
	pending_tasks arc.Arc[PendingTasksCell]
}

fn (mut owner FsWatcherOwner) drop() {
	mut pending := unsafe { owner.pending_tasks.get() }
	pending.gate.mutex.lock()
	pending.entries.clear()
	pending.gate.mutex.unlock()
	mut registrations := unsafe { owner.registrations.get() }
	registrations.gate.mutex.lock()
	old := registrations.entries.clone()
	registrations.entries.clear()
	registrations.gate.mutex.unlock()
	for entry in old { entry.registration.os_watcher.remove(entry.registration.id) }
	owner.pending_tasks.drop()
	owner.registrations.drop()
	owner.pending.inner.drop()
	owner.pending.signal.resource.drop()
	owner.native.inner.drop()
	owner.poll.inner.drop()
	owner.fs.resource.drop()
	owner.scheduler.resource.drop()
}

pub struct FsWatcher implements IClone {
	owner arc.Arc[FsWatcherOwner]
}

pub fn new_fs_watcher(native OsWatcher, poll OsWatcher, fs FileSystem, scheduler Scheduler, pending PendingEvents, probe SystemProbe) FsWatcher {
	rules := pending.rules
	return FsWatcher{ owner: arc.new(FsWatcherOwner{ native: native, poll: poll, fs: fs, scheduler: scheduler, pending: pending, registrations: arc.new(RegistrationsCell{ gate: new_mutex_resource() }), pending_tasks: arc.new(PendingTasksCell{ gate: new_mutex_resource() }), rules: rules, interval: poll_interval(&probe) }) }
}

fn registration_index(entries &[]FsRegistrationEntry, key &WatchKey) ?int {
	for index, entry in *entries { if key_equal(&entry.key, key) { return index } }
	return none
}

fn pending_index(entries &[]PendingTaskEntry, path &string, rules &PathRules) ?int {
	for index, entry in *entries { if rules.equal(&entry.path, path) { return index } }
	return none
}

fn path_covered_by_recursive_registration(entries &[]FsRegistrationEntry, path &string, rules &PathRules) !bool {
	sanitized := rules.sanitized(path, false)!
	ancestors := rules.ancestors(&sanitized)
	for ancestor in ancestors[1..] {
		keys := [exact(&ancestor, rules), folded(&ancestor, rules)!]
		for key in keys {
			if index := registration_index(entries, &key) {
				if (*entries)[index].registration.os_watcher.is_recursive() { return true }
			}
		}
	}
	return false
}

pub fn (watcher &FsWatcher) add(path string) ! {
	owner := watcher.owner.get()
	mut registrations := unsafe { owner.registrations.get() }
	registrations.gate.mutex.lock()
	covered := path_covered_by_recursive_registration(&registrations.entries, &path, &owner.rules) or {
		registrations.gate.mutex.unlock()
		return err
	}
	registrations.gate.mutex.unlock()
	if covered { return }
	mut pending := unsafe { owner.pending_tasks.get() }
	pending.gate.mutex.lock()
	contains := pending_index(&pending.entries, &path, &owner.rules) != none
	pending.gate.mutex.unlock()
	if contains { return }
	if !owner.fs.path_exists(owner.fs.resource.get(), &path)! {
		watcher.add_pending_path(path)!
		return
	}
	watcher.add_existing_path(path)!
}

pub fn (watcher &FsWatcher) add_existing_path(path string) ! {
	owner := watcher.owner.get()
	case_insensitive := !owner.fs.case_sensitive(owner.fs.resource.get(), &path)!
	sanitized := owner.rules.sanitized(&path, false)!
	key := for_registration(&sanitized, case_insensitive, &owner.rules)!
	mut registrations := unsafe { owner.registrations.get() }
	registrations.gate.mutex.lock()
	if index := registration_index(&registrations.entries, &key) {
		existing := registrations.entries[index].registration.clone()
		registrations.gate.mutex.unlock()
		existing.os_watcher.rewatch(&sanitized, &key)!
		return
	}
	registrations.gate.mutex.unlock()
	registered := register_existing_path(&owner.native, &owner.poll, &owner.fs, path.clone(), case_insensitive, &owner.pending)!
	if registered.registered {
		registrations.gate.mutex.lock()
		value := registered.registration_clone() or { panic('registered result missing registration') }
		insert_registration(mut registrations.entries, key, value)
		registrations.gate.mutex.unlock()
	} else {
		log.warn('watch registration for ${path} was skipped; retrying in background')
		watcher.add_pending_path(path)!
	}
}

fn insert_registration(mut entries []FsRegistrationEntry, key WatchKey, registration FsWatcherRegistration) {
	if index := registration_index(&entries, &key) {
		entries[index] = FsRegistrationEntry{ key: key, registration: registration }
	} else {
		entries << FsRegistrationEntry{ key: key, registration: registration }
	}
}

pub fn (watcher &FsWatcher) add_pending_path(path string) ! {
	owner := watcher.owner.get()
	mut pending := unsafe { owner.pending_tasks.get() }
	pending.gate.mutex.lock()
	defer { pending.gate.mutex.unlock() }
	if pending_index(&pending.entries, &path, &owner.rules) != none { return }
	job := arc.new(PollJob{ native: owner.native.clone(), poll: owner.poll.clone(), fs: owner.fs.clone(), scheduler: owner.scheduler.clone(), path: path.clone(), pending_events: owner.pending.clone(), registrations: owner.registrations.clone(), pending_tasks: owner.pending_tasks.clone(), interval: owner.interval, rules: owner.rules })
	task := owner.scheduler.spawn_poll(owner.scheduler.resource.get(), job)!
	pending.entries << PendingTaskEntry{ path: path, task: task }
}

pub fn (watcher &FsWatcher) remove(path &string) ! {
	owner := watcher.owner.get()
	mut pending := unsafe { owner.pending_tasks.get() }
	pending.gate.mutex.lock()
	if index := pending_index(&pending.entries, path, &owner.rules) {
		pending.entries.delete(index)
	}
	pending.gate.mutex.unlock()
	mut registrations := unsafe { owner.registrations.get() }
	sanitized := owner.rules.sanitized(path, false)!
	keys := [exact(&sanitized, &owner.rules), folded(&sanitized, &owner.rules)!]
	registrations.gate.mutex.lock()
	for key in keys {
		if index := registration_index(&registrations.entries, &key) {
			registration := registrations.entries[index].registration.clone()
			registrations.entries.delete(index)
			registrations.gate.mutex.unlock()
			registration.os_watcher.remove(registration.id)
			return
		}
	}
	registrations.gate.mutex.unlock()
}

pub fn register_existing_path(native &OsWatcher, poll &OsWatcher, fs &FileSystem, path string, case_insensitive bool, pending &PendingEvents) !RegistrationAttempt {
	use_poll := fs.requires_poll(fs.resource.get(), &path)!
	os_watcher := if use_poll {
		fs.telemetry_poll(fs.resource.get(), &path)
		poll.clone()
	} else {
		native.clone()
	}
	root := pending.rules.sanitized(&path, false)!
	callback := Callback(PathCallback{ pending: pending.clone(), root: root, watched_root: path.clone(), case_insensitive: case_insensitive })
	registration := os_watcher.add(path, case_insensitive, callback)!
	if id := registration.id {
		return RegistrationAttempt{ registered: true, registration: FsWatcherRegistration{ id: id, os_watcher: os_watcher } }
	}
	return RegistrationAttempt{}
}

pub struct WatchStream implements IClone {
	watcher   FsWatcher
	pending   PendingEvents
	scheduler Scheduler
	latency   u64
}

pub struct WatchSession {
pub:
	watcher FsWatcher
	stream  WatchStream
}

pub fn watch(fs FileSystem, native OsWatcher, poll OsWatcher, scheduler Scheduler, signal SignalChannel, path &string, latency u64, rules PathRules, probe SystemProbe) WatchSession {
	pending := new_pending_events(signal, rules)
	watcher := new_fs_watcher(native, poll, fs.clone(), scheduler.clone(), pending.clone(), probe)
	watcher.add(path.clone()) or { log.warn('Failed to watch ${*path}: ${err}') }
	if read_target := fs.read_link(fs.resource.get(), path) {
		mut target := read_target
		components := rules.components(&target)
		if !components.rooted && components.prefix.length == 0 {
			if parent := parent_path_for_platform(path, rules.platform == .windows) {
				target = join_path_for_platform(&parent, &target, rules.platform == .windows)
				if canonical := fs.canonicalize(fs.resource.get(), &target) {
					if sanitized := rules.sanitized(&canonical, false) {
						target = sanitized
					} else {
						log.error(err.msg())
					}
				}
			}
		}
		watcher.add(target.clone()) or {}
		if parent := parent_path_for_platform(&target, rules.platform == .windows) {
			if !fs.requires_poll(fs.resource.get(), &parent) or { true } {
				watcher.add(parent.clone()) or { log.error(err.msg()) }
			}
		}
	}
	return WatchSession{ watcher: watcher.clone(), stream: WatchStream{ watcher: watcher, pending: pending, scheduler: scheduler, latency: latency } }
}

pub fn (stream &WatchStream) next() ![]PathEvent {
	for {
		stream.pending.signal.receive(stream.pending.signal.resource.get())!
		if stream.latency != 0 {
			stream.scheduler.timer(stream.scheduler.resource.get(), stream.latency)!
		}
		paths := stream.pending.take()
		if paths.len > 0 { return paths }
	}
	return []PathEvent{}
}
