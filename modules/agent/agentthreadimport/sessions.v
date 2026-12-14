// SPDX-License-Identifier: GPL-3.0-or-later
module agentthreadimport

pub fn count_importable_threads_by_agent(groups &[]SessionByAgent, existing &map[string]bool) map[string]u64 {
	mut counts := map[string]u64{}
	mut seen := map[string]map[string]bool{}
	for group in groups {
		if group.agent_id !in seen { seen[group.agent_id] = existing.clone() }
		for session in &group.sessions {
			if session.session_id in seen[group.agent_id] { continue }
			seen[group.agent_id][session.session_id] = true
			if session.work_dirs != none { counts[group.agent_id] = counts[group.agent_id] + 1 }
		}
	}
	return counts
}

fn session_title(session &SessionInfo) ?string {
	if text := session.title { return text.clone() }
	return none
}

pub fn collect_importable_threads(groups []SessionByAgent, existing map[string]bool, mut host Host) []ThreadMetadata {
	mut owned_groups := groups
	defer { unsafe { owned_groups.free() } }
	mut seen := existing.clone()
	mut result := []ThreadMetadata{}
	for group in &owned_groups {
		for session in &group.sessions {
			if session.session_id in seen { continue }
			seen[session.session_id] = true
			if folders := session.work_dirs {
				updated := session.updated_at or { host.now_utc() }
				metadata := ThreadMetadata{
					thread_id:         host.new_thread_id()
					session_id:        session.session_id.clone()
					agent_id:          group.agent_id.clone()
					title:             session_title(session)
					updated_at:        updated
					created_at:        session.created_at
					worktree_paths:    host.worktree_paths(&folders)
					remote_connection: group.remote_connection.clone()
					archived:          true
				}
				result << metadata
			}
		}
	}
	return result
}

pub fn resolve_agent_connection_stores(multi_workspace &Handle, mut host Host) []Handle {
	mut stores := []Handle{}
	mut included_local := false
	mut infos := host.workspace_infos(multi_workspace)
	defer { unsafe { infos.free() } }
	for info in &infos {
		// We only want to include scores from one local workspace, since we
		// know that they live on the same machine
		include := if info.is_remote {
			true
		} else if info.is_local && !included_local {
			included_local = true
			true
		} else {
			false
		}
		if !include { continue }
		if info.connection_store.len > 0 { stores << info.connection_store[0].clone() }
	}
	return stores
}

pub struct CollectSessions implements Owned {
	agent_id          string
	remote_connection []Handle
	list              Handle @[required]
mut:
	cursor     string
	has_cursor bool
	current    []SessionPageFuture
	sessions   []SessionInfo
	done       bool
}

pub struct CollectedPoll implements Owned {
pub:
	pending bool
	groups  []SessionByAgent
}

pub fn collect_all_sessions(agent_id string, remote_connection []Handle, list Handle) CollectSessions {
	return CollectSessions{ agent_id: agent_id, remote_connection: remote_connection, list: list }
}

pub fn (mut task CollectSessions) poll(mut host Host) !CollectedPoll {
	if task.done {
		return CollectedPoll{ groups: [SessionByAgent{ agent_id: task.agent_id.clone(), remote_connection: task.remote_connection.clone(), sessions: task.sessions.clone() }] }
	}
	for {
		if task.current.len == 0 {
			request := SessionListRequest{
				cursor: if task.has_cursor {
					?string(task.cursor.clone())
				} else {
					none
				}
			}
			task.current << host.list_sessions(&task.list, request)
		}
		mut response := task.current[0].poll()!
		if response.pending { return CollectedPoll{ pending: true } }
		if response.responses.len != 1 {
			return error('session list returned invalid response count')
		}
		page := response.responses.pop()
		task.sessions << page.sessions.clone()
		task.current.clear()
		if next := page.next_cursor {
			if !task.has_cursor || next != task.cursor {
				task.cursor = next.clone()
				task.has_cursor = true
				continue
			}
		}
		task.done = true
		return CollectedPoll{ groups: [SessionByAgent{ agent_id: task.agent_id.clone(), remote_connection: task.remote_connection.clone(), sessions: task.sessions.clone() }] }
	}
	return CollectedPoll{}
}
