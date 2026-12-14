// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Translated from display_map/inlay_map.rs.
module inlaymap

import sync.arc

pub enum Bias {
	left
	right
}

pub fn (bias Bias) invert() Bias {
	return if bias == .left { Bias.right } else { Bias.left }
}

// Point columns and offsets count UTF-8 bytes, as in Zed's text coordinates.
pub struct Point {
pub:
	row    int
	column int
}

pub fn (a Point) add(b Point) Point {
	return Point{a.row + b.row, if b.row == 0 { a.column + b.column } else { b.column }}
}

pub fn (a Point) sub(b Point) Point {
	assert point_compare(a, b) >= 0
	return Point{a.row - b.row, if a.row == b.row { a.column - b.column } else { a.column }}
}

fn point_compare(a Point, b Point) int {
	if a.row != b.row { return if a.row < b.row { -1 } else { 1 } }
	return if a.column < b.column {
		-1
	} else if a.column > b.column {
		1
	} else {
		0
	}
}

pub struct InlayOffset {
pub:
	value int
}

pub fn (a InlayOffset) add(b InlayOffset) InlayOffset { return InlayOffset{a.value + b.value} }

pub fn (a InlayOffset) sub(b InlayOffset) int { return a.value - b.value }

pub fn (a InlayOffset) add_bytes(b int) InlayOffset { return InlayOffset{a.value + b} }

pub fn (mut a InlayOffset) sub_assign(b int) { a = InlayOffset{a.value - b} }

pub fn (mut a InlayOffset) add_assign(b InlayOffset) { a = a.add(b) }

pub fn (mut a InlayOffset) add_assign_bytes(b int) { a = a.add_bytes(b) }

pub fn zero_inlay_offset() InlayOffset { return InlayOffset{} }

pub fn (mut a InlayOffset) add_summary(summary &TransformSummary) {
	a = a.add_bytes(summary.output.len)
}

pub struct InlayPoint {
pub:
	point Point
}

pub fn new_inlay_point(row int, column int) InlayPoint { return InlayPoint{Point{row, column}} }

pub fn (a InlayPoint) row() int { return a.point.row }

pub fn (a InlayPoint) add(b InlayPoint) InlayPoint { return InlayPoint{a.point.add(b.point)} }

pub fn (a InlayPoint) sub(b InlayPoint) InlayPoint { return InlayPoint{a.point.sub(b.point)} }

pub fn zero_inlay_point() InlayPoint { return InlayPoint{} }

pub fn (mut a InlayPoint) add_summary(summary &TransformSummary) {
	a = InlayPoint{a.point.add(summary.output.lines)}
}

pub struct MultiBufferOffset {
pub:
	value int
}

pub fn zero_buffer_offset() MultiBufferOffset { return MultiBufferOffset{} }

pub fn (mut a MultiBufferOffset) add_summary(summary &TransformSummary) {
	a = MultiBufferOffset{a.value + summary.input.len}
}

pub fn zero_buffer_point() Point { return Point{} }

pub fn (mut a Point) add_summary(summary &TransformSummary) { a = a.add(summary.input.lines) }

pub struct OffsetRange {
pub:
	start int
	end   int
}

pub struct InlayRange {
pub:
	start InlayOffset
	end   InlayOffset
}

pub struct InlayPointRange {
pub:
	start InlayPoint
	end   InlayPoint
}

pub struct BufferEdit {
pub:
	old OffsetRange
	new OffsetRange
}

pub struct InlayEdit {
pub:
	old InlayRange
	new InlayRange
}

// TextSummary is the typed MBTextSummary dependency boundary. The adapter keeps
// all fields, so composed transforms have the same content summary as the buffer.
pub struct TextSummary {
pub:
	len                 int
	chars               int
	len_utf16           int
	lines               Point
	first_line_chars    int
	last_line_chars     int
	last_line_len_utf16 int
	longest_row         int
	longest_row_chars   int
}

pub fn (a TextSummary) add(b TextSummary) TextSummary {
	mut longest_row := a.longest_row
	mut longest_chars := a.longest_row_chars
	joined := a.last_line_chars + b.first_line_chars
	if joined > longest_chars {
		longest_row = a.lines.row
		longest_chars = joined
	}
	if b.longest_row_chars > longest_chars {
		longest_row = a.lines.row + b.longest_row
		longest_chars = b.longest_row_chars
	}
	return TextSummary{
		len:                 a.len + b.len
		chars:               a.chars + b.chars
		len_utf16:           a.len_utf16 + b.len_utf16
		lines:               a.lines.add(b.lines)
		first_line_chars:    if a.lines.row == 0 {
			a.first_line_chars + b.first_line_chars
		} else {
			a.first_line_chars
		}
		last_line_chars:     if b.lines.row == 0 {
			a.last_line_chars + b.last_line_chars
		} else {
			b.last_line_chars
		}
		last_line_len_utf16: if b.lines.row == 0 {
			a.last_line_len_utf16 + b.last_line_len_utf16
		} else {
			b.last_line_len_utf16
		}
		longest_row:         longest_row
		longest_row_chars:   longest_chars
	}
}

pub struct TransformSummary {
pub mut:
	input  TextSummary
	output TextSummary
}

// BEGIN inlay_map adapted L81
// TransformSummary.input summarizes the text before inserting inlays.
// END inlay_map adapted
// BEGIN inlay_map adapted L83
// TransformSummary.output summarizes the text after inserting inlays.
// END inlay_map adapted
pub fn (summary &TransformSummary) has_inlays() bool {
	return summary.input.len != summary.output.len
}

pub fn zero_transform_summary() TransformSummary { return TransformSummary{} }

pub fn (mut summary TransformSummary) add_summary(other &TransformSummary) {
	summary.input = summary.input.add(other.input)
	summary.output = summary.output.add(other.output)
}

pub enum InlayKind {
	hint
	edit_prediction
	debugger_value
	repl_result
	color
}

pub struct InlayId {
pub:
	kind  InlayKind
	value u64
}

pub struct Anchor {
pub:
	id     u64
	offset int
	bias   Bias
	valid  bool = true
}

pub struct Color {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Inlay implements IClone {
pub:
	id       InlayId
	position Anchor
	text     string
	color    ?Color
}

pub fn text_inlay(id InlayId, position Anchor, text string) Inlay {
	return Inlay{ id: id, position: position, text: text }
}

pub fn color_inlay(id u64, position Anchor, color Color) Inlay {
	return Inlay{ id: InlayId{.color, id}, position: position, text: '◼'.to_owned(), color: color }
}

pub struct Transform implements IClone {
pub:
	is_inlay   bool
	isomorphic TextSummary
	inlay      Inlay
}

pub fn (transform &Transform) summary() TransformSummary {
	if transform.is_inlay { return TransformSummary{ output: summarize(&transform.inlay.text) } }
	return TransformSummary{ input: transform.isomorphic, output: transform.isomorphic }
}

// SumTree is currently represented by immutable, shared transform arrays. It
// preserves ordering and summary semantics; its cursor searches are linear.
pub struct TransformTree {
pub:
	items []Transform
}

fn (tree &TransformTree) prefix(index int) TransformSummary {
	mut result := TransformSummary{}
	for i in 0 .. min(max(index, 0), tree.items.len) {
		summary := tree.items[i].summary()
		result.add_summary(&summary)
	}
	return result
}

fn (tree &TransformTree) summary() TransformSummary { return tree.prefix(tree.items.len) }

pub struct InlaySnapshot implements Drop {
pub:
	version u64
mut:
	buffer BufferSnapshot
	tree   arc.Arc[TransformTree]
}

pub fn (snapshot &InlaySnapshot) clone() InlaySnapshot {
	return InlaySnapshot{ buffer: snapshot.buffer.clone(), version: snapshot.version, tree: snapshot.tree.clone() }
}

pub fn (snapshot &InlaySnapshot) deref() BufferSnapshot { return snapshot.buffer.clone() }

pub struct InlayMap {
mut:
	snapshot InlaySnapshot
	inlays   []Inlay
}

pub struct InlayHintAtOffset {
pub:
	inlay  Inlay
	offset int
}

pub struct InlayPointCursor implements Owned {
	snapshot InlaySnapshot
mut:
	index    int
	did_seek bool
}

pub struct BufferOffsetToInlayPointCursor implements Owned {
	snapshot InlaySnapshot
mut:
	index    int
	did_seek bool
}

pub struct InlayBufferRows implements Owned {
	snapshot InlaySnapshot
mut:
	index      int
	inlay_row  int
	buffer_row int
}

fn min(a int, b int) int { return if a < b { a } else { b } }

fn max(a int, b int) int { return if a > b { a } else { b } }

// Snapshots release their Arc owners exactly once at scope exit.
// Custom Drop implementations explicitly release their owning fields.
@[markused]
pub fn (mut snapshot InlaySnapshot) drop() {
	snapshot.tree.drop()
	snapshot.buffer.drop()
}
