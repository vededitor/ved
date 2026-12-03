// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

import time
import sync.arc

pub struct Buffer implements Drop {
pub mut:
	snapshot_value BufferSnapshot
	history        History
	lamport_clock  Lamport
mut:
	deferred_ops      []Operation
	deferred_replicas []u16
	edit_resolvers    []EditResolver
	version_resolvers []VersionResolver
	subscriptions     []arc.Weak[SubscriptionCore]
	dropped           bool
}

pub fn Buffer.new(replica_id u16, remote_id BufferId, base_text string) Buffer {
	ending := LineEnding.detect(&base_text)
	return Buffer.new_normalized(replica_id, remote_id, ending, normalize_text(&base_text))
}

pub fn Buffer.new_normalized(replica_id u16, remote_id BufferId, ending LineEnding, normalized string) Buffer {
	assert remote_id.value != 0
	mut snapshot := BufferSnapshot{ remote_id_value: remote_id, replica_id_value: replica_id, line_ending_value: ending }
	mut clock := Lamport.new(replica_id)
	if normalized.len > 0 {
		stamp := Lamport.new(0)
		clock.observe(stamp)
		snapshot.version_value.observe(stamp)
		mut offset := u32(0)
		mut initial_slices := []InsertionSlice{}
		end := locator_max()
		offset = push_fragments_for_insertion(&normalized, stamp, offset, mut snapshot.fragments, mut initial_slices, &end, stamp)
		_ = offset
	}
	snapshot.rebuild_text_and_insertions()
	return Buffer{ snapshot_value: snapshot, history: History.new(normalized), lamport_clock: clock }
}

pub fn (b &Buffer) version() Global { return b.snapshot_value.version_value.clone() }

pub fn (b &Buffer) snapshot() BufferSnapshot { return b.snapshot_value.clone() }

pub fn (b Buffer) into_snapshot() BufferSnapshot {
	// A custom destructor owns every remaining field. Retain an independent
	// snapshot before consuming the buffer so history and waiters are released.
	defer { drop_owned(b) }
	return b.snapshot_value.clone()
}

pub fn (b &Buffer) deref() BufferSnapshot { return b.snapshot_value.clone() }

pub fn (b &Buffer) branch() Buffer {
	return Buffer{ snapshot_value: b.snapshot_value.clone(), history: History.new(b.history.base_text.clone()), lamport_clock: Lamport.new(3) }
}

pub fn (b &Buffer) replica_id() u16 { return b.lamport_clock.replica_id }

pub fn (b &Buffer) remote_id() BufferId { return b.snapshot_value.remote_id_value }

pub fn (b &Buffer) deferred_ops_len() int { return b.deferred_ops.len }

pub fn (b &Buffer) transaction_group_interval() i64 { return b.history.group_interval }

pub fn (mut b Buffer) edit(edits []TextEdit) Operation {
	b.start_transaction()
	stamp := b.lamport_clock.tick()
	op := edit_operation(b.apply_local_edit(edits, stamp))
	b.history.push(op.clone())
	b.history.push_undo(stamp)
	b.snapshot_value.version_value.observe(stamp)
	b.end_transaction()
	return op
}

pub fn (mut b Buffer) apply_local_edit(edits []TextEdit, timestamp Lamport) EditOperation {
	op, patch := b.snapshot_value.apply_edit_internal(edits, timestamp)
	b.publish(patch)
	return op
}

pub fn (mut b Buffer) set_line_ending(ending LineEnding) {
	b.snapshot_value.line_ending_value = ending
}

pub fn (mut b Buffer) apply_ops(operations []Operation) {
	defer { drop_owned(operations) }
	for i in 0 .. operations.len {
		operation := &operations[i]
		b.history.push(operation.clone())
		if b.can_apply_op(operation) {
			b.apply_op(operation.clone())
		} else {
			replica := operation.replica_id()
			if replica !in b.deferred_replicas { b.deferred_replicas << replica }
			b.deferred_ops << operation.clone()
		}
	}
	b.flush_deferred_ops()
}

pub fn (mut b Buffer) apply_op(op Operation) {
	defer { drop_owned(op) }
	stamp := op.timestamp()
	if !b.snapshot_value.version_value.observed(stamp) {
		if op.kind == .edit {
			b.apply_remote_edit(&op.edit.version, &op.edit.ranges, &op.edit.new_text, stamp)
			b.snapshot_value.version_value.observe(stamp)
			b.lamport_clock.observe(stamp)
			b.resolve_edit(stamp)
		} else {
			b.apply_undo(&op.undo)
			b.snapshot_value.version_value.observe(stamp)
			b.lamport_clock.observe(stamp)
		}
	}
	for i := b.version_resolvers.len - 1; i >= 0; i-- {
		if b.snapshot_value.version_value.observed_all(&b.version_resolvers[i].version) {
			b.version_resolvers[i].sender.resolve()
			b.version_resolvers.delete(i)
		}
	}
}

// text.rs adapted L988-L989
// Advance the ordered fragment cursor to the first fragment crossing the range start, preserving intervening fragments. Versioned coordinates include only insertions observed by the source version.
// end text.rs adapted
// text.rs adapted L991-L992
// When a fragment has already been split, copy its remaining suffix and then advance the original cursor. The retained suffix keeps its insertion offset and locator.
// end text.rs adapted
// text.rs adapted L1013-L1013
// Consume a non-concurrent fragment ending at the insertion boundary before considering simultaneous insertions at that same old offset.
// end text.rs adapted
// text.rs adapted L1027-L1028
// Concurrent insertions with a larger Lamport timestamp precede this insertion. Ordering uses timestamp value and replica ID so delivery order cannot change the resulting text.
// end text.rs adapted
// text.rs adapted L1041-L1041
// Preserve the current fragment prefix before the range; give the split prefix a locator between the preceding output and the original fragment.
// end text.rs adapted
// text.rs adapted L1054-L1054
// Insert the new payload before existing fragments in the edited range. Carry one insertion offset across every replacement range in the operation.
// end text.rs adapted
// text.rs adapted L1081-L1082
// Visit every fragment intersecting the deleted range. Only fragments observed and visible in the edit source version receive the deletion; concurrent insertions remain intact.
// end text.rs adapted
// text.rs adapted L1122-L1123
// After the last replacement, preserve a partially consumed fragment suffix before copying the remaining unchanged fragments.
// end text.rs adapted
pub fn (mut b Buffer) apply_remote_edit(version &Global, ranges &[]Range[int], texts &[]SharedText, timestamp Lamport) {
	before := b.snapshot_value.version_value.clone()
	b.snapshot_value.apply_remote_edit(version, ranges, texts, timestamp)
	changes := b.snapshot_value.diff_fragments(&before, anchor_min(b.remote_id()), anchor_max(b.remote_id()))
	mut patch := []Edit[int]{}
	for item in changes { patch << item.edit }
	b.publish(patch)
}

// text.rs adapted L1156-L1156
// Find insertion slices affected by the requested edit IDs and resolve their current overlapping fragments; split descendants retain the same insertion identity.
// end text.rs adapted
// text.rs adapted L1189-L1189
// Resolve insertion slices against the current fragment index and return locator order. Each matching fragment appears once even if affected slices overlap.
// end text.rs adapted
pub fn (b &Buffer) fragment_ids_for_edits(ids &[]Lamport) []Locator {
	return b.snapshot_value.fragment_ids_for_edits(ids)
}

pub fn (mut b Buffer) apply_undo(undo &UndoOperation) {
	patch := b.snapshot_value.apply_undo(undo)
	b.publish(patch)
}

pub fn (mut b Buffer) flush_deferred_ops() {
	b.deferred_replicas.clear()
	mut pending := b.deferred_ops.clone()
	b.deferred_ops.clear()
	pending.sort_with_compare(fn (a &Operation, c &Operation) int {
		return a.timestamp().cmp(c.timestamp())
	})
	ordered := pending
	defer { drop_owned(ordered) }
	for i in 0 .. ordered.len {
		operation := &ordered[i]
		if b.can_apply_op(operation) {
			b.apply_op(operation.clone())
		} else {
			replica := operation.replica_id()
			if replica !in b.deferred_replicas { b.deferred_replicas << replica }
			b.deferred_ops << operation.clone()
		}
	}
}

pub fn (b &Buffer) can_apply_op(op &Operation) bool {
	if op.replica_id() in b.deferred_replicas { return false }
	version := op.dependency_version()
	return b.snapshot_value.version_value.observed_all(&version)
}

pub fn (b &Buffer) has_deferred_ops() bool { return b.deferred_ops.len != 0 }

pub fn (b &Buffer) peek_undo_stack() ?HistoryEntry {
	if b.history.undo_stack.len == 0 { return none }
	return b.history.undo_stack.last().clone()
}

pub fn (b &Buffer) peek_redo_stack() ?HistoryEntry {
	if b.history.redo_stack.len == 0 { return none }
	return b.history.redo_stack.last().clone()
}

pub fn (mut b Buffer) start_transaction() ?Lamport {
	return b.start_transaction_at(time.sys_mono_now())
}

pub fn (mut b Buffer) start_transaction_at(now i64) ?Lamport {
	return b.history.start_transaction(b.version(), now, mut b.lamport_clock)
}

pub struct CompletedTransaction implements IClone {
pub:
	id    Lamport
	since Global
}

pub fn (mut b Buffer) end_transaction() ?CompletedTransaction {
	return b.end_transaction_at(time.sys_mono_now())
}

pub fn (mut b Buffer) end_transaction_at(now i64) ?CompletedTransaction {
	entry := b.history.end_transaction(now) or { return none }
	since := entry.transaction.start.clone()
	id := b.history.group() or { return none }
	return CompletedTransaction{id, since}
}

pub fn (mut b Buffer) finalize_last_transaction() ?Transaction {
	return b.history.finalize_last_transaction()
}

pub fn (mut b Buffer) group_until_transaction(id Lamport) { b.history.group_until(id) }

pub fn (b &Buffer) base_text() string { return b.history.base_text.clone() }

pub fn (b &Buffer) operations() []Operation { return b.history.operations.clone() }

pub struct TransactionOperation implements IClone {
pub:
	id        Lamport
	operation Operation
}

pub fn (mut b Buffer) undo() ?TransactionOperation {
	entry := b.history.pop_undo() or { return none }
	id := entry.transaction.id
	op := b.undo_or_redo(entry.transaction.clone())
	return TransactionOperation{id, op}
}

pub fn (mut b Buffer) undo_transaction(id Lamport) ?Operation {
	entry := b.history.remove_from_undo(id) or { return none }
	return b.undo_or_redo(entry.transaction.clone())
}

pub fn (mut b Buffer) undo_to_transaction(id Lamport) []Operation {
	entries := b.history.remove_from_undo_until(id)
	mut result := []Operation{}
	for entry in entries { result << b.undo_or_redo(entry.transaction.clone()) }
	return result
}

pub fn (mut b Buffer) forget_transaction(id Lamport) ?Transaction { return b.history.forget(id) }

pub fn (b &Buffer) get_transaction(id Lamport) ?Transaction { return b.history.transaction(id) }

pub fn (mut b Buffer) merge_transactions(id Lamport, destination Lamport) {
	b.history.merge_transactions(id, destination)
}

pub fn (mut b Buffer) redo() ?TransactionOperation {
	entry := b.history.pop_redo() or { return none }
	id := entry.transaction.id
	op := b.undo_or_redo(entry.transaction.clone())
	return TransactionOperation{id, op}
}

pub fn (mut b Buffer) redo_to_transaction(id Lamport) []Operation {
	entries := b.history.remove_from_redo(id)
	mut result := []Operation{}
	for entry in entries { result << b.undo_or_redo(entry.transaction.clone()) }
	return result
}

pub fn (mut b Buffer) undo_or_redo(transaction Transaction) Operation {
	mut counts := []UndoCount{}
	for id in transaction.edit_ids {
		n := b.snapshot_value.undo_map.undo_count(id)
		counts << UndoCount{id, if n < ~u32(0) { n + 1 } else { n }}
	}
	op := b.undo_operations(counts)
	b.history.push(op.clone())
	return op
}

pub fn (mut b Buffer) undo_operations(counts []UndoCount) Operation {
	stamp := b.lamport_clock.tick()
	version := b.version()
	b.snapshot_value.version_value.observe(stamp)
	undo := UndoOperation{stamp, version, counts}
	b.apply_undo(&undo)
	return undo_operation(undo)
}

pub fn (mut b Buffer) push_transaction(transaction Transaction, now i64) {
	b.history.push_transaction(transaction, now)
}

// text.rs adapted L1451-L1463
// An empty parent transaction retains redo. The caller removes unused parents or uses normal edited transactions to clear redo before merging child transactions into the parent.
// end text.rs adapted
pub fn (mut b Buffer) push_empty_transaction(now i64) Lamport {
	return b.history.push_empty_transaction(b.version(), now, mut b.lamport_clock)
}

pub fn (b &Buffer) edited_ranges_for_transaction_id[T](id Lamport) []Range[T] {
	t := b.history.transaction(id) or { return []Range[T]{} }
	return b.edited_ranges_for_transaction[T](&t)
}

// text.rs adapted L1489-L1489
// Resolve the affected fragment locators to visible byte ranges; deleted fragments occupy a zero-width range at their current visible offset.
// end text.rs adapted
// text.rs adapted L1509-L1509
// Merge adjacent visible ranges before converting coordinates, including zero-width deleted fragments.
// end text.rs adapted
// text.rs adapted L1526-L1526
// Convert each range endpoint through the visible-text summary into the requested byte, Point, PointUtf16, OffsetUtf16 or TextSummary dimension.
// end text.rs adapted
pub fn (b &Buffer) edited_ranges_for_edit_ids[T](ids &[]Lamport) []Range[T] {
	affected := b.fragment_ids_for_edits(ids)
	mut ranges := []Range[int]{}
	mut offset := 0
	for f in b.snapshot_value.fragments {
		end := offset + if f.visible { int(f.len) } else { 0 }
		mut changed := false
		for id in affected {
			if id.cmp(&f.id) == 0 {
				changed = true
				break
			}
		}
		if changed {
			if ranges.len > 0 && ranges.last().end == offset {
				ranges[ranges.len - 1].end = end
			} else {
				ranges << Range[int]{offset, end}
			}
		}
		offset = end
	}
	mut result := []Range[T]{}
	for range in ranges {
		result << Range[T]{b.snapshot_value.text_summary_for_range[T](Range[int]{0, range.start}), b.snapshot_value.text_summary_for_range[T](Range[int]{0, range.end})}
	}
	return result
}

pub fn (b &Buffer) edited_ranges_for_transaction[T](transaction &Transaction) []Range[T] {
	return b.edited_ranges_for_edit_ids[T](&transaction.edit_ids)
}

pub fn (mut b Buffer) set_group_interval(interval i64) {
	assert interval >= 0
	b.history.group_interval = interval
}

pub struct EditedBufferSnapshot implements IClone {
pub:
	base_version Global
	snapshot     BufferSnapshot
	did_edit     bool
}

pub fn (mut b Buffer) snapshot_with_edits(edits []TextEdit) EditedBufferSnapshot {
	mut snapshot := b.snapshot_value.clone()
	version := b.version()
	did_edit := edits.len != 0
	if did_edit {
		stamp := b.lamport_clock.tick()
		operation, patch := snapshot.apply_edit_internal(edits, stamp)
		drop_owned(operation)
		drop_owned(patch)
		snapshot.version_value.observe(stamp)
	}
	return EditedBufferSnapshot{version, snapshot, did_edit}
}

pub fn (mut b Buffer) fast_forward(edited EditedBufferSnapshot) {
	defer { drop_owned(edited) }
	if b.snapshot_value.version_value.changed_since(&edited.base_version) {
		panic('buffer cannot be fast-forwarded')
	}
	b.snapshot_value = edited.snapshot.clone()
	for stamp in b.snapshot_value.version_value.timestamps() { b.lamport_clock.observe(stamp) }
}

@[markused]
pub fn (mut b Buffer) drop() {
	if b.dropped { return }
	b.dropped = true
	b.give_up_waiting()
	// Custom Drop replaces the compiler's recursive field destructor. Destroy
	// every owned field explicitly, including retained history/deferred payloads.
	b.snapshot_value = BufferSnapshot{}
	b.history = History{}
	b.deferred_ops = []Operation{}
	b.deferred_replicas = []u16{}
	b.edit_resolvers = []EditResolver{}
	b.version_resolvers = []VersionResolver{}
	for i in 0 .. b.subscriptions.len { b.subscriptions[i].drop() }
	b.subscriptions = []arc.Weak[SubscriptionCore]{}
}
