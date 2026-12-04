// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. and contributors.
module textline

import sync.arc

// Explicit adapters for missing GPUI geometry, shaping and paint backends.
// Glyph/layout records retain the fields consumed by line.rs. Native raster
// submission and font measurement are injected; default placeholders fail.
pub struct Point {
pub mut:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct Color {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct UnderlineStyle {
pub:
	color     ?Color
	thickness f32
	wavy      bool
}

pub struct StrikethroughStyle {
pub:
	color     ?Color
	thickness f32
}

pub enum TextAlign {
	left
	center
	right
}

pub struct ByteRange {
pub mut:
	start int
	end   int
}

pub struct ShapedGlyph {
pub:
	id       u32
	position Point
	index    int
	is_emoji bool
}

pub struct ShapedRun {
pub:
	font_id int
	glyphs  []ShapedGlyph
}

pub struct LineLayout {
pub mut:
	font_size f32
	width     f32
	ascent    f32
	descent   f32
	runs      []ShapedRun
	len       int
}

pub struct WrapBoundary {
pub:
	run_ix   int
	glyph_ix int
}

pub struct WrappedLineLayout {
pub:
	unwrapped_layout arc.Arc[LineLayout]
	wrap_width       ?f32
	wrap_boundaries  []WrapBoundary
}

pub struct RenderGlyphParams {
pub:
	font_id   int
	glyph_id  u32
	font_size f32
}

pub struct TextSystem {
pub:
	bounding_box fn (int, f32) Size = missing_bounding_box
}

fn missing_bounding_box(_ int, _ f32) Size { panic('TODO external TextSystem.bounding_box') }

pub struct App {
pub:
	text_system arc.Arc[TextSystem]
}

pub enum PrimitiveKind {
	glyph
	emoji
	underline
	strikethrough
	quad
}

pub struct Primitive {
pub:
	kind                PrimitiveKind
	origin              Point
	width               f32
	height              f32
	color               Color
	font_id             int
	glyph_id            u32
	font_size           f32
	underline_style     UnderlineStyle
	strikethrough_style StrikethroughStyle
	bytes               ByteRange
}

pub struct Window {
pub:
	content_mask Bounds
	emit         fn (mut Window, Primitive) ! = missing_emit
	layer        fn (mut Window, bool)        = missing_layer
pub mut:
	// Available to an injected recorder; the native backend may ignore this field.
	recorded []Primitive
	layers   int
}

fn missing_emit(mut _ Window, _ Primitive) ! { return error('TODO external Window paint backend') }

fn missing_layer(mut _ Window, _ bool) { panic('TODO external Window.paint_layer') }

fn (mut window Window) paint_underline(origin Point, width f32, style &UnderlineStyle) {
	window.emit(mut window, Primitive{ kind: .underline, origin: origin, width: width, underline_style: *style }) or { panic(err) }
}

fn (mut window Window) paint_strikethrough(origin Point, width f32, style &StrikethroughStyle) {
	window.emit(mut window, Primitive{ kind: .strikethrough, origin: origin, width: width, strikethrough_style: *style }) or { panic(err) }
}

fn (mut window Window) paint_quad(origin Point, width f32, height f32, color Color) {
	window.emit(mut window, Primitive{ kind: .quad, origin: origin, width: width, height: height, color: color }) or { panic(err) }
}

fn (mut window Window) paint_glyph(origin Point, font_id int, glyph_id u32, font_size f32, color Color) ! {
	window.emit(mut window, Primitive{ kind: .glyph, origin: origin, font_id: font_id, glyph_id: glyph_id, font_size: font_size, color: color })!
}

fn (mut window Window) paint_emoji(origin Point, font_id int, glyph_id u32, font_size f32) ! {
	window.emit(mut window, Primitive{ kind: .emoji, origin: origin, font_id: font_id, glyph_id: glyph_id, font_size: font_size })!
}

fn (bounds &Bounds) intersects(other &Bounds) bool {
	return bounds.origin.x < other.origin.x + other.size.width && bounds.origin.x + bounds.size.width > other.origin.x && bounds.origin.y < other.origin.y + other.size.height && bounds.origin.y + bounds.size.height > other.origin.y
}

fn add_point(a Point, b Point) Point { return Point{ x: a.x + b.x, y: a.y + b.y } }

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn max_int(a int, b int) int { return if a > b { a } else { b } }

fn clone_runs(runs &[]ShapedRun) []ShapedRun {
	mut result := []ShapedRun{cap: runs.len}
	for run in runs { result << ShapedRun{ font_id: run.font_id, glyphs: run.glyphs.clone() } }
	return result
}

fn (layout &LineLayout) x_for_index(index int) f32 {
	for run in layout.runs {
		for glyph in run.glyphs { if glyph.index >= index { return glyph.position.x } }
	}
	return layout.width
}

// Exact focused adapters from line_layout.rs; preserve its partition_point
// behavior even for visually ordered runs instead of inventing a new split.
fn (layout &LineLayout) split_at(byte_index int) (LineLayout, LineLayout) {
	x_offset := layout.x_for_index(byte_index)
	mut left_runs := []ShapedRun{}
	mut right_runs := []ShapedRun{}
	for run in layout.runs {
		mut left := 0
		mut right := run.glyphs.len
		for left < right {
			middle := left + (right - left) / 2
			if run.glyphs[middle].index < byte_index { left = middle + 1 } else { right = middle }
		}
		split_pos := left
		if split_pos > 0 {
			left_runs << ShapedRun{ font_id: run.font_id, glyphs: run.glyphs[..split_pos].clone() }
		}
		if split_pos < run.glyphs.len {
			mut glyphs := []ShapedGlyph{}
			for glyph in run.glyphs[split_pos..] {
				glyphs << ShapedGlyph{ id: glyph.id, position: Point{ x: glyph.position.x - x_offset, y: glyph.position.y }, index: glyph.index - byte_index, is_emoji: glyph.is_emoji }
			}
			right_runs << ShapedRun{ font_id: run.font_id, glyphs: glyphs }
		}
	}
	return LineLayout{ font_size: layout.font_size, width: x_offset, ascent: layout.ascent, descent: layout.descent, runs: left_runs, len: byte_index }, LineLayout{ font_size: layout.font_size, width: layout.width - x_offset, ascent: layout.ascent, descent: layout.descent, runs: right_runs, len: layout.len - byte_index }
}

fn underline_y_offset(line_height f32, ascent f32, descent f32) f32 {
	return (line_height - ascent - descent) / 2 + ascent + descent * f32(0.618)
}
