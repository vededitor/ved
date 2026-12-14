// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.text.textbuffer as tb
import sync.arc

fn buffer(replica u16, text string) tb.Buffer {
	return tb.Buffer.new(replica, tb.BufferId.new(7) or { panic(err) }, text)
}

fn edit(start int, end int, text string) tb.TextEdit {
	return tb.TextEdit{ range: tb.Range[int]{start, end}, text: text }
}

fn main() {
	check_text()
	check_history()
	check_concurrency()
	check_waiting()
	check_shared_ownership()
	check_buffer_resource_cleanup()
	check_debug()
	println('textbuffer: CRDT convergence, deferred operations, undo, anchors, history, Unicode and ownership checks passed')
}

fn check_text() {
	mut b := buffer(8, 'a\r\nb\r🙂é\n\t  tail')
	assert b.snapshot().text() == 'a\nb\n🙂é\n\t  tail'
	assert b.snapshot().text_with_line_endings() == 'a\r\nb\r\n🙂é\r\n\t  tail'
	assert b.snapshot().row_count() == 4
	assert b.snapshot().max_point() == tb.Point{3, 7}
	assert b.snapshot().point_to_offset(tb.Point{2, 4}) == 8
	assert b.snapshot().point_utf16_to_offset(tb.PointUtf16{2, 2}) == 8
	assert b.snapshot().offset_to_offset_utf16(8).value == 6
	assert b.snapshot().point_from_external_input(2, 2) == tb.Point{2, 6}
	assert b.snapshot().clip_offset(6, .left) == 4
	assert b.snapshot().clip_offset(6, .right) == 8
	assert b.snapshot().clip_offset_utf16(tb.OffsetUtf16{5}, .right).value == 6
	assert b.snapshot().line_indent_for_row(3).raw_len() == 3
	assert b.snapshot().line_indent_for_row(3).len(4) == 6
	assert !b.snapshot().is_line_blank(3)
	assert b.snapshot().line_indents_in_row_range(tb.Range[u32]{0, 2}).len == 3
	assert b.snapshot().reversed_line_indents_in_row_range(tb.Range[u32]{0, 3})[0].row == 2
	whitespace := '\t  \n'
	assert tb.LineIndent.from(&whitespace).is_line_blank()
	assert tb.LineEnding.windows.apply('one\ntwo') == 'one\r\ntwo'
	assert tb.LineEnding.unix.apply('one\r\ntwo\r') == 'one\ntwo\n'
	assert tb.LineEnding.windows.apply('one\r\ntwo\n') == 'one\r\ntwo\n'
	mut chunks := tb.Chunks.new(['\t', '  ', 'word\n', '  ', 'next'])
	assert tb.LineIndent.from_chunks(mut chunks).raw_len() == 3
	assert chunks.offset() == 3
	assert chunks.next_line()
	assert tb.LineIndent.from_chunks(mut chunks).raw_len() == 2
	assert chunks.offset() == 10
	mut c := buffer(9, 'Hello İΣẞ𐐀')
	needle := 'hello'
	assert c.snapshot().common_prefix_at(5, &needle) == tb.Range[int]{0, 5}
	assert c.snapshot().common_prefix_at(tb.Point{0, 5}, &needle) == tb.Range[tb.Point]{tb.Point{0, 0}, tb.Point{0, 5}}
	assert tb.rust_lowercase(rune(0x130)) == 'i\u0307'
	assert tb.rust_lowercase(rune(0x1e9e)) == 'ß'
	assert tb.rust_lowercase(rune(0x10400)) == '𐐨'
	dotted := 'İ'
	assert c.snapshot().contains_str_at(6, &dotted)
	assert !c.snapshot().contains_str_at(7, &dotted)
	old := c.version()
	snapshot := c.snapshot().clone()
	left := snapshot.anchor_before(5)
	right := snapshot.anchor_after(5)
	c.edit([edit(5, 5, '!')])
	assert c.snapshot().offset_for_anchor(&left) == 5
	assert c.snapshot().offset_for_anchor(&right) == 6
	assert snapshot.text() == 'Hello İΣẞ𐐀'
	assert c.snapshot().rope_for_version(&old) == snapshot.text()
	changes := c.snapshot().edits_since[int](&old)
	assert changes.len == 1 && changes[0].old == tb.Range[int]{5, 5} && changes[0].new == tb.Range[int]{5, 6}
	points := c.snapshot().edits_since[tb.Point](&old)
	assert points[0].new_len() == tb.Point{0, 1}
	units := c.snapshot().edits_since[tb.PointUtf16](&old)
	assert units[0].new_len() == tb.PointUtf16{0, 1}
	utf16 := c.snapshot().edits_since[tb.OffsetUtf16](&old)
	assert utf16[0].new_len() == tb.OffsetUtf16{1}
	offsets := [0, 5, 6, 7]
	assert c.snapshot().offsets_to_version(&offsets, &old) == [0, 5, 5, 6]
	assert c.snapshot().has_edits_since(&old)
	anchors := [c.snapshot().anchor_before(2), c.snapshot().anchor_after(8)]
	assert c.snapshot().summaries_for_anchors[int](&anchors) == [2, 9]
	sub := c.subscribe()
	c.edit([edit(0, 1, 'h')])
	assert sub.consume().len == 1
	assert sub.consume().len == 0
	mut branch := c.branch()
	branch.edit([edit(0, 0, 'branch:')])
	assert branch.snapshot().text().starts_with('branch:')
	assert !c.snapshot().text().starts_with('branch:')
	prepared := c.snapshot_with_edits([edit(0, 0, 'prepared:')])
	assert prepared.did_edit
	c.fast_forward(prepared)
	assert c.snapshot().text().starts_with('prepared:')
}

fn check_history() {
	mut b := buffer(8, 'abc')
	b.set_group_interval(0)
	b.start_transaction_at(1000)
	b.edit([edit(1, 2, 'XY')])
	b.edit([edit(3, 3, '!')])
	completed := b.end_transaction_at(1100) or { panic('nested transaction missing') }
	assert b.snapshot().text() == 'aXY!c'
	assert b.history.undo_stack.len == 1
	assert b.get_transaction(completed.id) or { panic('missing') }.edit_ids.len == 2
	b.undo() or { panic('undo missing') }
	assert b.snapshot().text() == 'abc'
	assert b.history.redo_stack.len == 1
	b.start_transaction_at(1200)
	assert b.end_transaction_at(1300) == none
	assert b.history.redo_stack.len == 1
	parent := b.push_empty_transaction(1400)
	assert b.history.redo_stack.len == 1
	b.forget_transaction(parent) or { panic('parent missing') }
	b.redo() or { panic('redo missing') }
	assert b.snapshot().text() == 'aXY!c'
	anchor := b.snapshot().anchor_after(2)
	b.edit([edit(1, 4, '')])
	assert b.snapshot().offset_for_anchor(&anchor) == 1
	b.undo() or { panic('deletion undo missing') }
	assert b.snapshot().offset_for_anchor(&anchor) == 2
	mut history := tb.History.new('')
	mut clock := tb.Lamport.new(8)
	history.start_transaction(tb.Global{}, 0, mut clock)
	history.undo_stack[0].transaction.edit_ids << tb.Lamport{99, 8}
	history.end_transaction(100) or { panic('empty') }
	history.group_interval = 300
	history.start_transaction(tb.Global{}, 400, mut clock)
	history.undo_stack[1].transaction.edit_ids << tb.Lamport{100, 8}
	history.end_transaction(500) or { panic('empty') }
	history.group() or { panic('group missing') }
	assert history.undo_stack.len == 2
	history.group_until(tb.Lamport{999, 99})
	assert history.undo_stack.len == 2
	history.group_interval = 301
	history.group() or { panic('group missing') }
	assert history.undo_stack.len == 1
	history.finalize_last_transaction() or { panic('finalize missing') }
	history.start_transaction(tb.Global{}, 501, mut clock)
	history.undo_stack[1].transaction.edit_ids << tb.Lamport{101, 8}
	history.end_transaction(502) or { panic('empty') }
	history.group() or { panic('group missing') }
	assert history.undo_stack.len == 2
}

fn check_concurrency() {
	mut a := buffer(8, 'abcd')
	mut b := buffer(9, 'abcd')
	a.set_group_interval(0)
	b.set_group_interval(0)
	op_a := a.edit([edit(2, 2, 'A')])
	op_b := b.edit([edit(2, 2, 'B')])
	a.apply_ops([op_b.clone()])
	b.apply_ops([op_a.clone()])
	assert a.snapshot().text() == 'abBAcd'
	assert a.snapshot().text() == b.snapshot().text()
	before := a.version()
	u := a.undo() or { panic('undo missing') }
	b.apply_ops([u.operation.clone()])
	assert a.snapshot().text() == 'abBcd'
	assert b.snapshot().text() == a.snapshot().text()
	assert a.snapshot().rope_for_version(&before) == 'abBAcd'
	r := a.redo() or { panic('redo missing') }
	b.apply_ops([r.operation.clone()])
	assert a.snapshot().text() == b.snapshot().text()
	assert a.snapshot().text() == 'abBAcd'
	mut c := buffer(8, 'abcd')
	mut d := buffer(9, 'abcd')
	del := c.edit([edit(1, 3, '')])
	insert := d.edit([edit(2, 2, '🙂')])
	c.apply_ops([insert.clone()])
	d.apply_ops([del.clone()])
	assert c.snapshot().text() == 'a🙂d' && d.snapshot().text() == c.snapshot().text()
	mut sender := buffer(8, '')
	sender.set_group_interval(0)
	one := sender.edit([edit(0, 0, 'one')])
	two := sender.edit([edit(3, 3, 'two')])
	three := sender.edit([edit(6, 6, 'three')])
	mut receiver := buffer(9, '')
	receiver.apply_ops([three.clone(), two.clone()])
	assert receiver.has_deferred_ops()
	assert receiver.snapshot().is_empty()
	receiver.apply_ops([one.clone()])
	assert !receiver.has_deferred_ops()
	assert receiver.snapshot().text() == 'onetwothree'
	receiver.apply_ops([one.clone(), two.clone(), three.clone()])
	assert receiver.snapshot().text() == 'onetwothree'
	mut x := buffer(8, '0123456789')
	mut y := buffer(9, '0123456789')
	multi := x.edit([edit(1, 3, 'ab'), edit(5, 7, 'XY')])
	parallel := y.edit([edit(2, 8, 'Z')])
	x.apply_ops([parallel.clone()])
	y.apply_ops([multi.clone()])
	assert x.snapshot().text() == y.snapshot().text()
}

fn check_waiting() {
	mut a := buffer(8, 'abc')
	mut b := buffer(9, 'abc')
	op := a.edit([edit(3, 3, '!')])
	task := b.wait_for_edits([op.timestamp()])
	assert !(task.poll() or { panic(err) })
	version_task := b.wait_for_version(a.version())
	anchor_task := b.wait_for_anchors([a.snapshot().anchor_after(3)])
	b.apply_ops([op.clone()])
	assert task.poll() or { panic(err) }
	assert version_task.poll() or { panic(err) }
	assert anchor_task.poll() or { panic(err) }
	pending := b.wait_for_edits([tb.Lamport{999, 8}])
	b.give_up_waiting()
	if _ := pending.poll() {
		panic('cancellation accepted')
	} else {
		assert err.msg() == 'gave up waiting for edits'
	}
	b.give_up_waiting()
	canceled := dropped_wait()
	if _ := canceled.poll() {
		panic('buffer drop did not cancel')
	} else {
		assert err.msg() == 'gave up waiting for version'
	}
}

fn dropped_wait() tb.WaitTask {
	mut b := buffer(8, '')
	mut version := tb.Global{}
	version.observe(tb.Lamport{10, 9})
	return b.wait_for_version(version)
}

fn check_shared_ownership() {
	text := tb.shared_text('shared'.to_owned())
	assert text.strong_count() == 1
	{
		shared_copy := text.clone()
		assert shared_copy.strong_count() == 2
		assert shared_copy.str() == 'shared'
	}
	assert text.strong_count() == 1
	weak := text.downgrade()
	assert weak_text_owners(&weak) == 1
	dead := make_weak()
	assert dead.upgrade() == none
	snapshot, text_copy, version := owned_after_buffer_drop()
	assert snapshot.text() == 'retained'
	assert text_copy == 'retained'
	assert version.observed(tb.Lamport{1, 0})
	mut iterator := independent_iterator()
	assert iterator.next() != none
}

fn owned_after_buffer_drop() (tb.BufferSnapshot, string, tb.Global) {
	owner := buffer(8, 'retained')
	return owner.snapshot(), owner.base_text(), owner.version()
}

fn independent_iterator() tb.Edits {
	mut owner := buffer(8, 'before')
	since := owner.version()
	owner.edit([edit(0, 6, 'after')])
	snapshot := owner.snapshot()
	return snapshot.edits_iterator(&since, tb.Range[tb.Anchor]{tb.anchor_min(owner.remote_id()), tb.anchor_max(owner.remote_id())})
}

fn make_weak() arc.Weak[string] {
	text := tb.shared_text('temporary'.to_owned())
	return text.downgrade()
}

// Upgrading a Weak creates a strong owner. Keep that owner inside this helper
// so a comparison temporary cannot retain the allocation under observation.
fn weak_text_owners(weak &arc.Weak[string]) u64 {
	if owner := weak.upgrade() {
		defer { drop_owned(owner) }
		return owner.strong_count() - 1
	}
	return 0
}

fn retained_operation(payload string, timestamp tb.Lamport, version tb.Global) (tb.Operation, arc.Weak[string]) {
	text := tb.shared_text(payload)
	weak := text.downgrade()
	return tb.edit_operation(tb.EditOperation{ timestamp: timestamp, version: version, ranges: [tb.Range[int]{0, 0}], new_text: [text] }), weak
}

fn history_weak_after_scope() arc.Weak[string] {
	mut owner := buffer(8, 'original')
	operation, weak := retained_operation('history payload', tb.Lamport{2, 7}, tb.Global{})
	owner.history.push(operation)
	assert weak_text_owners(&weak) == 1
	return weak
}

fn check_buffer_resource_cleanup() {
	mut edited := buffer(8, '')
	local_edit := edited.edit([edit(0, 0, 'local')])
	local_weak := local_edit.edit.new_text[0].downgrade()
	assert weak_text_owners(&local_weak) == 2
	drop_owned(local_edit)
	assert weak_text_owners(&local_weak) == 1
	edited.drop()
	assert weak_text_owners(&local_weak) == 0

	mut owner := buffer(8, 'original')
	operation, history_weak := retained_operation('history payload', tb.Lamport{2, 7}, tb.Global{})
	owner.history.push(operation)
	assert weak_text_owners(&history_weak) == 1
	owner.drop()
	assert weak_text_owners(&history_weak) == 0
	owner.drop()
	scoped := history_weak_after_scope()
	assert weak_text_owners(&scoped) == 0

	mut deferred := buffer(8, '')
	mut dependency := tb.Global{}
	dependency.observe(tb.Lamport{1, 7})
	pending, pending_weak := retained_operation('pending', tb.Lamport{2, 7}, dependency)
	deferred.apply_ops([pending])
	assert deferred.deferred_ops_len() == 1
	assert weak_text_owners(&pending_weak) == 2
	retained := deferred.into_snapshot()
	assert retained.text() == ''
	assert weak_text_owners(&pending_weak) == 0

	mut resolved := buffer(8, '')
	mut required := tb.Global{}
	required.observe(tb.Lamport{1, 7})
	child, child_weak := retained_operation('child', tb.Lamport{2, 7}, required)
	resolved.apply_ops([child])
	assert weak_text_owners(&child_weak) == 2
	parent, parent_weak := retained_operation('parent', tb.Lamport{1, 7}, tb.Global{})
	resolved.apply_ops([parent])
	assert resolved.deferred_ops_len() == 0
	assert weak_text_owners(&child_weak) == 1
	assert weak_text_owners(&parent_weak) == 1
	resolved.drop()
	assert weak_text_owners(&child_weak) == 0
	assert weak_text_owners(&parent_weak) == 0
}

fn check_debug() {
	mut state := tb.GlobalDebugRanges{}
	key := tb.DebugKey.new('tag', u64(123))
	state.insert(key.clone(), []tb.Range[tb.Anchor]{}, tb.shared_text('one'))
	state.insert(key.clone(), []tb.Range[tb.Anchor]{}, tb.shared_text('two'))
	assert state.ranges.len == 1 && state.ranges[0].occurrence_index == 0
	state.remove(&key)
	assert state.ranges.len == 0
}
