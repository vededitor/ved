// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module wrapmap

import sync.arc

#include "@VMODROOT/modules/editor/wrapmap/test_counters.h"

fn C.zed_wrap_reset()
fn C.zed_wrap_hit(int)
fn C.zed_wrap_count(int) int
fn C.zed_wrap_set(int, int)

fn fixture_release(r &NativeResource) { C.zed_wrap_hit(int(r.handle)) }

fn fixture_cancel(_ &NativeResource, _ u64) { C.zed_wrap_hit(5) }

fn fixture_font(_ &NativeResource, font &Font) !u64 {
	assert font.family == 'fixture'
	return 7
}

fn fixture_width(_ &NativeResource, id u64, size f32, _ rune) !f32 {
	assert id == 7 && size == 14
	C.zed_wrap_hit(6)
	return 3
}

fn fixture_invisible(_ &NativeResource, ch rune) !bool {
	return ch in [rune(0x7f), rune(0x80), rune(0x81), rune(0x200d)]
}

fn fixture_grapheme(_ &NativeResource, text &string, _ int, end int) !bool {
	return end == text.len || !text[end..].starts_with('\u0301')
}

fn fixture_replacement(_ &NativeResource, ch rune) !Replacement {
	return if ch == 0x200d {
		Replacement{}
	} else {
		Replacement{ present: true, value: if ch == 0x7f { rune(0x2421) } else { rune(0xfffd) } }
	}
}

fn fixture_yield(_ &NativeResource) ! { C.zed_wrap_hit(7) }

fn fixture_notify(_ &NativeResource) ! { C.zed_wrap_hit(8) }

fn fixture_convert(_ &NativeResource, _ CoordinateConversion, p Point, _ Bias) !Point { return p }

fn fixture_clip(_ &NativeResource, p Point, _ Bias) !Point { return p }

fn fixture_styles(_ &NativeResource, chunks []Chunk, options ChunkOptions) ![]Chunk {
	if options.syntax { C.zed_wrap_hit(9) }
	if options.diagnostics { C.zed_wrap_hit(10) }
	return chunks
}

fn fixture_wrap(_ &NativeResource, request WrapRequest) ![]Boundary {
	assert request.font_id == 7
	assert request.font_size == 14
	mut boundaries := []Boundary{}
	mut width := f32(0)
	mut bytes := 0
	for i in 0 .. request.fragments.len {
		f := &request.fragments[i]
		if f.is_element {
			if width > 0 && width + f.width > request.wrap_width {
				boundaries << Boundary{ ix: bytes }
				width = 0
			}
			width += f.width
			bytes += f.len_utf8
		} else {
			for ch in f.text.runes() {
				if ch == `\n` {
					bytes++
					width = 0
					continue
				}
				if width > 0 && width + 1 > request.wrap_width {
					boundaries << Boundary{ ix: bytes }
					width = 0
				}
				width++
				bytes += int(rune_width(ch))
			}
		}
	}
	return boundaries
}

fn fixture_dispatch(r &NativeResource, work Work, timeout u64) !Dispatch {
	C.zed_wrap_hit(11)
	C.zed_wrap_set(12, int(timeout))
	mut owned := work
	result := owned.run()!
	if r.label == 'defer' {
		return Dispatch{ tasks: [Task{ resource: arc.new(NativeResource{ handle: 4, release: fixture_release }), id: 1, cancel: fixture_cancel, outputs: [result] }] }
	}
	return Dispatch{ results: [result] }
}

fn fixture_poll(_ &NativeResource, task &Task) !PollResult {
	if C.zed_wrap_count(13) == 0 { return PollResult{} }
	return PollResult{ results: [WorkResult{ snapshot: task.outputs[0].snapshot.clone(), edits: task.outputs[0].edits.clone() }] }
}

fn fixture_services(deferred bool) arc.Arc[Services] {
	return arc.new(Services{ resource: arc.new(NativeResource{ handle: 1, label: if deferred {
		'defer'.to_owned()
	} else {
		'inline'.to_owned()
	}, release: fixture_release }), resolve_font: fixture_font, layout_width: fixture_width, is_invisible: fixture_invisible, standalone_grapheme: fixture_grapheme, replacement: fixture_replacement, wrap_line: fixture_wrap, dispatch: fixture_dispatch, poll_task: fixture_poll, yield_now: fixture_yield, notify: fixture_notify })
}

fn fixture_tab(text string, version u64) TabSnapshot {
	mut rows := []RowInfo{}
	count := summary_from(&text).lines.row + 1
	for row in 0 .. count {
		rows << RowInfo{ has_buffer_id: true, buffer_id: 9, has_buffer_row: true, buffer_row: row, has_multibuffer_row: true, multibuffer_row: row, diff_status: 8, has_expand_info: true, expand_info: 13 }
	}
	chunk := plain_chunk(text.clone())
	return tab_snapshot(TabData{ text: text, rows: rows, chunks: [chunk], resource: arc.new(NativeResource{ handle: 3, release: fixture_release }), convert: fixture_convert, clip_point: fixture_clip, style_chunks: fixture_styles }, version, 4)
}

fn rendered(snapshot &WrapSnapshot) string {
	mut chunks := snapshot.chunks(RowRange{ end: snapshot.max_point().row() + 1 }, ChunkOptions{}) or { panic(err) }
	mut text := ''
	for {
		chunk := chunks.next() or { break }
		text += chunk.text
	}
	return text
}

fn fixture_snapshot(text string, width f32) WrapSnapshot {
	services := fixture_services(false)
	mut snapshot := new_snapshot(fixture_tab(text, 0))
	mut builder := new_fragment_builder(services, &Font{ family: 'fixture'.to_owned() }, 14) or { panic(err) }
	tab := snapshot.deref().clone()
	range := PointRange{ end: tab.max_point() }
	snapshot.update(tab, &[TabEdit{ old: range, new: range }], width, IndentAdjustment{ kind: .no_indent }, mut builder) or { panic(err) }
	return snapshot
}

fn test_point_dimensions_summaries_indent_and_patch_composition() {
	assert Point{ row: 2, column: 3 }.add(Point{ column: 4 }) == Point{ row: 2, column: 7 }
	assert Point{ row: 2, column: 3 }.add(Point{ row: 1, column: 4 }) == Point{ row: 3, column: 4 }
	text := 'éab\nx🙂'
	summary := summary_from(&text)
	assert summary.lines == Point{ row: 1, column: 5 }
	assert summary.first_line_chars == 3 && summary.last_line_chars == 2
	mut total := TransformSummary{}
	iso := isomorphic(summary)
	wrapped := wrap_transform(2)
	total.add_summary(&iso.summary)
	total.add_summary(&wrapped.summary)
	assert total.has_wraps()
	assert indent_adjustment_for(.extra_two, 4).columns == 8
	a := WrapPatch{ edits: [WrapEdit{ old: RowRange{ start: 2, end: 4 }, new: RowRange{ start: 2, end: 5 } }] }
	b := WrapPatch{ edits: [WrapEdit{ old: RowRange{ start: 4, end: 6 }, new: RowRange{ start: 4, end: 5 } }] }
	composed := row_patch_compose(&a, &b)
	assert composed.edits == [WrapEdit{ old: RowRange{ start: 2, end: 5 }, new: RowRange{ start: 2, end: 5 } }]
	edits := consolidate_wrap_edits([
		WrapEdit{ old: RowRange{ end: 2 }, new: RowRange{ end: 3 } },
		WrapEdit{ old: RowRange{ start: 2, end: 5 }, new: RowRange{ start: 3, end: 6 } },
		WrapEdit{ old: RowRange{ start: 8, end: 9 }, new: RowRange{ start: 9, end: 10 } },
	])
	assert edits.len == 2
	assert edits[0].old.end == 5 && edits[0].new.end == 6
}

fn test_full_wrapping_unicode_chunks_coordinate_cursor_and_row_metadata() {
	snapshot := fixture_snapshot('abé🙂cd\nxy'.to_owned(), 3)
	assert rendered(&snapshot) == 'abé\n🙂cd\nxy'
	assert snapshot.max_point().point == Point{ row: 2, column: 2 }
	assert snapshot.line_len(0) == 4 && snapshot.line_len(1) == 6
	assert snapshot.to_tab_point(WrapPoint.new(1, 0)) == Point{ column: 4 }
	assert snapshot.tab_point_to_wrap_point(Point{ column: 4 }).point == Point{ row: 1 }
	assert (snapshot.to_point(WrapPoint.new(2, 1), .left) or { panic(err) }) == Point{ row: 1, column: 1 }
	assert (snapshot.make_wrap_point(Point{ row: 1, column: 1 }, .right) or { panic(err) }).point == Point{ row: 2, column: 1 }
	mut cursor := snapshot.wrap_point_cursor()
	assert cursor.map(Point{ row: 1, column: 1 }).point == Point{ row: 2, column: 1 }
	assert cursor.map(Point{ column: 1 }).point == Point{ column: 1 }
	cursor.reset()
	assert cursor.map(Point{ column: 4 }).row() == 1
	mut rows := snapshot.row_infos(0)
	first := rows.next() or { panic('first') }
	soft := rows.next() or { panic('soft') }
	last := rows.next() or { panic('last') }
	assert first.has_buffer_row && first.buffer_row == 0 && first.expand_info == 13
	assert !soft.has_buffer_id && !soft.has_buffer_row && !soft.has_multibuffer_row && !soft.has_expand_info && soft.has_wrapped_buffer_row && soft.wrapped_buffer_row == 0 && soft.diff_status == 8
	assert last.has_buffer_row && last.buffer_row == 1
	rows.seek(1)
	assert !(rows.next() or { panic('seek') }).has_buffer_row
	for start in u32(0) .. snapshot.max_point().row() + 1 {
		for end in start .. snapshot.max_point().row() + 2 {
			mut chunks := snapshot.chunks(RowRange{ start: start, end: end }, ChunkOptions{}) or { panic(err) }
			mut text := ''
			for {
				chunk := chunks.next() or { break }
				text += chunk.text
			}
			assert snapshot.text_summary_for_range(RowRange{ start: start, end: end }) == summary_from(&text)
		}
	}
}

fn test_source_previous_row_boundary_quirks_and_next_boundary() {
	one := fixture_snapshot('12345\n1234'.to_owned(), 3)
	assert rendered(&one) == '123\n45\n123\n4'
	assert one.prev_row_boundary(one.max_point()) == 0
	two := fixture_snapshot('1234\n5678\n9'.to_owned(), 3)
	assert two.prev_row_boundary(two.max_point()) == 0
	three := fixture_snapshot('123\n4567\n\n89'.to_owned(), 4)
	assert three.prev_row_boundary(three.max_point()) == 2
	four := fixture_snapshot('12\n3456\n\n'.to_owned(), 3)
	assert four.prev_row_boundary(four.max_point()) == 3
	assert (three.next_row_boundary(WrapPoint.new(0, 0)) or { 99 }) == 1
}

fn test_invisible_fragments_replacement_cache_and_element_widths() {
	C.zed_wrap_reset()
	services := fixture_services(false)
	mut builder := new_fragment_builder(services, &Font{ family: 'fixture'.to_owned() }, 14) or { panic(err) }
	mut fragments := []LineFragment{}
	text := 'ab\u007fcd\u0080\u0081e'
	builder.push_fragments(mut fragments, &text) or { panic(err) }
	assert fragments.len == 6
	assert fragments[1].is_element && fragments[1].len_utf8 == 1 && fragments[1].width == 3
	assert fragments[3].len_utf8 == 2 && fragments[4].len_utf8 == 2
	assert C.zed_wrap_count(6) == 2
	mut unchanged := []LineFragment{}
	cluster := 'a\u200db'
	builder.push_fragments(mut unchanged, &cluster) or { panic(err) }
	assert unchanged.len == 1 && unchanged[0].text == cluster
	mut combining := []LineFragment{}
	mark := '\u007f\u0301'
	builder.push_fragments(mut combining, &mark) or { panic(err) }
	assert combining.len == 1 && !combining[0].is_element
	snapshot := fixture_snapshot('a\u007fb'.to_owned(), 3)
	assert rendered(&snapshot) == 'a\n\u007f\nb'
}

fn test_synthetic_indent_chunk_slicing_masks_and_seeking() {
	mut snapshot := new_snapshot(fixture_tab('abcde'.to_owned(), 0))
	left := 'ab'
	right := 'cde'
	snapshot.transforms = [isomorphic(summary_from(&left)), wrap_transform(2),
		isomorphic(summary_from(&right))]
	snapshot.interpolated = false
	assert rendered(&snapshot) == 'ab\n  cde'
	assert (snapshot.soft_wrap_indent(0) or { 99 }) == 2
	mut chunks := snapshot.chunks(RowRange{ end: 1 }, ChunkOptions{ syntax: true, diagnostics: true }) or { panic(err) }
	assert (chunks.next() or { panic('text') }).text == 'ab'
	nl := chunks.next() or { panic('newline') }
	assert nl.text == '\n' && nl.chars == Bitmap{}
	chunks.seek(RowRange{ start: 1, end: 2 }) or { panic(err) }
	assert (chunks.next() or { panic('indent') }).text == '  '
	body := chunks.next() or { panic('body') }
	assert body.text == 'cde' && body.chars.lo == 7
	assert (snapshot.clip_point(WrapPoint.new(1, 1), .left) or { panic(err) }).point == Point{ column: 1 }
	assert (snapshot.clip_point(WrapPoint.new(1, 1), .right) or { panic(err) }).point == Point{ row: 1, column: 2 }
}

fn test_interpolation_incremental_rewrap_and_deleted_text() {
	mut snapshot := fixture_snapshot('abcdef\nxy'.to_owned(), 3)
	change := TabEdit{ old: PointRange{ start: Point{ column: 1 }, end: Point{ column: 2 } }, new: PointRange{ start: Point{ column: 1 }, end: Point{ column: 3 } } }
	patch := snapshot.interpolate(fixture_tab('aQQcdef\nxy'.to_owned(), 1), &[change])
	assert snapshot.is_interpolated()
	assert rendered(&snapshot) == 'aQQc\ndef\nxy'
	assert patch.edits.len == 1
	services := fixture_services(false)
	mut builder := new_fragment_builder(services, &Font{ family: 'fixture'.to_owned() }, 14) or { panic(err) }
	tab := snapshot.deref().clone()
	whole := PointRange{ end: tab.max_point() }
	snapshot.update(tab, &[TabEdit{ old: whole, new: whole }], 3, IndentAdjustment{}, mut builder) or { panic(err) }
	assert !snapshot.is_interpolated()
	assert rendered(&snapshot) == 'aQQ\ncde\nf\nxy'
	old := snapshot.deref().max_point()
	snapshot.interpolate(fixture_tab(''.to_owned(), 2), &[TabEdit{ old: PointRange{ end: old }, new: PointRange{} }])
	assert snapshot.max_point().point == Point{}
	assert rendered(&snapshot) == ''
}

fn test_pending_work_interpolation_completion_and_cancellation_policy() {
	C.zed_wrap_reset()
	services := fixture_services(true)
	text := 'abc\n'.repeat(100)
	mut state, initial := new_map(fixture_tab(text, 0), Font{ family: 'fixture'.to_owned() }, 14, f32(2), services.clone()) or { panic(err) }
	assert state.is_rewrapping()
	assert C.zed_wrap_count(12) == 5
	assert initial.is_interpolated()
	assert !(state.poll() or { panic(err) })
	changed := 'zabc\n' + 'abc\n'.repeat(99)
	edit := TabEdit{ old: PointRange{}, new: PointRange{ end: Point{ column: 1 } } }
	synced := state.sync(fixture_tab(changed, 1), [edit]) or { panic(err) }
	assert synced.snapshot.is_interpolated()
	assert state.is_rewrapping()
	C.zed_wrap_set(13, 1)
	assert state.poll() or { panic(err) }
	assert !state.is_rewrapping()
	assert state.current_snapshot().deref().version == 1
	assert C.zed_wrap_count(8) == 1
	assert !(state.set_wrap_width(f32(2)) or { panic(err) })
	assert !(state.set_soft_wrap_indent(.same) or { panic(err) })
	assert state.set_wrap_width(none) or { panic(err) }
	assert !state.is_rewrapping()
	assert state.current_snapshot().max_point().row() == 100
}

fn test_yield_threshold_and_missing_native_services() {
	C.zed_wrap_reset()
	snapshot := fixture_snapshot('ab\n'.repeat(101), 1)
	assert snapshot.max_point().row() == 202
	assert C.zed_wrap_count(7) == 1
	services := arc.new(Services{})
	if _ := new_fragment_builder(services, &Font{}, 14) {
		assert false
	} else {
		assert err.msg().contains('resolve_font')
	}
}

fn release_pending_scope(services &arc.Arc[Services]) {
	mut state, initial := new_map(fixture_tab('abc\n'.repeat(100), 0), Font{ family: 'fixture'.to_owned() }, 14, f32(2), services.clone()) or { panic(err) }
	assert state.is_rewrapping()
	assert C.zed_wrap_count(4) == 0
	drop_owned(state)
	assert services.strong_count() == 1
	assert C.zed_wrap_count(4) == 1 && C.zed_wrap_count(5) == 1
	assert C.zed_wrap_count(3) == 0
	assert initial.deref().data.strong_count() == 1
	drop_owned(initial)
}

fn test_exact_native_task_service_and_retained_snapshot_release() {
	C.zed_wrap_reset()
	mut services := fixture_services(true)
	release_pending_scope(&services)
	assert C.zed_wrap_count(3) == 1
	services.drop()
	assert C.zed_wrap_count(1) == 1
}

fn release_inline_scope(services &arc.Arc[Services]) {
	mut state, initial := new_map(fixture_tab('abc'.to_owned(), 0), Font{ family: 'fixture'.to_owned() }, 14, f32(2), services.clone()) or { panic(err) }
	assert !state.is_rewrapping()
	synced := state.sync(fixture_tab('aQbc'.to_owned(), 1), [TabEdit{ old: PointRange{ start: Point{ column: 1 }, end: Point{ column: 1 } }, new: PointRange{ start: Point{ column: 1 }, end: Point{ column: 2 } } }]) or { panic(err) }
	drop_owned(state)
	assert services.strong_count() == 1
	assert initial.deref().data.strong_count() == 1
	assert synced.snapshot.deref().data.strong_count() == 1
	drop_owned(initial)
	assert C.zed_wrap_count(3) == 1
	drop_owned(synced)
}

fn test_inline_work_releases_native_owners() {
	C.zed_wrap_reset()
	mut services := fixture_services(false)
	release_inline_scope(&services)
	assert C.zed_wrap_count(3) == 2
	services.drop()
	assert C.zed_wrap_count(1) == 1
}

fn release_completed_scope(services &arc.Arc[Services], deferred bool) {
	mut state, initial := new_map(fixture_tab('abc\n'.repeat(100), 0), Font{ family: 'fixture'.to_owned() }, 14, f32(2), services.clone()) or { panic(err) }
	if deferred {
		assert state.is_rewrapping()
		C.zed_wrap_set(13, 1)
		assert state.poll() or { panic(err) }
	}
	assert !state.is_rewrapping()
	drop_owned(state)
	assert services.strong_count() == 1
	assert initial.deref().data.strong_count() == 1
	drop_owned(initial)
}

fn test_completed_dispatch_and_poll_release_native_owners() {
	C.zed_wrap_reset()
	mut immediate := fixture_services(false)
	release_completed_scope(&immediate, false)
	assert C.zed_wrap_count(3) == 1
	immediate.drop()
	assert C.zed_wrap_count(1) == 1
	C.zed_wrap_reset()
	mut pending := fixture_services(true)
	release_completed_scope(&pending, true)
	assert C.zed_wrap_count(3) == 1 && C.zed_wrap_count(4) == 1 && C.zed_wrap_count(5) == 1
	pending.drop()
	assert C.zed_wrap_count(1) == 1
}
