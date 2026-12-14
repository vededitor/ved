// SPDX-License-Identifier: GPL-3.0-or-later
module editfiletool

fn debug_indent(level int) string { return '    '.repeat(level) }

fn pretty_optional(host &Host, value &Text, level int) !string {
	if !value.present { return 'None' }
	text := debug_string(host, &value.value)!
	return 'Some(\n${debug_indent(level + 1)}${text},\n${debug_indent(level)})'
}

fn pretty_sequence(entries &[]string, level int) string {
	if entries.len == 0 { return '[]' }
	mut lines := []string{}
	for entry in entries { lines << '${debug_indent(level + 1)}${entry},' }
	return '[\n${lines.join('\n')}\n${debug_indent(level)}]'
}

fn pretty_edit(host &Host, edit &Edit, level int) !string {
	old := debug_string(host, &edit.old_text)!
	new := debug_string(host, &edit.new_text)!
	indent := debug_indent(level + 1)
	return 'Edit {\n${indent}old_text: ${old},\n${indent}new_text: ${new},\n${debug_indent(level)}}'
}

fn pretty_partial_edit(host &Host, edit &PartialEdit, level int) !string {
	old := pretty_optional(host, &edit.old_text, level + 1)!
	new := pretty_optional(host, &edit.new_text, level + 1)!
	indent := debug_indent(level + 1)
	return 'PartialEdit {\n${indent}old_text: ${old},\n${indent}new_text: ${new},\n${debug_indent(level)}}'
}

pub fn input_debug_pretty(value &Input, host &Host) !string {
	path := debug_path(host, &value.path)!
	mut edits := []string{}
	for edit in value.edits { edits << pretty_edit(host, &edit, 2)! }
	sequence := pretty_sequence(&edits, 1)
	return 'EditFileToolInput {\n    path: ${path},\n    edits: ${sequence},\n}'
}

pub fn partial_debug_pretty(value &PartialInput, host &Host) !string {
	path := pretty_optional(host, &value.path, 1)!
	if !value.has_edits {
		return 'EditFileToolPartialInput {\n    path: ${path},\n    edits: None,\n}'
	}
	mut edits := []string{}
	for edit in value.edits { edits << pretty_partial_edit(host, &edit, 3)! }
	sequence := pretty_sequence(&edits, 2)
	return 'EditFileToolPartialInput {\n    path: ${path},\n    edits: Some(\n        ${sequence},\n    ),\n}'
}
