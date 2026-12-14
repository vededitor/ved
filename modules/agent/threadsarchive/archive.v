// SPDX-License-Identifier: GPL-3.0-or-later
module threadsarchive

import sync.arc

fn floor_week(day i64) i64 {
	value := day + 3
	return if value >= 0 { value / 7 } else { (value - 6) / 7 }
}

pub fn time_bucket_from_dates(reference LocalDate, date LocalDate) TimeBucket {
	if date.epoch_day == reference.epoch_day { return .today }
	if date.epoch_day == reference.epoch_day - 1 { return .yesterday }
	if floor_week(date.epoch_day) == floor_week(reference.epoch_day) { return .this_week }
	if floor_week(date.epoch_day) == floor_week(reference.epoch_day - 7) { return .past_week }
	return .older
}

pub fn (bucket TimeBucket) label() string {
	return match bucket {
		.today { 'Today' }
		.yesterday { 'Yesterday' }
		.this_week { 'This Week' }
		.past_week { 'Past Week' }
		.older { 'Older' }
	}
}

fn ascii_fold(value rune) rune {
	return if value >= `A` && value <= `Z` { value + 32 } else { value }
}

fn rune_byte_len(value rune) int {
	return if value < 0x80 {
		1
	} else if value < 0x800 {
		2
	} else if value < 0x10000 {
		3
	} else {
		4
	}
}

pub fn fuzzy_match_positions(query &string, candidate &string) ?[]int {
	query_chars := query.runes()
	if query_chars.len == 0 { return []int{} }
	candidate_chars := candidate.runes()
	if query_chars.len > candidate_chars.len { return none }
	mut offsets := []int{cap: candidate_chars.len}
	mut offset := 0
	for c in candidate_chars {
		offsets << offset
		offset += rune_byte_len(c)
	}
	for start in 0 .. candidate_chars.len - query_chars.len + 1 {
		mut matches := true
		for qi, query_char in query_chars {
			if ascii_fold(candidate_chars[start + qi]) != ascii_fold(query_char) {
				matches = false
				break
			}
		}
		if matches { return offsets[start..start + query_chars.len].clone() }
	}
	return none
}

pub fn format_history_entry_timestamp(entry Timestamp, host &Host) string {
	return format_timestamp(entry, host.now())
}

pub fn format_timestamp(entry Timestamp, now Timestamp) string {
	mut seconds := now.seconds - entry.seconds
	if seconds > 0 && now.nanoseconds < entry.nanoseconds {
		seconds--
	} else if seconds < 0 && now.nanoseconds > entry.nanoseconds {
		seconds++
	}
	minutes := seconds / 60
	hours := seconds / 3600
	days := seconds / 86400
	weeks := days / 7
	months := days / 30
	if minutes < 60 { return '${if minutes > 1 { minutes } else { 1 }}m' }
	if hours < 24 { return '${if hours > 1 { hours } else { 1 }}h' }
	if days < 7 { return '${if days > 1 { days } else { 1 }}d' }
	if weeks < 4 { return '${if weeks > 1 { weeks } else { 1 }}w' }
	return '${if months > 1 { months } else { 1 }}mo'
}

fn thread_time(metadata &ThreadMetadata) Timestamp {
	return metadata.created_at or { metadata.updated_at }
}

fn earlier(a Timestamp, b Timestamp) bool {
	return a.seconds < b.seconds || (a.seconds == b.seconds && a.nanoseconds < b.nanoseconds)
}

pub fn new_archive(workspace arc.Weak[threadsarchive.Resource], connections arc.Weak[threadsarchive.Resource], servers arc.Weak[threadsarchive.Resource], window &Window, host &Host) ThreadsArchiveView {
	focus := host.new_focus()
	placeholder := 'Search all threads…'
	editor := host.new_filter_editor(window, &placeholder)
	editor_subscription := host.subscribe_filter_editor(editor.get())
	editor_focus := host.editor_focus(editor.get())
	host.detach_subscription(host.observe_focus(editor_focus.get(), window, .filter_in))
	drop_owned(editor_focus)
	metadata_subscription := host.observe_metadata()
	host.detach_subscription(host.observe_focus(focus.get(), window, .archive_out))
	mut view := ThreadsArchiveView{
		owner:                  host.new_owner()
		focus:                  focus
		list_state:             host.new_list(0, 1000)
		filter_editor:          editor
		subscriptions:          [editor_subscription, metadata_subscription]
		workspace:              workspace
		agent_connection_store: connections
		agent_server_store:     servers
	}
	view.update_items(host)
	view.reload_branch_names_if_threads_changed(host)
	return view
}

pub fn (mut view ThreadsArchiveView) on_filter_edited(host &Host) { view.update_items(host) }

pub fn (mut view ThreadsArchiveView) on_filter_focus_in(host &Host) {
	if view.selection != none {
		view.selection = none
		host.notify()
	}
}

pub fn (mut view ThreadsArchiveView) on_focus_out(host &Host) {
	view.selection = none
	host.notify()
}

pub fn (mut view ThreadsArchiveView) on_metadata_changed(host &Host) {
	view.update_items(host)
	view.reload_branch_names_if_threads_changed(host)
}

pub fn (view &ThreadsArchiveView) has_selection() bool { return view.selection != none }

pub fn (mut view ThreadsArchiveView) clear_selection() { view.selection = none }

pub fn (mut view ThreadsArchiveView) mark_restoring(thread_id &string, host &Host) {
	view.restoring[*thread_id] = true
	host.notify()
}

pub fn (mut view ThreadsArchiveView) clear_restoring(thread_id &string, host &Host) {
	view.restoring.delete(*thread_id)
	host.notify()
}

pub fn (view &ThreadsArchiveView) focus_filter_editor(window &Window, host &Host) {
	focus := host.editor_focus(view.filter_editor.get())
	host.focus(focus.get(), window)
	drop_owned(focus)
}

pub fn (view &ThreadsArchiveView) is_filter_editor_focused(window &Window, host &Host) bool {
	focus := host.editor_focus(view.filter_editor.get())
	result := host.is_focused(focus.get(), window)
	drop_owned(focus)
	return result
}

pub fn (view &ThreadsArchiveView) focus_handle() arc.Arc[threadsarchive.Resource] {
	return view.focus.clone()
}

pub fn (mut view ThreadsArchiveView) update_items(host &Host) {
	entries := host.thread_entries()
	mut has_archived := false
	for entry in entries {
		if entry.archived {
			has_archived = true
			break
		}
	}
	// If we're filtering to archived threads but none remain (e.g. the
	// user just deleted the last one), fall back to showing all threads
	// so they aren't stranded with an empty list and a disabled toggle.
	if view.thread_filter == .archived_only && !has_archived { view.thread_filter = .all }
	mut order := []int{}
	for index, entry in entries {
		if view.thread_filter == .archived_only && !entry.archived { continue }
		mut position := order.len
		for i, previous in order {
			if earlier(thread_time(&entry), thread_time(&entries[previous])) {
				position = i
				break
			}
		}
		order.insert(position, index)
	}
	text := host.editor_text(view.filter_editor.get())
	query := host.unicode_lowercase(&text)
	today := host.local_date(host.now())
	mut items := []ArchiveListItem{cap: order.len + 5}
	mut bucket := ?TimeBucket(none)
	for ordered := order.len - 1; ordered >= 0; ordered-- {
		entry := &entries[order[ordered]]
		mut positions := []int{}
		if query.len > 0 {
			if title_positions := fuzzy_match_positions(&query, &entry.display_title) {
				positions = own_positions(title_positions)
			} else {
				// If title didn't match, also try matching the project name
				// (the basename of any of the thread's worktree paths), so
				// typing a project name surfaces its threads here too.
				mut path_match := false
				for path in entry.folder_paths {
					name := host.file_name(&path)
					if name.present && fuzzy_match_positions(&query, &name.text) != none {
						path_match = true
						break
					}
				}
				if !path_match { continue }
			}
		}
		next_bucket := time_bucket_from_dates(today, host.local_date(thread_time(entry)))
		if bucket != ?TimeBucket(next_bucket) {
			bucket = next_bucket
			items << ArchiveListItem{ kind: .separator, bucket: next_bucket }
		}
		items << ArchiveListItem{ kind: .entry, thread: entry.clone(), highlight_positions: positions }
	}
	preserve := view.preserve_selection_on_next_update
	view.preserve_selection_on_next_update = false
	saved_scroll := host.list_scroll_top(view.list_state.get())
	host.list_reset(view.list_state.get(), items.len)
	view.items = items
	if index := view.hovered_index {
		if index >= view.items.len || !view.is_selectable_item(index) { view.hovered_index = none }
	}
	host.list_scroll_to(view.list_state.get(), saved_scroll)
	if preserve {
		if index := view.selection {
			mut next := view.find_next_selectable(index)
			if next == none && index > 0 { next = view.find_previous_selectable(index - 1) }
			view.selection = next
			if selected := next { host.list_reveal(view.list_state.get(), selected) }
		}
	} else {
		view.selection = none
	}
	host.notify()
}

pub fn (mut view ThreadsArchiveView) reload_branch_names_if_threads_changed(host &Host) {
	mut current := map[string]bool{}
	for item in view.items { if item.kind == .entry { current[item.thread.thread_id] = true } }
	if current != view.archived_thread_ids {
		view.archived_thread_ids = current
		view.load_archived_branch_names(host)
	}
}

pub fn (mut view ThreadsArchiveView) load_archived_branch_names(host &Host) {
	task := host.branch_names_task()
	view.load_branch_names_task = [host.spawn_branch_names(BranchNamesJob{ view: view.owner.downgrade(), task: task })]
}

pub fn (job &BranchNamesJob) run(host &Host) !map[string]map[string]string {
	return host.await_branch_names(&job.task) or {
		message := err.msg()
		host.log_error(&message)
		return err
	}
}

pub fn (job &BranchNamesJob) complete(mut view ThreadsArchiveView, names map[string]map[string]string, host &Host) {
	owner := job.view.upgrade() or {
		message := 'archive view no longer exists'
		host.log_error(&message)
		return
	}
	live := arc.ptr_eq(&owner, &view.owner)
	drop_owned(owner)
	if !live { return }
	view.archived_branch_names = names
	host.notify()
}

pub fn (mut view ThreadsArchiveView) reset_filter_editor_text(window &Window, host &Host) {
	empty := ''
	host.set_editor_text(view.filter_editor.get(), &empty, window)
}

pub fn (mut view ThreadsArchiveView) archive_thread(thread_id string, host &Host) {
	view.preserve_selection_on_next_update = true
	host.archive_metadata(&thread_id)
}

pub fn (mut view ThreadsArchiveView) archive_selected_thread(host &Host) {
	index := view.selection or { return }
	if !view.is_selectable_item(index) || view.items[index].thread.archived { return }
	id := view.items[index].thread.thread_id.clone()
	view.archive_thread(id, host)
}

pub fn (mut view ThreadsArchiveView) unarchive_thread(metadata ThreadMetadata, window &Window, host &Host) {
	if metadata.thread_id in view.restoring { return }
	if metadata.folder_paths.len == 0 {
		view.show_project_picker_for_thread(metadata, window, host)
		return
	}
	view.mark_restoring(&metadata.thread_id, host)
	view.selection = none
	view.reset_filter_editor_text(window, host)
	host.emit(ArchiveEvent{ kind: .activate, thread: [metadata] })
}

pub fn (view &ThreadsArchiveView) show_project_picker_for_thread(metadata ThreadMetadata, window &Window, host &Host) {
	workspace := view.workspace.upgrade() or { return }
	context := host.workspace_context(workspace.get())
	host.show_project_picker(workspace.get(), PickerRequest{
		thread:                metadata
		fs:                    context.fs
		archive_view:          view.owner.downgrade()
		current_workspace_id:  context.database_id
		sibling_workspace_ids: context.sibling_workspace_ids
	}, window)
	drop_owned(workspace)
}

pub fn (view &ThreadsArchiveView) is_selectable_item(index int) bool {
	return index >= 0 && index < view.items.len && view.items[index].kind == .entry
}

pub fn (view &ThreadsArchiveView) find_next_selectable(start int) ?int {
	for index in start .. view.items.len { if view.is_selectable_item(index) { return index } }
	return none
}

pub fn (view &ThreadsArchiveView) find_previous_selectable(start int) ?int {
	for index := start; index >= 0; index-- { if view.is_selectable_item(index) { return index } }
	return none
}

pub fn (mut view ThreadsArchiveView) editor_move_down(window &Window, host &Host) {
	view.select_next(host)
	if view.selection != none { host.focus(view.focus.get(), window) }
}

pub fn (mut view ThreadsArchiveView) editor_move_up(window &Window, host &Host) {
	view.select_previous(window, host)
	if view.selection != none { host.focus(view.focus.get(), window) }
}

pub fn (mut view ThreadsArchiveView) select_next(host &Host) {
	start := if index := view.selection { index + 1 } else { 0 }
	if next := view.find_next_selectable(start) {
		view.selection = next
		host.list_reveal(view.list_state.get(), next)
		host.notify()
	}
}

pub fn (mut view ThreadsArchiveView) select_previous(window &Window, host &Host) {
	if index := view.selection {
		previous := if index > 0 { view.find_previous_selectable(index - 1) } else { ?int(none) }
		if selected := previous {
			view.selection = selected
			host.list_reveal(view.list_state.get(), selected)
		} else {
			view.selection = none
			view.focus_filter_editor(window, host)
		}
		host.notify()
	} else {
		last := if view.items.len > 0 { view.items.len - 1 } else { 0 }
		if selected := view.find_previous_selectable(last) {
			view.selection = selected
			host.list_reveal(view.list_state.get(), selected)
			host.notify()
		}
	}
}

pub fn (mut view ThreadsArchiveView) select_first(host &Host) {
	if first := view.find_next_selectable(0) {
		view.selection = first
		host.list_reveal(view.list_state.get(), first)
		host.notify()
	}
}

pub fn (mut view ThreadsArchiveView) select_last(host &Host) {
	last := if view.items.len > 0 { view.items.len - 1 } else { 0 }
	if selected := view.find_previous_selectable(last) {
		view.selection = selected
		host.list_reveal(view.list_state.get(), selected)
		host.notify()
	}
}

pub fn (mut view ThreadsArchiveView) confirm(window &Window, host &Host) {
	index := view.selection or { return }
	if !view.is_selectable_item(index) { return }
	metadata := view.items[index].thread.clone()
	view.unarchive_thread(metadata, window, host)
}

pub fn (mut view ThreadsArchiveView) remove_selected_thread(host &Host) {
	index := view.selection or { return }
	if !view.is_selectable_item(index) { return }
	metadata := view.items[index].thread.clone()
	view.preserve_selection_on_next_update = true
	view.delete_thread(metadata.thread_id, metadata.session_id, metadata.agent_id, host)
}

pub fn (job &DeleteThreadJob) finish(host &Host) {
	job.run(host) or {
		message := err.msg()
		host.log_error(&message)
	}
}

pub fn (view &ThreadsArchiveView) delete_thread(thread_id string, session_id OptionalText, agent string, host &Host) {
	host.delete_metadata(&thread_id)
	connections := view.agent_connection_store.upgrade() or { return }
	task := host.request_connection(connections.get(), &agent, host.global_fs(), host.global_thread_store())
	drop_owned(connections)
	host.spawn_delete(DeleteThreadJob{ thread_id: thread_id, session_id: session_id, connection_task: task })
}

pub fn (job &DeleteThreadJob) run(host &Host) ! {
	host.cleanup_archived_worktrees(&job.thread_id)
	connection := host.await_connection(&job.connection_task)!
	defer { drop_owned(connection) }
	if job.session_id.present {
		if list := host.session_list(connection.get()) {
			defer { drop_owned(list) }
			if host.supports_delete(list.get()) {
				task := host.delete_session(list.get(), &job.session_id.text)
				defer { drop_owned(task) }
				host.await_unit(&task)!
			}
		}
	}
}

fn own_positions(values []int) []int { return values }
