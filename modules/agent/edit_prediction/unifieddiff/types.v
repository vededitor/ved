// SPDX-License-Identifier: GPL-3.0-or-later
module unifieddiff

import strconv
import modules.agent.edit_prediction.reorderpatch

pub const cursor_position_marker = '[CURSOR_POSITION]'
pub const inline_cursor_marker = '<|user_cursor|>'

pub struct Range {
pub mut:
	start int
	end   int
}

pub struct Edit implements Owned, IClone {
pub mut:
	range Range
	text  string
}

pub struct Hunk implements Owned, IClone {
pub mut:
	context    string
	edits      []Edit
	start_line ?u32
}

pub fn (hunk &Hunk) is_empty() bool { return hunk.context.len == 0 && hunk.edits.len == 0 }

pub enum FileStatus {
	created
	modified
	deleted
}

pub enum EventKind {
	hunk
	file_end
}

pub struct DiffEvent implements Owned, IClone {
pub:
	kind       EventKind
	path       string
	hunk       Hunk
	status     FileStatus
	renamed_to ?string
}

// V represents Result<Option<DiffEvent>> as a fallible ParserStep containing an option.
pub struct ParserStep implements Owned {
pub:
	event ?DiffEvent
}

pub enum LineKind {
	old_path
	new_path
	hunk_header
	context
	deletion
	addition
	no_newline
	garbage
}

pub struct HunkLocation {
pub:
	start_line_old u32
	count_old      u32
	start_line_new u32
	count_new      u32
}

pub struct DiffLine implements Owned, IClone {
pub:
	kind     LineKind
	text     string
	location ?HunkLocation
}

// A Cow keeps the source borrow alive; only rewritten output owns additional bytes.
pub struct CowText['a] implements Owned {
	source &'a string
pub:
	is_borrowed bool
	owned       string
}

pub fn (text &CowText['a]) to_string['a]() string {
	return if text.is_borrowed { text.source.clone() } else { text.owned.clone() }
}

pub fn parse_diff_line(line &string) DiffLine {
	return try_parse_diff_line(line) or { DiffLine{ kind: .garbage, text: line.clone() } }
}

pub fn try_parse_diff_line(line &string) ?DiffLine {
	if line.starts_with('\\ No newline') { return DiffLine{ kind: .no_newline } }
	if line.starts_with('---') {
		header := line[3..]
		if trimmed := eat_required_whitespace(&header) {
			return DiffLine{ kind: .old_path, text: parse_header_path('a/', &trimmed) }
		}
	}
	if line.starts_with('+++') {
		header := line[3..]
		if trimmed := eat_required_whitespace(&header) {
			return DiffLine{ kind: .new_path, text: parse_header_path('b/', &trimmed) }
		}
	}
	if line.starts_with('@@') {
		header := line[2..]
		if trimmed := eat_required_whitespace(&header) {
			if trimmed.starts_with('...') { return DiffLine{ kind: .hunk_header } }
			tokens := reorderpatch.rust_fields(&trimmed)
			if tokens.len < 2 || !tokens[0].starts_with('-') || !tokens[1].starts_with('+') {
				return none
			}
			old := tokens[0][1..].split(',')
			new := tokens[1][1..].split(',')
			old_start := parse_u32(&old[0])?
			old_count := if old.len > 1 { parse_u32(&old[1])? } else { u32(1) }
			new_start := parse_u32(&new[0])?
			new_count := if new.len > 1 { parse_u32(&new[1])? } else { u32(1) }
			if old.len > 2 || new.len > 2 { return none }
			return DiffLine{
				kind:     .hunk_header
				location: HunkLocation{
					start_line_old: if old_start == 0 { 0 } else { old_start - 1 }
					count_old:      old_count
					start_line_new: if new_start == 0 { 0 } else { new_start - 1 }
					count_new:      new_count
				}
			}
		}
	}
	if line.starts_with('-') { return DiffLine{ kind: .deletion, text: line[1..] } }
	if line.len == 0 { return DiffLine{ kind: .context } }
	if line.starts_with(' ') { return DiffLine{ kind: .context, text: line[1..] } }
	if line.starts_with('+') { return DiffLine{ kind: .addition, text: line[1..] } }
	return none
}

fn parse_u32(text &string) ?u32 {
	// Rust's unsigned FromStr permits one leading plus, unlike V's parse_uint.
	start := if text.starts_with('+') { 1 } else { 0 }
	value := strconv.parse_uint(text[start..], 10, 32) or { return none }
	return u32(value)
}

pub fn (line &DiffLine) to_string() string {
	return match line.kind {
		.old_path { '--- ${line.text}' }
		.new_path { '+++ ${line.text}' }
		.hunk_header {
			if location := line.location {
				'@@ -${location.start_line_old + 1},${location.count_old} +${location.start_line_new + 1},${location.count_new} @@'
			} else {
				'@@ ... @@'
			}
		}
		.context { ' ${line.text}' }
		.deletion { '-${line.text}' }
		.addition { '+${line.text}' }
		.no_newline { '\\ No newline at end of file' }
		.garbage { line.text.clone() }
	}
}

pub fn parse_header_path(prefix string, header &string) string {
	if !header.contains('"') && !header.contains('\\') {
		mut end := 0
		for end < header.len && !ascii_space((*header)[end]) { end++ }
		path := header[..end]
		return if path.starts_with(prefix) { path[prefix.len..] } else { path.clone() }
	}
	mut path := ''.to_owned()
	mut quoted := false
	mut strip := true
	chars := header.runes()
	mut i := 0
	for i < chars.len {
		c := chars[i]
		i++
		if c == `"` {
			quoted = !quoted
		} else if c == `\\` {
			if i == chars.len { break }
			path += chars[i].str()
			i++
		} else if c < 128 && ascii_space(u8(c)) && !quoted {
			break
		} else {
			path += c.str()
		}
		if strip && path == prefix {
			strip = false
			path = ''
		}
	}
	return path
}

pub fn eat_required_whitespace(header &string) ?string {
	mut start := 0
	for start < header.len && ascii_space((*header)[start]) { start++ }
	if start == 0 { return none }
	return header[start..]
}

fn ascii_space(byte u8) bool { return byte in [u8(9), 10, 12, 13, 32] }

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

pub fn (step &ParserStep) get_event() ?DiffEvent {
	if event := step.event { return event.clone() }
	return none
}
