// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2

pub fn (mut panel OutlinePanel) deploy_context_menu(position UiPoint, entry PanelEntry, mut window Window, mut cx OutlineContext) {
	panel.select_entry(entry.clone(), true, mut window, mut cx)
	mut is_root := false
	match entry.kind {
		.fs {
			is_root = match entry.fs.kind {
				.file { entry.fs.file.entry.path.len == 0 }
				.directory { entry.fs.directory.entry.path.len == 0 }
				.external_file { false }
			}
		}
		.folded_dirs {
			is_root = entry.folded.entries.len > 0 && entry.folded.entries[0].path.len == 0
		}
		else { return }
	}
	foldable := cx.settings.auto_fold_dirs && !is_root && panel.is_foldable(&entry)
	unfoldable := cx.settings.auto_fold_dirs && !is_root && panel.is_unfoldable(&entry)
	mut items := [
		MenuAction{ label: cx.file_manager_label.clone(), native_label: 'ui.reveal_in_file_manager_label(false)', action: 'RevealInFileManager' },
		MenuAction{ label: 'Open in Terminal', action: 'OpenInTerminal' },
	]
	if unfoldable { items << MenuAction{ label: 'Unfold Directory', action: 'UnfoldDirectory' } }
	if foldable { items << MenuAction{ label: 'Fold Directory', action: 'FoldDirectory' } }
	items << MenuAction{ separator: true }
	items << MenuAction{ label: 'Copy Path', action: 'CopyPath' }
	items << MenuAction{ label: 'Copy Relative Path', action: 'CopyRelativePath' }
	panel.drop_context_menu(mut cx)
	menu_id := cx.allocate_id()
	menu_focus := cx.allocate_id()
	subscription := cx.allocate_id()
	cx.emit(HostEffect{
		kind:      'context_menu.create'
		id:        menu_id
		window_id: window.id
		ids:       [
			panel.focus_handle,
			menu_focus,
		]
		payload:   json2.encode(items.clone())
	})
	cx.focus(menu_focus, mut window)
	cx.emit(HostEffect{ kind: 'context_menu.subscribe_dismiss', id: subscription, ids: [menu_id] })
	panel.context_menu = ContextMenuState{ menu_id: menu_id, focus_handle: menu_focus, subscription: subscription, position: position, items: items }
	cx.notify()
}

pub fn (mut panel OutlinePanel) on_context_menu_dismiss(menu_id u64, mut cx OutlineContext) {
	menu := panel.context_menu_snapshot() or { return }
	if menu.menu_id != menu_id { return }
	panel.drop_context_menu(mut cx)
	cx.notify()
}

fn (mut panel OutlinePanel) drop_context_menu(mut cx OutlineContext) {
	menu := panel.context_menu_snapshot() or { return }
	panel.context_menu = none
	cx.emit(HostEffect{ kind: 'subscription.cancel', id: menu.subscription })
	cx.emit(HostEffect{ kind: 'context_menu.release', id: menu.menu_id })
}

pub fn (mut panel OutlinePanel) copy_path(mut _window Window, mut cx OutlineContext) {
	selected := panel.selected_entry() or { return }
	path := panel.abs_path(&selected, &cx) or { return }
	cx.emit(HostEffect{ kind: 'clipboard.write_string', text: path })
}

pub fn (mut panel OutlinePanel) copy_relative_path(mut _window Window, mut cx OutlineContext) {
	selected := panel.selected_entry() or { return }
	path := match selected.kind {
		.fs { panel.relative_path(&selected.fs, &cx) or { return } }
		.folded_dirs {
			if selected.folded.entries.len == 0 { return }
			selected.folded.entries.last().path.clone()
		}
		else { return }
	}
	text := if cx.project.path_style == .windows { path.replace('/', '\\') } else { path.clone() }
	cx.emit(HostEffect{ kind: 'clipboard.write_string', text: text })
}

pub fn (mut panel OutlinePanel) reveal_in_finder(mut _window Window, mut cx OutlineContext) {
	selected := panel.selected_entry() or { return }
	path := panel.abs_path(&selected, &cx) or { return }
	cx.emit(HostEffect{ kind: 'project.reveal_path', project_id: panel.project_id, path: path })
}

struct OpenTerminalInput implements IClone {
	working_directory string
	local             bool
}

pub fn (mut panel OutlinePanel) open_in_terminal(mut window Window, mut cx OutlineContext) {
	selected := panel.selected_entry() or { return }
	abs := panel.abs_path(&selected, &cx) or { return }
	path := if selected.kind == .fs && selected.fs.kind in [.file, .external_file] {
		cx.native_path_style.parent(abs) or { return }
	} else {
		abs.clone()
	}
	cx.emit(HostEffect{ kind: 'window.dispatch_action', window_id: window.id, message: 'workspace::OpenTerminal', payload: json2.encode(OpenTerminalInput{ working_directory: path, local: false }) })
}

pub fn (mut panel OutlinePanel) reveal_entry_for_selection(editor_id u64, mut window Window, mut cx OutlineContext) {
	if !panel.active || !cx.settings.auto_reveal_entries || window.contains_focus(panel.focus_handle) {
		return
	}
	panel.cancel_root_task(panel.reveal_selection_task, mut cx)
	panel.reveal_selection_task = panel.start_root_timer('reveal_selection', editor_id, u64(update_debounce), mut cx)
}

fn (mut panel OutlinePanel) finish_reveal_selection(editor_id u64, mut window Window, mut cx OutlineContext) {
	entry := panel.location_for_editor_selection(editor_id, mut window, mut cx) or {
		panel.selection = SelectedEntry{}
		cx.notify()
		return
	}
	mut buffer_id := ?u64(none)
	match entry.kind {
		.fs { buffer_id = entry.fs.buffer_id() }
		.outline { buffer_id = entry.outline.buffer_id() }
		.search {
			if editor := cx.editor(editor_id) {
				if anchor := editor.buffer.anchor_to_buffer_anchor(entry.search.match_range.start) {
					buffer_id = anchor.buffer_id
				}
			}
		}
		.folded_dirs {}
	}
	id := buffer_id or { return }
	count := panel.collapsed_entries.len
	if entry.kind == .outline {
		range := entry.outline.range()
		if snapshot := panel.buffer_snapshot_for_id(id, &cx) {
			for key in panel.collapsed_entries.keys() {
				collapsed := (&panel).collapsed_entries[key] or { continue }
				if collapsed.kind != .excerpt || collapsed.excerpt.context.start.buffer_id != id {
					continue
				}
				contains_start := collapsed.excerpt.contains(range.start, &snapshot) or { false }
				contains_end := collapsed.excerpt.contains(range.end, &snapshot) or { false }
				if contains_start || contains_end { panel.collapsed_entries.delete(key) }
			}
		}
	}
	mut file := ?FsEntryFile(none)
	for fs_entry in panel.fs_entries {
		if fs_entry.kind == .file && fs_entry.file.buffer_id == id {
			file = fs_entry.file.clone()
			break
		}
	}
	contents := entry.kind in [.outline, .search]
	if contents { panel.remove_collapsed(CollapsedEntry{ kind: .external_file, buffer_id: id }) }
	if source_file := file {
		if contents {
			panel.remove_collapsed(CollapsedEntry{ kind: .file, worktree_id: source_file.worktree_id, buffer_id: id })
		}
		for ancestor in contents_ancestor_directories(source_file.entry.path) {
			panel.remove_collapsed(CollapsedEntry{ kind: .dir, worktree_id: source_file.worktree_id, path: ancestor })
		}
	}
	panel.select_entry(entry, false, mut window, mut cx)
	if panel.collapsed_entries.len != count {
		panel.update_cached_entries(none, mut window, mut cx)
	}
}
