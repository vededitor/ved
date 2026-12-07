// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import textbuffer as tb

// Apply an ordered batch of validated, nonempty edits with one history entry
// for both the text and the resulting selection.
fn (mut d Document) apply_edits(edits []tb.TextEdit, selection SelectionState) {
	before := SelectionState{ cursor: d.cursor, anchor: d.anchor }
	d.buffer.start_transaction()
	d.buffer.edit(edits)
	d.cursor = selection.cursor
	d.anchor = selection.anchor
	completed := d.buffer.end_transaction() or { panic('Edited transaction was not recorded.') }
	d.record_selection(completed.id, before)
	d.refresh_index()
}

fn (mut d Document) apply_edits_preserving_selection(edits []tb.TextEdit) {
	if edits.len == 0 { return }
	selection := SelectionState{
		cursor: offset_after_edits(d.cursor, &edits)
		anchor: offset_after_edits(d.anchor, &edits)
	}
	d.apply_separate_edits(edits, selection)
}

fn (mut d Document) apply_separate_edits(edits []tb.TextEdit, selection SelectionState) {
	d.break_undo_group()
	d.apply_edits(edits, selection)
	d.break_undo_group()
}

fn offset_after_edits(offset int, edits &[]tb.TextEdit) int {
	mut adjusted := offset
	for edit in edits {
		if offset < edit.range.start { break }
		adjusted += edit.text.len - (imin(offset, edit.range.end) - edit.range.start)
	}
	return adjusted
}

// Adapter for the selection-history part of Editor::{start_transaction_at,
// end_transaction_at, undo, redo} in crates/editor/src/editor.rs, pinned at
// 1ee5d079e0c70319134f3579db345be210b808bb. The translated textbuffer performs
// the actual history operations. A scalar selection snapshot belongs to its
// transaction, so UI selection restoration cannot drift from text history.
fn (mut d Document) record_selection(id tb.Lamport, before SelectionState) {
	key := id.key()
	after := SelectionState{ cursor: d.cursor, anchor: d.anchor }
	if previous := d.selection_history[key] {
		// A grouped transaction retains its initial undo selection and the latest
		// redo selection, exactly as an editor transaction group requires.
		d.selection_history[key] = SelectionHistory{ before: previous.before, after: after }
	} else {
		d.selection_history[key] = SelectionHistory{ before: before, after: after }
	}
}

pub fn (mut d Document) break_undo_group() {
	d.buffer.finalize_last_transaction()
}

pub fn (mut d Document) undo() bool {
	if d.read_only { return false }
	d.break_undo_group()
	transaction := d.buffer.undo() or { return false }
	if selection := d.selection_history[transaction.id.key()] {
		d.cursor = selection.before.cursor
		d.anchor = selection.before.anchor
	}
	d.refresh_index()
	return true
}

pub fn (mut d Document) redo() bool {
	if d.read_only { return false }
	transaction := d.buffer.redo() or { return false }
	if selection := d.selection_history[transaction.id.key()] {
		d.cursor = selection.after.cursor
		d.anchor = selection.after.anchor
	}
	d.refresh_index()
	d.break_undo_group()
	return true
}
