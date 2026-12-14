// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

// These are the closures attached by the source render functions. Captured
// entries are independent owned values; dispatch does not look up a replacement
// row at the same list index after the list has changed.
pub fn (mut panel OutlinePanel) dispatch_ui_callback(callback UiCallback, event UiEvent, mut window Window, mut cx OutlineContext) {
	match callback.kind {
		.row_click {
			if event.right_click || event.first_focus { return }
			entry := callback.entry or { return }
			panel.select_entry(entry.clone(), true, mut window, mut cx)
			panel.scroll_editor_to_entry(&entry, true, event.click_count > 1, mut window, mut cx)
		}
		.toggle_expanded {
			if event.right_click || event.first_focus { return }
			entry := callback.entry or { return }
			cx.emit(HostEffect{ kind: 'stop_propagation', panel_id: panel.id })
			panel.toggle_expanded(&entry, mut window, mut cx)
		}
		.entry_context_menu {
			entry := callback.entry or { return }
			// Prevent the panel-wide context menu from replacing this row's menu.
			cx.emit(HostEffect{ kind: 'stop_propagation', panel_id: panel.id })
			panel.deploy_context_menu(event.position, entry, mut window, mut cx)
		}
		.root_context_menu {
			if entry := panel.selected_entry() {
				panel.deploy_context_menu(event.position, entry, mut window, mut cx)
			} else if panel.fs_entries.len > 0 {
				entry := (&panel).fs_entries[0].clone()
				panel.deploy_context_menu(event.position, PanelEntry{ kind: .fs, fs: entry }, mut window, mut cx)
			}
		}
		.clear_filter {
			cx.emit(HostEffect{ kind: 'editor.set_text', panel_id: panel.id, editor_id: panel.filter_editor, window_id: window.id, text: '' })
			if original := cx.editor(panel.filter_editor) {
				mut filter := original.clone()
				filter.buffer.text = ''
				cx.editors[panel.filter_editor] = filter
			}
			cx.emit(HostEffect{ kind: 'notify', panel_id: panel.id })
		}
		.toggle_symbols { panel.toggle_symbols(mut window, mut cx) }
		.toggle_active_editor_pin { panel.toggle_active_editor_pin(mut window, mut cx) }
	}
}

// Returns false for an unregistered action so the native event dispatcher can
// continue normal action propagation. The node's ordered `actions` list decides
// whether the local/SSH-only registrations are installed for this render.
pub fn (mut panel OutlinePanel) dispatch_ui_action(action string, mut window Window, mut cx OutlineContext) bool {
	match action {
		'OpenSelectedEntry' { panel.open_selected_entry(mut window, mut cx) }
		'Cancel' { panel.cancel(mut window, mut cx) }
		'ScrollUp' { panel.scroll_up(mut window, mut cx) }
		'ScrollDown' { panel.scroll_down(mut window, mut cx) }
		'SelectNext' { panel.select_next(mut window, mut cx) }
		'ScrollCursorCenter' { panel.scroll_cursor_center(mut window, mut cx) }
		'ScrollCursorTop' { panel.scroll_cursor_top(mut window, mut cx) }
		'ScrollCursorBottom' { panel.scroll_cursor_bottom(mut window, mut cx) }
		'SelectPrevious' { panel.select_previous(mut window, mut cx) }
		'SelectFirst' { panel.select_first(mut window, mut cx) }
		'SelectLast' { panel.select_last(mut window, mut cx) }
		'SelectParent' { panel.select_parent(mut window, mut cx) }
		'ExpandSelectedEntry' { panel.expand_selected_entry(mut window, mut cx) }
		'CollapseSelectedEntry' { panel.collapse_selected_entry(mut window, mut cx) }
		'ExpandAllEntries' { panel.expand_all_entries(mut window, mut cx) }
		'CollapseAllEntries' { panel.collapse_all_entries(mut window, mut cx) }
		'CopyPath' { panel.copy_path(mut window, mut cx) }
		'CopyRelativePath' { panel.copy_relative_path(mut window, mut cx) }
		'ToggleActiveEditorPin' { panel.toggle_active_editor_pin(mut window, mut cx) }
		'ToggleSymbols' { panel.toggle_symbols(mut window, mut cx) }
		'UnfoldDirectory' { panel.unfold_directory(mut window, mut cx) }
		'FoldDirectory' { panel.fold_directory(mut window, mut cx) }
		'OpenExcerpts' { panel.open_excerpts(mut window, mut cx) }
		'OpenExcerptsSplit' { panel.open_excerpts_split(mut window, mut cx) }
		'RevealInFileManager' { panel.reveal_in_finder(mut window, mut cx) }
		'OpenInTerminal' { panel.open_in_terminal(mut window, mut cx) }
		else { return false }
	}
	return true
}
