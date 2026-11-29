// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

import sync.arc

pub const zeta1_cursor_marker = '<|user_cursor_is_here|>'
pub const zeta1_start_of_file_marker = '<|start_of_file|>'
pub const editable_region_start_marker = '<|editable_region_start|>'
pub const editable_region_end_marker = '<|editable_region_end|>'
pub const zeta1_instruction_header = '### Instruction:\nYou are a code completion assistant and your task is to analyze user edits and then rewrite an excerpt that the user provides, suggesting the appropriate edits within the excerpt, taking into account the cursor location.\n\n### User Edits:\n\n'
pub const zeta1_excerpt_header = '\n\n### User Excerpt:\n\n'
pub const zeta1_response_header = '\n\n### Response:\n'

// Formats a complete zeta1 prompt from input events and the excerpt.
pub fn format_zeta1_prompt(events &string, excerpt &string) string {
	return zeta1_instruction_header + *events + zeta1_excerpt_header + *excerpt + zeta1_response_header
}

// Both byte-offset ranges address the complete cursor_excerpt.
pub fn format_zeta1_from_input(input &Zeta2PromptInput, editable ByteRange, context ByteRange) string {
	events := format_zeta1_events(&input.events)
	excerpt := format_zeta1_excerpt(input, editable, context)
	return format_zeta1_prompt(&events, &excerpt)
}

// Oldest first, retaining only the most recent max_edit_event_count events.
pub fn format_zeta1_events(events &[]arc.Arc[Event]) string {
	mut result := ''
	start := sat_sub(events.len, max_edit_event_count_for_format(.v0114180_editable_region))
	for i in start .. events.len {
		rendered := format_zeta1_event(events[i].get())
		if rendered.len == 0 { continue }
		if result.len > 0 { result += '\n\n' }
		result += rendered
	}
	return result
}

pub fn format_zeta1_event(event &Event) string {
	mut prompt := ''
	if !path_eq(&event.old_path, &event.path) {
		prompt += 'User renamed ${*event.old_path.get()} to ${*event.path.get()}\n\n'
	}
	if event.diff.len > 0 {
		prompt += 'User edited ${*event.path.get()}:\n```diff\n${event.diff}\n```'
	}
	return prompt
}

pub fn format_zeta1_excerpt(input &Zeta2PromptInput, editable ByteRange, context ByteRange) string {
	excerpt := input.cursor_excerpt.get()
	cursor := input.cursor_offset_in_excerpt
	mut prompt := '```${*input.cursor_path.get()}\n'
	if start_row := input.excerpt_start_row {
		if start_row == 0 && context.start == 0 { prompt += '${zeta1_start_of_file_marker}\n' }
	}
	prompt += excerpt[context.start..editable.start]
	prompt += '${editable_region_start_marker}\n'
	prompt += excerpt[editable.start..cursor]
	prompt += zeta1_cursor_marker
	prompt += excerpt[cursor..editable.end]
	prompt += '\n${editable_region_end_marker}'
	prompt += excerpt[editable.end..context.end]
	prompt += '\n```'
	return prompt
}

// Extract editable content and convert the legacy cursor marker. The original
// implementation defaults to the whole response when boundary markers are
// absent, despite the source doc comment saying None in that case.
pub fn clean_zeta1_model_output(output &string) ?string {
	content := output.replace(zeta1_cursor_marker, '')
	mut content_start := 0
	if pos := content.index(editable_region_start_marker) {
		content_start = pos + editable_region_start_marker.len
		if content_start < content.len && content[content_start] == `\n` { content_start++ }
	}
	mut content_end := content.len
	if pos := content.index(editable_region_end_marker) {
		content_end = if pos > 0 && content[pos - 1] == `\n` { pos - 1 } else { pos }
	}
	if content_start > content_end { return '' }
	extracted := &content[content_start..content_end]
	mut result := ''
	if cursor_pos := output.index(zeta1_cursor_marker) {
		before := output[..cursor_pos].replace(zeta1_cursor_marker, '')
		mut before_start := 0
		if pos := before.index(editable_region_start_marker) {
			before_start = pos + editable_region_start_marker.len
			if before_start < before.len && before[before_start] == `\n` { before_start++ }
		}
		offset := min_int(sat_sub(cursor_pos, before_start), extracted.len)
		result = extracted[..offset] + cursor_marker + extracted[offset..]
	} else {
		result = extracted.clone()
	}
	return result
}
