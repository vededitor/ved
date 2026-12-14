// SPDX-License-Identifier: GPL-3.0-or-later
module foldmap

import modules.text.textrope

#include "@VMODROOT/modules/editor/foldmap/test_counters.h"

fn C.foldmap_opened(int)
fn C.foldmap_closed(int)
fn C.foldmap_open_count(int) int
fn C.foldmap_close_count(int) int
fn C.foldmap_call_count(int) int
fn C.foldmap_native_new(int) u64
fn C.foldmap_native_release(u64)
fn C.foldmap_native_call(u64)

struct AnchorChange implements Copy {
	stage u32
	edit  Edit
}

struct Fixture {
mut:
	slot               int
	text               textrope.Rope
	buffer             textrope.Rope
	generation         u32
	changes            []AnchorChange
	excerpt_boundaries []int
	inlay_to_buffer    []int
	buffer_to_inlay    []int
}

fn fixture_release(id u64) {
	mut state := unsafe { &Fixture(voidptr(id)) }
	C.foldmap_closed(state.slot)
	state.text.drop()
	state.buffer.drop()
	unsafe {
		state.changes.free()
		state.excerpt_boundaries.free()
		state.inlay_to_buffer.free()
		state.buffer_to_inlay.free()
		free(state)
	}
}

fn fixture_snapshot(slot int, text string, generation u32, changes []AnchorChange, excerpt_boundaries []int) InlaySnapshot {
	state := &Fixture{ slot: slot, text: textrope.rope_from_str(&text), buffer: textrope.rope_from_str(&text), generation: generation, changes: changes, excerpt_boundaries: excerpt_boundaries }
	C.foldmap_opened(slot)
	return fixture_services(state, u64(generation), text.len, text.len)
}

fn fixture_services(state &Fixture, version u64, length int, buffer_length int) InlaySnapshot {
	resource := new_resource(unsafe { u64(voidptr(state)) }, fixture_release)
	return new_inlay_snapshot(InlayServices{ resource: resource, text_summary: fixture_summary, to_point: fixture_point, to_offset: fixture_offset, to_buffer_offset: fixture_buffer_offset, to_inlay_offset: fixture_inlay_offset, buffer_offset_for_point: fixture_buffer_point_offset, to_buffer_point: fixture_buffer_point, to_inlay_point: fixture_inlay_point, clip_point: fixture_clip, anchor_at: fixture_anchor, resolve: fixture_resolve, compare_anchors: fixture_compare, same_buffer: fixture_same_buffer, row_info: fixture_row, chunk: fixture_chunk }, version, length, buffer_length)
}

fn fixture_summary(native &NativeResource, range OffsetRange) !TextSummary {
	state := unsafe { &Fixture(voidptr(native.id)) }
	mut cursor := state.text.cursor(range.start)
	defer { cursor.drop() }
	return cursor.summary[textrope.TextSummary](range.end)
}

fn fixture_buffer_point_offset(native &NativeResource, point Point) !int {
	state := unsafe { &Fixture(voidptr(native.id)) }
	return state.buffer.point_to_offset(point)
}

fn fixture_point(native &NativeResource, offset int) !Point {
	state := unsafe { &Fixture(voidptr(native.id)) }
	return state.text.offset_to_point(offset)
}

fn fixture_offset(native &NativeResource, point Point) !int {
	state := unsafe { &Fixture(voidptr(native.id)) }
	return state.text.point_to_offset(point)
}

fn fixture_buffer_offset(native &NativeResource, offset int) !int {
	state := unsafe { &Fixture(voidptr(native.id)) }
	return if state.inlay_to_buffer.len == 0 { offset } else { state.inlay_to_buffer[offset] }
}

fn fixture_inlay_offset(native &NativeResource, offset int) !int {
	state := unsafe { &Fixture(voidptr(native.id)) }
	return if state.buffer_to_inlay.len == 0 { offset } else { state.buffer_to_inlay[offset] }
}

fn fixture_buffer_point(native &NativeResource, point Point) !Point {
	state := unsafe { &Fixture(voidptr(native.id)) }
	offset := state.text.point_to_offset(point)
	return state.buffer.offset_to_point(fixture_buffer_offset(native, offset)!)
}

fn fixture_inlay_point(native &NativeResource, point Point) !Point {
	state := unsafe { &Fixture(voidptr(native.id)) }
	offset := state.buffer.point_to_offset(point)
	return state.text.offset_to_point(fixture_inlay_offset(native, offset)!)
}

fn fixture_clip(native &NativeResource, point Point, bias Bias) !Point {
	state := unsafe { &Fixture(voidptr(native.id)) }
	return state.text.clip_point(point, if bias == .left {
		textrope.Bias.left
	} else {
		textrope.Bias.right
	})
}

fn fixture_anchor(native &NativeResource, offset int, bias Bias) !Anchor {
	state := unsafe { &Fixture(voidptr(native.id)) }
	return Anchor{ token: (u64(state.generation) << 32) | (u64(offset + 1) << 1) | if bias == .right {
		u64(1)
	} else {
		u64(0)
	} }
}

fn fixture_resolve(native &NativeResource, anchor Anchor) !int {
	state := unsafe { &Fixture(voidptr(native.id)) }
	mut position := int((anchor.token & 0xffffffff) >> 1) - 1
	first_stage := u32(anchor.token >> 32)
	right := anchor.token & 1 == 1
	for stage in first_stage .. state.generation {
		mut delta := 0
		mut matched := false
		for change in state.changes {
			if change.stage != stage { continue }
			edit := change.edit
			if position < edit.old.start { break }
			if position > edit.old.end {
				delta += (edit.new.end - edit.new.start) - (edit.old.end - edit.old.start)
				continue
			}
			position = if (position == edit.old.end && edit.old.end > edit.old.start) || right {
				edit.new.end
			} else {
				edit.new.start
			}
			matched = true
			break
		}
		if !matched { position += delta }
	}
	return position
}

fn fixture_compare(native &NativeResource, a Anchor, b Anchor) !int {
	x := fixture_resolve(native, a)!
	y := fixture_resolve(native, b)!
	if x != y { return cmp_int(x, y) }
	return cmp_int(int(a.token & 1), int(b.token & 1))
}

fn fixture_same_buffer(native &NativeResource, range AnchorRange) !bool {
	state := unsafe { &Fixture(voidptr(native.id)) }
	start := fixture_resolve(native, range.start)!
	end := fixture_resolve(native, range.end)!
	for boundary in state.excerpt_boundaries {
		if start < boundary && boundary < end { return false }
	}
	return true
}

fn fixture_row(native &NativeResource, row u32) !RowResult {
	state := unsafe { &Fixture(voidptr(native.id)) }
	if row > state.text.max_point().row { return RowResult{} }
	point := fixture_buffer_point(native, Point{row, 0})!
	return RowResult{ present: true, row: RowInfo{ buffer_row: point.row, buffer_id: 100, excerpt_id: 10, is_excerpt_start: row == 0, is_excerpt_end: row == state.text.max_point().row } }
}

fn fixture_chunk(native &NativeResource, range OffsetRange, styling LanguageAwareStyling, highlights &Highlights) ![]Chunk {
	state := unsafe { &Fixture(voidptr(native.id)) }
	end := state.text.floor_char_boundary(min_int(range.end, range.start + 128))
	text := (*state.text.text())[range.start..end]
	mut source := textrope.new_chunk(&text)
	defer { source.drop() }
	return [Chunk{ text: text, chars: source.chars, tabs: source.tabs, newlines: source.newlines, syntax_highlight_id: if styling.tree_sitter {
		?u64(5)
	} else {
		none
	}, diagnostic_severity: if styling.diagnostics { ?u32(2) } else { none }, highlight_style: if highlights.entries.len == 0 {
		?u64(44)
	} else {
		?u64(highlights.entries[0].style)
	}, is_unnecessary: true, underline: true, is_inlay: true }]
}

fn fixture_native_release(id u64) { C.foldmap_native_release(id) }

fn fixture_native(slot int) Resource {
	return new_resource(C.foldmap_native_new(slot), fixture_native_release)
}

fn fixture_render(native &NativeResource, id FoldId, range AnchorRange, app &NativeResource) !Element {
	C.foldmap_native_call(native.id)
	C.foldmap_native_call(app.id)
	assert range.start.kind == .normal && range.end.kind == .normal
	assert id.value < 100
	return Element{ kind: .empty }
}

fn fixture_theme(_ &NativeResource, _ &NativeResource) !Theme {
	return Theme{ buffer_font: Font{ family: 'fixture-font'.to_owned(), features: ['liga'], fallbacks: ['fallback'], weight: 500, italic: true }, text_placeholder: 1, background: 2, hover_background: 3, active_background: 4 }
}

fn fold_input(start int, end int) FoldInput {
	return FoldInput{ range: OffsetRange{start, end}, placeholder: default_placeholder() }
}

fn custom_input(start int, end int, text string, merge bool, tag u64) FoldInput {
	return FoldInput{ range: OffsetRange{start, end}, placeholder: new_placeholder(FoldRenderFunction{}, PlaceholderOptions{ merge_adjacent: merge, type_tag: tag, collapsed_texts: [text] }) }
}

fn writer_for(snapshot &InlaySnapshot) FoldMapWriter {
	state, mut initial := new_fold_map(snapshot.clone())
	initial.drop()
	writer, mut read := state.write(snapshot.clone(), []InlayEdit{})
	read.drop()
	return writer
}

fn test_basic_folds_exact_edits_and_anchor_updates() {
	mut inlay := fixture_snapshot(0, 'aaaaaa\nbbbbbb\ncccccc\ndddddd\neeeeee', 0, [], [])
	defer { inlay.drop() }
	mut writer := writer_for(&inlay)
	mut folded := writer.fold([fold_input(2, 16), fold_input(18, 29)])
	assert folded.snapshot.text() == 'aa⋯cc⋯eeeee'
	assert folded.edits == [FoldEdit{ old: OffsetRange{2, 16}, new: OffsetRange{2, 5} },
		FoldEdit{ old: OffsetRange{18, 29}, new: OffsetRange{7, 10} }]
	folded.drop()
	mut state := writer.finish()
	defer { state.drop() }
	edits := [InlayEdit{ old: OffsetRange{0, 1}, new: OffsetRange{0, 3} },
		InlayEdit{ old: OffsetRange{17, 17}, new: OffsetRange{19, 22} }]
	changes := [AnchorChange{ stage: 0, edit: edits[0] }, AnchorChange{ stage: 0, edit: edits[1] }]
	mut next := fixture_snapshot(1, '123aaaaa\nbbbbbb\nccc123ccc\ndddddd\neeeeee', 1, changes, [])
	mut result := state.read(next.clone(), edits)
	assert result.snapshot.text() == '123a⋯c123c⋯eeeee'
	assert result.edits == [FoldEdit{ old: OffsetRange{0, 1}, new: OffsetRange{0, 3} },
		FoldEdit{ old: OffsetRange{6, 6}, new: OffsetRange{8, 11} }]
	result.drop()
	next.drop()
}

fn test_adjacent_and_overlapping_folds_keep_first_placeholder() {
	mut inlay := fixture_snapshot(2, 'abcdefghijkl', 0, [], [])
	defer { inlay.drop() }
	mut writer := writer_for(&inlay)
	defer { writer.drop() }
	mut one := writer.fold([fold_input(5, 8)])
	assert one.snapshot.text() == 'abcde⋯ijkl'
	one.drop()
	mut two := writer.fold([fold_input(0, 1), fold_input(2, 5)])
	assert two.snapshot.text() == '⋯b⋯ijkl'
	two.drop()
	mut three := writer.fold([fold_input(11, 11), fold_input(8, 10)])
	assert three.snapshot.text() == '⋯b⋯kl' && three.snapshot.fold_count() == 4
	three.drop()
	mut nonmerge := writer_for(&inlay)
	defer { nonmerge.drop() }
	mut separate := nonmerge.fold([custom_input(0, 2, 'X', false, 1), custom_input(2, 5, 'Y', true, 2)])
	assert separate.snapshot.text() == 'XYfghijkl'
	separate.drop()
	mut overlap := nonmerge.fold([custom_input(1, 7, 'Z', false, 3)])
	assert overlap.snapshot.text() == 'Xhijkl'
	overlap.drop()
}

fn test_empty_and_excerpt_crossing_ranges_are_ignored() {
	mut inlay := fixture_snapshot(3, 'abcdefghij', 0, [], [5])
	mut writer := writer_for(&inlay)
	inlay.drop()
	mut result := writer.fold([fold_input(0, 0), fold_input(3, 7), fold_input(1, 5), fold_input(5, 8)])
	assert result.snapshot.fold_count() == 2
	assert result.snapshot.text() == 'a⋯ij'
	assert result.snapshot.folds[0].id.value == 0 && result.snapshot.folds[1].id.value == 1
	result.drop()
	writer.drop()
	assert C.foldmap_close_count(3) == 1
}

fn test_removal_respects_type_and_inclusive_anchor_boundaries() {
	mut inlay := fixture_snapshot(4, 'abcdefghij', 0, [], [])
	defer { inlay.drop() }
	mut writer := writer_for(&inlay)
	defer { writer.drop() }
	mut folded := writer.fold([custom_input(2, 6, 'X', true, 11), custom_input(3, 5, 'Y', true, 12)])
	folded.drop()
	mut wrong := writer.remove_folds(&[OffsetRange{2, 6}], 99)
	assert wrong.edits.len == 0 && wrong.snapshot.fold_count() == 2
	wrong.drop()
	mut inner := writer.remove_folds(&[OffsetRange{2, 6}], 12)
	assert inner.snapshot.fold_count() == 1 && inner.snapshot.text() == 'abXghij'
	inner.drop()
	mut touching := writer.unfold_intersecting(&[OffsetRange{2, 2}], false)
	assert touching.snapshot.has_folds()
	touching.drop()
	mut inclusive := writer.unfold_intersecting(&[OffsetRange{2, 2}, OffsetRange{2, 2}], true)
	assert !inclusive.snapshot.has_folds() && inclusive.snapshot.text() == 'abcdefghij'
	inclusive.drop()
}

fn test_fold_queries_summary_coordinate_bias_and_rows() {
	mut inlay := fixture_snapshot(5, 'ab\ncd\nef\ngh', 0, [], [])
	mut writer := writer_for(&inlay)
	mut result := writer.fold([fold_input(1, 7)])
	writer.drop()
	inlay.drop()
	check_fold_queries(&result.snapshot)
	result.drop()
}

fn check_fold_queries(snapshot &FoldSnapshot) {
	assert snapshot.text() == 'a⋯f\ngh'
	assert snapshot.max_point() == FoldPoint{Point{1, 2}}
	assert snapshot.len().value == 8 && snapshot.line_len(0) == 5 && snapshot.line_len(1) == 2
	assert snapshot.to_fold_point(InlayPoint{Point{1, 1}}, .left) == FoldPoint{Point{0, 1}}
	assert snapshot.to_fold_point(InlayPoint{Point{1, 1}}, .right) == FoldPoint{Point{0, 4}}
	assert snapshot.to_fold_point(InlayPoint{Point{0, 1}}, .right) == FoldPoint{Point{0, 1}}
	assert snapshot.clip_point(FoldPoint{Point{0, 2}}, .left) == FoldPoint{Point{0, 1}}
	assert snapshot.clip_point(FoldPoint{Point{0, 2}}, .right) == FoldPoint{Point{0, 4}}
	assert FoldOffset{4}.to_point(snapshot) == FoldPoint{Point{0, 4}}
	assert FoldPoint{Point{1, 1}}.to_offset(snapshot).value == 7
	assert FoldPoint{Point{0, 4}}.to_inlay_point(snapshot) == InlayPoint{Point{2, 1}}
	assert snapshot.is_line_folded(0) && snapshot.is_line_folded(1) && snapshot.is_line_folded(2) && !snapshot.is_line_folded(3)
	assert snapshot.intersects_fold(1) && !snapshot.intersects_fold(7)
	assert snapshot.placeholder_range_at(FoldPoint{Point{0, 2}}) or { panic('missing') } == PointRange{FoldPoint{Point{0, 1}}, FoldPoint{Point{0, 4}}}
	actual := snapshot.text_summary_for_range(PointRange{FoldPoint{Point{0, 1}}, FoldPoint{Point{1, 1}}})
	expected := '⋯f\ng'
	assert actual == textrope.summary_from_text(&expected)
	mut rows := snapshot.row_infos(0)
	assert (rows.next() or { panic('missing') }).buffer_row or { 99 } == 0
	assert (rows.next() or { panic('missing') }).buffer_row or { 99 } == 3
	assert rows.next() == none
	rows.seek(1)
	assert (rows.next() or { panic('missing') }).buffer_row or { 99 } == 3
	rows.drop()
	mut cursor := snapshot.fold_point_cursor()
	assert cursor.map(InlayPoint{Point{1, 1}}, .right) == FoldPoint{Point{0, 4}}
	cursor.reset()
	assert cursor.map(InlayPoint{Point{0, 0}}, .left) == FoldPoint{}
	cursor.drop()
}

fn test_edit_inside_fold_widens_replacement_and_merges_after_deletion() {
	mut inlay := fixture_snapshot(6, 'abcdefghij', 0, [], [])
	mut writer := writer_for(&inlay)
	mut initial := writer.fold([fold_input(1, 4), fold_input(6, 9)])
	assert initial.snapshot.text() == 'a⋯ef⋯j'
	initial.drop()
	mut state := writer.finish()
	inlay.drop()
	mut updated := fixture_snapshot(7, 'abXYdefghij', 1, [AnchorChange{ stage: 0, edit: Edit{ old: OffsetRange{2, 3}, new: OffsetRange{2, 4} } }], [])
	mut changed := state.read(updated.clone(), [InlayEdit{ old: OffsetRange{2, 3}, new: OffsetRange{2, 4} }])
	assert changed.snapshot.text() == 'a⋯ef⋯j'
	assert changed.edits == [FoldEdit{ old: OffsetRange{1, 4}, new: OffsetRange{1, 4} }]
	changed.drop()
	updated.drop()
	mut merged := fixture_snapshot(8, 'abXYdghij', 2, [
		AnchorChange{ stage: 0, edit: Edit{ old: OffsetRange{2, 3}, new: OffsetRange{2, 4} } },
		AnchorChange{ stage: 1, edit: Edit{ old: OffsetRange{5, 7}, new: OffsetRange{5, 5} } },
	], [])
	mut changed_again := state.read(merged.clone(), [InlayEdit{ old: OffsetRange{5, 7}, new: OffsetRange{5, 5} }])
	assert changed_again.snapshot.text() == 'a⋯j'
	assert changed_again.edits == [FoldEdit{ old: OffsetRange{1, 9}, new: OffsetRange{1, 4} }]
	changed_again.drop()
	state.drop()
	merged.drop()
	assert C.foldmap_close_count(6) == 1 && C.foldmap_close_count(7) == 1 && C.foldmap_close_count(8) == 1
}

fn test_width_updates_only_change_known_fold_renderers() {
	mut inlay := fixture_snapshot(9, 'abcdefgh', 0, [], [])
	mut writer := writer_for(&inlay)
	defer { writer.drop() }
	inlay.drop()
	mut first := writer.fold([fold_input(1, 6)])
	version := first.snapshot.version
	first.drop()
	mut widths := writer.update_fold_widths(&[
		WidthUpdate{ id: ChunkRendererId{ kind: .inlay, value: 0 }, width: 77 },
		WidthUpdate{ id: ChunkRendererId{ kind: .fold, value: 999 }, width: 88 },
		WidthUpdate{ id: ChunkRendererId{ kind: .fold, value: 0 }, width: 42 },
	])
	assert widths.snapshot.fold_width(FoldId{0}) or { -1 } == 42
	assert widths.snapshot.version == version + 1
	assert widths.edits == [FoldEdit{ old: OffsetRange{1, 4}, new: OffsetRange{1, 4} }]
	mut chunks := widths.snapshot.chunks(OffsetRange{1, 4}, LanguageAwareStyling{}, &Highlights{})
	mut chunk := chunks.next() or { panic('missing') }
	mut renderer := chunk.renderer_clone() or { panic('missing') }
	assert renderer.measured_width or { -1 } == 42
	renderer.drop()
	chunk.drop()
	chunks.drop()
	widths.drop()
	mut same := writer.update_fold_widths(&[WidthUpdate{ id: ChunkRendererId{ kind: .fold, value: 0 }, width: 42 }])
	assert same.edits.len == 0 && same.snapshot.version == version + 1
	same.drop()
}

fn test_render_callback_retention_and_original_fold_capture() {
	mut native := fixture_native(31)
	callback := new_fold_renderer(FoldRenderData{ resource: native.clone(), call: fixture_render })
	assert native.strong_count() == 2
	mut inlay := fixture_snapshot(30, 'abcdefghij', 0, [], [])
	mut writer := writer_for(&inlay)
	mut result := writer.fold([
		FoldInput{ range: OffsetRange{2, 6}, placeholder: new_placeholder(callback, PlaceholderOptions{}) },
		fold_input(5, 8),
	])
	writer.drop()
	inlay.drop()
	mut chunks := result.snapshot.chunks(OffsetRange{2, 5}, LanguageAwareStyling{}, &Highlights{})
	mut chunk := chunks.next() or { panic('missing') }
	assert chunk.text == '⋯'
	mut retained := chunk.renderer_clone() or { panic('missing renderer') }
	chunk.drop()
	chunks.drop()
	result.drop()
	assert C.foldmap_close_count(30) == 1
	assert retained.capture.strong_count() == 1
	assert retained.capture.get().fold_callbacks[0].strong_count() == 1
	assert native.strong_count() == 2
	native.drop()
	assert C.foldmap_close_count(31) == 0
	mut app := fixture_native(32)
	mut window := fixture_native(33)
	render_retained(&retained, &app, &window)
	assert C.foldmap_call_count(31) == 1 && C.foldmap_call_count(32) == 1
	retained.drop()
	assert C.foldmap_close_count(31) == 1
	app.drop()
	window.drop()
	assert C.foldmap_close_count(32) == 1 && C.foldmap_close_count(33) == 1
}

fn test_placeholder_equality_ignores_merge_and_type_and_styles_container() {
	mut callback := new_fold_renderer(FoldRenderData{})
	mut first := new_placeholder(callback.clone(), PlaceholderOptions{ merge_adjacent: false, type_tag: 10, collapsed_texts: ['A'] })
	mut second := new_placeholder(callback.clone(), PlaceholderOptions{ merge_adjacent: true, type_tag: 20, collapsed_texts: ['A'] })
	assert first.eq(&second)
	assert first.debug_string() == 'FoldPlaceholder { constrain_width: true, collapsed_text: Some("A") }'
	mut third := new_placeholder(callback.clone(), PlaceholderOptions{ constrain_width: false, collapsed_texts: ['A'] })
	assert !first.eq(&third)
	mut different := new_placeholder(FoldRenderFunction{}, PlaceholderOptions{ collapsed_texts: ['A'] })
	assert !first.eq(&different)
	first.drop()
	second.drop()
	third.drop()
	different.drop()
	callback.drop()
	mut app := fixture_native(34)
	mut service := ThemeService{ resource: fixture_native(35), read: fixture_theme }
	container := fold_element(FoldId{7}, &app, &service) or { panic(err) }
	assert container.id == 7 && container.font.family == 'fixture-font'
	assert container.text_color == 1 && container.background == 2 && container.hover_background == 3 && container.active_background == 4
	assert container.rounded_xs && container.size_full
	service.drop()
	app.drop()
}

fn test_partial_placeholder_and_styled_native_chunks_own_their_results() {
	mut inlay := fixture_snapshot(10, 'a\tbcd\nef', 0, [], [])
	mut writer := writer_for(&inlay)
	mut result := writer.fold([custom_input(2, 5, 'é🧘', true, 1)])
	writer.drop()
	inlay.drop()
	mut chunks := result.snapshot.chunks(OffsetRange{3, 4}, LanguageAwareStyling{}, &Highlights{})
	mut whole := chunks.next() or { panic('missing') }
	// Source returns the entire placeholder even for a partial requested range.
	assert whole.text == 'é🧘' && whole.chars.bit(0) && whole.chars.bit(2)
	assert chunks.offset().value == 9 && chunks.next() == none
	whole.drop()
	chunks.drop()
	mut styled := result.snapshot.chunks(OffsetRange{0, 2}, LanguageAwareStyling{ tree_sitter: true, diagnostics: true }, &Highlights{ entries: [HighlightEntry{ style: 99 }] })
	mut native := styled.next() or { panic('missing') }
	assert native.text == 'a\t' && native.tabs.bit(1) && native.chars.bit(0) && native.chars.bit(1)
	assert native.syntax_highlight_id or { 0 } == 5
	assert native.diagnostic_severity or { 0 } == 2
	assert native.highlight_style or { 0 } == 99
	assert native.is_unnecessary && native.underline && native.is_inlay
	styled.drop()
	result.drop()
	assert C.foldmap_close_count(10) == 0
	assert *native.text_view() == 'a\t'
	native.drop()
	assert C.foldmap_close_count(10) == 1
}

fn test_empty_collapsed_text_and_bitmap_overflow_match_source() {
	mut inlay := fixture_snapshot(11, 'abcdefgh', 0, [], [])
	mut writer := writer_for(&inlay)
	defer { writer.drop() }
	inlay.drop()
	mut invisible := writer.fold([custom_input(1, 3, '', false, 1)])
	assert invisible.snapshot.text() == 'adefgh' && invisible.snapshot.has_folds()
	invisible.drop()
	mut long := writer.fold([custom_input(4, 7, 'X'.repeat(140), false, 2)])
	mut chunks := long.snapshot.chunks(OffsetRange{2, 142}, LanguageAwareStyling{}, &Highlights{})
	mut marker := chunks.next() or { panic('missing') }
	assert marker.text.len == 140 && marker.chars.low == ~u64(0) && marker.chars.high == ~u64(0)
	marker.drop()
	chunks.drop()
	long.drop()
	assert bitmap_mask(128) == Bitmap{ low: ~u64(0), high: ~u64(0) }
}

fn test_edit_consolidation_reuses_allocation_and_sorts_nested_ranges() {
	edits := [InlayEdit{ old: OffsetRange{8, 10}, new: OffsetRange{9, 12} },
		InlayEdit{ old: OffsetRange{1, 4}, new: OffsetRange{2, 5} },
		InlayEdit{ old: OffsetRange{1, 3}, new: OffsetRange{1, 6} },
		InlayEdit{ old: OffsetRange{4, 6}, new: OffsetRange{5, 8} }]
	address := unsafe { u64(edits.data) }
	result := consolidate_inlay_edits(edits)
	assert unsafe { u64(result.data) } == address
	assert result == [InlayEdit{ old: OffsetRange{1, 6}, new: OffsetRange{1, 8} },
		InlayEdit{ old: OffsetRange{8, 10}, new: OffsetRange{9, 12} }]
	folded := consolidate_fold_edits([
		FoldEdit{ old: OffsetRange{0, 2}, new: OffsetRange{0, 4} },
		FoldEdit{ old: OffsetRange{2, 2}, new: OffsetRange{4, 7} },
	])
	assert folded == [FoldEdit{ old: OffsetRange{0, 2}, new: OffsetRange{0, 7} }]
	assert consolidate_fold_edits([]FoldEdit{}).len == 0
}

fn test_folds_in_range_retains_original_entries_and_version_only_changes() {
	mut inlay := fixture_snapshot(12, 'aaaaaa\nbbbbbb\ncccccc\ndddddd\neeeeee', 0, [], [])
	mut writer := writer_for(&inlay)
	mut result := writer.fold([fold_input(2, 16), fold_input(4, 7), fold_input(9, 23),
		fold_input(22, 29)])
	assert result.snapshot.text() == 'aa⋯eeeee'
	mut folds := result.snapshot.folds_in_range(OffsetRange{7, 10})
	result.drop()
	mut state := writer.finish()
	state.drop()
	inlay.drop()
	mut first := folds.next() or { panic('missing') }
	mut second := folds.next() or { panic('missing') }
	assert first.id.value == 0 && second.id.value == 2
	assert folds.next() == none
	first.drop()
	second.drop()
	folds.drop()
	assert C.foldmap_close_count(12) == 1
	mut fresh := fixture_snapshot(13, 'abc', 0, [], [])
	mut map_state, mut snapshot := new_fold_map(fresh.clone())
	snapshot.drop()
	mut same := map_state.read(fresh.clone(), []InlayEdit{})
	assert same.snapshot.version == 0
	same.drop()
	fresh.drop()
	new_version := fixture_snapshot(14, 'abc', 1, [], [])
	mut changed := map_state.read(new_version, []InlayEdit{})
	assert changed.snapshot.version == 1 && changed.edits.len == 0
	changed.drop()
	map_state.drop()
}

fn test_inlay_buffer_mapping_is_composed_with_folding() {
	text := 'aXYbc\nz'
	buffer := 'abc\nz'
	state := &Fixture{ slot: 15, text: textrope.rope_from_str(&text), buffer: textrope.rope_from_str(&buffer), inlay_to_buffer: [
		0,
		1,
		1,
		1,
		2,
		3,
		4,
		5,
	], buffer_to_inlay: [0, 3, 4, 5, 6, 7] }
	C.foldmap_opened(15)
	mut inlay := fixture_services(state, 0, text.len, buffer.len)
	mut writer := writer_for(&inlay)
	mut result := writer.fold([fold_input(1, 3)])
	assert result.snapshot.text() == 'aXY⋯\nz'
	assert result.snapshot.intersects_fold(1)
	assert !result.snapshot.is_inlay_offset_folded(InlayOffset{2})
	assert result.snapshot.is_inlay_offset_folded(InlayOffset{3})
	result.drop()
	writer.drop()
	inlay.drop()
	assert C.foldmap_close_count(15) == 1
}

fn test_missing_native_services_report_unavailable() {
	mut service := InlayServices{}
	defer { service.drop() }
	if _ := service.text_summary(service.resource.get(), OffsetRange{}) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
	mut theme := ThemeService{}
	defer { theme.drop() }
	mut app := Resource{}
	defer { app.drop() }
	if _ := fold_element(FoldId{}, &app, &theme) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
}

fn test_point_and_anchor_position_inputs_and_fold_summaries() {
	mut inlay := fixture_snapshot(16, 'abc\ndef', 0, [], [])
	defer { inlay.drop() }
	mut writer := writer_for(&inlay)
	defer { writer.drop() }
	mut result := writer.fold_positions([PositionFoldInput{ range: PositionRange{ start: Point{0, 1}, end: Point{1, 1} }, placeholder: new_placeholder(FoldRenderFunction{}, PlaceholderOptions{ type_tag: 77 }) }])
	assert result.snapshot.text() == 'a⋯ef'
	anchor := inlay.anchor_at(2, .left)
	assert result.snapshot.intersects_fold_position(&BufferPosition(anchor))
	mut ranges := result.snapshot.folds_in_positions(&PositionRange{ start: MultiBufferOffset{1}, end: 6 })
	mut fold := ranges.next() or { panic('missing fold') }
	mut summary := zero_fold_summary()
	part := fold.summary()
	summary.add_summary(&part, &inlay)
	assert summary.count == 1 && inlay.resolve(summary.min_start) == 1 && inlay.resolve(summary.max_end) == 5
	mut range := zero_fold_range()
	range.add_summary(&summary)
	assert range.cmp(&fold.range, &inlay) == 0
	mut dimension := zero_buffer_offset()
	dimension.add_summary(&summary)
	assert dimension.value == 1 && dimension.cmp_range(&range, &inlay) == 0
	fold.drop()
	ranges.drop()
	result.drop()
	mut removed := writer.remove_fold_positions(&[PositionRange{ start: 0, end: Point{1, 2} }], 77)
	assert !removed.snapshot.has_folds()
	removed.drop()
	mut no_change := writer.unfold_intersecting_positions(&[PositionRange{ start: anchor, end: anchor }], true)
	assert no_change.edits.len == 0
	no_change.drop()
}

fn render_retained(retained &ChunkRenderer, app &Resource, window &Resource) {
	mut cx := new_chunk_renderer_context(window, app, 200)
	defer { cx.drop() }
	mut element := retained.render(&cx) or { panic(err) }
	assert element.kind == .empty
	element.drop()
}
