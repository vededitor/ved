// SPDX-License-Identifier: GPL-3.0-or-later
module threadsarchive

import sync.arc

pub struct SiblingRows implements IClone {
pub:
	rows             []StringMatch
	folder_positions map[int][]int
}

pub fn sibling_candidates(workspaces &[]RecentWorkspace, indices &[]int, host &Host) []StringMatchCandidate {
	mut result := []StringMatchCandidate{}
	for index_ref in indices {
		index := *index_ref
		for field in 0 .. 2 {
			mut parts := []string{}
			paths := if field == 0 {
				workspaces[index].identity_paths.clone()
			} else {
				workspaces[index].paths.clone()
			}
			for path in paths { parts << host.compact_path(&path) }
			result << StringMatchCandidate{ id: index * 2 + field, string: parts.join('') }
		}
	}
	return result
}

pub fn match_siblings(candidates &[]StringMatchCandidate, query &string, smart_case bool, host &Host) SiblingRows {
	return sibling_rows(host.match_strings(candidates, query, smart_case, true, candidates.len), sibling_row_limit)
}

fn compare_matches(a &StringMatch, b &StringMatch) int {
	if a.score > b.score { return -1 }
	if a.score < b.score { return 1 }
	if a.candidate_id < b.candidate_id { return -1 }
	if a.candidate_id > b.candidate_id { return 1 }
	return 0
}

pub fn sibling_rows(field_matches []StringMatch, row_limit int) SiblingRows {
	mut matches := own_matches(field_matches)
	matches.sort_with_compare(compare_matches)
	mut rows := []StringMatch{}
	mut indices := map[int]int{}
	mut folders := map[int][]int{}
	for field in matches {
		workspace_index := field.candidate_id / 2
		mut row_index := indices[workspace_index] or { -1 }
		if row_index < 0 {
			row_index = rows.len
			rows << StringMatch{ candidate_id: workspace_index, score: field.score }
			indices[workspace_index] = row_index
		}
		if field.candidate_id % 2 == 1 {
			folders[workspace_index] = field.positions.clone()
		} else {
			rows[row_index].positions = field.positions.clone()
		}
	}
	if rows.len > row_limit { rows.trim(row_limit) }
	return SiblingRows{ rows: rows, folder_positions: folders }
}

pub fn load_project_picker_workspaces(db &Resource, fs &Resource, current_workspace_id ?i64, sibling_workspace_ids &map[i64]bool, host &Host) LoadedWorkspaces {
	workspaces := host.recent_workspaces(db, fs) or {
		message := err.msg()
		host.log_error(&message)
		[]RecentWorkspace{}
	}
	mut this_window := map[i64]bool{}
	mut groups := []GroupKey{}
	for workspace in workspaces {
		if workspace.workspace_id in *sibling_workspace_ids && current_workspace_id != ?i64(workspace.workspace_id) {
			this_window[workspace.workspace_id] = true
			groups << workspace.group_key.clone()
		}
	}
	// The current workspace's group stays under "Recent Projects", as on `main`, so a newer member of it can still be chosen.
	mut recent := map[i64]bool{}
	deduped := host.dedupe_workspaces(workspaces.clone())
	for workspace in deduped {
		if current_workspace_id == ?i64(workspace.workspace_id) { continue }
		mut matching_group := false
		for group in groups {
			if host.group_matches(&group, &workspace.group_key) {
				matching_group = true
				break
			}
		}
		if !matching_group { recent[workspace.workspace_id] = true }
	}
	return LoadedWorkspaces{ workspaces: workspaces, this_window_workspace_ids: this_window, recent_workspace_ids: recent }
}

pub fn new_project_picker_modal(request PickerRequest, window &Window, host &Host) ProjectPickerModal {
	mut delegate := ProjectPickerDelegate{ thread: request.thread, archive_view: request.archive_view, focus: host.new_focus() }
	picker := host.new_picker(window)
	delegate.focus = host.picker_focus(picker.get())
	subscription := host.subscribe_picker_dismiss(picker.get())
	owner := host.new_owner()
	host.spawn_workspace_load(WorkspaceLoadJob{
		modal:                 owner.downgrade()
		db:                    host.global_workspace_db()
		fs:                    request.fs
		current_workspace_id:  request.current_workspace_id
		sibling_workspace_ids: request.sibling_workspace_ids
		window:                *window
	})
	focus := host.picker_focus(picker.get())
	host.focus(focus.get(), window)
	drop_owned(focus)
	return ProjectPickerModal{ owner: owner, picker: picker, subscription: subscription, delegate: delegate }
}

pub fn (_ &ProjectPickerModal) on_picker_dismiss(host &Host) { host.emit_dismiss() }

pub fn (modal &ProjectPickerModal) focus_handle(host &Host) arc.Arc[threadsarchive.Resource] {
	return host.picker_focus(modal.picker.get())
}

pub fn (job &WorkspaceLoadJob) run(host &Host) LoadedWorkspaces {
	return load_project_picker_workspaces(job.db.get(), job.fs.get(), job.current_workspace_id, &job.sibling_workspace_ids, host)
}

pub fn (job &WorkspaceLoadJob) complete(mut modal ProjectPickerModal, loaded LoadedWorkspaces, host &Host) {
	owner := job.modal.upgrade() or { return }
	live := arc.ptr_eq(&owner, &modal.owner)
	drop_owned(owner)
	if !live { return }
	modal.delegate.this_window_workspace_ids = loaded.this_window_workspace_ids
	modal.delegate.recent_workspace_ids = loaded.recent_workspace_ids
	modal.delegate.workspaces = loaded.workspaces
	query := host.picker_query(modal.picker.get())
	modal.delegate.update_matches(query, host)
	host.picker_matches_changed(modal.picker.get())
}

pub fn (mut delegate ProjectPickerDelegate) update_working_directories_and_unarchive(paths []string, window &Window, host &Host) {
	delegate.thread.worktree_paths = host.worktree_paths_from_folders(&paths)
	delegate.thread.folder_paths = paths.clone()
	host.update_working_directories(&delegate.thread.thread_id, paths)
	host.spawn_activation(ActivationJob{ archive_view: delegate.archive_view.clone(), thread: delegate.thread.clone(), window: *window })
}

pub fn (job &ActivationJob) apply(mut view ThreadsArchiveView, host &Host) {
	owner := job.archive_view.upgrade() or {
		message := 'archive view no longer exists'
		host.log_error(&message)
		return
	}
	live := arc.ptr_eq(&owner, &view.owner)
	drop_owned(owner)
	if !live { return }
	view.selection = none
	view.reset_filter_editor_text(&job.window, host)
	host.emit(ArchiveEvent{ kind: .activate, thread: [job.thread.clone()] })
}

pub fn (delegate &ProjectPickerDelegate) is_sibling_workspace(id i64) bool {
	return id in delegate.this_window_workspace_ids
}

pub fn (delegate &ProjectPickerDelegate) is_recent_workspace(id i64) bool {
	return id in delegate.recent_workspace_ids
}

pub fn (delegate &'a ProjectPickerDelegate) selected_match['a]() ?&'a StringMatch {
	index := delegate.selected_index
	if index < 0 || index >= delegate.filtered_entries.len || delegate.filtered_entries[index].kind != .workspace {
		return none
	}
	return &delegate.filtered_entries[index].hit
}

pub fn (delegate &ProjectPickerDelegate) open_local_folder(picker &arc.Arc[threadsarchive.Resource], window &Window, host &Host) {
	task := host.prompt_paths(FolderPromptOptions{})
	host.spawn_folder_prompt(FolderPromptJob{ picker: picker.downgrade(), task: task, window: *window })
}

pub fn (job &FolderPromptJob) complete(mut modal ProjectPickerModal, host &Host) {
	result := host.await_paths(&job.task) or { return }
	if !result.selected || result.paths.len == 0 { return }
	owner := job.picker.upgrade() or {
		message := 'project picker no longer exists'
		host.log_error(&message)
		return
	}
	live := arc.ptr_eq(&owner, &modal.picker)
	drop_owned(owner)
	if !live { return }
	modal.delegate.update_working_directories_and_unarchive(result.paths, &job.window, host)
	host.emit_dismiss()
}

pub fn project_picker_name() string { return 'thread archive project picker' }

pub fn (delegate &ProjectPickerDelegate) placeholder_text() arc.Arc[threadsarchive.Text] {
	return arc.new(Text{ value: 'Associate the "${delegate.thread.display_title}" thread with...' })
}

pub fn (delegate &ProjectPickerDelegate) match_count() int { return delegate.filtered_entries.len }

pub fn (delegate &ProjectPickerDelegate) selected_index() int { return delegate.selected_index }

pub fn (mut delegate ProjectPickerDelegate) set_selected_index(index int) {
	delegate.selected_index = index
}

pub fn (delegate &ProjectPickerDelegate) can_select(index int) bool {
	return index >= 0 && index < delegate.filtered_entries.len && delegate.filtered_entries[index].kind == .workspace
}

pub fn (mut delegate ProjectPickerDelegate) update_matches(query_text string, host &Host) {
	query := host.trim_start(&query_text)
	mut smart_case := false
	for c in query.runes() {
		if host.unicode_uppercase(c) {
			smart_case = true
			break
		}
	}
	empty := query.len == 0
	mut sibling_indices := []int{}
	for index, workspace in delegate.workspaces {
		if delegate.is_sibling_workspace(workspace.workspace_id) { sibling_indices << index }
	}
	siblings := sibling_candidates(&delegate.workspaces, &sibling_indices, host)
	matched := match_siblings(&siblings, &query, smart_case, host)
	delegate.sibling_folder_positions = matched.folder_positions
	mut recent_candidates := []StringMatchCandidate{}
	for index, workspace in delegate.workspaces {
		if !delegate.is_recent_workspace(workspace.workspace_id) { continue }
		mut parts := []string{}
		for path in workspace.identity_paths { parts << host.compact_path(&path) }
		recent_candidates << StringMatchCandidate{ id: index, string: parts.join('') }
	}
	mut recent_matches := host.match_strings(&recent_candidates, &query, smart_case, true, 100)
	recent_matches.sort_with_compare(compare_matches)
	mut entries := []ProjectPickerEntry{}
	has_siblings := if empty { siblings.len > 0 } else { matched.rows.len > 0 }
	if has_siblings {
		entries << ProjectPickerEntry{ kind: .header, header: 'This Window' }
		if empty {
			for index, workspace in delegate.workspaces {
				if delegate.is_sibling_workspace(workspace.workspace_id) {
					entries << ProjectPickerEntry{ kind: .workspace, hit: StringMatch{ candidate_id: index } }
				}
			}
		} else {
			for hit in matched.rows {
				entries << ProjectPickerEntry{ kind: .workspace, hit: copy_hit(&hit) }
			}
		}
	}
	has_recent := if empty { recent_candidates.len > 0 } else { recent_matches.len > 0 }
	if has_recent {
		entries << ProjectPickerEntry{ kind: .header, header: 'Recent Projects' }
		if empty {
			for index, workspace in delegate.workspaces {
				if delegate.is_recent_workspace(workspace.workspace_id) {
					entries << ProjectPickerEntry{ kind: .workspace, hit: StringMatch{ candidate_id: index } }
				}
			}
		} else {
			for hit in recent_matches {
				entries << ProjectPickerEntry{ kind: .workspace, hit: copy_hit(&hit) }
			}
		}
	}
	delegate.filtered_entries = entries
	delegate.selected_index = 0
	for index, entry in delegate.filtered_entries {
		if entry.kind == .workspace {
			delegate.selected_index = index
			break
		}
	}
}

pub fn (mut delegate ProjectPickerDelegate) confirm(window &Window, host &Host) {
	hit := delegate.selected_match() or { return }
	candidate_id := hit.candidate_id
	if candidate_id < 0 || candidate_id >= delegate.workspaces.len { return }
	paths := delegate.workspaces[candidate_id].paths.clone()
	delegate.update_working_directories_and_unarchive(paths, window, host)
	host.emit_dismiss()
}

pub fn (_ &ProjectPickerDelegate) dismissed() {}

pub fn (delegate &ProjectPickerDelegate) no_matches_text() OptionalText {
	return some_text(if delegate.workspaces.len == 0 {
		'No recent projects found'
	} else {
		'No matches'
	})
}

fn own_matches(values []StringMatch) []StringMatch { return values }

fn copy_hit(hit &StringMatch) StringMatch {
	return StringMatch{ candidate_id: hit.candidate_id, score: hit.score, string: hit.string.clone(), positions: hit.positions.clone() }
}
