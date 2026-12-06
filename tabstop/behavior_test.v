module tabstop

import sync.arc

fn test_empty_unknown_and_single_stop_wrap() {
	mut stops := new_map()
	assert stops.next(none) == none
	assert stops.prev(none) == none
	handle := new_focus_handle(1, 0, true)
	stops.insert(&handle)
	assert stops.next(none) or { panic('missing next') }.id == 1
	assert stops.prev(none) or { panic('missing prev') }.id == 1
	assert stops.next(u64(999)) or { panic('missing unknown next') }.id == 1
	assert stops.prev(u64(999)) or { panic('missing unknown prev') }.id == 1
	assert stops.next(u64(1)) or { panic('missing wrapped next') }.id == 1
	assert stops.prev(u64(1)) or { panic('missing wrapped prev') }.id == 1
}

fn test_stable_order_skips_non_stops_and_wraps_both_directions() {
	mut stops := new_map()
	for id, index in [i64(0), 1, 1, 0, 2, 0, 2] {
		handle := new_focus_handle(u64(id), index, id !in [3, 4])
		stops.insert(&handle)
	}
	mut previous := ?u64(none)
	mut found := []u64{}
	for _ in 0 .. 6 {
		handle := stops.next(previous) or { panic('missing next') }
		previous = handle.id
		found << handle.id
	}
	assert found == [u64(0), 5, 1, 2, 6, 0]
	previous = none
	mut reversed := []u64{}
	for _ in 0 .. 6 {
		handle := stops.prev(previous) or { panic('missing prev') }
		previous = handle.id
		reversed << handle.id
	}
	assert reversed == [u64(6), 2, 1, 5, 0, 6]
	assert stops.tab_stop_count() == 5
}

fn test_group_paths_are_lexicographic_and_insertion_breaks_ties() {
	mut stops := new_map()
	a := new_focus_handle(1, 5, true)
	b := new_focus_handle(2, -10, true)
	c := new_focus_handle(3, 0, true)
	d := new_focus_handle(4, 5, true)
	stops.insert(&a)
	stops.begin_group(0)
	stops.insert(&b)
	stops.begin_group(-1)
	stops.insert(&c)
	stops.end_group()
	stops.end_group()
	stops.insert(&d)
	mut previous := ?u64(none)
	mut ids := []u64{}
	for _ in 0 .. 4 {
		handle := stops.next(previous) or { panic('missing group next') }
		ids << handle.id
		previous = handle.id
	}
	assert ids == [u64(2), 3, 1, 4]
	assert stops.paint_index() == 8
}

fn test_duplicate_focus_uses_latest_insertion_for_start_and_count() {
	mut stops := new_map()
	first := new_focus_handle(1, 5, true)
	middle := new_focus_handle(2, 3, true)
	latest := new_focus_handle(1, 0, false)
	stops.insert(&first)
	stops.insert(&middle)
	stops.insert(&latest)
	assert stops.tab_stop_count() == 1
	assert stops.next(u64(1)) or { panic('missing next') }.id == 2
	assert stops.prev(u64(1)) or { panic('missing prev') }.id == 1
	assert stops.tab_stop_count() == 1
	newest := new_focus_handle(1, 10, true)
	stops.insert(&newest)
	assert stops.next(u64(1)) or { panic('missing wrapped next') }.id == 2
	assert stops.tab_stop_count() == 2
}

fn test_replay_records_all_operations_and_clear_resets_groups() {
	handle := new_focus_handle(9, -3, true)
	operations := [group_operation(8), insert_operation(&handle), group_end_operation(), group_end_operation()]
	mut stops := new_map()
	stops.replay(&operations)
	assert stops.paint_index() == 4
	assert stops.next(none) or { panic('missing replay') }.id == 9
	stops.clear()
	assert stops.paint_index() == 0
	assert stops.tab_stop_count() == 0
	assert stops.next(none) == none
	stops.insert(&handle)
	assert stops.nodes[0].path == [i64(-3)]
}

fn test_path_comparison_and_optional_handle_borrow() {
	a := TabStopNode{path: [i64(1)], node_insertion_index: 2}
	b := TabStopNode{path: [i64(1), 0], node_insertion_index: 0}
	c := TabStopNode{path: [i64(1)], node_insertion_index: 3}
	assert a.cmp(&b) == -1
	assert b.cmp(&a) == 1
	assert a.cmp(&c) == -1
	assert c.partial_cmp(&a) or { panic('missing order') } == 1
	assert a.cmp(&a) == 0
	handle := new_focus_handle(5, 2, true)
	operation := insert_operation(&handle)
	assert operation.focus_handle() or { panic('missing operation handle') }.id == 5
	group := group_operation(2)
	assert group.focus_handle() == none
}

fn retain_returned_focus() (FocusHandle, arc.Weak[FocusResource]) {
	handle := new_focus_handle(7, 0, true)
	weak := handle.resource.downgrade()
	mut stops := new_map()
	stops.insert(&handle)
	assert handle.resource.strong_count() == 2
	returned := stops.next(none) or { panic('missing returned focus') }
	assert handle.resource.strong_count() == 3
	stops.clear()
	assert handle.resource.strong_count() == 2
	return returned, weak
}

fn release_returned_focus() arc.Weak[FocusResource] {
	handle, weak := retain_returned_focus()
	assert handle.resource.strong_count() == 1
	assert handle.id == 7
	return weak
}

fn test_focus_leases_drop_on_clear_and_scope_exit() {
	weak := release_returned_focus()
	assert weak.upgrade() == none
}

fn all_disabled() arc.Weak[FocusResource] {
	handle := new_focus_handle(1, 0, false)
	mut stops := new_map()
	stops.insert(&handle)
	assert stops.next(none) == none
	assert stops.prev(none) == none
	return handle.resource.downgrade()
}

fn test_disabled_focus_leases_drop_without_navigation() {
	weak := all_disabled()
	assert weak.upgrade() == none
}

fn cloned_operation() (TabStopOperation, arc.Weak[FocusResource]) {
	handle := new_focus_handle(81, 3, true)
	operation := insert_operation(&handle)
	copy := operation.clone()
	assert handle.resource.strong_count() == 3
	return copy, handle.resource.downgrade()
}

fn dropped_cloned_operation() arc.Weak[FocusResource] {
	copy, weak := cloned_operation()
	handle := copy.focus_handle() or { panic('missing cloned focus') }
	assert handle.id == 81 && handle.resource.strong_count() == 1
	return weak
}

fn test_operation_clone_keeps_shared_focus_and_drops_independently() {
	weak := dropped_cloned_operation()
	assert weak.upgrade() == none
	group := group_operation(7)
	copy := group.clone()
	assert copy.kind == .group && copy.tab_index == 7 && copy.handles.len == 0
	end := group_end_operation()
	end_copy := end.clone()
	assert end_copy.kind == .group_end
}

fn cloned_node() TabStopNode {
	node := TabStopNode{path: [i64(2), 5, 9], node_insertion_index: 3, tab_stop: true}
	return node.clone()
}

fn test_node_clone_owns_independent_path_storage() {
	copy := cloned_node()
	assert copy.path == [i64(2), 5, 9]
	assert copy.node_insertion_index == 3 && copy.tab_stop
}
