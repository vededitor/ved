// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import textbuffer as tb

const selection_history_limit = 128

struct AnchoredSelection {
	range    tb.Range[tb.Anchor]
	backward bool
}

fn (d &Document) anchored_selection() AnchoredSelection {
	if !d.has_selection() {
		point := d.caret_anchor()
		return AnchoredSelection{ range: tb.Range[tb.Anchor]{ start: point, end: point } }
	}
	range := d.selection_range()
	return AnchoredSelection{
		range: d.buffer.snapshot_value.anchor_range_inside(tb.Range[int]{ start: range.start, end: range.end })
		backward: d.cursor < d.anchor
	}
}

fn (mut d Document) remember_selection() {
	selection := d.anchored_selection()
	if d.selection_undo.len == selection_history_limit { d.selection_undo.delete(0) }
	d.selection_undo << selection
	d.selection_redo.clear()
}

pub fn (mut d Document) undo_selection() bool { return d.restore_selection(false) }

pub fn (mut d Document) redo_selection() bool { return d.restore_selection(true) }

fn (mut d Document) restore_selection(redo bool) bool {
	for {
		count := if redo { d.selection_redo.len } else { d.selection_undo.len }
		if count == 0 { return false }
		selection := if redo { d.selection_redo.pop() } else { d.selection_undo.pop() }
		start := d.offset_for_anchor(&selection.range.start)
		end := imax(start, d.offset_for_anchor(&selection.range.end))
		anchor := if selection.backward { end } else { start }
		cursor := if selection.backward { start } else { end }
		// Deleted text can make two historical selections resolve to one point.
		if anchor == d.anchor && cursor == d.cursor { continue }
		previous := d.anchored_selection()
		if redo {
			d.selection_undo << previous
		} else {
			d.selection_redo << previous
		}
		return d.update_selection(anchor, cursor, false)
	}
	return false
}
