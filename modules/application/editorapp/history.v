// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.text.textbuffer as tb
import time

// Apply an ordered batch of validated, nonempty edits with one history entry
// for both the text and the resulting selection.
fn (mut d Document) apply_edits(edits []tb.TextEdit, selection SelectionState, record_change bool) tb.Lamport {
	before := SelectionState{ cursor: d.cursor, anchor: d.anchor, id: d.newest_id }
	// An edit at the newest selection alone leaves the others behind.
	d.others.clear()
	start := edits[0].range.start
	d.selection_redo.clear()
	d.change_navigation_index = none
	d.buffer.start_transaction()
	d.buffer.edit(edits)
	d.cursor = selection.cursor
	d.anchor = selection.anchor
	completed := d.buffer.end_transaction() or { panic('Edited transaction was not recorded.') }
	change := if record_change { ?tb.Anchor(d.navigation_anchor(start)) } else { none }
	d.record_transaction(completed.id, before, change)
	d.refresh_index()
	return completed.id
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
	d.apply_edits(edits, selection, true)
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
fn (mut d Document) record_transaction(id tb.Lamport, before SelectionState, change ?tb.Anchor) {
	// Reloads and format changes have no edit location. They carry the
	// selections forward, but a reload can introduce additional matches.
	before_wordwise := d.select_next.wordwise
	d.select_next = SelectNextState{ wordwise: change == none && before_wordwise }
	key := id.key()
	after := SelectionState{ cursor: d.cursor, anchor: d.anchor, id: d.newest_id }
	if mut previous := d.transaction_history[key] {
		// A grouped transaction retains its initial undo selection and the latest
		// redo selection, along with the location of its first edit.
		previous.after = after
		previous.after_wordwise = d.select_next.wordwise
		d.transaction_history[key] = previous
	} else {
		d.transaction_history[key] = TransactionHistory{
			before: before
			after: after
			before_wordwise: before_wordwise
			after_wordwise: d.select_next.wordwise
			change_anchor: change
		}
	}
}

pub fn (mut d Document) change_line_ending(ending tb.LineEnding) ! {
	if d.read_only { return error('This document is read-only.') }
	d.record_line_ending_change(ending, none)
}

fn (mut d Document) record_line_ending_change(ending tb.LineEnding, transaction ?tb.Lamport) {
	before := d.line_ending()
	if before == ending { return }
	id := transaction or {
		d.break_undo_group()
		// A format-only change shares the text buffer's undo order. Starting a
		// new edit here invalidates redo just as ending a text transaction does.
		d.buffer.history.redo_stack.clear()
		metadata_id := d.buffer.push_empty_transaction(time.sys_mono_now())
		d.record_transaction(metadata_id, SelectionState{ cursor: d.cursor, anchor: d.anchor, id: d.newest_id }, none)
		// Format-only transactions leave every selection at the same offset.
		// A reload that also edits text already recorded its own before/after sets.
		if d.has_other_selections() {
			d.others_history[metadata_id.key()] = OtherSelections{
				before: d.others.clone()
				after: d.others.clone()
			}
		}
		metadata_id
	}
	key := id.key()
	mut entry := d.transaction_history[key]
	entry.line_ending = LineEndingChange{ before: before, after: ending }
	d.transaction_history[key] = entry
	d.buffer.set_line_ending(ending)
	d.break_undo_group()
}

pub fn (mut d Document) break_undo_group() {
	d.buffer.finalize_last_transaction()
}

pub fn (mut d Document) toggle_read_only() bool {
	d.break_undo_group()
	d.read_only = !d.read_only
	return d.read_only
}

// Keep only entries crossed by Undo. A later edit can clear the normal
// redo stack without losing the route back to the saved transaction.
pub struct HistoryCheckpoint implements Owned {
	baseline_generation u64
	transaction tb.Lamport
	depth       int
	text_len    int
	saved_redo  []tb.HistoryEntry
mut:
	undone []tb.HistoryEntry
}

pub fn (d &Document) history_checkpoint() ?HistoryCheckpoint {
	if d.buffer.history.redo_stack.len != 0 { return none }
	return HistoryCheckpoint{
		baseline_generation: d.baseline_generation
		transaction: d.last_applied_transaction_id()?
		depth: d.undo_depth()
		text_len: d.len()
	}
}

// A save point can sit before, between or after search replacements.
// Keep only consecutive redo steps from this search, excluding later typing.
pub fn (d &Document) project_history_checkpoint(search_id u64) ?HistoryCheckpoint {
	if search_id == 0 { return none }
	redo := &d.buffer.history.redo_stack
	mut start := redo.len
	for start > 0 {
		next := (*redo)[start - 1].transaction_id().key()
		defer { drop_owned(next) }
		entry := d.transaction_history[next] or { break }
		if entry.project_search_id != search_id { break }
		start--
	}
	// At depth zero there is no preceding transaction. The next redo
	// step alone can associate this save point with the search.
	transaction := d.last_applied_transaction_id() or { tb.Lamport{} }
	if start == redo.len {
		// The text edit identifies the search, but the checkpoint must
		// include any subsequent line-ending changes in the saved file.
		text_transaction := d.last_text_transaction_id() or { return none }
		key := text_transaction.key()
		defer { drop_owned(key) }
		current := d.transaction_history[key] or { return none }
		if current.project_search_id != search_id { return none }
	}
	mut saved_redo := []tb.HistoryEntry{}
	for i in start .. redo.len { saved_redo << (*redo)[i].clone() }
	return HistoryCheckpoint{
		baseline_generation: d.baseline_generation
		transaction: transaction
		depth: d.undo_depth()
		text_len: d.len()
		saved_redo: saved_redo
	}
}

// Only replacements still ahead of the save point become pending again
// when redone. Leave the saved transactions and unrelated edits alone.
pub fn (mut d Document) checkpoint_after_project_save(search_id u64) ?HistoryCheckpoint {
	checkpoint := d.project_history_checkpoint(search_id)?
	for step in checkpoint.saved_redo {
		key := step.transaction_id().key()
		mut entry := d.transaction_history[key]
		entry.search_baseline = d.baseline_generation
		d.transaction_history[key] = entry
	}
	return checkpoint
}

// Undo and Redo can return to the same transaction at a new revision.
// A separate edit at the same depth has a different transaction ID.
pub fn (d &Document) at_checkpoint_since_save(checkpoint &HistoryCheckpoint) bool {
	// A successful save or reload ends the original pending edit.
	return d.baseline_generation == checkpoint.baseline_generation && d.at_history_position(checkpoint)
}

// After undo, a new edit can be at or below the saved depth. Only the
// transactions before the undone steps are shared with the saved branch.
fn (checkpoint &HistoryCheckpoint) common_depth() int {
	return checkpoint.depth - checkpoint.undone.len
}

// Format-only transactions leave the preceding text edit in effect.
// A reload changes text but has no manual edit location.
pub fn (d &Document) has_manual_edit_after(checkpoint &HistoryCheckpoint) bool {
	// Saving a manual edit leaves the search checkpoint on an older
	// baseline. Its depth can no longer bound the current branch, so
	// classify the latest text edit even if it is below that depth.
	first := if d.baseline_generation == checkpoint.baseline_generation {
		checkpoint.common_depth()
	} else {
		0
	}
	for index := d.undo_depth() - 1; index >= first; index-- {
		transaction := &d.buffer.history.undo_stack[index].transaction
		if transaction.edit_ids.len == 0 { continue }
		key := transaction.id.key()
		defer { drop_owned(key) }
		entry := d.transaction_history[key] or { return false }
		return entry.project_search_id == 0 && entry.change_anchor != none
	}
	return false
}

fn (d &Document) at_history_position(checkpoint &HistoryCheckpoint) bool {
	if d.undo_depth() != checkpoint.depth || d.len() != checkpoint.text_len { return false }
	if checkpoint.depth == 0 { return true }
	transaction := d.last_applied_transaction_id() or { return false }
	return transaction == checkpoint.transaction
}

pub fn (mut checkpoint HistoryCheckpoint) record_history_move(d &Document, redo bool) {
	common_depth := checkpoint.common_depth()
	if redo {
		if checkpoint.undone.len == 0 || d.undo_depth() != common_depth + 1 { return }
		transaction := d.last_applied_transaction_id() or { return }
		if transaction == checkpoint.undone.last().transaction_id() {
			checkpoint.undone.pop()
		}
		return
	}
	// Ignore edits made after leaving the saved branch.
	if d.undo_depth() + 1 != common_depth { return }
	if d.buffer.history.redo_stack.len == 0 { return }
	checkpoint.undone << d.buffer.history.redo_stack.last().clone()
}

fn (d &Document) last_text_transaction_id() ?tb.Lamport {
	for index := d.undo_depth() - 1; index >= 0; index-- {
		step := &d.buffer.history.undo_stack[index]
		if step.transaction.edit_ids.len > 0 { return step.transaction_id() }
	}
	return none
}

fn (d &Document) last_applied_transaction_id() ?tb.Lamport {
	if d.buffer.history.undo_stack.len == 0 { return none }
	return d.buffer.history.undo_stack.last().transaction_id()
}

// Only for a closing document. Manual edits can restore the saved text
// without restoring the original transactions. Reject size changes before
// replay and verify the full saved content with is_dirty afterward.
// Restoring closed history leaves the tab's read-only setting intact.
pub fn (mut d Document) restore_saved_checkpoint(checkpoint &HistoryCheckpoint) bool {
	if checkpoint.text_len != d.saved_text.len { return false }
	common_depth := checkpoint.common_depth()
	if d.undo_depth() < common_depth { return false }
	for d.undo_depth() > common_depth {
		if !d.undo_transaction() { return false }
	}
	d.buffer.history.redo_stack.clear()
	for i := checkpoint.undone.len - 1; i >= 0; i-- {
		d.buffer.history.redo_stack << checkpoint.undone[i].clone()
		if !d.redo_transaction() { return false }
	}
	if !d.at_history_position(checkpoint) || d.is_dirty() { return false }
	for entry in checkpoint.saved_redo { d.buffer.history.redo_stack << entry.clone() }
	return true
}

// Reloads and line-ending changes have no edit location to reveal.
pub fn (d &Document) history_view_anchor(redo bool, offset int) ?tb.Anchor {
	stack := if redo { &d.buffer.history.redo_stack } else { &d.buffer.history.undo_stack }
	if stack.len == 0 { return none }
	key := (*stack)[stack.len - 1].transaction_id().key()
	defer { drop_owned(key) }
	entry := d.transaction_history[key] or { return none }
	if entry.change_anchor != none { return none }
	return d.navigation_anchor(offset)
}

pub fn (mut d Document) undo() bool {
	if d.read_only { return false }
	return d.undo_transaction()
}

fn (mut d Document) undo_transaction() bool {
	d.break_undo_group()
	transaction := d.buffer.undo() or { return false }
	d.change_navigation_index = none
	if entry := d.transaction_history[transaction.id.key()] {
		d.cursor = entry.before.cursor
		d.anchor = entry.before.anchor
		d.newest_id = entry.before.id
		d.select_next = SelectNextState{ wordwise: entry.before_wordwise }
		if ending := entry.line_ending { d.buffer.set_line_ending(ending.before) }
	}
	d.refresh_index()
	d.restore_other_selections(transaction.id.key(), false)
	return true
}

pub fn (mut d Document) redo() bool {
	if d.read_only { return false }
	return d.redo_transaction()
}

fn (mut d Document) redo_transaction() bool {
	transaction := d.buffer.redo() or { return false }
	d.change_navigation_index = none
	if entry := d.transaction_history[transaction.id.key()] {
		d.cursor = entry.after.cursor
		d.anchor = entry.after.anchor
		d.newest_id = entry.after.id
		d.select_next = SelectNextState{ wordwise: entry.after_wordwise }
		if ending := entry.line_ending { d.buffer.set_line_ending(ending.after) }
	}
	d.refresh_index()
	d.restore_other_selections(transaction.id.key(), true)
	d.break_undo_group()
	return true
}
