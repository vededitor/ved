// vtest vflags: -ownership
module tabulardatapreview

import sync.arc

fn lookup(id u64) !EditorInfo {
	return EditorInfo{
		tabular_format: id == 1
		singleton:      true
		local_file:     true
		file_name:      if id == 1 {
			'data.csv'.to_owned()
		} else {
			none
		}
	}
}

fn subscribe(id u64, table bool) !Subscription {
	return new_subscription(id + if table { u64(10) } else { u64(0) }, noop_cancel)
}

fn make_table() !arc.Arc[TableToken] { return arc.new(TableToken{22, 33}) }

fn parse(id u64, debounce bool) !ParseTask {
	return new_parse_task(id + if debounce { u64(100) } else { u64(0) }, noop_cancel)
}

fn host() Host {
	return Host{ lookup: lookup, subscribe: subscribe, create_table: make_table, parse: parse }
}

fn test_preview_creation_reuse_focus_and_label() {
	editor := arc.new(EditorToken{1})
	api := host()
	mut pane := Pane{ id: 1 }
	open_preview_in_pane(editor.clone(), mut pane, &api)!
	assert pane.previews.len == 1 && pane.active_index == 0 && pane.focused && pane.notifications == 1
	assert pane.previews[0].focus_handle() == 33
	assert pane.previews[0].tab_content_text(&api) == 'Preview data.csv'
	assert pane.previews[0].tab_icon() == 'Table'
	assert pane.previews[0].render().kind == .table
	open_preview_in_pane(editor.clone(), mut pane, &api)!
	assert pane.previews.len == 1 && pane.notifications == 2
	assert editor.strong_count() == 2
}

fn test_side_preview_preserves_editor_focus() {
	editor := arc.new(EditorToken{1})
	api := host()
	mut workspace := Workspace{ panes: [Pane{ id: 1 }, Pane{ id: 2 }], active_pane: 0, adjacent_pane: 1, active_editor: editor.clone() }
	register(mut workspace)
	assert workspace.actions_registered
	open_preview_to_the_side_of_pane(mut workspace, editor.clone(), &api)!
	assert workspace.panes[0].previews.len == 0 && workspace.panes[1].previews.len == 1
	assert !workspace.panes[1].focused && workspace.editor_focused && workspace.notifications == 1
	resolved := resolve_active_item_as_tabular_data_editor(&workspace, &api)!
	assert resolved.editor?.get().id == 1
}

fn test_parse_event_replacement_cancellation_and_error_render() {
	editor := arc.new(EditorToken{1})
	api := host()
	mut preview := new_preview(&editor, &api)!
	first := preview.parsing_task?.cancellation_counter()
	preview.on_editor_event(.other, &api)!
	assert first.load() == 0
	preview.on_editor_event(.dirty_changed, &api)!
	assert first.load() == 1
	next := preview.parsing_task?.cancellation_counter()
	assert preview.parsing_task?.id == 101
	preview.parse_finished('bad CSV'.to_owned(), 123)
	assert next.load() == 1 && !preview.is_parsing
	render := preview.render()
	assert render.kind == .error && render.centered && render.padding == 4 && render.message == 'bad CSV'
	preview.parse_finished(none, 124)
	assert preview.render().kind == .table
}

fn scoped_resources(editor &arc.Arc[EditorToken]) !(arc.Atomic[int], arc.Atomic[int], arc.Atomic[int]) {
	api := host()
	preview := new_preview(editor, &api)!
	pending := preview.pending_cancellations() or { return error('missing parse task') }
	return preview.active_editor_state.subscription.cancellation_counter(), preview.table_subscription.cancellation_counter(), pending
}

fn test_scope_cleanup_releases_resources_and_editor_owner() {
	editor := arc.new(EditorToken{1})
	first, second, task := scoped_resources(&editor)!
	assert first.load() == 1 && second.load() == 1 && task.load() == 1
	assert editor.strong_count() == 1
}

fn test_non_tabular_missing_file_and_missing_host() {
	editor := arc.new(EditorToken{2})
	api := host()
	workspace := Workspace{ active_editor: editor.clone() }
	assert resolve_active_item_as_tabular_data_editor(&workspace, &api)!.editor == none
	preview := new_preview(&editor, &api)!
	assert preview.tab_content_text(&api) == 'Tabular Data Preview'
	unavailable := Host{}
	new_preview(&editor, &unavailable) or {
		assert err.msg().contains('not connected')
		return
	}
	assert false
}

fn retained_editor() !EditorView {
	editor := arc.new(EditorToken{19})
	api := host()
	preview := new_preview(&editor, &api)!
	return preview.editor_state()
}

fn test_editor_view_remains_owned_after_pane_drops() {
	view := retained_editor()!
	assert view.editor.get().id == 19
	assert view.editor.strong_count() == 1
}

fn test_action_dispatch_resolves_tabular_editor_and_target_pane() {
	api := host()
	editor := arc.new(EditorToken{1})
	mut workspace := Workspace{ panes: [Pane{ id: 1 }, Pane{ id: 2 }], active_pane: 0, adjacent_pane: 1, active_editor: editor.clone(), editor_focused: true }
	assert !dispatch(.open_preview, mut workspace, &api)!
	register(mut workspace)
	assert dispatch(.open_preview, mut workspace, &api)!
	assert workspace.panes[0].previews.len == 1 && workspace.panes[1].previews.len == 0
	assert workspace.panes[0].focused && !workspace.editor_focused
	assert dispatch(.open_preview_to_the_side, mut workspace, &api)!
	assert workspace.panes[1].previews.len == 1 && !workspace.panes[1].focused && workspace.editor_focused
	assert workspace.notifications == 2
	assert !dispatch(.clear_selection, mut workspace, &api)!
}

fn test_action_dispatch_skips_non_tabular_and_missing_active_items() {
	api := host()
	mut workspace := Workspace{ panes: [Pane{ id: 1 }], actions_registered: true }
	assert !dispatch(.open_preview, mut workspace, &api)!
	workspace.active_editor = arc.new(EditorToken{2})
	assert !dispatch(.open_preview, mut workspace, &api)!
	assert workspace.panes[0].previews.len == 0 && workspace.notifications == 0
}
