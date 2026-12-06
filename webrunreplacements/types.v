module webrunreplacements

// Typed GPUI adapters. Pixel coordinates retain the source f32 precision;
// source/glyph ranges use nonnegative machine indices represented by V int.
pub struct Range implements Copy {
pub mut:
	start int
	end int
}
pub struct Point implements Copy {
pub mut:
	x f32
	y f32
}
pub struct FontRun implements Copy {
pub mut:
	len int
	font_id u64
}
pub struct ShapedGlyph implements Copy {
pub mut:
	id u32
	position Point
	index int
	is_emoji bool
}

// One owned buffer per run permits taking Vec ownership with pop(), preserving
// its allocation. V's ordinary projected field assignment makes an owned clone.
// Empty storage is used only while moving a buffer between run slots.
pub struct ShapedRun implements Owned, Drop {
pub mut:
	font_id u64
mut:
	buffers [][]ShapedGlyph
}
pub fn shaped_run(font_id u64, glyphs []ShapedGlyph) ShapedRun {
	return ShapedRun{font_id: font_id, buffers: [glyphs]}
}
pub fn (run &ShapedRun) glyph_count() int {
	return if run.buffers.len == 0 { 0 } else { run.buffers[0].len }
}
pub fn (run &ShapedRun) glyph(index int) ShapedGlyph { return run.buffers[0][index] }
pub fn (mut run ShapedRun) replace_glyphs(glyphs []ShapedGlyph) {
	if run.buffers.len != 0 { old := run.buffers.pop(); _ = old }
	run.buffers << glyphs
}
pub fn (run &ShapedRun) clone() ShapedRun {
	return shaped_run(run.font_id, if run.buffers.len == 0 { []ShapedGlyph{} } else { run.buffers[0].clone() })
}
fn take_glyphs(mut run ShapedRun) []ShapedGlyph {
	if run.buffers.len == 0 { return []ShapedGlyph{} }
	return run.buffers.pop()
}
fn (mut run ShapedRun) drop() {
	for mut buffer in run.buffers { unsafe { buffer.free() } }
	unsafe { run.buffers.free() }
}

pub struct LineLayout implements IClone {
pub mut:
	runs []ShapedRun
	width f32
	font_size f32
	ascent f32
	descent f32
	len int
}
pub struct GlyphSpan implements Copy {
pub mut:
	range Range
	position Point
	end_x f32
	contiguous bool
	missing bool
	native_color bool
}
pub struct Candidate implements Owned {
pub mut:
	source Range
	font_id u64
	is_emoji bool
	color bool
	glyphs ?GlyphSpan
}
pub struct Replacement implements Owned {
pub mut:
	glyph_range Range
	font_id u64
	glyph ShapedGlyph
	width_delta f32
}
struct Segment implements Copy { font_id u64; mut: length int }
