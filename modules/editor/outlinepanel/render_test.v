module outlinepanel

import json2

fn render_fixture() (OutlinePanel, OutlineContext, Window) {
	start := Anchor{ id: 1, buffer_id: 7, excerpt_id: 70 }
	end := Anchor{ id: 2, buffer_id: 7, excerpt_id: 70 }
	buffer := BufferSnapshot{
		id:               7
		snapshot_id:      30
		text:             'é.v'
		file:             BufferFile{ worktree_id: 1, path: 'src/é.v', full_path: '/work/src/é.v', name: 'é.v' }
		anchor_positions: {
			start.key(): AnchorPosition{ offset: 0, point: TextPoint{}, order: 0 }
			end.key():   AnchorPosition{ offset: 4, point: TextPoint{ row: 10 }, order: 4 }
		}
	}
	cx := OutlineContext{
		panel_id:  9
		settings:  OutlinePanelSettings{ indent_size: 12, folder_indicator: .chevron }
		worktrees: {
			u64(1): WorktreeSnapshot{ id: 1, abs_path: '/work', root_name: 'work' }
		}
		editors:   {
			u64(1): EditorSnapshot{
				id:     1
				buffer: MultiBufferSnapshot{
					id:          1
					snapshot_id: 40
					singleton:   true
					buffers:     {
						u64(7): buffer
					}
				}
			}
			u64(2): EditorSnapshot{ id: 2, focus_handle: 22, buffer: MultiBufferSnapshot{} }
		}
	}
	panel := OutlinePanel{ id: 9, focus_handle: 99, filter_editor: 2, active_item_state: ActiveItem{ item_id: 1, editor_id: 1 }, scroll_handle: ScrollHandle{ id: 8 } }
	return panel, cx, Window{ id: 1, focus_handle: 99 }
}

fn render_find_kind(node &UiNode, kind UiNodeKind) ?UiNode {
	if node.kind == kind { return node.clone() }
	for child in node.children {
		if found := render_find_kind(&child, kind) { return found }
	}
	return none
}

fn render_find_id(node &UiNode, id string) ?UiNode {
	if node.id == id { return node.clone() }
	for child in node.children {
		if found := render_find_id(&child, id.clone()) { return found }
	}
	return none
}

fn render_has_text(node &UiNode, text string) bool {
	if node.text == text { return true }
	for child in node.children { if render_has_text(&child, text.clone()) { return true } }
	return false
}

fn render_has_style(node &UiNode, key string, value string) bool {
	if node.styles[key] == value { return true }
	for child in node.children {
		if render_has_style(&child, key.clone(), value.clone()) { return true }
	}
	return false
}

fn test_native_icon_completions_distinguish_pending_missing_and_cached_paths() {
	panel, mut cx, _ := render_fixture()
	entry := PanelEntry{ kind: .fs, fs: FsEntry{ kind: .external_file, external_file: FsEntryExternalFile{ buffer_id: 7 } } }
	first := panel.chevron_toggle(entry.clone(), false, entry_color(false), mut cx)
	assert !first.ready && cx.requests.len == 1
	assert !panel.chevron_toggle(entry.clone(), false, entry_color(false), mut cx).ready
	assert cx.requests.len == 1
	cx.complete(cx.requests[0].id, HostReply{ payload: json2.encode(UiIconResult{}) })
	missing := panel.chevron_toggle(entry.clone(), false, entry_color(false), mut cx)
	assert missing.ready && missing.children[0].styles['invisible'] == 'true'
	assert panel.chevron_toggle(entry.clone(), false, entry_color(false), mut cx).ready
	assert cx.ui.icon_results.len == 1 && cx.requests.len == 1
	assert !panel.chevron_toggle(entry.clone(), true, entry_color(false), mut cx).ready
	assert cx.requests.len == 2
	cx.complete(cx.requests[1].id, HostReply{ payload: json2.encode(UiIconResult{ path: 'native/open.svg' }) })
	for _ in 0 .. 2 {
		opened := panel.chevron_toggle(entry.clone(), true, entry_color(true), mut cx)
		assert opened.ready && opened.children[0].data['path'] == 'native/open.svg'
	}
	assert cx.ui.icon_results.len == 2 && cx.requests.len == 2
	mut observed := panel.clone()
	observed.on_file_icons_changed(mut cx)
	assert cx.ui.theme_generation == 1 && cx.ui.icon_results.len == 0
	assert !observed.chevron_toggle(entry.clone(), true, entry_color(false), mut cx).ready
	assert cx.requests.len == 3
	pending_id := cx.requests[2].id
	observed.on_file_icons_changed(mut cx)
	assert cx.ui.theme_generation == 2 && cx.ui.icon_requests.len == 0
	mut cancelled := false
	for effect in (&cx).effects {
		if effect.kind == 'task.cancel' && effect.id == pending_id { cancelled = true }
	}
	assert cancelled
}

fn test_folder_icon_columns_follow_settings_and_preserve_absent_slots() {
	panel, mut cx, _ := render_fixture()
	entry := PanelEntry{ kind: .fs, fs: FsEntry{ kind: .directory, directory: FsEntryDirectory{ worktree_id: 1, entry: FsEntryPath{ path: 'src' } } } }
	cx.settings.folder_indicator = .both
	cx.ui.set_icon_result(UiIconQuery{ kind: .folder_indicators, path: 'src', expanded: true, folder_indicator: 'both' }, UiIconResult{ icon: 'folder.svg' })
	both := panel.folder_expand_collapse_icon(entry.clone(), true, 'src', entry_color(false), mut cx)
	assert both.ready && both.children.len == 2
	assert both.children[0].styles['invisible'] == 'true' && both.children[1].data['path'] == 'folder.svg'
	cx.settings.folder_indicator = .icon
	cx.ui.set_icon_result(UiIconQuery{ kind: .folder_indicators, path: 'src', expanded: true, folder_indicator: 'icon' }, UiIconResult{ icon: 'folder.svg' })
	icon := panel.folder_expand_collapse_icon(entry, true, 'src', entry_color(false), mut cx)
	assert icon.children.len == 1 && icon.children[0].data['path'] == 'folder.svg'
	assert cx.requests.len == 0
}

fn test_rows_retain_source_identity_deleted_style_and_captured_click_targets() {
	mut panel, mut cx, mut window := render_fixture()
	file := FsEntry{ kind: .file, file: FsEntryFile{ worktree_id: 1, buffer_id: 7, entry: FsEntryPath{ path: 'src/é.v' }, is_deleted: true } }
	entry := PanelEntry{ kind: .fs, fs: file.clone() }
	panel.selection = SelectedEntry{ kind: .valid, entry: entry.clone() }
	row := panel.render_entry(&file, 3, none, mut window, mut cx)
	assert row.ready && render_has_text(&row, 'é.v')
	assert render_has_style(&row, 'line_through', 'true')
	assert row.styles['border_color'] == 'theme.panel_focused_border'
	assert (row.native_id or { panic('missing identity') }).number == 7
	callback := row.callbacks[0].clone()
	panel.selection = SelectedEntry{}
	panel.cached_entries = [CachedEntry{ entry: PanelEntry{ kind: .fs, fs: FsEntry{ kind: .external_file, external_file: FsEntryExternalFile{ buffer_id: 99 } } } }]
	before := cx.effects.len
	panel.dispatch_ui_callback(callback.clone(), UiEvent{ right_click: true }, mut window, mut cx)
	panel.dispatch_ui_callback(callback.clone(), UiEvent{ first_focus: true }, mut window, mut cx)
	assert panel.selected_entry() == none && cx.effects.len == before
	panel.dispatch_ui_callback(callback, UiEvent{}, mut window, mut cx)
	assert (panel.selected_entry() or { panic('missing selection') }).equals(&entry)
	assert panel.cached_entries[0].entry.fs.external_file.buffer_id == 99
	assert panel.render_entry(&file, 3, none, mut window, mut cx).ready
	assert row.callbacks[0].entry != none
}

fn test_search_rows_keep_cached_metadata_and_choose_fuzzy_ranges_when_present() {
	mut panel, mut cx, mut window := render_fixture()
	range := AnchorRange{ start: Anchor{ id: 1, buffer_id: 7 }, end: Anchor{ id: 2, buffer_id: 7 } }
	cx.search_cache.data_by_id[10] = SearchData{ context_range: range, context_text: 'hello', truncated_left: true, truncated_right: true, search_match_indices: [OffsetRange{ start: 1, end: 3 }], highlights_data_id: 11 }
	cx.search_cache.highlights_by_id[11] = [HighlightRange{ range: OffsetRange{ start: 0, end: 5 }, style: HighlightStyle{ id: 8 } }]
	panel.selection = SelectedEntry{ kind: .valid, entry: PanelEntry{ kind: .search, search: SearchEntry{ match_range: range, kind: .project } } }
	first := panel.render_search_match(none, range, 10, .buffer, 2, StringMatch{ text: 'hello' }, mut window, mut cx) or { panic('missing search row') }
	label := render_find_kind(&first, .outline_item) or { panic('missing outline label') }
	assert label.match_ranges == [OffsetRange{ start: 1, end: 3 }]
	outline := label.outline or { panic('missing outline') }
	assert outline.text == 'hello' && outline.name_ranges == [OffsetRange{ start: 1, end: 3 }]
	assert outline.highlight_ranges[0].style.id == 8 && (outline.body_range or { panic('missing body range') }) == range
	assert render_has_text(&first, truncated_context_mark)
	assert (render_find_kind(&first, .list_item) or { panic('missing list item') }).styles['toggle_state'] == 'true'
	second := panel.render_search_match(none, range, 10, .buffer, 2, StringMatch{ text: 'hello', positions: [4] }, mut window, mut cx) or { panic('missing second row') }
	assert (render_find_kind(&second, .outline_item) or { panic('missing second label') }).match_ranges == [OffsetRange{ start: 4, end: 5 }]
	assert (cx.search_cache.data(10) or { panic('cache consumed') }).context_text == 'hello'
	assert (cx.search_cache.highlights(11) or { panic('highlights consumed') }).len == 1
}

fn test_list_processor_uses_captured_snapshot_and_rejects_invalid_whole_ranges() {
	mut panel, mut cx, mut window := render_fixture()
	panel.mode = ItemsDisplayMode{ kind: .search, search: SearchState{ query: 'search' } }
	range := AnchorRange{ start: Anchor{ id: 1, buffer_id: 7 }, end: Anchor{ id: 2, buffer_id: 7 } }
	panel.cached_entries = [CachedEntry{ depth: 2, entry: PanelEntry{ kind: .search, search: SearchEntry{ match_range: range, render_data_id: 10 } } }]
	tree := panel.render_main_contents(none, true, 12, mut window, mut cx)
	list := render_find_kind(&tree, .uniform_list) or { panic('missing list') }
	capture := UiListSnapshotCapture{ snapshot: list.list_snapshot }
	mut newer := cx.editor(1) or { panic('missing editor') }
	newer.buffer.snapshot_id = 99
	cx.editors[1] = newer
	assert panel.render_list_range(0, 1, capture.value(), mut window, mut cx).len == 0
	assert panel.rendered_entries_len == 1
	assert panel.mode.search.highlight_queue[0].multi_buffer_snapshot.snapshot_id == 40
	queued := panel.mode.search.highlight_queue.len
	assert panel.render_list_range(0, 2, capture.value(), mut window, mut cx).len == 0
	assert panel.rendered_entries_len == 2 && panel.mode.search.highlight_queue.len == queued
	assert panel.compute_indents(0, 2).len == 0
	assert panel.compute_indents(0, 1) == [2]
}

fn test_main_layout_preserves_footer_search_actions_and_context_menu_layer() {
	mut panel, mut cx, mut window := render_fixture()
	cx.project.is_local = false
	mut filter := cx.editor(2) or { panic('missing filter') }
	filter.buffer.text = 'needle'
	cx.editors[2] = filter
	panel.mode = ItemsDisplayMode{ kind: .search, search: SearchState{ query: 'project query' } }
	panel.context_menu = ContextMenuState{ menu_id: 101, position: UiPoint{ x: 3, y: 4 } }
	first := panel.render(mut window, mut cx)
	assert first.actions.len == 24 && 'RevealInFileManager' !in first.actions && 'OpenInTerminal' !in first.actions
	assert render_has_text(&first, 'No matches for query') && render_has_text(&first, 'needle') && render_has_text(&first, 'Searching:') && render_has_text(&first, 'project query')
	clear := render_find_id(&first, 'clear_filter') or { panic('missing clear filter') }
	assert render_find_id(&first, 'toggle_symbols') == none
	deferred := render_find_kind(&first, .deferred) or { panic('missing deferred menu') }
	assert deferred.data['priority'] == '1' && deferred.children[0].position == UiPoint{ x: 3, y: 4 }
	assert deferred.children[0].children[0].entity_id == 101
	cx.project.is_via_remote_server = true
	panel.pinned = true
	mut editor := cx.editor(1) or { panic('missing active editor') }
	editor.buffer.singleton = false
	cx.editors[1] = editor
	second := panel.render(mut window, mut cx)
	assert second.actions.len == 25 && 'OpenInTerminal' in second.actions && 'RevealInFileManager' !in second.actions
	assert render_find_id(&second, 'toggle_symbols') != none && render_find_id(&second, 'unpin_button') != none
	assert (panel.context_menu_snapshot() or { panic('menu consumed') }).menu_id == 101
	assert (panel.query(&cx) or { panic('missing query') }) == 'needle'
	before := cx.effects.len
	panel.dispatch_ui_callback(clear.callbacks[0].clone(), UiEvent{}, mut window, mut cx)
	assert cx.effects.len == before + 2
	assert cx.effects[before].kind == 'editor.set_text' && cx.effects[before].editor_id == 2 && cx.effects[before].text == ''
	assert cx.effects[before + 1].kind == 'notify'
	assert panel.query(&cx) == none
}

fn test_indent_guides_select_child_branch_and_preserve_native_geometry() {
	mut panel, _, _ := render_fixture()
	panel.cached_entries = [CachedEntry{ depth: 0 }, CachedEntry{ depth: 1 }, CachedEntry{ depth: 2 },
		CachedEntry{ depth: 1 }]
	panel.selection = SelectedEntry{ kind: .valid, index: 0 }
	layouts := [
		IndentGuideLayout{ offset: IndentGuideOffset{ x: 0, y: 1 }, length: 3 },
		IndentGuideLayout{ offset: IndentGuideOffset{ x: 1, y: 2 }, length: 1 },
	]
	assert (find_active_indent_guide_ix(&panel, layouts.clone()) or { -1 }) == 0
	panel.selection.index = 2
	assert (find_active_indent_guide_ix(&panel, layouts.clone()) or { -1 }) == 1
	rendered := panel.render_indent_guides(layouts.clone(), 10, 20, 7)
	assert rendered[1].bounds.origin == UiPoint{ x: 17, y: 40 }
	assert rendered[1].bounds.width == 1 && rendered[1].bounds.height == 20 && rendered[1].is_active && rendered[1].hitbox == none
	panel.selection.kind = .invalidated
	assert find_active_indent_guide_ix(&panel, layouts) == none
}

fn test_width_estimates_count_utf8_bytes_and_use_native_excerpt_rows() {
	panel, cx, _ := render_fixture()
	file := PanelEntry{ kind: .fs, fs: FsEntry{ kind: .file, file: FsEntryFile{ worktree_id: 1, buffer_id: 7, entry: FsEntryPath{ path: 'src/é.v' } } } }
	assert panel.width_estimate(3, &file, &cx) == 7
	folded := PanelEntry{
		kind:   .folded_dirs
		folded: FoldedDirsEntry{
			entries: [
				FsEntryPath{},
				FsEntryPath{ path: 'src/é' },
			]
		}
	}
	assert panel.width_estimate(2, &folded, &cx) == 5
	excerpt := ExcerptRange{ context: AnchorRange{ start: Anchor{ id: 1, buffer_id: 7, excerpt_id: 70 }, end: Anchor{ id: 2, buffer_id: 7, excerpt_id: 70 } } }
	assert (panel.excerpt_label(&excerpt, &cx) or { panic('missing excerpt label') }) == 'Lines 1- 11'
	entry := PanelEntry{ kind: .outline, outline: OutlineEntry{ kind: .excerpt, excerpt: excerpt } }
	assert panel.width_estimate(1, &entry, &cx) == u64('Lines 1- 11'.len + 1)
}

fn test_outline_child_cache_keys_include_depth_and_retained_reads_repeat() {
	mut panel, mut cx, mut window := render_fixture()
	range := AnchorRange{ start: Anchor{ id: 1, buffer_id: 7 }, end: Anchor{ id: 2, buffer_id: 7 } }
	outline := Outline{ range: range, depth: 2, text: 'symbol' }
	panel.outline_children_cache[7] = {
		outline_child_key(range, 2): true
	}
	panel.insert_collapsed(CollapsedEntry{ kind: .outline, range: range })
	cx.ui.set_icon_result(UiIconQuery{ kind: .chevron, expanded: false }, UiIconResult{ path: 'closed.svg' })
	for _ in 0 .. 2 {
		row := panel.render_outline(&outline, 4, none, mut window, mut cx)
		chevron := render_find_id(&row, 'expand-collapse') or { panic('missing child toggle') }
		assert chevron.styles['aria_expanded'] == 'false' && chevron.children[0].data['path'] == 'closed.svg'
	}
	other_depth := Outline{ range: range, depth: 3, text: 'symbol' }
	row := panel.render_outline(&other_depth, 4, none, mut window, mut cx)
	assert render_find_id(&row, 'expand-collapse') == none
	assert panel.outline_children_cache[7][outline_child_key(range, 2)]
}

fn test_panel_settings_callbacks_mutate_only_when_applied_and_preserve_other_fields() {
	mut panel, mut cx, mut window := render_fixture()
	panel.fs_id = 44
	cx.settings.dock = .right
	cx.settings.button = true
	cx.settings.default_width = 280
	assert (panel.activation_focus_handle(&cx) or { 0 }) == 22
	assert panel.focus_handle_value(&cx) == 99
	assert OutlinePanel.persistent_name() == 'Outline Panel' && OutlinePanel.panel_key() == 'OutlinePanel'
	assert panel.position(&window, &cx) == .right && panel.default_size(&window, &cx) == 280
	assert !panel.position_is_valid(.bottom) && (panel.icon(&window, &cx) or { '' }) == 'ListTree'
	assert panel.toggle_action() == 'ToggleFocus' && panel.activation_priority() == 6
	mut document := OutlineSettingsDocument{
		other_fields:  {
			'theme': '"existing"'
		}
		outline_panel: OutlineSettingsContent{
			button:       true
			dock:         .right
			other_fields: {
				'auto_fold_dirs': 'true'
			}
		}
	}
	hide := panel.hide_button_setting(&cx) or { panic('missing deferred mutation') }
	assert cx.effects.len == 0 && ((document.outline_panel or { panic('missing section') }).button or { false }) == true
	hide.mutation.apply(mut document)
	assert ((document.outline_panel or { panic('missing changed section') }).button or { true }) == false
	panel.set_position(.bottom, mut window, mut cx)
	assert cx.settings.dock == .right && cx.effects.len == 1
	assert cx.effects[0].kind == 'settings.update_file' && cx.effects[0].fs_id == 44
	mutation := json2.decode[OutlineSettingsMutation](cx.effects[0].payload) or { panic(err) }
	mutation.apply(mut document)
	content := document.outline_panel or { panic('missing final section') }
	assert (content.dock or { DockSide.right }) == DockSide.left && (content.button or { true }) == false
	assert content.other_fields['auto_fold_dirs'] == 'true' && document.other_fields['theme'] == '"existing"'
}

fn test_activation_defers_and_preserves_source_early_return_before_serialization() {
	mut panel, mut cx, mut window := render_fixture()
	panel.workspace_id = 5
	cx.workspace = WorkspaceSnapshot{ id: 5, session_id: 'saved', active_item_id: 1 }
	cx.items[1] = ItemSnapshot{ id: 1, editor_id: 1 }
	panel.set_active(true, mut window, mut cx)
	assert !panel.active
	mut captured := false
	for operation in (&panel).root_operations.values() {
		if operation.kind == 'set_active' { captured = operation.active }
	}
	assert captured
	panel.finish_set_active(true, mut window, mut cx)
	assert panel.active
	for request in (&cx).requests {
		assert request.kind != 'kvp.write'
	}
	panel.finish_set_active(true, mut window, mut cx)
	mut writes := 0
	for request in (&cx).requests { if request.kind == 'kvp.write' { writes++ } }
	assert writes == 1
	panel.pinned = true
	panel.finish_set_active(false, mut window, mut cx)
	assert !panel.active && (panel.active_item() or { 0 }) == 1 && panel.pinned
	panel.pinned = false
	panel.active = true
	panel.finish_set_active(false, mut window, mut cx)
	assert panel.active_item() == none && !panel.pinned
}
