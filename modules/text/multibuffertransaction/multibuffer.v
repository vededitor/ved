// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffertransaction

pub struct MultiBuffer implements Owned, Drop {
mut:
	history   History
	buffers   []BufferSlot
	singleton ?u64
}

pub fn multi_buffer(buffers []BufferSlot, singleton ?u64) MultiBuffer {
	for i in 0 .. buffers.len {
		for j in 0 .. i {
			assert buffers[i].buffer_id != buffers[j].buffer_id
		}
	}
	if id := singleton {
		assert buffers.any(it.buffer_id == id)
	}
	return MultiBuffer{ history: default_history(), buffers: buffers, singleton: singleton }
}

fn (mut buffer MultiBuffer) drop() {
	buffer.history.drop()
	for buffer.buffers.len > 0 {
		slot := buffer.buffers.pop()
		drop_owned(slot)
	}
	unsafe { buffer.buffers.free() }
}

pub fn (buffer &MultiBuffer) history_snapshot() History { return buffer.history.clone() }

fn (buffer &MultiBuffer) buffer_index(id u64) ?int {
	for i in 0 .. buffer.buffers.len { if buffer.buffers[i].buffer_id == id { return i } }
	return none
}

fn (buffer &MultiBuffer) singleton_index() ?int {
	id := buffer.singleton?
	return buffer.buffer_index(id)
}

pub fn (mut buffer MultiBuffer) start_transaction(mut cx Context) ?TransactionId {
	now := cx.now()
	return buffer.start_transaction_at(now, mut cx)
}

pub fn (mut buffer MultiBuffer) start_transaction_at(now Instant, mut cx Context) ?TransactionId {
	if i := buffer.singleton_index() { return cx.start(&buffer.buffers[i].buffer, now) }
	for i in 0 .. buffer.buffers.len { cx.start(&buffer.buffers[i].buffer, now) }
	return buffer.history.start_transaction(now)
}

pub fn (buffer &MultiBuffer) last_transaction_id(mut cx Context) ?TransactionId {
	if i := buffer.singleton_index() { return cx.peek_undo(&buffer.buffers[i].buffer) }
	if buffer.history.undo_stack.len == 0 { return none }
	return buffer.history.undo_stack[buffer.history.undo_stack.len - 1].id
}

pub fn (mut buffer MultiBuffer) end_transaction(mut cx Context) ?TransactionId {
	now := cx.now()
	return buffer.end_transaction_at(now, mut cx)
}

pub fn (mut buffer MultiBuffer) end_transaction_with_source(source BufferEditSource, mut cx Context) ?TransactionId {
	now := cx.now()
	if i := buffer.singleton_index() {
		return cx.end_with_source(&buffer.buffers[i].buffer, source)
	}
	mut transactions := transaction_set()
	for i in 0 .. buffer.buffers.len {
		native := &buffer.buffers[i].buffer
		if id := cx.end_with_source(native, source) {
			transactions.insert(cx.remote_id(native), id)
		}
	}
	if buffer.history.end_transaction(now, transactions) {
		return buffer.history.group() or { panic('called Option::unwrap() on a None value') }
	}
	return none
}

pub fn (mut buffer MultiBuffer) end_transaction_at(now Instant, mut cx Context) ?TransactionId {
	if i := buffer.singleton_index() { return cx.end_at(&buffer.buffers[i].buffer, now) }
	mut transactions := transaction_set()
	for i in 0 .. buffer.buffers.len {
		native := &buffer.buffers[i].buffer
		if id := cx.end_at(native, now) { transactions.insert(cx.remote_id(native), id) }
	}
	if buffer.history.end_transaction(now, transactions) {
		return buffer.history.group() or { panic('called Option::unwrap() on a None value') }
	}
	return none
}

pub fn (buffer &MultiBuffer) edited_ranges_for_transaction(id TransactionId, mut cx Context) RangeList {
	mut transaction := buffer.history.transaction(id) or { return ranges([]OffsetRange{}) }
	mut snapshot := cx.read_snapshot(buffer)
	mut anchors := Anchors{}
	anchors.values.flags.set(.noslices)
	for buffer_id, native_transaction in transaction.buffer_transactions.values {
		index := buffer.buffer_index(buffer_id) or { continue }
		excerpt := cx.first_excerpt(&snapshot, buffer_id) or { continue }
		native := &buffer.buffers[index].buffer
		collect_buffer_anchors(mut anchors, excerpt.path_key_index, native, native_transaction, mut cx)
	}
	sort_anchors(mut anchors, &snapshot, mut cx)
	mut summaries := cx.summaries_for_anchors(&snapshot, &anchors.values)
	mut result := []OffsetRange{cap: summaries.values.len / 2}
	for i in 0 .. summaries.values.len / 2 {
		result << OffsetRange{summaries.values[i * 2], summaries.values[i * 2 + 1]}
	}
	summaries.drop()
	anchors.drop()
	snapshot.drop()
	transaction.drop()
	return ranges(result)
}

fn collect_buffer_anchors(mut anchors Anchors, path_key_index u64, native &Resource, transaction TransactionId, mut cx Context) {
	mut snapshot := cx.buffer_snapshot(native)
	mut edited := cx.edited_ranges(native, transaction)
	for i in 0 .. edited.values.len {
		range := edited.values[i]
		anchors.values << Anchor{path_key_index, cx.anchor_at(&snapshot, range.start, .left)}
		anchors.values << Anchor{path_key_index, cx.anchor_at(&snapshot, range.end, .right)}
	}
	edited.drop()
	snapshot.drop()
}

fn sift_down(mut anchors Anchors, start int, end int, snapshot &Resource, mut cx Context) {
	mut root := start
	for root * 2 + 1 < end {
		mut child := root * 2 + 1
		if child + 1 < end && cx.compare_anchors(snapshot, anchors.values[child], anchors.values[child + 1]) == .less {
			child++
		}
		if cx.compare_anchors(snapshot, anchors.values[root], anchors.values[child]) != .less {
			return
		}
		temporary := anchors.values[root]
		anchors.values[root] = anchors.values[child]
		anchors.values[child] = temporary
		root = child
	}
}

fn sort_anchors(mut anchors Anchors, snapshot &Resource, mut cx Context) {
	len := anchors.values.len
	for start := len / 2 - 1; start >= 0; start-- {
		sift_down(mut anchors, start, len, snapshot, mut cx)
	}
	for end := len - 1; end > 0; end-- {
		temporary := anchors.values[0]
		anchors.values[0] = anchors.values[end]
		anchors.values[end] = temporary
		sift_down(mut anchors, 0, end, snapshot, mut cx)
	}
}

pub fn (mut buffer MultiBuffer) merge_transactions(id TransactionId, destination_id TransactionId, mut cx Context) {
	if i := buffer.singleton_index() {
		cx.merge(&buffer.buffers[i].buffer, id, destination_id)
		return
	}
	transaction := buffer.history.forget(id) or { return }
	location := buffer.history.transaction_mut(destination_id) or { return }
	mut destination := buffer.history.at(location)
	for buffer_id, native_transaction in transaction.buffer_transactions.values {
		if destination_native := destination.buffer_transactions.get(buffer_id) {
			if i := buffer.buffer_index(buffer_id) {
				cx.merge(&buffer.buffers[i].buffer, native_transaction, destination_native)
			}
		} else {
			destination.buffer_transactions.insert(buffer_id, native_transaction)
		}
	}
}

pub fn (mut buffer MultiBuffer) finalize_last_transaction(mut cx Context) {
	buffer.history.finalize_last_transaction()
	for i in 0 .. buffer.buffers.len { cx.finalize(&buffer.buffers[i].buffer) }
}

pub fn (mut buffer MultiBuffer) push_transaction(input &Inputs, mut cx Context) {
	now := cx.now()
	buffer.history.push_transaction(input, now, mut cx)
	buffer.history.finalize_last_transaction()
}

pub fn (mut buffer MultiBuffer) group_until_transaction(id TransactionId, mut cx Context) {
	if i := buffer.singleton_index() {
		cx.group_until(&buffer.buffers[i].buffer, id)
	} else {
		buffer.history.group_until(id)
	}
}

pub fn (mut buffer MultiBuffer) undo(mut cx Context) ?TransactionId {
	mut result := ?TransactionId(none)
	if i := buffer.singleton_index() {
		result = cx.undo(&buffer.buffers[i].buffer)
	} else {
		for {
			location := buffer.history.pop_undo() or { break }
			mut transaction := buffer.history.at(location)
			mut undone := false
			for buffer_id, undo_to in transaction.buffer_transactions.values {
				if i := buffer.buffer_index(buffer_id) {
					native := &buffer.buffers[i].buffer
					if top := cx.peek_undo(native) {
						transaction.buffer_transactions.insert(buffer_id, top)
					}
					changed := cx.undo_to(native, undo_to)
					undone = undone || changed
				}
			}
			if undone {
				result = transaction.id
				break
			}
		}
	}
	if id := result { cx.emit_transaction_undone(id) }
	return result
}

pub fn (mut buffer MultiBuffer) redo(mut cx Context) ?TransactionId {
	if i := buffer.singleton_index() { return cx.redo(&buffer.buffers[i].buffer) }
	for {
		location := buffer.history.pop_redo() or { break }
		mut transaction := buffer.history.at(location)
		mut redone := false
		for buffer_id, redo_to in transaction.buffer_transactions.values {
			if i := buffer.buffer_index(buffer_id) {
				native := &buffer.buffers[i].buffer
				if top := cx.peek_redo(native) {
					transaction.buffer_transactions.insert(buffer_id, top)
				}
				changed := cx.redo_to(native, redo_to)
				redone = redone || changed
			}
		}
		if redone { return transaction.id }
	}
	return none
}

pub fn (mut buffer MultiBuffer) undo_transaction(id TransactionId, mut cx Context) {
	if i := buffer.singleton_index() {
		cx.undo_transaction(&buffer.buffers[i].buffer, id)
		return
	}
	location := buffer.history.remove_from_undo(id) or { return }
	transaction := buffer.history.at(location)
	for buffer_id, native_transaction in transaction.buffer_transactions.values {
		if i := buffer.buffer_index(buffer_id) {
			cx.undo_transaction(&buffer.buffers[i].buffer, native_transaction)
		}
	}
}

pub fn (mut buffer MultiBuffer) forget_transaction(id TransactionId, mut cx Context) {
	if i := buffer.singleton_index() {
		cx.forget(&buffer.buffers[i].buffer, id)
		return
	}
	transaction := buffer.history.forget(id) or { return }
	for buffer_id, native_transaction in transaction.buffer_transactions.values {
		if i := buffer.buffer_index(buffer_id) {
			cx.forget(&buffer.buffers[i].buffer, native_transaction)
		}
	}
}
