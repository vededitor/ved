// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import textbuffer as tb
import textcase

pub fn (mut d Document) convert_case(range SelectionRange, uppercase bool) ! {
	d.convert_text_case(range, if uppercase { .uppercase } else { .lowercase })!
}

pub fn (mut d Document) convert_text_case(range SelectionRange, style textcase.Style) ! {
	if d.read_only { return error('The document is read-only.') }
	d.validate_edit_range(range.start, range.end)!
	if range.start == range.end { return }
	original := d.text_range(range.start, range.end)
	defer { drop_owned(original) }
	converted := textcase.convert(&original, style)
	d.replace_transformed_text(range, &original, converted)
}

fn (mut d Document) replace_transformed_text(range SelectionRange, original &string, converted string) {
	if *original == converted {
		drop_owned(converted)
		return
	}
	end := range.start + converted.len
	selection := if d.cursor < d.anchor {
		SelectionState{ anchor: end, cursor: range.start }
	} else {
		SelectionState{ anchor: range.start, cursor: end }
	}
	d.apply_separate_edits([tb.TextEdit{ range: tb.Range[int]{ start: range.start, end: range.end }, text: converted }], selection)
}
