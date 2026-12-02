// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc.
// Translated from project.rs at 1ee5d079e0c70319134f3579db345be210b808bb,
// lines 7300–7482. Snapshot primitives are supplied by the language module.
module projectcore

pub enum DebugProtoPromptLevel {
	info
	warning
	critical
}

pub enum DebugPromptLevel {
	info
	warning
	critical
}

pub struct DebugPoint {
pub:
	row    int
	column int
}

pub struct DebugByteRange {
pub:
	start int
	end   int
}

pub enum DebugAnchorBias {
	before
	after
}

// CRDT anchors contain copyable identities; the buffer module interprets them.
pub struct DebugAnchor {
pub:
	buffer_id u64
	token     u64
	offset    int
	bias      DebugAnchorBias
}

pub struct DebugAnchorRange {
pub:
	start DebugAnchor
	end   DebugAnchor
}

pub enum DebugCaptureKind {
	variable
	scope
}

pub struct DebugCapture {
pub:
	range DebugByteRange
	kind  DebugCaptureKind
}

// A syntax-node description owns its kind string. Its numeric identity is only
// resolved while the caller's immutable syntax snapshot remains borrowed.
pub struct DebugSyntaxNode implements IClone {
pub:
	id    u64
	kind  string
	range DebugByteRange
}

pub struct DebugExpression implements IClone {
pub:
	expression string
	range      DebugAnchorRange
}

pub enum DebugVariableScope {
	global
	local
}

pub enum DebugVariableLookupKind {
	variable
}

pub struct DebugInlineValueLocation implements IClone {
pub:
	variable_name string
	scope         DebugVariableScope
	lookup        DebugVariableLookupKind
	row           int
	column        int
}

// Typed placeholders for language::BufferSnapshot and Rust's Unicode character
// predicates. Implementations must preserve UTF-16/byte conversion, tree query
// order and Rust char::{is_alphabetic,is_alphanumeric,is_whitespace} membership.
// In particular, ASCII-only or Unicode-category-L-only predicates are not an
// equivalent substitute for Rust's Unicode Alphabetic property.
// Every text or node description returned here is an independent owned value;
// no borrowed syntax node or text view may escape the snapshot's lifetime.
pub interface DebugSnapshot {
	point_utf16_to_offset(point DebugPoint) int
	point_to_offset(point DebugPoint) int
	offset_to_point(offset int) DebugPoint
	surrounding_word(offset int) DebugByteRange
	syntax_ancestor(range DebugByteRange) ?DebugSyntaxNode
	syntax_parent(node_id u64) ?DebugSyntaxNode
	debug_variables_query(range DebugByteRange) []DebugCapture
	text_for_range(range DebugByteRange) string
	anchor_before(offset int) DebugAnchor
	anchor_after(offset int) DebugAnchor
	is_alphabetic(character rune) bool
	is_alphanumeric(character rune) bool
	is_whitespace(character rune) bool
}

// project.rs L7300: protobuf prompt payloads only select the UI severity.
pub fn proto_to_prompt(level DebugProtoPromptLevel) DebugPromptLevel {
	return match level {
		.info { .info }
		.warning { .warning }
		.critical { .critical }
	}
}

// project.rs L7308: prefer a language query, then the enclosing member
// expression, and finally a syntax-checked identifier. Each successful result
// moves its owned text to the caller; the snapshot remains borrowed throughout.
pub fn hovered_debug_expression(snapshot &DebugSnapshot, position DebugPoint) ?DebugExpression {
	if expression := hovered_debug_variable_expression(snapshot, position) {
		return expression
	}
	if expression := hovered_debug_member_expression(snapshot, position) {
		return expression
	}
	return hovered_debug_identifier_expression(snapshot, position)
}

// project.rs L7317: the surrounding word must contain the cursor (exclusive
// upper bound), exactly match an identifier node, and contain only Unicode
// identifier characters accepted by the upstream alphabetic/alphanumeric rules.
pub fn hovered_debug_identifier_expression(snapshot &DebugSnapshot, position DebugPoint) ?DebugExpression {
	offset := snapshot.point_utf16_to_offset(position)
	range := snapshot.surrounding_word(offset)
	if range.start == range.end || !debug_range_contains(range, offset) {
		return none
	}
	node := snapshot.syntax_ancestor(DebugByteRange{offset, offset}) or { return none }
	if node.kind != 'identifier' || node.range != range {
		return none
	}
	expression := snapshot.text_for_range(range)
	characters := expression.runes()
	if characters.len == 0
		|| !(snapshot.is_alphabetic(characters[0]) || characters[0] == `_`) {
		return none
	}
	for character in characters {
		if !(snapshot.is_alphanumeric(character) || character == `_`) {
			return none
		}
	}
	return DebugExpression{
		expression: expression
		range:      DebugAnchorRange{
			start: snapshot.anchor_before(range.start)
			end:   snapshot.anchor_after(range.end)
		}
	}
}

// project.rs L7347: variable captures include their upper cursor boundary.
// Keep the first shortest capture, matching Iterator::min_by_key's tie rule.
pub fn hovered_debug_variable_expression(snapshot &DebugSnapshot, position DebugPoint) ?DebugExpression {
	offset := snapshot.point_utf16_to_offset(position)
	captures := snapshot.debug_variables_query(DebugByteRange{offset, offset})
	mut best := ?DebugByteRange(none)
	for capture in captures {
		if capture.kind != .variable || capture.range.start > offset || offset > capture.range.end {
			continue
		}
		if previous := best {
			if capture.range.end - capture.range.start >= previous.end - previous.start {
				continue
			}
		}
		best = capture.range
	}
	range := best or { return none }
	return DebugExpression{
		expression: snapshot.text_for_range(range)
		range:      DebugAnchorRange{
			start: snapshot.anchor_before(range.start)
			end:   snapshot.anchor_after(range.end)
		}
	}
}

// project.rs L7370: climb while the node includes the cursor. Replacing the
// match at each accepted ancestor selects the outermost qualifying expression.
pub fn hovered_debug_member_expression(snapshot &DebugSnapshot, position DebugPoint) ?DebugExpression {
	offset := snapshot.point_utf16_to_offset(position)
	mut node := snapshot.syntax_ancestor(DebugByteRange{offset, offset}) or { return none }
	mut best_match := ?DebugExpression(none)
	for {
		range := node.range
		if range.start > offset || offset > range.end {
			break
		}
		expression := snapshot.text_for_range(range)
		if looks_like_debug_hover_member_expression(&expression, snapshot) {
			best_match = DebugExpression{
				expression: expression
				range:      DebugAnchorRange{
					start: snapshot.anchor_before(range.start)
					end:   snapshot.anchor_after(range.end)
				}
			}
		}
		parent := snapshot.syntax_parent(node.id) or { break }
		node = parent
	}
	return best_match
}

// project.rs L7403: the 128 limit counts UTF-8 bytes, not Unicode characters.
// Keep the deliberately narrow punctuation allowlist and reject whitespace
// anywhere; this is the upstream heuristic rather than a language parser.
pub fn looks_like_debug_hover_member_expression(expression &string, snapshot &DebugSnapshot) bool {
	if expression.len == 0 || expression.len > 128 {
		return false
	}
	if !(expression.contains('.') || expression.contains('[') || expression.contains('->')) {
		return false
	}
	for character in expression.runes() {
		if snapshot.is_whitespace(character) {
			return false
		}
		if !snapshot.is_alphanumeric(character)
			&& character !in [`_`, `.`, `[`, `]`, `(`, `)`, `"`, `'`, `-`, `>`] {
			return false
		}
	}
	return true
}

// project.rs L7417: query order controls the nested scope stack. Range.contains
// uses an exclusive end, including when deciding whether an enclosing scope
// contains another scope's end. Deduplicate by the variable's ending byte
// offset, and stop at the first variable below the active debugger row.
pub fn provide_inline_values(captures &[]DebugCapture, snapshot &DebugSnapshot, max_row int) []DebugInlineValueLocation {
	mut variables := []DebugInlineValueLocation{}
	mut variable_positions := map[int]bool{}
	mut scopes := []DebugByteRange{}
	active_debug_line_offset := snapshot.point_to_offset(DebugPoint{max_row, 0})
	for capture in captures {
		range := capture.range
		match capture.kind {
			.variable {
				variable_name := snapshot.text_for_range(range)
				point := snapshot.offset_to_point(range.end)
				for scopes.len > 0 && !debug_range_contains(scopes[scopes.len - 1], range.start) {
					scopes.delete_last()
				}
				if point.row > max_row {
					break
				}
				scope := if scopes.len == 0
					|| !debug_range_contains(scopes[scopes.len - 1], active_debug_line_offset) {
					DebugVariableScope.global
				} else {
					DebugVariableScope.local
				}
				if range.end !in variable_positions {
					variable_positions[range.end] = true
					variables << DebugInlineValueLocation{
						variable_name: variable_name
						scope:         scope
						lookup:        .variable
						row:           point.row
						column:        point.column
					}
				}
			}
			.scope {
				for scopes.len > 0 {
					previous := scopes[scopes.len - 1]
					if debug_range_contains(previous, range.start)
						&& debug_range_contains(previous, range.end) {
						break
					}
					scopes.delete_last()
				}
				scopes << range
			}
		}
	}
	return variables
}

fn debug_range_contains(range DebugByteRange, offset int) bool {
	return range.start <= offset && offset < range.end
}
