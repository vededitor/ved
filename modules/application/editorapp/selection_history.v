// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.text.textbuffer as tb

const selection_history_limit = 128

struct AnchoredSelection implements Copy {
	id       int
	range    tb.Range[tb.Anchor]
	backward bool
}

struct SelectionSnapshot implements Owned {
	newest AnchoredSelection
	others []AnchoredSelection
	wordwise bool
}

fn (d &Document) anchor_selection(selection SelectionState) AnchoredSelection {
	range := selection.range()
	if range.start == range.end {
		point := d.navigation_anchor(range.start)
		return AnchoredSelection{ id: selection.id, range: tb.Range[tb.Anchor]{ start: point, end: point } }
	}
	return AnchoredSelection{
		id: selection.id
		range: d.buffer.snapshot_value.anchor_range_inside(tb.Range[int]{ start: range.start, end: range.end })
		backward: selection.cursor < selection.anchor
	}
}

pub fn (d &Document) select_next_state() SelectNextState { return d.select_next }

pub fn (mut d Document) set_select_next_state(state SelectNextState) {
	d.select_next = state
}

fn (d &Document) selection_snapshot() SelectionSnapshot {
	newest := SelectionState{ anchor: d.anchor, cursor: d.cursor, id: d.newest_id }
	return SelectionSnapshot{
		newest: d.anchor_selection(newest)
		others: d.others.map(d.anchor_selection(it))
		wordwise: d.select_next.wordwise
	}
}

fn (d &Document) resolve_selection(selection AnchoredSelection) SelectionState {
	start := d.offset_for_anchor(&selection.range.start)
	end := imax(start, d.offset_for_anchor(&selection.range.end))
	return SelectionState{
		anchor: if selection.backward { end } else { start }
		cursor: if selection.backward { start } else { end }
		id: selection.id
	}
}

// Movement runs the single-caret handlers on each selection in turn. Keep
// temporary cursor changes out of history, including the redo stack.
pub fn (mut d Document) begin_movement_preview() {
	d.previewing_movement = true
}

pub fn (mut d Document) end_movement_preview(all &[]SelectionState, state SelectNextState) {
	d.set_selections(all)
	d.select_next = state
	d.previewing_movement = false
}

fn (mut d Document) remember_selection() {
	if d.previewing_movement { return }
	d.record_selection(d.selection_snapshot())
}

fn (mut d Document) record_selection(selection SelectionSnapshot) {
	if d.selection_undo.len == selection_history_limit { d.selection_undo.delete(0) }
	d.selection_undo << selection
	d.selection_redo.clear()
	d.select_next = SelectNextState{}
}

// Record the user command once, after merging overlaps. Internal selection
// updates during editing and history restoration still use set_selections.
pub fn (mut d Document) select_ranges(all &[]SelectionState) {
	before := d.selections()
	previous := d.selection_snapshot()
	d.set_selections(all)
	if d.selections() != before { d.record_selection(previous) }
}

pub fn (mut d Document) undo_selection() bool { return d.restore_selection(false) }

pub fn (mut d Document) redo_selection() bool { return d.restore_selection(true) }

fn (mut d Document) restore_selection(redo bool) bool {
	for {
		count := if redo { d.selection_redo.len } else { d.selection_undo.len }
		if count == 0 { return false }
		snapshot := if redo { d.selection_redo.pop() } else { d.selection_undo.pop() }
		newest := d.resolve_selection(snapshot.newest)
		mut restored := snapshot.others.map(d.resolve_selection(it))
		restored << newest
		before := d.selections()
		previous := d.selection_snapshot()
		d.set_selections(&restored)
		// Deleted text can make historical ranges collapse or merge.
		if before == d.selections() { continue }
		// Anchors can move across edits, so recheck whether matches remain.
		d.select_next = SelectNextState{ wordwise: snapshot.wordwise }
		if redo {
			d.selection_undo << previous
		} else {
			d.selection_redo << previous
		}
		return true
	}
	return false
}
