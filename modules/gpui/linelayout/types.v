// SPDX-License-Identifier: Apache-2.0
module linelayout

import sync.arc
import sync.stdatomic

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

pub struct ShapedGlyph implements Copy {
pub mut:
	id       u64
	position Point
	index    int
	is_emoji bool
}

pub struct ShapedRun implements Owned, IClone {
pub mut:
	font_id u64
	glyphs  []ShapedGlyph
}

pub struct LineLayout implements Owned {
pub mut:
	font_size f32
	width     f32
	ascent    f32
	descent   f32
	runs      []ShapedRun
	len       int
}

pub struct WrapBoundary implements Copy {
pub:
	run_ix   int
	glyph_ix int
}

fn (left WrapBoundary) after(right WrapBoundary) bool {
	return left.run_ix > right.run_ix || (left.run_ix == right.run_ix && left.glyph_ix > right.glyph_ix)
}

pub struct WrapBoundaries implements Owned {
pub:
	values []WrapBoundary
}

pub struct WrappedLineLayout implements Owned, Drop {
pub mut:
	unwrapped_layout arc.Arc[LineLayout]
	boundaries       []WrapBoundary
	wrap_width       ?f32
}

pub fn (mut layout WrappedLineLayout) drop() {
	layout.unwrapped_layout.drop()
	layout.boundaries = []WrapBoundary{}
}

pub struct IndexResult implements Copy {
pub:
	inside bool
	index  int
}

pub struct FontRun implements Copy {
pub:
	len     int
	font_id u64
}

pub struct SharedText implements Owned {
pub:
	text string
}

pub fn shared_text(text string) arc.Arc[SharedText] { return arc.new(SharedText{ text: text }) }

pub struct FontGeneration implements Owned {
	value u64
}

pub fn font_generation(initial u64) arc.Arc[FontGeneration] {
	return arc.new(FontGeneration{ value: initial })
}

pub fn (generation &FontGeneration) load() u64 { return stdatomic.load_u64(&generation.value) }

pub fn (generation &FontGeneration) advance() u64 {
	return stdatomic.fetch_add_u64(&generation.value, 1) + 1
}

pub struct BreakIndices implements Owned {
pub:
	values []int
}

// Typed boundaries for the sibling platform shaper and ICU line-break provider.
// The cache owns the provider through Arc; local layout/cache logic is complete.
pub struct PlatformTextSystem implements Owned {
pub:
	shape       fn (&string, f32, &[]FontRun) LineLayout = missing_layout_line
	line_breaks fn (&string) BreakIndices                = missing_line_breaks
}

fn missing_layout_line(_ &string, _ f32, _ &[]FontRun) LineLayout {
	panic('external PlatformTextSystem.layout_line must be provided')
}

fn missing_line_breaks(_ &string) BreakIndices {
	panic('external LineWrapper.break_indices / ICU must be provided')
}

pub struct WrapScratch implements Owned {
mut:
	glyph_indices map[int]bool
	break_indices []int
}
