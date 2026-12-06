// SPDX-License-Identifier: GPL-3.0-or-later
module languageoutline

import sync.arc

// These typed tree records adapt the sibling buffer/tree-sitter snapshot.
pub struct SyntaxNode {
pub:
	range Range[Point]
	children []SyntaxNode
}
pub struct BufferSnapshot {
pub:
	indents map[int]int
	ancestors []SyntaxNode
}
fn compare(a Point, b Point) int {
	return if a.row < b.row || (a.row == b.row && a.column < b.column) { -1 } else if a.row == b.row && a.column == b.column { 0 } else { 1 }
}
fn (snapshot &BufferSnapshot) indent_size_for_line(row int) int { return snapshot.indents[row] or { 0 } }
fn (snapshot &'a BufferSnapshot) syntax_ancestor['a](range &Range[Point]) ?&'a SyntaxNode {
	for i in 0..snapshot.ancestors.len {
		if compare(snapshot.ancestors[i].range.start, range.start) <= 0 && compare(snapshot.ancestors[i].range.end, range.end) >= 0 { return &snapshot.ancestors[i] }
	}
	return none
}
fn map_range[T](range &Range[T], snapshot &BufferSnapshot, to_point fn (&T, &BufferSnapshot) Point) Range[Point] {
	return Range[Point]{to_point(&range.start, snapshot), to_point(&range.end, snapshot)}
}
pub fn (item &OutlineItem[T]) to_point(snapshot &BufferSnapshot, convert fn (&T, &BufferSnapshot) Point) OutlineItem[Point] {
	return OutlineItem[Point]{
		depth: item.depth
		range: map_range(&item.range, snapshot, convert)
		selection_range: map_range(&item.selection_range, snapshot, convert)
		source_range_for_text: map_range(&item.source_range_for_text, snapshot, convert)
		text: item.text.clone()
		highlight_ranges: item.highlight_ranges.clone()
		name_ranges: item.name_ranges.clone()
		body: if range := item.body { map_range(&range, snapshot, convert) } else { none }
		annotation_range: if range := item.annotation_range { map_range(&range, snapshot, convert) } else { none }
	}
}

fn body_node_range(node &SyntaxNode, wanted &Range[Point]) ?Range[Point] {
	if compare(node.range.start, wanted.start) < 0 || compare(node.range.end, wanted.end) > 0 {
		// Match tree-sitter's first child whose end lies beyond the query point.
		for child in node.children {
			if compare(child.range.end, wanted.start) > 0 { return body_node_range(&child, wanted) }
		}
		return none
	}
	mut index := node.children.len - 1
	for index >= 0 {
		if node.children[index].children.len > 0 { return node.children[index].range.clone() }
		index--
	}
	return none
}

pub fn (item &OutlineItem[T]) body_range(snapshot &BufferSnapshot, convert fn (&T, &BufferSnapshot) Point) ?Range[Point] {
	if range := item.body { return map_range(&range, snapshot, convert) }
	range := map_range(&item.range, snapshot, convert)
	start_indent := snapshot.indent_size_for_line(range.start.row)
	node := snapshot.syntax_ancestor(&range) or { return none }
	body := body_node_range(node, &range) or { return none }
	mut start_row := body.start.row
	mut end_row := body.end.row
	for start_row < end_row && snapshot.indent_size_for_line(start_row) == start_indent { start_row++ }
	for start_row < end_row && snapshot.indent_size_for_line(end_row - 1) == start_indent { end_row-- }
	if start_row < end_row { return Range[Point]{Point{start_row, 0}, Point{end_row, 0}} }
	return none
}

pub struct HighlightToken {
pub:
	range Range[int]
	id int
}
pub struct Language {
pub:
	highlight fn (&string, Range[int]) ![]HighlightToken = missing_highlighter
}
pub struct SyntaxTheme {
pub:
	styles map[int]HighlightStyle
}
fn missing_highlighter(_ &string, _ Range[int]) ![]HighlightToken { return error('language highlighter is not connected') }
pub fn highlight_ranges_from_text(text &string, language &arc.Arc[Language], theme &SyntaxTheme) ![]Highlight {
	tokens := language.get().highlight(text, Range[int]{0, text.len})!
	mut out := []Highlight{}
	for token in tokens {
		if style := theme.styles[token.id] { out << Highlight{range: token.range.clone(), style: style} }
	}
	return out
}
