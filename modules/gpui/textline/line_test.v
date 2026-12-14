// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. and contributors.
// vtest vflags: -ownership -W -gc none
module textline

import sync.arc

fn glyph_bounds(_ int, _ f32) Size { return Size{ width: 10, height: 20 } }

fn record_primitive(mut window Window, primitive Primitive) ! { window.recorded << primitive }

fn record_layer(mut window Window, begin bool) {
	if begin { window.layers++ } else { window.layers-- }
}

fn fail_glyph(mut window Window, primitive Primitive) ! {
	if primitive.kind == .glyph { return error('glyph failure') }
	window.recorded << primitive
}

fn make_window() Window {
	return Window{ content_mask: Bounds{ origin: Point{ x: -100, y: -100 }, size: Size{ width: 1000, height: 1000 } }, emit: record_primitive, layer: record_layer }
}

fn make_app() App { return App{ text_system: arc.new(TextSystem{ bounding_box: glyph_bounds }) } }

fn make_line() ShapedLine {
	mut glyphs := []ShapedGlyph{}
	for index in 0 .. 6 {
		glyphs << ShapedGlyph{ id: u32(index), position: Point{ x: f32(index * 10), y: f32(index % 2) }, index: index, is_emoji: index == 5 }
	}
	return ShapedLine{ layout: arc.new(LineLayout{ font_size: 14, width: 60, ascent: 12, descent: 3, runs: [ShapedRun{ font_id: 4, glyphs: glyphs }], len: 6 }), text: arc.new('abcdef'.to_owned()), decoration_runs: [DecorationRun{ len: 6, color: Color{ h: 0.3 }, underline: UnderlineStyle{ thickness: 1 }, strikethrough: StrikethroughStyle{ thickness: 1 }, background_color: Color{ l: 0.7 } }] }
}

fn capture_underline(bytes ByteRange, origin Point, width f32, style &UnderlineStyle, mut window Window) {
	window.recorded << Primitive{ kind: .underline, origin: origin, width: width, underline_style: *style, bytes: bytes }
}

fn test_split_preserves_shaping_and_decorations() {
	line := make_line()
	left, right := line.split_at(2)
	assert *left.text.get() == 'ab'
	assert *right.text.get() == 'cdef'
	assert left.len() == 2 && right.len() == 4
	assert left.width() == 20 && right.width() == 40
	assert right.layout.get().runs[0].glyphs[0].position.x == 0
	assert right.layout.get().runs[0].glyphs[0].index == 0
	assert right.layout.get().runs[0].glyphs[3].is_emoji
	assert left.decoration_runs[0].len == 2 && right.decoration_runs[0].len == 4
	assert right.layout.get().ascent == 12 && right.layout.get().descent == 3
	all, empty := line.split_at(6)
	assert arc.ptr_eq(&all.text, &line.text)
	assert empty.len() == 0
}

fn test_cursor_matches_successive_split_and_repeated_boundaries() {
	line := make_line()
	mut cursor := line.cursor()
	first_empty := cursor.take_until(0)
	assert first_empty.len() == 0
	first := cursor.take_until(2)
	repeat := cursor.take_until(2)
	second := cursor.take_until(4)
	third := cursor.take_until(6)
	assert *first.text.get() == 'ab'
	assert *second.text.get() == 'cd'
	assert *third.text.get() == 'ef'
	assert repeat.len() == 0
	assert first.width() + second.width() + third.width() == line.width()
	assert second.decoration_runs[0].len == 2
	assert third.layout.get().runs[0].glyphs[1].is_emoji
	assert cursor.x_offset() == 60
}

fn test_cursor_bidi_fallback_matches_existing_visual_order_split() {
	source := make_line()
	glyphs := [ShapedGlyph{ id: 2, index: 2, position: Point{ x: 0 } },
		ShapedGlyph{ id: 3, index: 3, position: Point{ x: 10 } },
		ShapedGlyph{ id: 0, index: 0, position: Point{ x: 20 } },
		ShapedGlyph{ id: 1, index: 1, position: Point{ x: 30 } }]
	line := ShapedLine{ layout: arc.new(LineLayout{ font_size: 14, width: 40, ascent: 12, descent: 3, runs: [ShapedRun{ font_id: 4, glyphs: glyphs }], len: 4 }), text: arc.new('abcd'.to_owned()), decoration_runs: source.decoration_runs.clone() }
	mut cursor := line.cursor()
	expected, remaining := line.split_at(2)
	actual := cursor.take_until(2)
	assert *actual.text.get() == *expected.text.get()
	assert actual.layout.get().runs == expected.layout.get().runs
	tail := cursor.take_until(4)
	assert *tail.text.get() == *remaining.text.get()
}

fn test_paint_underline_handler_and_error_layer_cleanup() {
	line := make_line()
	mut app := make_app()
	mut normal := make_window()
	mut custom := make_window()
	line.paint(Point{}, 20, .left, none, mut normal, mut app) or { panic(err) }
	line.paint_with_underline_handler(Point{}, 20, .left, none, mut custom, mut app, capture_underline) or { panic(err) }
	assert normal.layers == 0 && custom.layers == 0
	assert normal.recorded.len == custom.recorded.len
	for index in 0 .. normal.recorded.len {
		assert normal.recorded[index].origin == custom.recorded[index].origin
		assert normal.recorded[index].width == custom.recorded[index].width
	}
	underlines := custom.recorded.filter(it.kind == .underline)
	assert underlines.len == 1
	assert underlines[0].bytes == ByteRange{ start: 0, end: 6 }
	assert underlines[0].width == 60
	assert underlines[0].underline_style.color == ?Color(Color{ h: 0.3 })
	assert custom.recorded.filter(it.kind == .emoji).len == 1
	mut failed := Window{ content_mask: normal.content_mask, emit: fail_glyph, layer: record_layer }
	mut got_error := false
	line.paint(Point{}, 20, .left, none, mut failed, mut app) or {
		assert err.msg() == 'glyph failure'
		got_error = true
	}
	assert got_error && failed.layers == 0
}

fn test_background_skips_empty_styles_and_wrapped_paint() {
	line := make_line()
	mut app := make_app()
	mut window := make_window()
	line.paint_background(Point{}, 20, .left, none, mut window, mut app) or { panic(err) }
	assert window.recorded.len == 1
	assert window.recorded[0].kind == .quad && window.recorded[0].width == 60
	empty := ShapedLine{ layout: line.layout.clone(), text: line.text.clone() }
	empty.paint_background(Point{}, 20, .left, none, mut window, mut app) or { panic(err) }
	assert window.recorded.len == 1
	wrapped := WrappedLine{ layout: arc.new(WrappedLineLayout{ unwrapped_layout: line.layout.clone(), wrap_width: f32(40), wrap_boundaries: [WrapBoundary{ run_ix: 0, glyph_ix: 3 }] }), text: line.text.clone(), decoration_runs: line.decoration_runs.clone() }
	mut wrap_window := make_window()
	wrapped.paint(Point{}, 20, .left, none, mut wrap_window, mut app) or { panic(err) }
	underlines := wrap_window.recorded.filter(it.kind == .underline)
	assert underlines.len == 2 && underlines[0].width == 30 && underlines[1].width == 30
	assert underlines[1].origin.y - underlines[0].origin.y == 20
	assert wrapped.len() == 6
}

fn test_zero_advance_underline_and_alignment() {
	line := ShapedLine{ layout: arc.new(LineLayout{ font_size: 14, ascent: 12, descent: 3, runs: [ShapedRun{ glyphs: [ShapedGlyph{}] }], len: 1 }), text: arc.new('a'.to_owned()), decoration_runs: [DecorationRun{ len: 1, underline: UnderlineStyle{ thickness: 1 } }] }
	mut app := make_app()
	mut window := make_window()
	line.paint_with_underline_handler(Point{ x: 10 }, 20, .center, f32(100), mut window, mut app, capture_underline) or { panic(err) }
	underline := window.recorded.filter(it.kind == .underline)[0]
	assert underline.origin.x == 55
	assert underline.width == 5
	assert aligned_origin_x(Point{ x: 10 }, 100, 0, .right, line.layout.get(), none) == 110
}

fn test_with_len_consumes_and_retains_shared_text() {
	line := make_line()
	text_owner := line.text.clone()
	adjusted := line.with_len(1)
	assert adjusted.len() == 1 && adjusted.width() == 60
	assert arc.ptr_eq(&adjusted.text, &text_owner)
}
