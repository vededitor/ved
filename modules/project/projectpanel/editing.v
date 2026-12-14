// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

pub fn (mut panel ProjectPanel) populate_validation_error(mut cx PanelContext) {
	mut edit := panel.edit_snapshot() or { return }
	name := panel.filename_text.clone()
	mut validation := ValidationState{}
	if name != '' {
		trimmed := name.trim_space()
		if trimmed == '' {
			validation = ValidationState{.error, 'File or directory name cannot be empty.'}
		} else if trimmed != name {
			validation = ValidationState{.warning, 'File or directory name contains leading or trailing whitespace.'}
		} else {
			if relative := relative_from_unix_str(trimmed.trim_left('/')) {
				if project := panel.project_snapshot(&cx) {
					if tree := project.worktree_for_id(edit.worktree_id) {
						if entry := tree.entry_for_id(edit.entry_id) {
							path := if edit.is_new_entry() {
								join_path(entry.path, relative)
							} else {
								join_path(parent_path(entry.path) or { '' }, relative)
							}
							if existing := tree.entry_for_path(path.clone()) {
								if edit.is_new_entry() || (!project.entry_is_worktree_root(entry.id) && existing.id != entry.id) {
									validation = ValidationState{.error, "File or directory '${relative}' already exists at location. Please choose a different name."}
								}
							}
						}
					}
				}
			} else {
				validation = ValidationState{.warning, 'File or directory name contains leading or trailing whitespace.'}
			}
		}
	}
	edit.validation_state = validation
	panel.state.edit_state = edit
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) new_file(mut cx PanelContext) { panel.add_entry(false, mut cx) }

pub fn (mut panel ProjectPanel) new_directory(mut cx PanelContext) { panel.add_entry(true, mut cx) }

pub fn (mut panel ProjectPanel) add_entry(is_dir bool, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	mut selected := panel.selection_snapshot()
	if selected == none {
		root_id := panel.last_root_id() or { return }
		tree := project.worktree_for_entry(root_id) or { return }
		selected = SelectedEntry{tree.id, root_id}
		panel.selection = selected
	}
	selection := selected or { return }
	resolved := panel.resolve_entry(selection.entry_id)
	tree := project.worktree_for_id(selection.worktree_id) or { return }
	mut ids := panel.expanded_ids(tree.id)
	if tree.id !in panel.state.expanded_dir_ids {
		root := tree.root_entry() or { return }
		ids = [root.id]
	}
	mut entry := tree.entry_for_id(resolved) or { return }
	for !entry.is_dir() {
		parent := parent_path(entry.path) or { return }
		entry = tree.entry_for_path(parent) or { return }
	}
	insert_sorted(mut ids, entry.id)
	panel.state.expanded_dir_ids[tree.id] = ids
	panel.marked_entries.clear()
	panel.state.edit_state = EditState{
		worktree_id:          tree.id
		entry_id:             entry.id
		is_dir:               is_dir
		previously_focused:   panel.selection_snapshot()
		temporarily_unfolded: if resolved != selection.entry_id {
			?u64(resolved)
		} else {
			none
		}
	}
	panel.filename_text = ''
	panel.filename_selection = IndexRange{}
	cx.emit(NativeEffect{ kind: .dispatch_action, id: panel.filename_editor, message: 'editor.clear' })
	panel.update_visible_entries(SelectedEntry{tree.id, new_entry_id}, true, true, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) rename_impl(selection_range ?IndexRange, mut cx PanelContext) {
	selection := panel.selection_snapshot() or { return }
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_id(selection.worktree_id) or { return }
	sub_id := panel.unflatten_entry_id(selection.entry_id)
	entry := tree.entry_for_id(sub_id) or { return }
	if tree.root_id == ?u64(entry.id) && (cx.window.platform_windows || (cx.settings.hide_root && project.visible_worktrees().len == 1)) {
		return
	}
	panel.state.edit_state = EditState{ worktree_id: tree.id, entry_id: sub_id, leaf_entry_id: selection.entry_id, is_dir: entry.is_dir() }
	name := filename(entry.path)
	range := selection_range or {
		IndexRange{0, if entry.is_dir() {
			name.len
		} else {
			path_stem(entry.path).len
		}}
	}
	panel.filename_text = name.clone()
	panel.filename_selection = range.clone()
	cx.emit(NativeEffect{ kind: .dispatch_action, id: panel.filename_editor, message: 'editor.set_text_and_selection', text: name, index: range.start, number: f32(range.end) })
	panel.update_visible_entries(none, true, true, mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) rename(mut cx PanelContext) { panel.rename_impl(none, mut cx) }

pub fn (mut panel ProjectPanel) confirm(mut cx PanelContext) { panel.confirm_edit(true, mut cx) }

pub fn (mut panel ProjectPanel) confirm_edit(refocus bool, mut cx PanelContext) ?u64 {
	mut edit := panel.edit_snapshot() or { return none }
	project := panel.project_snapshot(&cx) or { return none }
	mut name := panel.filename_text.clone()
	if project.path_style == .windows { name = name.trim_right('.') }
	if name.trim_space() == '' { return none }
	directory_suffix := name.ends_with('/') || (project.path_style == .windows && name.ends_with('\\'))
	name = if project.path_style == .windows { name.trim_left('/\\') } else { name.trim_left('/') }
	name = normalize_relative(name.clone(), project.path_style) or { return none }
	is_new := edit.is_new_entry()
	edit.is_dir = edit.is_dir || (is_new && directory_suffix)
	panel.state.edit_state = edit.clone()
	tree := project.worktree_for_id(edit.worktree_id) or { return none }
	entry := tree.entry_for_id(edit.entry_id) or { return none }
	path := if is_new {
		join_path(entry.path, name.clone())
	} else {
		join_path(parent_path(entry.path) or { '' }, name.clone())
	}
	if is_new {
		panel.selection = SelectedEntry{tree.id, new_entry_id}
		if tree.entry_for_path(path.clone()) != none { return none }
	} else if !project.entry_is_worktree_root(entry.id) {
		if existing := tree.entry_for_path(path.clone()) {
			if existing.id == entry.id && refocus { cx.focus(panel.focus_handle) }
			return none
		}
	}
	new_path := ProjectPath{tree.id, path.clone()}
	old_path := ProjectPath{tree.id, entry.path}
	mut changes := []Change{}
	if is_new {
		changes << Change{ kind: 'created', to: new_path.clone() }
	} else {
		for directory in missing_parent_dirs(&tree, new_path.clone()).reverse() {
			changes << Change{ kind: 'dir_created', to: directory }
		}
		changes << Change{ kind: 'renamed', from: old_path.clone(), to: new_path.clone() }
	}
	id := panel.start_native('edit', NativeRequest{
		kind:        if is_new {
			.create_entry
		} else {
			.rename_entry
		}
		worktree_id: tree.id
		entry_id:    entry.id
		path:        if is_new { path.clone() } else { old_path.path.clone() }
		to_path:     if is_new { '' } else { path.clone() }
		is_dir:      edit.is_dir
	}, mut cx)
	mut operation := panel.operation_snapshot(id) or { return none }
	operation.stage = 'edit'
	operation.entry_id = if is_new { new_entry_id } else { entry.id }
	operation.worktree_id = tree.id
	operation.new_path = new_path.clone()
	operation.old_path = old_path
	operation.is_dir = edit.is_dir
	operation.flag = is_new
	operation.filename = name.clone()
	operation.changes = changes
	panel.operations[id] = operation
	if refocus { cx.focus(panel.focus_handle) }
	edit.processing_filename = name
	panel.state.edit_state = edit
	cx.notify(panel.id)
	return id
}

pub fn (mut panel ProjectPanel) finish_edit(mut operation Operation, reply NativeReply, mut cx PanelContext) {
	panel.state.edit_state = none
	cx.notify(panel.id)
	if failure := reply.failure {
		panel.marked_entries.clear()
		panel.update_visible_entries(none, false, false, mut cx)
		panel.notify_error(failure, mut cx)
		return
	}
	if reply.cancelled { return }
	if entry := reply.created {
		panel.record_changes(operation.changes.clone(), mut cx)
		if selection := panel.selection_snapshot() {
			if selection.entry_id == operation.entry_id {
				panel.selection = SelectedEntry{operation.worktree_id, entry.id}
				panel.marked_entries.clear()
				panel.expand_to_selection(&cx)
			}
		}
		panel.update_visible_entries(none, false, false, mut cx)
		if operation.flag && !operation.is_dir && cx.settings.auto_open_on_create {
			panel.open_entry(entry.id, true, false, mut cx)
		}
		cx.notify(panel.id)
	} else if abs_path := reply.excluded_abs_path {
		panel.marked_entries.clear()
		panel.update_visible_entries(none, false, false, mut cx)
		if operation.is_dir {
			cx.emit(NativeEffect{ kind: .toast, id: panel.project, message: 'Created an excluded directory at ${abs_path}.\nAlter `file_scan_exclusions` in the settings to show it in the panel', text: 'excluded-directory' })
		} else if panel.workspace_alive(&cx) {
			panel.start_native('detached', NativeRequest{ kind: .open_abs_path, path: abs_path, flag: true }, mut cx)
		}
	} else {
		cx.log('native edit completion omitted CreatedEntry result')
	}
}

pub fn (mut panel ProjectPanel) discard_edit_state(mut cx PanelContext) {
	edit := panel.edit_snapshot() or { return }
	panel.state.edit_state = none
	panel.state.temporarily_unfolded_pending_state = none
	if temporarily := edit.temporarily_unfolded {
		if previously := edit.previously_focused {
			if ancestors := panel.ancestors_snapshot(temporarily + u64(0)) {
				panel.state.temporarily_unfolded_pending_state = TemporaryUnfoldedPendingState{previously, ancestors.active_ancestor() or { u64(temporarily) }}
			}
		}
	}
	panel.update_visible_entries(edit.previously_focused, false, edit.previously_focused != none, mut cx)
}

pub fn (mut panel ProjectPanel) cancel(mut cx PanelContext) {
	if cx.active_drag {
		cx.active_drag = false
		cx.emit(NativeEffect{ kind: .stop_drag })
		panel.clear_drag_state(mut cx)
		return
	}
	panel.marked_entries.clear()
	cx.notify(panel.id)
	panel.discard_edit_state(mut cx)
	cx.focus(panel.focus_handle)
}

pub fn (panel &ProjectPanel) create_paste_path(source SelectedEntry, target LocatedEntry, cx &PanelContext) ?PastePath {
	mut path := target.entry.path
	if target.entry.is_file() || (target.entry.is_dir() && target.entry.id == source.entry_id) {
		path = parent_path(path) or { '' }
	}
	project := panel.project_snapshot(cx) or { return none }
	tree := project.worktree_for_entry(source.entry_id) or { return none }
	entry := tree.entry_for_id(source.entry_id) or { return none }
	name := filename(entry.path)
	if name == '' { return none }
	path = join_path(path, name.clone())
	extension := if entry.is_file() { path_extension(path.clone()) } else { ?string(none) }
	stem := if entry.is_file() { path_stem(path.clone()) } else { name }
	mut range := ?IndexRange(none)
	mut index := 0
	for target.worktree.entry_for_path(path.clone()) != none {
		disambiguation := ' copy' + if index > 0 { ' ${index}' } else { '' }
		mut next := stem + disambiguation
		if ext := extension { next += '.' + ext }
		path = join_path(parent_path(path) or { '' }, next)
		range = IndexRange{0, stem.len + disambiguation.len}
		index++
	}
	return PastePath{path, range}
}

pub fn (mut panel ProjectPanel) transfer_entries(entries []SelectedEntry, transfer EntryTransferOperation, mut cx PanelContext) bool {
	located := panel.selected_entry_handle(&cx) or { return false }
	target := panel.selected_sub_entry(&cx) or { return false }
	project := panel.project_snapshot(&cx) or { return false }
	id := cx.allocate_id()
	mut operation := Operation{ id: id, kind: 'transfer', worktree_id: located.worktree.id, flag: transfer == .move }
	for source in selected_set(entries) {
		paste := panel.create_paste_path(source, target, &cx) or { return false }
		destination := ProjectPath{located.worktree.id, paste.path.clone()}
		old_path := project.path_for_entry(source.entry_id) or { return false }
		request := NativeRequest{ kind: if transfer == .copy { .copy_entry } else { .rename_entry }, panel_id: panel.id, project_id: panel.project, workspace_id: panel.workspace, worktree_id: located.worktree.id, entry_id: source.entry_id, path: old_path.path, to_path: paste.path, retained_ids: [panel.project] }
		operation.waiting << cx.request(request)
		operation.changes << Change{ kind: if transfer == .copy { 'created' } else { 'renamed' }, from: old_path, to: destination }
		if range := paste.disambiguation_range { operation.selection_range = range }
	}
	operation.index = operation.waiting.len
	panel.operations[id] = operation
	panel.expand_entry(located.worktree.id, located.entry.id, mut cx)
	return true
}

pub fn (mut panel ProjectPanel) finish_transfer(operation Operation, mut cx PanelContext) {
	mut changes := []Change{}
	mut last_success := ?Entry(none)
	for index, reply in operation.results {
		if failure := reply.failure {
			panel.notify_error(failure, mut cx)
			continue
		}
		if reply.cancelled { continue }
		if entry := reply.created {
			if index < operation.changes.len { changes << operation.changes[index].clone() }
			last_success = entry.clone()
		}
	}
	panel.record_changes(changes, mut cx)
	if entry := last_success {
		panel.selection = SelectedEntry{operation.worktree_id, entry.id}
		if operation.index == 1 {
			if !entry.is_dir() && cx.settings.auto_open_on_paste {
				panel.open_entry(entry.id, operation.selection_range == none, false, mut cx)
			}
			if range := operation.selection_range {
				panel.filename_selection = range.clone()
				id := panel.start_native('rename_after_transfer', NativeRequest{ kind: .defer }, mut cx)
				mut deferred := panel.operation_snapshot(id) or { return }
				deferred.selection_range = range
				panel.operations[id] = deferred
			}
		}
	}
}
