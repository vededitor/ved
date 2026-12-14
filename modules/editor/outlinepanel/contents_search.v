// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

pub fn (mut panel OutlinePanel) update_non_fs_items(mut window Window, mut cx OutlineContext) {
	if !panel.active { return }
	if panel.cached_entries_update_pending == ?CachedEntriesUpdate(.contents) {
		panel.cached_entries_update_pending = .entries
	}
	if panel.update_search_matches(mut window, mut cx) { panel.selection.invalidate() }
	panel.fetch_outdated_outlines(none, mut window, mut cx)
}

pub fn (mut panel OutlinePanel) update_search_matches(mut window Window, mut cx OutlineContext) bool {
	if !panel.active { return false }
	mut buffer_matches := []AnchorRange{}
	mut buffer_query := ''
	if editor_id := panel.active_editor() {
		if editor := cx.editor(editor_id) {
			buffer_matches = editor.buffer_search_matches.clone()
			if editor.buffer_search_bar_id != none && panel.active_item() != none && cx.workspace.alive {
				buffer_query = editor.buffer_search_query.clone()
			}
		}
	}
	mut project_matches := []AnchorRange{}
	mut project_query := ''
	if buffer_matches.len == 0 {
		if item_id := panel.active_item() {
			if item := cx.item(item_id) {
				if item.project_search {
					project_matches = item.search_matches.clone()
					project_query = item.search_query.clone()
				}
			}
		}
	}
	if buffer_matches.len == 0 && project_matches.len == 0 {
		if panel.mode.kind == .search {
			panel.cancel_search_state(mut cx)
			panel.mode = ItemsDisplayMode{}
			return true
		}
		return false
	}
	kind := if buffer_matches.len == 0 { SearchKind.project } else { SearchKind.buffer }
	matches := if kind == .project { project_matches.clone() } else { buffer_matches.clone() }
	query := if kind == .project { project_query.clone() } else { buffer_query.clone() }
	mut changed := panel.mode.kind != .search
	if !changed {
		changed = panel.mode.search.query != query || panel.mode.search.kind != kind || panel.mode.search.matches.len != matches.len
		if !changed {
			for index, existing in panel.mode.search.matches {
				if existing.range != matches[index] {
					changed = true
					break
				}
			}
		}
	}
	if !changed { return false }
	mut previous := map[string]u64{}
	if panel.mode.kind == .search && panel.mode.search.kind == kind {
		for existing in panel.mode.search.matches {
			previous[existing.range.key()] = existing.render_data_id
		}
	}
	panel.cancel_search_state(mut cx)
	panel.mode = ItemsDisplayMode{ kind: .search, search: SearchState.new(kind, query, previous, matches, cx.syntax_theme.clone(), mut window, mut cx) }
	return true
}

fn (mut panel OutlinePanel) cancel_search_state(mut cx OutlineContext) {
	if panel.mode.kind != .search { return }
	if waiting := panel.mode.search.highlight_waiting {
		cx.emit(HostEffect{ kind: 'task.cancel', id: waiting, panel_id: panel.id })
	}
	panel.mode.search.closed = true
	panel.mode.search.highlight_queue.clear()
	panel.mode.search.highlight_waiting = none
}
