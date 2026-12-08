// SPDX-License-Identifier: GPL-3.0-or-later
module tabularparser

fn rune_byte_len(value rune) int {
	return if value < 0x80 {
		1
	} else if value < 0x800 {
		2
	} else if value < 0x10000 {
		3
	} else {
		4
	}
}

fn nonempty_row(row &[]PositionedCell) bool {
	for cell in *row { if !blank(&cell.content) { return true } }
	return false
}

/// Parse delimited text and track byte positions for each cell
pub fn parse_delimited_text_with_positions(text &string, delimiter rune) ParsedText {
	mut rows := []ParsedRow{}
	mut line_numbers := []LineNumber{}
	mut current_row := []PositionedCell{}
	mut current_field := []rune{}
	mut field_start_offset := 0
	mut current_offset := 0
	mut in_quotes := false
	mut current_line := 1 // 1-based line numbering
	mut row_start_line := 1
	chars := text.runes()
	mut index := 0
	for index < chars.len {
		ch := chars[index]
		index++
		char_byte_len := rune_byte_len(ch)
		if ch == `"` {
			if in_quotes {
				if index < chars.len && chars[index] == `"` {
					// Escaped quote
					index++
					current_field << `"`
					current_offset += 1 // Skip the second quote
				} else {
					// End of quoted field
					in_quotes = false
				}
			} else {
				// Start of quoted field
				in_quotes = true
				if current_field.len == 0 {
					// Include the opening quote in the range
					field_start_offset = current_offset
				}
			}
		} else if ch == delimiter && !in_quotes {
			// Field separator
			field_end_offset := current_offset
			if current_field.len == 0 && !in_quotes { field_start_offset = current_offset }
			current_row << PositionedCell{
				content:      current_field.string()
				start_offset: field_start_offset
				end_offset:   field_end_offset
			}
			current_field = []rune{}
			field_start_offset = current_offset + char_byte_len
		} else if ch == `\n` {
			current_line++
			if !in_quotes {
				// Row separator (only when not inside quotes)
				field_end_offset := current_offset
				if current_field.len == 0 && current_row.len == 0 { field_start_offset = 0 }
				current_row << PositionedCell{
					content:      current_field.string()
					start_offset: field_start_offset
					end_offset:   field_end_offset
				}
				current_field = []rune{}
				// Only add non-empty rows
				if current_row.len != 0 && nonempty_row(&current_row) {
					rows << ParsedRow{ cells: current_row.clone() }
					// Add line number info for this row
					line_numbers << LineNumber{ first: row_start_line, last: current_line - 1 }
				}
				current_row = []PositionedCell{}
				row_start_line = current_line
				field_start_offset = current_offset + char_byte_len
			} else {
				// Newline inside quotes - preserve it
				current_field << ch
			}
		} else if ch == `\r` {
			if index < chars.len && chars[index] == `\n` {
				// Handle Windows line endings (\r\n): account for \r byte, let \n be handled next
				current_offset += char_byte_len
				continue
			} else {
				// Standalone \r
				current_line++
				if !in_quotes {
					// Row separator (only when not inside quotes)
					current_row << PositionedCell{
						content:      current_field.string()
						start_offset: field_start_offset
						end_offset:   current_offset
					}
					current_field = []rune{}
					// Only add non-empty rows
					if current_row.len != 0 && nonempty_row(&current_row) {
						rows << ParsedRow{ cells: current_row.clone() }
						// Add line number info for this row
						line_numbers << LineNumber{ first: row_start_line, last: current_line - 1 }
					}
					current_row = []PositionedCell{}
					row_start_line = current_line
					field_start_offset = current_offset + char_byte_len
				} else {
					// \r inside quotes - preserve it
					current_field << ch
				}
			}
		} else {
			if current_field.len == 0 && !in_quotes { field_start_offset = current_offset }
			current_field << ch
		}
		current_offset += char_byte_len
	}
	// Add the last field and row if not empty
	if current_field.len != 0 || current_row.len != 0 {
		current_row << PositionedCell{
			content:      current_field.string()
			start_offset: field_start_offset
			end_offset:   current_offset
		}
	}
	if current_row.len != 0 && nonempty_row(&current_row) {
		rows << ParsedRow{ cells: current_row.clone() }
		// Add line number info for the last row
		line_numbers << LineNumber{ first: row_start_line, last: current_line }
	}
	return ParsedText{ rows: rows, line_numbers: line_numbers }
}

pub fn from_buffer_with_delimiter(snapshot &BufferSnapshot, delimiter rune) TableLikeContent {
	text := snapshot.text()
	if blank(text) { return TableLikeContent{} }
	parsed := parse_delimited_text_with_positions(text, delimiter)
	if parsed.rows.len == 0 { return TableLikeContent{} }
	raw_headers := parsed.rows[0].clone()
	// Calculating the longest row, as the data might have fewer headers than max row width
	mut max_number_of_cols := 0
	for row in parsed.rows {
		if row.cells.len > max_number_of_cols { max_number_of_cols = row.cells.len }
	}
	// Convert to TableCell objects with buffer positions
	headers := create_table_row(snapshot, max_number_of_cols, raw_headers)
	mut rows := []TableRow{cap: parsed.rows.len - 1}
	mut lines := []LineNumber{cap: parsed.rows.len - 1}
	for index in 1 .. parsed.rows.len {
		rows << create_table_row(snapshot, max_number_of_cols, parsed.rows[index].clone())
		lines << parsed.line_numbers[index]
	}
	return TableLikeContent{ headers: headers, rows: rows, line_numbers: lines, number_of_cols: max_number_of_cols }
}

pub fn create_table_row(snapshot &BufferSnapshot, max_number_of_cols int, row ParsedRow) TableRow {
	assert row.cells.len <= max_number_of_cols
	mut cells := []TableCell{cap: max_number_of_cols}
	for entry in row.cells {
		cells << cell_from_buffer_position(entry.content.clone(), entry.start_offset, entry.end_offset, snapshot)
	}
	for _ in row.cells.len .. max_number_of_cols { cells << virtual_cell() }
	return TableRow{ cells: cells }
}
