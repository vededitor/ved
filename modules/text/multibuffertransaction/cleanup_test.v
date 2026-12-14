module multibuffertransaction

enum CallKind {
	now
	remote
	start
	end_at
	end_source
	peek_undo
	peek_redo
	read_snapshot
	first_excerpt
	buffer_snapshot
	edited
	anchor
	compare
	summaries
	merge
	finalize
	group
	undo
	redo
	undo_to
	redo_to
	undo_transaction
	forget
	event
}

struct Call {
	kind        CallKind
	buffer      u64
	transaction TransactionId
	destination TransactionId
	number      u64
	bias        Bias
}

struct FakeContext implements Owned, Drop {
mut:
	calls          []Call
	clock          u64
	depth          map[u64]int
	ends           map[u64]TransactionId
	undo_peeks     map[u64]TransactionId
	redo_peeks     map[u64]TransactionId
	undo_changes   map[u32]bool
	redo_changes   map[u32]bool
	excerpt_paths  map[u64]u64
	edits          map[u64][]OffsetRange
	single_undo    ?TransactionId
	single_redo    ?TransactionId
	orphan_summary bool
	released       bool
}

fn (mut cx FakeContext) drop() {
	if cx.released { return }
	cx.released = true
	unsafe {
		cx.calls.free()
		C.map__free(voidptr(&cx.depth))
		C.map__free(voidptr(&cx.ends))
		C.map__free(voidptr(&cx.undo_peeks))
		C.map__free(voidptr(&cx.redo_peeks))
		C.map__free(voidptr(&cx.undo_changes))
		C.map__free(voidptr(&cx.redo_changes))
		C.map__free(voidptr(&cx.excerpt_paths))
		keys := cx.edits.keys()
		for key in keys { cx.edits[key].free() }
		keys.free()
		C.map__free(voidptr(&cx.edits))
	}
}

fn (mut cx FakeContext) record_call(call Call) {
	cx.calls.flags.set(.noslices)
	cx.calls << call
}

fn (cx &FakeContext) count(kind CallKind) int {
	mut count := 0
	for call in cx.calls { if call.kind == kind { count++ } }
	return count
}

fn (cx &FakeContext) has(kind CallKind, buffer u64, transaction TransactionId) bool {
	for call in cx.calls {
		if call.kind == kind && call.buffer == buffer && call.transaction == transaction {
			return true
		}
	}
	return false
}

fn (mut cx FakeContext) now() Instant {
	cx.record_call(Call{ kind: .now })
	return Instant{cx.clock}
}

fn (mut cx FakeContext) remote_id(buffer &Resource) u64 {
	id := buffer.id()
	cx.record_call(Call{ kind: .remote, buffer: id })
	return id
}

fn (mut cx FakeContext) start(buffer &Resource, now Instant) ?TransactionId {
	id := buffer.id()
	cx.record_call(Call{ kind: .start, buffer: id, number: now.nanos })
	cx.depth[id]++
	if cx.depth[id] > 1 { return none }
	return TransactionId{u32(id + 100), 0}
}

fn (mut cx FakeContext) finish(id u64) ?TransactionId {
	assert cx.depth[id] > 0
	cx.depth[id]--
	if cx.depth[id] != 0 { return none }
	value := cx.ends[id] or { return none }
	return value
}

fn (mut cx FakeContext) end_at(buffer &Resource, now Instant) ?TransactionId {
	id := buffer.id()
	cx.record_call(Call{ kind: .end_at, buffer: id, number: now.nanos })
	return cx.finish(id)
}

fn (mut cx FakeContext) end_with_source(buffer &Resource, source BufferEditSource) ?TransactionId {
	id := buffer.id()
	cx.record_call(Call{ kind: .end_source, buffer: id, number: source.token })
	return cx.finish(id)
}

fn (mut cx FakeContext) peek_undo(buffer &Resource) ?TransactionId {
	id := buffer.id()
	cx.record_call(Call{ kind: .peek_undo, buffer: id })
	value := cx.undo_peeks[id] or { return none }
	return value
}

fn (mut cx FakeContext) peek_redo(buffer &Resource) ?TransactionId {
	id := buffer.id()
	cx.record_call(Call{ kind: .peek_redo, buffer: id })
	value := cx.redo_peeks[id] or { return none }
	return value
}

fn (mut cx FakeContext) read_snapshot(_ &MultiBuffer) Resource {
	cx.record_call(Call{ kind: .read_snapshot })
	return placeholder_resource(700)
}

fn (mut cx FakeContext) first_excerpt(_ &Resource, id u64) ?Excerpt {
	cx.record_call(Call{ kind: .first_excerpt, buffer: id })
	path := cx.excerpt_paths[id] or { return none }
	return Excerpt{path}
}

fn (mut cx FakeContext) buffer_snapshot(buffer &Resource) Resource {
	id := buffer.id()
	cx.record_call(Call{ kind: .buffer_snapshot, buffer: id })
	return placeholder_resource(id)
}

fn (mut cx FakeContext) edited_ranges(buffer &Resource, transaction TransactionId) RangeList {
	id := buffer.id()
	cx.record_call(Call{ kind: .edited, buffer: id, transaction: transaction })
	return ranges(cx.edits[id].clone())
}

fn (mut cx FakeContext) anchor_at(snapshot &Resource, offset u64, bias Bias) TextAnchor {
	id := snapshot.id()
	cx.record_call(Call{ kind: .anchor, buffer: id, number: offset, bias: bias })
	return TextAnchor{id, offset, bias}
}

fn position(anchor Anchor) u64 { return anchor.path_key_index * 100 + anchor.text.token }

fn (mut cx FakeContext) compare_anchors(_ &Resource, left Anchor, right Anchor) Ordering {
	cx.record_call(Call{ kind: .compare })
	a := position(left)
	b := position(right)
	return if a < b {
		Ordering.less
	} else if a > b {
		Ordering.greater
	} else {
		Ordering.equal
	}
}

fn (mut cx FakeContext) summaries_for_anchors(_ &Resource, anchors &[]Anchor) OffsetList {
	cx.record_call(Call{ kind: .summaries })
	mut result := []u64{cap: anchors.len + 1}
	mut previous := u64(0)
	for i in 0 .. anchors.len {
		value := position((*anchors)[i])
		if i > 0 {
			assert value >= previous
		}
		previous = value
		result << value
	}
	if cx.orphan_summary { result << 999999 }
	return offsets(result)
}

fn (mut cx FakeContext) merge(buffer &Resource, transaction TransactionId, destination TransactionId) {
	cx.record_call(Call{ kind: .merge, buffer: buffer.id(), transaction: transaction, destination: destination })
}

fn (mut cx FakeContext) finalize(buffer &Resource) {
	cx.record_call(Call{ kind: .finalize, buffer: buffer.id() })
}

fn (mut cx FakeContext) group_until(buffer &Resource, transaction TransactionId) {
	cx.record_call(Call{ kind: .group, buffer: buffer.id(), transaction: transaction })
}

fn (mut cx FakeContext) undo(buffer &Resource) ?TransactionId {
	cx.record_call(Call{ kind: .undo, buffer: buffer.id() })
	return cx.single_undo
}

fn (mut cx FakeContext) redo(buffer &Resource) ?TransactionId {
	cx.record_call(Call{ kind: .redo, buffer: buffer.id() })
	return cx.single_redo
}

fn (mut cx FakeContext) undo_to(buffer &Resource, transaction TransactionId) bool {
	cx.record_call(Call{ kind: .undo_to, buffer: buffer.id(), transaction: transaction })
	return cx.undo_changes[transaction.value]
}

fn (mut cx FakeContext) redo_to(buffer &Resource, transaction TransactionId) bool {
	cx.record_call(Call{ kind: .redo_to, buffer: buffer.id(), transaction: transaction })
	return cx.redo_changes[transaction.value]
}

fn (mut cx FakeContext) undo_transaction(buffer &Resource, transaction TransactionId) {
	cx.record_call(Call{ kind: .undo_transaction, buffer: buffer.id(), transaction: transaction })
}

fn (mut cx FakeContext) forget(buffer &Resource, transaction TransactionId) {
	cx.record_call(Call{ kind: .forget, buffer: buffer.id(), transaction: transaction })
}

fn (mut cx FakeContext) emit_transaction_undone(transaction TransactionId) {
	cx.record_call(Call{ kind: .event, transaction: transaction })
}

fn tx_id(value u32) TransactionId { return TransactionId{value, 0} }

fn single_set(buffer_id u64, value u32) TransactionSet {
	mut set := transaction_set()
	set.insert(buffer_id, tx_id(value))
	return set
}

fn record(mut history History, first u64, last u64, set TransactionSet) TransactionId {
	transaction := history.start_transaction(Instant{first}) or { panic('start') }
	assert history.end_transaction(Instant{last}, set)
	return transaction
}

fn ordinary_buffer() MultiBuffer {
	return multi_buffer([buffer_slot(1, placeholder_resource(1)),
		buffer_slot(2, placeholder_resource(2))], none)
}

fn test_nested_history_and_empty_end_preserve_redo() {
	mut history := default_history()
	assert history.transaction_depth() == 0 && history.next_id() == tx_id(0)
	first := history.start_transaction(Instant{10})?
	assert first == tx_id(0) && history.start_transaction(Instant{11}) == none
	assert history.transaction_depth() == 2
	assert !history.end_transaction(Instant{12}, single_set(2, 99))
	assert history.end_transaction(Instant{20}, single_set(1, 10))
	transaction := history.transaction(first)?
	assert transaction.buffer_count() == 1 && transaction.buffer_transaction(1)? == tx_id(10)
	assert transaction.buffer_transaction(2) == none && transaction.first_edit_at == Instant{10} && transaction.last_edit_at == Instant{20}
	history.pop_undo()?
	assert history.undo_count() == 0 && history.redo_count() == 1
	assert history.start_transaction(Instant{30})? == tx_id(1)
	assert !history.end_transaction(Instant{31}, transaction_set())
	assert history.undo_count() == 0 && history.redo_count() == 1 && history.next_id() == tx_id(2)
	assert record(mut history, 40, 41, single_set(1, 12)) == tx_id(2)
	assert history.redo_count() == 0 && history.undo_count() == 1
}

fn test_grouping_boundary_transitive_order_and_previous_barrier() {
	mut history := default_history()
	history.set_group_interval(Duration{300})
	first := record(mut history, 1000, 1100, single_set(1, 10))
	mut second_set := single_set(1, 20)
	second_set.insert(2, tx_id(30))
	record(mut history, 1400, 1450, second_set)
	record(mut history, 1700, 1800, single_set(2, 40))
	assert history.group()? == first && history.undo_count() == 1
	merged := history.transaction(first)?
	assert merged.first_edit_at == Instant{1000} && merged.last_edit_at == Instant{1800}
	assert merged.buffer_transaction(1)? == tx_id(10) && merged.buffer_transaction(2)? == tx_id(30)
	history.finalize_last_transaction()
	last := record(mut history, 1801, 1810, single_set(1, 50))
	assert history.group()? == last && history.undo_count() == 2
	mut current_final := default_history()
	current_final.set_group_interval(Duration{0})
	a := record(mut current_final, 10, 20, single_set(1, 1))
	record(mut current_final, 20, 30, single_set(2, 2))
	current_final.finalize_last_transaction()
	assert current_final.group()? == a && current_final.undo_count() == 1
	mut reversed := default_history()
	reversed.set_group_interval(Duration{0})
	a2 := record(mut reversed, 100, 200, single_set(1, 1))
	record(mut reversed, 50, 60, single_set(1, 2))
	assert reversed.group()? == a2
}

fn test_group_until_target_precedes_its_finalization_barrier() {
	mut history := default_history()
	a := record(mut history, 0, 0, single_set(1, 10))
	history.finalize_last_transaction()
	record(mut history, 100, 100, single_set(2, 20))
	record(mut history, 200, 200, single_set(3, 30))
	history.group_until(a)
	assert history.undo_count() == 1 && history.transaction(a)?.buffer_count() == 3
	b := record(mut history, 300, 300, single_set(4, 40))
	history.finalize_last_transaction()
	c := record(mut history, 400, 400, single_set(5, 50))
	history.group_until(a)
	assert history.undo_count() == 3
	history.group_until(tx_id(999))
	assert history.undo_count() == 3
	history.group_until(c)
	assert history.undo_count() == 3
	history.group_until(b)
	assert history.undo_count() == 2 && history.transaction(b)?.buffer_count() == 2
	mut empty := default_history()
	assert empty.group() == none
}

fn test_push_uses_last_duplicate_and_ticks_for_empty_input() {
	mut history := default_history()
	mut cx := FakeContext{}
	empty := inputs([]BufferInput{})
	history.push_transaction(&empty, Instant{5}, mut cx)
	assert history.next_id() == tx_id(1) && history.undo_count() == 0 && cx.calls.len == 0
	buffer := placeholder_resource(8)
	input := inputs([buffer_input(&buffer, tx_id(11)), buffer_input(&buffer, tx_id(12))])
	history.push_transaction(&input, Instant{50}, mut cx)
	entry := history.transaction(tx_id(1))?
	assert entry.buffer_count() == 1 && entry.buffer_transaction(8)? == tx_id(12)
	assert entry.first_edit_at == Instant{50} && entry.last_edit_at == Instant{50} && !entry.suppress_grouping
	assert cx.count(.remote) == 2
	mut copy := history.clone()
	copy.finalize_last_transaction()
	assert copy.transaction(tx_id(1))?.suppress_grouping && !history.transaction(tx_id(1))?.suppress_grouping
	history.pop_undo()?
	history.push_transaction(&empty, Instant{60}, mut cx)
	assert history.redo_count() == 1 && history.next_id() == tx_id(3)
	history.push_transaction(&input, Instant{70}, mut cx)
	assert history.redo_count() == 0 && history.transaction(tx_id(3))?.buffer_transaction(8)? == tx_id(12)
}

fn test_forget_middle_and_independent_read_snapshot() {
	mut history := default_history()
	a := record(mut history, 0, 0, single_set(1, 10))
	b := record(mut history, 1, 1, single_set(2, 20))
	c := record(mut history, 2, 2, single_set(3, 30))
	saved := history.transaction(b)?
	forgotten := history.forget(b)?
	assert forgotten.buffer_transaction(2)? == tx_id(20) && history.undo_count() == 2
	assert history.undo_stack[0].id == a && history.undo_stack[1].id == c
	assert history.forget(tx_id(999)) == none
	location := history.pop_undo()?
	assert history.at(location).id == c && history.transaction(c)?.buffer_transaction(3)? == tx_id(30)
	assert history.forget(c)?.id == c && history.redo_count() == 0
	assert saved.buffer_transaction(2)? == tx_id(20)
	history.remove_from_undo(a)?
	assert history.undo_count() == 0 && history.redo_count() == 1
	history.pop_redo()?
	assert history.undo_count() == 1 && history.redo_count() == 0 && history.transaction_mut(a)?.stack == .undo
}

fn test_multibuffer_start_end_nesting_source_and_clock_order() {
	mut buffer := ordinary_buffer()
	mut cx := FakeContext{ clock: 7 }
	cx.ends[1] = tx_id(11)
	assert buffer.start_transaction(mut cx)? == tx_id(0)
	assert cx.calls[0].kind == .now && cx.count(.start) == 2
	assert buffer.start_transaction_at(Instant{8}, mut cx) == none
	cx.clock = 9
	assert buffer.end_transaction_with_source(BufferEditSource{42}, mut cx) == none
	assert cx.count(.end_source) == 2 && cx.count(.remote) == 0
	assert buffer.end_transaction_at(Instant{10}, mut cx)? == tx_id(0)
	assert buffer.last_transaction_id(mut cx)? == tx_id(0)
	assert cx.count(.end_at) == 2 && cx.count(.remote) == 1
	entry := buffer.history.transaction(tx_id(0))?
	assert entry.first_edit_at == Instant{7} && entry.last_edit_at == Instant{10} && entry.buffer_transaction(1)? == tx_id(11)
	for call in cx.calls {
		if call.kind == .end_source {
			assert call.number == 42
		}
	}
	cx.clock = 11
	buffer.start_transaction(mut cx)?
	cx.clock = 12
	assert buffer.end_transaction(mut cx)? == tx_id(0)
	assert buffer.history.undo_count() == 1 && buffer.history.transaction(tx_id(0))?.last_edit_at == Instant{12}
}

fn test_push_finalizes_previous_entry_even_for_empty_input() {
	mut buffer := ordinary_buffer()
	mut cx := FakeContext{ clock: 1 }
	old := record(mut buffer.history, 0, 0, single_set(1, 10))
	empty := inputs([]BufferInput{})
	buffer.push_transaction(&empty, mut cx)
	assert buffer.history.transaction(old)?.suppress_grouping
	assert buffer.history.next_id() == tx_id(2) && buffer.history.undo_count() == 1
	assert cx.count(.finalize) == 0 && cx.count(.now) == 1
	buffer.finalize_last_transaction(mut cx)
	assert cx.count(.finalize) == 2
	native := placeholder_resource(1)
	input := inputs([buffer_input(&native, tx_id(30))])
	buffer.push_transaction(&input, mut cx)
	assert buffer.history.transaction(tx_id(2))?.suppress_grouping
	buffer.group_until_transaction(old, mut cx)
	assert buffer.history.undo_count() == 2
}

fn test_undo_redo_skip_noops_rewrite_boundaries_and_emit_only_undo() {
	mut buffer := ordinary_buffer()
	mut cx := FakeContext{}
	older := record(mut buffer.history, 0, 0, single_set(1, 10))
	newer := record(mut buffer.history, 1, 1, single_set(2, 20))
	record(mut buffer.history, 2, 2, single_set(3, 30))
	cx.undo_peeks[1] = tx_id(99)
	cx.undo_peeks[2] = tx_id(88)
	cx.undo_changes[10] = true
	assert buffer.undo(mut cx)? == older
	assert buffer.history.undo_count() == 0 && buffer.history.redo_count() == 3
	assert cx.count(.undo_to) == 2 && cx.has(.undo_to, 1, tx_id(10)) && cx.has(.undo_to, 2, tx_id(20))
	assert cx.count(.event) == 1 && cx.calls[cx.calls.len - 1].kind == .event && cx.calls[cx.calls.len - 1].transaction == older
	assert buffer.history.transaction(older)?.buffer_transaction(1)? == tx_id(99)
	assert buffer.history.transaction(newer)?.buffer_transaction(2)? == tx_id(88)
	cx.redo_peeks[1] = tx_id(77)
	cx.redo_peeks[2] = tx_id(66)
	cx.redo_changes[88] = true
	assert buffer.redo(mut cx)? == newer
	assert cx.count(.redo_to) == 2 && cx.has(.redo_to, 1, tx_id(99)) && cx.has(.redo_to, 2, tx_id(88))
	assert cx.count(.event) == 1
	assert buffer.history.transaction(older)?.buffer_transaction(1)? == tx_id(77)
	assert buffer.history.transaction(newer)?.buffer_transaction(2)? == tx_id(66)
	assert buffer.redo(mut cx) == none && buffer.history.redo_count() == 0
	cx.undo_changes.clear()
	assert buffer.undo(mut cx) == none && buffer.history.undo_count() == 0 && cx.count(.event) == 1
}

fn test_merge_forgets_source_and_preserves_existing_buffer_entries() {
	mut buffer := multi_buffer([buffer_slot(1, placeholder_resource(1))], none)
	mut cx := FakeContext{}
	mut destination_set := single_set(1, 11)
	destination_set.insert(2, tx_id(22))
	destination := record(mut buffer.history, 0, 0, destination_set)
	mut source_set := single_set(1, 101)
	source_set.insert(2, tx_id(202))
	source_set.insert(3, tx_id(303))
	source := record(mut buffer.history, 1, 1, source_set)
	buffer.merge_transactions(source, destination, mut cx)
	assert buffer.history.transaction(source) == none
	merged := buffer.history.transaction(destination)?
	assert merged.buffer_transaction(1)? == tx_id(11) && merged.buffer_transaction(2)? == tx_id(22) && merged.buffer_transaction(3)? == tx_id(303)
	assert cx.count(.merge) == 1 && cx.has(.merge, 1, tx_id(101)) && cx.calls[0].destination == tx_id(11)
	orphan := record(mut buffer.history, 2, 2, single_set(1, 404))
	buffer.merge_transactions(orphan, tx_id(999), mut cx)
	assert buffer.history.transaction(orphan) == none && cx.count(.merge) == 1
	// The original removes the source first, including self-merge.
	buffer.merge_transactions(destination, destination, mut cx)
	assert buffer.history.undo_count() == 0
}

fn test_targeted_undo_and_forget_transfer_whole_transaction() {
	mut buffer := ordinary_buffer()
	mut cx := FakeContext{}
	mut entries := single_set(1, 11)
	entries.insert(3, tx_id(33))
	first := record(mut buffer.history, 0, 0, entries)
	second := record(mut buffer.history, 1, 1, single_set(2, 22))
	buffer.undo_transaction(first, mut cx)
	assert buffer.history.undo_count() == 1 && buffer.history.redo_count() == 1
	assert cx.count(.undo_transaction) == 1 && cx.has(.undo_transaction, 1, tx_id(11)) && cx.count(.event) == 0
	buffer.forget_transaction(first, mut cx)
	assert buffer.history.redo_count() == 0 && cx.count(.forget) == 1 && cx.has(.forget, 1, tx_id(11))
	buffer.forget_transaction(second, mut cx)
	assert buffer.history.undo_count() == 0 && cx.count(.forget) == 2 && cx.has(.forget, 2, tx_id(22))
	buffer.undo_transaction(tx_id(999), mut cx)
	buffer.forget_transaction(tx_id(999), mut cx)
	assert cx.count(.undo_transaction) == 1 && cx.count(.forget) == 2
}

fn test_edited_ranges_sort_all_endpoints_then_pair_and_skip_missing() {
	mut buffer := multi_buffer([buffer_slot(1, placeholder_resource(1)),
		buffer_slot(2, placeholder_resource(2)), buffer_slot(4, placeholder_resource(4))], none)
	mut cx := FakeContext{ orphan_summary: true }
	cx.excerpt_paths[1] = 1
	cx.excerpt_paths[2] = 0
	cx.edits[1] = [OffsetRange{1, 10}, OffsetRange{5, 8}]
	cx.edits[2] = [OffsetRange{20, 30}]
	mut entries := single_set(1, 10)
	entries.insert(2, tx_id(20))
	entries.insert(3, tx_id(30))
	entries.insert(4, tx_id(40))
	transaction := record(mut buffer.history, 0, 0, entries)
	result := buffer.edited_ranges_for_transaction(transaction, mut cx)
	assert result.len() == 3
	assert result.at(0) == OffsetRange{20, 30} && result.at(1) == OffsetRange{101, 105} && result.at(2) == OffsetRange{108, 110}
	assert cx.count(.read_snapshot) == 1 && cx.count(.first_excerpt) == 3 && cx.count(.buffer_snapshot) == 2 && cx.count(.edited) == 2
	assert cx.count(.anchor) == 6 && cx.count(.summaries) == 1
	mut left := 0
	mut right := 0
	for call in cx.calls {
		if call.kind == .anchor {
			if call.bias == .left { left++ } else { right++ }
		}
	}
	assert left == 3 && right == 3
	before := cx.calls.len
	assert buffer.edited_ranges_for_transaction(tx_id(999), mut cx).len() == 0 && cx.calls.len == before
}

fn test_singleton_dispatch_preserves_events_and_bypasses_history() {
	mut buffer := multi_buffer([buffer_slot(1, placeholder_resource(1))], u64(1))
	mut cx := FakeContext{ clock: 7, single_undo: tx_id(71), single_redo: tx_id(72) }
	cx.ends[1] = tx_id(11)
	cx.undo_peeks[1] = tx_id(61)
	assert buffer.start_transaction(mut cx)? == tx_id(101) && buffer.history.transaction_depth() == 0
	assert buffer.last_transaction_id(mut cx)? == tx_id(61)
	assert buffer.end_transaction_with_source(BufferEditSource{12}, mut cx)? == tx_id(11)
	assert cx.count(.now) == 2 && buffer.history.undo_count() == 0
	assert buffer.start_transaction_at(Instant{8}, mut cx)? == tx_id(101)
	assert buffer.end_transaction_at(Instant{9}, mut cx)? == tx_id(11)
	assert buffer.undo(mut cx)? == tx_id(71) && cx.count(.event) == 1
	assert buffer.redo(mut cx)? == tx_id(72) && cx.count(.event) == 1
	buffer.merge_transactions(tx_id(3), tx_id(4), mut cx)
	buffer.group_until_transaction(tx_id(5), mut cx)
	buffer.undo_transaction(tx_id(6), mut cx)
	buffer.forget_transaction(tx_id(7), mut cx)
	buffer.finalize_last_transaction(mut cx)
	assert cx.has(.merge, 1, tx_id(3)) && cx.has(.group, 1, tx_id(5)) && cx.has(.undo_transaction, 1, tx_id(6)) && cx.has(.forget, 1, tx_id(7)) && cx.count(.finalize) == 1
	assert buffer.history.undo_count() == 0 && buffer.history.redo_count() == 0
	cx.single_undo = none
	assert buffer.undo(mut cx) == none && cx.count(.event) == 1
}

$if track_heap ? {
	#include "@VMODROOT/modules/text/multibuffertransaction/ownership_checks/heap_checks.h"
	fn C.zed_cleanup_begin()
	fn C.zed_cleanup_end() int
	fn C.zed_cleanup_allocations() int
}

#include "@VMODROOT/modules/text/multibuffertransaction/ownership_checks/native_release.h"

fn C.zed_transaction_native_reset()
fn C.zed_transaction_native_release()
fn C.zed_transaction_native_count() int

struct CountedPayload implements Owned, Drop {
mut:
	bytes []u8
}

fn (_ &CountedPayload) identity() u64 { return 7 }

fn (mut payload CountedPayload) drop() {
	unsafe { payload.bytes.free() }
	C.zed_transaction_native_release()
}

fn exercise_history_storage_transfers() {
	mut history := default_history()
	history.set_group_interval(Duration{0})
	for i in 0 .. 64 {
		record(mut history, u64(i * 10), u64(i * 10 + 1), single_set(u64(i % 8), u32(i + 100)))
	}
	saved := history.transaction(tx_id(31)) or { panic('snapshot') }
	removed := history.forget(tx_id(31)) or { panic('remove') }
	assert removed.buffer_count() == 1 && saved.buffer_count() == 1
	history.remove_from_undo(tx_id(20)) or { panic('undo') }
	history.pop_undo() or { panic('undo') }
	history.pop_redo() or { panic('redo') }
	mut copy := history.clone()
	copy.group_until(tx_id(0))
	assert copy.undo_count() == 1
	record(mut history, 1000, 1001, single_set(1, 999))
	history.group_until(tx_id(0))
	assert history.undo_count() == 1 && history.redo_count() == 0
	history.start_transaction(Instant{2000}) or { panic('start') }
	assert history.start_transaction(Instant{2001}) == none
	assert !history.end_transaction(Instant{2002}, single_set(3, 900))
	assert !history.end_transaction(Instant{2003}, transaction_set())
	forgotten := history.forget(tx_id(0)) or { panic('forget') }
	drop_owned(forgotten)
}

fn exercise_native_buffer_input_owners() {
	C.zed_transaction_native_reset()
	resource := unsafe { native_resource(CountedPayload{ bytes: []u8{len: 8192, init: 3} }) }
	weak := resource.downgrade()
	input := inputs([buffer_input(&resource, tx_id(12))])
	buffer := multi_buffer([buffer_slot(7, resource)], none)
	assert C.zed_transaction_native_count() == 0
	drop_owned(buffer)
	assert C.zed_transaction_native_count() == 0
	drop_owned(input)
	assert weak.upgrade() == none && C.zed_transaction_native_count() == 1
}

fn prepared_range_context() Context {
	mut cx := FakeContext{ calls: []Call{cap: 1024} }
	cx.excerpt_paths[1] = 1
	cx.excerpt_paths[2] = 0
	cx.edits[1] = [OffsetRange{1, 10}, OffsetRange{5, 8}]
	cx.edits[2] = [OffsetRange{20, 30}]
	return Context(cx)
}

fn exercise_range_storage(mut service Context) {
	mut buffer := ordinary_buffer()
	mut entries := single_set(1, 10)
	entries.insert(2, tx_id(20))
	transaction := record(mut buffer.history, 0, 0, entries)
	for _ in 0 .. 24 {
		result := buffer.edited_ranges_for_transaction(transaction, mut service)
		assert result.len() == 3
	}
	native := placeholder_resource(1)
	input := inputs([buffer_input(&native, tx_id(11))])
	buffer.push_transaction(&input, mut service)
	empty := inputs([]BufferInput{})
	buffer.push_transaction(&empty, mut service)
}

fn test_history_allocation_release_through_moves_groups_and_clone() {
	$if track_heap ? {
		C.zed_cleanup_begin()
	}
	exercise_history_storage_transfers()
	$if track_heap ? {
		allocations := C.zed_cleanup_allocations()
		remaining := C.zed_cleanup_end()
		assert allocations > 0
		assert remaining == 0
	}
}

fn test_native_buffer_released_after_last_input_owner() {
	$if track_heap ? {
		C.zed_cleanup_begin()
	}
	exercise_native_buffer_input_owners()
	$if track_heap ? {
		allocations := C.zed_cleanup_allocations()
		remaining := C.zed_cleanup_end()
		assert allocations > 0
		assert remaining == 0
	}
}

fn test_edited_range_resources_are_released_with_borrowed_context() {
	// The caller owns the native context before and after this operation.
	mut service := prepared_range_context()
	$if track_heap ? {
		C.zed_cleanup_begin()
	}
	exercise_range_storage(mut service)
	$if track_heap ? {
		allocations := C.zed_cleanup_allocations()
		remaining := C.zed_cleanup_end()
		assert allocations > 0
		assert remaining == 0
	}
}
