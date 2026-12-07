// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import editorinput
import os
import textbuffer as tb

struct CommentRow implements Copy {
	start        int
	marker_start int
	marker_end   int
}

fn line_comment_marker(path &string) string {
	if source_language(path) in [.vlang, .rust] { return '//'.to_owned() }
	return match os.file_ext(*path).to_lower() {
		'.c', '.h', '.cc', '.cpp', '.cxx', '.hh', '.hpp', '.hxx', '.cs', '.go', '.java',
		'.js', '.jsx', '.mjs', '.cjs', '.ts', '.tsx', '.jsonc', '.kt', '.kts', '.swift', '.zig' {
			'//'.to_owned()
		}
		'.bash', '.fish', '.nix', '.py', '.pyw', '.rb', '.sh', '.toml', '.yaml', '.yml', '.zsh' {
			'#'.to_owned()
		}
		'.hs', '.lua', '.sql' { '--'.to_owned() }
		else { ''.to_owned() }
	}
}

pub fn (mut d Document) toggle_line_comment() ! {
	if d.read_only { return error('The document is read-only.') }
	marker := line_comment_marker(&d.path)
	if marker.len == 0 { return error('Line comments are unavailable for this file type.') }
	rows := d.selected_rows()
	targets := d.comment_rows(rows, &marker)
	if targets.len == 0 { return }

	mut remove := true
	mut indentation := targets[0].marker_start - targets[0].start
	for target in targets {
		remove = remove && target.marker_end > target.marker_start
		indentation = imin(indentation, target.marker_start - target.start)
	}

	prefix := marker + ' '
	mut edits := []tb.TextEdit{cap: targets.len}
	for target in targets {
		if remove {
			edits << tb.TextEdit{ range: tb.Range[int]{ start: target.marker_start, end: target.marker_end } }
		} else {
			at := target.start + indentation
			edits << tb.TextEdit{ range: tb.Range[int]{ start: at, end: at }, text: prefix.clone() }
		}
	}
	d.apply_edits_preserving_selection(edits)
}

fn (d &Document) comment_rows(rows LineRows, marker &string) []CommentRow {
	mut targets := []CommentRow{cap: rows.last + 1 - rows.first}
	text := &d.buffer.snapshot_value.visible_text
	space := ' '
	for row in rows.first .. rows.last + 1 {
		start := d.line_start(row)
		end := d.line_end(row)
		indent := d.line_indentation(row).end
		if rows.first != rows.last && indent == end { continue }
		if row == 0 && *marker == '#' && text.starts_with('#!') { continue }
		mut marker_end := editorinput.line_comment_end(text, indent, marker, &space)
		// Wrap documentation comments and directives with a normal line
		// comment so toggling cannot strip or damage their original marker.
		if *marker == '//' && end - indent >= 3 && marker_end > indent
			&& (*text)[indent + 2] in [`/`, `!`] {
			marker_end = indent
		}
		targets << CommentRow{ start: start, marker_start: indent, marker_end: marker_end }
	}
	return targets
}
