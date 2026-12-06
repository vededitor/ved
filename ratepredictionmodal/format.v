module ratepredictionmodal

pub fn floor_char_boundary(text &string, offset int) int {
	mut index := if offset < 0 {
		0
	} else if offset > text.len {
		text.len
	} else {
		offset
	}
	for index > 0 && index < text.len && ((*text)[index] & 0xc0) == 0x80 { index-- }
	return index
}

pub fn ceil_char_boundary(text &string, offset int) int {
	if offset >= text.len { return text.len }
	mut index := floor_char_boundary(text, offset)
	if index < offset {
		index++
		for index < text.len && ((*text)[index] & 0xc0) == 0x80 { index++ }
	}
	return index
}

pub fn offset_for_position_in_excerpt(excerpt &RelatedExcerpt, position Point) ?int {
	if position.row < excerpt.row_range.start { return none }
	relative_row := position.row - excerpt.row_range.start
	mut row_start := 0
	for row in 0 .. relative_row + 1 {
		if row == relative_row {
			mut row_end := row_start
			for row_end < excerpt.text.len && excerpt.text[row_end] != `\n` { row_end++ }
			column := if position.column < 0 {
				0
			} else if position.column > row_end - row_start {
				row_end - row_start
			} else {
				position.column
			}
			mut offset := row_start + column
			for offset > row_start && offset < row_end && (excerpt.text[offset] & 0xc0) == 0x80 {
				offset--
			}
			return offset
		}
		for row_start < excerpt.text.len && excerpt.text[row_start] != `\n` { row_start++ }
		if row_start >= excerpt.text.len { return none }
		row_start++
	}
	return none
}

pub fn write_events(mut output TextBuffer, events &[]string) {
	output.text += '## Events\n\n'
	for event in events { output.text += '```diff\n${event}```\n\n' }
}

pub fn write_related_files(mut output TextBuffer, files &[]RelatedFile) {
	output.text += '## Related files\n\n'
	for file in files {
		output.text += '### ${file.path}\n\n'
		for excerpt in file.excerpts { output.text += '```${file.path}\n${excerpt.text}\n```\n' }
	}
}

pub fn write_cursor_excerpt(mut output TextBuffer, cursor_path &string, text &string, offset int) {
	output.text += '## Cursor Excerpt\n\n'
	position := floor_char_boundary(text, offset)
	output.text += '```${*cursor_path}\n${(*text)[..position]}<CURSOR>${(*text)[position..]}\n```\n\n'
}

pub fn write_zeta3_cursor_excerpt(mut output TextBuffer, inputs &Inputs) {
	for file in inputs.related_files {
		if file.path != inputs.cursor_path { continue }
		for excerpt in file.excerpts {
			if excerpt.context_source != .current_file { continue }
			if offset := offset_for_position_in_excerpt(&excerpt, inputs.cursor_position) {
				write_cursor_excerpt(mut output, &inputs.cursor_path, &excerpt.text, offset)
				return
			}
		}
	}
	output.text += '## Cursor Excerpt\n\nNo current-file excerpt found for `${inputs.cursor_path}` at row ${inputs.cursor_position.row}, column ${inputs.cursor_position.column}.\n'
}

pub fn write_formatted_inputs(mut output TextBuffer, inputs &Inputs) {
	write_events(mut output, &inputs.events)
	write_related_files(mut output, &inputs.related_files)
	match inputs.version {
		.v2 {
			write_cursor_excerpt(mut output, &inputs.cursor_path, &inputs.cursor_excerpt, inputs.cursor_offset)
		}
		.v3 { write_zeta3_cursor_excerpt(mut output, inputs) }
	}
}

pub fn point_at(text &string, offset int) Point {
	end := floor_char_boundary(text, offset)
	mut row := 0
	mut start := 0
	for i in 0 .. end {
		if (*text)[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return Point{ row: row, column: end - start }
}

fn point_min(a Point, b Point) Point {
	return if a.row < b.row || (a.row == b.row && a.column < b.column) { a } else { b }
}

fn clamp_range(text &string, range Range) Range {
	return Range{ start: floor_char_boundary(text, range.start), end: ceil_char_boundary(text, range.end) }
}

pub struct Completion implements IClone {
pub:
	replace_range Range
	new_text      string
	label         string
	source        string = 'Custom'
}

pub struct CompletionResponse {
pub:
	completions   []Completion
	dynamic_width bool = true
	is_incomplete bool
}

pub struct FeedbackCompletionProvider {}

pub fn (provider FeedbackCompletionProvider) completions(buffer &string, position int) []CompletionResponse {
	end := floor_char_boundary(buffer, position)
	mut start := end
	for start > 0 {
		ch := (*buffer)[start - 1]
		if ch.is_alnum() || ch == `_` || ch == `@` { start-- } else { break }
	}
	query := (*buffer)[start..end]
	mut completions := []Completion{}
	if query.starts_with('@') {
		lower := query.to_lower()
		for mode in failure_modes {
			if mode.key.starts_with(lower) {
				completions << Completion{ replace_range: Range{ start: start, end: end }, new_text: '${mode.key} ${mode.description}', label: '${mode.key}: ${mode.description}' }
			}
		}
	}
	return [CompletionResponse{ completions: completions }]
}

pub fn (provider FeedbackCompletionProvider) is_completion_trigger(text &string) bool {
	if text.len == 0 { return false }
	ch := (*text)[text.len - 1]
	return ch.is_alnum() || ch == `_` || ch == `@`
}
