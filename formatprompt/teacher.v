// SPDX-License-Identifier: GPL-3.0-or-later
module formatprompt

import strings

pub fn teacher_format_prompt(example &Example, editable ByteRange, context ByteRange, include_diagnostics bool, host &Host) !string {
	history := teacher_format_edit_history(&example.spec.edit_history)
	related := teacher_format_context(example, host)!
	excerpt := teacher_format_cursor_excerpt(example, editable, context)!
	diagnostics := if include_diagnostics {
		'# 4. Diagnostics\n\n${teacher_format_diagnostics(example, host)!}'
	} else {
		''
	}
	template_name := 'teacher.md'
	template := host.get_prompt(&template_name)!
	return template.replace('{{context}}', related).replace('{{edit_history}}', history)
		.replace('{{diagnostics}}', diagnostics).replace('{{cursor_excerpt}}', excerpt)
}

pub fn teacher_parse(example &Example, response &string, host &Host) !ParseOutput {
	// Check both a final fenced NO_EDITS token and the plain trailing token.
	if block := extract_last_codeblock(response) {
		if rust_trim_space(&block) == no_edits { return ParseOutput{} }
	}
	if response.trim_right(' \n`').ends_with(no_edits) { return ParseOutput{} }
	// Extract the updated editable region and remove its cursor markers.
	new_region := extract_editable_region(response)!
	cursor_offset := new_region.index(user_cursor_marker)
	mut updated := new_region.replace(user_cursor_marker, '')
	if !example.has_prompt { return error('example prompt missing') }
	old_region := extract_editable_region(&example.prompt.input)!
	previous := old_region.replace(user_cursor_marker, '')
	if !example.has_prompt_inputs { return error('example is missing prompt inputs') }
	// Preserve a leading blank line when the model omits it.
	if previous.starts_with('\n') && !updated.starts_with('\n') { updated = '\n' + updated }
	input := &example.prompt_inputs
	excerpt := &input.cursor_excerpt
	offset := closest_match(excerpt, &previous, input.cursor_offset_in_excerpt) or {
		return error('editable region not found in prompt content')
	}
	start_row := (*excerpt)[..offset].count('\n')
	line_count := rust_lines(&previous).len
	diff := host.unified_diff(&previous, &updated, u32(start_row), u32(start_row), u32(line_count))!
	patch := '--- a/${example.spec.cursor_path}\n+++ b/${example.spec.cursor_path}\n${diff}'
	if cursor := cursor_offset {
		actual := host.actual_cursor(&example.spec.cursor_path, cursor, &updated, excerpt, offset, start_row)!
		return ParseOutput{ patch: patch, has_cursor: true, cursor: actual }
	}
	return ParseOutput{ patch: patch }
}

fn closest_match(text &string, needle &string, cursor int) ?int {
	mut best := -1
	mut distance := i64(0x7fffffffffffffff)
	mut start := 0
	for start <= text.len {
		tail := (*text)[start..]
		found := tail.index(*needle) or { break }
		at := start + found
		delta := i64(at) - i64(cursor)
		absolute := if delta < 0 { -delta } else { delta }
		if absolute < distance {
			best = at
			distance = absolute
		}
		if needle.len > 0 {
			start = at + needle.len
		} else {
			if at == text.len { break }
			start = at + 1
			// Rust empty-pattern matches occur only at UTF-8 boundaries.
			for start < text.len && ((*text)[start] & 0xc0) == 0x80 { start++ }
		}
	}
	if best < 0 { return none }
	return best
}

pub fn teacher_format_edit_history(history &string) string {
	// Truncate edit history to the last 128 lines.
	lines := rust_lines(history)
	if lines.len == 0 { return '(No edit history)' }
	if lines.len > max_history_lines {
		return lines[lines.len - max_history_lines..].join('\n') + '\n[...truncated...]'
	}
	return lines.join('\n')
}

pub fn teacher_format_context(example &Example, host &Host) !string {
	if !example.has_prompt_inputs || !example.prompt_inputs.has_related_files || example.prompt_inputs.related_files.len == 0 {
		return '(No context)'
	}
	prefix := '`````'
	suffix := '`````\n\n'
	return host.format_related_files(&example.prompt_inputs.related_files, &prefix, &suffix, 1024)
}

pub fn teacher_format_cursor_excerpt(example &Example, editable ByteRange, context ByteRange) !string {
	if !example.has_prompt_inputs { return error('example is missing prompt inputs') }
	input := &example.prompt_inputs
	cursor := input.cursor_offset_in_excerpt
	if context.start < 0 || context.start > editable.start || editable.start > cursor || cursor > editable.end || editable.end > context.end || context.end > input.cursor_excerpt.len {
		return error('invalid cursor/context/editable ranges')
	}
	mut result := strings.new_builder(context.end - context.start + 128)
	result.write_string('`````${example.spec.cursor_path}\n')
	result.write_string(input.cursor_excerpt[context.start..editable.start])
	result.write_string(editable_region_start)
	result.write_string(input.cursor_excerpt[editable.start..cursor])
	result.write_string(user_cursor_marker)
	result.write_string(input.cursor_excerpt[cursor..editable.end])
	result.write_string(editable_region_end)
	result.write_string(input.cursor_excerpt[editable.end..context.end])
	result.write_string('\n`````')
	return result.str()
}

pub fn extract_editable_region(text &string) !string {
	start := if index := text.last_index(editable_region_start) {
		index + editable_region_start.len
	} else {
		0
	}
	end := text.last_index(editable_region_end) or { text.len }
	if start >= end { return error('Invalid editable region markers') }
	region := (*text)[start..end]
	return region.trim_string_right('\n')
}

pub fn teacher_format_diagnostics(example &Example, host &Host) !string {
	if !example.has_prompt_inputs { return 'No Diagnostics' }
	input := &example.prompt_inputs
	mut row := ?u32(none)
	if start := input.excerpt_start_row {
		if input.cursor_offset_in_excerpt < 0 || input.cursor_offset_in_excerpt > input.cursor_excerpt.len {
			return error('cursor offset out of range')
		}
		row = start + u32(input.cursor_excerpt[..input.cursor_offset_in_excerpt].count('\n'))
	}
	diagnostics := host.format_diagnostics(&input.active_buffer_diagnostics, row, 2000)!
	trimmed := diagnostics.trim_string_left('<filename>diagnostics\n')
	if trimmed == '' { return 'No Diagnostics' }
	return trimmed.clone()
}
