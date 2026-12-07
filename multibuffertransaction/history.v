// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffertransaction

pub struct Transaction implements Owned, Drop {
pub:
	id            TransactionId
	first_edit_at Instant
pub mut:
	last_edit_at      Instant
	suppress_grouping bool
mut:
	buffer_transactions TransactionSet
}

fn (mut transaction Transaction) drop() { transaction.buffer_transactions.drop() }

pub fn (transaction &Transaction) clone() Transaction {
	return Transaction{ id: transaction.id, first_edit_at: transaction.first_edit_at, last_edit_at: transaction.last_edit_at, suppress_grouping: transaction.suppress_grouping, buffer_transactions: transaction.buffer_transactions.clone() }
}

pub fn (transaction &Transaction) buffer_transaction(buffer_id u64) ?TransactionId {
	return transaction.buffer_transactions.get(buffer_id)
}

pub fn (transaction &Transaction) buffer_count() int {
	return transaction.buffer_transactions.len()
}

pub struct History implements Owned, Drop {
mut:
	next_transaction_id TransactionId
	undo_stack          []Transaction
	redo_stack          []Transaction
	depth               u64
	group_interval      Duration = Duration{300_000_000}
}

pub fn default_history() History {
	mut undo := []Transaction{}
	mut redo := []Transaction{}
	// Stacks never expose slices: mutations can release obsolete buffers.
	undo.flags.set(.noslices)
	redo.flags.set(.noslices)
	return History{ undo_stack: undo, redo_stack: redo }
}

fn (mut history History) drop() {
	for history.undo_stack.len > 0 {
		value := history.undo_stack.pop()
		drop_owned(value)
	}
	for history.redo_stack.len > 0 {
		value := history.redo_stack.pop()
		drop_owned(value)
	}
	unsafe {
		history.undo_stack.free()
		history.redo_stack.free()
	}
}

pub fn (history &History) clone() History {
	mut undo := []Transaction{cap: history.undo_stack.len}
	mut redo := []Transaction{cap: history.redo_stack.len}
	undo.flags.set(.noslices)
	redo.flags.set(.noslices)
	for i in 0 .. history.undo_stack.len { undo << history.undo_stack[i].clone() }
	for i in 0 .. history.redo_stack.len { redo << history.redo_stack[i].clone() }
	return History{ next_transaction_id: history.next_transaction_id, undo_stack: undo, redo_stack: redo, depth: history.depth, group_interval: history.group_interval }
}

fn (mut history History) tick() TransactionId {
	previous := history.next_transaction_id
	history.next_transaction_id = TransactionId{ value: previous.value + 1, replica_id: previous.replica_id }
	return previous
}

pub fn (mut history History) start_transaction(now Instant) ?TransactionId {
	history.depth++
	if history.depth != 1 { return none }
	id := history.tick()
	history.undo_stack << Transaction{ id: id, first_edit_at: now, last_edit_at: now, buffer_transactions: transaction_set() }
	return id
}

fn (mut history History) clear_redo() {
	for history.redo_stack.len > 0 {
		transaction := history.redo_stack.pop()
		drop_owned(transaction)
	}
}

pub fn (mut history History) end_transaction(now Instant, transactions TransactionSet) bool {
	defer { drop_owned(transactions) }
	assert history.depth != 0
	history.depth--
	if history.depth != 0 { return false }
	if transactions.len() == 0 {
		empty := history.undo_stack.pop()
		drop_owned(empty)
		return false
	}
	history.clear_redo()
	index := history.undo_stack.len - 1
	history.undo_stack[index].last_edit_at = now
	for buffer_id, transaction in transactions.values {
		history.undo_stack[index].buffer_transactions.insert_first(buffer_id, transaction)
	}
	return true
}

pub fn (mut history History) push_transaction(input &Inputs, now Instant, mut cx Context) {
	assert history.depth == 0
	id := history.tick()
	mut entries := transaction_set()
	for i in 0 .. input.values.len {
		entry := &input.values[i]
		entries.insert(cx.remote_id(&entry.buffer), entry.transaction)
	}
	transaction := Transaction{ id: id, buffer_transactions: entries, first_edit_at: now, last_edit_at: now }
	if transaction.buffer_count() > 0 {
		history.undo_stack << transaction
		history.clear_redo()
	} else {
		drop_owned(transaction)
	}
}

pub fn (mut history History) finalize_last_transaction() {
	if history.undo_stack.len > 0 {
		history.undo_stack[history.undo_stack.len - 1].suppress_grouping = true
	}
}

fn remove_at(mut stack []Transaction, index int) Transaction {
	value := stack[index]
	stack.delete(index)
	return value
}

pub fn (mut history History) forget(id TransactionId) ?Transaction {
	for i := history.undo_stack.len - 1; i >= 0; i-- {
		if history.undo_stack[i].id == id { return remove_at(mut history.undo_stack, i) }
	}
	for i := history.redo_stack.len - 1; i >= 0; i-- {
		if history.redo_stack[i].id == id { return remove_at(mut history.redo_stack, i) }
	}
	return none
}

// Read callers receive an independent owned snapshot; no reference into a
// growable history array can survive a later stack mutation.
pub fn (history &History) transaction(id TransactionId) ?Transaction {
	for i in 0 .. history.undo_stack.len {
		if history.undo_stack[i].id == id { return history.undo_stack[i].clone() }
	}
	for i in 0 .. history.redo_stack.len {
		if history.redo_stack[i].id == id { return history.redo_stack[i].clone() }
	}
	return none
}

enum StackKind {
	undo
	redo
}

struct Location {
	stack StackKind
	index int
}

fn (history &History) transaction_mut(id TransactionId) ?Location {
	for i in 0 .. history.undo_stack.len {
		if history.undo_stack[i].id == id { return Location{.undo, i} }
	}
	for i in 0 .. history.redo_stack.len {
		if history.redo_stack[i].id == id { return Location{.redo, i} }
	}
	return none
}

fn (mut history History) at(location Location) &Transaction {
	if location.stack == .undo { return &history.undo_stack[location.index] }
	return &history.redo_stack[location.index]
}

fn (mut history History) pop_undo() ?Location {
	assert history.depth == 0
	if history.undo_stack.len == 0 { return none }
	history.redo_stack << history.undo_stack.pop()
	return Location{.redo, history.redo_stack.len - 1}
}

fn (mut history History) pop_redo() ?Location {
	assert history.depth == 0
	if history.redo_stack.len == 0 { return none }
	history.undo_stack << history.redo_stack.pop()
	return Location{.undo, history.undo_stack.len - 1}
}

fn (mut history History) remove_from_undo(id TransactionId) ?Location {
	for i := history.undo_stack.len - 1; i >= 0; i-- {
		if history.undo_stack[i].id == id {
			history.redo_stack << remove_at(mut history.undo_stack, i)
			return Location{.redo, history.redo_stack.len - 1}
		}
	}
	return none
}

pub fn (mut history History) group() ?TransactionId {
	mut count := 0
	mut index := history.undo_stack.len - 1
	for index > 0 {
		previous := &history.undo_stack[index - 1]
		current := &history.undo_stack[index]
		// Rust Instant subtraction saturates at zero for a reversed pair.
		elapsed := if current.first_edit_at.nanos >= previous.last_edit_at.nanos {
			current.first_edit_at.nanos - previous.last_edit_at.nanos
		} else {
			u64(0)
		}
		if !previous.suppress_grouping && elapsed <= history.group_interval.nanos {
			count++
			index--
		} else {
			break
		}
	}
	return history.group_trailing(count)
}

pub fn (mut history History) group_until(id TransactionId) {
	mut count := 0
	for i := history.undo_stack.len - 1; i >= 0; i-- {
		transaction := &history.undo_stack[i]
		if transaction.id == id {
			history.group_trailing(count)
			break
		}
		if transaction.suppress_grouping { break }
		count++
	}
}

fn (mut history History) group_trailing(n int) ?TransactionId {
	assert n >= 0 && n <= history.undo_stack.len
	new_len := history.undo_stack.len - n
	if new_len > 0 {
		if n > 0 {
			history.undo_stack[new_len - 1].last_edit_at = history.undo_stack[history.undo_stack.len - 1].last_edit_at
		}
		for i in new_len .. history.undo_stack.len {
			for buffer_id, transaction in history.undo_stack[i].buffer_transactions.values {
				history.undo_stack[new_len - 1].buffer_transactions.insert_first(buffer_id, transaction)
			}
		}
	}
	for history.undo_stack.len > new_len {
		transaction := history.undo_stack.pop()
		drop_owned(transaction)
	}
	if history.undo_stack.len == 0 { return none }
	return history.undo_stack[history.undo_stack.len - 1].id
}

pub fn (history &History) transaction_depth() u64 { return history.depth }

pub fn (mut history History) set_group_interval(interval Duration) {
	history.group_interval = interval
}

pub fn (history &History) undo_count() int { return history.undo_stack.len }

pub fn (history &History) redo_count() int { return history.redo_stack.len }

pub fn (history &History) next_id() TransactionId { return history.next_transaction_id }
