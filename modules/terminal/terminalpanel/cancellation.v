// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpanel

import sync.arc

fn new_scheduler() Scheduler {
	return Scheduler{ core: arc.new(SchedulerCore{ storage: CancellationStorage{} }) }
}

fn clone_scheduler(value &Scheduler) Scheduler { return Scheduler{ core: value.core.clone() } }

pub fn (value &Scheduler) clone() Scheduler { return clone_scheduler(value) }

@[markused]
pub fn (mut value Scheduler) drop() { value.core.drop() }

@[markused]
fn (mut value SchedulerCore) drop() {
	lock value.storage {
		value.storage.pending.clear()
	}
}

fn queue_cancellation(scheduler &Scheduler, target &WeakPanel, host &Host) {
	mut core := scheduler.core.get()
	mut queued := false
	lock core.storage {
		if !core.storage.closed {
			core.storage.pending << Cancellation{ target: clone_weak_panel(target), host: host.clone() }
			queued = true
		}
	}
	if !queued { finish_cancellation(target, host) }
}

fn drain_cancellations(scheduler &Scheduler) {
	mut core := scheduler.core.get()
	mut pending := []Cancellation{}
	lock core.storage {
		pending = core.storage.pending.clone()
		core.storage.pending.clear()
	}
	for cancellation in pending { finish_cancellation(&cancellation.target, &cancellation.host) }
}

fn close_scheduler(scheduler &Scheduler) {
	mut core := scheduler.core.get()
	lock core.storage {
		core.storage.closed = true
	}
	drain_cancellations(scheduler)
}

fn finish_cancellation(target &WeakPanel, host &Host) {
	panels := upgrade_panel(target)
	if panels.values.len == 1 {
		finish_pending_terminal(&panels.values[0]) or { host.log(err.msg()) }
	}
}
