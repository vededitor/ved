// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

pub struct Transaction implements Owned, IClone {
pub mut:
	id Lamport
	edit_ids []Lamport
	start Global
}
pub fn (t &Transaction) clone() Transaction { return Transaction{id:t.id,edit_ids:t.edit_ids.clone(),start:t.start.clone()} }
pub fn (mut t Transaction) merge_in(other Transaction) { t.edit_ids << other.edit_ids }
pub struct HistoryEntry implements Owned, IClone {
pub mut:
	transaction Transaction
	first_edit_at i64
	last_edit_at i64
	suppress_grouping bool
}
pub fn (h &HistoryEntry) clone() HistoryEntry {
	return HistoryEntry{transaction:h.transaction.clone(),first_edit_at:h.first_edit_at,last_edit_at:h.last_edit_at,suppress_grouping:h.suppress_grouping}
}
pub fn (h &HistoryEntry) transaction_id() Lamport { return h.transaction.id }

pub struct History implements Owned {
pub mut:
	base_text Rope @[required]
	operations []Operation
	undo_stack []HistoryEntry
	redo_stack []HistoryEntry
	transaction_depth int
	group_interval i64 = 300_000_000
}
pub fn history(base_text Rope) History { return History{base_text:base_text} }
pub fn (mut h History) push(op Operation) {
	timestamp:=op.timestamp()
	for i in 0 .. h.operations.len {
		current:=h.operations[i].timestamp()
		if current==timestamp { h.operations[i]=op;return }
		if current.compare(timestamp)>0 { h.operations.insert(i,op);return }
	}
	h.operations<<op
}
pub fn (mut h History) start_transaction(start Global,now i64,mut clock Lamport) ?Lamport {
	h.transaction_depth++
	if h.transaction_depth!=1 { return none }
	id:=clock.tick()
	h.undo_stack<<HistoryEntry{transaction:Transaction{id:id,start:start},first_edit_at:now,last_edit_at:now}
	return id
}
pub fn (mut h History) end_transaction(now i64) ?HistoryEntry {
	assert h.transaction_depth>0
	h.transaction_depth--
	if h.transaction_depth!=0 { return none }
	assert h.undo_stack.len>0
	last:=h.undo_stack.len-1
	if h.undo_stack[last].transaction.edit_ids.len==0 { h.undo_stack.delete(last);return none }
	h.redo_stack.clear()
	h.undo_stack[last].last_edit_at=now
	return h.undo_stack[last].clone()
}
pub fn (mut h History) group() ?Lamport {
	if h.undo_stack.len==0 { return none }
	mut count:=0
	mut index:=h.undo_stack.len-1
	for index>0 {
		if !h.undo_stack[index-1].suppress_grouping &&
			h.undo_stack[index].first_edit_at-h.undo_stack[index-1].last_edit_at<h.group_interval {
			count++;index--
		} else { break }
	}
	return h.group_trailing(count)
}
pub fn (mut h History) group_until(id Lamport) {
	mut count:=0
	mut index:=h.undo_stack.len-1
	for index>=0 {
		if h.undo_stack[index].transaction.id==id { h.group_trailing(count) or {};return }
		if h.undo_stack[index].suppress_grouping { return }
		count++;index--
	}
}
pub fn (mut h History) group_trailing(count int) ?Lamport {
	assert count>=0 && count<=h.undo_stack.len
	keep:=h.undo_stack.len-count
	if keep>0 {
		mut merged:=[]Lamport{}
		for i in keep .. h.undo_stack.len { merged<<h.undo_stack[i].transaction.edit_ids }
		last_time:=h.undo_stack[h.undo_stack.len-1].last_edit_at
		h.undo_stack[keep-1].transaction.edit_ids<<merged
		h.undo_stack[keep-1].last_edit_at=last_time
	}
	for h.undo_stack.len>keep { h.undo_stack.delete(h.undo_stack.len-1) }
	if h.undo_stack.len==0 { return none }
	return h.undo_stack[h.undo_stack.len-1].transaction.id
}
pub fn (mut h History) finalize_last_transaction() ?&Transaction {
	if h.undo_stack.len==0 { return none }
	index:=h.undo_stack.len-1
	h.undo_stack[index].suppress_grouping=true
	return &h.undo_stack[index].transaction
}
pub fn (mut h History) push_transaction(transaction Transaction,now i64) {
	assert h.transaction_depth==0
	h.undo_stack<<HistoryEntry{transaction:transaction,first_edit_at:now,last_edit_at:now}
}
// This empty parent does not clear redo. The caller must forget it if no child
// edits are merged, or clear redo via normal transaction completion otherwise.
pub fn (mut h History) push_empty_transaction(start Global,now i64,mut clock Lamport) Lamport {
	assert h.transaction_depth==0
	id:=clock.tick()
	h.push_transaction(Transaction{id:id,start:start},now)
	return id
}
pub fn (mut h History) push_undo(id Lamport) {
	assert h.transaction_depth>0
	for op in h.operations {
		if op.timestamp()==id && op.is_edit() {
			last:=h.undo_stack.len-1
			h.undo_stack[last].transaction.edit_ids<<id
			return
		}
	}
}
pub fn (mut h History) pop_undo() ?HistoryEntry {
	assert h.transaction_depth==0
	if h.undo_stack.len==0 { return none }
	entry:=h.undo_stack.pop()
	h.redo_stack<<entry.clone()
	return entry
}
pub fn (mut h History) remove_from_undo(id Lamport) ?HistoryEntry {
	assert h.transaction_depth==0
	mut index:=h.undo_stack.len-1
	for index>=0 {
		if h.undo_stack[index].transaction.id==id {
			entry:=h.undo_stack[index].clone()
			h.undo_stack.delete(index)
			h.redo_stack<<entry.clone()
			return entry
		}
		index--
	}
	return none
}
pub fn (mut h History) remove_from_undo_until(id Lamport) []HistoryEntry {
	assert h.transaction_depth==0
	mut index:=h.undo_stack.len-1
	for index>=0 && h.undo_stack[index].transaction.id!=id { index-- }
	mut result:=[]HistoryEntry{}
	if index<0 { return result }
	for h.undo_stack.len>index {
		entry:=h.undo_stack.pop()
		h.redo_stack<<entry.clone()
		result<<entry
	}
	return result
}
pub fn (mut h History) forget(id Lamport) ?Transaction {
	assert h.transaction_depth==0
	mut index:=h.undo_stack.len-1
	for index>=0 {
		if h.undo_stack[index].transaction.id==id {
			transaction:=h.undo_stack[index].transaction.clone()
			h.undo_stack.delete(index)
			return transaction
		}
		index--
	}
	index=h.redo_stack.len-1
	for index>=0 {
		if h.redo_stack[index].transaction.id==id {
			transaction:=h.redo_stack[index].transaction.clone()
			h.redo_stack.delete(index)
			return transaction
		}
		index--
	}
	return none
}
pub fn (h &History) transaction(id Lamport) ?&Transaction {
	mut index:=h.undo_stack.len-1
	for index>=0 {
		if h.undo_stack[index].transaction.id==id { return &h.undo_stack[index].transaction }
		index--
	}
	index=h.redo_stack.len-1
	for index>=0 {
		if h.redo_stack[index].transaction.id==id { return &h.redo_stack[index].transaction }
		index--
	}
	return none
}
pub fn (mut h History) transaction_mut(id Lamport) ?&Transaction {
	mut index:=h.undo_stack.len-1
	for index>=0 {
		if h.undo_stack[index].transaction.id==id { return &h.undo_stack[index].transaction }
		index--
	}
	index=h.redo_stack.len-1
	for index>=0 {
		if h.redo_stack[index].transaction.id==id { return &h.redo_stack[index].transaction }
		index--
	}
	return none
}
pub fn (mut h History) merge_transactions(id Lamport,destination Lamport) {
	transaction:=h.forget(id) or { return }
	for i in 0 .. h.undo_stack.len {
		if h.undo_stack[i].transaction.id==destination { h.undo_stack[i].transaction.edit_ids<<transaction.edit_ids;return }
	}
	for i in 0 .. h.redo_stack.len {
		if h.redo_stack[i].transaction.id==destination { h.redo_stack[i].transaction.edit_ids<<transaction.edit_ids;return }
	}
}
pub fn (mut h History) pop_redo() ?HistoryEntry {
	assert h.transaction_depth==0
	if h.redo_stack.len==0 { return none }
	entry:=h.redo_stack.pop()
	h.undo_stack<<entry.clone()
	return entry
}
pub fn (mut h History) remove_from_redo(id Lamport) []HistoryEntry {
	assert h.transaction_depth==0
	mut index:=h.redo_stack.len-1
	for index>=0 && h.redo_stack[index].transaction.id!=id { index-- }
	mut result:=[]HistoryEntry{}
	if index<0 { return result }
	for h.redo_stack.len>index {
		entry:=h.redo_stack.pop()
		h.undo_stack<<entry.clone()
		result<<entry
	}
	return result
}
