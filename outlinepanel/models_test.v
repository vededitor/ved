module outlinepanel

import json2

fn model_test_anchor(id u64) Anchor { return Anchor{ id: id, buffer_id: 1 } }

fn model_test_range(start u64, end u64) AnchorRange {
	return AnchorRange{ start: model_test_anchor(start), end: model_test_anchor(end) }
}

fn model_test_outline(id int, start int, end int, depth int, collapsed bool) IndexedOutline {
	return IndexedOutline{
		outline:      Outline{ depth: depth, text: id.str(), range: model_test_range(u64(id * 2 + 1), u64(id * 2 + 2)) }
		ranked_range: OffsetRange{ start: start, end: end }
		collapsed:    collapsed
	}
}

fn (outline &IndexedOutline) model_test_children_key() string {
	return outline_child_key(outline.outline.range, outline.outline.depth)
}

fn test_selection_invalidation_retains_identity_and_optional_absence() {
	entry := PanelEntry{ kind: .search, search: SearchEntry{ kind: .buffer, match_range: model_test_range(1, 2), render_data_id: 4 } }
	mut selected := SelectedEntry{ kind: .valid, entry: entry.clone(), index: 12 }
	selected.invalidate()
	assert selected.is_invalidated()
	assert (selected.entry or { panic('missing retained entry') }).equals(&entry)
	selected.invalidate()
	assert (selected.entry or { panic('repeat invalidation lost entry') }).equals(&entry)
	mut empty := SelectedEntry{}
	empty.invalidate()
	assert empty.is_invalidated() && empty.entry == none
}

fn test_entry_equality_and_hash_identity_ignore_only_source_metadata() {
	file := FsEntry{ kind: .file, file: FsEntryFile{ buffer_id: 3, worktree_id: 1, entry: FsEntryPath{ path: 'a.v' } } }
	external := FsEntry{ kind: .external_file, external_file: FsEntryExternalFile{ buffer_id: 3 } }
	assert file.equals(&external) && external.equals(&file)
	assert file.file.hash_key() == external.external_file.hash_key()
	a := FsEntryPath{ path: 'src', is_ignored: true, git_summary: GitSummary{ count: 2 } }
	b := FsEntryPath{ path: 'src', is_ignored: false }
	assert a.equals(&b)
	left := PanelEntry{ kind: .folded_dirs, folded: FoldedDirsEntry{ worktree_id: 1, first_buffer_id: 3, entries: [a] } }
	right := PanelEntry{ kind: .folded_dirs, folded: FoldedDirsEntry{ worktree_id: 1, first_buffer_id: 3, entries: [b] } }
	assert left.equals(&right)
	assert is_parent_row(&left, 1, 'src')
	assert !is_parent_row(&left, 2, 'src')
	search_a := PanelEntry{ kind: .search, search: SearchEntry{ kind: .buffer, match_range: model_test_range(1, 2), render_data_id: 4 } }
	search_b := PanelEntry{ kind: .search, search: SearchEntry{ kind: .buffer, match_range: model_test_range(1, 2), render_data_id: 99 } }
	assert search_a.equals(&search_b)
	directory := FsEntry{ kind: .directory, directory: FsEntryDirectory{ worktree_id: 1, first_buffer_id: 3, entry: FsEntryPath{ path: 'src' } } }
	assert !directory.equals(&file)
	assert directory.buffer_id() == none
	assert directory_element_id(1, 3, 'a:b').name == 'directory-3-a:b'
	assert directory_element_id(1, 3, 'a:b').worktree_id == 1
}

fn test_disk_deletion_and_directory_folding_use_source_conditions() {
	assert FsChildren{ dirs: 0, files: 20 }.may_be_fold_part()
	assert FsChildren{ dirs: 1, files: 0 }.may_be_fold_part()
	assert !FsChildren{ dirs: 1, files: 1 }.may_be_fold_part()
	assert !FsChildren{ dirs: 2 }.may_be_fold_part()
	assert is_deleted_file(&BufferFile{ disk_state: DiskStateData{ kind: .deleted } }, none, false)
	assert is_deleted_file(&BufferFile{ disk_state: DiskStateData{ kind: .historic, was_deleted: true } }, none, false)
	assert !is_deleted_file(&BufferFile{ disk_state: DiskStateData{ kind: .historic, was_deleted: false } }, none, true)
	assert !is_deleted_file(&BufferFile{ disk_state: DiskStateData{ kind: .present } }, none, true)
	assert is_deleted_file(&BufferFile{ disk_state: DiskStateData{ kind: .new_file } }, none, true)
	deleted := FileStatus{ kind: .tracked, index_status: .deleted }
	assert is_deleted_file(&BufferFile{ disk_state: DiskStateData{ kind: .new_file } }, deleted, false)
}

fn test_outline_state_retains_invalidated_data_and_returns_repeatable_snapshots() {
	mut buffer := BufferOutlines{ outlines: OutlineState{ kind: .outlines, items: [Outline{ text: 'retained' }] } }
	assert !buffer.should_fetch_outlines()
	buffer.invalidate_outlines()
	assert buffer.should_fetch_outlines() && buffer.outlines.kind == .invalidated
	assert buffer.iter_outlines()[0].text == 'retained'
	assert buffer.iter_outlines()[0].text == 'retained'
	buffer.invalidate_outlines()
	assert buffer.iter_outlines()[0].text == 'retained'
	assert BufferOutlines{}.iter_outlines().len == 0
}

fn test_well_formed_outlines_reject_wrong_order_crossing_siblings_and_reversed_ranges() {
	valid := [model_test_outline(0, 0, 20, 0, false), model_test_outline(1, 1, 5, 1, false),
		model_test_outline(2, 5, 10, 1, false), model_test_outline(3, 20, 30, 0, false)]
	assert BufferOutlines.outlines_are_well_formed(&valid)
	unsorted := [model_test_outline(0, 5, 10, 0, false), model_test_outline(1, 0, 3, 0, false)]
	assert !BufferOutlines.outlines_are_well_formed(&unsorted)
	crossing := [model_test_outline(0, 0, 10, 0, false), model_test_outline(1, 5, 15, 1, false)]
	assert !BufferOutlines.outlines_are_well_formed(&crossing)
	siblings := [model_test_outline(0, 0, 10, 0, false), model_test_outline(1, 5, 15, 0, false)]
	assert !BufferOutlines.outlines_are_well_formed(&siblings)
	reversed := [model_test_outline(0, 10, 5, 0, false)]
	assert !BufferOutlines.outlines_are_well_formed(&reversed)
}

fn test_cache_owner_prefers_last_expanded_intersecting_excerpt() {
	outlines := [model_test_outline(0, 3, 9, 0, false), model_test_outline(1, 10, 11, 0, false),
		model_test_outline(2, 21, 23, 0, false)]
	mut excerpts := [
		ExcerptOutlines{ ranked_range: OffsetRange{ start: 0, end: 10 }, expanded: true },
		ExcerptOutlines{ ranked_range: OffsetRange{ start: 5, end: 12 }, expanded: true },
		ExcerptOutlines{ ranked_range: OffsetRange{ start: 0, end: 30 }, expanded: false },
	]
	BufferOutlines.assign_outline_cache_owners(&outlines, mut excerpts)
	assert excerpts[0].children_to_cache.len == 0
	assert excerpts[1].children_to_cache == [0, 1]
	assert excerpts[2].children_to_cache.len == 0
	mut minimums := map[int]int{}
	BufferOutlines.insert_outline_prefix_minimum(mut minimums, 3, 8)
	BufferOutlines.insert_outline_prefix_minimum(mut minimums, 5, 6)
	BufferOutlines.insert_outline_prefix_minimum(mut minimums, 4, 4)
	assert minimums == {
		3: 8
		4: 4
	}
	BufferOutlines.insert_outline_prefix_minimum(mut minimums, 6, 5)
	assert minimums == {
		3: 8
		4: 4
	}
}

fn test_nested_collection_preserves_endpoint_overlap_and_collapsed_descendants() {
	outlines := [model_test_outline(0, 0, 10, 0, true), model_test_outline(1, 1, 5, 1, false),
		model_test_outline(2, 5, 8, 1, false), model_test_outline(3, 10, 20, 0, false)]
	mut excerpts := [
		ExcerptOutlines{ ranked_range: OffsetRange{ start: 1, end: 5 }, expanded: true },
		ExcerptOutlines{ ranked_range: OffsetRange{ start: 10, end: 20 }, expanded: true },
	]
	mut children := map[string]bool{}
	BufferOutlines.assign_outline_cache_owners(&outlines, mut excerpts)
	BufferOutlines.collect_nested_outlines(&outlines, mut excerpts, mut children)
	assert excerpts[0].visible.map(it.text) == ['0']
	assert excerpts[1].visible.map(it.text) == ['0', '3']
	// Outline zero's cache owner is the later endpoint-touching excerpt; its
	// next intersecting outline is a sibling, rather than the hidden child.
	assert children[outline_child_key(outlines[0].outline.range, 0)] == false
	assert children[outline_child_key(outlines[1].outline.range, 1)] == false
}

fn test_overlapping_segment_tree_matches_independent_interval_scan() {
	for seed in 0 .. 48 {
		mut outlines := []IndexedOutline{}
		for index in 0 .. 9 {
			start := (index * 7 + seed * 3) % 23
			end := start + (index * 3 + seed) % 13
			outlines << model_test_outline(index, start, end, (index + seed) % 4, (index + seed) % 3 == 0)
		}
		mut excerpts := [
			ExcerptOutlines{ ranked_range: OffsetRange{ start: 0, end: 9 }, expanded: true },
			ExcerptOutlines{ ranked_range: OffsetRange{ start: 7, end: 18 }, expanded: true },
			ExcerptOutlines{ ranked_range: OffsetRange{ start: 16, end: 30 }, expanded: true },
		]
		BufferOutlines.assign_outline_cache_owners(&outlines, mut excerpts)
		mut children := map[string]bool{}
		BufferOutlines.collect_overlapping_outlines(&outlines, mut excerpts, mut children)
		for excerpt_index, excerpt in excerpts {
			mut matching := []int{}
			for index, outline in outlines {
				if outline.ranked_range.start <= excerpt.ranked_range.end && outline.ranked_range.end >= excerpt.ranked_range.start {
					matching << index
				}
			}
			mut ancestor := -1
			mut expected := []string{}
			for index in matching {
				outline := outlines[index].clone()
				if ancestor >= 0 && outline.outline.depth > outlines[ancestor].outline.depth && outline.ranked_range.start >= outlines[ancestor].ranked_range.start && outline.ranked_range.start < outlines[ancestor].ranked_range.end {
					continue
				}
				expected << outline.outline.text.clone()
				ancestor = if outline.collapsed { index } else { -1 }
			}
			assert excerpt.visible.map(it.text) == expected
			for position, index in matching {
				mut owner := -1
				for candidate, next_excerpt in excerpts {
					if next_excerpt.expanded && outlines[index].ranked_range.start <= next_excerpt.ranked_range.end && outlines[index].ranked_range.end >= next_excerpt.ranked_range.start {
						owner = candidate
					}
				}
				if owner == excerpt_index {
					expected_child := position + 1 < matching.len && outlines[matching[position + 1]].outline.depth > outlines[index].outline.depth
					key := outlines[index].model_test_children_key()
					assert key in children
					assert children[key] == expected_child
				}
			}
		}
	}
}

// Fixtures explicitly provide native identities and their captured projections.
// Production snapshot code never infers these IDs from offsets.
fn model_test_snapshot(text string) MultiBufferSnapshot {
	mut snapshot := MultiBufferSnapshot{ id: 9, snapshot_id: 17, text: text.clone() }
	mut row := 0
	mut column := 0
	for offset in 0 .. text.len + 1 {
		if offset == text.len || (text[offset] & 0xc0) != 0x80 {
			before := Anchor{ id: u64(offset * 2 + 1), buffer_id: 1, excerpt_id: 4 }
			after := Anchor{ id: u64(offset * 2 + 2), buffer_id: 1, excerpt_id: 4 }
			position := AnchorPosition{ offset: offset, point: TextPoint{ row: row, column: column }, order: offset }
			snapshot.anchors_before[offset] = before
			snapshot.anchors_after[offset] = after
			snapshot.anchor_positions[before.key()] = position
			snapshot.anchor_positions[after.key()] = position
		}
		if offset < text.len {
			if text[offset] == 10 {
				row++
				column = 0
			} else {
				column++
			}
		}
	}
	return snapshot
}

fn model_test_match(snapshot &MultiBufferSnapshot, start int, end int) AnchorRange {
	return AnchorRange{ start: snapshot.anchor_at_offset(start, .right) or { panic(err) }, end: snapshot.anchor_at_offset(end, .left) or { panic(err) } }
}

fn test_search_context_uses_utf8_byte_columns_and_exact_anchor_bias() ! {
	snapshot := model_test_snapshot('x'.repeat(50) + 'match' + 'y'.repeat(50))
	data := SearchData.new(model_test_match(&snapshot, 50, 55), &snapshot)!
	assert data.truncated_left && data.truncated_right
	assert data.context_text == 'x'.repeat(40) + 'match' + 'y'.repeat(40)
	assert data.search_match_indices == [OffsetRange{ start: 40, end: 45 }]
	assert data.context_range.start == snapshot.anchor_at_offset(10, .right)!
	assert data.context_range.end == snapshot.anchor_at_offset(95, .left)!
	empty_snapshot := model_test_snapshot('')
	empty := SearchData.new(AnchorRange{ start: empty_snapshot.anchor_at_offset(0, .left)!, end: empty_snapshot.anchor_at_offset(0, .left)! }, &empty_snapshot)!
	assert empty.context_text == '' && empty.context_range.start == empty.context_range.end
}

fn test_search_context_unicode_whitespace_and_extended_border_rules() ! {
	fuzzy := StringMatch{ text: 'aé中z', positions: [0, 1, 6] }
	assert fuzzy.ranges() == [OffsetRange{ start: 0, end: 3 }, OffsetRange{ start: 6, end: 7 }]
	assert StringMatch{ text: 'aé中z', positions: [1, 3] }.ranges() == [OffsetRange{ start: 1, end: 6 }]
	assert fuzzy.char_len_at_index(4) == none
	assert fuzzy.char_len_at_index(7) == none
	assert StringMatch{}.ranges().len == 0
	snapshot := model_test_snapshot('\u00a0\u2003 match\nnext')
	data := SearchData.new(model_test_match(&snapshot, 6, 11), &snapshot)!
	assert data.context_text == 'match'
	assert data.search_match_indices == [OffsetRange{ start: 0, end: 5 }]
	assert !data.truncated_left && !data.truncated_right
	// The source checks the character at the *extended* right border. If
	// exactly one extra character remains, that point is EOF: no ellipsis.
	border := model_test_snapshot('match' + 'x'.repeat(41))
	border_data := SearchData.new(model_test_match(&border, 0, 5), &border)!
	assert !border_data.truncated_right
}

fn test_search_cache_reuse_highlight_clipping_and_coalesced_notifications() ! {
	mut cx := OutlineContext{}
	mut window := Window{}
	mut snapshot := model_test_snapshot('match rest')
	match_range := model_test_match(&snapshot, 0, 5)
	data := SearchData.new(match_range, &snapshot)!
	start := snapshot.anchor_offset(data.context_range.start)!
	end := snapshot.anchor_offset(data.context_range.end)!
	snapshot.chunks_by_range['${start}:${end}'] = [TextChunk{ text: 'match restEXCESS', syntax_highlight_id: u32(3) }]
	mut state := SearchState.new(.buffer, 'match', map[string]u64{}, [match_range], {
		u32(3): HighlightStyle{ id: 3, payload: 'native-style' }
	}, mut window, mut cx)
	id := state.matches[0].render_data_id
	assert state.enqueue_highlight(snapshot.clone(), match_range, id)
	assert state.enqueue_highlight(snapshot.clone(), match_range, id)
	assert state.advance_highlights(mut cx)!
	assert cx.effects.filter(it.kind == 'notify').len == 1
	assert (cx.search_cache.data(id) or { panic('missing data') }).context_text == 'match rest'
	assert (cx.search_cache.data(id) or { panic('missing repeated data') }).context_text == 'match rest'
	highlights := cx.search_cache.highlights(id) or { panic('missing highlights') }
	assert highlights.len == 1 && highlights[0].range == OffsetRange{ start: 0, end: 10 }
	assert (cx.search_cache.highlights(id) or { panic('missing repeated highlights') })[0].style.payload == 'native-style'
	mut next := SearchState.new(.buffer, 'match', {
		match_range.key(): id
	}, [match_range], map[u32]HighlightStyle{}, mut window, mut cx)
	assert next.matches[0].render_data_id == id
	assert next.enqueue_highlight(snapshot, match_range, id)
	assert next.advance_highlights(mut cx)!
	assert cx.effects.filter(it.kind == 'notify').len == 1
}

fn test_search_snapshot_resolution_waits_for_native_data_and_rejects_wrong_generation() ! {
	mut cx := OutlineContext{}
	mut window := Window{}
	mut complete := model_test_snapshot('match')
	range := model_test_match(&complete, 0, 5)
	complete.chunks_by_range['0:5'] = [TextChunk{ text: 'match' }]
	mut state := SearchState.new(.project, 'match', map[string]u64{}, [range], map[u32]HighlightStyle{}, mut window, mut cx)
	id := state.matches[0].render_data_id
	assert state.enqueue_highlight(MultiBufferSnapshot{ id: 9, snapshot_id: 17, text: 'match' }, range, id)
	assert !state.advance_highlights(mut cx)!
	assert cx.search_cache.data(id) == none
	assert cx.requests.len == 1 && state.highlight_queue.len == 1
	waiting := state.highlight_waiting or { panic('missing pending resolution') }
	cx.complete(waiting, HostReply{ payload: json2.encode(NativeSearchSnapshotResult{ snapshot: complete.clone() }) })
	assert state.advance_highlights(mut cx)!
	assert (cx.search_cache.data(id) or { panic('missing completed data') }).context_text == 'match'
	mut wrong := SearchState.new(.project, 'new', map[string]u64{}, [range], map[u32]HighlightStyle{}, mut window, mut cx)
	assert wrong.enqueue_highlight(MultiBufferSnapshot{ id: 9, snapshot_id: 17, text: 'match' }, range, wrong.matches[0].render_data_id)
	assert !wrong.advance_highlights(mut cx)!
	wrong_wait := wrong.highlight_waiting or { panic('missing second resolution') }
	complete.snapshot_id = 18
	cx.complete(wrong_wait, HostReply{ payload: json2.encode(NativeSearchSnapshotResult{ snapshot: complete }) })
	if _ := wrong.advance_highlights(mut cx) {
		assert false
	} else {
		assert err.msg().contains('snapshot identity')
	}
	assert wrong.closed
	assert !wrong.advance_highlights(mut cx)!
	mut malformed := model_test_snapshot('match')
	malformed.chunks_by_range['0:5'] = [TextChunk{ text: 'WRONG' }]
	mut invalid := SearchState.new(.project, 'match', map[string]u64{}, [range], map[u32]HighlightStyle{}, mut window, mut cx)
	assert invalid.enqueue_highlight(malformed, range, invalid.matches[0].render_data_id)
	if _ := invalid.advance_highlights(mut cx) {
		assert false
	} else {
		assert err.msg().contains('does not match')
	}
	assert invalid.closed && invalid.highlight_queue.len == 0
	assert !invalid.advance_highlights(mut cx)!
}
