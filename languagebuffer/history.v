// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

fn (mut buffer Buffer) history(request HistoryRequest,cx &Context) HistoryResponse {return cx.adapters.text.history(mut buffer.text,request) or{panic(err)}}
pub fn (mut buffer Buffer) subscribe(cx &Context) ?SharedResource {return buffer.history(HistoryRequest{kind:.subscribe},cx).resource}
pub fn (mut buffer Buffer) start_transaction(cx &Context) ?Timestamp {return buffer.start_transaction_at(cx.adapters.now(),cx)}
pub fn (mut buffer Buffer) start_transaction_at(now u64,cx &Context) ?Timestamp {
	buffer.transaction_depth++
	if buffer.was_dirty_before_starting_transaction==none{buffer.was_dirty_before_starting_transaction=buffer.is_dirty()}
	return buffer.history(HistoryRequest{kind:.start,now_us:now},cx).id
}
pub fn (mut buffer Buffer) end_transaction(mut cx Context) ?Timestamp{return buffer.end_transaction_at(cx.adapters.now(),mut cx)}
pub fn (mut buffer Buffer) end_transaction_with_source(source BufferEditSource,mut cx Context) ?Timestamp{return buffer.end_transaction_at_internal(cx.adapters.now(),source,mut cx)}
pub fn (mut buffer Buffer) end_transaction_at(now u64,mut cx Context) ?Timestamp{return buffer.end_transaction_at_internal(now,.user,mut cx)}
fn (mut buffer Buffer) end_transaction_at_internal(now u64,source BufferEditSource,mut cx Context) ?Timestamp {
	assert buffer.transaction_depth>0
	buffer.transaction_depth--
	mut dirty:=false
	if buffer.transaction_depth==0 {dirty=buffer.was_dirty_before_starting_transaction or{panic('missing transaction dirty state')};buffer.was_dirty_before_starting_transaction=none}
	result:=buffer.history(HistoryRequest{kind:.end,now_us:now},&cx)
	if id:=result.id{start:=result.start_version or{panic('text transaction must return its start version')};buffer.did_edit(&start,dirty,source,mut cx);return id}
	return none
}
pub fn (mut buffer Buffer) push_transaction(transaction Transaction,now u64,cx &Context){buffer.history(HistoryRequest{kind:.push,transaction:transaction,now_us:now},cx)}
pub fn (mut buffer Buffer) push_empty_transaction(now u64,cx &Context) Timestamp {return buffer.history(HistoryRequest{kind:.push_empty,now_us:now},cx).id or{panic('text::Buffer.push_empty_transaction returned no id')}}
pub fn (mut buffer Buffer) finalize_last_transaction(cx &Context) ?Transaction {return buffer.history(HistoryRequest{kind:.finalize},cx).transaction}
pub fn (mut buffer Buffer) group_until_transaction(id Timestamp,cx &Context){buffer.history(HistoryRequest{kind:.group,id:id},cx)}
pub fn (mut buffer Buffer) forget_transaction(id Timestamp,cx &Context) ?Transaction {return buffer.history(HistoryRequest{kind:.forget,id:id},cx).transaction}
pub fn (buffer &Buffer) get_transaction(id Timestamp) ?Transaction {for i in 0..buffer.text.transactions.len {if buffer.text.transactions[i].id==id{return buffer.text.transactions[i].clone()}};return none}
pub fn (mut buffer Buffer) merge_transactions(id Timestamp,destination Timestamp,cx &Context){buffer.history(HistoryRequest{kind:.merge,id:id,destination:destination},cx)}
pub fn (mut buffer Buffer) wait_for_edits(ids []Timestamp,cx &Context) ?SharedResource{return buffer.history(HistoryRequest{kind:.wait_edits,edit_ids:ids},cx).resource}
pub fn (mut buffer Buffer) wait_for_anchors(anchors []Anchor,cx &Context) ?SharedResource{return buffer.history(HistoryRequest{kind:.wait_anchors,anchors:anchors},cx).resource}
pub fn (mut buffer Buffer) wait_for_version(version Version,cx &Context) ?SharedResource{return buffer.history(HistoryRequest{kind:.wait_version,version:version},cx).resource}
pub fn (mut buffer Buffer) give_up_waiting(cx &Context){buffer.history(HistoryRequest{kind:.give_up},cx)}
pub fn (mut buffer Buffer) wait_for_autoindent_applied() ?CompletionReceiver {if buffer.autoindent_requests.len==0{return none};sender,receiver:=completion_channel();buffer.wait_for_autoindent_txs<<sender;return receiver}

pub fn (mut buffer Buffer) undo(mut cx Context) ?Timestamp{return buffer.undo_redo(.undo,mut cx)}
pub fn (mut buffer Buffer) redo(mut cx Context) ?Timestamp{return buffer.undo_redo(.redo,mut cx)}
fn (mut buffer Buffer) undo_redo(kind HistoryKind,mut cx Context) ?Timestamp {
	dirty:=buffer.is_dirty();version:=buffer.text.snapshot.version.clone()
	result:=buffer.history(HistoryRequest{kind:kind},&cx)
	if id:=result.id {
		for i in 0..result.operations.len{buffer.send_operation(Operation{kind:.buffer,text:result.operations[i].clone()},true,mut cx)}
		buffer.did_edit(&version,dirty,.user,mut cx)
		buffer.restore_encoding_for_transaction(Timestamp{value:id.value,replica_id:id.replica_id},dirty)
		return id
	}
	return none
}
pub fn (mut buffer Buffer) undo_transaction(id Timestamp,mut cx Context) bool{return buffer.undo_redo_to(.undo_transaction,id,mut cx)}
pub fn (mut buffer Buffer) undo_to_transaction(id Timestamp,mut cx Context) bool{return buffer.undo_redo_to(.undo_to,id,mut cx)}
pub fn (mut buffer Buffer) redo_to_transaction(id Timestamp,mut cx Context) bool{return buffer.undo_redo_to(.redo_to,id,mut cx)}
fn (mut buffer Buffer) undo_redo_to(kind HistoryKind,id Timestamp,mut cx Context) bool {
	dirty:=buffer.is_dirty();version:=buffer.text.snapshot.version.clone()
	result:=buffer.history(HistoryRequest{kind:kind,id:id},&cx)
	changed:=result.operations.len>0
	for i in 0..result.operations.len{buffer.send_operation(Operation{kind:.buffer,text:result.operations[i].clone()},true,mut cx)}
	if changed{buffer.did_edit(&version,dirty,.user,mut cx)}
	return changed
}
pub fn (mut buffer Buffer) undo_operations(counts []UndoCount,mut cx Context){
	dirty:=buffer.is_dirty();version:=buffer.text.snapshot.version.clone()
	result:=buffer.history(HistoryRequest{kind:.undo_operations,undo_counts:counts},&cx)
	for i in 0..result.operations.len{buffer.send_operation(Operation{kind:.buffer,text:result.operations[i].clone()},true,mut cx)}
	buffer.did_edit(&version,dirty,.user,mut cx)
}
fn timestamp_key(timestamp Timestamp) string{return '${timestamp.replica_id}:${timestamp.value}'}
fn (mut buffer Buffer) restore_encoding_for_transaction(id Timestamp,was_dirty bool){
	key:=timestamp_key(id)
	if previous:=buffer.reload_with_encoding_txns[key] {
		current:=EncodingState{encoding:buffer.encoding_value.clone(),has_bom:buffer.bom}
		buffer.encoding_value=previous.encoding.clone();buffer.bom=previous.has_bom
		if !was_dirty{buffer.saved_version_value=buffer.text.snapshot.version.clone()}
		buffer.reload_with_encoding_txns[key]=current
	}
}
