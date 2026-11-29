// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import time

// editor.rs:8800. Owned callback arguments replace the Rust scoped mutable
// borrows; selection effects remain deferred across the whole transaction.
pub fn (mut e Editor) transact(update fn (mut Editor, mut EditorWindow, mut EditorContext), mut window EditorWindow, mut cx EditorContext) ?u64 {
	e.editing.selection_effects_deferred++
	e.start_transaction_at(time.now().unix_milli(), mut window, mut cx)
	update(mut e, mut window, mut cx)
	result := e.end_transaction_at(time.now().unix_milli(), mut window, mut cx)
	e.editing.selection_effects_deferred--
	if e.editing.selection_effects_deferred == 0 {
		e.editing_flush_selection_effects(mut cx)
	}
	return result
}

// editor.rs:8813.
pub fn (mut e Editor) start_transaction_at(timestamp_ms i64, mut window EditorWindow, mut cx EditorContext) ?u64 {
	e.editing_effect('end_selection', map[string]string{}, mut cx)
	transaction := e.buffer.start_transaction_at(timestamp_ms) or { return none }
	e.selection_history.insert_transaction(transaction, e.selections.clone(), e.editing_add_state(), mut cx)
	e.editing.last_transaction = transaction
	cx.emit(EditorEvent{ editor_id: e.id, kind: 'transaction_begun', transaction_id: transaction })
	return transaction
}

// editor.rs:8838.
pub fn (mut e Editor) end_transaction_at(timestamp_ms i64, mut window EditorWindow, mut cx EditorContext) ?u64 {
	transaction := e.buffer.end_transaction_at(timestamp_ms) or { return none }
	if stored := e.selection_history.selections_by_transaction[transaction] {
		mut history := stored.clone()
		history.redo = e.selections.clone()
		history.redo_add_selections_state = e.editing_add_state()
		e.selection_history.selections_by_transaction[transaction] = history
	} else {
		e.editing_effect('log_error', {
			'message': "unexpectedly ended a transaction that wasn't started by this editor"
		}, mut cx)
	}
	e.editing.last_transaction = transaction
	cx.emit(EditorEvent{ editor_id: e.id, kind: 'edited', transaction_id: transaction })
	return transaction
}

fn (mut e Editor) editing_begin(mut window EditorWindow, mut cx EditorContext) {
	e.editing.selection_effects_deferred++
	e.start_transaction_at(time.now().unix_milli(), mut window, mut cx)
}

fn (mut e Editor) editing_end(mut window EditorWindow, mut cx EditorContext) {
	e.end_transaction_at(time.now().unix_milli(), mut window, mut cx)
	e.editing.selection_effects_deferred--
	if e.editing.selection_effects_deferred == 0 {
		e.editing_flush_selection_effects(mut cx)
	}
}

// editor.rs:8861. Mutating owned snapshots gives the callback the same isolated
// access that the two mutable Rust history borrows provided.
pub fn (mut e Editor) modify_transaction_selection_history(transaction_id u64, modify fn (mut []Selection, mut []Selection, mut bool)) bool {
	stored := e.selection_history.selections_by_transaction[transaction_id] or { return false }
	mut history := stored.clone()
	previous_undo := history.undo.clone()
	previous_has_redo := history.redo != none
	previous_redo := history.redo or { []Selection{} }
	mut redo := previous_redo.clone()
	mut has_redo := previous_has_redo
	modify(mut history.undo, mut redo, mut has_redo)
	history.redo = if has_redo { ?[]Selection(redo.clone()) } else { none }
	if previous_undo != history.undo { history.undo_add_selections_state = none }
	if previous_redo != redo || previous_has_redo != has_redo {
		history.redo_add_selections_state = none
	}
	e.selection_history.selections_by_transaction[transaction_id] = history
	return true
}

// editor.rs:7988.
pub fn (mut e Editor) restore_selections(selections ?[]Selection, add_selections ?AddSelectionsState, mut window EditorWindow, mut cx EditorContext) {
	values := selections or { return }
	if values.len == 0 { return }
	e.editing.selection_effects_deferred++
	e.editing_select(values, false, mut cx)
	e.add_selections_state = add_selections
	e.editing.selection_effects_deferred--
	if e.editing.selection_effects_deferred == 0 {
		e.editing_flush_selection_effects(mut cx)
	}
}

// editor.rs:8011.
pub fn (mut e Editor) undo(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	if transaction := e.buffer.undo() {
		e.display.buffer = e.buffer.snapshot()
		if history := e.selection_history.transaction(transaction) {
			e.restore_selections(history.undo.clone(), history.undo_add_selections_state, mut window, mut cx)
		} else {
			e.editing_effect('log_error', {
				'message': 'no selections found for transaction ${transaction}'
			}, mut cx)
		}
		e.editing_effect('autoscroll_fit', map[string]string{}, mut cx)
		e.editing_effect('unmark_text', map[string]string{}, mut cx)
		e.editing_effect('refresh_edit_prediction', {
			'reason':   'buffer_edit'
			'force':    'true'
			'debounce': 'false'
		}, mut cx)
		cx.emit(EditorEvent{ editor_id: e.id, kind: 'edited', transaction_id: transaction })
		cx.emit(EditorEvent{ editor_id: e.id, kind: 'transaction_undone', transaction_id: transaction })
	}
}

// editor.rs:8042.
pub fn (mut e Editor) redo(mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	if transaction := e.buffer.redo() {
		e.display.buffer = e.buffer.snapshot()
		if history := e.selection_history.transaction(transaction) {
			if redo := history.redo {
				e.restore_selections(redo.clone(), history.redo_add_selections_state, mut window, mut cx)
			}
		}
		e.editing_effect('autoscroll_fit', map[string]string{}, mut cx)
		e.editing_effect('unmark_text', map[string]string{}, mut cx)
		e.editing_effect('refresh_edit_prediction', {
			'reason':   'buffer_edit'
			'force':    'true'
			'debounce': 'false'
		}, mut cx)
		cx.emit(EditorEvent{ editor_id: e.id, kind: 'edited', transaction_id: transaction })
	}
}

pub fn (mut e Editor) finalize_last_transaction() { e.buffer.finalize_last_transaction() }

pub fn (mut e Editor) group_until_transaction(transaction_id u64) {
	e.buffer.group_until_transaction(transaction_id)
}

fn (e &Editor) editing_add_state() ?AddSelectionsState {
	if state := e.add_selections_state { return state.clone() }
	return none
}
