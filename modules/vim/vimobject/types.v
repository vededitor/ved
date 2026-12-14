// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/vim/src/object.rs, revision 1ee5d079e0c70319134f3579db345be210b808bb.
module vimobject

import modules.vim.vimmotion

fn min(a int, b int) int { return if a < b { a } else { b } }
fn max(a int, b int) int { return if a > b { a } else { b } }

pub enum ObjectKind {
	word
	subword
	sentence
	paragraph
	quotes
	back_quotes
	any_quotes
	mini_quotes
	double_quotes
	vertical_bars
	any_brackets
	mini_brackets
	any_pair
	parentheses
	square_brackets
	curly_brackets
	angle_brackets
	argument
	indent_obj
	tag
	method
	class
	comment
	entire_file
}

// Rust Object is Copy: every enum payload is a boolean, with no owned storage.
pub struct Object implements Copy, IClone {
pub:
	kind ObjectKind
	ignore_punctuation bool
	include_below bool
}

pub struct OffsetRange implements Copy {
pub mut:
	start int
	end int
}

pub struct Range implements Copy {
pub mut:
	start vimmotion.Point
	end vimmotion.Point
}

pub struct Selection implements Copy {
pub mut:
	start vimmotion.Point
	end vimmotion.Point
	reversed bool
}

pub fn (selection &Selection) head() vimmotion.Point {
	return if selection.reversed { selection.start } else { selection.end }
}

pub struct CandidateRange implements Copy, IClone {
pub:
	start vimmotion.Point
	end vimmotion.Point
}

pub struct CandidateWithRanges implements Copy, IClone {
pub:
	candidate CandidateRange
	open_range OffsetRange
	close_range OffsetRange
}

pub struct DelimiterRange implements Copy {
pub:
	open OffsetRange
	close OffsetRange
}

pub struct SurroundPair implements Copy {
pub:
	open rune
	close rune
}

// The order is part of the nearest-pair tie-breaking contract in surrounds.rs.
pub fn quote_pairs() []SurroundPair {
	return [SurroundPair{open: `"`, close: `"`}, SurroundPair{open: `'`, close: `'`},
		SurroundPair{open: rune(96), close: rune(96)}]
}

pub fn bracket_pairs() []SurroundPair {
	return [SurroundPair{open: `(`, close: `)`}, SurroundPair{open: `[`, close: `]`},
		SurroundPair{open: `{`, close: `}`}, SurroundPair{open: `<`, close: `>`}]
}

pub enum TextObjectKind {
	inside_function
	around_function
	inside_class
	around_class
	inside_comment
	around_comment
}

pub struct TextObjectCapture implements Copy {
pub:
	range OffsetRange
	kind TextObjectKind
}

// A borrowed tree-sitter cursor is lowered to an index into one immutable owner.
// Node kinds, child order and byte ranges come from the native syntax provider.
pub struct SyntaxNode implements Owned, IClone {
pub:
	kind string
	range OffsetRange
	parent int = -1
	children []int
}

pub struct SyntaxLayer implements Copy {
pub:
	range OffsetRange
	root int
}

pub struct SyntaxBuffer implements Owned, IClone {
pub:
	text vimmotion.DisplaySnapshot
	brackets []DelimiterRange
	objects []TextObjectCapture
	nodes []SyntaxNode
	layers []SyntaxLayer
}

pub struct BufferOptions implements Owned, IClone {
pub:
	brackets []DelimiterRange
	objects []TextObjectCapture
	nodes []SyntaxNode
	layers []SyntaxLayer
}

pub fn new_syntax_buffer(text string, options BufferOptions) SyntaxBuffer {
	return SyntaxBuffer{
		text: vimmotion.new_snapshot(text, vimmotion.SnapshotOptions{clip_at_line_ends: false})
		brackets: options.brackets.clone()
		objects: options.objects.clone()
		nodes: options.nodes.clone()
		layers: options.layers.clone()
	}
}

pub struct Excerpt implements Copy {
pub:
	buffer int
	global_range OffsetRange
	buffer_range OffsetRange
}

// Immutable snapshots own text, syntax and excerpt metadata. Algorithms borrow
// this whole owner, so no tree cursor or native view can outlive its storage.
pub struct Snapshot implements Owned, IClone {
pub:
	display vimmotion.DisplaySnapshot
	buffers []SyntaxBuffer
	excerpts []Excerpt
	bracket_queries_available bool = true
}

pub struct SnapshotOptions implements Owned, IClone {
pub:
	display vimmotion.SnapshotOptions
	syntax BufferOptions
	bracket_queries_available bool = true
}

pub fn new_snapshot(text string, options SnapshotOptions) Snapshot {
	$if !ownership ? { $compile_error('vimobject requires V -ownership') }
	length := text.len
	buffer := new_syntax_buffer(text.clone(), options.syntax.clone())
	return Snapshot{
		display: vimmotion.new_snapshot(text, options.display.clone())
		buffers: [buffer]
		excerpts: [Excerpt{global_range: OffsetRange{end: length}, buffer_range: OffsetRange{end: length}}]
		bracket_queries_available: options.bracket_queries_available
	}
}

pub fn (snapshot &Snapshot) to_offset(point vimmotion.Point, bias vimmotion.Bias) int {
	return snapshot.display.to_offset(point, bias)
}

pub fn (snapshot &Snapshot) from_offset(offset int) vimmotion.Point {
	return snapshot.display.from_offset(offset)
}

pub fn (snapshot &Snapshot) max_point() vimmotion.Point { return snapshot.display.max_point() }

fn global_offset(excerpt Excerpt, value int) int {
	return excerpt.global_range.start + value - excerpt.buffer_range.start
}

fn local_offset(excerpt Excerpt, value int) int {
	return excerpt.buffer_range.start + value - excerpt.global_range.start
}

fn mapped_input(excerpt Excerpt, range OffsetRange) ?OffsetRange {
	if range.start < excerpt.global_range.start || range.end > excerpt.global_range.end { return none }
	return OffsetRange{
		start: local_offset(excerpt, range.start)
		end: local_offset(excerpt, range.end)
	}
}

fn map_result(excerpt Excerpt, range OffsetRange) ?OffsetRange {
	// MultiBuffer clips results to visible excerpt content, never to a neighbour.
	start := min(max(range.start, excerpt.buffer_range.start), excerpt.buffer_range.end)
	end := min(max(range.end, start), excerpt.buffer_range.end)
	return OffsetRange{
		start: global_offset(excerpt, start)
		end: global_offset(excerpt, end)
	}
}

fn display_range(snapshot &Snapshot, range OffsetRange) Range {
	return Range{start: snapshot.from_offset(range.start), end: snapshot.from_offset(range.end)}
}

fn offset_range(snapshot &Snapshot, range Range) OffsetRange {
	return OffsetRange{start: snapshot.to_offset(range.start, .left), end: snapshot.to_offset(range.end, .left)}
}

fn range_contains(range OffsetRange, offset int) bool { return range.start <= offset && offset <= range.end }

fn spans(range OffsetRange, input OffsetRange) bool {
	return range.start <= input.start && range.end >= input.end
}

fn valid_buffer(snapshot &Snapshot, index int) bool { return index >= 0 && index < snapshot.buffers.len }

fn valid_node(buffer &SyntaxBuffer, index int) bool { return index >= 0 && index < buffer.nodes.len }

fn node_range(buffer &SyntaxBuffer, index int) OffsetRange {
	return OffsetRange{start: buffer.nodes[index].range.start, end: buffer.nodes[index].range.end}
}

fn syntax_layer_at(buffer &SyntaxBuffer, offset int) ?int {
	mut result := -1
	mut width := 2147483647
	for layer in buffer.layers {
		if range_contains(layer.range, offset) && layer.range.end - layer.range.start < width && valid_node(buffer, layer.root) {
			result = layer.root
			width = layer.range.end - layer.range.start
		}
	}
	if result < 0 { return none }
	return result
}

fn first_child_for_byte(buffer &SyntaxBuffer, node int, offset int) ?int {
	if !valid_node(buffer, node) { return none }
	for child in buffer.nodes[node].children {
		// tree-sitter selects the first child whose end byte exceeds the target.
		if valid_node(buffer, child) && buffer.nodes[child].range.end > offset { return child }
	}
	return none
}

fn sibling(buffer &SyntaxBuffer, node int, delta int) ?int {
	if !valid_node(buffer, node) { return none }
	parent := buffer.nodes[node].parent
	if !valid_node(buffer, parent) { return none }
	for index, child in buffer.nodes[parent].children {
		if child == node {
			target := index + delta
			if target >= 0 && target < buffer.nodes[parent].children.len {
				value := buffer.nodes[parent].children[target]
				if valid_node(buffer, value) { return value }
			}
			return none
		}
	}
	return none
}
