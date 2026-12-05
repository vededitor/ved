// SPDX-License-Identifier: GPL-3.0-or-later
module agentthreadimport

struct ConnectionAttempt implements Owned {
	remote []Handle
mut:
	futures []ConnectionFuture
	result  ConnectionPoll
	done    bool
}

struct PageAttempt implements Owned {
mut:
	tasks      []CollectSessions
	groups     []SessionByAgent
	error_text string
	failed     bool
	done       bool
}

enum FetchStage {
	connections
	pages
	done
}

pub struct AgentFetch implements Owned {
	agent_id string
	existing map[string]bool
mut:
	attempts []ConnectionAttempt
	pages    []PageAttempt
	stats    FetchStats
	stage    FetchStage
	groups   []SessionByAgent
	status   AgentImportStatus
}

pub struct FetchPoll implements Owned {
pub:
	pending bool
	results []AgentFetchResult
}

pub fn fetch_sessions_for_agent(agent_id string, existing map[string]bool, stores []Handle, mut host Host) AgentFetch {
	mut owned_stores := stores
	defer { unsafe { owned_stores.free() } }
	mut attempts := []ConnectionAttempt{}
	for store in &owned_stores {
		remote := host.remote_connection_options(store)
		server := host.agent_server(&agent_id)
		future := host.request_connection(store, &agent_id, server)
		attempts << ConnectionAttempt{ remote: remote, futures: [future] }
	}
	return AgentFetch{ agent_id: agent_id, existing: existing, attempts: attempts }
}

fn (task &AgentFetch) completed() FetchPoll {
	return FetchPoll{ results: [AgentFetchResult{ agent_id: task.agent_id.clone(), sessions_by_agent: task.groups.clone(), status: task.status.clone() }] }
}

pub fn (mut task AgentFetch) poll(mut host Host) FetchPoll {
	if task.stage == .done { return task.completed() }
	if task.stage == .connections {
		mut pending := false
		for i in 0 .. task.attempts.len {
			if task.attempts[i].done { continue }
			result := task.attempts[i].futures[0].poll()
			if result.pending {
				pending = true
				continue
			}
			task.attempts[i].result = result
			task.attempts[i].done = true
			task.attempts[i].futures.clear()
		}
		if pending { return FetchPoll{ pending: true } }
		for attempt_index in 0 .. task.attempts.len {
			attempt := &task.attempts[attempt_index]
			if attempt.result.errors.len > 0 {
				error_text := attempt.result.errors[0].clone()
				host.log(.warning, 'Failed to connect to ${task.agent_id} to list sessions: ${error_text}')
				task.stats.errors << error_text
				continue
			}
			if attempt.result.connections.len != 1 {
				task.stats.errors << 'connection wait returned invalid response count'.to_owned()
				continue
			}
			mut lists := host.session_list(&attempt.result.connections[0])
			defer { lists.clear() }
			if lists.len == 0 {
				task.stats.unsupported_attempt_count++
				continue
			}
			task.stats.supported_attempt_count++
			pages := collect_all_sessions(task.agent_id.clone(), attempt.remote.clone(), lists.pop())
			task.pages << PageAttempt{ tasks: [pages] }
		}
		task.attempts.clear()
		task.stage = .pages
	}
	if task.stage == .pages {
		mut pending := false
		for i in 0 .. task.pages.len {
			if task.pages[i].done { continue }
			response := task.pages[i].tasks[0].poll(mut host) or {
				task.pages[i].error_text = err.msg()
				task.pages[i].failed = true
				task.pages[i].done = true
				task.pages[i].tasks.clear()
				continue
			}
			if response.pending {
				pending = true
				continue
			}
			task.pages[i].groups = response.groups.clone()
			task.pages[i].done = true
			task.pages[i].tasks.clear()
		}
		if pending { return FetchPoll{ pending: true } }
		for page_index in 0 .. task.pages.len {
			page := &task.pages[page_index]
			if page.failed {
				host.log(.warning, 'Failed to list sessions for ${task.agent_id}: ${page.error_text}')
				task.stats.errors << page.error_text.clone()
			} else {
				task.stats.successful_attempt_count++
				task.groups << page.groups.clone()
			}
		}
		task.pages.clear()
		counts := count_importable_threads_by_agent(&task.groups, &task.existing)
		task.status = if task.stats.successful_attempt_count > 0 {
			AgentImportStatus{ kind: .ready, importable_count: counts[task.agent_id] }
		} else if task.stats.supported_attempt_count > 0 {
			AgentImportStatus{
				kind:    .failed
				message: if task.stats.errors.len > 0 {
					task.stats.errors[0].clone()
				} else {
					'Failed to list sessions.'.to_owned()
				}
			}
		} else if task.stats.unsupported_attempt_count > 0 {
			AgentImportStatus{ kind: .unsupported }
		} else if task.stats.errors.len > 0 {
			AgentImportStatus{ kind: .failed, message: task.stats.errors[0].clone() }
		} else {
			AgentImportStatus{ kind: .unsupported }
		}
		task.stage = .done
	}
	return task.completed()
}

pub struct DeferredFetch implements Owned {
	modal WeakCell[ThreadImportModal]
}

pub fn (job &DeferredFetch) run(mut host Host) {
	mut owner := job.modal.upgrade() or {
		host.log(.error, 'thread import modal was released')
		return
	}
	defer { owner.drop() }
	fetch_sessions(&owner, mut host)
}

pub struct AgentFetchDelivery implements Owned {
	modal WeakCell[ThreadImportModal]
mut:
	task AgentFetch
	done bool
}

pub fn (mut job AgentFetchDelivery) poll(mut host Host) bool {
	if job.done { return true }
	response := job.task.poll(mut host)
	if response.pending { return false }
	job.done = true
	mut owner := job.modal.upgrade() or {
		host.log(.error, 'thread import modal was released')
		return true
	}
	defer { owner.drop() }
	mut guard := write_recover(&owner)
	defer { guard.drop() }
	mut modal := unsafe { guard.get() }
	for result in &response.results {
		mut i := 0
		for i < modal.sessions_by_agent.len {
			if modal.sessions_by_agent[i].agent_id == result.agent_id {
				modal.sessions_by_agent.delete(i)
			} else {
				i++
			}
		}
		modal.sessions_by_agent << result.sessions_by_agent.clone()
		modal.agent_import_statuses[result.agent_id] = result.status.clone()
		modal.is_fetching_sessions = modal.has_loading_agents()
		host.notify()
	}
	return true
}
