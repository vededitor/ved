// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

pub struct FileDragPath implements IClone {
pub:
	path   string
	is_dir bool
}

pub fn (selection &DraggedSelection) items() []SelectedEntry {
	return if selection.active_selection in selection.marked_selections {
		selection.marked_selections.clone()
	} else {
		[selection.active_selection]
	}
}

pub fn is_copy_modifier_set(modifiers Modifiers, macos bool) bool {
	return (macos && modifiers.alt) || (!macos && modifiers.control)
}

pub fn (panel &ProjectPanel) refresh_drag_cursor_style(modifiers Modifiers, mut cx PanelContext) {
	if existing := cx.drag_cursor_snapshot() {
		next := if is_copy_modifier_set(modifiers, cx.window.platform_macos) {
			'DragCopy'
		} else {
			'PointingHand'
		}
		if existing != next {
			cx.drag_cursor = next
			cx.emit(NativeEffect{ kind: .set_cursor, message: next })
		}
	}
}

pub fn (mut panel ProjectPanel) update_folded_directory_drag_target(is_hovered bool, target FoldedDirectoryDragTarget) {
	if is_hovered {
		panel.folded_directory_drag_target = target
	} else if panel.folded_directory_drag_target == ?FoldedDirectoryDragTarget(target) {
		panel.folded_directory_drag_target = none
	}
}

pub fn (mut panel ProjectPanel) clear_drag_state(mut cx PanelContext) {
	had_state := panel.drag_target_entry != none || panel.folded_directory_drag_target != none || panel.hover_scroll_task != none || panel.hover_expand_task != none || panel.previous_drag_position != none
	old_scroll := panel.hover_scroll_task
	old_expand := panel.hover_expand_task
	if id := old_scroll { panel.timers.delete(id) }
	if id := old_expand { panel.timers.delete(id) }
	panel.drag_target_entry = none
	panel.folded_directory_drag_target = none
	panel.hover_scroll_task = none
	panel.hover_expand_task = none
	panel.previous_drag_position = none
	if had_state { cx.notify(panel.id) }
}

pub fn file_drag_paths_for_selections(project &ProjectSnapshot, selections []SelectedEntry) ?[]FileDragPath {
	mut paths := []FileDragPath{}
	for selection in selections {
		tree := project.worktree_for_id(selection.worktree_id) or { continue }
		if !tree.local { continue }
		entry := tree.entry_for_id(selection.entry_id) or { continue }
		paths << FileDragPath{tree.absolutize(entry.path), entry.is_dir()}
	}
	if paths.len == 0 { return none }
	return paths
}

pub fn (panel &ProjectPanel) external_paths_for_dragged_selection(selections DraggedSelection, cx &PanelContext) ?[]FileDragPath {
	mut resolved := []SelectedEntry{}
	for selection in selections.items() {
		resolved << SelectedEntry{selection.worktree_id, panel.resolve_entry(selection.entry_id)}
	}
	entries := panel.disjoint_entries(selected_set(resolved), cx)
	project := panel.project_snapshot(cx) or { return none }
	return file_drag_paths_for_selections(&project, entries)
}

pub fn (panel &ProjectPanel) highlight_entry_for_external_drag(target_entry &Entry, target_worktree &WorktreeSnapshot) ?u64 {
	if target_entry.is_dir() { return target_entry.id }
	parent := parent_path(target_entry.path) or { return none }
	entry := target_worktree.entry_for_path(parent) or { return none }
	return entry.id
}

pub fn (panel &ProjectPanel) highlight_entry_for_selection_drag(target_entry &Entry, target_worktree &WorktreeSnapshot, drag_state DraggedSelection, cx &PanelContext) ?u64 {
	if drag_state.items().len == 1 && drag_state.active_selection.worktree_id == target_worktree.id {
		project := panel.project_snapshot(cx) or { return none }
		active := project.path_for_entry(drag_state.active_selection.entry_id) or { return none }
		if parent := parent_path(active.path) {
			if parent == target_entry.path || (parent_path(target_entry.path) == ?string(parent) && target_entry.is_file()) {
				return none
			}
		}
	}
	return panel.highlight_entry_for_external_drag(target_entry, target_worktree)
}

pub fn (panel &ProjectPanel) should_highlight_background_for_selection_drag(drag_state DraggedSelection, last_root_id u64, cx &PanelContext) bool {
	if drag_state.items().len > 1 { return true }
	project := panel.project_snapshot(cx) or { return false }
	if path := project.path_for_entry(drag_state.active_selection.entry_id) {
		if parent := parent_path(path.path) {
			if parent != '' { return true }
		}
	}
	if tree := project.worktree_for_entry(last_root_id) {
		return tree.id != drag_state.active_selection.worktree_id
	}
	return false
}

pub fn (bounds Bounds) contains(position Point) bool {
	return position.x >= bounds.origin.x && position.y >= bounds.origin.y && position.x < bounds.origin.x + bounds.width && position.y < bounds.origin.y + bounds.height
}

pub fn (mut panel ProjectPanel) handle_drag_move(position Point, bounds Bounds, modifiers Modifiers, mut cx PanelContext) {
	previous := panel.previous_drag_position
	if old := previous {
		if old != position { panel.refresh_drag_cursor_style(modifiers, mut cx) }
	}
	panel.previous_drag_position = position
	if !bounds.contains(position) {
		panel.clear_drag_state(mut cx)
		return
	}
	old_task := panel.hover_scroll_task
	if id := old_task { panel.timers.delete(id) }
	panel.hover_scroll_task = none
	if bounds.height <= 0 { return }
	offset := (position.y - bounds.origin.y) / bounds.height
	adjustment := if offset <= 0.05 {
		f32(8)
	} else if offset <= 0.15 {
		f32(5)
	} else if offset >= 0.95 {
		f32(-8)
	} else if offset >= 0.85 {
		f32(-5)
	} else {
		return
	}
	panel.hover_scroll_task = panel.start_timer('hover_scroll', 0, 0, 0, position, adjustment, mut cx)
}

pub fn (mut panel ProjectPanel) drop_external_files(paths []string, entry_id u64, mut cx PanelContext) {
	if paths.len == 0 { return }
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_entry(entry_id) or { return }
	entry := tree.entry_for_id(entry_id) or { return }
	target := if entry.is_dir() { entry.path } else { parent_path(entry.path) or { return } }
	id := cx.allocate_id()
	mut operation := Operation{
		id:           id
		kind:         'external_drop'
		stage:        'metadata'
		paths:        paths.clone()
		worktree_id:  tree.id
		new_path:     ProjectPath{tree.id, target.clone()}
		retained_ids: [
			tree.id,
			panel.fs,
		]
	}
	panel.retain_operation(operation.id, operation.retained_ids.clone(), mut cx)
	for path in paths {
		name := native_filename(path.clone(), if cx.window.platform_windows {
			.windows
		} else {
			.posix
		})
		if name != '' && tree.entry_for_path(join_path(target.clone(), name.clone())) != none {
			operation.changes << Change{ kind: 'replace', from: ProjectPath{ path: path }, to: ProjectPath{ path: name } }
		}
	}
	if paths.len == 1 {
		panel.continue_native(mut operation, NativeRequest{ kind: .metadata, path: paths[0] }, mut cx)
	} else {
		panel.external_drop_next_prompt(mut operation, mut cx)
	}
}

fn (mut panel ProjectPanel) external_drop_next_prompt(mut operation Operation, mut cx PanelContext) {
	operation.results.clear()
	if operation.index < operation.changes.len {
		name := operation.changes[operation.index].to.path
		operation.stage = 'replace_prompt'
		panel.continue_native(mut operation, NativeRequest{
			kind:    .prompt
			message: 'A file or folder with name ${markdown_inline_code(name)} already exists in the destination folder. Do you want to replace it?'
			buttons: [
				'Replace',
				'Cancel',
			]
		}, mut cx)
	} else if operation.paths.len > 0 {
		operation.stage = 'copy'
		panel.continue_native(mut operation, NativeRequest{ kind: .copy_external, worktree_id: operation.worktree_id, to_path: operation.new_path.path.clone(), paths: operation.paths.clone() }, mut cx)
	}
}

pub fn (mut panel ProjectPanel) finish_external_drop(mut operation Operation, reply NativeReply, mut cx PanelContext) {
	if operation.stage != 'metadata' {
		if failure := reply.failure {
			cx.log('failed to copy external paths: ${failure}')
			return
		}
	}
	if reply.cancelled { return }
	match operation.stage {
		'metadata' {
			operation.flag = reply.boolean or { false }
			panel.external_drop_next_prompt(mut operation, mut cx)
		}
		'replace_prompt' {
			if reply.answer == none {
				cx.log('native replace prompt omitted answer')
				return
			}
			if reply.answer == ?int(1) {
				path := operation.changes[operation.index].from.path
				index := operation.paths.index(path)
				if index >= 0 { operation.paths.delete(index) }
			}
			operation.index++
			panel.external_drop_next_prompt(mut operation, mut cx)
		}
		'copy' {
			ids := reply.entry_ids.clone()
			mut did_open := false
			if operation.flag && ids.len > 0 && cx.settings.auto_open_on_drop {
				panel.open_entry(ids[0], true, false, mut cx)
				did_open = true
			}
			if !did_open {
				mut selection := ?SelectedEntry(none)
				if ids.len > 0 { selection = SelectedEntry{operation.worktree_id, ids.last()} }
				for id in ids { panel.expand_entry(operation.worktree_id, id, mut cx) }
				panel.marked_entries.clear()
				panel.update_visible_entries(selection, false, false, mut cx)
			}
			mut changes := []Change{}
			if project := panel.project_snapshot(&cx) {
				if tree := project.worktree_for_id(operation.worktree_id) {
					for id in ids {
						if entry := tree.entry_for_id(id) {
							changes << Change{ kind: 'created', to: ProjectPath{tree.id, entry.path} }
						}
					}
				}
			}
			panel.record_changes(changes, mut cx)
		}
		else {}
	}
}

pub fn (mut panel ProjectPanel) download_from_remote(mut cx PanelContext) {
	entries := panel.effective_entries()
	if entries.len == 0 { return }
	project := panel.project_snapshot(&cx) or { return }
	id := cx.allocate_id()
	mut operation := Operation{ id: id, kind: 'download', stage: 'destination' }
	for selection in entries {
		tree := project.worktree_for_id(selection.worktree_id) or { continue }
		entry := tree.entry_for_id(selection.entry_id) or { continue }
		if entry.is_file() {
			operation.refresh_paths << ProjectPath{tree.id, entry.path}
			operation.paths << filename(entry.path)
		} else {
			name := filename(entry.path)
			for child in tree.entries {
				if child.is_file() && path_starts_with(child.path, entry.path) {
					suffix := if entry.path == '' {
						child.path
					} else {
						child.path[entry.path.len + 1..]
					}
					operation.refresh_paths << ProjectPath{tree.id, child.path}
					operation.paths << join_path(name, suffix)
				}
			}
		}
	}
	if operation.paths.len == 0 { return }
	operation.retained_ids = [panel.fs]
	panel.retain_operation(operation.id, operation.retained_ids.clone(), mut cx)
	panel.continue_native(mut operation, NativeRequest{ kind: .prompt_paths, message: 'Download', is_dir: true, flag: false }, mut cx)
}

fn (mut panel ProjectPanel) launch_download(mut operation Operation, mut cx PanelContext) {
	if operation.index >= operation.paths.len {
		if panel.workspace_alive(&cx) {
			cx.emit(NativeEffect{ kind: .toast, id: panel.workspace, message: 'Downloaded ${operation.paths.len} files', text: 'download-progress' })
		}
		return
	}
	if panel.workspace_alive(&cx) {
		cx.emit(NativeEffect{ kind: .toast, id: panel.workspace, message: 'Downloading ${operation.index + 1}/${operation.paths.len} files...', text: 'download-progress' })
	}
	operation.stage = 'create_parent'
	operation.results.clear()
	style := if cx.window.platform_windows { PathStyle.windows } else { PathStyle.posix }
	path := native_join_path(operation.filename, operation.paths[operation.index], style)
	parent := native_parent_path(path, style) or { '' }
	panel.continue_native(mut operation, NativeRequest{ kind: .create_directory, path: parent, retained_ids: [panel.fs] }, mut cx)
}

pub fn (mut panel ProjectPanel) finish_download(mut operation Operation, reply NativeReply, mut cx PanelContext) {
	if operation.stage == 'destination' {
		if reply.failure != none || reply.cancelled { return }
		paths := reply.paths or { return }
		if paths.len == 0 { return }
		operation.filename = paths.last()
		if panel.workspace_alive(&cx) {
			cx.emit(NativeEffect{ kind: .toast, id: panel.workspace, message: 'Downloading 0/${operation.paths.len} files...', text: 'download-progress' })
		}
		panel.launch_download(mut operation, mut cx)
	} else if operation.stage == 'create_parent' {
		if failure := reply.failure { cx.log(failure) }
		path := operation.refresh_paths[operation.index]
		operation.stage = 'download'
		operation.results.clear()
		panel.continue_native(mut operation, NativeRequest{
			kind:        .download_file
			worktree_id: path.worktree_id
			path:        path.path
			to_path:     native_join_path(operation.filename, operation.paths[operation.index], if cx.window.platform_windows {
				.windows
			} else {
				.posix
			})
		}, mut cx)
	} else {
		if failure := reply.failure { cx.log(failure) }
		operation.index++
		panel.launch_download(mut operation, mut cx)
	}
}

pub fn (mut panel ProjectPanel) drag_onto(selections DraggedSelection, target_entry_id u64, is_file bool, mut cx PanelContext) {
	mut resolved := []SelectedEntry{}
	for entry in selections.items() {
		resolved << SelectedEntry{entry.worktree_id, panel.resolve_entry(entry.entry_id)}
	}
	entries := panel.disjoint_entries(selected_set(resolved), &cx)
	project := panel.project_snapshot(&cx) or { return }
	mut roots := []u64{}
	for entry in entries {
		if project.entry_is_worktree_root(entry.entry_id) { roots << entry.entry_id }
	}
	if roots.len > 0 {
		for id in roots { panel.move_worktree_root(id, target_entry_id, mut cx) }
		return
	}
	tree := project.worktree_for_entry(target_entry_id) or { return }
	target := tree.entry_for_id(target_entry_id) or { return }
	copying := is_copy_modifier_set(cx.window.modifiers, cx.window.platform_macos)
	id := cx.allocate_id()
	mut operation := Operation{ id: id, kind: if copying { 'drag_copy' } else { 'drag_move' }, worktree_id: tree.id, active_selection: selections.active_selection, flag: panel.marked_entries.len > 0 }
	if !copying {
		for selection in selections.items() {
			resolved_id := panel.resolve_entry(selection.entry_id)
			if resolved_id == selection.entry_id { continue }
			operation.folded_selections << selection
			source := project.path_for_entry(resolved_id) or { continue }
			leaf := project.path_for_entry(selection.entry_id) or { continue }
			if !path_starts_with(leaf.path, source.path) || source.path == leaf.path { continue }
			operation.folded_suffixes[resolved_id] = if source.path == '' {
				leaf.path
			} else {
				leaf.path[source.path.len + 1..]
			}
		}
	}
	for entry in entries {
		old_path := project.path_for_entry(entry.entry_id) or { continue }
		mut destination := ''
		if copying {
			paste := panel.create_paste_path(entry, LocatedEntry{tree.clone(), target.clone()}, &cx) or { return }
			destination = paste.path
			if range := paste.disambiguation_range { operation.selection_range = range }
		} else {
			if entry.entry_id == target_entry_id { continue }
			directory := if is_file { parent_path(target.path) or { '' } } else { target.path }
			name := filename(old_path.path)
			if name == '' { continue }
			destination = join_path(directory, name)
			if destination == old_path.path {
				panel.expand_entry(tree.id, target_entry_id, mut cx)
				continue
			}
		}
		operation.waiting << cx.request(NativeRequest{
			kind:         if copying {
				.copy_entry
			} else {
				.rename_entry
			}
			panel_id:     panel.id
			project_id:   panel.project
			workspace_id: panel.workspace
			entry_id:     entry.entry_id
			worktree_id:  tree.id
			path:         old_path.path
			to_path:      destination.clone()
			retained_ids: [panel.project]
		})
		operation.request_entries << entry
		operation.move_names[entry.entry_id] = MoveNames{project.project_path_display(old_path.clone()), project.project_path_display(ProjectPath{tree.id, destination.clone()})}
		operation.changes << Change{ kind: if copying { 'created' } else { 'renamed' }, from: old_path, to: ProjectPath{tree.id, destination} }
		if !copying { panel.expand_entry(tree.id, target_entry_id, mut cx) }
	}
	operation.index = operation.waiting.len
	if operation.waiting.len > 0 { panel.operations[id] = operation }
}

pub fn (mut panel ProjectPanel) finish_drag_transfer(mut operation Operation, mut cx PanelContext) {
	if operation.stage == 'refresh' {
		for reply in operation.results { if failure := reply.failure { cx.log(failure) } }
		if operation.flag && operation.folded_selections.len > 0 {
			folded := operation.folded_selections.clone()
			active := operation.active_selection
			panel.marked_entries = panel.marked_entries.filter(it !in folded || it == active)
			cx.notify(panel.id)
		}
		return
	}
	mut changes := []Change{}
	mut succeeded := []Entry{}
	mut refresh := []ProjectPath{}
	for index, reply in operation.results {
		if failure := reply.failure {
			if operation.kind == 'drag_copy' {
				cx.log(failure)
			} else {
				names := operation.move_names[operation.request_entries[index].entry_id] or { MoveNames{} }
				panel.notify_error(explain_move_error(failure, reply.already_exists, names), mut cx)
			}
			continue
		}
		if reply.cancelled { continue }
		if entry := reply.created {
			succeeded << entry.clone()
			change := operation.changes[index]
			changes << Change{ kind: change.kind, from: change.from, to: ProjectPath{operation.worktree_id, entry.path} }
			if suffix := operation.folded_suffixes[operation.request_entries[index].entry_id] {
				if current_project := panel.project_snapshot(&cx) {
					if current_tree := current_project.worktree_for_entry(entry.id) {
						refresh << ProjectPath{current_tree.id, join_path(entry.path, suffix)}
					}
				}
			}
		}
	}
	if operation.kind == 'drag_copy' {
		if succeeded.len > 0 {
			panel.selection = SelectedEntry{operation.worktree_id, succeeded.last().id}
			if operation.index == 1 && operation.selection_range != none {
				panel.rename_impl(operation.selection_range, mut cx)
			}
			panel.record_changes(changes, mut cx)
		}
		return
	}
	if operation.folded_suffixes.len > 0 && succeeded.len == 0 { return }
	panel.record_changes(changes, mut cx)
	if operation.folded_suffixes.len == 0 { return }
	operation.stage = 'refresh'
	operation.results.clear()
	operation.waiting.clear()
	project := panel.project_snapshot(&cx) or { return }
	for path in refresh {
		tree := project.worktree_for_id(path.worktree_id) or { continue }
		if tree.local {
			operation.waiting << cx.request(NativeRequest{ kind: .refresh_entry, panel_id: panel.id, project_id: panel.project, worktree_id: path.worktree_id, path: path.path, retained_ids: [panel.project] })
		}
	}
	if operation.waiting.len > 0 {
		panel.operations[operation.id] = operation
	} else {
		panel.finish_drag_transfer(mut operation, mut cx)
	}
}
