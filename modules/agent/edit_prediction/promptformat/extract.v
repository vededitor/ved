// SPDX-License-Identifier: GPL-3.0-or-later
module promptformat

fn rust_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	mut lines := text.split('\n')
	if text.ends_with('\n') { lines.delete_last() }
	for i in 0 .. lines.len {
		if (i < lines.len - 1 || text.ends_with('\n')) && lines[i].ends_with('\r') {
			lines[i] = lines[i][..lines[i].len - 1]
		}
	}
	return lines
}

pub fn line_start_offset(text &string, row int) ?int {
	mut offset := 0
	for _ in 0 .. row {
		offset += text[offset..].index('\n') or { return none }
		offset++
	}
	return offset
}

pub fn extract_cursor_excerpt_from_example(example &Example) ?string {
	if prompt := example.prompt {
		if start := prompt.input.index('# 3. Current File') {
			backticks := prompt.input[start..].index('`') or { return none }
			fence_start := start + backticks
			mut count := 0
			for fence_start + count < prompt.input.len && prompt.input[fence_start + count] == `\x60` {
				count++
			}
			content_start := fence_start + count
			newline := prompt.input[content_start..].index('\n') or { return none }
			text_start := content_start + newline + 1
			closing := '`'.repeat(count)
			text_end := prompt.input[text_start..].index(closing) or { return none }
			content := prompt.input[text_start..text_start + text_end]
			return '`````${example.spec.cursor_path}\n${content}`````'
		}
	}
	input := example.prompt_inputs or { return none }
	cursor := input.cursor_offset_in_excerpt
	return '`````${example.spec.cursor_path}\n' + editable_region_start + input.cursor_excerpt[..cursor] + user_cursor_marker + input.cursor_excerpt[cursor..] + editable_region_end + '\n`````'
}

fn opening_backticks(line &string) int {
	mut count := 0
	for c in line.bytes() {
		if c != `\x60` { break }
		count++
	}
	return count
}

fn all_backticks(text &string) bool {
	for c in text.bytes() { if c != `\x60` { return false } }
	return true
}

pub fn extract_all_codeblocks(text &string) []string {
	mut result := []string{}
	mut opening := 0
	mut content := []string{}
	for line in rust_lines(text) {
		if opening == 0 {
			count := opening_backticks(&line)
			if count >= 3 {
				opening = count
				content.clear()
			}
		} else {
			trimmed := line.trim_space()
			if trimmed.len >= opening && all_backticks(&trimmed) {
				mut block := join_lines(&content)
				if block.len > 0 { block += '\n' }
				result << block
				opening = 0
				content.clear()
			} else {
				content << line.clone()
			}
		}
	}
	return result
}

pub fn extract_last_codeblock(text &string) ?string {
	lines := rust_lines(text)
	mut closing := -1
	mut count := 0
	for i := lines.len - 1; i >= 0; i-- {
		line := lines[i].trim_space()
		if line.len >= 3 && all_backticks(&line) {
			closing = i
			count = line.len
			break
		}
	}
	if closing < 0 { return none }
	opening := '`'.repeat(count)
	for i := closing - 1; i >= 0; i-- {
		line := &lines[i]
		if line.starts_with(opening) {
			rest := line[count..]
			if rest.len == 0 || !rest.starts_with('`') {
				if closing > i + 1 { return join_lines(&lines[i + 1..closing]) + '\n' }
				return ''.to_owned()
			}
		}
	}
	return none
}

fn join_lines(lines &[]string) string {
	mut result := ''
	for i, line in lines {
		if i > 0 { result += '\n' }
		result += *line
	}
	return result
}
