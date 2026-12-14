// SPDX-License-Identifier: GPL-3.0-or-later
module editorinput

import encoding.utf8

pub fn (s &Snapshot) clip(offset int, bias Bias) int {
	mut result := max(0, min(offset, s.text.len))
	for result > 0 && result < s.text.len && (s.text[result] & 0xc0) == 0x80 {
		result += if bias == .left { -1 } else { 1 }
	}
	return result
}

pub fn (s &Snapshot) point(offset int) Point {
	end := s.clip(offset, .left)
	mut row := 0
	mut start := 0
	for i in 0 .. end {
		if s.text[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return Point{row, end - start}
}

pub fn (s &Snapshot) line_start(row int) int {
	if row <= 0 { return 0 }
	mut current := 0
	for i in 0 .. s.text.len {
		if s.text[i] == `\n` {
			current++
			if current == row { return i + 1 }
		}
	}
	return s.text.len
}

pub fn (s &Snapshot) line_end(row int) int {
	start := s.line_start(row)
	for i in start .. s.text.len { if s.text[i] == `\n` { return i } }
	return s.text.len
}

pub fn (s &Snapshot) offset(p Point) int {
	return s.clip(min(s.line_start(p.row) + max(0, p.column), s.line_end(p.row)), .left)
}

pub fn (s &Snapshot) line(row int) string { return s.text[s.line_start(row)..s.line_end(row)] }

pub fn (s &Snapshot) line_len(row int) int { return s.line_end(row) - s.line_start(row) }

pub fn (s &Snapshot) max_row() int { return s.point(s.text.len).row }

pub fn (s &Snapshot) contains_at(offset int, needle &string) bool {
	return offset >= 0 && offset + needle.len <= s.text.len && s.text[offset..offset + needle.len] == *needle
}

pub fn (s &Snapshot) slice(r Range) string {
	return s.text[s.clip(r.start, .left)..s.clip(r.end, .right)]
}

pub fn (s &Snapshot) char_at(offset int) ?rune {
	start := s.clip(offset, .left)
	if start >= s.text.len { return none }
	runes := s.text[start..].runes()
	return runes[0]
}

pub fn (s &Snapshot) previous_char(offset int) ?rune {
	end := s.clip(offset, .left)
	if end <= 0 { return none }
	start := s.clip(end - 1, .left)
	runes := s.text[start..end].runes()
	return runes[0]
}

pub fn (s &Snapshot) utf16_offset(offset int) int {
	mut result := 0
	for c in s.text[..s.clip(offset, .left)].runes() { result += if c > 0xffff { 2 } else { 1 } }
	return result
}

pub fn (s &Snapshot) from_utf16(offset int, bias Bias) int {
	mut utf16 := 0
	mut bytes := 0
	for c in s.text.runes() {
		if utf16 >= offset { return bytes }
		width := if c > 0xffff { 2 } else { 1 }
		next_bytes := bytes + c.str().len
		if utf16 + width > offset { return if bias == .left { bytes } else { next_bytes } }
		utf16 += width
		bytes = next_bytes
	}
	return s.text.len
}

pub fn (s &Snapshot) clip_utf16(offset int, bias Bias) int {
	return s.utf16_offset(s.from_utf16(offset, bias))
}

pub fn (s &Snapshot) span_at(offset int) ?BufferSpan {
	for span in s.spans {
		if span.range.start <= offset && offset <= span.range.end { return span }
	}
	return none
}

pub fn (s &Snapshot) editable_at(offset int) bool {
	span := s.span_at(offset) or { return false }
	return span.editable
}

pub fn (s &Snapshot) buffer_range(r Range) ?BufferRange {
	for span in s.spans {
		if span.range.contains(r) {
			return BufferRange{span.buffer_id, Range{span.buffer_start + r.start - span.range.start, span.buffer_start + r.end - span.range.start}}
		}
	}
	return none
}

pub fn (s &Snapshot) language_at(offset int) ?Language {
	mut selected := -1
	mut size := s.text.len + 1
	for i, region in s.languages {
		if region.range.start <= offset && offset <= region.range.end && region.range.end - region.range.start <= size {
			selected = i
			size = region.range.end - region.range.start
		}
	}
	if selected < 0 { return none }
	return s.languages[selected].language.clone()
}

pub fn (s &Snapshot) indent(row int) Indent {
	line := s.line(row)
	mut count := 0
	mut kind := IndentKind.space
	if line.len > 0 && line[0] == `\t` { kind = .tab }
	needle := if kind == .tab { u8(`\t`) } else { u8(` `) }
	for b in line.bytes() {
		if b != needle { break }
		count++
	}
	return Indent{count, kind}
}

pub fn (s &Snapshot) is_line_blank(row int) bool {
	for c in s.line(row).runes() { if !utf8.is_space(c) { return false } }
	return true
}

pub fn (s &Snapshot) syntax_ancestor(r Range) ?Range {
	mut result := Range{}
	mut found := false
	for candidate in s.syntax_ancestors {
		if !candidate.contains(r) { continue }
		if !r.is_empty() && candidate == r { continue }
		if !found || candidate.end - candidate.start < result.end - result.start {
			result = candidate
			found = true
		}
	}
	if found { return result }
	return none
}

fn whitespace_prefix_chars(value &string) int {
	mut count := 0
	for c in value.runes() {
		if !utf8.is_space(c) { break }
		count++
	}
	return count
}

fn chars_slice(value &string, start int, length int) string {
	runes := value.runes()
	a := min(max(start, 0), runes.len)
	b := min(max(a + length, a), runes.len)
	return runes[a..b].string()
}

fn all_whitespace(value &string, allow_newline bool) bool {
	for c in value.runes() {
		if !utf8.is_space(c) || (!allow_newline && c == `\n`) { return false }
	}
	return true
}

fn byte_whitespace(value &string) bool {
	for c in value.bytes() { if c !in [u8(` `), `\t`, `\n`, `\r`, 11, 12] { return false } }
	return true
}

pub fn (e &Editor) newest() Selection {
	mut newest := Selection{}
	for selection in e.selections { if selection.id >= newest.id { newest = selection } }
	return newest
}

// The native buffer supplies the authoritative anchor resolutions. In addition
// to the operation's anchors, track every retained selection and highlight so
// a transaction cannot leave byte offsets dangling after an edit.
fn (mut e Editor) apply(edits []Edit, anchors []Anchor, mode Autoindent, non_coalesce bool) ![]int {
	requested := anchors.len
	mut tracked := anchors.clone()
	for s in e.selections {
		tracked << Anchor{s.start, .right}
		tracked << Anchor{s.end, .right}
	}
	for r in e.autoclose_regions {
		tracked << Anchor{r.range.start, .left}
		tracked << Anchor{r.range.end, .right}
	}
	if ranges := e.copy_highlights(false) {
		for r in ranges {
			tracked << Anchor{r.start, .left}
			tracked << Anchor{r.end, .right}
		}
	}
	if ranges := e.copy_highlights(true) {
		for r in ranges {
			tracked << Anchor{r.start, .right}
			tracked << Anchor{r.end, .left}
		}
	}
	for range in e.temporary_ranges {
		tracked << Anchor{range.start, .left}
		tracked << Anchor{range.end, .right}
	}
	expected := tracked.len
	core := e.host.core.get()
	result := core.api.apply(core.id, &e.snapshot, EditRequest{ edits: edits, anchors: tracked, autoindent: mode, non_coalesce: non_coalesce, linked_ranges: e.linked_edit_ranges.clone() })!
	if result.resolved.len != expected {
		return error('buffer adapter returned an incorrect anchor count')
	}
	mut i := requested
	for mut s in e.selections {
		s.start = result.resolved[i]
		s.end = result.resolved[i + 1]
		i += 2
	}
	for mut r in e.autoclose_regions {
		r.range = Range{result.resolved[i], result.resolved[i + 1]}
		i += 2
	}
	if ranges := e.copy_highlights(false) {
		mut mapped := []Range{}
		for _ in ranges {
			mapped << Range{result.resolved[i], result.resolved[i + 1]}
			i += 2
		}
		e.marked_ranges = mapped
	}
	if ranges := e.copy_highlights(true) {
		mut mapped := []Range{}
		for _ in ranges {
			mapped << Range{result.resolved[i], result.resolved[i + 1]}
			i += 2
		}
		e.pending_ranges = mapped
	}
	for mut range in e.temporary_ranges {
		range.start = result.resolved[i]
		range.end = result.resolved[i + 1]
		i += 2
	}
	out := result.resolved[..requested].clone()
	e.snapshot = result.snapshot.clone()
	e.linked_edit_ranges = result.linked_ranges.clone()
	return out
}

fn (mut e Editor) begin() ! {
	if e.transaction_depth == 0 {
		core := e.host.core.get()
		transaction := core.api.begin_transaction(core.id)!
		e.transaction_id = transaction.value
	}
	e.transaction_depth++
}

fn (mut e Editor) end() {
	e.transaction_depth--
	if e.transaction_depth == 0 {
		core := e.host.core.get()
		core.api.end_transaction(core.id)
	}
}

fn (mut e Editor) select(selections []Selection, scroll bool, completions bool) ! {
	e.select_with_ids(selections, scroll, completions, false)!
}

fn (mut e Editor) select_with_ids(selections []Selection, scroll bool, completions bool, allocate_ids bool) ! {
	e.selections = selections
	core := e.host.core.get()
	e.selections = core.api.select(core.id, &e.selections, scroll, completions, allocate_ids)!
	e.newest_selection_id = e.newest().id
	current := e.selections.clone()
	e.invalidate_autoclose_regions(&current)
}

// Rust str::trim_start/trim_end use Unicode White_Space, unlike byte sets.
fn trim_end_ws(value &string) string {
	runes := value.runes()
	mut end := value.len
	for i := runes.len - 1; i >= 0; i-- {
		if !utf8.is_space(runes[i]) { break }
		end -= runes[i].str().len
	}
	return (*value)[..end]
}

fn trim_start_ws(value &string) string {
	mut start := 0
	for c in value.runes() {
		if !utf8.is_space(c) { break }
		start += c.str().len
	}
	return (*value)[start..]
}
