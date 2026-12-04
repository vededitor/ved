// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

import log
import sync.arc

pub struct CaseProbeWork {
	fs   FileSystem
	path string
}

pub struct RegisterPathWork {
	fs               FileSystem
	path             string
	case_insensitive bool
	native           OsWatcher
	poll             OsWatcher
	pending          PendingEvents
}

pub type BlockingWork = CaseProbeWork | RegisterPathWork

pub struct BlockingReply {
pub:
	case_insensitive bool
	registration     RegistrationAttempt
}

// The external worker executes this body; the registration algorithm remains
// translated here and is not supplied by an opaque host callback.
pub fn (work &BlockingWork) execute() !BlockingReply {
	return match work {
		CaseProbeWork {
			BlockingReply{ case_insensitive: !work.fs.case_sensitive(work.fs.resource.get(), &work.path)! }
		}
		RegisterPathWork {
			BlockingReply{ registration: register_existing_path(&work.native, &work.poll, &work.fs, work.path.clone(), work.case_insensitive, &work.pending)! }
		}
	}
}

pub struct PollJob {
	native         OsWatcher
	poll           OsWatcher
	fs             FileSystem
	scheduler      Scheduler
	path           string
	pending_events PendingEvents
	registrations  arc.Arc[RegistrationsCell]
	pending_tasks  arc.Arc[PendingTasksCell]
	interval       u64
	rules          PathRules
}

pub fn poll_path_until_created(job &PollJob) ! {
	for {
		job.scheduler.timer(job.scheduler.resource.get(), job.interval)!
		if job.poll_once()! { return }
	}
}

// One post-timer iteration; false means retry, true means completed/cancelled.
pub fn (job &PollJob) poll_once() !bool {
	mut pending := unsafe { job.pending_tasks.get() }
	pending.gate.mutex.lock()
	active := pending_index(&pending.entries, &job.path, &job.rules) != none
	pending.gate.mutex.unlock()
	if !active { return true }
	if !job.fs.path_exists(job.fs.resource.get(), &job.path)! { return false }
	case_insensitive := if job.fs.is_fake {
		!job.fs.case_sensitive(job.fs.resource.get(), &job.path)!
	} else {
		reply := job.scheduler.run_blocking(job.scheduler.resource.get(), BlockingWork(CaseProbeWork{ fs: job.fs.clone(), path: job.path.clone() }))!
		reply.case_insensitive
	}
	sanitized := job.rules.sanitized(&job.path, false)!
	key := for_registration(&sanitized, case_insensitive, &job.rules)!
	mut registrations := unsafe { job.registrations.get() }
	registrations.gate.mutex.lock()
	exists := registration_index(&registrations.entries, &key) != none
	registrations.gate.mutex.unlock()
	if exists {
		pending.gate.mutex.lock()
		if index := pending_index(&pending.entries, &job.path, &job.rules) {
			pending.entries.delete(index)
		}
		pending.gate.mutex.unlock()
		return true
	}
	attempt := job.try_register(case_insensitive) or {
		log.warn('failed to watch newly-created path ${job.path}: ${err}; retrying')
		return false
	}
	if !attempt.registered { return false }
	registration := attempt.registration_clone() or { panic('registered result missing registration') }
	pending.gate.mutex.lock()
	index := pending_index(&pending.entries, &job.path, &job.rules) or {
		pending.gate.mutex.unlock()
		registration.os_watcher.remove(registration.id)
		return true
	}
	pending.entries.delete(index)
	registrations.gate.mutex.lock()
	insert_registration(mut registrations.entries, key, registration)
	registrations.gate.mutex.unlock()
	pending.gate.mutex.unlock()
	job.pending_events.push([PathEvent{ path: job.path.clone(), kind: .created },
		PathEvent{ path: job.path.clone(), kind: .rescan }])
	return true
}

fn (job &PollJob) try_register(case_insensitive bool) !RegistrationAttempt {
	if job.fs.is_fake {
		return register_existing_path(&job.native, &job.poll, &job.fs, job.path.clone(), case_insensitive, &job.pending_events)
	}
	reply := job.scheduler.run_blocking(job.scheduler.resource.get(), BlockingWork(RegisterPathWork{ fs: job.fs.clone(), path: job.path.clone(), case_insensitive: case_insensitive, native: job.native.clone(), poll: job.poll.clone(), pending: job.pending_events.clone() }))!
	return reply.registration.clone()
}
