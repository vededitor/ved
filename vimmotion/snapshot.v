// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

import math

// These operations are editor/display_map and movement APIs from other source
// modules. The plain adapter is a real UTF-8, unfolded, unwrapped text snapshot.
// A native host replaces the projection callback for folds, inlays, wraps and
// shaped x coordinates; the motion algorithms remain in this module.
pub enum ProjectionOp {
	clip
	clip_ignoring_line_ends
	clip_at_line_end
	to_buffer
	from_buffer
	max_point
	line_len
	previous_line_boundary
	next_line_boundary
	relative_row
	to_fold
	from_fold
	clip_fold
	fold_max
	folded_header
	x_for_point
	column_for_x
	movement_up
	movement_down
	anchor
	jump
	excerpt_start
	excerpt_end
	buffer_line
}

pub struct ProjectionRequest {
pub:
	kind      ProjectionOp
	point     Point
	bias      Bias
	value     int
	x         f64
	goal      SelectionGoal
	layout    TextLayoutDetails
	anchor    Anchor
	line      bool
	direction Direction
}

pub struct ProjectionReply {
pub:
	point        Point
	buffer_point Point
	value        int
	x            f64
	flag         bool
	present      bool = true
	goal         SelectionGoal
}

pub struct ProjectionAdapter {
pub:
	context_id u64
	project    fn (u64, &DisplaySnapshot, ProjectionRequest) ProjectionReply = plain_projection
}

// Owned immutable source and syntax snapshots are independent of their caller.
// All motion entry points take &DisplaySnapshot and cannot consume this owner.
pub struct DisplaySnapshot implements Owned, IClone {
pub:
	text              string
	singleton         bool   = true
	clip_at_line_ends bool   = true
	word_characters   string = '_'
	classifiers       []ClassifierSpan
	objects           []TextObjectRange
	brackets          []BracketPair
	html_tags         []HtmlTag
	excerpts          []Excerpt
	projection        ProjectionAdapter
	characters        []Character
	line_starts       []int
}

pub struct SnapshotOptions implements IClone {
pub:
	singleton         bool   = true
	clip_at_line_ends bool   = true
	word_characters   string = '_'
	classifiers       []ClassifierSpan
	objects           []TextObjectRange
	brackets          []BracketPair
	html_tags         []HtmlTag
	excerpts          []Excerpt
	projection        ProjectionAdapter
}

pub fn new_snapshot(text string, options SnapshotOptions) DisplaySnapshot {
	$if !ownership ? {
		$compile_error('vimmotion requires V -ownership')
	}
	mut characters := []Character{}
	mut line_starts := [0]
	mut offset := 0
	for value in text.runes() {
		length := value.length_in_bytes()
		characters << Character{ value: value, offset: offset, len: length }
		offset += length
		if value == `\n` { line_starts << offset }
	}
	return DisplaySnapshot{
		text:              text
		singleton:         options.singleton
		clip_at_line_ends: options.clip_at_line_ends
		word_characters:   options.word_characters.clone()
		classifiers:       options.classifiers.clone()
		objects:           options.objects.clone()
		brackets:          options.brackets.clone()
		html_tags:         options.html_tags.clone()
		excerpts:          options.excerpts.clone()
		projection:        options.projection
		characters:        characters
		line_starts:       line_starts
	}
}

fn (snapshot &DisplaySnapshot) project(request ProjectionRequest) ProjectionReply {
	return display_snapshot_project_impl(snapshot, request)
}

fn display_snapshot_project_impl(snapshot &DisplaySnapshot, request ProjectionRequest) ProjectionReply {
	return snapshot.projection.project(snapshot.projection.context_id, snapshot, request)
}

pub fn (snapshot &DisplaySnapshot) char_index(offset int) int {
	return display_snapshot_char_index_impl(snapshot, offset)
}

fn display_snapshot_char_index_impl(snapshot &DisplaySnapshot, offset int) int {
	mut low := 0
	mut high := snapshot.characters.len
	for low < high {
		middle := low + (high - low) / 2
		if snapshot.characters[middle].offset < offset { low = middle + 1 } else { high = middle }
	}
	return low
}

pub fn (snapshot &DisplaySnapshot) char_at(offset int) ?rune {
	return display_snapshot_char_at_impl(snapshot, offset)
}

fn display_snapshot_char_at_impl(snapshot &DisplaySnapshot, offset int) ?rune {
	index := snapshot.char_index(offset)
	if index < snapshot.characters.len { return snapshot.characters[index].value }
	return none
}

pub fn (snapshot &DisplaySnapshot) raw_line_len(row int) int {
	return display_snapshot_raw_line_len_impl(snapshot, row)
}

fn display_snapshot_raw_line_len_impl(snapshot &DisplaySnapshot, row int) int {
	if row < 0 || row >= snapshot.line_starts.len { return 0 }
	end := if row + 1 < snapshot.line_starts.len {
		snapshot.line_starts[row + 1] - 1
	} else {
		snapshot.text.len
	}
	return end - snapshot.line_starts[row]
}

pub fn (snapshot &DisplaySnapshot) raw_max_point() Point {
	return display_snapshot_raw_max_point_impl(snapshot)
}

fn display_snapshot_raw_max_point_impl(snapshot &DisplaySnapshot) Point {
	row := snapshot.line_starts.len - 1
	return Point{ row: row, column: snapshot.raw_line_len(row) }
}

pub fn (snapshot &DisplaySnapshot) raw_clip(point Point, bias Bias) Point {
	return display_snapshot_raw_clip_impl(snapshot, point, bias)
}

fn display_snapshot_raw_clip_impl(snapshot &DisplaySnapshot, point Point, bias Bias) Point {
	row := int_max(0, int_min(point.row, snapshot.line_starts.len - 1))
	start := snapshot.line_starts[row]
	mut offset := start + int_max(0, int_min(point.column, snapshot.raw_line_len(row)))
	if offset < snapshot.text.len {
		if bias == .left {
			for offset > start && (snapshot.text[offset] & 0xc0) == 0x80 { offset-- }
		} else {
			for offset < snapshot.text.len && (snapshot.text[offset] & 0xc0) == 0x80 { offset++ }
		}
	}
	return Point{ row: row, column: offset - start }
}

pub fn (snapshot &DisplaySnapshot) raw_offset(point Point) int {
	return display_snapshot_raw_offset_impl(snapshot, point)
}

fn display_snapshot_raw_offset_impl(snapshot &DisplaySnapshot, point Point) int {
	clipped := snapshot.raw_clip(point, .left)
	return snapshot.line_starts[clipped.row] + clipped.column
}

pub fn (snapshot &DisplaySnapshot) raw_point(offset int) Point {
	return display_snapshot_raw_point_impl(snapshot, offset)
}

fn display_snapshot_raw_point_impl(snapshot &DisplaySnapshot, offset int) Point {
	value := int_max(0, int_min(offset, snapshot.text.len))
	mut low := 0
	mut high := snapshot.line_starts.len
	for low + 1 < high {
		middle := low + (high - low) / 2
		if snapshot.line_starts[middle] <= value { low = middle } else { high = middle }
	}
	return Point{ row: low, column: value - snapshot.line_starts[low] }
}

pub fn (snapshot &DisplaySnapshot) to_buffer(point Point) Point {
	return display_snapshot_to_buffer_impl(snapshot, point)
}

fn display_snapshot_to_buffer_impl(snapshot &DisplaySnapshot, point Point) Point {
	return snapshot.project(ProjectionRequest{ kind: .to_buffer, point: point, bias: .left }).point
}

pub fn (snapshot &DisplaySnapshot) from_buffer(point Point) Point {
	return display_snapshot_from_buffer_impl(snapshot, point)
}

fn display_snapshot_from_buffer_impl(snapshot &DisplaySnapshot, point Point) Point {
	return snapshot.project(ProjectionRequest{ kind: .from_buffer, point: point, bias: .left }).point
}

pub fn (snapshot &DisplaySnapshot) to_offset(point Point, bias Bias) int {
	return display_snapshot_to_offset_impl(snapshot, point, bias)
}

fn display_snapshot_to_offset_impl(snapshot &DisplaySnapshot, point Point, bias Bias) int {
	return snapshot.raw_offset(snapshot.project(ProjectionRequest{ kind: .to_buffer, point: point, bias: bias }).point)
}

pub fn (snapshot &DisplaySnapshot) from_offset(offset int) Point {
	return display_snapshot_from_offset_impl(snapshot, offset)
}

fn display_snapshot_from_offset_impl(snapshot &DisplaySnapshot, offset int) Point {
	return snapshot.from_buffer(snapshot.raw_point(offset))
}

pub fn (snapshot &DisplaySnapshot) clip(point Point, bias Bias) Point {
	return display_snapshot_clip_impl(snapshot, point, bias)
}

fn display_snapshot_clip_impl(snapshot &DisplaySnapshot, point Point, bias Bias) Point {
	return snapshot.project(ProjectionRequest{ kind: .clip, point: point, bias: bias }).point
}

pub fn (snapshot &DisplaySnapshot) clip_ignoring_line_ends(point Point, bias Bias) Point {
	return display_snapshot_clip_ignoring_line_ends_impl(snapshot, point, bias)
}

fn display_snapshot_clip_ignoring_line_ends_impl(snapshot &DisplaySnapshot, point Point, bias Bias) Point {
	return snapshot.project(ProjectionRequest{ kind: .clip_ignoring_line_ends, point: point, bias: bias }).point
}

pub fn (snapshot &DisplaySnapshot) clip_at_line_end(point Point) Point {
	return display_snapshot_clip_at_line_end_impl(snapshot, point)
}

fn display_snapshot_clip_at_line_end_impl(snapshot &DisplaySnapshot, point Point) Point {
	return snapshot.project(ProjectionRequest{ kind: .clip_at_line_end, point: point }).point
}

pub fn (snapshot &DisplaySnapshot) max_point() Point {
	return display_snapshot_max_point_impl(snapshot)
}

fn display_snapshot_max_point_impl(snapshot &DisplaySnapshot) Point {
	return snapshot.project(ProjectionRequest{ kind: .max_point }).point
}

pub fn (snapshot &DisplaySnapshot) line_len(row int) int {
	return display_snapshot_line_len_impl(snapshot, row)
}

fn display_snapshot_line_len_impl(snapshot &DisplaySnapshot, row int) int {
	return snapshot.project(ProjectionRequest{ kind: .line_len, value: row }).value
}

pub fn (snapshot &DisplaySnapshot) prev_line_boundary(point Point) ProjectionReply {
	return display_snapshot_prev_line_boundary_impl(snapshot, point)
}

fn display_snapshot_prev_line_boundary_impl(snapshot &DisplaySnapshot, point Point) ProjectionReply {
	return snapshot.project(ProjectionRequest{ kind: .previous_line_boundary, point: point })
}

pub fn (snapshot &DisplaySnapshot) next_line_boundary(point Point) ProjectionReply {
	return display_snapshot_next_line_boundary_impl(snapshot, point)
}

fn display_snapshot_next_line_boundary_impl(snapshot &DisplaySnapshot, point Point) ProjectionReply {
	return snapshot.project(ProjectionRequest{ kind: .next_line_boundary, point: point })
}

pub fn (snapshot &DisplaySnapshot) relative_row(point Point, times int) Point {
	return display_snapshot_relative_row_impl(snapshot, point, times)
}

fn display_snapshot_relative_row_impl(snapshot &DisplaySnapshot, point Point, times int) Point {
	return snapshot.project(ProjectionRequest{ kind: .relative_row, point: point, value: times }).point
}

pub fn (snapshot &DisplaySnapshot) anchor_point(anchor Anchor) Point {
	return display_snapshot_anchor_point_impl(snapshot, anchor)
}

fn display_snapshot_anchor_point_impl(snapshot &DisplaySnapshot, anchor Anchor) Point {
	return snapshot.project(ProjectionRequest{ kind: .anchor, anchor: anchor }).point
}

pub fn (snapshot &DisplaySnapshot) line_indent(row int) LineIndent {
	return display_snapshot_line_indent_impl(snapshot, row)
}

fn display_snapshot_line_indent_impl(snapshot &DisplaySnapshot, row int) LineIndent {
	mut spaces := 0
	mut tabs := 0
	mut offset := snapshot.line_starts[int_max(0, int_min(row, snapshot.line_starts.len - 1))]
	for offset < snapshot.text.len {
		if snapshot.text[offset] == ` ` {
			spaces++
		} else if snapshot.text[offset] == `\t` {
			tabs++
		} else {
			break
		}
		offset++
	}
	return LineIndent{ spaces: spaces, tabs: tabs, empty: offset == snapshot.text.len || snapshot.text[offset] == `\n` }
}

// Position-scoped language classifiers are frozen at the original cursor;
// crossing into another language injection must not replace that classifier.
pub struct ClassifierSpan implements Owned, IClone {
pub:
	range           OffsetRange
	word_characters string
}

pub struct WordClassifier implements Owned, IClone {
pub:
	word_characters string
}

// This owning accessor is a free function so the pinned ownership compiler
// tracks the returned classifier's cleanup at the caller as well as here.
pub fn classifier_at(snapshot &DisplaySnapshot, point Point) WordClassifier {
	offset := snapshot.to_offset(point, .left)
	for span in snapshot.classifiers {
		if span.range.contains(offset) {
			return WordClassifier{ word_characters: span.word_characters.clone() }
		}
	}
	return WordClassifier{ word_characters: snapshot.word_characters.clone() }
}

fn (classifier &WordClassifier) kind(character rune, ignore_punctuation bool) CharKind {
	return word_classifier_kind_impl(classifier, character, ignore_punctuation)
}

fn word_classifier_kind_impl(classifier &WordClassifier, character rune, ignore_punctuation bool) CharKind {
	if unicode_whitespace(character) { return .whitespace }
	if ignore_punctuation || rust_is_alphanumeric(character) || classifier.word_characters.contains(character.str()) {
		return .word
	}
	return .punctuation
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn plain_projection(_ u64, snapshot &DisplaySnapshot, request ProjectionRequest) ProjectionReply {
	match request.kind {
		.clip, .clip_at_line_end {
			mut point := snapshot.raw_clip(request.point, request.bias)
			if snapshot.clip_at_line_ends && point.column > 0 && point.column == snapshot.raw_line_len(point.row) {
				point = snapshot.raw_clip(Point{ row: point.row, column: point.column - 1 }, .left)
			}
			return ProjectionReply{ point: point }
		}
		.clip_ignoring_line_ends, .clip_fold {
			return ProjectionReply{ point: snapshot.raw_clip(request.point, request.bias) }
		}
		.to_buffer, .from_buffer, .to_fold, .from_fold {
			return ProjectionReply{ point: snapshot.raw_clip(request.point, request.bias) }
		}
		.max_point, .fold_max { return ProjectionReply{ point: snapshot.raw_max_point() } }
		.line_len { return ProjectionReply{ value: snapshot.raw_line_len(request.value) } }
		.previous_line_boundary {
			point := snapshot.raw_clip(Point{ row: request.point.row }, .left)
			return ProjectionReply{ point: point, buffer_point: point }
		}
		.next_line_boundary {
			row := snapshot.raw_clip(request.point, .left).row
			point := Point{ row: row, column: snapshot.raw_line_len(row) }
			return ProjectionReply{ point: point, buffer_point: point }
		}
		.relative_row {
			return ProjectionReply{ point: snapshot.raw_clip(Point{ row: request.point.row + request.value }, .left) }
		}
		.folded_header { return ProjectionReply{ flag: false } }
		.x_for_point { return ProjectionReply{ x: f64(request.point.column) } }
		.column_for_x {
			value := if math.is_inf(request.x, 1) {
				snapshot.raw_line_len(request.value)
			} else {
				int_max(0, int(request.x))
			}
			return ProjectionReply{ value: value }
		}
		.movement_up, .movement_down {
			mut row := request.point.row
			if request.kind == .movement_up { row-- } else { row++ }
			if row < 0 || row > snapshot.raw_max_point().row {
				return ProjectionReply{ point: request.point, goal: request.goal }
			}
			x := match request.goal.kind {
				.horizontal_position, .wrapped_horizontal_position { request.goal.x }
				.horizontal_range { request.goal.end }
				else { f64(request.point.column) }
			}
			column := if math.is_inf(x, 1) {
				snapshot.raw_line_len(row)
			} else {
				int_max(0, int(x))
			}
			point := snapshot.clip(Point{ row: row, column: column }, if request.kind == .movement_up {
				.left
			} else {
				.right
			})
			return ProjectionReply{ point: point, goal: SelectionGoal{ kind: .horizontal_position, x: x } }
		}
		.anchor { return ProjectionReply{ point: snapshot.from_offset(request.anchor.offset) } }
		.jump {
			point := snapshot.from_offset(request.anchor.offset)
			return ProjectionReply{
				point: if request.line {
					first_non_whitespace(snapshot, false, point)
				} else {
					point
				}
			}
		}
		.excerpt_start, .excerpt_end {
			offset := snapshot.to_offset(request.point, .left)
			mut destination := offset
			mut distance := max_int
			for excerpt in snapshot.excerpts {
				candidate := if request.kind == .excerpt_start {
					excerpt.range.start
				} else {
					excerpt.range.end
				}
				if (request.direction == .next && candidate > offset) || (request.direction == .prev && candidate < offset) {
					delta := if candidate > offset {
						candidate - offset
					} else {
						offset - candidate
					}
					if delta < distance {
						distance = delta
						destination = candidate
					}
				}
			}
			return ProjectionReply{ point: snapshot.from_offset(destination) }
		}
		.buffer_line {
			if snapshot.singleton {
				return ProjectionReply{ point: snapshot.raw_clip(Point{ row: request.value, column: request.point.column }, .left) }
			}
			offset := snapshot.raw_offset(request.point)
			for excerpt in snapshot.excerpts {
				if excerpt.range.contains(offset) && request.value >= excerpt.buffer_start_row && request.value <= excerpt.buffer_end_row {
					row := snapshot.raw_point(excerpt.range.start).row + request.value - excerpt.buffer_start_row
					return ProjectionReply{ point: snapshot.raw_clip(Point{ row: row, column: request.point.column }, .left) }
				}
			}
			return ProjectionReply{ present: false }
		}
	}
}

const max_int = 2147483647
