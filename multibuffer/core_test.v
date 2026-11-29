// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

fn core_snapshot(texts []string) MultiBufferSnapshot {
	mut snapshot := MultiBufferSnapshot{ show_headers: true, show_deleted_hunks: true }
	mut summary := MBTextSummary{}
	for index, text in texts {
		id := u64(index + 1)
		buffer := BufferSnapshot{ id: id, text: text.clone() }
		path := path_key_sorted(u64(index))
		range := excerpt_range(TextAnchorRange{ start: buffer.anchor_before(0), end: buffer.anchor_after(buffer.len()) })
		excerpt := new_excerpt(path.clone(), u64(index), &buffer, range, index + 1 < texts.len)
		snapshot.path_keys << path.clone()
		snapshot.excerpts << excerpt.clone()
		snapshot.buffers.insert(id, BufferStateSnapshot{ path_key: path.clone(), path_key_index: u64(index), buffer_snapshot: buffer.clone() })
		summary.add_assign(excerpt.summary().text)
	}
	snapshot.diff_transforms = [DiffTransform{ text_summary: summary }]
	return snapshot
}

fn test_summary_join_uses_character_width_and_longest_row_ties() {
	mut summary := text_summary('é\nab')
	summary.add_assign(text_summary('😀\nc'))
	assert summary == text_summary('é\nab😀\nc')
	assert summary.len == 11
	assert summary.len_utf16 == 8
	assert summary.longest_row == 1 && summary.longest_row_chars == 3
}

fn test_unicode_coordinates_across_excerpts_and_footer() {
	snapshot := core_snapshot(['a😀\nß', 'z'])
	assert snapshot.text() == 'a😀\nß\nz'
	assert snapshot.len() == 10
	assert snapshot.max_point() == Point{ row: 2, column: 1 }
	bytes := [0, 1, 5, 6, 8, 9, 10]
	utf16 := [0, 1, 3, 4, 5, 6, 7]
	points := [Point{}, Point{ column: 1 }, Point{ column: 5 }, Point{ row: 1 },
		Point{ row: 1, column: 2 }, Point{ row: 2 }, Point{ row: 2, column: 1 }]
	for index, offset in bytes {
		assert snapshot.offset_to_point(offset) == points[index]
		assert snapshot.point_to_offset(points[index]) == offset
		assert snapshot.offset_to_offset_utf16(offset) == utf16[index]
		assert snapshot.offset_utf16_to_offset(utf16[index]) == offset
	}
	assert snapshot.clip_offset(3, .left) == 1
	assert snapshot.clip_offset(3, .right) == 5
	assert snapshot.clip_offset_utf16(2, .left) == 1
	assert snapshot.clip_offset_utf16(2, .right) == 3
	assert snapshot.clip_point_utf16(PointUtf16{ column: 2 }, .left) == PointUtf16{ column: 1 }
	assert snapshot.clip_point_utf16(PointUtf16{ column: 2 }, .right) == PointUtf16{ column: 3 }
}

fn test_cursor_empty_last_excerpt_and_eof_keep_buffer_identity() {
	snapshot := core_snapshot(['x', ''])
	assert snapshot.text() == 'x\n'
	mut cursor := snapshot.cursor()
	cursor.seek(snapshot.len())
	region := cursor.region() or { panic('last empty excerpt missing') }
	assert region.buffer_id == 2
	assert region.range == OffsetRange{ start: 2, end: 2 }
	ranges := snapshot.range_to_buffer_ranges(OffsetRange{ start: 2, end: 2 })
	assert ranges.len == 1 && ranges[0].buffer_id == 2 && ranges[0].range == OffsetRange{}
}

fn test_anchor_bias_at_excerpt_footer_and_eof() {
	snapshot := core_snapshot(['ab', 'cd'])
	for offset in 0 .. snapshot.len() + 1 {
		left := snapshot.anchor_before(offset)
		right := snapshot.anchor_after(offset)
		assert left.to_offset(&snapshot) == offset
		assert right.to_offset(&snapshot) == offset
	}
	assert snapshot.anchor_after(snapshot.len()).kind == .max
	assert snapshot.anchor_before(snapshot.len()).kind == .normal
	assert snapshot.anchor_before(3).text_anchor.buffer_id == 2
}

fn test_ordered_anchor_ranges_and_unordered_fallback_match() {
	snapshot := core_snapshot(['abcdef'])
	buffer := snapshot.buffer_for_id(1) or { panic('buffer') }
	first := TextAnchorRange{ start: buffer.anchor_after(1), end: buffer.anchor_before(2) }
	second := TextAnchorRange{ start: buffer.anchor_after(3), end: buffer.anchor_before(5) }
	ordered := snapshot.ordered_buffer_anchor_ranges_to_anchor_ranges([first, second])
	reversed := snapshot.ordered_buffer_anchor_ranges_to_anchor_ranges([second, first])
	assert ordered[0] == reversed[1] && ordered[1] == reversed[0]
	assert ordered[0] or { panic('anchor') } == snapshot.buffer_anchor_range_to_anchor_range(first) or { panic('anchor') }
}

fn test_cross_excerpt_edits_insert_once_and_delete_remaining_buffers() {
	snapshot := core_snapshot(['abc', 'def', 'ghi'])
	edits := convert_edits_to_buffer_edits([EditInput{ range: OffsetRange{ start: 1, end: 10 }, new_text: 'X' }], &snapshot, [?int(7)])
	first := edits[1] or { panic('first') }
	middle := edits[2] or { panic('middle') }
	last := edits[3] or { panic('last') }
	assert first[0].range == OffsetRange{ start: 1, end: 3 } && first[0].is_insertion
	assert middle[0].range == OffsetRange{ start: 0, end: 3 } && !middle[0].is_insertion
	assert last[0].range == OffsetRange{ start: 0, end: 2 } && !last[0].is_insertion
	assert (first[0].original_indent_column or { -1 }) == 7
}

fn test_snapshot_clone_and_status_replacement_are_independent() {
	mut original := core_snapshot(['old'])
	cloned := original.clone()
	state := (original.buffers.snapshots[1] or { panic('state') }).clone()
	original.buffers.insert(1, BufferStateSnapshot{ path_key: state.path_key.clone(), buffer_snapshot: BufferSnapshot{ id: 1, text: 'new' }, status: BufferStatus{ is_dirty: true, has_conflict: true } })
	assert cloned.text() == 'old'
	assert !cloned.is_dirty() && !cloned.has_conflict()
	assert original.is_dirty() && original.has_conflict()
	original.buffers.insert(1, BufferStateSnapshot{ path_key: state.path_key.clone(), buffer_snapshot: BufferSnapshot{ id: 1, text: 'new' } })
	assert original.buffers.status_counts == BufferStatusCounts{}
}

fn deleted_fixture() MultiBufferSnapshot {
	mut snapshot := core_snapshot(['new\nz'])
	buffer := snapshot.buffer_for_id(1) or { panic('buffer') }
	hunk := DiffHunk{ range: PointRange{ end: Point{ row: 1 } }, buffer_range: TextAnchorRange{ start: buffer.anchor_before(0), end: buffer.anchor_before(4) }, diff_base_byte_range: OffsetRange{ end: 4 }, base_word_diffs: [OffsetRange{ end: 3 }], buffer_word_diffs: [TextAnchorRange{ start: buffer.anchor_after(0), end: buffer.anchor_before(3) }] }
	snapshot.diffs = [DiffStateSnapshot{ buffer_id: 1, diff: BufferDiffSnapshot{ id: 9, buffer_id: 1, base_text: BufferSnapshot{ id: 8, text: 'old\n' }, hunks: [hunk.clone()], added_rows: 1, removed_rows: 1 } }]
	sync_diff_transforms(mut snapshot, [TextEdit{ old: OffsetRange{ end: 5 }, new: OffsetRange{ end: 5 } }], DiffChangeKind{ kind: .expand_or_collapse_hunks, expand: true })
	return snapshot
}

fn test_deleted_hunks_resolve_both_biases_and_diff_base_anchors() {
	snapshot := deleted_fixture()
	assert snapshot.text() == 'old\nnew\nz'
	assert snapshot.diff_transforms.len == 3
	for offset in 0 .. snapshot.len() + 1 {
		left := snapshot.anchor_before(offset)
		right := snapshot.anchor_after(offset)
		assert left.to_offset(&snapshot) == offset, 'left offset ${offset}'
		assert right.to_offset(&snapshot) == offset, 'right offset ${offset}'
	}
	for _ in 0 .. 3 {
		anchor := snapshot.anchor_before(1)
		assert anchor.diff_base_anchor != none
		assert anchor.to_offset(&snapshot) == 1
	}
	assert snapshot.point_to_buffer_offset(1) or { panic('position') } == BufferPosition{ buffer_id: 8, offset: 1 }
}

fn test_diff_collapse_removes_deleted_text_and_preserves_input() {
	mut snapshot := deleted_fixture()
	edits := sync_diff_transforms(mut snapshot, [TextEdit{ old: OffsetRange{ end: 4 }, new: OffsetRange{ end: 4 } }], DiffChangeKind{ kind: .expand_or_collapse_hunks, expand: false })
	assert snapshot.text() == 'new\nz'
	assert edits.len == 1 && edits[0].old.end - edits[0].new.end == 4
	assert snapshot.diff_transforms.len == 1
}

fn test_boundary_scan_skips_transform_starts_inside_excerpt() {
	snapshot := deleted_fixture()
	boundaries := snapshot.excerpt_boundaries_in_range(ExcerptBounds{ start: 4, end: 9, inclusive_end: true })
	assert boundaries.len == 0
	all := snapshot.excerpt_boundaries_in_range(ExcerptBounds{ end: 9, inclusive_end: true })
	assert all.len == 1 && all[0].row == 0
}

fn test_range_mapping_skips_deleted_hunks_and_keeps_explicit_base_ids() {
	snapshot := deleted_fixture()
	main := snapshot.range_to_buffer_ranges(OffsetRange{ end: 9 })
	assert main.len == 1 && main[0].buffer_id == 1 && main[0].range == OffsetRange{ end: 5 }
	all := snapshot.range_to_buffer_ranges_with_deleted_hunks(OffsetRange{ end: 9 })
	assert all.len >= 2 && all[0].buffer_id == 8 && all[0].deleted_hunk_anchor != none
}

fn test_row_iterator_empty_footer_and_expand_flags() {
	empty := core_snapshot([]string{})
	mut rows := empty.row_infos(0)
	row := rows.next() or { panic('empty row') }
	assert row.buffer_id == none && (row.buffer_row or { -1 }) == 0
	assert rows.next() == none
	snapshot := core_snapshot(['x', 'y\n'])
	mut nonempty := snapshot.row_infos(0)
	mut count := 0
	for {
		nonempty.next() or { break }
		count++
	}
	assert count == 3
}

fn test_text_chunk_and_byte_read_streams_cross_boundaries() {
	snapshot := core_snapshot(['a😀', 'z'])
	assert snapshot.contains_str_at(1, '😀\nz')
	assert !snapshot.contains_str_at(2, '😀')
	mut bytes := snapshot.bytes_in_range(OffsetRange{ end: snapshot.len() })
	mut out := []u8{}
	mut destination := []u8{len: 2}
	for {
		count := bytes.read(mut destination)
		if count == 0 { break }
		out << destination[..count]
	}
	assert out.bytestr() == 'a😀\nz'
	assert snapshot.reversed_chars_at(snapshot.len()) == [`z`, `\n`, `😀`, `a`]
}

fn test_content_title_collapses_unicode_whitespace_and_truncates_at_forty_chars() {
	buffer := BufferSnapshot{ id: 1, text: ' \n\tA\u00a0\u00a0B  C\nrest' }
	assert buffer_content_title(&buffer) or { panic('title') } == 'A B C'
	long := BufferSnapshot{ id: 2, text: 'é'.repeat(50) }
	assert (buffer_content_title(&long) or { panic('title') }).runes().len == 40
}

fn test_runtime_release_invalidates_weak_owner_and_subscriptions() {
	mut runtime := Runtime{}
	mut buffer := new_multibuffer_with_snapshot(.read_write, core_snapshot(['x']), mut runtime)
	weak := buffer.weak(&runtime)
	subscription := buffer.subscribe(mut runtime)
	assert runtime.owner_alive(weak) && subscription in runtime.topics
	buffer.release(mut runtime)
	assert !runtime.owner_alive(weak) && subscription !in runtime.topics
	assert runtime.upgrade(weak) == none
}

fn test_owned_constructor_preserves_immutable_snapshot_option_fields() {
	mut runtime := Runtime{}
	snapshot := deleted_fixture()
	mut buffer := new_multibuffer_with_snapshot(.read_write, snapshot.clone(), mut runtime)
	buffer.with_title('mine')
	for _ in 0 .. 3 {
		assert buffer.explicit_title() or { panic('title') } == 'mine'
		assert buffer.read().diff_transforms[1].inserted_hunk_info != none
		assert buffer.read().text() == 'old\nnew\nz'
	}
	buffer.release(mut runtime)
}

fn test_sampler_constructor_validation_does_not_call_native_rng() {
	if _ := new_offset_sampler(MultiBufferOffset{ value: 3 }, MultiBufferOffset{ value: 3 }) {
		assert false
	}
	inclusive := new_inclusive_offset_sampler(MultiBufferOffset{ value: 3 }, MultiBufferOffset{ value: 3 }) or { panic(err) }
	assert inclusive.sample(fn (low int, high int, inclusive bool) int {
		assert inclusive && low == high
		return low
	}).value == 3
}

fn native_request_fixture(request NativeRequest) !NativeReply {
	assert request.buffer_id == 1
	return NativeReply{ completed: true }
}

fn fixture_multibuffer(mut runtime Runtime) MultiBuffer {
	mut buffer := new_multibuffer_with_snapshot(.read_write, core_snapshot(['abcdef']), mut runtime)
	runtime.supply_buffer_snapshot(BufferSnapshot{ id: 1, text: 'abcdef' }) or { panic(err) }
	buffer.buffers[1] = BufferState{ buffer: runtime.retain(1, .buffer) }
	return buffer
}

fn test_edit_request_coalescing_and_native_phase_order() {
	mut runtime := Runtime{ native: native_request_fixture }
	mut buffer := fixture_multibuffer(mut runtime)
	buffer.edit([EditInput{ range: OffsetRange{ start: 1, end: 2 }, new_text: 'A' },
		EditInput{ range: OffsetRange{ start: 2, end: 3 }, new_text: 'B' }], AutoindentMode{
		kind:                    .block
		original_indent_columns: [
			?int(4)
			?int(5),
		]
	}, mut runtime) or { panic(err) }
	assert runtime.requests.len == 2
	assert runtime.requests[0].edits.len == 0
	assert runtime.requests[1].operation == .edit && runtime.requests[1].edits.len == 1
	assert runtime.requests[1].edits[0].text == 'AB'
	assert runtime.requests[1].edits[0].range.start.offset == 1 && runtime.requests[1].edits[0].range.end.offset == 3
	assert (runtime.requests[1].autoindent_mode.original_indent_columns[0] or { -1 }) == 4
	assert runtime.events.last().kind == .buffers_edited
	buffer.release(mut runtime)
}

fn test_noncoalescing_edits_keep_adjacent_insertions_and_operation() {
	mut runtime := Runtime{ native: native_request_fixture }
	mut buffer := fixture_multibuffer(mut runtime)
	buffer.edit_non_coalesce([
		EditInput{ range: OffsetRange{ start: 1, end: 2 }, new_text: 'A' },
		EditInput{ range: OffsetRange{ start: 2, end: 3 }, new_text: 'B' },
	], AutoindentMode{}, mut runtime) or { panic(err) }
	assert runtime.requests[1].operation == .edit_non_coalesce
	assert runtime.requests[1].edits.len == 2
	buffer.release(mut runtime)
}

fn edit_history_fixture(buffer &BufferSnapshot, version u64, range TextAnchorRange) []TextEdit {
	assert buffer.id == 1 && version == 0 && range.start.offset == 0 && range.end.offset == 6
	return [TextEdit{ old: OffsetRange{ start: 2, end: 2 }, new: OffsetRange{ start: 2, end: 3 } }]
}

fn test_sync_refreshes_anchors_and_publishes_native_buffer_edit_coordinates() {
	mut runtime := Runtime{}
	mut buffer := fixture_multibuffer(mut runtime)
	subscription := buffer.subscribe(mut runtime)
	old_anchor := buffer.read().anchor_before(3)
	runtime.supply_buffer_snapshot(BufferSnapshot{ id: 1, text: 'abXcdef', version: 1, status: BufferStatus{ is_dirty: true }, revisions: [BufferRevision{ version: 1, edits: [TextEdit{ old: OffsetRange{ start: 2, end: 2 }, new: OffsetRange{ start: 2, end: 3 } }] }], edits_since_provider: edit_history_fixture }) or { panic(err) }
	buffer.record_buffer_change(1)
	snapshot := buffer.snapshot(mut runtime)
	assert snapshot.text() == 'abXcdef'
	assert old_anchor.to_offset(&snapshot) == 4
	assert snapshot.is_dirty()
	assert runtime.consume_edits(subscription) == [TextEdit{ old: OffsetRange{ start: 2, end: 2 }, new: OffsetRange{ start: 2, end: 3 } }]
	assert buffer.snapshot(mut runtime).text() == 'abXcdef'
	buffer.release(mut runtime)
}

fn test_retained_getter_lease_survives_owner_and_cannot_release_twice() {
	mut runtime := Runtime{}
	mut buffer := fixture_multibuffer(mut runtime)
	handle := buffer.buffer(1, mut runtime) or { panic('handle') }
	weak := handle.downgrade()
	buffer.release(mut runtime)
	upgraded := runtime.upgrade(weak) or { panic('retained buffer should survive owner') }
	runtime.release(handle)
	runtime.release(handle)
	assert (runtime.references[handle_key(1, .buffer)] or { 0 }) == 1
	runtime.release(upgraded)
	assert runtime.upgrade(weak) == none
}

fn test_anchor_wait_retains_until_completion_and_preserves_failure_option() {
	mut runtime := Runtime{ native: native_request_fixture }
	mut buffer := fixture_multibuffer(mut runtime)
	anchor := buffer.read().anchor_before(2)
	mut wait := buffer.wait_for_anchors([anchor], mut runtime) or { panic(err) }
	buffer.release(mut runtime)
	assert (runtime.references[handle_key(1, .buffer)] or { 0 }) == 1
	assert wait.poll(mut runtime) or { panic(err) }
	assert (runtime.references[handle_key(1, .buffer)] or { 0 }) == 0
	assert wait.poll(mut runtime) or { panic(err) }
}

fn test_reversed_partial_read_preserves_pinned_source_prefix_copy_behavior() {
	snapshot := core_snapshot(['abcd'])
	mut reader := snapshot.reversed_bytes_in_range(OffsetRange{ end: 4 })
	mut bytes := []u8{len: 2}
	assert reader.read(mut bytes) == 2 && bytes.clone().bytestr() == 'ba'
	assert reader.read(mut bytes) == 2 && bytes.clone().bytestr() == 'ba'
}

struct TraceCollector {
mut:
	events []TraceEvent
}

fn test_missing_boundary_diagnostic_preserves_sorted_ids_and_adjacent_deduplication() {
	mut snapshot := core_snapshot(['a', 'b'])
	excerpts := snapshot.excerpts.clone()
	snapshot.excerpts = [excerpts[0].clone(), excerpts[0].clone(), excerpts[1].clone(),
		excerpts[0].clone()]
	first := (snapshot.buffers.snapshots[1] or { panic('first') }).clone()
	second := (snapshot.buffers.snapshots[2] or { panic('second') }).clone()
	snapshot.buffers.snapshots = {
		u64(2): second.clone()
		u64(1): first.clone()
	}
	boundary := ExcerptBoundaryInfo{ start_anchor: Anchor{ path: 7 }, range: ExcerptRange{ context: TextAnchorRange{ start: TextAnchor{ buffer_id: 9 } } } }
	message := boundary.missing_buffer_message(&snapshot)
	assert message.contains('sought buffer 9 at path index Some(7)')
	assert message.contains('buffers present (id, path index): [(1, 0), (2, 1)]')
	assert message.contains('excerpts present (buffer id, anchor buffer id, path index): [(1, 1, 0), (2, 2, 1), (1, 1, 0)]')
}

fn partial_trace_snapshot(inverted bool) MultiBufferSnapshot {
	mut snapshot := core_snapshot(['abcdef'])
	buffer := snapshot.buffer_for_id(1) or { panic('buffer') }
	range := excerpt_range(TextAnchorRange{ start: buffer.anchor_before(2), end: buffer.anchor_after(6) })
	excerpt := new_excerpt(path_key_sorted(0), 0, buffer, range, false)
	snapshot.excerpts = [excerpt.clone()]
	snapshot.diff_transforms = [DiffTransform{ text_summary: excerpt.text_summary }]
	main := BufferSnapshot{ id: if inverted { u64(2) } else { u64(1) }, text: 'abcdef' }
	hunk := DiffHunk{ buffer_range: TextAnchorRange{ start: main.anchor_before(1), end: main.anchor_before(4) }, diff_base_byte_range: OffsetRange{ start: 1, end: 4 } }
	snapshot.diffs = [DiffStateSnapshot{
		buffer_id:   1
		diff:        BufferDiffSnapshot{
			id:        9
			buffer_id: 1
			base_text: BufferSnapshot{
				id:   if inverted {
					u64(1)
				} else {
					u64(8)
				}
				text: 'abcdef'
			}
			hunks:     [hunk]
		}
		main_buffer: if inverted {
			?BufferSnapshot(main.clone())
		} else {
			none
		}
	}]
	return snapshot
}

fn test_trace_sink_preserves_all_production_sites_and_snapshot_clone() {
	mut collector := &TraceCollector{}
	mut snapshot := deleted_fixture()
	snapshot.trace_sink = fn [mut collector] (event TraceEvent) {
		collector.events << event.clone()
	}
	for _ in 0 .. 2 {
		sync_diff_transforms(mut snapshot, [TextEdit{ old: OffsetRange{ end: 5 }, new: OffsetRange{ end: 5 } }], DiffChangeKind{ kind: .expand_or_collapse_hunks, expand: true })
	}
	mut cloned := snapshot.clone()
	sync_diff_transforms(mut cloned, [TextEdit{ old: OffsetRange{ end: 5 }, new: OffsetRange{ end: 5 } }], DiffChangeKind{ kind: .expand_or_collapse_hunks, expand: true })
	for inverted in [false, true] {
		mut partial := partial_trace_snapshot(inverted)
		partial.trace_sink = fn [mut collector] (event TraceEvent) {
			collector.events << event.clone()
		}
		sync_diff_transforms(mut partial, [TextEdit{ old: OffsetRange{ end: 4 }, new: OffsetRange{ end: 4 } }], DiffChangeKind{ kind: .expand_or_collapse_hunks, expand: true })
	}
	mut sites := map[int]int{}
	for event in collector.events {
		sites[event.source_line]++
		match event.kind {
			.recompute_diff_transform {
				assert event.old_range == event.new_range
			}
			.previously_expanded_hunk {
				assert event.input_offset == 0
			}
			.expand_hunk {
				assert event.hunk_range == OffsetRange{ end: 4 }
			}
			.skip_hunk_before_excerpt {
				assert event.message == 'skipping hunk that starts before excerpt'
			}
		}
	}
	assert sites[2902] == 5
	assert sites[2911] >= 3
	assert sites[2959] == 1 && sites[2994] == 1 && sites[3040] == 3
}
