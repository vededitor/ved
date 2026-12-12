// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.utf8
import net.urllib
import os
import strings
import utilpaths

pub fn (d &Document) caret_location_url() !string {
	if !d.has_saved_file() { return error('Open or save a file to copy its link.') }
	mut links := []string{cap: d.selection_count()}
	for selection in d.selections() {
		links << local_file_url(&d.path, d.caret_location(selection.cursor))!
	}
	return links.join('\n')
}

pub fn (d &Document) file_location_url() !string {
	if !d.has_saved_file() { return error('Open or save a file to copy its link.') }
	mut links := []string{cap: d.selection_count()}
	for selection in d.selections() {
		rows := d.rows_for_range(selection.range())
		first := u32(rows.first + 1)
		location := if rows.first == rows.last {
			FileLocation{ line: first }
		} else {
			FileLocation{ line: first, end_line: u32(rows.last + 1) }
		}
		links << local_file_url(&d.path, location)!
	}
	return links.join('\n')
}

pub fn local_file_url(filename &string, location ?FileLocation) !string {
	if !os.is_abs_path(*filename) { return error('A file URL must contain an absolute local path.') }
	if !utf8.validate_str(*filename) { return error('The file URL path must be valid UTF-8.') }
	mut path := strings.new_builder(filename.len)
	defer { drop_owned(path) }
	$if windows {
		if filename.len < 3 || (*filename)[1] != `:` { return error('A file URL must contain an absolute local drive path.') }
		path.write_u8(`/`)
	}
	// Escape punctuation that can terminate a bare file reference in prose.
	hex_digits := '0123456789ABCDEF'
	for native_byte in *filename {
		byte := $if windows { if native_byte == `\\` { `/` } else { native_byte } } $else { native_byte }
		if byte.is_alnum() || byte in [`/`, `:`, `-`, `.`, `_`, `~`] {
			path.write_u8(byte)
		} else {
			path.write_u8(`%`)
			path.write_u8(hex_digits[byte >> 4])
			path.write_u8(hex_digits[byte & 15])
		}
	}
	url_path := path.str()
	defer { drop_owned(url_path) }
	if pos := location {
		if last := pos.end_line { return 'file://${url_path}#L${pos.line}-L${last}' }
		if pos.column > 1 { return 'file://${url_path}#L${pos.line}C${pos.column}' }
		return 'file://${url_path}#L${pos.line}'
	}
	return 'file://${url_path}'
}

pub fn is_file_url_reference(reference &string) bool {
	if reference.len < 6 || (*reference)[4] != `:` || (*reference)[5] != `/` { return false }
	prefix := (*reference)[..4]
	scheme := prefix.to_lower_ascii()
	drop_owned(prefix)
	defer { drop_owned(scheme) }
	return scheme == 'file'
}

fn resolve_local_file_url(reference &string) !OpenTarget {
	target := local_file_url_document(reference)!
	kind := project_entry_type(&target.path)
	if kind == .regular { return target }
	if kind == .directory {
		return OpenTarget{ path: target.path, directory: true, existing_only: true }
	}
	drop_owned(target)
	return error('No existing local file or folder matches the URL.')
}

// Decode a local link without requiring a named document to be saved yet.
pub fn local_file_url_document(reference &string) !OpenTarget {
	if !is_file_url_reference(reference) { return error('Invalid file URL.') }
	url := urllib.parse(*reference) or { return error('Invalid file URL.') }
	defer { drop_owned(url) }
	return OpenTarget{
		path: local_file_url_path(&url)!
		location: file_url_location(&url.fragment)
		existing_only: true
	}
}

fn local_file_url_path(url &urllib.URL) !string {
	host := url.host.to_lower_ascii()
	defer { drop_owned(host) }
	if host != '' && host != 'localhost' { return error('Only local file URLs are supported.') }
	if user := url.user {
		if user.username.len != 0 || user.password_set { return error('File URLs cannot contain credentials.') }
	}
	if !utf8.validate_str(url.path) { return error('The file URL path must be valid UTF-8.') }
	// Ownership frees this parameter-derived local itself.
	path := utilpaths.url_path_to_path(&url.path, utilpaths.local_style())
	if !os.is_abs_path(path) { return error('A file URL must contain an absolute local path.') }
	$if windows {
		if path.len < 3 || path[1] != `:` { return error('A file URL must contain an absolute local drive path.') }
	}
	return document_path(&path)
}

pub fn (d &Document) local_link_address(reference &string) ?string {
	if !is_file_url_reference(reference) { return none }
	url := urllib.parse(*reference) or { return none }
	defer { drop_owned(url) }
	path := local_file_url_path(&url) or { return none }
	defer { drop_owned(path) }
	if path != d.path { return none }
	return fragment_address(&url.fragment)
}

// FileLocation defaults to column 1, so consult the validated fragment
// to distinguish an explicit C1 from a line-only address.
pub fn fragment_address(fragment &string) ?string {
	pos := file_url_location(fragment) or { return none }
	if last := pos.end_line { return '${pos.line}-${last}' }
	if fragment.contains('C') { return '${pos.line}:${pos.column}' }
	return '${pos.line}'
}

fn file_url_location(fragment &string) ?FileLocation {
	if !fragment.starts_with('L') { return none }
	dash := fragment.index_u8(`-`)
	if dash < 0 {
		column := fragment.index_u8(`C`)
		if column >= 0 {
			line := range_line_number(fragment, 1, column) or { return none }
			col := range_line_number(fragment, column + 1, fragment.len) or { return none }
			return FileLocation{ line: line, column: col }
		}
		line := range_line_number(fragment, 1, fragment.len) or { return none }
		return FileLocation{ line: line }
	}
	if dash + 2 >= fragment.len || (*fragment)[dash + 1] != `L` { return none }
	first := range_line_number(fragment, 1, dash) or { return none }
	last := range_line_number(fragment, dash + 2, fragment.len) or { return none }
	if last < first { return none }
	return FileLocation{ line: first, end_line: last }
}
