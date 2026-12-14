// SPDX-License-Identifier: GPL-3.0-or-later
module unifieddiff

import modules.agent.edit_prediction.reorderpatch

pub fn strip_diff_path_prefix['a](diff &'a string, prefix &string) CowText['a] {
	if prefix.len == 0 { return CowText['a]{ source: diff, is_borrowed: true } }
	prefix_slash := '${*prefix}/'
	mut needs_rewrite := false
	for line in reorderpatch.source_lines(diff) {
		parsed := parse_diff_line(&line)
		if parsed.kind in [.old_path, .new_path] && parsed.text.starts_with(prefix_slash) {
			needs_rewrite = true
			break
		}
	}
	if !needs_rewrite { return CowText['a]{ source: diff, is_borrowed: true } }
	mut result := ''.to_owned()
	for line in reorderpatch.source_lines(diff) {
		parsed := parse_diff_line(&line)
		if parsed.kind in [.old_path, .new_path] {
			path := if parsed.text.starts_with(prefix_slash) {
				parsed.text[prefix_slash.len..]
			} else {
				parsed.text.clone()
			}
			if parsed.kind == .old_path {
				result += '--- a/${path}\n'
			} else {
				result += '+++ b/${path}\n'
			}
		} else {
			result += '${line}\n'
		}
	}
	return CowText['a]{ source: diff, owned: result }
}

pub fn strip_diff_metadata(diff &string) string {
	mut result := ''.to_owned()
	for line in reorderpatch.source_lines(diff) {
		parsed := parse_diff_line(&line)
		if parsed.kind != .garbage { result += '${line}\n' }
	}
	return result
}

pub fn extract_cursor_from_patch(patch &string) (string, ?int) {
	mut clean := ''.to_owned()
	mut cursor := ?int(none)
	mut line_start := 0
	for line in reorderpatch.source_lines(patch) {
		if clean.len > 0 { clean += '\n' }
		parsed := parse_diff_line(&line)
		match parsed.kind {
			.addition {
				content := parsed.text.replace(inline_cursor_marker, '')
				if cursor == none {
					if offset := parsed.text.index(inline_cursor_marker) {
						cursor = line_start + offset
					}
				}
				clean += '+${content}'
				line_start += content.len + 1
			}
			.context {
				clean += line
				line_start += parsed.text.len + 1
			}
			else { clean += line }
		}
	}
	if patch.ends_with('\n') && clean.len > 0 { clean += '\n' }
	return clean, cursor
}

fn match_offsets(text &string, pattern &string) []int {
	mut offsets := []int{}
	if pattern.len == 0 {
		for i in 0 .. text.len { if (*text)[i] & 0xc0 != 0x80 { offsets << i } }
		offsets << text.len
		return offsets
	}
	mut offset := 0
	for offset + pattern.len <= text.len {
		if text[offset..offset + pattern.len] == *pattern {
			offsets << offset
			offset += pattern.len
		} else {
			offset++
		}
	}
	return offsets
}

pub fn find_context_candidates(text &string, mut hunk Hunk) []int {
	candidates := match_offsets(text, &hunk.context)
	if candidates.len > 0 { return candidates }
	if hunk.context.ends_with('\n') {
		old_len := hunk.context.len
		hunk.context = hunk.context[..old_len - 1]
		new_len := hunk.context.len
		if new_len > 0 {
			mut fallback := []int{}
			for offset in match_offsets(text, &hunk.context) {
				if offset + new_len == text.len { fallback << offset }
			}
			if fallback.len > 0 {
				for mut edit in hunk.edits {
					touched_phantom := edit.range.end > new_len
					edit.range.start = int_min(edit.range.start, new_len)
					edit.range.end = int_min(edit.range.end, new_len)
					if touched_phantom && edit.text.ends_with('\n') {
						edit.text = edit.text[..edit.text.len - 1]
					}
				}
				return fallback
			}
		}
		hunk.context += '\n'
		assert hunk.context.len == old_len
	}
	return []int{}
}

pub fn disambiguate_by_line_number(candidates &[]int, expected_line ?u32, offset_to_line fn (int) u32) ?int {
	if candidates.len == 0 { return none }
	if candidates.len == 1 { return (*candidates)[0] }
	expected := expected_line or { return none }
	for offset in *candidates { if offset_to_line(offset) == expected { return offset } }
	return none
}

pub fn encode_cursor_in_patch(patch &string, cursor_offset ?int) string {
	cursor := cursor_offset or { return patch.clone() }
	mut result := ''.to_owned()
	mut line_start := 0
	for line in reorderpatch.source_lines(patch) {
		if result.len > 0 { result += '\n' }
		parsed := parse_diff_line(&line)
		match parsed.kind {
			.addition {
				content := parsed.text.replace(inline_cursor_marker, '')
				line_end := line_start + content.len
				result += '+'
				position := cursor - line_start
				if cursor >= line_start && cursor <= line_end && utf8_boundary(&content, position) {
					result += content[..position] + inline_cursor_marker + content[position..]
				} else {
					result += content
				}
				line_start = line_end + 1
			}
			.context {
				result += line
				line_start += parsed.text.len + 1
			}
			else { result += line }
		}
	}
	if patch.ends_with('\n') { result += '\n' }
	return result
}

fn utf8_boundary(text &string, offset int) bool {
	return offset >= 0 && offset <= text.len && (offset == text.len || (*text)[offset] & 0xc0 != 0x80)
}

pub fn apply_diff_to_string(diff &string, text &string) !string {
	result, _ := apply_diff_to_string_with_hunk_offset(diff, text)!
	return result
}

pub fn apply_diff_to_string_with_hunk_offset(diff &string, text &string) !(string, ?int) {
	mut parser := new_diff_parser(diff)
	mut result := text.clone()
	mut first_offset := ?int(none)
	mut line_delta := i64(0)
	for {
		step := parser.next() or { return error('Failed to parse diff: ${err}') }
		event := step.get_event() or { break }
		if event.kind == .file_end {
			line_delta = 0
			continue
		}
		mut hunk := event.hunk.clone()
		candidates := find_context_candidates(&result, mut hunk)
		mut adjusted := ?u32(none)
		if start := hunk.start_line {
			number := i64(start) + line_delta
			if number >= 0 && number <= i64(0xffffffff) { adjusted = u32(number) }
		}
		snapshot := result.clone()
		offset := disambiguate_by_line_number(&candidates, adjusted, fn [snapshot] (position int) u32 {
			return u32(snapshot[..position].count('\n'))
		}) or { return error("couldn't resolve hunk") }
		if first_offset == none { first_offset = offset }
		mut hunk_delta := i64(0)
		for index := hunk.edits.len - 1; index >= 0; index-- {
			edit := &hunk.edits[index]
			start := offset + edit.range.start
			end := offset + edit.range.end
			if start < 0 || end < start || end > result.len || !utf8_boundary(&result, start) || !utf8_boundary(&result, end) {
				return error('invalid hunk edit range')
			}
			deleted := result[start..end].count('\n')
			inserted := edit.text.count('\n')
			result = result[..start] + edit.text + result[end..]
			hunk_delta += i64(inserted) - i64(deleted)
		}
		line_delta += hunk_delta
	}
	return result, first_offset
}
