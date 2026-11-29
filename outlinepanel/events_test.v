module outlinepanel

fn event_test_range(start u64, end u64) AnchorRange {
	return AnchorRange{ start: Anchor{ id: start, buffer_id: 1 }, end: Anchor{ id: end, buffer_id: 1 } }
}

fn test_settings_expansion_depth_rebuilds_only_cached_parent_collapses() {
	mut cx := OutlineContext{}
	mut window := Window{}
	mut panel := OutlinePanel{ observed_settings: OutlinePanelSettings{ expand_outlines_with_depth: 1 } }
	parent := Outline{ depth: 0, range: event_test_range(1, 2), text: 'parent' }
	deep := Outline{ depth: 2, range: event_test_range(3, 4), text: 'deep' }
	leaf := Outline{ depth: 3, range: event_test_range(5, 6), text: 'leaf' }
	panel.buffers[1] = BufferOutlines{ outlines: OutlineState{ kind: .outlines, items: [
		parent.clone(),
		deep.clone(),
		leaf.clone(),
	] } }
	panel.buffers[2] = BufferOutlines{ outlines: OutlineState{ kind: .invalidated, items: [deep.clone()] } }
	panel.buffers[3] = BufferOutlines{ outlines: OutlineState{ kind: .outlines } }
	panel.outline_children_cache[1] = {
		outline_child_key(parent.range, 0): true
		outline_child_key(deep.range, 2):   true
	}
	panel.insert_collapsed(CollapsedEntry{ kind: .outline, range: leaf.range })
	directory := CollapsedEntry{ kind: .dir, worktree_id: 2, path: 'src' }
	panel.insert_collapsed(directory.clone())
	cx.settings.expand_outlines_with_depth = 2
	panel.on_settings_changed(mut window, mut cx)
	assert panel.pending_default_expansion_depth == ?int(2)
	assert panel.default_depth_applied_buffers.len == 1 && 1 in panel.default_depth_applied_buffers
	assert panel.is_collapsed(directory)
	assert panel.is_collapsed(CollapsedEntry{ kind: .outline, range: deep.range })
	assert !panel.is_collapsed(CollapsedEntry{ kind: .outline, range: parent.range })
	assert !panel.is_collapsed(CollapsedEntry{ kind: .outline, range: leaf.range })
}

fn test_theme_settings_cancel_fetches_and_defer_document_symbol_comparison() {
	mut cx := OutlineContext{ theme_settings_key: 'new', document_symbols_by_buffer: {
		u64(1): 'native-lsp'
	} }
	mut window := Window{}
	outline := Outline{ range: event_test_range(1, 2), text: 'symbol' }
	mut panel := OutlinePanel{ observed_theme_key: 'old', selection: SelectedEntry{ kind: .valid, entry: PanelEntry{ kind: .outline, outline: OutlineEntry{ kind: .outline, outline: outline.clone() } } } }
	panel.buffers[1] = BufferOutlines{ outlines: OutlineState{ kind: .outlines, items: [outline] } }
	panel.contents.outline_tasks[1] = OutlineFetchOperation{ id: 12, buffer_id: 1, waiting: u64(77) }
	panel.outline_fetch_tasks[1] = 12
	panel.on_settings_changed(mut window, mut cx)
	assert panel.contents.outline_tasks.len == 0 && panel.outline_fetch_tasks.len == 0
	assert cx.effects.any(it.kind == 'task.cancel' && it.id == 77)
	assert panel.selection.is_invalidated()
	assert panel.buffers[1].outlines.kind == .invalidated
	assert panel.observed_document_symbols.len == 0
	panel.on_settings_changed(mut window, mut cx)
	assert panel.observed_document_symbols[1] == 'native-lsp'
	assert panel.buffers[1].outlines.items[0].text == 'symbol'
}

fn test_fold_events_preserve_requested_selection_and_prefer_unfolded_buffer() {
	mut cx := OutlineContext{}
	mut window := Window{}
	file1 := FsEntry{ kind: .external_file, external_file: FsEntryExternalFile{ buffer_id: 1 } }
	file2 := FsEntry{ kind: .external_file, external_file: FsEntryExternalFile{ buffer_id: 2 } }
	mut panel := OutlinePanel{ active: true, focus_handle: 11, fs_entries: [
		file1.clone(),
		file2.clone(),
	], selection: SelectedEntry{ kind: .valid, entry: PanelEntry{ kind: .fs, fs: file1.clone() } } }
	panel.buffers[1] = BufferOutlines{}
	panel.buffers[2] = BufferOutlines{}
	panel.preserve_selection_on_buffer_fold_toggles = {
		u64(1): true
		u64(9): true
	}
	cx.editors[3] = EditorSnapshot{ id: 3, folded_buffers: {
		u64(1): true
	} }
	panel.on_editor_event(3, OutlineEditorEvent{ kind: .buffer_fold_toggled, buffer_ids: [
		u64(9),
		1,
		2,
	] }, mut window, mut cx)
	assert (panel.selected_entry() or { panic('lost selection') }).fs.equals(&file1)
	assert 1 !in panel.preserve_selection_on_buffer_fold_toggles
	assert 9 in panel.preserve_selection_on_buffer_fold_toggles
	assert 2 in panel.new_entries_for_fs_update && 1 !in panel.new_entries_for_fs_update
	panel.on_editor_event(3, OutlineEditorEvent{ kind: .buffer_fold_toggled, buffer_ids: [
		u64(2),
		1,
	] }, mut window, mut cx)
	assert (panel.selected_entry() or { panic('missing unfolded selection') }).fs.equals(&file2)
	assert window.focus_handle == 11
	panel.active = false
	panel.on_editor_event(3, OutlineEditorEvent{ kind: .buffers_removed, buffer_ids: [
		u64(1),
		2,
	] }, mut window, mut cx)
	assert panel.buffers.len == 2
}
