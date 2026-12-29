// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.editor.gotoline
import os
import modules.foundation.utilpaths

// External coordinates are one-based. A column counts Unicode scalars, just
// as it does in the editor's status bar. A range's end line is inclusive.
pub struct FileLocation implements Copy {
pub:
	line   u32
	column u32 = 1
	end_line ?u32
}

struct PathLocation implements Copy {
	path_end int
	location FileLocation
}

pub struct OpenTarget implements Owned {
pub:
	path          string
	directory     bool
	location      ?FileLocation
	existing_only bool
}

pub fn (target &OpenTarget) allows_new_file() bool {
	return !target.existing_only && target.location == none
}

fn (d &Document) caret_location(offset int) FileLocation {
	pos := d.position(offset)
	return FileLocation{ line: u32(pos.row + 1), column: u32(pos.column + 1) }
}

pub fn (d &Document) caret_location_label(path &string) string {
	mut labels := []string{cap: d.selection_count()}
	for selection in d.selections() {
		pos := d.caret_location(selection.cursor)
		labels << '${*path}:${pos.line}:${pos.column}'
	}
	return labels.join('\n')
}

// An explicit range selects whole lines even when both ends are the same.
pub fn (d &Document) selected_line_range_label() string {
	rows := d.selected_rows()
	return '${rows.first + 1}-${rows.last + 1}'
}

pub fn (d &Document) file_location_label(path &string) string {
	mut labels := []string{cap: d.selection_count()}
	for selection in d.selections() {
		rows := d.rows_for_range(selection.range())
		first := rows.first + 1
		labels << if rows.first == rows.last { '${*path}:${first}' } else { '${*path}:${first}-${rows.last + 1}' }
	}
	return labels.join('\n')
}

pub fn parse_line_location(text &string) ?FileLocation {
	if text.contains('L') {
		trimmed := text.trim_space()
		if trimmed.starts_with('#L') {
			fragment := trimmed[1..]
			return file_url_location(&fragment)
		}
		return file_url_location(&trimmed)
	}
	if text.contains('-') {
		// Ownership frees this parameter-derived local itself.
		trimmed := text.trim_space()
		return parse_line_range(&trimmed, 0)
	}
	parsed := gotoline.line_and_char_from_text(text) or { return none }
	if parsed.line == 0 { return none }
	if column := parsed.character {
		if column == 0 { return none }
		return FileLocation{ line: parsed.line, column: column }
	}
	if text.contains(':') { return none }
	return FileLocation{ line: parsed.line }
}

fn missing_literal(path &string) bool {
	return !os.exists(*path) && !os.is_link(*path)
}

pub fn resolve_open_target(path &string) !OpenTarget {
	literal := document_path(path)!
	if path.contains(':') && missing_literal(&literal) {
		if is_file_url_reference(path) {
			drop_owned(literal)
			return resolve_local_file_url(path)
		}
		if located := located_document(path) {
			if project_entry_type(&located.path) == .regular {
				drop_owned(literal)
				return located
			}
			drop_owned(located)
		}
	}
	return OpenTarget{ path: literal, directory: os.is_dir(literal) }
}

pub fn resolve_selected_file(selection &string, source_path &string, project_root &string) !OpenTarget {
	// Ownership frees this parameter-derived local itself.
	reference := selection.trim_space()
	if reference.len == 0 { return error('Select a file path first.') }
	if reference.contains('\n') || reference.contains('\r') {
		return error('Select a file path on one line.')
	}
	if target := selected_file_target(&reference, source_path, project_root) { return target }
	// Let actual filenames containing quotes take precedence over quoted references.
	if unquoted := unquote_file_reference(&reference) {
		result := selected_file_target(&unquoted, source_path, project_root)
		drop_owned(unquoted)
		if target := result { return target }
	}
	return error('No existing file matches the selected path.')
}

// Ruby uses either a backtick or an apostrophe to open the method name.
// The first frame can include the exception message after the closing quote.
pub fn ruby_frame_line_address(suffix &string) ?string {
	marker := ':in '
	end := suffix.index(marker) or { return none }
	line := range_line_number(suffix, 0, end) or { return none }
	open := end + marker.len
	if suffix.len - open < 3 || (*suffix)[open] !in [`'`, `\``] { return none }
	for i in open + 2 .. suffix.len {
		if (*suffix)[i] != `'` { continue }
		if i + 1 == suffix.len || (i + 2 < suffix.len && (*suffix)[i + 1] == `:` && (*suffix)[i + 2] == ` `) {
			return '${line}'
		}
	}
	return none
}

// A Go stack frame ends with a source line and a hexadecimal instruction offset.
pub fn go_frame_line_address(suffix &string) ?string {
	mut end := 0
	for end < suffix.len && (*suffix)[end].is_digit() { end++ }
	mut offset := end
	for offset < suffix.len && (*suffix)[offset] in [` `, `\t`] { offset++ }
	if offset == end || suffix.index_after_('+0x', offset) != offset { return none }
	offset += 3
	if offset == suffix.len { return none }
	for i in offset .. suffix.len {
		if !(*suffix)[i].is_hex_digit() { return none }
	}
	line := range_line_number(suffix, 0, end) or { return none }
	return '${line}'
}

// A Python traceback can omit the function name, for example on syntax errors.
pub fn traceback_line_address(frame &string, path_end int) ?string {
	marker := '", line '
	if path_end <= 0 || frame.index_after_(marker, path_end) != path_end { return none }
	start := path_end + marker.len
	mut end := start
	for end < frame.len && (*frame)[end].is_digit() { end++ }
	if end < frame.len && (frame.index_after_(', in ', end) != end || end + ', in '.len >= frame.len) {
		return none
	}
	line := range_line_number(frame, start, end) or { return none }
	return '${line}'
}

// Maven compiler diagnostics use path:[line,column] followed by a message.
pub fn maven_line_address(suffix &string) ?string {
	if !suffix.starts_with('[') { return none }
	comma := suffix.index_u8(`,`)
	close := suffix.index_u8(`]`)
	if comma <= 1 || close <= comma + 1 { return none }
	if close + 1 < suffix.len && (*suffix)[close + 1] !in [` `, `\t`] { return none }
	line := range_line_number(suffix, 1, comma) or { return none }
	column := range_line_number(suffix, comma + 1, close) or { return none }
	return '${line}:${column}'
}

pub fn parenthesized_line_address(text &string, open int) ?string {
	// Coordinates use ASCII digits. The hook runs only for non-ASCII runes.
	position := utilpaths.paren_position(text, open, utilpaths.UnicodeHooks{
		is_decimal_digit: fn (_ rune) bool { return false }
	})
	if !position.matched { return none }
	// Only a diagnostic separator may follow the closing parenthesis.
	mut end := position.file_end
	for end < text.len && (*text)[end] in [` `, `\t`] { end++ }
	if end < text.len && ((*text)[end] != `:`
		|| (end + 1 < text.len && (*text)[end + 1] !in [` `, `\t`])) { return none }
	line := range_line_number(text, position.row_start, position.row_end) or { return none }
	if position.column_start == position.column_end { return '${line}' }
	column := range_line_number(text, position.column_start, position.column_end) or { return none }
	return '${line}:${column}'
}

// Go to Line also accepts fragments and diagnostic messages after a quoted
// path. The caller checks the resulting path against the active document.
pub fn unquote_line_reference(reference &string) ?string {
	if reference.len < 3 || !is_quote_delimiter((*reference)[0]) { return none }
	quote := (*reference)[0]
	for end in 2 .. reference.len {
		if (*reference)[end] != quote { continue }
		if end == reference.len - 1 { return (*reference)[1..end] }
		if (*reference)[end + 1] in [`:`, `#`, `(`] {
			return (*reference)[1..end] + (*reference)[end + 1..]
		}
	}
	return none
}

pub fn unquote_file_reference(reference &string) ?string {
	if reference.len < 3 { return none }
	quote := (*reference)[0]
	if !is_quote_delimiter(quote) { return none }
	if (*reference)[reference.len - 1] == quote { return (*reference)[1..reference.len - 1] }
	position := parse_path_location(reference) or { return none }
	end := position.path_end - 1
	if end < 2 || (*reference)[end] != quote { return none }
	path := (*reference)[1..end]
	suffix := (*reference)[position.path_end..]
	defer {
		unsafe {
			path.free()
			suffix.free()
		}
	}
	return path + suffix
}

pub fn (d &Document) file_at_caret(project_root &string) !OpenTarget {
	return d.file_at_offset(d.cursor, project_root)
}

fn (d &Document) file_at_offset(offset int, project_root &string) !OpenTarget {
	row := d.position(offset).row
	line := d.line(row)
	defer { drop_owned(line) }
	column := offset - d.line_start(row)
	mut quotes := []QuotedRange{}
	defer { drop_owned(quotes) }
	scan_plain_quotes(&line, 0, mut quotes)
	for quote in quotes {
		if quote.start > column { break }
		if column <= quote.end {
			if target := d.file_reference(&line, quote.content, project_root) { return target }
			break
		}
	}
	if range := bare_file_reference(&line, column) {
		if target := d.file_reference(&line, range, project_root) { return target }
		// Diagnostic locations and filenames in prose often end in a colon or period.
		mut end := range.end
		for end > range.start && line[end - 1] in [`:`, `.`] { end-- }
		if end < range.end {
			if target := d.file_reference(&line, SelectionRange{ start: range.start, end: end }, project_root) { return target }
		}
	}
	return error('No existing file path at the caret.')
}

// Resolve against the source document before any target can change the active tab.
pub fn (d &Document) file_references(project_root &string, at_caret bool) ![]OpenTarget {
	mut targets := []OpenTarget{cap: d.selection_count()}
	for index, selection in d.selections() {
		if at_caret {
			target := d.file_at_offset(selection.cursor, project_root) or {
				if !d.has_other_selections() { return err }
				return error('Caret ${index + 1}: ${err.msg()}')
			}
			targets << target
		} else {
			range := selection.range()
			text := d.text_range(range.start, range.end)
			defer { drop_owned(text) }
			target := resolve_selected_file(&text, &d.path, project_root) or {
				if !d.has_other_selections() { return err }
				return error('Selection ${index + 1}: ${err.msg()}')
			}
			targets << target
		}
	}
	return targets
}

fn (d &Document) file_reference(line &string, range SelectionRange, project_root &string) ?OpenTarget {
	if range.start == range.end { return none }
	reference := (*line)[range.start..range.end]
	target := selected_file_target(&reference, &d.path, project_root)
	drop_owned(reference)
	return target
}

fn bare_file_reference(line &string, column int) ?SelectionRange {
	mut first := column
	if first == line.len || file_reference_separator((*line)[first]) {
		if first == 0 || file_reference_separator((*line)[first - 1]) { return none }
		first--
	}
	mut end := first + 1
	for first > 0 && !file_reference_separator((*line)[first - 1]) { first-- }
	for end < line.len && !file_reference_separator((*line)[end]) { end++ }
	return SelectionRange{ start: first, end: end }
}

fn file_reference_separator(byte u8) bool {
	return byte in [` `, `\t`, `\n`, `\r`, `\v`, `\f`, `(`, `)`, `[`, `]`, `{`, `}`, `<`, `>`, `,`, `;`, `=`]
		|| is_quote_delimiter(byte)
}

fn selected_file_target(reference &string, source_path &string, project_root &string) ?OpenTarget {
	if is_file_url_reference(reference) || os.is_abs_path(*reference) || (source_path.len == 0 && project_root.len == 0) {
		return resolve_existing_file(reference)
	}
	if source_path.len > 0 {
		parent := os.dir(*source_path)
		path := os.join_path(parent, *reference)
		drop_owned(parent)
		result := resolve_existing_file(&path)
		drop_owned(path)
		if target := result { return target }
	}
	if project_root.len > 0 {
		path := os.join_path(*project_root, *reference)
		defer { drop_owned(path) }
		return resolve_existing_file(&path)
	}
	return none
}

pub fn resolve_existing_target(path &string) ?OpenTarget {
	target := resolve_open_target(path) or { return none }
	expected := if target.directory { os.FileType.directory } else { os.FileType.regular }
	if project_entry_type(&target.path) != expected {
		drop_owned(target)
		return none
	}
	return target
}

pub fn resolve_existing_file(path &string) ?OpenTarget {
	target := resolve_existing_target(path) or { return none }
	if target.directory {
		drop_owned(target)
		return none
	}
	return target
}

// Parse a location even when the document only exists in an open tab.
pub fn located_document(path &string) ?OpenTarget {
	position := parse_path_location(path) or { return none }
	base := (*path)[..position.path_end]
	resolved := document_path(&base) or { return none }
	return OpenTarget{ path: resolved, location: position.location }
}

fn parse_path_location(path &string) ?PathLocation {
	colon := path.last_index_u8(`:`)
	if colon <= 0 { return none }
	if range := parse_line_range(path, colon + 1) {
		return PathLocation{ path_end: colon, location: range }
	}
	style := if os.path_separator == '\\' { utilpaths.PathStyle.windows } else { utilpaths.PathStyle.unix }
	parsed := utilpaths.parse_position(path, style, utilpaths.UnicodeHooks{})
	path_end := parsed.path.raw.len
	valid := parsed.row != none && path_end > 0 && path_end < path.len
		&& (*path)[path_end] == `:` && path.starts_with(parsed.path.raw)
	drop_owned(parsed)
	if !valid { return none }
	suffix := (*path)[path_end + 1..]
	// The translated parser accepts several diagnostic formats. Restrict this
	// entry point to numeric colon suffixes so similar filenames remain literal.
	for byte in suffix {
		if byte != `:` && (byte < `0` || byte > `9`) { return none }
	}
	location := parse_line_location(&suffix) or { return none }
	return PathLocation{ path_end: path_end, location: location }
}

fn parse_line_range(text &string, start int) ?FileLocation {
	dash := text.last_index_u8(`-`)
	if dash <= start || dash + 1 >= text.len { return none }
	first := range_line_number(text, start, dash) or { return none }
	last := range_line_number(text, dash + 1, text.len) or { return none }
	if last < first { return none }
	return FileLocation{ line: first, end_line: last }
}

fn range_line_number(path &string, start int, end int) ?u32 {
	mut number := u64(0)
	for index in start .. end {
		digit := (*path)[index]
		if digit < `0` || digit > `9` { return none }
		number = number * 10 + u64(digit - `0`)
		if number > u64(4294967295) { return none }
	}
	if number == 0 { return none }
	return u32(number)
}
