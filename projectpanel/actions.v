// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

pub fn (mut panel ProjectPanel) open(mut cx PanelContext) {
	enabled := cx.settings.preview_tabs
	panel.open_internal(enabled, !enabled, none, mut cx)
}

pub fn (mut panel ProjectPanel) open_permanent(mut cx PanelContext) {
	panel.open_internal(false, true, none, mut cx)
}

pub fn (mut panel ProjectPanel) open_split_vertical(mut cx PanelContext) {
	panel.open_internal(false, true, .vertical, mut cx)
}

pub fn (mut panel ProjectPanel) open_split_horizontal(mut cx PanelContext) {
	panel.open_internal(false, true, .horizontal, mut cx)
}

pub fn (mut panel ProjectPanel) open_internal(allow_preview bool, focus_opened_item bool, split_direction ?SplitDirection, mut cx PanelContext) {
	located := panel.selected_entry(&cx) or { return }
	if located.entry.is_file() {
		if split_direction != none {
			panel.split_entry(located.entry.id, allow_preview, split_direction, mut cx)
		} else {
			panel.open_entry(located.entry.id, focus_opened_item, allow_preview, mut cx)
		}
		cx.notify(panel.id)
	} else {
		panel.toggle_expanded(located.entry.id, mut cx)
	}
}

pub fn (mut panel ProjectPanel) open_entry(entry_id u64, focus_opened_item bool, allow_preview bool, mut cx PanelContext) {
	panel.emit_event(Event{ kind: .opened_entry, entry_id: entry_id, focus_opened_item: focus_opened_item, allow_preview: allow_preview }, mut cx)
}

pub fn (mut panel ProjectPanel) split_entry(entry_id u64, allow_preview bool, split_direction ?SplitDirection, mut cx PanelContext) {
	panel.emit_event(Event{ kind: .split_entry, entry_id: entry_id, allow_preview: allow_preview, split_direction: split_direction }, mut cx)
}

pub fn (mut panel ProjectPanel) emit_event(event Event, mut cx PanelContext) {
	cx.emit(NativeEffect{ kind: .emit_event, id: panel.id, event: event })
	if !panel.workspace_alive(&cx) || event.kind !in [.opened_entry, .split_entry] { return }
	project := panel.project_snapshot(&cx) or { return }
	tree := project.worktree_for_entry(event.entry_id) or { return }
	entry := tree.entry_for_id(event.entry_id) or { return }
	kind := if event.kind == .opened_entry {
		NativeRequestKind.open_path
	} else {
		NativeRequestKind.split_path
	}
	operation := panel.start_native(if event.kind == .opened_entry { 'open' } else { 'detached' }, NativeRequest{ kind: kind, worktree_id: tree.id, entry_id: entry.id, path: entry.path, focus: event.focus_opened_item, preview: event.allow_preview, split_direction: event.split_direction, flag: true }, mut cx)
	if event.kind == .opened_entry {
		// Selection happens after scheduling, regardless of whether opening succeeds.
		selection := SelectedEntry{tree.id, entry.id}
		panel.marked_entries = [selection]
		panel.selection = selection
		if !event.focus_opened_item { cx.focus(panel.focus_handle) }
		mut op := panel.operation_snapshot(operation) or { return }
		op.filename = path_display(entry.path, project.path_style)
		op.flag = project.via_ssh
		panel.operations[operation] = op
	}
}

pub struct SelectedFile implements IClone {
pub:
	path     ProjectPath
	filename string
}

pub fn (panel &ProjectPanel) selected_file(cx &PanelContext) ?SelectedFile {
	located := panel.selected_sub_entry(cx) or { return none }
	if located.entry.is_dir() { return none }
	return SelectedFile{ProjectPath{located.worktree.id, located.entry.path}, entry_file_name(&located.entry, located.worktree.root_name)}
}

pub fn (panel &ProjectPanel) selected_file_project_path(cx &PanelContext) ?ProjectPath {
	value := panel.selected_file(cx) or { return none }
	return value.path
}

pub fn (mut panel ProjectPanel) open_markdown_preview(mut cx PanelContext) {
	value := panel.selected_file(&cx) or { return }
	is_markdown := cx.host.markdown_path(value.filename) or {
		cx.log(err.msg())
		return
	}
	if is_markdown && panel.workspace_alive(&cx) {
		panel.start_native('detached', NativeRequest{ kind: .open_markdown_preview, worktree_id: value.path.worktree_id, path: value.path.path }, mut cx)
	}
}

pub fn (mut panel ProjectPanel) open_svg_preview(mut cx PanelContext) {
	value := panel.selected_file(&cx) or { return }
	is_svg := cx.host.svg_path(value.filename) or {
		cx.log(err.msg())
		return
	}
	if is_svg && panel.workspace_alive(&cx) {
		panel.start_native('detached', NativeRequest{ kind: .open_svg_preview, worktree_id: value.path.worktree_id, path: value.path.path }, mut cx)
	}
}

pub fn (mut panel ProjectPanel) open_file_permalink(mut cx PanelContext) {
	path := panel.selected_file_project_path(&cx) or { return }
	panel.start_native('detached', NativeRequest{ kind: .file_permalink, worktree_id: path.worktree_id, path: path.path, flag: false }, mut cx)
}

pub fn (mut panel ProjectPanel) copy_file_permalink(mut cx PanelContext) {
	path := panel.selected_file_project_path(&cx) or { return }
	panel.start_native('detached', NativeRequest{ kind: .file_permalink, worktree_id: path.worktree_id, path: path.path, flag: true }, mut cx)
}

pub fn (panel &ProjectPanel) reveal_in_file_manager_path(cx &PanelContext) ?string {
	if located := panel.selected_sub_entry(cx) {
		return located.worktree.absolutize(located.entry.path)
	}
	root := panel.last_root_id() or { return none }
	project := panel.project_snapshot(cx) or { return none }
	tree := project.worktree_for_entry(root) or { return none }
	entry := tree.entry_for_id(root) or { return none }
	return tree.absolutize(entry.path)
}

pub fn (mut panel ProjectPanel) reveal_in_finder(mut cx PanelContext) {
	if path := panel.reveal_in_file_manager_path(&cx) {
		cx.emit(NativeEffect{ kind: .reveal_path, id: panel.project, message: path })
	}
}

pub fn (mut panel ProjectPanel) remove_from_project(mut cx PanelContext) {
	for entry in panel.effective_entries() {
		panel.start_native('detached', NativeRequest{ kind: .remove_worktree, worktree_id: entry.worktree_id }, mut cx)
	}
}

pub fn (panel &ProjectPanel) file_abs_paths_to_diff(cx &PanelContext) ?MoveNames {
	project := panel.project_snapshot(cx) or { return none }
	mut paths := []string{}
	for selection in panel.marked_entries {
		tree := project.worktree_for_id(selection.worktree_id) or { continue }
		entry := tree.entry_for_id(selection.entry_id) or { continue }
		if entry.is_file() { paths << tree.absolutize(entry.path) }
	}
	if paths.len < 2 { return none }
	return MoveNames{paths[paths.len - 2], paths.last()}
}

pub fn (mut panel ProjectPanel) compare_marked_files(mut cx PanelContext) {
	paths := panel.file_abs_paths_to_diff(&cx) or { return }
	if panel.workspace_alive(&cx) {
		panel.start_native('detached', NativeRequest{ kind: .compare_files, path: paths.from, to_path: paths.to }, mut cx)
	}
}

pub fn (mut panel ProjectPanel) open_system(mut cx PanelContext) {
	if located := panel.selected_entry(&cx) {
		cx.emit(NativeEffect{ kind: .open_system, message: located.worktree.absolutize(located.entry.path) })
	}
}

pub fn (mut panel ProjectPanel) open_in_terminal(mut cx PanelContext) {
	located := panel.selected_sub_entry(&cx) or { return }
	abs_path := located.entry.canonical_path or { located.worktree.absolutize(located.entry.path) }
	directory := if located.entry.is_dir() { ?string(abs_path) } else { parent_path(abs_path) }
	if path := directory {
		cx.emit(NativeEffect{ kind: .open_terminal, message: path, flag: false })
	}
}

pub fn (mut panel ProjectPanel) new_search_in_directory(mut cx PanelContext) {
	located := panel.selected_sub_entry(&cx) or { return }
	project := panel.project_snapshot(&cx) or { return }
	mut path := located.entry.path
	if !located.entry.is_dir() {
		path = parent_path(path) or {
			cx.emit(NativeEffect{ kind: .search_directory })
			return
		}
	}
	if project.visible_worktrees().len > 1 { path = join_path(located.worktree.root_name, path) }
	cx.emit(NativeEffect{ kind: .search_directory, message: path_display(path, project.path_style) })
}

pub fn (mut panel ProjectPanel) copy_path(mut cx PanelContext) {
	panel.write_entries_to_system_clipboard(panel.effective_entries(), mut cx)
}

pub fn (mut panel ProjectPanel) copy_relative_path(mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	mut paths := []string{}
	for selection in panel.effective_entries() {
		path := project.path_for_entry(selection.entry_id) or { continue }
		paths << path_display(path.path, project.path_style)
	}
	if paths.len > 0 {
		cx.clipboard_text = paths.join('\n')
		cx.emit(NativeEffect{ kind: .clipboard_write, message: cx.clipboard_text.clone() })
	}
}

pub fn (panel &ProjectPanel) write_entries_to_system_clipboard(entries []SelectedEntry, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	mut paths := []string{}
	for selection in entries {
		tree := project.worktree_for_id(selection.worktree_id) or { continue }
		entry := tree.entry_for_id(selection.entry_id) or { continue }
		paths << tree.absolutize(entry.path)
	}
	if paths.len > 0 {
		cx.clipboard_text = paths.join('\n')
		cx.emit(NativeEffect{ kind: .clipboard_write, message: cx.clipboard_text.clone() })
	}
}

pub fn (panel &ProjectPanel) external_paths_from_system_clipboard(cx &PanelContext) ?[]string {
	for paths in cx.clipboard_external_paths { if paths.len > 0 { return paths.clone() } }
	return none
}

pub fn (panel &ProjectPanel) has_pasteable_content(cx &PanelContext) bool {
	if clipboard := panel.clipboard_snapshot() {
		if clipboard.selections.len > 0 { return true }
	}
	return panel.external_paths_from_system_clipboard(cx) != none
}

pub fn (mut panel ProjectPanel) cut(mut cx PanelContext) {
	entries := panel.disjoint_effective_entries_excluding_roots(&cx)
	if entries.len == 0 { return }
	panel.write_entries_to_system_clipboard(entries, mut cx)
	panel.clipboard = ClipboardEntry{ cut: true, selections: entries }
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) copy(mut cx PanelContext) {
	entries := panel.disjoint_effective_entries_excluding_roots(&cx)
	if entries.len == 0 { return }
	panel.write_entries_to_system_clipboard(entries, mut cx)
	panel.clipboard = ClipboardEntry{ selections: entries }
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) paste(mut cx PanelContext) {
	if paths := panel.external_paths_from_system_clipboard(&cx) {
		mut target := panel.last_root_id()
		if selection := panel.selection_snapshot() { target = selection.entry_id }
		if id := target { panel.drop_external_files(paths, id, mut cx) }
		return
	}
	panel.paste_from_internal_clipboard(mut cx)
}

pub fn (mut panel ProjectPanel) paste_from_internal_clipboard(mut cx PanelContext) {
	clipboard := panel.clipboard_snapshot() or { return }
	if clipboard.selections.len == 0 { return }
	operation := if clipboard.cut {
		EntryTransferOperation.move
	} else {
		EntryTransferOperation.copy
	}
	if panel.transfer_entries(clipboard.selections, operation, mut cx) && clipboard.cut {
		panel.clipboard = clipboard.into_copy_entry()
	}
}

pub fn (mut panel ProjectPanel) duplicate(mut cx PanelContext) {
	entries := panel.disjoint_effective_entries_excluding_roots(&cx)
	if entries.len > 0 { panel.transfer_entries(entries, .copy, mut cx) }
}

pub fn (mut panel ProjectPanel) undo(mut cx PanelContext) {
	panel.start_native('detached', NativeRequest{ kind: .undo, entry_id: panel.undo_manager }, mut cx)
}

pub fn (mut panel ProjectPanel) redo(mut cx PanelContext) {
	panel.start_native('detached', NativeRequest{ kind: .redo, entry_id: panel.undo_manager }, mut cx)
}

pub fn (mut panel ProjectPanel) move_worktree_root(entry_to_move u64, destination u64, mut cx PanelContext) {
	project := panel.project_snapshot(&cx) or { return }
	source := project.worktree_for_entry(entry_to_move) or { return }
	target := project.worktree_for_entry(destination) or { return }
	panel.start_native('detached', NativeRequest{ kind: .move_worktree, worktree_id: source.id, entry_id: target.id }, mut cx)
}

pub fn (mut panel ProjectPanel) move_worktree_entry(entry_to_move u64, destination_entry u64, destination_is_file bool, mut cx PanelContext) ?u64 {
	if entry_to_move == destination_entry { return none }
	project := panel.project_snapshot(&cx) or { return none }
	source := project.path_for_entry(entry_to_move) or { return none }
	destination := project.path_for_entry(destination_entry) or { return none }
	directory := if destination_is_file {
		parent_path(destination.path) or { '' }
	} else {
		destination.path
	}
	name := filename(source.path)
	if name == '' { return none }
	path := join_path(directory, name)
	mut task := ?u64(none)
	if path != source.path {
		id := panel.start_native('move', NativeRequest{ kind: .rename_entry, worktree_id: destination.worktree_id, entry_id: entry_to_move, path: source.path, to_path: path.clone() }, mut cx)
		mut op := panel.operation_snapshot(id) or { return none }
		op.old_path = source
		op.new_path = ProjectPath{destination.worktree_id, path}
		panel.operations[id] = op
		task = id
	}
	panel.expand_entry(destination.worktree_id, destination_entry, mut cx)
	return task
}

pub fn (mut panel ProjectPanel) select_path_for_test(project_path ProjectPath, cx &PanelContext) {
	project := panel.project_snapshot(cx) or { return }
	tree := project.worktree_for_id(project_path.worktree_id) or { return }
	entry := tree.entry_for_path(project_path.path) or { return }
	panel.selection = SelectedEntry{project_path.worktree_id, entry.id}
}
