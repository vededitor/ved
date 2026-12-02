// vtest vflags: -ownership
module textcore

fn test_normalization_coordinates_and_borrowed_iteration() {
	mut b:=new_buffer(8,buffer_id(1) or { panic(err) },'a😀b\r\né\rc')
	assert b.snapshot().text()=='a😀b\né\nc'
	assert b.snapshot().get_line_ending()==.windows
	assert b.snapshot().text_with_line_endings()=='a😀b\r\né\r\nc'
	assert b.snapshot().offset_to_offset_utf16(5).value==3
	assert b.snapshot().offset_utf16_to_offset(OffsetUtf16{2})==2
	assert b.snapshot().offset_to_offset_utf16(2).value==2
	assert b.snapshot().offset_to_point(2)==Point{0,2}
	assert b.snapshot().point_to_offset(Point{0,2})==2
	assert b.snapshot().clip_offset_utf16(OffsetUtf16{2},.left).value==1
	assert b.snapshot().clip_offset_utf16(OffsetUtf16{2},.right).value==3
	assert b.snapshot().point_from_external_input(0,2)==Point{0,5}
	assert b.snapshot().point_utf16_to_offset(PointUtf16{0,3})==5
	assert b.snapshot().line_len(0)==6
	assert b.snapshot().row_count()==3
	{
		mut chars:=b.snapshot().chars_for_range(Range{1,5})
		assert chars.next() or { panic('missing emoji') }==rune(0x1f600)
		assert chars.next()==none
	}
	b.edit([input_edit(0,1,'A')])
	assert b.snapshot().text()=='A😀b\né\nc'
}
fn test_concurrent_insertions_converge_and_snapshot_shares() {
	mut a:=new_buffer(8,buffer_id(2) or { panic(err) },'ab')
	mut b:=new_buffer(9,buffer_id(2) or { panic(err) },'ab')
	before:=a.snapshot().clone()
	op_a:=a.edit([input_edit(1,1,'A')])
	op_b:=b.edit([input_edit(1,1,'B')])
	a.apply_ops([op_b.clone()])
	b.apply_ops([op_a.clone()])
	assert a.snapshot().text()=='aBAb'
	assert b.snapshot().text()==a.snapshot().text()
	assert before.text()=='ab'
	// Duplicate delivery is idempotent.
	a.apply_ops([op_a.clone(),op_b.clone()])
	assert a.snapshot().text()=='aBAb'
	assert a.snapshot().rope_for_version(&before.version).text()=='ab'
}
fn test_causal_queue_and_version_waiters() {
	mut a:=new_buffer(8,buffer_id(3) or { panic(err) },'ab')
	mut b:=new_buffer(9,buffer_id(3) or { panic(err) },'ab')
	a.set_group_interval(0)
	first:=a.edit([input_edit(1,1,'X')])
	second:=a.edit([input_edit(2,2,'Y')])
	ticket:=b.wait_for_edits([second.timestamp()])
	version_ticket:=b.wait_for_version(a.version())
	b.apply_ops([second.clone()])
	assert b.has_deferred_ops()
	assert b.snapshot().text()=='ab'
	assert !(ticket.result() or { panic(err) })
	b.apply_ops([first.clone()])
	assert !b.has_deferred_ops()
	assert b.snapshot().text()=='aXYb'
	assert ticket.result() or { panic(err) }
	assert version_ticket.result() or { panic(err) }
}
fn test_concurrent_insertion_survives_unobserving_deletion() {
	mut a:=new_buffer(8,buffer_id(4) or { panic(err) },'abc')
	mut b:=new_buffer(9,buffer_id(4) or { panic(err) },'abc')
	insert:=a.edit([input_edit(1,1,'X')])
	delete:=b.edit([input_edit(1,2,'')])
	a.apply_ops([delete.clone()])
	b.apply_ops([insert.clone()])
	assert a.snapshot().text()=='aXc'
	assert b.snapshot().text()=='aXc'
}
fn test_undo_redo_and_historical_visibility() {
	mut a:=new_buffer(8,buffer_id(5) or { panic(err) },'abc')
	mut b:=new_buffer(9,buffer_id(5) or { panic(err) },'abc')
	a.set_group_interval(0)
	edit:=a.edit([input_edit(1,2,'XY')])
	edited_version:=a.version()
	assert a.snapshot().text()=='aXYc'
	undone:=a.undo() or { panic('missing undo') }
	assert a.snapshot().text()=='abc'
	assert a.snapshot().rope_for_version(&edited_version).text()=='aXYc'
	// Undo cannot run on a replica that has not yet seen its edit.
	b.apply_ops([undone.operation.clone()])
	assert b.has_deferred_ops()
	b.apply_ops([edit.clone()])
	assert b.snapshot().text()=='abc'
	assert !b.has_deferred_ops()
	redone:=a.redo() or { panic('missing redo') }
	b.apply_ops([redone.operation.clone()])
	assert a.snapshot().text()=='aXYc'
	assert b.snapshot().text()=='aXYc'
	b.apply_ops([undone.operation.clone(),redone.operation.clone()])
	assert b.snapshot().text()=='aXYc'
}
fn test_anchor_bias_and_deleted_identity() {
	mut b:=new_buffer(8,buffer_id(6) or { panic(err) },'ab')
	left:=b.snapshot().anchor_before(1)
	right:=b.snapshot().anchor_after(1)
	b.edit([input_edit(1,1,'X')])
	assert b.snapshot().offset_for_anchor(left)==1
	assert b.snapshot().offset_for_anchor(right)==2
	b.edit([input_edit(0,3,'')])
	assert b.snapshot().can_resolve(left)
	assert b.snapshot().offset_for_anchor(left)==0
	assert b.snapshot().offset_for_anchor(right)==0
}
fn test_ranges_patches_and_fast_forward() {
	mut b:=new_buffer(8,buffer_id(7) or { panic(err) },'abcdef')
	b.set_group_interval(0)
	initial:=b.version()
	op:=b.edit([input_edit(1,2,'XY'),input_edit(4,5,'Z')])
	assert b.snapshot().text()=='aXYcdZf'
	changes:=b.snapshot().edits_since(&initial)
	assert changes.len==2
	assert changes[0]==Edit{old:Range{1,2},new:Range{1,3}}
	assert changes[1]==Edit{old:Range{4,5},new:Range{5,6}}
	ids:=[op.timestamp()]
	ranges:=b.edited_ranges_for_edit_ids(&ids)
	assert ranges.len==2
	assert ranges[0]==Range{1,3}
	updated:=b.snapshot_with_edits([input_edit(0,1,'A')])
	assert updated.did_edit
	assert b.snapshot().text()=='aXYcdZf'
	b.fast_forward(updated)
	assert b.snapshot().text()=='AXYcdZf'
}
fn abandoned_ticket() WaitTicket {
	mut b:=new_buffer(8,buffer_id(8) or { panic(err) },'')
	return b.wait_for_edits([Lamport{value:99,replica_id:9}])
}
fn test_waiter_cancellation_and_shared_text() {
	ticket:=abandoned_ticket()
	mut cancelled:=false
	ticket.result() or { cancelled=err.msg()=='gave up waiting for edits';false }
	assert cancelled
	text:=shared_text('owned')
	clone:=text.clone()
	assert text.shares(&clone)
	assert text.strong_count()==2
	assert normalize_arc(text.clone()).shares(&text)
	assert normalize_arc(shared_text('a\r\nb')).text()=='a\nb'
}
fn test_history_grouping_and_parent_transactions() {
	mut b:=new_buffer(8,buffer_id(9) or { panic(err) },'')
	b.set_group_interval(100)
	b.start_transaction_at(0) or { panic('outer transaction') }
	b.edit([input_edit(0,0,'a')])
	first:=b.end_transaction_at(10) or { panic('first transaction') }
	b.start_transaction_at(20) or { panic('outer transaction') }
	b.edit([input_edit(1,1,'b')])
	second:=b.end_transaction_at(30) or { panic('second transaction') }
	assert first.id==second.id
	undone:=b.undo() or { panic('grouped undo') }
	assert b.snapshot().text()==''
	assert undone.id==first.id
	parent:=b.push_empty_transaction(40)
	assert b.peek_redo_stack()!=none
	b.forget_transaction(parent) or { panic('forget parent') }
	b.redo() or { panic('redo grouped') }
	assert b.snapshot().text()=='ab'
}
fn test_indentation_prefix_and_debug_occurrence() {
	b:=new_buffer(8,buffer_id(10) or { panic(err) },'\t  Alpha\n\u00a0\n')
	indent:=b.snapshot().line_indent_for_row(0)
	assert indent.tabs==1 && indent.spaces==2 && !indent.line_blank
	assert indent.len(4)==6
	assert b.snapshot().is_line_blank(1)
	needle:='ALPHABET'
	assert b.snapshot().common_prefix_at(8,&needle)==Range{3,8}
	mut debug:=GlobalDebugRanges{}
	key:=debug_key(1,42)
	ranges:=[Range{3,8}]
	b.snapshot().debug(mut debug,key,&ranges,'first')
	assert debug.ranges.len==1 && debug.ranges[0].occurrence_index==0
	b.snapshot().debug(mut debug,key,&ranges,'second')
	assert debug.ranges.len==1 && debug.ranges[0].occurrence_index==0
	debug.remove_all_with_key_type(1)
	assert debug.ranges.len==0
}

fn test_branch_low_lamport_preserves_local_edit_positions() {
	mut original:=new_buffer(8,buffer_id(11) or { panic(err) },'ab')
	original.set_group_interval(0)
	original.edit([input_edit(0,0,'x')])
	original.edit([input_edit(0,0,'y')])
	original.edit([input_edit(0,0,'z')])
	mut branch:=original.branch()
	branch.edit([input_edit(0,0,'!')])
	assert branch.snapshot().text()=='!zyxab'
	assert original.snapshot().text()=='zyxab'
}

__global (
	test_textcore_host_releases int
	test_textcore_subscription_releases int
	test_textcore_published int
)
fn fixture_subscription_open(id u64) !u64 { assert id==77;return 123 }
fn fixture_subscription_publish(id u64,patch &[]Edit) ! {
	assert id==77
	test_textcore_published+=patch.len
}
fn fixture_subscription_release(host u64,id u64) {
	assert host==77 && id==123
	test_textcore_subscription_releases++
}
fn fixture_subscription_host_release(id u64) { assert id==77;test_textcore_host_releases++ }
fn make_subscription_with_buffer_dropped() Subscription {
	mut buffer:=new_buffer(8,buffer_id(12) or { panic(err) },'abc')
	buffer.set_subscription_host(subscription_host(77,SubscriptionCallbacks{
		subscribe:fixture_subscription_open,publish:fixture_subscription_publish,
		release_subscription:fixture_subscription_release,release_host:fixture_subscription_host_release
	}))
	sub:=buffer.subscribe() or { panic(err) }
	buffer.edit([input_edit(0,1,'Z')])
	return sub
}
fn test_subscription_keeps_host_alive_and_releases_once() {
	test_textcore_host_releases=0
	test_textcore_subscription_releases=0
	test_textcore_published=0
	{
		sub:=make_subscription_with_buffer_dropped()
		assert sub.id==123
		assert test_textcore_host_releases==0
		assert test_textcore_subscription_releases==0
		assert test_textcore_published>0
	}
	assert test_textcore_subscription_releases==1
	assert test_textcore_host_releases==1
}
fn test_buffer_drop_releases_snapshot_tree_owner() {
	mut reference:=new_buffer(8,buffer_id(13) or { panic(err) },'abc')
	shared:=reference.snapshot().clone()
	assert shared.tree.strong_count()==2
	{
		branch:=reference.branch()
		assert branch.snapshot().tree.strong_count()==3
	}
	assert shared.tree.strong_count()==2
	drop_owned(reference)
	assert shared.tree.strong_count()==1
}

fn test_grapheme_point_clipping_preserves_combining_clusters() {
	b:=new_buffer(8,buffer_id(14) or { panic(err) },'e\u0301x')
	assert b.snapshot().clip_offset(1,.left)==1
	assert b.snapshot().clip_point(Point{0,1},.left)==Point{0,0}
	assert b.snapshot().clip_point(Point{0,1},.right)==Point{0,3}
}

fn test_undo_patch_after_version_observation_and_max_count_wins() {
	mut buffer:=new_buffer(8,buffer_id(15) or { panic(err) },'abc')
	operation:=buffer.edit([input_edit(1,2,'XY')])
	mut snapshot:=buffer.snapshot().clone()
	before:=snapshot.version.clone()
	undo:=UndoOperation{timestamp:Lamport{value:100,replica_id:8},version:before.clone(),
		counts:[UndoCount{edit_id:operation.timestamp(),count:3}]}
	// Local undo observes the operation before applying visibility changes.
	snapshot.version.observe(undo.timestamp)
	patch:=snapshot.apply_undo(&undo)
	assert patch==[Edit{old:Range{1,3},new:Range{1,2}}]
	assert snapshot.text()=='abc'
	assert snapshot.rope_for_version(&before).text()=='aXYc'
	older_count:=UndoOperation{timestamp:Lamport{value:101,replica_id:8},version:snapshot.version.clone(),
		counts:[UndoCount{edit_id:operation.timestamp(),count:2}]}
	snapshot.version.observe(older_count.timestamp)
	assert snapshot.apply_undo(&older_count).len==0
	assert snapshot.text()=='abc'
}
