// SPDX-License-Identifier: GPL-3.0-or-later
module readfiletool

import math
import strings

pub fn resolve_line_range(start_line ?u32, end_line ?u32) (u32, u32) {
	start := math.max(start_line or { u32(1) }, u32(1))
	end := math.max(end_line or { u32(0xffffffff) }, start)
	return start, end
}

pub fn format_with_line_numbers(text &string, start_line u32) string {
	if text.len == 0 { return '' }
	mut output := strings.new_builder(text.len + text.len / 4)
	chunks := [text.clone()]
	write_lines_numbered(mut output, &chunks, start_line)
	return output.str()
}

pub struct LineState {
pub mut:
	chars     int
	truncated bool
}

pub fn append_line_segment(mut output strings.Builder, segment &string, mut state LineState) {
	if state.truncated { return }
	remaining := math.max(max_line_len - state.chars, 0)
	mut characters := 0
	mut byte_index := 0
	for ch in segment.runes() {
		if characters == remaining {
			output.write_string(segment[..byte_index])
			output.write_string(line_truncation_marker)
			state.truncated = true
			return
		}
		characters++
		byte_index += ch.length_in_bytes()
	}
	output.write_string(*segment)
	state.chars += characters
}

pub fn write_lines_numbered(mut output strings.Builder, chunks &[]string, start_line u32) {
	mut line_number := start_line
	mut at_line_start := true
	mut state := LineState{}
	for chunk in *chunks {
		mut offset := 0
		for offset < chunk.len {
			if at_line_start {
				output.write_string('${line_number:6}\t')
				at_line_start = false
				state.chars = 0
				state.truncated = false
			}
			if newline := chunk.index_after('\n', offset) {
				head := chunk[offset..newline]
				append_line_segment(mut output, &head, mut state)
				output.write_u8(`\n`)
				if line_number < u32(0xffffffff) { line_number++ }
				at_line_start = true
				state.chars = 0
				state.truncated = false
				offset = newline + 1
			} else {
				rest := chunk[offset..]
				append_line_segment(mut output, &rest, mut state)
				break
			}
		}
	}
}

fn inclusive_lines(text &string) []string {
	mut lines := []string{}
	mut start := 0
	for index, ch in text.bytes() {
		if ch == `\n` {
			lines << text[start..index + 1]
			start = index + 1
		}
	}
	if start < text.len { lines << text[start..] }
	return lines
}

fn line_slice(content &string, start u32, end u32) string {
	lines := inclusive_lines(content)
	start_index := int(math.min(u64(start - 1), u64(lines.len)))
	end_index := math.max(start_index, int(math.min(u64(end), u64(lines.len))))
	return lines[start_index..end_index].join('')
}

fn markdown_block(tag &string, text &string) string {
	// util.markdown.MarkdownCodeBlock chooses a fence longer than any run in
	// the content, keeping file contents from closing their surrounding fence.
	mut longest := 0
	mut ticks := 0
	for ch in text.bytes() {
		if ch == `\x60` {
			ticks++
			longest = math.max(longest, ticks)
		} else {
			ticks = 0
		}
	}
	fence := '`'.repeat(math.max(3, longest + 1))
	return '${fence}${*tag}\n${*text}\n${fence}\n'
}

pub fn read_global_skill_file(canonical_path &string, content string, start_line ?u32, end_line ?u32, requested_path &string, event_stream &Host) !ResultContent {
	line := if value := start_line { ?u32(math.max(value, u32(1))) } else { ?u32(none) }
	event_stream.call(&Request{ op: .update_location, path: canonical_path.clone(), line: line })!
	mut first_line_number := u32(1)
	mut raw_text := ''
	if start_line != none || end_line != none {
		start, end := resolve_line_range(start_line, end_line)
		first_line_number = start
		raw_text = line_slice(&content, start, end)
	} else {
		raw_text = content
	}
	result_text := format_with_line_numbers(&raw_text, first_line_number)
	markdown := markdown_block(requested_path, &result_text)
	event_stream.call(&Request{ op: .update_content, content: ResultContent{ text: markdown } })!
	return ResultContent{ text: result_text }
}
