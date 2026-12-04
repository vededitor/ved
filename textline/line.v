// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. and contributors.
module textline

import sync.arc

// Pre-computed glyph data for efficient painting without per-glyph cache lookups.
// This is produced by ShapedLine.compute_glyph_raster_data during prepaint
// and consumed by ShapedLine.paint_with_raster_data during paint.
pub struct GlyphRasterData {
pub:
	// The raster bounds for each glyph, in paint order.
	bounds []Bounds
	// The render params for each glyph (needed for sprite atlas lookup).
	params []RenderGlyphParams
}

// Set the text decoration for a run of text.
pub struct DecorationRun {
pub mut:
	// The length of the run in utf-8 bytes.
	len u32
	// The color for this run.
	color Color
	// The background color for this run.
	background_color ?Color
	// The underline style for this run.
	underline ?UnderlineStyle
	// The strikethrough style for this run.
	strikethrough ?StrikethroughStyle
}

// A line of text that has been shaped and decorated.
pub struct ShapedLine {
pub:
	layout arc.Arc[LineLayout]
	// The text that was shaped for this line. SharedString uses actual shared ownership.
	text            arc.Arc[string]
	decoration_runs []DecorationRun
}

pub fn (line &ShapedLine) clone() ShapedLine {
	return ShapedLine{ layout: line.layout.clone(), text: line.text.clone(), decoration_runs: line.decoration_runs.clone() }
}

// Returns a forward-only cursor for this shaped line.
pub fn (line &'a ShapedLine) cursor['a]() ShapedLineCursor['a] {
	assert line.len() == line.text.get().len, 'cannot split a shaped line with an adjusted length'
	mut byte_ordered := true
	mut previous := -1
	for run in line.layout.get().runs {
		for glyph in run.glyphs {
			if glyph.index < previous { byte_ordered = false }
			previous = glyph.index
		}
	}
	mut remainder := ?ShapedLine(none)
	if !byte_ordered { remainder = line.clone() }
	return ShapedLineCursor['a]{ line: line, unordered_remainder: remainder }
}

// The length of the line in utf-8 bytes.
pub fn (line &ShapedLine) len() int { return line.layout.get().len }

// The width of the shaped line in pixels.
// This is the glyph advance width computed by the text shaping system and is useful for
// incrementally advancing a pen when painting multiple fragments on the same row.
pub fn (line &ShapedLine) width() f32 { return line.layout.get().width }

// Override the len, useful if you're rendering text a as text b (e.g. rendering invisibles).
pub fn (line ShapedLine) with_len(len int) ShapedLine {
	layout := line.layout.get()
	new_layout := LineLayout{ font_size: layout.font_size, width: layout.width, ascent: layout.ascent, descent: layout.descent, runs: clone_runs(&layout.runs), len: len }
	return ShapedLine{ layout: arc.new(new_layout), text: line.text, decoration_runs: line.decoration_runs }
}

pub type UnderlineHandler = fn (ByteRange, Point, f32, &UnderlineStyle, mut Window)

fn default_underline(_ ByteRange, origin Point, width f32, style &UnderlineStyle, mut window Window) {
	window.paint_underline(origin, width, style)
}

// Paint the line of text to the window.
pub fn (line &ShapedLine) paint(origin Point, line_height f32, align TextAlign, align_width ?f32, mut window Window, mut app App) ! {
	line.paint_with_underline_handler(origin, line_height, align, align_width, mut window, mut app, default_underline)!
}

// Paint the line with a handler for each underline.
pub fn (line &ShapedLine) paint_with_underline_handler(origin Point, line_height f32, align TextAlign, align_width ?f32, mut window Window, mut app App, paint_underline UnderlineHandler) ! {
	paint_line(origin, line.layout.get(), line_height, align, align_width, &line.decoration_runs, &[]WrapBoundary{}, mut window, mut app, paint_underline)!
}

// Paint the background of the line to the window.
pub fn (line &ShapedLine) paint_background(origin Point, line_height f32, align TextAlign, align_width ?f32, mut window Window, mut app App) ! {
	if !has_background(&line.decoration_runs) { return }
	paint_line_background(origin, line.layout.get(), line_height, align, align_width, &line.decoration_runs, &[]WrapBoundary{}, mut window, mut app)!
}

// Split this shaped line at a byte index, returning (prefix, suffix).
// - prefix contains glyphs for bytes [0, byte_index) with original positions.
//   Its width equals the x-advance up to the split point.
// - suffix contains glyphs for bytes [byte_index, len) with positions
//   shifted left so the first glyph starts at x=0, and byte indices rebased to 0.
// - Decoration runs are partitioned at the boundary; a run that straddles it is
//   split into two with adjusted lengths.
// - font_size, ascent, and descent are copied to both halves.
pub fn (line &ShapedLine) split_at(byte_index int) (ShapedLine, ShapedLine) {
	left_layout, right_layout := line.layout.get().split_at(byte_index)
	// Partition decoration runs. A run straddling the boundary is split into two.
	mut left_decorations := []DecorationRun{}
	mut right_decorations := []DecorationRun{}
	mut decoration_offset := u32(0)
	split_point := u32(byte_index)
	for decoration in line.decoration_runs {
		run_end := decoration_offset + decoration.len
		if run_end <= split_point {
			left_decorations << decoration
		} else if decoration_offset >= split_point {
			right_decorations << decoration
		} else {
			mut left := decoration
			left.len = split_point - decoration_offset
			mut right := decoration
			right.len = run_end - split_point
			left_decorations << left
			right_decorations << right
		}
		decoration_offset = run_end
	}
	// Split text.
	left_text := if byte_index == line.text.get().len {
		line.text.clone()
	} else {
		arc.new((*line.text.get())[..byte_index])
	}
	right_text := if byte_index == 0 {
		line.text.clone()
	} else {
		arc.new((*line.text.get())[byte_index..])
	}
	return ShapedLine{ layout: arc.new(left_layout), text: left_text, decoration_runs: left_decorations }, ShapedLine{ layout: arc.new(right_layout), text: right_text, decoration_runs: right_decorations }
}

// Incrementally splits a ShapedLine at increasing UTF-8 byte boundaries.
// Each piece preserves the original glyphs and decorations, rebased as in
// ShapedLine.split_at. Byte-ordered glyphs are advanced in linear time,
// copying each glyph and byte at most once; visually reordered glyphs fall
// back to the existing split operation.
pub struct ShapedLineCursor['a] {
	line &'a ShapedLine
mut:
	// Bidirectional shaping can put glyphs out of byte order.
	unordered_remainder ?ShapedLine
	byte_index          int
	run_index           int
	glyph_index         int
	decoration_index    int
	decoration_offset   u32
	offset_x            f32
}

// Takes the bytes since the previous boundary.
// Panics if the boundary precedes the previous one, exceeds the line's
// length, or falls inside a UTF-8 character.
pub fn (mut cursor ShapedLineCursor['a]) take_until['a](byte_index int) ShapedLine {
	assert byte_index >= cursor.byte_index, 'split boundary moved backwards'
	assert byte_index <= cursor.line.len(), 'split boundary exceeds line length'
	text := cursor.line.text.get()
	assert byte_index == text.len || ((*text)[byte_index] & 0xc0) != 0x80, 'split boundary is not a UTF-8 character boundary'
	previous_index := cursor.byte_index
	previous_x := cursor.offset_x
	if remainder := cursor.unordered_remainder {
		piece, rest := remainder.split_at(byte_index - previous_index)
		cursor.unordered_remainder = rest
		cursor.byte_index = byte_index
		cursor.offset_x = cursor.line.layout.get().x_for_index(byte_index)
		return piece
	}
	mut runs := []ShapedRun{}
	layout := cursor.line.layout.get()
	mut next_x := layout.width
	for cursor.run_index < layout.runs.len {
		run := &layout.runs[cursor.run_index]
		start := cursor.glyph_index
		for cursor.glyph_index < run.glyphs.len {
			if run.glyphs[cursor.glyph_index].index >= byte_index { break }
			cursor.glyph_index++
		}
		end := cursor.glyph_index
		if start < end {
			mut glyphs := []ShapedGlyph{}
			for glyph in run.glyphs[start..end] {
				glyphs << ShapedGlyph{ id: glyph.id, position: Point{ x: glyph.position.x - previous_x, y: glyph.position.y }, index: glyph.index - previous_index, is_emoji: glyph.is_emoji }
			}
			runs << ShapedRun{ font_id: run.font_id, glyphs: glyphs }
		}
		if cursor.glyph_index < run.glyphs.len {
			next_x = run.glyphs[cursor.glyph_index].position.x
			break
		}
		cursor.run_index++
		cursor.glyph_index = 0
	}
	mut decorations := []DecorationRun{}
	for cursor.decoration_index < cursor.line.decoration_runs.len {
		decoration := &cursor.line.decoration_runs[cursor.decoration_index]
		if !(cursor.decoration_offset < u32(byte_index) || (decoration.len == 0 && cursor.decoration_offset == u32(byte_index))) {
			break
		}
		end := cursor.decoration_offset + decoration.len
		start := u32(max_int(int(cursor.decoration_offset), previous_index))
		len := u32(min_int(int(end), byte_index)) - start
		if len > 0 || decoration.len == 0 {
			mut item := *decoration
			item.len = len
			decorations << item
		}
		if end <= u32(byte_index) {
			cursor.decoration_index++
			cursor.decoration_offset = end
		} else {
			break
		}
	}
	cursor.byte_index = byte_index
	cursor.offset_x = next_x
	return ShapedLine{ layout: arc.new(LineLayout{ font_size: layout.font_size, width: next_x - previous_x, ascent: layout.ascent, descent: layout.descent, runs: runs, len: byte_index - previous_index }), text: arc.new((*text)[previous_index..byte_index]), decoration_runs: decorations }
}

// Returns the original line's x position at the current boundary.
pub fn (cursor &ShapedLineCursor['a]) x_offset['a]() f32 { return cursor.offset_x }

// Paint this layout to the window, using the given decoration runs to color
// glyphs and draw underlines and strikethroughs.
// This is a lower-level alternative to ShapedLine.paint for callers that
// hold a bare layout and track decorations themselves.
pub fn (layout &LineLayout) paint(origin Point, line_height f32, align TextAlign, align_width ?f32, decoration_runs &[]DecorationRun, mut window Window, mut app App) ! {
	paint_line(origin, layout, line_height, align, align_width, decoration_runs, &[]WrapBoundary{}, mut window, mut app, default_underline)!
}

// Paint the background of this layout to the window, using the given
// decoration runs to determine background colors.
// This is a lower-level alternative to ShapedLine.paint_background for
// callers that hold a bare layout and track decorations themselves.
pub fn (layout &LineLayout) paint_background(origin Point, line_height f32, align TextAlign, align_width ?f32, decoration_runs &[]DecorationRun, mut window Window, mut app App) ! {
	if !has_background(decoration_runs) { return }
	paint_line_background(origin, layout, line_height, align, align_width, decoration_runs, &[]WrapBoundary{}, mut window, mut app)!
}

// A line of text that has been shaped, decorated, and wrapped by the text layout system.
pub struct WrappedLine {
pub:
	layout arc.Arc[WrappedLineLayout]
	// The text that was shaped for this line.
	text            arc.Arc[string]
	decoration_runs []DecorationRun
}

// The length of the underlying, unwrapped layout, in utf-8 bytes.
pub fn (line &WrappedLine) len() int { return line.layout.get().unwrapped_layout.get().len }

// Paint this line of text to the window.
pub fn (line &WrappedLine) paint(origin Point, line_height f32, align TextAlign, bounds ?Bounds, mut window Window, mut app App) ! {
	align_width := if value := bounds {
		?f32(value.size.width)
	} else {
		line.layout.get().wrap_width
	}
	paint_line(origin, line.layout.get().unwrapped_layout.get(), line_height, align, align_width, &line.decoration_runs, &line.layout.get().wrap_boundaries, mut window, mut app, default_underline)!
}

// Paint the background of line of text to the window.
pub fn (line &WrappedLine) paint_background(origin Point, line_height f32, align TextAlign, bounds ?Bounds, mut window Window, mut app App) ! {
	align_width := if value := bounds {
		?f32(value.size.width)
	} else {
		line.layout.get().wrap_width
	}
	if !has_background(&line.decoration_runs) { return }
	paint_line_background(origin, line.layout.get().unwrapped_layout.get(), line_height, align, align_width, &line.decoration_runs, &line.layout.get().wrap_boundaries, mut window, mut app)!
}

struct ActiveUnderline {
mut:
	active bool
	origin Point
	style  UnderlineStyle
	bytes  ByteRange
}

struct ActiveStrike {
mut:
	active bool
	origin Point
	style  StrikethroughStyle
}

struct ActiveBackground {
mut:
	active bool
	origin Point
	color  Color
}

fn underline_equal(option ?UnderlineStyle, style UnderlineStyle) bool {
	if value := option { return value == style }
	return false
}

fn strike_equal(option ?StrikethroughStyle, style StrikethroughStyle) bool {
	if value := option { return value == style }
	return false
}

fn color_equal(option ?Color, color Color) bool {
	if value := option { return value == color }
	return false
}

fn peek_wrap(wraps &[]WrapBoundary, index int) ?WrapBoundary {
	if index < wraps.len { return (*wraps)[index] }
	return none
}

fn paint_line(origin Point, layout &LineLayout, line_height f32, align TextAlign, align_width ?f32, decoration_runs &[]DecorationRun, wrap_boundaries &[]WrapBoundary, mut window Window, mut app App, paint_underline UnderlineHandler) ! {
	window.layer(mut window, true)
	defer { window.layer(mut window, false) }
	padding_top := (line_height - layout.ascent - layout.descent) / 2
	baseline_offset := Point{ y: padding_top + layout.ascent }
	underline_offset := underline_y_offset(line_height, layout.ascent, layout.descent)
	mut decoration_index := 0
	mut wrap_index := 0
	mut run_end := 0
	mut color := Color{}
	mut current_underline := ActiveUnderline{}
	mut current_strikethrough := ActiveStrike{}
	text_system := app.text_system.clone()
	mut glyph_origin := Point{ x: aligned_origin_x(origin, align_width or { layout.width }, 0, align, layout, peek_wrap(wrap_boundaries, wrap_index)), y: origin.y }
	mut prev_glyph_position := Point{}
	mut max_glyph_size := Size{}
	mut first_glyph_x := origin.x
	for run_ix, run in layout.runs {
		max_glyph_size = (text_system.get().bounding_box)(run.font_id, layout.font_size)
		for glyph_ix, glyph in run.glyphs {
			glyph_origin.x += glyph.position.x - prev_glyph_position.x
			if glyph_ix == 0 && run_ix == 0 { first_glyph_x = glyph_origin.x }
			if wrap_index < wrap_boundaries.len && (*wrap_boundaries)[wrap_index] == WrapBoundary{ run_ix: run_ix, glyph_ix: glyph_ix } {
				wrap_index++
				if current_underline.active {
					if glyph_origin.x == current_underline.origin.x {
						current_underline.origin.x -= max_glyph_size.width / 2
					}
					paint_underline(current_underline.bytes, current_underline.origin, glyph_origin.x - current_underline.origin.x, &current_underline.style, mut window)
					if glyph.index < run_end {
						current_underline.origin.x = origin.x
						current_underline.origin.y += line_height
					} else {
						current_underline.active = false
					}
				}
				if current_strikethrough.active {
					if glyph_origin.x == current_strikethrough.origin.x {
						current_strikethrough.origin.x -= max_glyph_size.width / 2
					}
					window.paint_strikethrough(current_strikethrough.origin, glyph_origin.x - current_strikethrough.origin.x, &current_strikethrough.style)
					if glyph.index < run_end {
						current_strikethrough.origin.x = origin.x
						current_strikethrough.origin.y += line_height
					} else {
						current_strikethrough.active = false
					}
				}
				glyph_origin.x = aligned_origin_x(origin, align_width or { layout.width }, glyph.position.x, align, layout, peek_wrap(wrap_boundaries, wrap_index))
				glyph_origin.y += line_height
			}
			prev_glyph_position = glyph.position
			mut finished_underline := ActiveUnderline{}
			mut finished_strikethrough := ActiveStrike{}
			if glyph.index >= run_end {
				// ignore style runs that apply to a partial glyph
				for decoration_index < decoration_runs.len {
					style := &(*decoration_runs)[decoration_index]
					if glyph.index < run_end + int(style.len) { break }
					run_end += int(style.len)
					decoration_index++
				}
				if decoration_index < decoration_runs.len {
					style_run := &(*decoration_runs)[decoration_index]
					decoration_index++
					style_run_start := run_end
					if current_underline.active {
						if !underline_equal(style_run.underline, current_underline.style) {
							finished_underline = current_underline
							current_underline.active = false
						} else {
							current_underline.bytes.end = style_run_start + int(style_run.len)
						}
					}
					if run_underline := style_run.underline {
						if !current_underline.active {
							current_underline = ActiveUnderline{ active: true, origin: Point{ x: glyph_origin.x, y: glyph_origin.y + underline_offset }, style: UnderlineStyle{ color: run_underline.color or { style_run.color }, thickness: run_underline.thickness, wavy: run_underline.wavy }, bytes: ByteRange{ start: style_run_start, end: style_run_start + int(style_run.len) } }
						}
					}
					if current_strikethrough.active && !strike_equal(style_run.strikethrough, current_strikethrough.style) {
						finished_strikethrough = current_strikethrough
						current_strikethrough.active = false
					}
					if run_strikethrough := style_run.strikethrough {
						if !current_strikethrough.active {
							current_strikethrough = ActiveStrike{ active: true, origin: Point{ x: glyph_origin.x, y: glyph_origin.y + ((layout.ascent * f32(0.5) + baseline_offset.y) * f32(0.5)) }, style: StrikethroughStyle{ color: run_strikethrough.color or { style_run.color }, thickness: run_strikethrough.thickness } }
						}
					}
					run_end += int(style_run.len)
					color = style_run.color
				} else {
					run_end = layout.len
					finished_underline = current_underline
					current_underline.active = false
					finished_strikethrough = current_strikethrough
					current_strikethrough.active = false
				}
			}
			if finished_underline.active {
				if finished_underline.origin.x == glyph_origin.x {
					finished_underline.origin.x -= max_glyph_size.width / 2
				}
				paint_underline(finished_underline.bytes, finished_underline.origin, glyph_origin.x - finished_underline.origin.x, &finished_underline.style, mut window)
			}
			if finished_strikethrough.active {
				if finished_strikethrough.origin.x == glyph_origin.x {
					finished_strikethrough.origin.x -= max_glyph_size.width / 2
				}
				window.paint_strikethrough(finished_strikethrough.origin, glyph_origin.x - finished_strikethrough.origin.x, &finished_strikethrough.style)
			}
			max_glyph_bounds := Bounds{ origin: glyph_origin, size: max_glyph_size }
			if max_glyph_bounds.intersects(&window.content_mask) {
				vertical_offset := Point{ y: glyph.position.y }
				position := add_point(add_point(glyph_origin, baseline_offset), vertical_offset)
				if glyph.is_emoji {
					window.paint_emoji(position, run.font_id, glyph.id, layout.font_size)!
				} else {
					window.paint_glyph(position, run.font_id, glyph.id, layout.font_size, color)!
				}
			}
		}
	}
	mut last_line_end_x := first_glyph_x + layout.width
	if wrap_boundaries.len > 0 {
		boundary := (*wrap_boundaries)[wrap_boundaries.len - 1]
		last_line_end_x -= layout.runs[boundary.run_ix].glyphs[boundary.glyph_ix].position.x
	}
	if current_underline.active {
		if last_line_end_x == current_underline.origin.x {
			current_underline.origin.x -= max_glyph_size.width / 2
		}
		paint_underline(current_underline.bytes, current_underline.origin, last_line_end_x - current_underline.origin.x, &current_underline.style, mut window)
	}
	if current_strikethrough.active {
		if last_line_end_x == current_strikethrough.origin.x {
			current_strikethrough.origin.x -= max_glyph_size.width / 2
		}
		window.paint_strikethrough(current_strikethrough.origin, last_line_end_x - current_strikethrough.origin.x, &current_strikethrough.style)
	}
}

// Painting backgrounds walks every glyph and opens a layer, so callers skip it when there's
// nothing to paint.
fn has_background(decoration_runs &[]DecorationRun) bool {
	for run in decoration_runs { if run.background_color != none { return true } }
	return false
}

fn paint_line_background(origin Point, layout &LineLayout, line_height f32, align TextAlign, align_width ?f32, decoration_runs &[]DecorationRun, wrap_boundaries &[]WrapBoundary, mut window Window, mut app App) ! {
	window.layer(mut window, true)
	defer { window.layer(mut window, false) }
	mut decoration_index := 0
	mut wrap_index := 0
	mut run_end := 0
	mut current_background := ActiveBackground{}
	text_system := app.text_system.clone()
	mut glyph_origin := Point{ x: aligned_origin_x(origin, align_width or { layout.width }, 0, align, layout, peek_wrap(wrap_boundaries, wrap_index)), y: origin.y }
	mut prev_glyph_position := Point{}
	mut max_glyph_size := Size{}
	for run_ix, run in layout.runs {
		max_glyph_size = (text_system.get().bounding_box)(run.font_id, layout.font_size)
		for glyph_ix, glyph in run.glyphs {
			glyph_origin.x += glyph.position.x - prev_glyph_position.x
			if wrap_index < wrap_boundaries.len && (*wrap_boundaries)[wrap_index] == WrapBoundary{ run_ix: run_ix, glyph_ix: glyph_ix } {
				wrap_index++
				if current_background.active {
					if glyph_origin.x == current_background.origin.x {
						current_background.origin.x -= max_glyph_size.width / 2
					}
					window.paint_quad(current_background.origin, glyph_origin.x - current_background.origin.x, line_height, current_background.color)
					if glyph.index < run_end {
						current_background.origin.x = origin.x
						current_background.origin.y += line_height
					} else {
						current_background.active = false
					}
				}
				glyph_origin.x = aligned_origin_x(origin, align_width or { layout.width }, glyph.position.x, align, layout, peek_wrap(wrap_boundaries, wrap_index))
				glyph_origin.y += line_height
			}
			prev_glyph_position = glyph.position
			mut finished_background := ActiveBackground{}
			if glyph.index >= run_end {
				// ignore style runs that apply to a partial glyph
				for decoration_index < decoration_runs.len {
					style := &(*decoration_runs)[decoration_index]
					if glyph.index < run_end + int(style.len) { break }
					run_end += int(style.len)
					decoration_index++
				}
				if decoration_index < decoration_runs.len {
					style_run := &(*decoration_runs)[decoration_index]
					decoration_index++
					if current_background.active && !color_equal(style_run.background_color, current_background.color) {
						finished_background = current_background
						current_background.active = false
					}
					if run_background := style_run.background_color {
						if !current_background.active {
							current_background = ActiveBackground{ active: true, origin: glyph_origin, color: run_background }
						}
					}
					run_end += int(style_run.len)
				} else {
					run_end = layout.len
					finished_background = current_background
					current_background.active = false
				}
			}
			if finished_background.active {
				width := glyph_origin.x - finished_background.origin.x
				if finished_background.origin.x == glyph_origin.x {
					finished_background.origin.x -= max_glyph_size.width / 2
				}
				window.paint_quad(finished_background.origin, width, line_height, finished_background.color)
			}
		}
	}
	mut last_line_end_x := origin.x + layout.width
	if wrap_boundaries.len > 0 {
		boundary := (*wrap_boundaries)[wrap_boundaries.len - 1]
		last_line_end_x -= layout.runs[boundary.run_ix].glyphs[boundary.glyph_ix].position.x
	}
	if current_background.active {
		if last_line_end_x == current_background.origin.x {
			current_background.origin.x -= max_glyph_size.width / 2
		}
		window.paint_quad(current_background.origin, last_line_end_x - current_background.origin.x, line_height, current_background.color)
	}
}

fn aligned_origin_x(origin Point, align_width f32, last_glyph_x f32, align TextAlign, layout &LineLayout, wrap_boundary ?WrapBoundary) f32 {
	end_of_line := if boundary := wrap_boundary {
		layout.runs[boundary.run_ix].glyphs[boundary.glyph_ix].position.x
	} else {
		layout.width
	}
	line_width := end_of_line - last_glyph_x
	return match align {
		.left { origin.x }
		.center { (origin.x * 2 + align_width - line_width) / 2 }
		.right { origin.x + align_width - line_width }
	}
}
