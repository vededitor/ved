// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiff

__global released = [2048]int{}
__global histogram_calls = 0
__global word_calls = 0
__global native_version = u32(0)
__global native_diff_ready = false
__global native_edited_ready = false
__global native_fast_forwards = 0
__global native_line_endings = 0
__global native_fail_poll = false

fn fixture_release(_ NativeKind, id u64) { released[int(id)]++ }

fn fixture_handle(id u64, kind NativeKind) NativeHandle {
	return native_handle(id, kind, fixture_release)
}

fn col(value u32) Point { return Point{ column: value } }

fn cols(start u32, end u32) PointRange { return PointRange{ start: col(start), end: col(end) } }

fn bytes(start u64, end u64) ByteRange { return ByteRange{ start: start, end: end } }

fn fixture_internal(buffer &TextSnapshot, start u64, end u64, base_start u64, base_end u64) InternalHunk {
	return InternalHunk{ buffer_range: AnchorRange{ start: anchor_before(buffer, start), end: anchor_before(buffer, end) }, diff_base_byte_range: bytes(base_start, base_end) }
}

fn fixture_hunk(buffer &TextSnapshot, start u64, end u64, base_start u64, base_end u64, status SecondaryStatus) DiffHunk {
	range := AnchorRange{ start: anchor_before(buffer, start), end: anchor_before(buffer, end) }
	return DiffHunk{ buffer_range: range, range: anchor_range_points(buffer, range), diff_base_byte_range: bytes(base_start, base_end), secondary_status: status }
}

fn fixture_snapshot(buffer &TextSnapshot, base string, exists bool, hunks []InternalHunk) DiffSnapshot {
	return DiffSnapshot{ buffer_snapshot: buffer.clone(), base_text: local_text_snapshot(2, 2, base), base_text_exists: exists, hunks: hunks }
}

fn setting_disabled(_ &OptionalText) !bool { return false }

fn setting_enabled(_ &OptionalText) !bool { return true }

fn fixture_histogram(base &string, buffer &string) !LineChanges {
	histogram_calls++
	if *base == *buffer { return LineChanges{} }
	before := hunk_sink_compute_line_offsets(base)
	after := hunk_sink_compute_line_offsets(buffer)
	return LineChanges{ values: [LineChange{ before: RowRange{ end: u32(before.len - 1) }, after: RowRange{ end: u32(after.len - 1) } }] }
}

fn fixture_words(base &string, buffer &string, options &DiffOptions) !WordDiffs {
	word_calls++
	assert *base == 'old\n' && *buffer == 'new\n'
	assert options.max_word_diff_line_count == 5 && options.max_word_diff_len == 512
	return WordDiffs{ base: [bytes(0, 3)], buffer: [bytes(0, 3)] }
}

fn fixture_adapters() DiffAdapters {
	return DiffAdapters{ word_diff_enabled: setting_disabled, histogram_postprocess_lines: fixture_histogram, word_diff_ranges: fixture_words }
}

fn test_patch_composition_inclusive_positions_and_point_arithmetic() {
	old := patch_new([PointEdit{ old: cols(2, 4), new: cols(2, 4) }])
	new := patch_new([PointEdit{ old: cols(2, 4), new: cols(2, 3) }])
	composed := patch_compose(&old, &new)
	assert composed.edits == [PointEdit{ old: cols(2, 4), new: cols(2, 3) }]
	assert patch_old_to_new(&composed, col(3)) == col(2)
	assert patch_old_to_new(&composed, col(4)) == col(3)
	assert patch_old_to_new(&composed, col(5)) == col(4)
	assert patch_edit_for_old_position(&composed, col(4)).new == cols(2, 3)
	assert patch_edit_for_old_position(&composed, col(5)).new == cols(4, 4)
	assert point_add(Point{ row: 2, column: 7 }, Point{ row: 1, column: 3 }) == Point{ row: 3, column: 3 }
	assert point_sub(Point{ row: 3, column: 3 }, Point{ row: 2, column: 7 }) == Point{ row: 1, column: 3 }
	mut inverted := composed.clone()
	patch_invert(mut inverted)
	assert inverted.edits[0].old == cols(2, 3)
	mut touching := PointPatch{}
	patch_push(mut touching, PointEdit{ old: cols(1, 2), new: cols(1, 3) })
	patch_push(mut touching, PointEdit{ old: cols(2, 4), new: cols(3, 5) })
	assert touching.edits == [PointEdit{ old: cols(1, 4), new: cols(1, 5) }]
}

fn test_snapshot_mapping_prefix_and_absent_base() {
	buffer := local_text_snapshot(1, 1, 'a\nb\nc\nd\ne\n')
	base := local_text_snapshot(2, 2, 'a\nB\nX\nc\nd\n')
	hunks := [
		InternalHunk{ buffer_range: AnchorRange{ start: anchor_before(&buffer, 2), end: anchor_before(&buffer, 4) }, diff_base_byte_range: bytes(2, 6), diff_base_point_range: PointRange{ start: Point{ row: 1 }, end: Point{ row: 3 } } },
		InternalHunk{ buffer_range: AnchorRange{ start: anchor_before(&buffer, 8), end: anchor_before(&buffer, 10) }, diff_base_byte_range: bytes(10, 10), diff_base_point_range: PointRange{ start: Point{ row: 5 }, end: Point{ row: 5 } } },
	]
	snapshot := DiffSnapshot{ hunks: hunks, base_text: base.clone(), base_text_exists: true, buffer_snapshot: buffer.clone() }
	assert snapshot_buffer_point_to_base_text_point(&snapshot, Point{ row: 3 }, &buffer) == Point{ row: 4 }
	assert snapshot_base_text_point_to_buffer_point(&snapshot, Point{ row: 4 }, &buffer) == Point{ row: 3 }
	assert snapshot_buffer_point_to_base_text_range(&snapshot, Point{ row: 1 }, &buffer) == PointRange{ start: Point{ row: 1 }, end: Point{ row: 3 } }
	range := snapshot_base_text_range_for_buffer_range(&snapshot, AnchorRange{ start: anchor_before(&buffer, 2), end: anchor_before(&buffer, 4) }, &buffer)
	assert range == bytes(2, 6)
	assert snapshot_hunk_before_base_text_offset(&snapshot, 9) == 0
	assert snapshot_hunk_before_buffer_anchor(&snapshot, anchor_before(&buffer, 0), &buffer) == -1
	counts := snapshot_changed_row_counts(&snapshot)
	assert counts.added == 2 && counts.removed == 2
	absent := fixture_snapshot(&buffer, '', false, []InternalHunk{})
	assert snapshot_buffer_point_to_base_text_point(&absent, Point{ row: 3 }, &buffer) == Point{}
	assert snapshot_base_text_point_to_buffer_point(&absent, Point{}, &buffer) == text_max_point(&buffer)
}

fn test_hunk_sink_newline_special_case_word_ranges_and_missing_adapter() {
	buffer := local_text_snapshot(1, 1, 'new\n')
	base := local_text_snapshot(2, 2, 'old\n')
	options := DiffOptions{ enabled: true }
	adapters := fixture_adapters()
	before_words := word_calls
	computed := compute_hunks(&base, true, &buffer, &options, &adapters) or { panic(err) }
	assert computed.values.len == 1 && word_calls == before_words + 1
	assert computed.values[0].base_word_diffs == [bytes(0, 3)]
	assert computed.values[0].buffer_word_diffs[0].start.bias == .right
	assert anchor_range_offsets(&buffer, computed.values[0].buffer_word_diffs[0]) == bytes(0, 3)
	line_text := 'a\nb'
	assert hunk_sink_compute_line_offsets(&line_text) == [u64(0), 2, 3]
	newline := local_text_snapshot(3, 3, '\n')
	deleted := compute_hunks(&base, true, &newline, &DiffOptions{}, &DiffAdapters{}) or { panic(err) }
	assert deleted.values.len == 1 && deleted.values[0].diff_base_byte_range == bytes(0, 3)
	assert deleted.values[0].buffer_range.start == deleted.values[0].buffer_range.end
	added := compute_hunks(&base, false, &buffer, &DiffOptions{}, &DiffAdapters{}) or { panic(err) }
	assert anchor_is_min(added.values[0].buffer_range.start) && anchor_is_max(added.values[0].buffer_range.end)
	if _ := compute_hunks(&base, true, &buffer, &DiffOptions{}, &DiffAdapters{}) {
		assert false
	} else {
		assert err.msg().contains('Histogram')
	}
	if _ := build_diff_options(OptionalText{}, OptionalText{}, NativeOwners{}, &DiffAdapters{}) {
		assert false
	} else {
		assert err.msg().contains('LanguageSettings')
	}
}

fn always_edited(_ &TextSnapshot, _ &Version, _ AnchorRange) bool { return true }

fn invalidate_start(snapshot &TextSnapshot, anchor Anchor) bool {
	return local_valid(snapshot, anchor) && anchor.offset != 1
}

fn test_forward_pending_rounding_suppression_and_raw_reverse() {
	buffer := local_text_snapshot(1, 1, 'abc\ndef\n')
	hunk := fixture_internal(&buffer, 0, 2, 0, 2)
	mut snapshot := fixture_snapshot(&buffer, 'old\n', true, [hunk])
	snapshot.pending_hunks = [pending_hunk_new(snapshot.hunks[0].buffer_range, bytes(0, 2), buffer.version.clone(), .set_secondary_status, true)]
	forward := snapshot_hunks(&snapshot, &buffer)
	assert forward.values.len == 1 && forward.values[0].range.end == Point{ row: 1 }
	assert forward.values[0].secondary_status == .secondary_hunk_removal_pending
	reverse := snapshot_hunks_intersecting_range_rev(&snapshot, AnchorRange{ start: min_anchor(1), end: max_anchor(1) }, &buffer)
	assert reverse.values[0].range.end == col(2) && reverse.values[0].secondary_status == .no_secondary_hunk
	snapshot.pending_hunks = [pending_hunk_new(snapshot.hunks[0].buffer_range, bytes(0, 2), buffer.version.clone(), .suppress, false)]
	suppressed := snapshot_hunks(&snapshot, &buffer)
	assert suppressed.values.len == 0
	raw := snapshot_raw_hunks_intersecting_offsets(&snapshot, bytes(0, 8), &buffer)
	assert raw.values.len == 1
	stale := TextSnapshot{ id: 1, buffer_id: 1, text: 'abc\ndef\n', api: TextApi{ has_edits_in_range: always_edited } }
	unsuppressed := snapshot_hunks(&snapshot, &stale)
	assert unsuppressed.values.len == 1 && unsuppressed.values[0].secondary_status == .no_secondary_hunk
	eof := local_text_snapshot(4, 4, 'abc')
	mut eof_snapshot := fixture_snapshot(&eof, 'old', true, [fixture_internal(&eof, 0, 3, 0, 3)])
	eof_snapshot.pending_hunks = [pending_hunk_new(eof_snapshot.hunks[0].buffer_range, bytes(0, 3), eof.version.clone(), .suppress, false)]
	eof_hunks := snapshot_hunks(&eof_snapshot, &eof)
	assert eof_hunks.values.len == 1 && eof_hunks.values[0].range.end == col(3)
}

fn test_secondary_overlap_empty_hunks_invalid_anchors_and_inclusive_filters() {
	buffer := local_text_snapshot(1, 1, 'a\nb\nc\n')
	mut primary := fixture_snapshot(&buffer, 'A\nb\nc\n', true, [fixture_internal(&buffer, 0, 2, 0, 2)])
	secondary := fixture_snapshot(&buffer, 'a\nB\nc\n', true, [fixture_internal(&buffer, 2, 4, 2, 4)])
	primary.secondary_diff = [share_snapshot(secondary)]
	overlap := snapshot_hunks(&primary, &buffer)
	assert overlap.values[0].secondary_status == .overlaps_with_secondary_hunk
	touching := snapshot_hunks_intersecting_range(&primary, AnchorRange{ start: anchor_before(&buffer, 2), end: anchor_after(&buffer, 2) }, &buffer)
	assert touching.values.len == 1
	empty_secondary := fixture_snapshot(&buffer, 'a\nb\nc\n', true, [fixture_internal(&buffer, 0, 0, 0, 0)])
	primary.secondary_diff = [share_snapshot(empty_secondary)]
	empty := snapshot_hunks(&primary, &buffer)
	assert empty.values[0].secondary_status == .no_secondary_hunk
	invalid_buffer := TextSnapshot{ id: 1, buffer_id: 1, text: 'a\nb\nc\n', api: TextApi{ valid: invalidate_start } }
	invalid := fixture_snapshot(&invalid_buffer, 'A\n', true, [fixture_internal(&invalid_buffer, 1, 2, 0, 2)])
	no_hunks := snapshot_hunks(&invalid, &invalid_buffer)
	assert no_hunks.values.len == 0
}

fn test_index_presence_whole_file_and_already_desired_hunks() {
	buffer := local_text_snapshot(1, 1, 'new')
	missing := fixture_snapshot(&buffer, '', false, []InternalHunk{})
	index := fixture_snapshot(&buffer, 'old', true, []InternalHunk{})
	uncreate := snapshot_compute_uncommitted_index_edits(&missing, &index, false, &Hunks{}, &buffer, true)
	assert !uncreate.index.present && uncreate.pending.values.len == 1
	assert uncreate.pending.values[0].diff_base_byte_range == bytes(0, 3)
	created := snapshot_compute_uncommitted_index_edits(&missing, &index, true, &Hunks{}, &buffer, true)
	assert created.index.present && shared_text_copy(&created.index.edits[0].text) == 'new'
	deleted := snapshot_compute_uncommitted_index_edits(&index, &index, true, &Hunks{}, &buffer, false)
	assert !deleted.index.present
	mut desired := Hunks{ values: [fixture_hunk(&buffer, 0, 3, 0, 3, .no_secondary_hunk)] }
	skipped_stage := snapshot_compute_uncommitted_index_edits(&index, &index, true, &desired, &buffer, true)
	assert skipped_stage.index.present && skipped_stage.index.edits.len == 0 && skipped_stage.pending.values.len == 0
	desired = Hunks{ values: [fixture_hunk(&buffer, 0, 3, 0, 3, .has_secondary_hunk)] }
	skipped_unstage := snapshot_compute_uncommitted_index_edits(&index, &index, false, &desired, &buffer, true)
	assert skipped_unstage.index.present && skipped_unstage.index.edits.len == 0
	mut staged_diff := diff_new_with_base_text_buffer(&buffer, fixture_handle(510, .buffer))
	empty_edits := diff_unstage_staged_hunks(&staged_diff, &desired, &buffer)
	assert empty_edits.present && empty_edits.edits.len == 0
	mut events := EventQueue{}
	_ = diff_set_snapshot(mut staged_diff, DiffUpdate{ buffer_snapshot: buffer.clone(), base_text: index.base_text.clone() }, mut events)
	no_head := diff_unstage_staged_hunks(&staged_diff, &desired, &buffer)
	assert !no_head.present
	_ = diff_set_snapshot(mut staged_diff, DiffUpdate{ buffer_snapshot: buffer.clone(), base_text: index.base_text.clone(), base_text_exists: true }, mut events)
	unordered := Hunks{
		values: [fixture_hunk(&buffer, 2, 3, 2, 3, .no_secondary_hunk),
			fixture_hunk(&buffer, 0, 1, 0, 1, .no_secondary_hunk),
			fixture_hunk(&buffer, 0, 2, 1, 3, .no_secondary_hunk)]
	}
	sorted := diff_unstage_staged_hunks(&staged_diff, &unordered, &buffer)
	assert sorted.edits.len == 3 && sorted.edits[0].range == bytes(0, 1) && sorted.edits[1].range == bytes(0, 2) && sorted.edits[2].range == bytes(2, 3)
	assert shared_text_copy(&sorted.edits[0].text) == 'o' && shared_text_copy(&sorted.edits[1].text) == 'ld'
}

fn test_index_merges_overlaps_keeps_original_unstage_range_and_clamps() {
	buffer := local_text_snapshot(1, 1, 'abcdefghi')
	head := fixture_snapshot(&buffer, 'ABCDEFGHI', true, []InternalHunk{})
	index := fixture_snapshot(&buffer, '123456789', true, [fixture_internal(&buffer, 2, 7, 2, 7)])
	acted := Hunks{
		values: [fixture_hunk(&buffer, 1, 3, 1, 3, .no_secondary_hunk),
			fixture_hunk(&buffer, 6, 8, 6, 8, .no_secondary_hunk)]
	}
	unstaged := snapshot_compute_uncommitted_index_edits(&head, &index, false, &acted, &buffer, true)
	assert unstaged.index.edits.len == 1 && unstaged.pending.values.len == 2
	assert unstaged.index.edits[0].range == bytes(1, 8)
	assert shared_text_copy(&unstaged.index.edits[0].text) == 'BC'
	stale_buffer := local_text_snapshot(3, 3, 'aaa\nBBB\nCZCC\n')
	stale_head := fixture_snapshot(&stale_buffer, 'aaa\nbbb\nccc\n', true, []InternalHunk{})
	stale_index := fixture_snapshot(&stale_buffer, 'aaa\nbbb\nCCC\n', true, [fixture_internal(&stale_buffer, 4, 8, 4, 8)])
	stale_hunks := Hunks{ values: [fixture_hunk(&stale_buffer, 4, 13, 4, 12, .overlaps_with_secondary_hunk)] }
	clamped := snapshot_compute_uncommitted_index_edits(&stale_head, &stale_index, true, &stale_hunks, &stale_buffer, true)
	assert clamped.index.edits[0].range == bytes(4, 12)
	assert shared_text_copy(&clamped.index.edits[0].text) == 'BBB\nCZCC\n'
	mut touching := IndexEdits{ present: true }
	merge_index_edit(mut touching, bytes(0, 2), 'a'.to_owned())
	merge_index_edit(mut touching, bytes(2, 4), 'b'.to_owned())
	merge_index_edit(mut touching, bytes(5, 6), 'c'.to_owned())
	validate_index_edits(&touching)
	assert touching.edits.len == 2 && touching.edits[0].range == bytes(0, 4)
	assert shared_text_copy(&touching.edits[0].text) == 'ab'
}

fn test_pending_newest_wins_touching_and_repaints_replaced_extent() {
	buffer := local_text_snapshot(1, 1, '0123456789')
	mut diff := diff_new_with_base_text_buffer(&buffer, fixture_handle(10, .buffer))
	mut events := EventQueue{}
	_ = diff_set_snapshot(mut diff, DiffUpdate{ buffer_snapshot: buffer.clone(), base_text: local_text_snapshot(2, 2, '0123456789'), base_text_exists: true }, mut events)
	events.events.clear()
	old := PendingHunks{ values: [pending_hunk_new(AnchorRange{ start: anchor_before(&buffer, 1), end: anchor_before(&buffer, 8) }, bytes(1, 8), buffer.version.clone(), .set_secondary_status, true)] }
	diff_set_pending_hunks(mut diff, &old, &buffer, mut events)
	replacement := PendingHunks{ values: [pending_hunk_new(AnchorRange{ start: anchor_before(&buffer, 3), end: anchor_before(&buffer, 5) }, bytes(3, 5), buffer.version.clone(), .set_secondary_status, false)] }
	diff_set_pending_hunks(mut diff, &replacement, &buffer, mut events)
	assert diff.diff_snapshot[0].pending_hunks.len == 1 && !diff.diff_snapshot[0].pending_hunks[0].stage
	changed := events.events[1].change.changed_range or { panic('missing changed range') }
	assert anchor_range_offsets(&buffer, changed) == bytes(1, 8)
	assert (events.events[1].change.base_text_changed_range or { panic('missing base range') }) == bytes(1, 8)
	adjacent := PendingHunks{ values: [pending_hunk_new(AnchorRange{ start: anchor_before(&buffer, 5), end: anchor_before(&buffer, 6) }, bytes(5, 6), buffer.version.clone(), .suppress, false)] }
	diff_set_pending_hunks(mut diff, &adjacent, &buffer, mut events)
	assert diff.diff_snapshot[0].pending_hunks.len == 1 && diff.diff_snapshot[0].pending_hunks[0].sense == .suppress
	diff_clear_pending_hunks(mut diff, mut events)
	assert diff.diff_snapshot[0].pending_hunks.len == 0
	count := events.events.len
	diff_clear_pending_hunks(mut diff, mut events)
	assert events.events.len == count
}

fn fixture_anchored_edits(snapshot &TextSnapshot, _ &Version, range AnchorRange) AnchorEdits {
	if anchor_offset(snapshot, range.end) <= 2 {
		return AnchorEdits{ ranges: [AnchorRange{ start: anchor_before(snapshot, 1), end: anchor_before(snapshot, 2) }] }
	}
	return AnchorEdits{ ranges: [AnchorRange{ start: anchor_before(snapshot, 4), end: anchor_before(snapshot, 7) }] }
}

fn test_comparison_extends_only_changed_hunks_and_snapshot_events_order() {
	buffer := TextSnapshot{ id: 1, buffer_id: 1, text: '0123456789', api: TextApi{ anchored_edits: fixture_anchored_edits } }
	base := local_text_snapshot(2, 2, '0123456789')
	old := InternalHunks{ values: [fixture_internal(&buffer, 2, 4, 2, 4)] }
	new := InternalHunks{ values: [fixture_internal(&buffer, 2, 5, 2, 5)] }
	change := compare_hunks(&new, &old, &buffer, &buffer, &base, &base)
	assert anchor_range_offsets(&buffer, change.changed_range or { panic('missing change') }) == bytes(2, 5)
	assert anchor_range_offsets(&buffer, change.extended_range or { panic('missing extension') }) == bytes(1, 7)
	unchanged := compare_hunks(&old, &old, &buffer, &buffer, &base, &base)
	assert unchanged.changed_range == none && unchanged.extended_range == none
	mut diff := diff_new_with_base_text_buffer(&buffer, fixture_handle(11, .buffer))
	mut events := EventQueue{}
	_ = diff_set_snapshot(mut diff, DiffUpdate{ hunks: new.values.clone(), base_text: base.clone(), base_text_exists: true, buffer_snapshot: buffer.clone() }, mut events)
	assert events.events.len == 2 && events.events[0].kind == .base_text_changed && events.events[1].kind == .diff_changed
	assert events.events[1].change.base_text_changed
	events.events.clear()
	_ = diff_set_snapshot(mut diff, DiffUpdate{ hunks: new.values.clone(), base_text: base.clone(), base_text_exists: true, buffer_snapshot: buffer.clone() }, mut events)
	assert events.events.len == 1 && events.events[0].change.changed_range == none && !events.events[0].change.base_text_changed
}

fn fixture_read_base(_ &NativeHandle) !TextSnapshot {
	return TextSnapshot{
		id:        700
		buffer_id: 700
		text:      if native_version == 0 {
			''
		} else {
			'new\n'
		}
		version:   Version{ values: [native_version] }
	}
}

fn fixture_create_base(text &string, config &BaseConfig) !NativeHandle {
	assert config.read_only && config.set_language_async
	assert *text == '' || *text == 'new\n'
	return fixture_handle(20, .buffer)
}

fn fixture_start_diff(owner &NativeHandle, text SharedText) !NativeHandle {
	assert shared_text_copy(&text) == 'new\n'
	return fixture_handle(owner.id + 1, .diff_task)
}

fn fixture_poll_diff(owner &NativeHandle) !DiffPoll {
	if native_fail_poll { return error('native diff failed') }
	if !native_diff_ready { return DiffPoll{} }
	return DiffPoll{ ready: true, values: [NativeBufferDiff{ base_version: Version{ values: [u32(0)] }, line_ending: .crlf, edits: NativeOwners{ values: [fixture_handle(owner.id + 10, .text_snapshot)] } }] }
}

fn fixture_set_line_ending(_ &NativeHandle, ending LineEnding) ! {
	assert ending == .crlf
	native_line_endings++
}

fn fixture_start_edited(owner &NativeHandle, diff NativeBufferDiff) !NativeHandle {
	assert diff.edits.values.len == 1 && diff.base_version.values == [u32(0)]
	return fixture_handle(owner.id + 2, .edited_snapshot_task)
}

fn fixture_poll_edited(owner &NativeHandle) !EditedPoll {
	if !native_edited_ready { return EditedPoll{} }
	return EditedPoll{ ready: true, values: [EditedSnapshot{ base_version: Version{ values: [u32(0)] }, snapshot: TextSnapshot{ id: 700, buffer_id: 700, text: 'new\n', version: Version{ values: [u32(1)] } }, state: NativeOwners{ values: [fixture_handle(owner.id + 10, .text_snapshot)] } }] }
}

fn fixture_fast_forward(_ &NativeHandle, edited EditedSnapshot) ! {
	assert edited.state.values.len == 1 && edited.snapshot.text == 'new\n'
	native_fast_forwards++
	native_version = 1
}

fn fixture_api() NativeApi {
	return NativeApi{ create_buffer: fixture_create_base, read_buffer: fixture_read_base, start_diff: fixture_start_diff, poll_diff: fixture_poll_diff, set_line_ending: fixture_set_line_ending, start_snapshot_with_edits: fixture_start_edited, poll_edited_snapshot: fixture_poll_edited, fast_forward: fixture_fast_forward }
}

fn reset_native() {
	native_version = 0
	native_diff_ready = false
	native_edited_ready = false
	native_fast_forwards = 0
	native_line_endings = 0
	native_fail_poll = false
}

fn test_update_task_normalization_reuse_and_snapshot_replacement() {
	reset_native()
	buffer := local_text_snapshot(1, 1, 'new\n')
	base := TextSnapshot{ id: 700, buffer_id: 700, text: 'new\n', version: Version{ values: [u32(1)] } }
	mut diff := diff_new_with_base_text_buffer(&buffer, fixture_handle(30, .buffer))
	mut events := EventQueue{}
	_ = diff_set_snapshot(mut diff, DiffUpdate{ buffer_snapshot: buffer.clone(), base_text: base.clone(), base_text_exists: true, hunks: [fixture_internal(&buffer, 0, 4, 0, 4)] }, mut events)
	adapters := fixture_adapters()
	before := histogram_calls
	api := fixture_api()
	work := diff_update_diff(&diff, buffer.clone(), &base, some_text('new\r\n'), &api, &adapters) or { panic(err) }
	mut update := run_update_task(work, &adapters) or { panic(err) }
	assert update.hunks.len == 1 && histogram_calls == before
	update_set_base_text_snapshot(mut update, local_text_snapshot(9, 9, 'replacement'), false)
	assert update.base_text.text == 'replacement' && !update.base_text_exists
	normalized := normalize_base_text(some_text('a\rb\r\nc'))
	assert optional_text_copy(&normalized) == 'a\nb\nc'
}

fn test_native_base_task_pending_commit_and_exact_release() {
	reset_native()
	buffer := local_text_snapshot(1, 1, 'new\n')
	mut diff := diff_new_with_base_text_buffer(&buffer, fixture_handle(100, .buffer))
	target := fixture_handle(150, .diff_entity)
	mut task := diff_set_base_text(&diff, &target, some_text('new\n'), buffer.clone())
	mut events := EventQueue{}
	api := fixture_api()
	adapters := fixture_adapters()
	assert poll_set_base_text(mut task, mut diff, &api, &adapters, mut events) == .pending
	assert task.phase == .diff_pending && !diff_base_text_exists(&diff) && events.events.len == 0
	assert native_owner_count(&target) == 1
	native_diff_ready = true
	assert poll_set_base_text(mut task, mut diff, &api, &adapters, mut events) == .pending
	assert task.phase == .edited_pending && native_line_endings == 1
	assert released[101] == 1 && released[111] == 1
	native_edited_ready = true
	assert poll_set_base_text(mut task, mut diff, &api, &adapters, mut events) == .pending
	assert task.phase == .update_pending && released[102] == 1 && released[112] == 0
	assert poll_set_base_text(mut task, mut diff, &api, &adapters, mut events) == .pending
	run_base_task_background(mut task, &adapters) or { panic(err) }
	assert poll_set_base_text(mut task, mut diff, &api, &adapters, mut events) == .ready
	assert native_fast_forwards == 1 && released[112] == 1
	assert diff_base_text_exists(&diff) && events.events.len == 2
	assert task.phase == .finished && task.targets.len == 0
	assert poll_set_base_text(mut task, mut diff, &api, &adapters, mut events) == .ready
	assert native_fast_forwards == 1
}

fn test_native_task_cancel_error_and_both_concurrent_version_checks() {
	reset_native()
	buffer := local_text_snapshot(1, 1, 'new\n')
	mut diff := diff_new_with_base_text_buffer(&buffer, fixture_handle(200, .buffer))
	target := fixture_handle(250, .diff_entity)
	mut events := EventQueue{}
	api := fixture_api()
	adapters := fixture_adapters()
	mut cancelled := diff_set_base_text(&diff, &target, some_text('new\n'), buffer.clone())
	assert poll_set_base_text(mut cancelled, mut diff, &api, &adapters, mut events) == .pending
	drop_owned(cancelled)
	assert released[201] == 1 && native_fast_forwards == 0 && !diff_base_text_exists(&diff)
	mut failed := diff_set_base_text(&diff, &target, some_text('new\n'), buffer.clone())
	native_fail_poll = true
	assert poll_set_base_text(mut failed, mut diff, &api, &adapters, mut events) == .failed
	assert failed.diagnostics == ['native diff failed'] && released[201] == 2
	native_fail_poll = false
	native_diff_ready = true
	native_version = 9
	mut concurrent := diff_set_base_text(&diff, &target, some_text('new\n'), buffer.clone())
	assert poll_set_base_text(mut concurrent, mut diff, &api, &adapters, mut events) == .concurrent_update
	assert native_line_endings == 0 && native_fast_forwards == 0
	native_version = 0
	native_edited_ready = true
	mut later := diff_set_base_text(&diff, &target, some_text('new\n'), buffer.clone())
	assert poll_set_base_text(mut later, mut diff, &api, &adapters, mut events) == .pending
	run_base_task_background(mut later, &adapters) or { panic(err) }
	native_version = 9
	assert poll_set_base_text(mut later, mut diff, &api, &adapters, mut events) == .concurrent_update
	assert native_fast_forwards == 0 && released[212] == 1
	native_version = 0
	mut weak_cancel := diff_set_base_text(&diff, &target, some_text('new\n'), buffer.clone())
	drop_owned(target)
	assert released[250] == 1
	assert poll_set_base_text(mut weak_cancel, mut diff, &api, &adapters, mut events) == .cancelled
	assert events.events.len == 0
}

fn consume_snapshot(snapshot DiffSnapshot) {
	assert snapshot.buffer_snapshot.owners.values.len == 1
}

fn fixture_secondary(_ &NativeHandle) !DiffSnapshot {
	buffer := local_text_snapshot(1, 1, 'new\n')
	return fixture_snapshot(&buffer, 'new\n', true, []InternalHunk{})
}

fn test_constructors_secondary_operations_and_owned_getters() {
	reset_native()
	buffer := local_text_snapshot(1, 1, 'new\n')
	base_api := fixture_api()
	api := NativeApi{ ...base_api, secondary_snapshot: fixture_secondary }
	registry := fixture_handle(400, .language_registry)
	empty := diff_new(&buffer, BaseConfig{ read_only: false, set_language_async: false, language_registry: NativeOwners{ values: [registry.clone()] } }, &api) or { panic(err) }
	assert !diff_base_text_exists(&empty) && native_owner_count(&registry) == 1
	drop_owned(empty)
	native_version = 1
	mut unchanged := diff_new_unchanged(&buffer, BaseConfig{}, &api) or { panic(err) }
	assert diff_base_text_exists(&unchanged)
	base_owner := diff_base_text_buffer(&unchanged)
	assert native_owner_count(&base_owner) == 2
	drop_owned(base_owner)
	diff_set_secondary_diff(mut unchanged, fixture_handle(401, .diff_entity))
	secondary_owner := diff_secondary_diff(&unchanged)
	assert native_owner_count(&secondary_owner.values[0]) == 2
	drop_owned(secondary_owner)
	snapshot := diff_snapshot(&unchanged, &api) or { panic(err) }
	assert snapshot.secondary_diff.len == 1 && snapshot_is_empty(&snapshot)
	assert snapshot_base_texts_definitely_eq(&snapshot, &snapshot)
	text := diff_base_text_string(&unchanged)
	assert optional_text_copy(&text) == 'new\n'
	diff_set_operations(mut unchanged, shared_operations(DiffOperations{ native: NativeOwners{ values: [fixture_handle(402, .operations)] } }))
	operations := diff_operations(&unchanged)
	assert operations.values.len == 1 && operations_supports_restore(&operations.values[0])
	drop_owned(operations)
	drop_owned(unchanged)
	assert released[401] == 1 && released[402] == 1
}

fn test_arc_native_snapshot_clones_and_default_operations_release() {
	owner := fixture_handle(300, .text_snapshot)
	weak := downgrade_native(&owner)
	buffer := TextSnapshot{ id: 1, buffer_id: 1, text: 'owned'.to_owned(), owners: NativeOwners{ values: [owner.clone()] } }
	snapshot := fixture_snapshot(&buffer, 'base'.to_owned(), true, []InternalHunk{})
	assert native_owner_count(&owner) == 3
	consume_snapshot(snapshot.clone())
	assert native_owner_count(&owner) == 3
	shared := share_snapshot(snapshot)
	retained := shared.clone()
	assert native_owner_count(&owner) == 3
	drop_owned(shared)
	drop_owned(retained)
	assert native_owner_count(&owner) == 2
	drop_owned(buffer)
	assert native_owner_count(&owner) == 1
	drop_owned(owner)
	assert released[300] == 1 && !native_alive(&weak)
	ops := shared_operations(DiffOperations{})
	assert !operations_supports_staging(&ops) && !operations_supports_unstaging(&ops) && operations_supports_restore(&ops)
	operations_stage(&ops, StageRequest{ diff: fixture_handle(301, .diff_entity), buffer: NativeOwners{ values: [fixture_handle(302, .buffer)] } })
	assert released[301] == 1 && released[302] == 1
}
