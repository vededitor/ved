// SPDX-License-Identifier: GPL-3.0-or-later
module formatprompt

import strings
import encoding.utf8

fn rust_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	mut values := text.split('\n')
	terminated := text.ends_with('\n')
	if terminated { values.delete_last() }
	mut output := []string{cap: values.len}
	for index, line in values {
		// Rust lines removes a CR only as part of a CRLF terminator. A
		// final unpaired CR remains part of the final line's content.
		if terminated || index < values.len - 1 {
			output << line.trim_string_right('\r')
		} else {
			output << line.clone()
		}
	}
	return output
}

// Rust str.trim uses Unicode White_Space, rather than V's ASCII trim_space.
fn rust_trim_space(text &string) string {
	chars := text.runes()
	mut start := 0
	mut end := text.len
	for ch in chars {
		if !utf8.is_space(ch) { break }
		start += ch.str().len
	}
	for index := chars.len - 1; index >= 0 && end > start; index-- {
		if !utf8.is_space(chars[index]) { break }
		end -= chars[index].str().len
	}
	return (*text)[start..end]
}

fn backticks(text &string) int {
	mut count := 0
	for count < text.len && (*text)[count] == u8(96) { count++ }
	return count
}

pub fn line_start_offset(text &string, row int) ?int {
	mut offset := 0
	for _ in 0 .. row {
		tail := (*text)[offset..]
		offset += (tail.index('\n') or { return none }) + 1
	}
	return offset
}

// Extract the cursor excerpt from a saved prompt first, otherwise reconstruct
// it from prompt inputs.
pub fn extract_cursor_excerpt_from_example(example &Example) ?string {
	if example.has_prompt {
		// Find the Current File section and its first fence.
		if start := example.prompt.input.index('# 3. Current File') {
			return saved_prompt_cursor_excerpt(example, start)
		}
	}
	// Fallback: show the input around the cursor with editable-region markers.
	if !example.has_prompt_inputs { return none }
	input := &example.prompt_inputs
	cursor := input.cursor_offset_in_excerpt
	if cursor < 0 || cursor > input.cursor_excerpt.len { return none }
	mut result := strings.new_builder(input.cursor_excerpt.len + 128)
	result.write_string('`````${example.spec.cursor_path}\n')
	result.write_string(editable_region_start)
	result.write_string(input.cursor_excerpt[..cursor])
	result.write_string(user_cursor_marker)
	result.write_string(input.cursor_excerpt[cursor..])
	result.write_string(editable_region_end)
	result.write_string('\n`````')
	return result.str()
}

// Keep the temporary string owners in one lexical scope. The current V
// ownership backend otherwise emits duplicate cleanup for this nested return.
fn saved_prompt_cursor_excerpt(example &Example, start int) ?string {
	tail := example.prompt.input[start..]
	fence := start + (tail.index('`') or { return none })
	fenced := example.prompt.input[fence..]
	count := backticks(&fenced)
	content := fence + count
	// Skip the path line, then find the matching closing backticks.
	after_fence := example.prompt.input[content..]
	text_start := content + (after_fence.index('\n') or { return none }) + 1
	closing := '`'.repeat(count)
	body := example.prompt.input[text_start..]
	text_end := body.index(closing) or { return none }
	return '`````${example.spec.cursor_path}\n${body[..text_end]}`````'
}

// Extract top-level fences in order. Openers have at least three backticks;
// a closer has at least the opener's count, allowing shorter nested fences.
pub fn extract_all_codeblocks(text &string) []string {
	mut blocks := []string{}
	mut opening := 0
	mut lines := []string{}
	for line in rust_lines(text) {
		if opening == 0 {
			count := backticks(&line)
			if count >= 3 {
				opening = count
				lines = []string{}
			}
		} else {
			trimmed := rust_trim_space(&line)
			if trimmed.len >= opening && backticks(&trimmed) == trimmed.len {
				mut content := lines.join('\n')
				if content != '' { content += '\n' }
				blocks << content
				opening = 0
				lines = []string{}
			} else {
				lines << line.clone()
			}
		}
	}
	return blocks
}

pub fn extract_last_codeblock(text &string) ?string {
	lines := rust_lines(text)
	mut closing := -1
	mut count := 0
	// Search backwards for the final all-backtick closing fence (3+).
	for index := lines.len - 1; index >= 0; index-- {
		line := rust_trim_space(&lines[index])
		if line.len >= 3 && backticks(&line) == line.len {
			closing = index
			count = line.len
			break
		}
	}
	if closing < 0 { return none }
	// The opener starts with exactly this count; metadata may follow it.
	pattern := '`'.repeat(count)
	for index := closing - 1; index >= 0; index-- {
		if lines[index].starts_with(pattern) {
			rest := lines[index][count..]
			if rest == '' || !rest.starts_with('`') {
				// Extract only the intervening lines and preserve their trailing
				// newline. Empty blocks remain genuinely empty strings.
				if closing > index + 1 {
					return lines[index + 1..closing].join('\n') + '\n'
				}
				return ''
			}
		}
	}
	return none
}
