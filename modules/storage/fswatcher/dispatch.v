// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

import log
import sync.arc

pub const max_dispatch_batch_size = 256

pub struct DispatchJob {
	kind        OsWatcherKind
	state       arc.Arc[StateCell]
	channel     EventChannel
	scheduler   Scheduler
	rules       PathRules
	diagnostics Diagnostics
}

pub fn (job &DispatchJob) run() ! {
	for {
		first := job.channel.receive(job.channel.resource.get())!
		job.dispatch_batch(first)!
		job.scheduler.yield_now(job.scheduler.resource.get())!
	}
}

pub fn (watcher &OsWatcher) dispatch(event EventResult) ! {
	inner := watcher.inner.get()
	dispatch(inner.kind, &inner.state, event, &inner.rules)!
}

fn dispatch(kind OsWatcherKind, state &arc.Arc[StateCell], event EventResult, rules &PathRules) ! {
	if !event.ok {
		log.warn('${kind} watcher error: ${event.failure.message}')
		return
	}
	callbacks := callbacks_for_event(kind, state, &event.event, rules)!
	for callback in callbacks { callback.invoke(&event.event) or { log.error(err.msg()) } }
}

fn callbacks_for_event(kind OsWatcherKind, state &arc.Arc[StateCell], event &NotifyEvent, rules &PathRules) ![]Callback {
	mut cell := unsafe { state.get() }
	cell.gate.mutex.lock()
	defer { cell.gate.mutex.unlock() }
	if !kind.is_recursive(rules.platform) && event.rescan {
		for index in 0 .. cell.state.paths.entries.len {
			cell.state.paths.entries[index].registration.stale = true
		}
	} else if !kind.is_recursive(rules.platform) && event.kind in [.remove, .rename] {
		for path in event.paths {
			sanitized := rules.sanitized(&path, false)!
			keys := [exact(&sanitized, rules), folded(&sanitized, rules)!]
			for key in keys {
				index := cell.state.paths.get_mut(&key) or { continue }
				cell.state.paths.entries[index].registration.stale = true
				if event.kind != .rename { continue }
				for at in 0 .. cell.state.paths.entries.len {
					candidate := &cell.state.paths.entries[at].key
					if candidate.kind == key.kind && rules.under(&candidate.path, &key.path) {
						cell.state.paths.entries[at].registration.stale = true
					}
				}
			}
		}
	}
	mut callbacks := []Callback{}
	if event.rescan {
		for entry in cell.state.watchers { callbacks << entry.registration.callback.clone() }
	} else {
		mut ids := []u32{}
		for path in event.paths {
			sanitized := rules.sanitized(&path, false)!
			cell.state.paths.watcher_ids_covering(&sanitized, mut ids, rules)!
		}
		ids.sort()
		mut previous := ?u32(none)
		for id in ids {
			if previous == ?u32(id) { continue }
			previous = id
			for entry in cell.state.watchers {
				if entry.id == id {
					callbacks << entry.registration.callback.clone()
					break
				}
			}
		}
	}
	return callbacks
}

pub fn (job &DispatchJob) dispatch_batch(first EventResult) ! {
	mut event := first
	mut rescan_dispatched := false
	for index in 0 .. max_dispatch_batch_size {
		if index > 0 {
			next := job.channel.try_receive(job.channel.resource.get()) or { break }
			event = next
		}
		if event.ok && event.event.rescan && event.event.paths.len == 0 {
			if rescan_dispatched { continue }
			rescan_dispatched = true
		}
		if event.ok {
			if report := job.diagnostics.rescan(job.diagnostics.resource.get(), &event.event) {
				log.error('${job.kind} filesystem watcher requested rescan: ${report}')
			}
		}
		dispatch(job.kind, &job.state, event.clone(), &job.rules)!
	}
}
