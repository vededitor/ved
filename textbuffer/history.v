// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

pub struct Transaction implements IClone {
pub mut:
	id       Lamport
	edit_ids []Lamport
	start    Global
}

pub fn (mut t Transaction) merge_in(other Transaction) {
	for id in other.edit_ids { t.edit_ids << id }
}

pub struct HistoryEntry implements IClone {
pub mut:
	transaction       Transaction
	first_edit_at     i64
	last_edit_at      i64
	suppress_grouping bool
}

pub fn (h &HistoryEntry) transaction_id() Lamport { return h.transaction.id }

pub struct History implements IClone {
pub mut:
	base_text         string
	operations        []Operation
	undo_stack        []HistoryEntry
	redo_stack        []HistoryEntry
	transaction_depth int
	group_interval    i64 = 300_000_000
}

// text.rs adapted L225-L225
// Production history groups edits within 300 milliseconds. Test harnesses explicitly set a zero interval; no test-support build changes production defaults.
// end text.rs adapted
pub fn History.new(base_text string) History { return History{ base_text: base_text } }

pub fn (mut h History) push(op Operation) {
	stamp := op.timestamp()
	for i in 0 .. h.operations.len {
		if h.operations[i].timestamp() == stamp {
			h.operations[i] = op
			return
		}
		if h.operations[i].timestamp().cmp(stamp) > 0 {
			h.operations.insert(i, op)
			return
		}
	}
	h.operations << op
}

pub fn (mut h History) start_transaction(start Global, now i64, mut clock Lamport) ?Lamport {
	h.transaction_depth++
	if h.transaction_depth != 1 { return none }
	id := clock.tick()
	h.undo_stack << HistoryEntry{ transaction: Transaction{ id: id, start: start }, first_edit_at: now, last_edit_at: now }
	return id
}

pub fn (mut h History) end_transaction(now i64) ?HistoryEntry {
	assert h.transaction_depth > 0
	h.transaction_depth--
	if h.transaction_depth != 0 { return none }
	index := h.undo_stack.len - 1
	if h.undo_stack[index].transaction.edit_ids.len == 0 {
		h.undo_stack.delete(index)
		return none
	}
	h.redo_stack.clear()
	h.undo_stack[index].last_edit_at = now
	return h.undo_stack[index].clone()
}

pub fn (mut h History) group() ?Lamport {
	mut count := 0
	mut index := h.undo_stack.len - 1
	for index > 0 {
		if !h.undo_stack[index - 1].suppress_grouping && h.undo_stack[index].first_edit_at - h.undo_stack[index - 1].last_edit_at < h.group_interval {
			count++
			index--
		} else {
			break
		}
	}
	return h.group_trailing(count)
}

pub fn (mut h History) group_until(id Lamport) {
	mut count := 0
	for i := h.undo_stack.len - 1; i >= 0; i-- {
		if h.undo_stack[i].transaction.id == id {
			h.group_trailing(count)
			return
		}
		if h.undo_stack[i].suppress_grouping { return }
		count++
	}
}

pub fn (mut h History) group_trailing(n int) ?Lamport {
	assert n >= 0 && n <= h.undo_stack.len
	new_len := h.undo_stack.len - n
	if new_len > 0 {
		for i in new_len .. h.undo_stack.len {
			for id in h.undo_stack[i].transaction.edit_ids {
				h.undo_stack[new_len - 1].transaction.edit_ids << id
			}
		}
		if n > 0 { h.undo_stack[new_len - 1].last_edit_at = h.undo_stack.last().last_edit_at }
	}
	for h.undo_stack.len > new_len { h.undo_stack.delete(h.undo_stack.len - 1) }
	if h.undo_stack.len == 0 { return none }
	return h.undo_stack.last().transaction.id
}

pub fn (mut h History) finalize_last_transaction() ?Transaction {
	if h.undo_stack.len == 0 { return none }
	h.undo_stack[h.undo_stack.len - 1].suppress_grouping = true
	return h.undo_stack.last().transaction.clone()
}

pub fn (mut h History) push_transaction(transaction Transaction, now i64) {
	assert h.transaction_depth == 0
	h.undo_stack << HistoryEntry{ transaction: transaction, first_edit_at: now, last_edit_at: now }
}

// text.rs adapted L357-L367
// An empty parent transaction retains the redo stack. Remove it with forget if no child edits are merged; normal start/end transactions clear redo before merging edited children.
// end text.rs adapted
pub fn (mut h History) push_empty_transaction(start Global, now i64, mut clock Lamport) Lamport {
	assert h.transaction_depth == 0
	id := clock.tick()
	h.push_transaction(Transaction{ id: id, start: start }, now)
	return id
}

pub fn (mut h History) push_undo(id Lamport) {
	assert h.transaction_depth != 0
	for i in 0 .. h.operations.len {
		op := &h.operations[i]
		if op.timestamp() == id && op.is_edit() {
			h.undo_stack[h.undo_stack.len - 1].transaction.edit_ids << id
			return
		}
	}
}

pub fn (mut h History) pop_undo() ?HistoryEntry {
	assert h.transaction_depth == 0
	if h.undo_stack.len == 0 { return none }
	h.redo_stack << h.undo_stack.pop()
	return h.redo_stack.last().clone()
}

pub fn (mut h History) remove_from_undo(id Lamport) ?HistoryEntry {
	assert h.transaction_depth == 0
	for i := h.undo_stack.len - 1; i >= 0; i-- {
		if h.undo_stack[i].transaction.id == id {
			h.redo_stack << h.undo_stack[i].clone()
			h.undo_stack.delete(i)
			return h.redo_stack.last().clone()
		}
	}
	return none
}

pub fn (mut h History) remove_from_undo_until(id Lamport) []HistoryEntry {
	assert h.transaction_depth == 0
	mut result := []HistoryEntry{}
	for i := h.undo_stack.len - 1; i >= 0; i-- {
		if h.undo_stack[i].transaction.id == id {
			for h.undo_stack.len > i {
				entry := h.undo_stack.pop()
				result << entry.clone()
				h.redo_stack << entry
			}
			break
		}
	}
	return result
}

pub fn (mut h History) forget(id Lamport) ?Transaction {
	assert h.transaction_depth == 0
	for i := h.undo_stack.len - 1; i >= 0; i-- {
		if h.undo_stack[i].transaction.id == id {
			t := h.undo_stack[i].transaction.clone()
			h.undo_stack.delete(i)
			return t
		}
	}
	for i := h.redo_stack.len - 1; i >= 0; i-- {
		if h.redo_stack[i].transaction.id == id {
			t := h.redo_stack[i].transaction.clone()
			h.redo_stack.delete(i)
			return t
		}
	}
	return none
}

pub fn (h &History) transaction(id Lamport) ?Transaction {
	for i := h.undo_stack.len - 1; i >= 0; i-- {
		if h.undo_stack[i].transaction.id == id { return h.undo_stack[i].transaction.clone() }
	}
	for i := h.redo_stack.len - 1; i >= 0; i-- {
		if h.redo_stack[i].transaction.id == id { return h.redo_stack[i].transaction.clone() }
	}
	return none
}

// Mutable transaction access remains scoped to its owning History. Returning
// a raw pointer would let callers retain a loan across stack reallocation.
pub fn (mut h History) transaction_mut(id Lamport, edit_ids []Lamport) bool {
	for i := h.undo_stack.len - 1; i >= 0; i-- {
		if h.undo_stack[i].transaction.id == id {
			for edit in edit_ids { h.undo_stack[i].transaction.edit_ids << edit }
			return true
		}
	}
	for i := h.redo_stack.len - 1; i >= 0; i-- {
		if h.redo_stack[i].transaction.id == id {
			for edit in edit_ids { h.redo_stack[i].transaction.edit_ids << edit }
			return true
		}
	}
	return false
}

pub fn (mut h History) merge_transactions(transaction Lamport, destination Lamport) {
	if item := h.forget(transaction) { h.transaction_mut(destination, item.edit_ids.clone()) }
}

pub fn (mut h History) pop_redo() ?HistoryEntry {
	assert h.transaction_depth == 0
	if h.redo_stack.len == 0 { return none }
	h.undo_stack << h.redo_stack.pop()
	return h.undo_stack.last().clone()
}

pub fn (mut h History) remove_from_redo(id Lamport) []HistoryEntry {
	assert h.transaction_depth == 0
	mut result := []HistoryEntry{}
	for i := h.redo_stack.len - 1; i >= 0; i-- {
		if h.redo_stack[i].transaction.id == id {
			for h.redo_stack.len > i {
				entry := h.redo_stack.pop()
				result << entry.clone()
				h.undo_stack << entry
			}
			break
		}
	}
	return result
}
