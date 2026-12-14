// SPDX-License-Identifier: Apache-2.0
module gpuilist

import sync.arc

pub fn new_state(item_count int, alignment ListAlignment, overdraw f32) ListState {
	assert item_count >= 0
	state := ListState{ core: arc.new(StateCore{ borrowed: arc.new_atomic(false), state: StateInner{ items: tree_from_items([]ListItem{}), alignment: alignment, overdraw: overdraw } }) }
	splice(&state, IndexRange{}, item_count)
	return state
}

pub fn state_debug(_state &ListState) string { return 'ListState' }

fn enter_state(state &ListState) {
	core := state.core.get()
	assert core.borrowed.compare_and_swap(false, true), 'ListState is already borrowed (Rust RefCell reentry)'
}

fn follow_is_following(state FollowState) bool { return state == .following }

fn follow_has_stopped(state FollowState) bool { return state == .stopped }

fn follow_start(state FollowState) FollowState {
	return if state == .stopped { .following } else { state }
}

fn follow_stop(state FollowState) FollowState {
	return if state == .following { .stopped } else { state }
}

fn reset_measuring(behavior ListMeasuringBehavior) ListMeasuringBehavior {
	return if behavior == .visible { .visible } else { .measure_pending }
}

pub fn measure_all(state ListState) ListState {
	mark_measure_all(&state)
	return state
}

fn mark_measure_all(state &ListState) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		core.state.measuring_behavior = .measure_pending
	}
}

pub fn with_uniform_item_height(state ListState, height f32) ListState {
	apply_uniform_item_height(&state, height)
	return state
}

pub fn reset(state &ListState, count int) {
	assert count >= 0
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		core.state.reset = true
		core.state.measuring_behavior = reset_measuring(core.state.measuring_behavior)
		set_scroll_anchor(mut core.state, none)
		core.state.scrollbar_drag_start_height = none
		old_count := tree_summary(&core.state.items).count
		inner_splice(mut core.state, IndexRange{ end: old_count }, count)
	}
}

pub fn reset_with_uniform_height(state &ListState, count int, height f32) {
	reset(state, count)
	apply_uniform_item_height(state, height)
}

pub fn apply_uniform_item_height(state &ListState, height f32) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		old := core.state.items.core.get()
		mut items := []ListItem{cap: old.items.len}
		for i in 0 .. old.items.len {
			items << ListItem{ size_hint: item_size_hint(&old.items[i]) or { Size{ height: height } }, focus: item_focus_handle(&old.items[i]) }
		}
		core.state.items = tree_from_items(items)
	}
}

pub fn remeasure(state &ListState) {
	remeasure_items_with_scroll_anchor(state, IndexRange{ end: item_count(state) }, .proportional)
}

pub fn remeasure_items(state &ListState, range IndexRange) {
	remeasure_items_with_scroll_anchor(state, range, .absolute)
}

pub fn remeasure_items_with_scroll_anchor(state &ListState, range IndexRange, mode ScrollAnchorMode) {
	assert range.start >= 0 && range.end >= range.start
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		inner_remeasure(mut core.state, range, mode)
	}
}

fn inner_remeasure(mut state StateInner, range IndexRange, mode ScrollAnchorMode) {
	if mut anchor := state.scroll_anchor {
		if range_contains(range, anchor.position.item_ix) {
			if mode == .absolute {
				anchor.pending = PendingScroll{ kind: .absolute, value: anchor.position.offset_in_item }
			} else {
				old := state.items.core.get()
				found := tree_find_count(&state.items, anchor.position.item_ix, .right)
				if found.index < old.items.len {
					if measured := item_size(&old.items[found.index]) {
						anchor.pending = PendingScroll{
							kind:  .proportional
							value: if measured.height > 0 {
								clamp_fraction(anchor.position.offset_in_item / measured.height)
							} else {
								0
							}
						}
					}
				}
			}
			state.scroll_anchor = anchor
		}
	}
	old := state.items.core.get()
	mut items := []ListItem{cap: old.items.len}
	for i in 0 .. old.items.len {
		if range_contains(range, i) {
			items << ListItem{ size_hint: item_size_hint(&old.items[i]), focus: item_focus_handle(&old.items[i]) }
		} else {
			items << clone_item(&old.items[i])
		}
	}
	state.items = tree_from_items(items)
	state.measuring_behavior = reset_measuring(state.measuring_behavior)
}

pub fn item_count(state &ListState) int {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		return tree_summary(&core.state.items).count
	}
}

pub fn is_scrolled_to_end(state &ListState) ?bool {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		bounds := core.state.last_layout_bounds or { return none }
		summary := tree_summary(&core.state.items)
		if summary.has_unknown_height { return none }
		padding := core.state.last_padding or { Edges{} }
		maximum := px_max(summary.height + padding.top + padding.bottom - bounds.size.height, 0)
		if maximum <= 0 { return none }
		return inner_scroll_top(&core.state, inner_logical_scroll_top(&core.state)) >= maximum
	}
}

pub fn splice(state &ListState, range IndexRange, count int) {
	assert range.start >= 0 && range.end >= range.start && count >= 0
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		inner_splice(mut core.state, range, count)
	}
}

fn inner_splice(mut state StateInner, range IndexRange, count int) {
	mut items := []ListItem{cap: count}
	for _ in 0 .. count { items << ListItem{} }
	state.items = tree_replace(&state.items, range.start, range.end, items)
	adjust_anchor_for_splice(mut state, range, count)
}

pub fn focus_entry(handle FocusHandle) FocusEntry { return FocusEntry{ handle: [handle] } }

pub struct FocusItems implements Owned {
pub:
	entries []FocusEntry
}

pub fn splice_focusable(state &ListState, range IndexRange, owners FocusItems) {
	splice_focusable_borrowed(&owners, state, range)
}

fn splice_focusable_borrowed(owners &FocusItems, state &ListState, range IndexRange) {
	assert range.start >= 0 && range.end >= range.start
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		mut items := []ListItem{cap: owners.entries.len}
		for i in 0 .. owners.entries.len {
			assert owners.entries[i].handle.len <= 1
			items << ListItem{ focus: owners.entries[i].handle.clone() }
		}
		core.state.items = tree_replace(&core.state.items, range.start, range.end, items)
		adjust_anchor_for_splice(mut core.state, range, owners.entries.len)
	}
}

fn adjust_anchor_for_splice(mut state StateInner, range IndexRange, count int) {
	if mut anchor := state.scroll_anchor {
		if anchor.provisional && range.start <= anchor.position.item_ix {
			anchor.provisional = false
			anchor.pending = none
		}
		if range_contains(range, anchor.position.item_ix) {
			anchor.position = ListOffset{ item_ix: range.start }
			anchor.pending = none
		} else if range.end <= anchor.position.item_ix {
			anchor.position.item_ix = anchor.position.item_ix - (range.end - range.start) + count
		}
		state.scroll_anchor = anchor
	}
}

pub fn set_scroll_handler(state &ListState, handler ScrollHandler) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		core.state.scroll_handler = [handler]
	}
}

pub fn set_item_measurement_readiness(state &ListState, readiness ItemReadiness) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		core.state.item_measurement_ready = [readiness]
	}
}

pub fn logical_scroll_top(state &ListState) ListOffset {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		return inner_logical_scroll_top(&core.state)
	}
}

fn inner_logical_scroll_top(state &StateInner) ListOffset {
	if anchor := state.scroll_anchor { return anchor.position }
	return ListOffset{
		item_ix: if state.alignment == .top {
			0
		} else {
			tree_summary(&state.items).count
		}
	}
}

fn inner_scroll_top(state &StateInner, top ListOffset) f32 {
	return tree_prefix(&state.items, top.item_ix).height + top.offset_in_item
}

fn is_item_ready(state &StateInner, index int, app &App) bool {
	if state.item_measurement_ready.len == 0 { return true }
	return state.item_measurement_ready[0].call(&state.item_measurement_ready[0].owner, index, app)
}

fn is_provisional(state &StateInner) bool {
	if anchor := state.scroll_anchor { return anchor.provisional }
	return false
}

fn set_scroll_anchor(mut state StateInner, position ?ListOffset) {
	value := position or {
		state.scroll_anchor = none
		return
	}
	mut pending := ?PendingScroll(none)
	if value.item_ix < tree_summary(&state.items).count {
		if anchor := state.scroll_anchor {
			if old_pending := anchor.pending {
				if old_pending.kind == .absolute || anchor.provisional {
					pending = PendingScroll{ kind: .absolute, value: value.offset_in_item }
				} else {
					old := state.items.core.get()
					found := tree_find_count(&state.items, value.item_ix, .right)
					if found.index < old.items.len {
						if hint := item_size_hint(&old.items[found.index]) {
							if hint.height > 0 {
								pending = PendingScroll{ kind: .proportional, value: clamp_fraction(value.offset_in_item / hint.height) }
							}
						}
					}
				}
			}
		}
	}
	state.scroll_anchor = ScrollAnchor{ position: value, pending: pending }
}

pub fn scroll_by(state &ListState, distance f32) {
	if distance == 0 { return }
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		top := inner_logical_scroll_top(&core.state)
		if distance < 0 { core.state.follow_state = follow_stop(core.state.follow_state) }
		cursor := tree_find_count(&core.state.items, top.item_ix, .right)
		position := cursor.start.height + top.offset_in_item
		next := px_max(position + distance, 0)
		mut found := SeekResult{}
		if next > position {
			assert pixel_cmp(next, cursor.start.height) >= 0, 'cannot seek backward'
			found = tree_find_height_from(&core.state.items, next, .right, cursor.index)
		} else {
			found = tree_find_height(&core.state.items, next, .right)
		}
		set_scroll_anchor(mut core.state, ListOffset{ item_ix: found.start.count, offset_in_item: next - found.start.height })
	}
}

pub fn scroll_to_end(state &ListState) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		set_scroll_anchor(mut core.state, ListOffset{ item_ix: tree_summary(&core.state.items).count })
	}
}

pub fn set_follow_mode(state &ListState, mode FollowMode) {
	if mode == .normal { pause_following_tail(state) }
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		core.state.follow_state = if mode == .normal { .normal } else { .following }
		if mode == .tail {
			set_scroll_anchor(mut core.state, ListOffset{ item_ix: tree_summary(&core.state.items).count })
		}
	}
}

pub fn pause_following_tail(state &ListState) {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		if follow_is_following(core.state.follow_state) {
			if mut anchor := core.state.scroll_anchor {
				anchor.pending_end = false
				core.state.scroll_anchor = anchor
			}
		}
		core.state.follow_state = follow_stop(core.state.follow_state)
	}
}

pub fn is_following_tail(state &ListState) bool {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		return follow_is_following(core.state.follow_state)
	}
}

pub fn scroll_to(state &ListState, offset ListOffset) {
	assert offset.item_ix >= 0
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		count := tree_summary(&core.state.items).count
		next := if offset.item_ix >= count { ListOffset{ item_ix: count } } else { offset }
		if next.item_ix < count { core.state.follow_state = follow_stop(core.state.follow_state) }
		set_scroll_anchor(mut core.state, next)
	}
}

pub fn scroll_to_reveal_item(state &ListState, index int) {
	assert index >= 0
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		mut top := inner_logical_scroll_top(&core.state)
		bounds := core.state.last_layout_bounds or { Bounds{} }
		padding := core.state.last_padding or { Edges{} }
		if index <= top.item_ix {
			top = ListOffset{ item_ix: index }
		} else {
			bottom := tree_prefix(&core.state.items, index + 1).height + padding.top
			goal := px_max(0, bottom - bounds.size.height + padding.bottom)
			found := tree_find_height(&core.state.items, goal, .left)
			if found.start.count >= top.item_ix {
				top = ListOffset{ item_ix: found.start.count, offset_in_item: goal - found.start.height }
			}
		}
		set_scroll_anchor(mut core.state, top)
	}
}

pub fn bounds_for_item(state &ListState, index int) ?Bounds {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		return inner_bounds_for_item(&core.state, index)
	}
}

fn inner_bounds_for_item(state &StateInner, index int) ?Bounds {
	bounds := state.last_layout_bounds or { Bounds{} }
	padding := state.last_padding or { Edges{} }
	top := inner_logical_scroll_top(state)
	if index < top.item_ix { return none }
	scroll := inner_scroll_top(state, top)
	found := tree_find_count(&state.items, index, .right)
	items := state.items.core.get()
	if found.index < items.items.len && found.start.count == index {
		if measured := item_size(&items.items[found.index]) {
			y := bounds.origin.y + found.start.height - scroll
			return Bounds{ origin: Point{ x: bounds.origin.x + padding.left, y: y }, size: Size{ width: bounds_right(bounds) - padding.right - (bounds.origin.x + padding.left), height: measured.height } }
		}
	}
	return none
}

pub fn viewport_bounds(state &ListState) Bounds {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		return core.state.last_layout_bounds or { Bounds{} }
	}
}

pub fn item_is_above_viewport(state &ListState, index int) ?bool {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		bounds := core.state.last_layout_bounds or { return none }
		if index < inner_logical_scroll_top(&core.state).item_ix { return true }
		item := inner_bounds_for_item(&core.state, index) or { return none }
		return bounds_bottom(item) <= bounds.origin.y
	}
}

pub fn item_is_below_viewport(state &ListState, index int) ?bool {
	enter_state(state)
	core := state.core.get()
	defer { core.borrowed.store(false) }
	rlock core.state {
		bounds := core.state.last_layout_bounds or { return none }
		if index < inner_logical_scroll_top(&core.state).item_ix { return false }
		item := inner_bounds_for_item(&core.state, index) or { return none }
		return item.origin.y >= bounds_bottom(bounds)
	}
}
