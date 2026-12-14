// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.gitstore

// Rust: git_graph.rs:2194 GitGraph::cancel
pub fn (mut graph GitGraph) cancel(mut cx Host) {
	graph.clear_selection(mut cx)
	cx.emit(.edit, graph.id)
	cx.notify(graph.id)
}

// Rust: git_graph.rs:2200 GitGraph::select_first
pub fn (mut graph GitGraph) select_first(mut cx Host) { graph.select_entry(0, .nearest, mut cx) }

// Rust: git_graph.rs:2204 GitGraph::select_prev
pub fn (mut graph GitGraph) select_prev(mut cx Host) {
	if selected := graph.selected_entry_idx {
		graph.select_entry(imax(0, selected - 1), .nearest, mut cx)
	} else {
		graph.select_first(mut cx)
	}
}

// Rust: git_graph.rs:2216 GitGraph::select_next
pub fn (mut graph GitGraph) select_next(mut cx Host) {
	if selected := graph.selected_entry_idx {
		graph.select_entry(imin(selected + 1, imax(0, graph.graph_data.commits.len - 1)), .nearest, mut cx)
	} else {
		graph.select_prev(mut cx)
	}
}

// Rust: git_graph.rs:2230 GitGraph::select_last
pub fn (mut graph GitGraph) select_last(mut cx Host) {
	graph.select_entry(imax(0, graph.graph_data.commits.len - 1), .nearest, mut cx)
}

// Rust: git_graph.rs:2238 GitGraph::scroll_up
pub fn (mut graph GitGraph) scroll_up(mut cx Host) {
	step := imax(graph.visible_row_count(cx) / 2, 1)
	index := graph.selected_entry_idx or { 0 }
	graph.select_entry(imax(0, index - step), .nearest, mut cx)
}

// Rust: git_graph.rs:2245 GitGraph::scroll_down
pub fn (mut graph GitGraph) scroll_down(mut cx Host) {
	if graph.graph_data.commits.len == 0 { return }
	step := imax(graph.visible_row_count(cx) / 2, 1)
	index := graph.selected_entry_idx or { 0 }
	graph.select_entry(imin(index + step, graph.graph_data.commits.len - 1), .nearest, mut cx)
}

// Rust: git_graph.rs:2260 GitGraph::confirm
pub fn (mut graph GitGraph) confirm(mut cx Host) { graph.open_selected_commit_view(mut cx) }

// Rust: git_graph.rs:2264 GitGraph::toggle_changed_files_view
pub fn (mut graph GitGraph) toggle_changed_files_view(mut cx Host) {
	graph.changed_files_view_mode = graph.changed_files_view_mode.toggled()
	cx.request(NativeRequest{ operation: .scroll_to_item, object_id: graph.changed_files_scroll_handle, start: 0, strategy: .top })
	cx.notify(graph.id)
}

// Rust: git_graph.rs:2276 GitGraph::search
pub fn (mut graph GitGraph) search(query string, mut cx Host) {
	repo := graph.get_repository(cx) or { return }
	graph.search_state.matches.clear()
	graph.search_state.selected_index = none
	graph.search_state.error_style = false
	cx.request(NativeRequest{ operation: .set_editor_style, object_id: graph.search_state.editor })
	if query == '' {
		if graph.search_state.state.kind == .confirmed {
			cx.finish_request(graph.search_state.state.task_id, true)
		}
		graph.search_state.state = QueryState{ kind: .empty }
		cx.notify(graph.id)
		return
	}
	mut leases := []StrongLease{}
	if lease := cx.retain(repo.native_id) { leases << lease } else { return }
	request := cx.request(NativeRequest{
		operation:     .search_commits
		repository_id: repo.id
		graph_id:      graph.id
		source:        graph.log_source.clone()
		text:          query.clone()
		flag:          graph.search_state.case_sensitive
		leases:        leases
		weak_graph:    WeakEntity{ id: graph.id, kind: .graph }
		callback:      'GitGraph.advance_search'
	})
	if graph.search_state.state.kind == .confirmed {
		cx.finish_request(graph.search_state.state.task_id, true)
	}
	graph.search_state.state = QueryState{ kind: .confirmed, query: query.clone(), task_id: request }
	cx.emit(.edit, graph.id)
}

// Source-local async receive loop: drain each available group, select its first
// OID before extending the insertion-ordered set, and mark empty results on EOF.
pub fn (mut graph GitGraph) advance_search(mut cx Host) {
	if graph.search_state.state.kind != .confirmed || graph.search_state.state.ready { return }
	id := graph.search_state.state.task_id
	mut pending_oids := []string{}
	mut closed := false
	for reply in cx.take_replies(id) {
		pending_oids << reply.oids
		if reply.closed || reply.error != none {
			closed = true
			break
		}
	}
	// recv supplies the first OID; try_recv drains every immediately ready OID.
	if pending_oids.len > 0 {
		if lease := cx.upgrade(WeakEntity{ id: graph.id, kind: .graph }) {
			if graph.search_state.selected_index == none {
				graph.search_state.selected_index = 0
				graph.select_commit_by_sha(pending_oids[0].clone(), mut cx)
			}
			for oid in pending_oids {
				if oid !in graph.search_state.matches { graph.search_state.matches << oid.clone() }
			}
			cx.notify(graph.id)
			cx.release(lease)
		}
	}
	if closed {
		// EOF performs its own weak update after the receive-loop update has ended.
		if lease := cx.upgrade(WeakEntity{ id: graph.id, kind: .graph }) {
			if graph.search_state.matches.len == 0 {
				graph.search_state.error_style = true
				cx.request(NativeRequest{ operation: .set_editor_style, object_id: graph.search_state.editor, text: 'error' })
			}
			cx.release(lease)
		}
		graph.search_state.state.ready = true
		cx.finish_request(id, false)
	}
}

// Rust: git_graph.rs:2343 GitGraph::confirm_search
pub fn (mut graph GitGraph) confirm_search(mut cx Host) {
	graph.search(graph.search_state.text.clone(), mut cx)
}

// Rust: git_graph.rs:2348 GitGraph::activate_search_editor_if_focused
pub fn (graph &GitGraph) activate_search_editor_if_focused(mut cx Host) {
	if cx.focused_handle == graph.search_state.focus_id {
		cx.request(NativeRequest{ operation: .select_all, object_id: graph.search_state.editor })
		cx.request(NativeRequest{ operation: .show_cursor, object_id: graph.search_state.editor })
	}
}

fn advance_focus(current u64, backwards bool, order []u64) u64 {
	if order.len == 0 { return current }
	mut index := order.index(current)
	if index < 0 { return if backwards { order.last() } else { order[0] } }
	index = if backwards { (index + order.len - 1) % order.len } else { (index + 1) % order.len }
	return order[index]
}

// Rust: git_graph.rs:2357 GitGraph::focus_next_tab_stop
pub fn (graph &GitGraph) focus_next_tab_stop(mut cx Host) {
	cx.focused_handle = advance_focus(cx.focused_handle, false, cx.focus_order)
	cx.request(NativeRequest{ operation: .focus_next })
	graph.activate_search_editor_if_focused(mut cx)
	cx.stop_propagation()
	cx.notify(graph.id)
}

// Rust: git_graph.rs:2369 GitGraph::focus_previous_tab_stop
pub fn (graph &GitGraph) focus_previous_tab_stop(mut cx Host) {
	cx.focused_handle = advance_focus(cx.focused_handle, true, cx.focus_order)
	cx.request(NativeRequest{ operation: .focus_previous })
	graph.activate_search_editor_if_focused(mut cx)
	cx.stop_propagation()
	cx.notify(graph.id)
}

// Rust: git_graph.rs:2381 GitGraph::select_entry
pub fn (mut graph GitGraph) select_entry(idx int, strategy ScrollStrategy, mut cx Host) {
	if idx < 0 || idx >= graph.graph_data.commits.len {
		cx.request(NativeRequest{ operation: .debug_error, text: 'attempted to select out of bounds index: ${idx}, commits.len: ${graph.graph_data.commits.len}' })
		return
	}
	graph.pending_select_sha = none
	if index_is(graph.selected_entry_idx, idx) { return }
	sha := graph.graph_data.commits[idx].data.sha.clone()
	graph.selected_entry_idx = idx
	cx.request(NativeRequest{ operation: .scroll_to_item, object_id: graph.table_interaction_state.id, start: idx, strategy: strategy })
	cx.notify(graph.table_interaction_state.id)
	if string_is(graph.selected_commit_sha, sha.clone()) {
		cx.emit(.edit, graph.id)
		cx.notify(graph.id)
		return
	}
	graph.selected_commit_sha = sha.clone()
	graph.selected_commit_diff = none
	graph.selected_commit_diff_stats = none
	graph.changed_files_expanded_dirs.clear()
	cx.request(NativeRequest{ operation: .scroll_to_item, object_id: graph.changed_files_scroll_handle, start: 0, strategy: .top })
	repository := graph.get_repository(cx) or { return }
	graph.load_selected_commit_message(sha.clone(), repository.clone(), mut cx)
	mut dependencies := []StrongLease{}
	if lease := cx.retain(repository.native_id) { dependencies << lease } else { return }
	id := cx.request(NativeRequest{
		operation:     .load_diff
		repository_id: repository.id
		sha:           sha.clone()
		flag:          false
		leases:        dependencies
		weak_graph:    WeakEntity{ id: graph.id, kind: .graph }
		callback:      'GitGraph.advance_commit_diff'
	})
	if task := graph.commit_diff_task { cx.finish_request(task.request_id, true) }
	graph.commit_diff_task = PendingOperation{ request_id: id, graph: WeakEntity{ id: graph.id, kind: .graph }, sha: sha }
	cx.emit(.edit, graph.id)
	cx.notify(graph.id)
}

pub fn (mut graph GitGraph) advance_commit_diff(mut cx Host) {
	task := graph.commit_diff_task or { return }
	replies := cx.take_replies(task.request_id)
	for reply in replies {
		if !reply.completed { continue }
		if reply.error == none {
			if diff := reply.diff {
				if lease := cx.upgrade(task.graph) {
					stats := compute_diff_stats(&diff, reply.line_diffs) or {
						cx.log_error(err.msg())
						cx.release(lease)
						continue
					}
					graph.selected_commit_diff = diff.clone()
					graph.selected_commit_diff_stats = stats
					cx.notify(graph.id)
					cx.release(lease)
				}
			}
		}
		cx.finish_request(task.request_id, false)
		graph.commit_diff_task = none
		break
	}
}

// Rust: git_graph.rs:2452 GitGraph::load_selected_commit_message
pub fn (mut graph GitGraph) load_selected_commit_message(sha string, repository RepositorySnapshot, mut cx Host) {
	if old := graph.selected_commit_message {
		if old.sha == sha { return }
	}
	if task := graph.selected_commit_message_task { cx.finish_request(task.request_id, true) }
	graph.selected_commit_message_task = none
	data := cx.fetch_commit(repository.id, sha, true)
	if data.kind == .loaded {
		graph.set_selected_commit_message(data.data.sha, data.data.message, mut cx)
	} else if receiver := data.receiver {
		graph.selected_commit_message_task = PendingOperation{ request_id: receiver, graph: WeakEntity{ id: graph.id, kind: .graph }, sha: sha.clone() }
	} else {
		cx.request(NativeRequest{ operation: .debug_error, text: 'Fetched commit data asynchronously, but was not given a listener or cached commit data.' })
	}
}

pub fn (mut graph GitGraph) advance_selected_commit_message(mut cx Host) {
	task := graph.selected_commit_message_task or { return }
	for reply in cx.take_replies(task.request_id) {
		if !reply.completed { continue }
		if reply.error == none {
			if commit := reply.commit {
				if lease := cx.upgrade(task.graph) {
					graph.set_selected_commit_message(commit.sha, commit.message, mut cx)
					cx.release(lease)
				} else {
					cx.log_error('GitGraph was released while receiving its selected commit message')
				}
			}
		}
		cx.finish_request(task.request_id, false)
		graph.selected_commit_message_task = none
		break
	}
}

// Rust: git_graph.rs:2495 GitGraph::set_selected_commit_message
pub fn (mut graph GitGraph) set_selected_commit_message(sha string, message string, mut cx Host) {
	mut dependencies := []StrongLease{}
	if workspace := cx.upgrade(graph.workspace) {
		if snapshot := cx.workspaces[graph.workspace.id] {
			if language_id := snapshot.language_registry {
				if lease := cx.retain(language_id) { dependencies << lease }
			}
		}
		cx.release(workspace)
	} else {
		cx.log_error('Workspace was released while creating commit markdown')
	}
	// The Markdown constructor owns the language registry; dropping the temporary
	// constructor capture does not drop the resulting Markdown's dependency.
	markdown := cx.create_local_entity(.markdown, 'Markdown::new', dependencies)
	for dependency in dependencies { cx.release(dependency) }
	cx.request(NativeRequest{ operation: .create_markdown, object_id: markdown, text: message.clone() })
	scroll := cx.create_local_entity(.scroll, 'ScrollHandle::new', []StrongLease{})
	graph.drop_selected_commit_message(mut cx)
	mut leases := []StrongLease{}
	for id in [markdown, scroll] { if lease := cx.retain(id) { leases << lease } }
	graph.selected_commit_message = DetailPanelCommitMessage{ sha: sha.clone(), message: message.clone(), markdown: markdown, scroll_handle: scroll, leases: leases }
	graph.selected_commit_message_task = none
	cx.notify(graph.id)
}

// Rust: git_graph.rs:2516 GitGraph::select_previous_match
pub fn (mut graph GitGraph) select_previous_match(mut cx Host) {
	if graph.search_state.matches.len == 0 { return }
	selected := graph.search_state.selected_index or { 0 }
	previous := if selected == 0 { graph.search_state.matches.len - 1 } else { selected - 1 }
	if previous >= graph.search_state.matches.len { return }
	oid := graph.search_state.matches[previous].clone()
	graph.search_state.selected_index = previous
	graph.select_commit_by_sha(oid, mut cx)
}

// Rust: git_graph.rs:2537 GitGraph::select_next_match
pub fn (mut graph GitGraph) select_next_match(mut cx Host) {
	if graph.search_state.matches.len == 0 { return }
	mut next := if selected := graph.search_state.selected_index { selected + 1 } else { 0 }
	if next >= graph.search_state.matches.len { next = 0 }
	if next < 0 || next >= graph.search_state.matches.len { return }
	oid := graph.search_state.matches[next].clone()
	graph.search_state.selected_index = next
	graph.select_commit_by_sha(oid, mut cx)
}

// Rust: git_graph.rs:2560 GitGraph::set_repo_id
pub fn (mut graph GitGraph) set_repo_id(repo_id u64, mut cx Host) {
	ids := cx.store_repositories[graph.git_store.object_id] or { return }
	if repo_id != graph.repo_id && repo_id in ids {
		graph.repo_id = repo_id
		graph.clear_selection(mut cx)
		graph.invalidate_state(mut cx)
	}
}

// Rust: git_graph.rs:2574 GitGraph::select_commit_by_sha
pub fn (mut graph GitGraph) select_commit_by_sha(sha string, mut cx Host) {
	oid := gitstore.oid_from_str(sha) or { return }
	graph.select_commit_by_oid(oid, mut cx)
}

// Rust: git_graph.rs:2575 nested inner
pub fn (mut graph GitGraph) select_commit_by_oid(oid string, mut cx Host) {
	repo := graph.get_repository(cx) or { return }
	if data := cx.graph_snapshot(repo.id, graph.log_source, graph.log_order) {
		if index := data.commit_oid_to_index[oid] {
			graph.pending_select_sha = none
			graph.select_entry(index, .center, mut cx)
			return
		}
	}
	graph.pending_select_sha = oid.clone()
}

// Rust: git_graph.rs:2599 GitGraph::open_selected_commit_view
pub fn (mut graph GitGraph) open_selected_commit_view(mut cx Host) {
	if selected := graph.selected_entry_idx { graph.open_commit_view(selected, mut cx) }
}

// Rust: git_graph.rs:2607 GitGraph::open_commit_view
pub fn (graph &GitGraph) open_commit_view(entry_index int, mut cx Host) {
	if entry_index < 0 || entry_index >= graph.graph_data.commits.len { return }
	repository := graph.get_repository(cx) or { return }
	cx.request(NativeRequest{
		operation:       .open_commit_view
		sha:             graph.graph_data.commits[entry_index].data.sha.clone()
		weak_repository: WeakEntity{ id: repository.native_id, kind: .repository }
		weak_workspace:  graph.workspace
		reveal_file:     if graph.is_path_history() {
			?string(graph.log_source.value.clone())
		} else {
			none
		}
	})
}

// Rust: git_graph.rs:2639 GitGraph::copy_commit_sha
pub fn (graph &GitGraph) copy_commit_sha(entry_index int, mut cx Host) {
	if entry_index < 0 || entry_index >= graph.graph_data.commits.len { return }
	cx.request(NativeRequest{ operation: .clipboard, text: graph.graph_data.commits[entry_index].data.sha.clone() })
}

// Rust: git_graph.rs:2646 GitGraph::copy_selected_commit_sha
pub fn (graph &GitGraph) copy_selected_commit_sha(mut cx Host) {
	if index := graph.selected_entry_idx { graph.copy_commit_sha(index, mut cx) }
}

// Rust: git_graph.rs:2658 GitGraph::copy_commit_tag
pub fn (graph &GitGraph) copy_commit_tag(entry_index int, mut cx Host) {
	if entry_index < 0 || entry_index >= graph.graph_data.commits.len { return }
	mut names := []string{}
	for name in graph.graph_data.commits[entry_index].data.ref_names {
		if name.starts_with('tag: ') { names << name[5..].clone() }
	}
	if names.len == 1 {
		cx.request(NativeRequest{ operation: .clipboard, text: names[0].clone() })
	} else if names.len > 1 {
		if lease := cx.upgrade(graph.workspace) {
			picker := new_commit_tag_picker(names.clone(), mut cx)
			cx.modals[picker.id] = picker.clone()
			cx.request(NativeRequest{ operation: .toggle_modal, workspace_id: graph.workspace.id, object_id: picker.id, strings: names })
			cx.release(lease)
		}
	}
}

// Rust: git_graph.rs:2685 GitGraph::copy_selected_commit_tag
pub fn (graph &GitGraph) copy_selected_commit_tag(mut cx Host) {
	if index := graph.selected_entry_idx { graph.copy_commit_tag(index, mut cx) }
}

// Rust: git_graph.rs:2697 GitGraph::schedule_git_task
pub fn (graph &GitGraph) schedule_git_task(task ResolvedGitTask, mut cx Host) {
	if lease := cx.upgrade(graph.workspace) {
		cx.request(NativeRequest{ operation: .schedule_task, workspace_id: graph.workspace.id, resolved_task: task.clone(), flag: false })
		cx.release(lease)
	}
}

pub fn (mut graph GitGraph) advance_tasks(mut cx Host) {
	graph.advance_search(mut cx)
	graph.advance_commit_diff(mut cx)
	graph.advance_selected_commit_message(mut cx)
	cx.advance_copy_timers()
}

// Releases the view's Markdown/scroll ownership while any rendered frame keeps
// its independent strong captures alive.
pub fn (mut graph GitGraph) drop_selected_commit_message(mut cx Host) {
	if message := graph.selected_commit_message {
		cx.drop_local_entity(message.markdown)
		cx.drop_local_entity(message.scroll_handle)
		for lease in message.leases { cx.release(lease) }
	}
	graph.selected_commit_message = none
}
