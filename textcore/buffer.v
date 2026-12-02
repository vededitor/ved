// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

import sync.arc
import time

pub struct Buffer implements Owned, Drop {
pub mut:
	state BufferSnapshot @[required]
	history History @[required]
	clock Lamport
	deferred_ops []Operation
	deferred_replicas []u16
	waiters []WaitRegistration
	subscription_host SubscriptionHost = empty_subscription_host()
	subscription_count int
}
pub fn new_buffer(replica u16,id BufferId,base_text string) Buffer {
	ending:=detect_line_ending(&base_text)
	return new_normalized(replica,id,ending,rope(normalize_cow(base_text)))
}
pub fn new_normalized(replica u16,id BufferId,ending LineEnding,normalized Rope) Buffer {
	mut clock:=lamport(replica)
	mut version:=Global{}
	mut fragments:=[]Fragment{}
	mut slices:=[]InsertionSlice{}
	if !normalized.is_empty() {
		timestamp:=lamport(local_replica)
		clock.observe(timestamp)
		version.observe(timestamp)
		mut offset:=u32(0)
		next:=locator_max()
		push_fragments_for_insertion(&normalized.data,timestamp,mut offset,mut fragments,mut slices,&next,timestamp)
		// The base text predates user edits; its fragments are not edit slices.
		slices.clear()
	}
	visible:=normalized.clone()
	return Buffer{state:BufferSnapshot{remote:id,replica:replica,line_ending:ending,version:version,
		tree:arc.new(FragmentTree{items:fragments}),visible:visible,deleted:rope('')},
		history:history(normalized),clock:clock}
}
pub fn (mut b Buffer) drop() {
	b.give_up_waiting()
	// V's custom Drop replaces recursive field cleanup. Release every owning
	// field after cancelling the sender side of outstanding wait tickets.
	drop_owned(b.state)
	drop_owned(b.history)
	drop_owned(b.deferred_ops)
	drop_owned(b.deferred_replicas)
	drop_owned(b.waiters)
	drop_owned(b.subscription_host)
}
pub fn (b &Buffer) version() Global { return b.state.version.clone() }
pub fn (b &Buffer) snapshot() &BufferSnapshot { return &b.state }
pub fn (b &Buffer) deref() &BufferSnapshot { return &b.state }
pub fn (b Buffer) into_snapshot() BufferSnapshot { return b.state.clone() }
pub fn (b &Buffer) branch() Buffer {
	return Buffer{state:b.state.clone(),history:history(b.history.base_text.clone()),clock:lamport(local_branch_replica)}
}
pub fn (b &Buffer) replica_id() u16 { return b.clock.replica_id }
pub fn (b &Buffer) remote_id() BufferId { return b.state.remote }
pub fn (b &Buffer) deferred_ops_len() int { return b.deferred_ops.len }
pub fn (b &Buffer) has_deferred_ops() bool { return b.deferred_ops.len>0 }
pub fn (b &Buffer) transaction_group_interval() i64 { return b.history.group_interval }
pub fn (mut b Buffer) set_group_interval(ns i64) { b.history.group_interval=ns }
pub fn (mut b Buffer) set_line_ending(ending LineEnding) { b.state.line_ending=ending }
pub fn (b &Buffer) base_text() &Rope { return &b.history.base_text }
pub fn (b &Buffer) operations() &[]Operation { return &b.history.operations }
pub fn (b &Buffer) peek_undo_stack() ?&HistoryEntry {
	if b.history.undo_stack.len==0 { return none }
	return &b.history.undo_stack[b.history.undo_stack.len-1]
}
pub fn (b &Buffer) peek_redo_stack() ?&HistoryEntry {
	if b.history.redo_stack.len==0 { return none }
	return &b.history.redo_stack[b.history.redo_stack.len-1]
}
pub fn (mut b Buffer) start_transaction() ?Lamport { return b.start_transaction_at(time.sys_mono_now()) }
pub fn (mut b Buffer) start_transaction_at(now i64) ?Lamport {
	version:=b.version()
	return b.history.start_transaction(version,now,mut b.clock)
}
pub struct EndTransaction implements Owned {
pub:
	id Lamport
	since Global
}
pub fn (mut b Buffer) end_transaction() ?EndTransaction { return b.end_transaction_at(time.sys_mono_now()) }
pub fn (mut b Buffer) end_transaction_at(now i64) ?EndTransaction {
	entry:=b.history.end_transaction(now) or { return none }
	id:=b.history.group() or { return none }
	return EndTransaction{id:id,since:entry.transaction.start.clone()}
}
pub fn (mut b Buffer) finalize_last_transaction() ?&Transaction { return b.history.finalize_last_transaction() }
pub fn (mut b Buffer) group_until_transaction(id Lamport) { b.history.group_until(id) }
pub fn (mut b Buffer) push_transaction(transaction Transaction,now i64) { b.history.push_transaction(transaction,now) }
pub fn (mut b Buffer) push_empty_transaction(now i64) Lamport {
	version:=b.version()
	return b.history.push_empty_transaction(version,now,mut b.clock)
}
pub fn (mut b Buffer) forget_transaction(id Lamport) ?Transaction { return b.history.forget(id) }
pub fn (b &Buffer) get_transaction(id Lamport) ?&Transaction { return b.history.transaction(id) }
pub fn (mut b Buffer) merge_transactions(id Lamport,destination Lamport) { b.history.merge_transactions(id,destination) }

pub fn (mut b Buffer) edit(edits []InputEdit) Operation {
	b.start_transaction() or {}
	timestamp:=b.clock.tick()
	edit:=b.apply_local_edit(edits,timestamp)
	op:=Operation{kind:.edit,edit:edit}
	b.history.push(op.clone())
	b.history.push_undo(op.timestamp())
	b.state.version.observe(op.timestamp())
	b.end_transaction() or {}
	return op
}
pub fn (mut b Buffer) apply_local_edit(edits []InputEdit,timestamp Lamport) EditOperation {
	op,patch:=b.state.apply_edit_internal(edits,timestamp)
	b.publish(&patch)
	return op
}
pub fn (mut b Buffer) apply_remote_edit(version &Global,ranges &[]Range,texts &[]SharedText,timestamp Lamport) {
	patch:=b.state.apply_remote_edit(version,ranges,texts,timestamp)
	b.publish(&patch)
}
pub fn (mut b Buffer) apply_undo(undo &UndoOperation) {
	patch:=b.state.apply_undo(undo)
	b.publish(&patch)
}
pub fn (b &Buffer) can_apply_op(op &Operation) bool {
	return op.replica_id() !in b.deferred_replicas && b.state.version.observed_all(op.version())
}
fn insert_deferred(mut queue []Operation,op Operation) {
	timestamp:=op.timestamp()
	for i in 0 .. queue.len {
		if queue[i].timestamp()==timestamp { queue[i]=op;return }
		if queue[i].timestamp().compare(timestamp)>0 { queue.insert(i,op);return }
	}
	queue<<op
}
pub fn (mut b Buffer) apply_ops(ops []Operation) {
	for op in ops {
		b.history.push(op.clone())
		if b.can_apply_op(&op) { b.apply_op(op.clone()) }
		else {
			if op.replica_id() !in b.deferred_replicas { b.deferred_replicas<<op.replica_id() }
			insert_deferred(mut b.deferred_ops,op.clone())
		}
	}
	b.flush_deferred_ops()
}
pub fn (mut b Buffer) flush_deferred_ops() {
	b.deferred_replicas.clear()
	mut pending:=[]Operation{}
	for op in b.deferred_ops { pending<<op.clone() }
	b.deferred_ops.clear()
	for op in pending {
		if b.can_apply_op(&op) { b.apply_op(op.clone()) }
		else {
			if op.replica_id() !in b.deferred_replicas { b.deferred_replicas<<op.replica_id() }
			insert_deferred(mut b.deferred_ops,op.clone())
		}
	}
}
pub fn (mut b Buffer) apply_op(op Operation) {
	timestamp:=op.timestamp()
	if !b.state.version.observed(timestamp) {
		if op.kind==.edit { b.apply_remote_edit(&op.edit.version,&op.edit.ranges,&op.edit.new_text,timestamp) }
		else { b.apply_undo(&op.undo) }
		b.state.version.observe(timestamp)
		b.clock.observe(timestamp)
		if op.kind==.edit { b.resolve_edit(timestamp) }
	}
	b.resolve_versions()
}
pub fn (mut b Buffer) undo_or_redo(transaction Transaction) Operation {
	mut counts:=[]UndoCount{}
	for id in transaction.edit_ids {
		count:=undo_count(&b.state.undo_map,id)
		counts<<UndoCount{edit_id:id,count:if count==~u32(0) { count } else { count+1 }}
	}
	op:=b.undo_operations(counts)
	b.history.push(op.clone())
	return op
}
pub fn (mut b Buffer) undo_operations(counts []UndoCount) Operation {
	timestamp:=b.clock.tick()
	version:=b.version()
	undo:=UndoOperation{timestamp:timestamp,version:version,counts:counts}
	// The patch uses the pre-undo version; observing the undo before building
	// that patch would incorrectly compare the new visibility against itself.
	b.apply_undo(&undo)
	b.state.version.observe(timestamp)
	return Operation{kind:.undo,undo:undo}
}
pub struct TransactionOperation implements Owned {
pub:
	id Lamport
	operation Operation
}
pub fn (mut b Buffer) undo() ?TransactionOperation {
	entry:=b.history.pop_undo() or { return none }
	id:=entry.transaction.id
	op:=b.undo_or_redo(entry.transaction.clone())
	return TransactionOperation{id:id,operation:op}
}
pub fn (mut b Buffer) undo_transaction(id Lamport) ?Operation {
	entry:=b.history.remove_from_undo(id) or { return none }
	return b.undo_or_redo(entry.transaction.clone())
}
pub fn (mut b Buffer) undo_to_transaction(id Lamport) []Operation {
	entries:=b.history.remove_from_undo_until(id)
	mut result:=[]Operation{}
	for entry in entries { result<<b.undo_or_redo(entry.transaction.clone()) }
	return result
}
pub fn (mut b Buffer) redo() ?TransactionOperation {
	entry:=b.history.pop_redo() or { return none }
	id:=entry.transaction.id
	op:=b.undo_or_redo(entry.transaction.clone())
	return TransactionOperation{id:id,operation:op}
}
pub fn (mut b Buffer) redo_to_transaction(id Lamport) []Operation {
	entries:=b.history.remove_from_redo(id)
	mut result:=[]Operation{}
	for entry in entries { result<<b.undo_or_redo(entry.transaction.clone()) }
	return result
}
pub fn (b &Buffer) fragment_ids_for_edits(ids &[]Lamport) []Locator { return b.state.fragment_ids_for_edits(ids) }
pub fn (b &Buffer) edited_ranges_for_edit_ids(ids &[]Lamport) []Range {
	locators:=b.fragment_ids_for_edits(ids)
	mut result:=[]Range{}
	mut offset:=0
	for fragment in b.state.tree.get().items {
		end:=offset+if fragment.visible { int(fragment.len) } else { 0 }
		mut affected:=false
		for locator in locators { if fragment.id.compare(&locator)==0 { affected=true;break } }
		if affected {
			if result.len>0 && result[result.len-1].end==offset { result[result.len-1].end=end }
			else { result<<Range{offset,end} }
		}
		offset=end
	}
	return result
}
pub fn (b &Buffer) edited_ranges_for_transaction(transaction &Transaction) []Range { return b.edited_ranges_for_edit_ids(&transaction.edit_ids) }
pub fn (b &Buffer) edited_ranges_for_transaction_id(id Lamport) []Range {
	transaction:=b.history.transaction(id) or { return []Range{} }
	return b.edited_ranges_for_transaction(transaction)
}
pub fn (b &Buffer) edited_summary_ranges_for_transaction(transaction &Transaction) []SummaryRange {
	mut result:=[]SummaryRange{}
	for range in b.edited_ranges_for_transaction(transaction) {
		result<<SummaryRange{b.state.text_summary_for_range(Range{0,range.start}),b.state.text_summary_for_range(Range{0,range.end})}
	}
	return result
}
pub fn (mut b Buffer) snapshot_with_edits(edits []InputEdit) EditedBufferSnapshot {
	mut snapshot:=b.state.clone()
	base_version:=b.version()
	did_edit:=edits.len>0
	if did_edit {
		timestamp:=b.clock.tick()
		snapshot.apply_edit_internal(edits,timestamp)
		snapshot.version.observe(timestamp)
	}
	return EditedBufferSnapshot{base_version:base_version,snapshot:snapshot,did_edit:did_edit}
}
pub fn (mut b Buffer) fast_forward(edited EditedBufferSnapshot) {
	if b.state.version.changed_since(&edited.base_version) { panic('buffer cannot be fast-forwarded') }
	b.state=edited.snapshot.clone()
	for i,value in b.state.version.values { b.clock.observe(Lamport{value:value,replica_id:u16(i)}) }
}

pub struct WaitTicket implements Owned {
	status arc.Atomic[int] @[required]
	error_text string
}
pub struct WaitRegistration implements Owned {
	status arc.Atomic[int] @[required]
	ids []Lamport
	version Global
	version_wait bool
}
pub fn (ticket &WaitTicket) result() !bool {
	state:=ticket.status.load()
	if state==2 { return error(ticket.error_text.clone()) }
	return state==1
}
pub fn (mut b Buffer) wait_for_edits(ids []Lamport) WaitTicket { return b.wait_for_ids(ids,'gave up waiting for edits') }
fn (mut b Buffer) wait_for_ids(ids []Lamport,message string) WaitTicket {
	mut pending:=[]Lamport{}
	for id in ids { if !b.state.version.observed(id) { pending<<id } }
	status:=arc.new_atomic(if pending.len==0 { 1 } else { 0 })
	if pending.len>0 { b.waiters<<WaitRegistration{status:status.clone(),ids:pending} }
	return WaitTicket{status:status,error_text:message}
}
pub fn (mut b Buffer) wait_for_anchors(anchors []Anchor) WaitTicket {
	mut ids:=[]Lamport{}
	for anchor in anchors { if !anchor.is_min() && !anchor.is_max() { ids<<anchor.timestamp } }
	return b.wait_for_ids(ids,'gave up waiting for anchors')
}
pub fn (mut b Buffer) wait_for_version(version Global) WaitTicket {
	done:=b.state.version.observed_all(&version)
	status:=arc.new_atomic(if done { 1 } else { 0 })
	if !done { b.waiters<<WaitRegistration{status:status.clone(),version:version,version_wait:true} }
	return WaitTicket{status:status,error_text:'gave up waiting for version'}
}
pub fn (mut b Buffer) give_up_waiting() {
	for waiter in b.waiters { if waiter.status.load()==0 { waiter.status.store(2) } }
	b.waiters.clear()
}
pub fn (mut b Buffer) resolve_edit(id Lamport) {
	for i in 0 .. b.waiters.len {
		if b.waiters[i].version_wait { continue }
		mut pending:=[]Lamport{}
		for expected in b.waiters[i].ids { if expected!=id { pending<<expected } }
		b.waiters[i].ids=pending
		if b.waiters[i].ids.len==0 { b.waiters[i].status.store(1) }
	}
	b.remove_completed_waiters()
}
fn (mut b Buffer) resolve_versions() {
	for waiter in b.waiters {
		if waiter.version_wait && b.state.version.observed_all(&waiter.version) { waiter.status.store(1) }
	}
	b.remove_completed_waiters()
}
fn (mut b Buffer) remove_completed_waiters() {
	mut i:=b.waiters.len-1
	for i>=0 { if b.waiters[i].status.load()!=0 { b.waiters.delete(i) };i-- }
}
