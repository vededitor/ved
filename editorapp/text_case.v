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

// Carets can expand to the same word or overlap an explicit selection.
// Merge those targets before converting so a toggle runs only once.
pub fn (mut d Document) convert_case_at_selections(ranges &[]SelectionRange, style textcase.Style) ! {
	if d.read_only { return error('The document is read-only.') }
	all := d.selections()
	if ranges.len != all.len { return error('Each selection needs one range.') }
	mut targets := []SelectionRange{}
	for index, range in *ranges {
		d.validate_edit_range(range.start, range.end)!
		original := all[index].range()
		if range.start > original.start || range.end < original.end {
			return error('Case conversion must cover its selection.')
		}
		mut target := range
		for targets.len > 0 && targets.last().end > target.start {
			previous := targets.pop()
			target = SelectionRange{ start: imin(previous.start, target.start), end: imax(previous.end, target.end) }
		}
		targets << target
	}

	mut edits := []tb.TextEdit{}
	mut after := []SelectionState{cap: all.len}
	mut shift := 0
	mut index := 0
	for target in targets {
		original := d.text_range(target.start, target.end)
		converted := textcase.convert(&original, style)
		changed := original != converted
		drop_owned(original)
		for index < all.len && all[index].range().end <= target.end {
			selection := all[index]
			mut anchor := selection.anchor
			mut cursor := selection.cursor
			if changed {
				anchor = target.start
				cursor = target.start + converted.len
				if selection.cursor < selection.anchor { anchor, cursor = cursor, anchor }
			}
			after << SelectionState{ anchor: anchor + shift, cursor: cursor + shift, id: selection.id }
			index++
		}
		if !changed {
			drop_owned(converted)
			continue
		}
		shift += converted.len - (target.end - target.start)
		edits << tb.TextEdit{ range: tb.Range[int]{ start: target.start, end: target.end }, text: converted }
	}
	if edits.len == 0 { return }
	d.break_undo_group()
	d.apply_multi_edits(edits, &after, true)
	d.break_undo_group()
}
