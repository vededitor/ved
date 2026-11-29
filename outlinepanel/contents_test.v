// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import json2

fn content_anchor(buffer u64, offset int) Anchor {
	return Anchor{ id: u64(offset + 1), buffer_id: buffer }
}

fn content_excerpt(buffer u64, start int, end int) ExcerptRange {
	range := AnchorRange{ start: content_anchor(buffer, start), end: content_anchor(buffer, end) }
	return ExcerptRange{ context: range, primary: range }
}

fn content_outline(buffer u64, start int, end int, depth int, text string) Outline {
	range := AnchorRange{ start: content_anchor(buffer, start), end: content_anchor(buffer, end) }
	return Outline{ range: range, selection_range: range, source_range_for_text: range, depth: depth, text: text }
}

fn content_buffer(id u64, path string) BufferSnapshot {
	mut result := BufferSnapshot{ id: id, snapshot_id: 100 + id, text: 'x'.repeat(100), title: 'buffer ${id}' }
	if path.len > 0 {
		result.file = BufferFile{ worktree_id: 1, project_entry_id: 100 + id, path: path.clone(), disk_state: DiskStateData{ kind: .present } }
	}
	for offset in 0 .. 101 {
		anchor := content_anchor(id, offset)
		result.anchor_positions[anchor.key()] = AnchorPosition{ offset: offset, order: offset, point: TextPoint{ row: offset / 10, column: offset % 10 } }
	}
	return result
}

fn content_editor(buffers []BufferSnapshot, excerpts []ExcerptRange) EditorSnapshot {
	mut editor := EditorSnapshot{ id: 7 }
	editor.buffer = MultiBufferSnapshot{ id: 70, snapshot_id: 71, excerpts: excerpts, text: 'x'.repeat(3000) }
	for buffer_index, buffer in buffers {
		editor.buffer.buffers[buffer.id] = buffer.clone()
		for offset in 0 .. 101 {
			anchor := content_anchor(buffer.id, offset)
			editor.buffer.buffer_anchor_projections[anchor.key()] = anchor
			editor.buffer.multi_anchor_projections[anchor.key()] = anchor
			editor.buffer.anchor_positions[anchor.key()] = AnchorPosition{ order: buffer_index * 1000 + offset, offset: buffer_index * 100 + offset, point: TextPoint{ row: offset / 10, column: offset % 10 } }
			editor.display_points[anchor.key()] = DisplayPoint{ row: offset / 10, column: offset % 10 }
		}
	}
	return editor
}

fn content_context(editor EditorSnapshot) OutlineContext {
	return OutlineContext{
		settings:  OutlinePanelSettings{ expand_outlines_with_depth: 1 }
		editors:   {
			u64(7):  editor
			u64(99): EditorSnapshot{ id: 99 }
		}
		worktrees: {
			u64(1): WorktreeSnapshot{
				id:        1
				abs_path:  '/project'
				root_name: 'project'
				entries:   [
					WorktreeEntry{ id: 10, path: '', is_dir: true },
					WorktreeEntry{ id: 11, path: 'a', is_dir: true },
					WorktreeEntry{ id: 12, path: 'a/b', is_dir: true },
					WorktreeEntry{ id: 101, path: 'a/one.v' },
					WorktreeEntry{ id: 102, path: 'a/two.v' },
					WorktreeEntry{ id: 103, path: 'a/three.v' },
				]
			}
		}
	}
}

fn content_panel() OutlinePanel {
	return OutlinePanel{ id: 1, active: true, filter_editor: 99, active_item_state: ActiveItem{ item_id: 8, editor_id: 7 } }
}

fn content_request(cx &OutlineContext, kind string) HostRequest {
	for index := cx.requests.len - 1; index >= 0; index-- {
		if cx.requests[index].kind == kind { return cx.requests[index].clone() }
	}
	panic('missing request ${kind}')
}

fn content_file(id u64, path string, excerpts []ExcerptRange) FsEntry {
	return FsEntry{ kind: .file, file: FsEntryFile{ worktree_id: 1, buffer_id: id, entry: FsEntryPath{ path: path }, excerpts: excerpts } }
}

fn content_directory(path string, first u64) FsEntry {
	return FsEntry{ kind: .directory, directory: FsEntryDirectory{ worktree_id: 1, first_buffer_id: first, entry: FsEntryPath{ path: path } } }
}

fn test_contents_fs_preserves_repeated_sections_and_counts_unique_directories() {
	editor := content_editor([content_buffer(1, 'a/one.v'), content_buffer(2, ''),
		content_buffer(3, 'a/three.v')], [content_excerpt(1, 0, 100), content_excerpt(2, 0, 100),
		content_excerpt(3, 0, 100)])
	cx := content_context(editor.clone())
	mut panel := content_panel()
	stale := CollapsedEntry{ kind: .dir, worktree_id: 1, path: 'old' }
	panel.collapsed_entries[stale.key()] = stale
	panel.unfolded_dirs[1] = ['old', 'a']
	panel.buffers[1] = BufferOutlines{ outlines: OutlineState{ kind: .outlines, items: [content_outline(1, 0, 10, 0, 'kept')] } }
	panel.buffers[3] = BufferOutlines{ outlines: OutlineState{ kind: .invalidated, items: [content_outline(3, 0, 10, 0, 'refetch')] } }
	result := panel.collect_fs_entries(&editor, &cx) or { panic(err) }
	assert result.entries.len == 7
	assert result.entries[0].directory.first_buffer_id == 1 && result.entries[4].directory.first_buffer_id == 3
	assert result.entries[3].kind == .external_file
	assert result.children_count[1][''].dirs == 1
	assert result.children_count[1]['a'].files == 2
	assert result.collapsed_entries.len == 0
	assert result.unfolded_dirs[1] == ['a']
	assert result.buffers[1].outlines.items[0].text == 'kept'
	assert result.buffers[3].outlines.kind == .not_fetched
	assert (panel.buffer_outlines(1) or { panic('retained') }).outlines.items[0].text == 'kept'
}

fn test_contents_deleted_and_foreign_files_keep_the_source_classification() {
	mut deleted := content_buffer(1, 'a/deleted.v')
	deleted.file = BufferFile{ worktree_id: 1, path: 'a/deleted.v', disk_state: DiskStateData{ kind: .deleted } }
	mut foreign := content_buffer(2, 'outside.txt')
	foreign.file = BufferFile{ is_project: false, path: 'outside.txt' }
	editor := content_editor([deleted, foreign], [content_excerpt(1, 0, 100),
		content_excerpt(2, 0, 100)])
	cx := content_context(editor.clone())
	panel := content_panel()
	result := panel.collect_fs_entries(&editor, &cx) or { panic(err) }
	assert result.entries[2].kind == .file && result.entries[2].file.is_deleted
	assert result.entries.last().kind == .external_file
	foreign_entry := PanelEntry{ kind: .fs, fs: result.entries.last().clone() }
	assert panel.abs_path(&foreign_entry, &cx) == none
	assert panel.relative_path(&foreign_entry.fs, &cx) == ?string('outside.txt')
}

fn test_contents_new_buffers_expand_ancestors_but_keep_native_folding() {
	mut editor := content_editor([content_buffer(1, 'a/one.v')], [content_excerpt(1, 0, 100)])
	editor.folded_buffers[1] = true
	mut cx := content_context(editor.clone())
	cx.settings.auto_fold_dirs = true
	mut panel := content_panel()
	for path in ['', 'a'] {
		collapsed := CollapsedEntry{ kind: .dir, worktree_id: 1, path: path }
		panel.collapsed_entries[collapsed.key()] = collapsed.clone()
	}
	result := panel.collect_fs_entries(&editor, &cx) or { panic(err) }
	assert result.collapsed_entries.len == 1
	assert CollapsedEntry{ kind: .file, worktree_id: 1, buffer_id: 1 }.key() in result.collapsed_entries
	assert '' in result.unfolded_dirs[1]
	assert 'a' in result.unfolded_dirs[1]
}

fn test_contents_fs_debounce_coalesces_and_immediate_update_cancels_old_timer() {
	mut editor := content_editor([content_buffer(1, 'a/one.v')], [content_excerpt(1, 0, 100)])
	editor.buffer.singleton = true
	mut cx := content_context(editor)
	mut panel := content_panel()
	mut window := Window{}
	panel.update_fs_entries(7, 50, mut window, mut cx)
	old := content_request(&cx, 'timer')
	panel.update_fs_entries(7, 50, mut window, mut cx)
	assert cx.requests.len == 1
	panel.update_fs_entries(7, none, mut window, mut cx)
	assert cx.effects.any(it.kind == 'task.cancel' && it.id == old.id)
	cx.complete(old.id, HostReply{})
	panel.advance_contents(mut window, mut cx)
	assert !panel.fs_entries_update_pending && panel.fs_entries.len == 3
	assert content_request(&cx, 'editor.buffer_outline_items').buffer_id == 1
	assert (panel.buffer_outlines(1) or { panic('missing') }).outlines.kind == .not_fetched
}

fn test_contents_outline_defaults_apply_once_and_shared_batch_debounces_later_update() {
	editor := content_editor([content_buffer(1, 'a/one.v'), content_buffer(2, 'a/two.v')], [
		content_excerpt(1, 0, 100),
		content_excerpt(2, 0, 100),
	])
	mut cx := content_context(editor)
	mut panel := content_panel()
	mut window := Window{}
	panel.pending_default_expansion_depth = 0
	panel.fs_entries = [content_file(1, 'a/one.v', [content_excerpt(1, 0, 100)]),
		content_file(2, 'a/two.v', [content_excerpt(2, 0, 100)])]
	panel.buffers[1] = BufferOutlines{ excerpts: [content_excerpt(1, 0, 100)] }
	panel.buffers[2] = BufferOutlines{ excerpts: [content_excerpt(2, 0, 100)] }
	panel.fetch_outdated_outlines(none, mut window, mut cx)
	panel.advance_outline_fetches(mut window, mut cx)
	requests := cx.requests.clone()
	assert requests.len == 2
	for index, request in requests {
		id := request.buffer_id
		outlines := [content_outline(id, 0, 90, 0, 'parent'), content_outline(id, 10, 20, 1, 'child')]
		cx.complete(request.id, HostReply{ payload: json2.encode(NativeOutlineResult{ items: outlines }) })
		panel.advance_outline_fetches(mut window, mut cx)
		assert panel.is_collapsed(CollapsedEntry{ kind: .outline, range: AnchorRange{ start: content_anchor(id, 0), end: content_anchor(id, 90) } })
		assert id in panel.default_depth_applied_buffers
		if index == 0 {
			panel.contents.cached_update = none
			panel.cached_entries_update_task = none
			panel.cached_entries_update_pending = none
		}
	}
	assert content_request(&cx, 'timer').number == 50
	assert panel.contents.outline_tasks.len == 0 && panel.outline_fetch_tasks.len == 0
	assert (panel.buffer_outlines(1) or { panic('missing') }).outlines.items.len == 2
	assert (panel.buffer_outlines(1) or { panic('missing') }).outlines.items.len == 2
}

fn test_contents_invalidation_cancels_pending_native_work_without_consuming_old_outlines() {
	mut cx := content_context(content_editor([content_buffer(1, 'a/one.v')], [content_excerpt(1, 0, 100)]))
	mut panel := content_panel()
	mut window := Window{}
	panel.fs_entries = [content_file(1, 'a/one.v', [content_excerpt(1, 0, 100)])]
	panel.buffers[1] = BufferOutlines{ excerpts: [content_excerpt(1, 0, 100)], outlines: OutlineState{ kind: .invalidated, items: [content_outline(1, 0, 10, 0, 'old')] } }
	panel.fetch_outdated_outlines(none, mut window, mut cx)
	panel.advance_outline_fetches(mut window, mut cx)
	request := content_request(&cx, 'editor.buffer_outline_items')
	panel.invalidate_outlines([u64(1)], mut cx)
	assert cx.effects.any(it.kind == 'task.cancel' && it.id == request.id)
	cx.complete(request.id, HostReply{ payload: json2.encode(NativeOutlineResult{ items: [content_outline(1, 0, 20, 0, 'stale')] }) })
	panel.advance_outline_fetches(mut window, mut cx)
	assert (panel.buffer_outlines(1) or { panic('missing') }).outlines.items[0].text == 'old'
	assert (panel.buffer_outlines(1) or { panic('missing') }).outlines.kind == .invalidated
}

fn test_contents_fuzzy_results_keep_source_order_captured_state_and_original_width_index() {
	mut cx := content_context(content_editor([content_buffer(1, 'a/one.v'),
		content_buffer(2, 'a/longer_two.v')], [content_excerpt(1, 0, 100), content_excerpt(2, 0, 100)]))
	mut panel := content_panel()
	mut window := Window{}
	panel.hide_symbols_override = true
	panel.fs_entries = [content_file(1, 'a/one.v', []), content_file(2, 'a/longer_two.v', [])]
	pending := panel.generate_cached_entries(false, ' o ', mut window, mut cx) or { panic(err) }
	assert pending.value == none
	request := content_request(&cx, 'fuzzy.match_strings')
	input := json2.decode[FuzzyMatchInput](request.payload) or { panic(err) }
	assert input.query == ' o ' && input.smart_case && input.penalize_length
	assert input.candidates.len == 2
	panel.fs_entries.clear()
	cx.complete(request.id, HostReply{ payload: json2.encode(NativeFuzzyResult{ matches: [StringMatch{ candidate_id: 0, score: 1 }] }) })
	completed := panel.finish_generated_entries(pending.request_id, mut cx) or { panic(err) }
	result := completed.value or { panic('pending') }
	assert result.entries.len == 1 && result.entries[0].entry.fs.file.buffer_id == 1
	assert result.max_width_item_index == ?int(1)
	assert ((panel.finish_generated_entries(pending.request_id, mut cx) or { panic(err) }).value or { panic('pending') }).entries[0].entry.fs.file.buffer_id == 1
}

fn test_contents_singleton_fallback_and_repeated_cached_generations_keep_buffer_state() {
	mut editor := content_editor([content_buffer(1, 'a/one.v')], [content_excerpt(1, 0, 100)])
	editor.buffer.singleton = true
	mut cx := content_context(editor)
	mut panel := content_panel()
	mut window := Window{}
	panel.fs_entries = [content_file(1, 'a/one.v', [content_excerpt(1, 0, 100)])]
	panel.buffers[1] = BufferOutlines{ excerpts: [content_excerpt(1, 0, 100)], outlines: OutlineState{ kind: .outlines } }
	for _ in 0 .. 2 {
		pending := panel.generate_cached_entries(true, none, mut window, mut cx) or { panic(err) }
		result := pending.value or { panic('pending') }
		assert result.entries.len == 1 && result.entries[0].entry.kind == .fs && result.entries[0].depth == 0
		assert (panel.buffer_outlines(1) or { panic('consumed') }).excerpts.len == 1
	}
}

fn test_contents_cached_directory_selection_follows_its_repeated_section() {
	mut panel := content_panel()
	panel.fs_entries = [content_directory('a', 1), content_file(1, 'a/one.v', []),
		content_directory('a', 3), content_file(3, 'a/three.v', [])]
	panel.cached_entries = [
		CachedEntry{ entry: PanelEntry{ kind: .fs, fs: content_directory('a', 1) } },
		CachedEntry{
			entry: PanelEntry{
				kind:   .folded_dirs
				folded: FoldedDirsEntry{
					worktree_id:     1
					first_buffer_id: 3
					entries:         [
						FsEntryPath{ path: 'a' },
						FsEntryPath{ path: 'a/b' },
					]
				}
			}
		},
	]
	selected := PanelEntry{ kind: .fs, fs: content_directory('a', 3) }
	result := panel.cached_entry_for_selection(&selected) or { panic('not found') }
	assert result.index == 1 && result.entry.entry.kind == .folded_dirs
	missing_section := PanelEntry{ kind: .fs, fs: content_directory('a', 99) }
	assert (panel.cached_entry_for_selection(&missing_section) or { panic('fallback') }).index == 0
}

fn test_contents_outline_location_prefers_exact_start_before_depth_or_row_overlap() {
	mut editor := content_editor([content_buffer(1, 'a/one.v')], [content_excerpt(1, 0, 100)])
	editor.newest_selection = content_anchor(1, 50)
	editor.selection_display_point = DisplayPoint{ row: 5, column: 0 }
	mut cx := content_context(editor.clone())
	mut panel := content_panel()
	mut window := Window{}
	panel.buffers[1] = BufferOutlines{
		excerpts: [content_excerpt(1, 0, 100)]
		outlines: OutlineState{
			kind:  .outlines
			items: [
				content_outline(1, 10, 59, 3, 'overlaps row'),
				content_outline(1, 50, 90, 0, 'starts here'),
			]
		}
	}
	selected := panel.location_for_editor_selection(7, mut window, mut cx) or { panic('missing') }
	assert selected.outline.outline.text == 'starts here'
	assert (panel.buffer_outlines(1) or { panic('consumed') }).outlines.items.len == 2
}

fn test_contents_search_location_ties_choose_last_match_and_hidden_symbols_map_to_file() {
	mut editor := content_editor([content_buffer(1, 'a/one.v')], [content_excerpt(1, 0, 100)])
	editor.newest_selection = content_anchor(1, 20)
	editor.selection_display_point = DisplayPoint{ row: 2, column: 0 }
	mut cx := content_context(editor)
	mut panel := content_panel()
	mut window := Window{}
	first := AnchorRange{ start: content_anchor(1, 10), end: content_anchor(1, 20) }
	last := AnchorRange{ start: content_anchor(1, 20), end: content_anchor(1, 30) }
	panel.mode = ItemsDisplayMode{
		kind:   .search
		search: SearchState{
			kind:    .buffer
			matches: [
				SearchMatch{ range: first },
				SearchMatch{ range: last },
			]
		}
	}
	panel.cached_entries = [
		CachedEntry{ entry: PanelEntry{ kind: .search, search: SearchEntry{ match_range: first, kind: .buffer } } },
		CachedEntry{ entry: PanelEntry{ kind: .search, search: SearchEntry{ match_range: last, kind: .buffer } } },
	]
	selected := panel.location_for_editor_selection(7, mut window, mut cx) or { panic('missing') }
	assert selected.search.match_range == last
	file := content_file(1, 'a/one.v', [content_excerpt(1, 0, 100)])
	panel.fs_entries = [file.clone()]
	panel.cached_entries << CachedEntry{ entry: PanelEntry{ kind: .fs, fs: file.clone() } }
	panel.selection = SelectedEntry{ kind: .valid, entry: selected, index: 1 }
	panel.hide_symbols_override = true
	panel.remap_selection_for_hidden_symbols(mut window, mut cx)
	assert (panel.selected_entry() or { panic('missing') }).kind == .fs
	panel.buffers[1] = BufferOutlines{}
	assert panel.buffers_to_fetch(&cx).len == 0
}

fn test_contents_search_priority_and_same_kind_range_cache_identity() {
	mut editor := content_editor([content_buffer(1, 'a/one.v')], [content_excerpt(1, 0, 100)])
	range := AnchorRange{ start: content_anchor(1, 10), end: content_anchor(1, 20) }
	editor.buffer_search_matches = [range]
	editor.buffer_search_query = 'first'
	editor.buffer_search_bar_id = 88
	mut cx := content_context(editor)
	cx.items[8] = ItemSnapshot{ id: 8, project_search: true, search_matches: [range], search_query: 'project' }
	mut panel := content_panel()
	mut window := Window{}
	assert panel.update_search_matches(mut window, mut cx)
	assert panel.mode.search.kind == .buffer
	id := panel.mode.search.matches[0].render_data_id
	highlight_request := cx.request(HostRequest{ kind: 'multibuffer.resolve_search_snapshot' })
	panel.mode.search.highlight_waiting = highlight_request
	mut current := cx.editor(7) or { panic('missing') }
	current.buffer_search_query = 'second'
	cx.editors[7] = current.clone()
	assert panel.update_search_matches(mut window, mut cx)
	assert highlight_request in cx.cancelled_requests
	assert panel.mode.search.matches[0].render_data_id == id
	assert !panel.update_search_matches(mut window, mut cx)
	current.buffer_search_matches.clear()
	cx.editors[7] = current.clone()
	assert panel.update_search_matches(mut window, mut cx)
	assert panel.mode.search.kind == .project && panel.mode.search.matches[0].render_data_id != id
}

fn test_contents_folded_directory_generation_preserves_collapsed_ancestors_and_query_candidates() {
	editor := content_editor([content_buffer(1, 'a/b/one.v')], [content_excerpt(1, 0, 100)])
	mut cx := content_context(editor.clone())
	cx.settings.auto_fold_dirs = true
	mut panel := content_panel()
	panel.hide_symbols_override = true
	panel.fs_entries = [content_directory('', 1), content_directory('a', 1),
		content_directory('a/b', 1), content_file(1, 'a/b/one.v', [content_excerpt(1, 0, 100)])]
	panel.unfolded_dirs[1] = ['']
	panel.fs_children_count[1] = {
		'':    FsChildren{ dirs: 1 }
		'a':   FsChildren{ dirs: 1 }
		'a/b': FsChildren{ files: 1 }
	}
	generated := panel.build_cached_entries(false, false, &editor, &cx) or { panic(err) }
	assert generated.entries.len == 3
	assert generated.entries[1].entry.kind == .folded_dirs && generated.entries[1].entry.folded.entries.len == 2
	assert generated.entries[1].depth == 1 && generated.entries[2].depth == 2
	collapsed := CollapsedEntry{ kind: .dir, worktree_id: 1, path: 'a' }
	panel.collapsed_entries[collapsed.key()] = collapsed
	hidden := panel.build_cached_entries(false, false, &editor, &cx) or { panic(err) }
	assert hidden.entries.len == 2 && hidden.entries[1].entry.kind == .folded_dirs
	queried := panel.build_cached_entries(false, true, &editor, &cx) or { panic(err) }
	assert queried.entries.len == 3 && queried.match_candidates.len == 2
	assert queried.match_candidates[0].text == 'a/b' && queried.match_candidates[0].id == 1
	assert queried.match_candidates[1].text == 'one.v' && queried.match_candidates[1].id == 2
}

fn test_contents_multiple_excerpt_projection_keeps_collapsed_outline_children_hidden() {
	excerpts := [content_excerpt(1, 0, 30), content_excerpt(1, 50, 90)]
	editor := content_editor([content_buffer(1, 'a/one.v')], excerpts.clone())
	cx := content_context(editor)
	mut panel := content_panel()
	parent := content_outline(1, 0, 100, 0, 'parent')
	panel.buffers[1] = BufferOutlines{
		excerpts: excerpts.clone()
		outlines: OutlineState{
			kind:  .outlines
			items: [
				parent.clone(),
				content_outline(1, 10, 20, 1, 'first child'),
				content_outline(1, 60, 70, 1, 'second child'),
			]
		}
	}
	collapsed := CollapsedEntry{ kind: .outline, range: parent.range }
	panel.collapsed_entries[collapsed.key()] = collapsed
	for has_query in [false, true] {
		mut generated := GenerationState{}
		panel.add_buffer_entries(mut generated, 1, 0, has_query, false, has_query, &cx) or { panic(err) }
		assert generated.entries.len == 4
		assert generated.entries[0].entry.outline.kind == .excerpt && generated.entries[2].entry.outline.kind == .excerpt
		assert generated.entries[1].entry.outline.outline.text == 'parent' && generated.entries[3].entry.outline.outline.text == 'parent'
		assert panel.outline_children_cache[1][outline_child_key(parent.range, parent.depth)]
	}
}

fn test_contents_clear_previous_cancels_subscriptions_search_and_owned_futures() {
	mut cx := content_context(content_editor([content_buffer(1, 'a/one.v')], [content_excerpt(1, 0, 100)]))
	mut panel := content_panel()
	mut window := Window{}
	panel.active_item_state = ActiveItem{ item_id: 8, editor_id: 7, buffer_search_subscription: 80, editor_subscription: 81 }
	panel.update_fs_entries(7, 50, mut window, mut cx)
	timer := content_request(&cx, 'timer')
	highlight := cx.request(HostRequest{ kind: 'multibuffer.resolve_search_snapshot' })
	panel.mode = ItemsDisplayMode{ kind: .search, search: SearchState{ highlight_waiting: highlight } }
	mut filter := cx.editor(99) or { panic('missing filter') }
	filter.buffer.text = 'filter'
	cx.editors[99] = filter
	panel.max_width_item_index = 9
	panel.outline_children_cache[1] = {
		'preserved': true
	}
	panel.clear_previous(mut window, mut cx)
	assert timer.id in cx.cancelled_requests && highlight in cx.cancelled_requests
	assert cx.effects.any(it.kind == 'subscription.cancel' && it.id == 80)
	assert cx.effects.any(it.kind == 'subscription.cancel' && it.id == 81)
	assert panel.active_editor() == none && panel.mode.kind == .outline && panel.selection.kind == .none
	assert (cx.editor(99) or { panic('missing filter') }).buffer.text == ''
	assert panel.max_width_item_index == ?int(9) && panel.outline_children_cache[1]['preserved']
}
