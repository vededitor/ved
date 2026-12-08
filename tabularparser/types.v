// SPDX-License-Identifier: GPL-3.0-or-later
module tabularparser

import encoding.utf8
import sync.arc

pub const reparse_debounce_ns = u64(200000000)

// BufferSnapshot owns its immutable UTF-8 storage through a real shared owner.
pub struct BufferText {
pub:
	text string
}

pub struct BufferSnapshot {
	storage arc.Arc[BufferText]
}

pub fn new_snapshot(text string) !BufferSnapshot {
	if !utf8.validate_str(text) { return error('buffer text is not valid UTF-8') }
	return BufferSnapshot{ storage: arc.new(BufferText{ text: text }) }
}

pub fn (snapshot &BufferSnapshot) clone() BufferSnapshot {
	return BufferSnapshot{ storage: snapshot.storage.clone() }
}

pub fn (snapshot &'a BufferSnapshot) text['a]() &'a string { return &snapshot.storage.get().text }

pub enum CellKind {
	generated
	virtual
	buffer
}

pub struct TableCell {
pub:
	kind         CellKind
	content      string
	start_offset int
	end_offset   int
	source       ?arc.Arc[BufferText]
}

pub fn generated_cell(value string) TableCell {
	return TableCell{ kind: .generated, content: value }
}

pub fn virtual_cell() TableCell { return TableCell{ kind: .virtual } }

pub fn cell_from_buffer_position(content string, start int, end int, snapshot &BufferSnapshot) TableCell {
	assert start >= 0 && end >= start && end <= snapshot.text().len
	return TableCell{
		kind:         .buffer
		content:      content
		start_offset: start
		end_offset:   end
		source:       snapshot.storage.clone()
	}
}

pub fn (cell &TableCell) source_text() ?string {
	// Borrow the guarded Arc directly. Unwrapping an Option<Arc> into a local
	// can introduce an extra owner without cleanup in the current V compiler.
	if cell.source != none {
		return cell.source.get().text[cell.start_offset..cell.end_offset].clone()
	}
	return none
}

pub struct TableRow {
pub:
	cells []TableCell
}

pub struct LineNumber {
pub:
	first int
	last  int
}

pub fn (line LineNumber) is_range() bool { return line.first != line.last }

pub struct TableLikeContent {
pub:
	headers        TableRow
	rows           []TableRow
	line_numbers   []LineNumber
	number_of_cols int
}

pub struct PositionedCell implements IClone {
pub:
	content      string
	start_offset int
	end_offset   int
}

pub struct ParsedRow implements IClone {
pub:
	cells []PositionedCell
}

pub struct ParsedText {
pub:
	rows         []ParsedRow
	line_numbers []LineNumber
}

pub enum TabularFormat {
	csv
	tsv
	psv
	ssv
	json_lines
}

pub fn format_from_extension(extension &string) ?TabularFormat {
	return match extension.to_lower() {
		'csv' { TabularFormat.csv }
		'tsv' { TabularFormat.tsv }
		'psv' { TabularFormat.psv }
		'ssv' { TabularFormat.ssv }
		'jsonl', 'ndjson' { TabularFormat.json_lines }
		else { none }
	}
}

pub fn (format TabularFormat) parse(snapshot &BufferSnapshot) !TableLikeContent {
	if format == .json_lines { return from_json_lines(snapshot) }
	delimiter := match format {
		.csv { `,` }
		.tsv { `\t` }
		.psv { `|` }
		.ssv { `;` }
		.json_lines { `,` }
	}
	return from_buffer_with_delimiter(snapshot, delimiter)
}
