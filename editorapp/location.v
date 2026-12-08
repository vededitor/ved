// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import gotoline
import os
import utilpaths

// External coordinates are one-based. A column counts Unicode scalars, just
// as it does in the editor's status bar.
pub struct FileLocation implements Copy {
pub:
	line   u32
	column u32 = 1
}

pub struct OpenTarget implements Owned {
pub:
	path      string
	directory bool
	location  ?FileLocation
}

pub fn (d &Document) file_location_label(path &string) string {
	rows := d.selected_rows()
	first := rows.first + 1
	if rows.first == rows.last { return '${*path}:${first}' }
	return '${*path}:${first}-${rows.last + 1}'
}

pub fn parse_line_location(text &string) ?FileLocation {
	parsed := gotoline.line_and_char_from_text(text) or { return none }
	if parsed.line == 0 { return none }
	if column := parsed.character {
		if column == 0 { return none }
		return FileLocation{ line: parsed.line, column: column }
	}
	if text.contains(':') { return none }
	return FileLocation{ line: parsed.line }
}

pub fn resolve_open_target(path &string) !OpenTarget {
	literal := document_path(path)!
	if path.contains(':') && !os.exists(literal) && !os.is_link(literal) {
		if located := located_file(path) { return located }
	}
	return OpenTarget{ path: literal, directory: os.is_dir(literal) }
}

fn located_file(path &string) ?OpenTarget {
	style := if os.path_separator == '\\' { utilpaths.PathStyle.windows } else { utilpaths.PathStyle.unix }
	parsed := utilpaths.parse_position(path, style, utilpaths.UnicodeHooks{})
	base := &parsed.path.raw
	if parsed.row == none || base.len == 0 || base.len >= path.len || !path.starts_with(*base)
		|| (*path)[base.len] != `:` {
		return none
	}
	suffix := (*path)[base.len + 1..]
	// The translated parser accepts several diagnostic formats. Restrict this
	// entry point to numeric colon suffixes so similar filenames remain literal.
	for byte in suffix {
		if byte != `:` && (byte < `0` || byte > `9`) { return none }
	}
	location := parse_line_location(&suffix) or { return none }
	resolved := document_path(base) or { return none }
	if project_entry_type(&resolved) != .regular { return none }
	return OpenTarget{ path: resolved, location: location }
}
