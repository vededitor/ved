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

pub fn resolve_selected_file(selection &string, source_path &string, project_root &string) !OpenTarget {
	reference := selection.trim_space()
	defer { drop_owned(reference) }
	if reference.len == 0 { return error('Select a file path first.') }
	if reference.contains('\n') || reference.contains('\r') {
		return error('Select a file path on one line.')
	}
	if target := selected_file_target(&reference, source_path, project_root) { return target }
	// Let actual filenames containing quotes take precedence over quoted references.
	quote := reference[0]
	if reference.len > 2 && is_quote_delimiter(quote) && reference[reference.len - 1] == quote {
		unquoted := reference[1..reference.len - 1]
		result := selected_file_target(&unquoted, source_path, project_root)
		drop_owned(unquoted)
		if target := result { return target }
	}
	return error('No existing file matches the selected path.')
}

fn selected_file_target(reference &string, source_path &string, project_root &string) ?OpenTarget {
	if os.is_abs_path(*reference) || (source_path.len == 0 && project_root.len == 0) {
		return existing_file_target(reference)
	}
	if source_path.len > 0 {
		parent := os.dir(*source_path)
		path := os.join_path(parent, *reference)
		drop_owned(parent)
		result := existing_file_target(&path)
		drop_owned(path)
		if target := result { return target }
	}
	if project_root.len > 0 {
		path := os.join_path(*project_root, *reference)
		defer { drop_owned(path) }
		return existing_file_target(&path)
	}
	return none
}

fn existing_file_target(path &string) ?OpenTarget {
	target := resolve_open_target(path) or { return none }
	if project_entry_type(&target.path) != .regular {
		drop_owned(target)
		return none
	}
	return target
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
