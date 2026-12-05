// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxpolicy

import encoding.utf8

enum SegmentKind { literal wildcard any_depth }
struct Segment implements IClone {
	kind SegmentKind
	text string
}
pub struct PathPattern implements IClone, Drop {
mut:
	source string
	segments []Segment
	released bool
}
fn (mut pattern PathPattern) drop() {
	if pattern.released { return }
	pattern.released = true
	unsafe { pattern.segments.free(); pattern.source.free() }
}

// Raw Unix path bytes are borrowed; '?' matches a byte, including invalid UTF-8.
struct ByteView['a] implements Copy {
	source &'a string
	start int
	end int
}
fn (view &ByteView) len() int { return view.end - view.start }
fn (view &ByteView) at(index int) u8 { return (*view.source)[view.start + index] }
fn (view &ByteView) equals(text &string) bool {
	if view.len() != text.len { return false }
	for index in 0 .. text.len { if view.at(index) != (*text)[index] { return false } }
	return true
}

struct ComponentSpan implements Copy { mut: start int end int }
// Fixed cache plus borrowed streaming fallback: no heap allocation or depth cap
// in path lookups. Snapshots preserve Rust's cloneable component iterator.
struct MatchingComponents implements Copy {
	cache [32]ComponentSpan
	length int
	streaming bool
mut:
	index int
	offset int
	current_start int
	current_end int
	has_current bool
}

fn (input MatchingComponents) next(path &string) MatchingComponents {
	mut components := input
	components.has_current = false
	if !components.streaming {
		if components.index >= components.length { return components }
		span := components.cache[components.index]
		components.index++
		components.current_start = span.start
		components.current_end = span.end
		components.has_current = true
		return components
	}
	for components.offset < path.len {
		for components.offset < path.len && (*path)[components.offset] == `/` { components.offset++ }
		start := components.offset
		for components.offset < path.len && (*path)[components.offset] != `/` { components.offset++ }
		end := components.offset
		if start == end || (end == start + 1 && (*path)[start] == `.`) { continue }
		components.current_start = start
		components.current_end = end
		components.has_current = true
		return components
	}
	return components
}

fn matching_components(path &string) ?MatchingComponents {
	mut spans := [32]ComponentSpan{}
	mut length := 0
	mut offset := 0
	for offset < path.len {
		for offset < path.len && (*path)[offset] == `/` { offset++ }
		start := offset
		for offset < path.len && (*path)[offset] != `/` { offset++ }
		end := offset
		if end == start { continue }
		if end == start + 2 && (*path)[start] == `.` && (*path)[start + 1] == `.` { return none }
		if end == start + 1 && (*path)[start] == `.` {
			// Unix Path::components preserves leading relative '.', but removes
			// interior/trailing '.', repeated separators and the root component.
			if start == 0 { return none }
			continue
		}
		if length < 32 { spans[length] = ComponentSpan{start: start, end: end} }
		length++
	}
	return MatchingComponents{cache: spans, length: length, streaming: length > 32}
}

pub fn new_path_pattern(source string) !PathPattern {
	if !source.starts_with('/') { return error('path pattern `${source}` must be absolute') }
	mut segments := []Segment{}
	for component in source.split('/') {
		if component.len == 0 { continue }
		if component == '.' || component == '..' { return error('path pattern `${source}` must not contain `.` or `..`') }
		if component == '**' {
			segments << Segment{kind: .any_depth}
		} else if component.contains('**') {
			return error('`**` must be a whole component in path pattern `${source}`')
		} else if component.contains('*') || component.contains('?') {
			segments << Segment{kind: .wildcard, text: component.clone()}
		} else {
			segments << Segment{kind: .literal, text: component.clone()}
		}
	}
	return PathPattern{source: source, segments: segments}
}
pub fn literal_path(path &string) !PathPattern {
	if !utf8.validate_str(*path) { return error('path ${utf8_lossy(path)} is not valid UTF-8') }
	if path.contains('*') || path.contains('?') { return error('path ${path} contains wildcard characters') }
	return new_path_pattern(path.clone())
}
fn utf8_lossy(path &string) string {
	// V's rune decoder substitutes U+FFFD for invalid leading bytes. Valid paths
	// retain their exact byte sequence; this helper is used only in diagnostics.
	return path.runes().string()
}
pub fn root_pattern() PathPattern { return PathPattern{source: '/'} }
pub fn (pattern &'a PathPattern) as_str['a]() &'a string { return &pattern.source }
pub fn path_pattern_try_from(source string) !PathPattern { return new_path_pattern(source) }
fn (pattern &PathPattern) owned_source() string { return pattern.source.clone() }
pub fn path_pattern_into_string(pattern PathPattern) string {
	result := pattern.owned_source()
	drop_owned(pattern)
	return result
}

pub fn (pattern &PathPattern) matches(path &string) bool {
	components := matching_components(path) or { return false }
	return pattern.matches_components(components, path)
}
fn (segment &Segment) matches(component &ByteView) bool {
	return match segment.kind {
		.literal { component.equals(&segment.text) }
		.wildcard { wildcard_matches(&segment.text, component) }
		.any_depth { true }
	}
}
fn (pattern &PathPattern) matches_components(input MatchingComponents, path &string) bool {
	mut components := input
	mut saved := input
	mut position := 0
	mut after_star := 0
	mut restart := false
	for {
		if position == pattern.segments.len { return true }
		if pattern.segments[position].kind == .any_depth {
			position++
			after_star = position
			saved = components
			restart = true
			continue
		}
		components = components.next(path)
		if components.has_current {
			component := ByteView{source: path, start: components.current_start, end: components.current_end}
			if pattern.segments[position].matches(&component) { position++; continue }
		}
		if !restart { return false }
		saved = saved.next(path)
		if !saved.has_current { return false }
		position = after_star
		components = saved
	}
	return false
}

pub struct MatchState implements IClone {
pub:
	matched bool
	positions []int
}
pub fn (pattern &PathPattern) state_after(path &string) MatchState {
	mut components := matching_components(path) or { return MatchState{} }
	end := pattern.segments.len
	mut positions := pattern.closure([0])
	for {
		components = components.next(path)
		if !components.has_current { break }
		component := ByteView{source: path, start: components.current_start, end: components.current_end}
		if end in positions { return MatchState{matched: true} }
		mut next := []int{}
		for position in positions {
			segment := &pattern.segments[position]
			if segment.kind == .any_depth {
				insert_position(mut next, position)
			} else if segment.matches(&component) {
				insert_position(mut next, position + 1)
			}
		}
		positions = pattern.closure(next)
	}
	return if end in positions { MatchState{matched: true} } else { MatchState{positions: positions} }
}
fn insert_position(mut positions []int, value int) bool {
	for index, position in positions {
		if position == value { return false }
		if position > value { positions.insert(index, value); return true }
	}
	positions << value
	return true
}
fn (pattern &PathPattern) closure(input []int) []int {
	mut positions := input.clone()
	mut stack := positions.clone()
	for stack.len > 0 {
		position := stack.pop()
		if position < pattern.segments.len && pattern.segments[position].kind == .any_depth && insert_position(mut positions, position + 1) {
			stack << position + 1
		}
	}
	return positions
}
fn wildcard_matches(pattern &string, text &ByteView) bool {
	mut position := 0
	mut consumed := 0
	mut restart := false
	mut after_star := 0
	mut saved := 0
	for consumed < text.len() {
		if position < pattern.len && (*pattern)[position] == `*` {
			position++
			after_star = position
			saved = consumed
			restart = true
		} else if position < pattern.len && ((*pattern)[position] == `?` || (*pattern)[position] == text.at(consumed)) {
			position++
			consumed++
		} else {
			if !restart { return false }
			saved++
			position = after_star
			consumed = saved
		}
	}
	for position < pattern.len { if (*pattern)[position] != `*` { return false }; position++ }
	return true
}
