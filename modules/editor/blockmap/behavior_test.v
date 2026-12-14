// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module blockmap

import modules.text.multibuffer

fn fixture_snapshot(texts []string, singleton bool) WrapSnapshot {
	mut snapshot := multibuffer.MultiBufferSnapshot{ show_headers: true, singleton: singleton, show_deleted_hunks: true }
	mut summary := multibuffer.MBTextSummary{}
	for index, text in texts {
		id := u64(index + 1)
		buffer := multibuffer.BufferSnapshot{ id: id, text: text.clone() }
		path := multibuffer.path_key_sorted(u64(index))
		range := multibuffer.excerpt_range(multibuffer.TextAnchorRange{ start: buffer.anchor_before(0), end: buffer.anchor_after(buffer.len()) })
		excerpt := multibuffer.new_excerpt(path.clone(), u64(index), &buffer, range, index + 1 < texts.len)
		snapshot.path_keys << path.clone()
		snapshot.excerpts << excerpt.clone()
		snapshot.buffers.insert(id, multibuffer.BufferStateSnapshot{ path_key: path.clone(), path_key_index: u64(index), buffer_snapshot: buffer.clone() })
		summary.add_assign(excerpt.summary().text)
	}
	snapshot.diff_transforms = [multibuffer.DiffTransform{ text_summary: summary }]
	return unwrapped_snapshot(snapshot)
}

fn property(snapshot &WrapSnapshot, kind PlacementKind, start int, end int, height ?int, priority u64) BlockProperties {
	return BlockProperties{
		placement: BlockPlacement[multibuffer.Anchor]{ kind: kind, first: snapshot.buffer.anchor_after(start), last: snapshot.buffer.anchor_before(end) }
		height:    height
		priority:  priority
		render:    new_renderer(RenderResource{ callback: empty_renderer })
	}
}

fn add_blocks(mut block_map BlockMap, blocks []BlockProperties) []u64 {
	wrap := block_map.wrap_snapshot.clone()
	mut writer := block_map.write(wrap, []RowEdit{}, none)
	return writer.insert(blocks)
}

fn remove_blocks(mut block_map BlockMap, ids []u64) {
	wrap := block_map.wrap_snapshot.clone()
	mut writer := block_map.write(wrap, []RowEdit{}, none)
	writer.remove(ids)
}

fn resize_blocks(mut block_map BlockMap, heights map[u64]int) {
	wrap := block_map.wrap_snapshot.clone()
	mut writer := block_map.write(wrap, []RowEdit{}, none)
	writer.resize(heights)
}

fn rendered_text(snapshot &BlockSnapshot, masked bool) string {
	highlights := Highlights{}
	mut chunks := snapshot.chunks(RowRange{ end: snapshot.max_point().row + 1 }, multibuffer.LanguageAwareStyling{}, masked, &highlights)
	mut text := ''
	for {
		chunk := chunks.next() or { break }
		text += chunk.text
	}
	return text
}

fn test_placement_borrows_mapping_and_tie_breaks() {
	placement := BlockPlacement[int]{ kind: .replace, first: 1, last: 4 }
	borrowed := placement.as_ref()
	assert *borrowed.first == 1 && *borrowed.last == 4
	assert placement.tie_break() == 0
	mapped := placement.map(fn (value int) string { return value.str() })
	assert *mapped.start() == '1' && *mapped.end() == '4'
	wrap := fixture_snapshot(['abc\ndef'], true)
	for kind in [PlacementKind.above, .near, .below] {
		p := property(&wrap, kind, 1, 1, 1, 0)
		rows := placement_to_wrap_row(&p.placement, &wrap) or { panic('placement') }
		assert rows.first == 0 && rows.kind == kind
	}
	empty := property(&wrap, .replace, 2, 2, 1, 0)
	assert placement_to_wrap_row(&empty.placement, &wrap) == none
}

fn test_above_below_zero_height_order_and_text() {
	wrap := fixture_snapshot(['ab\ncd\nef'], true)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	ids := add_blocks(mut block_map, [property(&wrap, .above, 3, 3, 2, 1),
		property(&wrap, .below, 0, 0, 1, 0), property(&wrap, .above, 3, 3, none, 0)])
	snapshot := block_map.snapshot()
	assert rendered_text(&snapshot, false) == 'ab\n\n\n\ncd\nef'
	assert snapshot.row_for_block(ids[1]) or { -1 } == 1
	assert snapshot.row_for_block(ids[2]) or { -1 } == 2
	assert snapshot.row_for_block(ids[0]) or { -1 } == 2
	assert snapshot.to_block_point(WrapPoint{ row: 1, column: 1 }) == BlockPoint{ row: 4, column: 1 }
	assert snapshot.to_wrap_point(BlockPoint{ row: 1 }, .right) == WrapPoint{ row: 0, column: 2 }
	assert snapshot.to_wrap_point(BlockPoint{ row: 3 }, .left) == WrapPoint{ row: 1 }
	blocks := snapshot.blocks_in_range(RowRange{ start: 2, end: 2 })
	assert blocks.len == 1 && blocks[0].block().height() == 0
}

fn test_replacement_merge_and_hidden_blocks() {
	wrap := fixture_snapshot(['aa\nbb\ncc\ndd\nee'], true)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	ids := add_blocks(mut block_map, [property(&wrap, .replace, 3, 7, 1, 0),
		property(&wrap, .replace, 6, 10, 2, 0), property(&wrap, .above, 6, 6, 4, 0)])
	snapshot := block_map.snapshot()
	assert snapshot.has_replacement_blocks()
	assert snapshot.replacement_block_input_range(2) or { RowRange{} } == RowRange{ start: 1, end: 4 }
	assert snapshot.row_for_block(ids[1]) == none
	assert snapshot.row_for_block(ids[2]) == none
	assert rendered_text(&snapshot, false) == 'aa\n\nee'
	assert snapshot.to_block_point(WrapPoint{ row: 3, column: 1 }) == BlockPoint{ row: 1 }
	assert snapshot.to_wrap_point(BlockPoint{ row: 1 }, .left) == WrapPoint{ row: 1 }
	assert snapshot.to_wrap_point(BlockPoint{ row: 1 }, .right) == WrapPoint{ row: 3, column: 2 }
	assert snapshot.clip_point(BlockPoint{ row: 1, column: 1 }, .left) == BlockPoint{ row: 1 }
}

fn test_unicode_longest_rows_and_point_clipping() {
	wrap := fixture_snapshot(['é\naaa\n😀😀'], true)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	_ := add_blocks(mut block_map, [property(&wrap, .above, 3, 3, 2, 0)])
	snapshot := block_map.snapshot()
	assert snapshot.longest_row() == 3
	assert snapshot.longest_row_in_range(RowRange{ start: 4, end: 5 }) == 4
	assert snapshot.line_len(4) == 8
	assert snapshot.clip_point(BlockPoint{ column: 1 }, .left).column == 0
	assert snapshot.clip_point(BlockPoint{ column: 1 }, .right).column == 2
	assert snapshot.clip_point(BlockPoint{ row: 2 }, .left) == BlockPoint{ row: 0, column: 2 }
	assert snapshot.clip_point(BlockPoint{ row: 2 }, .right) == BlockPoint{ row: 3 }
}

fn test_cursor_streaming_and_reset() {
	wrap := fixture_snapshot(['a\nb\nc'], true)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	_ := add_blocks(mut block_map, [property(&wrap, .above, 2, 2, 3, 0)])
	snapshot := block_map.snapshot()
	mut cursor := snapshot.block_point_cursor()
	for row in 0 .. 3 {
		assert cursor.map(WrapPoint{ row: row, column: 1 }) == snapshot.to_block_point(WrapPoint{ row: row, column: 1 })
	}
	cursor.reset()
	assert cursor.map(WrapPoint{}) == BlockPoint{}
}

fn test_resize_and_remove_keep_owned_prior_snapshots() {
	wrap := fixture_snapshot(['abc\ndef'], true)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	ids := add_blocks(mut block_map, [property(&wrap, .above, 4, 4, 1, 0)])
	before := block_map.snapshot()
	resize_blocks(mut block_map, {
		ids[0]: 4
	})
	after := block_map.snapshot()
	assert rendered_text(&before, false) == 'abc\n\ndef'
	assert rendered_text(&after, false) == 'abc\n\n\n\n\ndef'
	remove_blocks(mut block_map, ids.clone())
	assert rendered_text(block_map.snapshot(), false) == 'abc\ndef'
	assert before.block_for_id(BlockId{ kind: .custom, value: ids[0] }) != none
}

fn test_chunk_overflow_and_end_block_newline() {
	wrap := fixture_snapshot(['x'], true)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	_ := add_blocks(mut block_map, [property(&wrap, .below, 0, 0, 300, 0)])
	snapshot := block_map.snapshot()
	assert rendered_text(&snapshot, false) == 'x' + '\n'.repeat(300)
	highlights := Highlights{}
	mut chunks := snapshot.chunks(RowRange{ start: 1, end: 301 }, multibuffer.LanguageAwareStyling{}, false, &highlights)
	assert (chunks.next() or { panic('chunk') }).text.len == 128
	assert (chunks.next() or { panic('chunk') }).text.len == 128
	assert (chunks.next() or { panic('chunk') }).text.len == 43
	assert chunks.next() == none
}

fn test_masking_counts_unicode_scalars_and_offsets_count_bytes() {
	wrap := fixture_snapshot(['é😀'], true)
	block_map := new_block_map(wrap, 2, 1)
	assert rendered_text(block_map.snapshot(), true) == '**'
	text := 'é\n😀\nz'
	row, offset := offset_for_row(&text, 1)
	assert row == 1 && offset == 3
	last_row, last_offset := offset_for_row(&text, 50)
	assert last_row == 2 && last_offset == text.len
}

fn test_row_infos_for_custom_replacements_and_padding() {
	wrap := fixture_snapshot(['aa\nbb\ncc'], true)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	_ := add_blocks(mut block_map, [property(&wrap, .replace, 3, 4, 3, 0)])
	snapshot := block_map.snapshot()
	mut rows := snapshot.row_infos(0)
	assert (rows.next() or { panic('row') }).multibuffer_row == ?int(0)
	assert (rows.next() or { panic('row') }).multibuffer_row == ?int(1)
	assert (rows.next() or { panic('row') }).multibuffer_row == none
	assert (rows.next() or { panic('row') }).multibuffer_row == none
	assert (rows.next() or { panic('row') }).multibuffer_row == ?int(2)
	assert rows.next() == none
}

fn test_header_fold_and_unfold() {
	wrap := fixture_snapshot(['a\nb', 'cd'], false)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	initial := block_map.snapshot()
	assert initial.is_buffer_header_at(0)
	assert initial.sticky_header_excerpt(2.5) != none
	fold_fixture(mut block_map, true, [u64(1)])
	folded := block_map.snapshot()
	assert folded.is_folded_buffer_header(0)
	assert folded.is_line_replaced(0)
	assert folded.sticky_header_excerpt(1.0) == none
	fold_fixture(mut block_map, false, [u64(1)])
	assert rendered_text(block_map.snapshot(), false) == rendered_text(&initial, false)
}

fn (snapshot &BlockSnapshot) is_buffer_header_at(row int) bool {
	blocks := snapshot.blocks_in_range(RowRange{ start: row, end: row + 1 })
	return blocks.len > 0 && blocks[0].block().is_buffer_header()
}

fn fold_fixture(mut block_map BlockMap, fold bool, ids []u64) {
	wrap := block_map.wrap_snapshot.clone()
	mut writer := block_map.write(wrap.clone(), []RowEdit{}, none)
	writer.fold_or_unfold_buffers(fold, ids, &wrap.buffer)
}

fn test_remove_replace_intersections_include_empty_boundary() {
	wrap := fixture_snapshot(['abc\ndef\nghi'], true)
	mut block_map := new_block_map(wrap.clone(), 2, 1)
	ids := add_blocks(mut block_map, [property(&wrap, .replace, 4, 5, 1, 0)])
	remove_range(mut block_map, multibuffer.OffsetRange{ start: 4, end: 4 }, false)
	assert block_map.snapshot().block_for_id(BlockId{ kind: .custom, value: ids[0] }) != none
	remove_range(mut block_map, multibuffer.OffsetRange{ start: 4, end: 4 }, true)
	assert block_map.snapshot().block_for_id(BlockId{ kind: .custom, value: ids[0] }) == none
}

fn remove_range(mut block_map BlockMap, range multibuffer.OffsetRange, inclusive bool) {
	wrap := block_map.wrap_snapshot.clone()
	mut writer := block_map.write(wrap, []RowEdit{}, none)
	writer.remove_intersecting_replace_blocks([range], inclusive)
}

fn test_incremental_eof_edit_and_deferred_change() {
	first := fixture_snapshot(['a\nb'], true)
	mut block_map := new_block_map(first, 2, 1)
	second := fixture_snapshot(['a\nb\nc'], true)
	block_map.update(second, [RowEdit{ old: RowRange{ start: 2, end: 2 }, new: RowRange{ start: 2, end: 3 } }])
	assert rendered_text(block_map.snapshot(), false) == 'a\nb\nc'
	block_map.defer_edits([RowEdit{ old: RowRange{ start: 1, end: 2 }, new: RowRange{ start: 1, end: 2 } }])
	third := fixture_snapshot(['a\nd\nc'], true)
	block_map.update(third, []RowEdit{})
	assert rendered_text(block_map.snapshot(), false) == 'a\nd\nc'
}

fn test_patch_composition_tracks_insertions_and_invalidations() {
	before := [RowEdit{ old: RowRange{ start: 1, end: 1 }, new: RowRange{ start: 1, end: 3 } }]
	after := [RowEdit{ old: RowRange{ start: 4, end: 5 }, new: RowRange{ start: 4, end: 6 } }]
	composed := compose_row_edits(&before, &after)
	assert composed == [
		RowEdit{ old: RowRange{ start: 1, end: 1 }, new: RowRange{ start: 1, end: 3 } },
		RowEdit{ old: RowRange{ start: 2, end: 3 }, new: RowRange{ start: 4, end: 6 } },
	]
}

fn identity_companion_point(context u64, _ u64, _ &multibuffer.MultiBufferSnapshot, _ &multibuffer.MultiBufferSnapshot, point multibuffer.Point) multibuffer.PointRange {
	return multibuffer.PointRange{ start: point, end: if context == 1 {
		point
	} else {
		multibuffer.Point{ row: point.row, column: point.column + 1 }
	} }
}

fn identity_companion_rows(_ u64, _ u64, _ &multibuffer.MultiBufferSnapshot, ours &multibuffer.MultiBufferSnapshot, range multibuffer.PointRange) []CompanionPatch {
	return [CompanionPatch{ edited_range: range, source_excerpt_range: multibuffer.PointRange{ end: ours.max_point() }, target_excerpt_range: multibuffer.PointRange{ end: ours.max_point() } }]
}

fn identity_side(_ u64, _ u64) bool { return true }

fn identity_counterpart(_ u64, _ u64, id u64, _ &multibuffer.MultiBufferSnapshot) ?u64 { return id }

fn fixture_companion(context u64) Companion {
	return Companion{
		context_id:         context
		convert_to:         identity_companion_point
		convert_from:       identity_companion_point
		convert_rows:       identity_companion_rows
		is_rhs:             identity_side
		counterpart_buffer: identity_counterpart
	}
}

fn doubled_make(snapshot &WrapSnapshot, point multibuffer.Point, bias multibuffer.Bias) WrapPoint {
	p := snapshot.buffer.clip_point(point, bias)
	return WrapPoint{ row: p.row * 2, column: p.column }
}

fn test_companion_spacers_calibrate_wrap_row_deltas() {
	ours := fixture_snapshot(['a\nb\nc'], true)
	theirs := WrapSnapshot{ buffer: ours.buffer.clone(), lines: [WrapLine{ text: 'a' }, WrapLine{},
		WrapLine{ text: 'b' }, WrapLine{}, WrapLine{ text: 'c' }], make_wrap: doubled_make, to_buffer: unwrapped_inverse, previous_boundary: unwrapped_previous, next_boundary: unwrapped_next, fold_intersection: unwrapped_fold, styled_chunks: unwrapped_chunks }
	companion := fixture_companion(0)
	block_map := new_block_map(ours.clone(), 2, 1)
	spacers := block_map.spacer_blocks(&ours, &theirs, &companion, 1, multibuffer.Point{}, none)
	assert spacers.len == 2
	assert spacers[0].placement.kind == .above && spacers[0].placement.first == 1 && spacers[0].block.height() == 1
	assert spacers[1].placement.first == 2 && spacers[1].block.height() == 1
	assert spacers[0].block.id() != spacers[1].block.id()
}

fn test_balancing_placement_uses_companion_empty_range_bias() {
	wrap := fixture_snapshot(['abc'], true)
	nonempty := fixture_companion(0)
	empty := fixture_companion(1)
	below := property(&wrap, .below, 0, 0, 2, 5)
	regular := balancing_block(&below, &wrap.buffer, &wrap.buffer, 1, &nonempty) or { panic('balancing block') }
	deleted := balancing_block(&below, &wrap.buffer, &wrap.buffer, 1, &empty) or { panic('balancing block') }
	assert regular.placement.kind == .below
	assert deleted.placement.kind == .above
	assert regular.style == .spacer && regular.height == ?int(2) && regular.priority == 5
	near := property(&wrap, .near, 0, 0, 1, 0)
	assert balancing_block(&near, &wrap.buffer, &wrap.buffer, 1, &empty) == none
}

fn companion_write_sequence(mut ours BlockMap, mut theirs BlockMap, mut companion Companion, our_wrap &WrapSnapshot, their_wrap &WrapSnapshot) {
	empty := []RowEdit{}
	view := companion_view_mut(1, 2, their_wrap, &empty, &their_wrap.buffer, mut companion, mut theirs)
	mut writer := ours.write(our_wrap.clone(), []RowEdit{}, view)
	ids := writer.insert([property(our_wrap, .above, 0, 0, 2, 0)])
	assert ids.len == 1
	writer.resize({
		ids[0]: 4
	})
	// Reuse the same writer after insert: its companion references must remain live.
	assert writer.companion != none
	writer.remove(ids)
}

fn test_companion_writer_propagates_and_retains_its_borrowed_view() {
	our_wrap := fixture_snapshot(['a\nb'], true)
	their_wrap := fixture_snapshot(['a\nb'], true)
	mut ours := new_block_map(our_wrap.clone(), 2, 1)
	mut theirs := new_block_map(their_wrap.clone(), 2, 1)
	mut companion := fixture_companion(0)
	companion_write_sequence(mut ours, mut theirs, mut companion, &our_wrap, &their_wrap)
	assert ours.custom_blocks.len == 0 && theirs.custom_blocks.len == 0
	assert companion.balancing_blocks.len == 0
	assert rendered_text(ours.snapshot(), false) == 'a\nb'
	assert rendered_text(theirs.snapshot(), false) == 'a\nb'
}
