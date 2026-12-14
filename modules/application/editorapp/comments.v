// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.editor.editorinput
import os
import modules.text.textbuffer as tb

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

pub fn (mut d Document) toggle_block_comment(mut highlights SyntaxHighlights) ! {
	if d.read_only { return error('The document is read-only.') }
	language := source_language(&d.path)
	if language !in [.vlang, .rust] {
		return error('Block comments are unavailable for this file type.')
	}
	range := d.selection_range()
	if comment := highlights.block_comment_at(&d, range) {
		d.remove_block_comment(comment, language)
		return
	}
	content := d.text_range(range.start, range.end)
	defer { drop_owned(content) }
	// Inside the inserted block, delimiters still count even if the original
	// code contained them in string literals or line comments.
	mut state := LineSyntaxState{ comment_depth: 1 }
	block_comment_end(&content, 0, language, mut state)
	if state.comment_depth != 1 {
		return error('The selection contains an unmatched block comment delimiter.')
	}

	opening := '/* '
	closing := ' */'
	start := range.start + opening.len
	end := range.end + opening.len
	selection := if d.cursor < d.anchor {
		SelectionState{ cursor: start, anchor: end }
	} else {
		SelectionState{ cursor: end, anchor: start }
	}
	if range.start == range.end {
		d.apply_separate_edits([tb.TextEdit{
			range: tb.Range[int]{ start: range.start, end: range.end }
			text: '/*  */'.to_owned()
		}], selection)
	} else {
		d.apply_separate_edits([
			tb.TextEdit{
				range: tb.Range[int]{ start: range.start, end: range.start }
				text: opening.clone()
			},
			tb.TextEdit{
				range: tb.Range[int]{ start: range.end, end: range.end }
				text: closing.clone()
			},
		], selection)
	}
}

fn (mut highlights SyntaxHighlights) block_comment_at(document &Document, selection SelectionRange) ?SelectionRange {
	highlights.prepare(document, document.position(selection.end).row + 1)
	// A caret or a partial selection can sit several lines before the closer.
	for highlights.state.comment_depth > 0 && highlights.state.comment_start <= selection.start
		&& highlights.lines.len < document.line_count() {
		highlights.extend_lines(document, highlights.lines.len + 1)
	}

	comment := highlights.first_block_comment_after(selection.start) or { return none }
	if comment.start <= selection.start && comment.end >= selection.end { return comment }
	text := &document.buffer.snapshot_value.visible_text
	if selection.start <= comment.start && comment.end <= selection.end
		&& comment_padding(text, selection.start, comment.start)
		&& comment_padding(text, comment.end, selection.end) {
		return comment
	}
	return none
}

fn comment_padding(text &string, start int, end int) bool {
	for i in start .. end {
		if (*text)[i] !in [` `, `\t`, `\n`, `\r`, `\f`, `\v`] { return false }
	}
	return true
}

fn (mut d Document) remove_block_comment(comment SelectionRange, language SourceLanguage) {
	text := &d.buffer.snapshot_value.visible_text
	mut start := comment.start + 2
	mut end := comment.end - 2
	// Rust doc comments have a third marker byte. Keep extra stars in ordinary
	// comments such as /*** text */.
	if language == .rust && start < end {
		if (*text)[start] == `!` || ((*text)[start] == `*` && (*text)[start + 1] != `*`) {
			start++
		}
	}
	if start < end && (*text)[start] == ` ` { start++ }
	if start < end && (*text)[end - 1] == ` ` { end-- }
	d.apply_edits_preserving_selection([
		tb.TextEdit{ range: tb.Range[int]{ start: comment.start, end: start } },
		tb.TextEdit{ range: tb.Range[int]{ start: end, end: comment.end } },
	])
}

enum JoinCommentMarker {
	none
	ordinary
	outer_doc
	inner_doc
	decorative
}

struct JoinLineComment implements Copy {
	marker     JoinCommentMarker
	start      int
	body_start int
}

fn (highlights &SyntaxHighlights) line_comment_for_join(text &string, row int, line_start int) JoinLineComment {
	if row >= highlights.lines.len || highlights.lines[row].len == 0 {
		return JoinLineComment{}
	}
	span := highlights.lines[row].last()
	start := line_start + span.start
	if span.kind != .comment || syntax_byte(text, start) != `/` || syntax_byte(text, start + 1) != `/` {
		return JoinLineComment{}
	}
	// A block comment can contain a line that starts with //.
	if comment := highlights.first_block_comment_after(start) {
		if comment.start <= start { return JoinLineComment{} }
	}
	if highlights.state.comment_depth > 0 && highlights.state.comment_start <= start {
		return JoinLineComment{}
	}

	marker := match syntax_byte(text, start + 2) {
		`!` { JoinCommentMarker.inner_doc }
		`/` {
			if syntax_byte(text, start + 3) == `/` {
				JoinCommentMarker.decorative
			} else {
				JoinCommentMarker.outer_doc
			}
		}
		else { JoinCommentMarker.ordinary }
	}
	mut body_start := start + if marker == .ordinary { 2 } else { 3 }
	if syntax_byte(text, body_start) == ` ` { body_start++ }
	return JoinLineComment{ marker: marker, start: start, body_start: body_start }
}
