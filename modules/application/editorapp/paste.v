// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import strings
import modules.text.textbuffer as tb

struct ClipboardIndentation implements Copy {
	end     int
	columns int
}

pub fn (mut d Document) paste_with_matching_indentation(text &string) ! {
	if text.len == 0 { return }
	if d.read_only { return error('The document is read-only.') }
	validate_document_text(text)!
	range := d.selection_range()
	d.validate_edit_range(range.start, range.end)!

	mut normalized := tb.normalize_text(text)
	if d.has_other_selections() {
		defer { drop_owned(normalized) }
		ranges := d.selections().map(it.range())
		d.break_undo_group()
		if normalized.contains('\n') {
			mut texts := []string{cap: ranges.len}
			defer { drop_owned(texts) }
			for target in ranges {
				texts << d.reindent_clipboard(&normalized, target.start)
			}
			d.replace_selections_each(&ranges, &texts)!
		} else {
			d.replace_selections(&ranges, normalized.clone())!
		}
		d.break_undo_group()
		return
	}
	if normalized.contains('\n') {
		normalized = d.reindent_clipboard(&normalized, range.start)
	}
	d.break_undo_group()
	d.replace_normalized_range(range.start, range.end, normalized)
	d.break_undo_group()
}

fn (d &Document) reindent_clipboard(text &string, offset int) string {
	lines := text.split('\n')
	defer { drop_owned(lines) }
	mut indents := []ClipboardIndentation{cap: lines.len}
	defer { drop_owned(indents) }
	width := d.indent_width()
	mut common_columns := -1
	for line in lines {
		end := indentation_at(&line, 0, line.len, width).end
		columns := indentation_columns(&line, 0, end, width)
		indents << ClipboardIndentation{ end: end, columns: columns }
		if end < line.len && (common_columns < 0 || columns < common_columns) {
			common_columns = columns
		}
	}
	if common_columns < 0 { return text.clone() }

	row := d.position(offset).row
	line_start := d.line_start(row)
	target := d.line_indentation(row)
	prefix := d.text_range(line_start, target.end)
	defer { drop_owned(prefix) }
	base_columns := indentation_columns(&prefix, 0, prefix.len, width)
	use_tabs := target.tabs || (prefix.len == 0 && d.prefers_tabs())

	mut adjusted := strings.new_builder(text.len)
	defer { drop_owned(adjusted) }
	for i, line in lines {
		indent := indents[i]
		if i > 0 { adjusted.write_u8(`\n`) }
		if indent.end == line.len { continue }
		if i > 0 || offset <= target.end {
			// The first line already has the destination bytes before the caret.
			prefix_start := if i == 0 { offset - line_start } else { 0 }
			adjusted.write_string(prefix[prefix_start..])
			relative_columns := indent.columns - common_columns
			end_column := base_columns + relative_columns
			tab_count := if use_tabs { end_column / width - base_columns / width } else { 0 }
			adjusted.write_repeated_rune(`\t`, tab_count)
			spaces := if tab_count > 0 { end_column % width } else { relative_columns }
			adjusted.write_repeated_rune(` `, spaces)
		}
		adjusted.write_string(line[indent.end..])
	}
	return adjusted.str()
}
