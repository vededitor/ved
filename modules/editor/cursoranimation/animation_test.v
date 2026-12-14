// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module cursoranimation

import math
import sync.arc

struct KeepSelection implements Drop, SelectionFilter {
	id u64
}

fn (mut filter KeepSelection) keep(id u64) bool {
	return filter.id == id
}

fn (mut filter KeepSelection) drop() {}

struct CapturedFilter implements Drop, SelectionFilter {
mut:
	owner arc.Arc[int]
	calls int
}

fn (mut filter CapturedFilter) keep(_ u64) bool {
	assert *filter.owner.get() == 42
	filter.calls++
	return filter.calls == 1
}

fn (mut filter CapturedFilter) drop() {
	filter.owner.drop()
}

fn retain_with_captured_owner(mut states CursorAnimationStates) arc.Weak[int] {
	owner := arc.new(42)
	weak := owner.downgrade()
	states.retain(CapturedFilter{ owner: owner })
	return weak
}

fn viewport() CursorViewport {
	return new_viewport(Point{}, Bounds{Point{}, 800, 600}, DoublePoint{}, DoublePoint{}, 20, 10)
}

fn test_damped_spring_closed_form_and_reset_edges() {
	mut spring := DampedSpringAnimation{ position: 10 }
	assert spring.update(0.016, 0.125)
	assert f32_abs(spring.position - f32(9.06135231222454)) < 0.00001
	assert f32_abs(spring.velocity - f32(-98.18862188061303)) < 0.0001
	spring.reset()
	assert spring.position == 0 && spring.velocity == 0
	spring.position = 10
	assert !spring.update(-0.01, 0.125)
	assert spring.position == 0 && spring.velocity == 0
	spring.position = 10
	assert !spring.update(0.125, 0.125)
	spring.position = 10
	assert !spring.update(f32(math.nan()), 0.125)
	spring.position = 0.005
	assert !spring.update(0, 0.125)
	assert spring.position == 0.005
}

fn test_first_frame_snaps_and_later_move_animates_to_target() {
	mut state := new_state()
	view := viewport()
	first := state.update(LogicalCursorPosition{0, 0}, Bounds{Point{0, 0}, 2, 20}, view, 0)
	assert first == none
	assert !state.active
	moved := state.update(LogicalCursorPosition{0, 8}, Bounds{Point{80, 0}, 2, 20}, view, 16_000_000)
	assert moved != none
	assert state.active
	for frame in 2 .. 120 {
		_ = state.update(LogicalCursorPosition{0, 8}, Bounds{Point{80, 0}, 2, 20}, view, u64(frame) * 16_000_000)
	}
	assert !state.active
	assert state.corners[0].current_position == AnimationPoint{80, 0}
	assert state.corners[2].current_position == AnimationPoint{82, 20}
}

fn test_viewport_scroll_translates_without_starting_animation() {
	mut state := new_state()
	view := viewport()
	_ = state.update(LogicalCursorPosition{5, 0}, Bounds{Point{0, 100}, 2, 20}, view, 100)
	scrolled := CursorViewport{ ...view, scroll_position: DoublePoint{0, 1}, scroll_pixel_position: DoublePoint{0, 20} }
	result := state.update(LogicalCursorPosition{5, 0}, Bounds{Point{0, 80}, 2, 20}, scrolled, 200)
	assert result == none
	assert state.corners[0].current_position.y == 80
	assert !state.active
}

fn test_active_scroll_translates_corners_without_changing_momentum() {
	mut state := new_state()
	view := viewport()
	_ = state.update(LogicalCursorPosition{5, 0}, Bounds{Point{0, 100}, 2, 20}, view, 0)
	_ = state.update(LogicalCursorPosition{5, 8}, Bounds{Point{80, 100}, 2, 20}, view, 0)
	_ = state.update(LogicalCursorPosition{5, 8}, Bounds{Point{80, 100}, 2, 20}, view, 16_000_000)
	assert state.active
	before := state.clone()
	assert before.corners[0].horizontal_animation.velocity != 0
	scrolled := CursorViewport{ ...view, scroll_position: DoublePoint{0, 1}, scroll_pixel_position: DoublePoint{0, 20} }
	_ = state.update(LogicalCursorPosition{5, 8}, Bounds{Point{80, 80}, 2, 20}, scrolled, 16_000_000)
	assert state.active
	for index, corner in state.corners {
		assert corner.current_position.x == before.corners[index].current_position.x
		assert corner.current_position.y == before.corners[index].current_position.y - 20
		assert corner.target_position.y == before.corners[index].target_position.y - 20
		assert corner.horizontal_animation.velocity == before.corners[index].horizontal_animation.velocity
		assert corner.vertical_animation.velocity == before.corners[index].vertical_animation.velocity
	}
}

fn test_short_retarget_preserves_existing_momentum() {
	mut state := new_state()
	view := viewport()
	_ = state.update(LogicalCursorPosition{}, Bounds{Point{}, 2, 20}, view, 0)
	_ = state.update(LogicalCursorPosition{0, 2}, Bounds{Point{20, 0}, 2, 20}, view, 0)
	_ = state.update(LogicalCursorPosition{0, 2}, Bounds{Point{20, 0}, 2, 20}, view, 16_000_000)
	before := state.clone()
	assert before.corners[0].horizontal_animation.velocity != 0
	_ = state.update(LogicalCursorPosition{0, 3}, Bounds{Point{22, 0}, 2, 20}, view, 16_000_000)
	for index, corner in state.corners {
		assert corner.animation_length <= animation_reset_threshold_seconds
		assert corner.horizontal_animation.velocity == before.corners[index].horizontal_animation.velocity
	}
}

fn test_layout_change_and_invalid_geometry_reset_animation() {
	mut state := new_state()
	view := viewport()
	_ = state.update(LogicalCursorPosition{0, 0}, Bounds{Point{}, 2, 20}, view, 0)
	_ = state.update(LogicalCursorPosition{4, 8}, Bounds{Point{80, 80}, 2, 20}, view, 100)
	assert state.active
	resized := CursorViewport{ ...view, line_height: 22 }
	result := state.update(LogicalCursorPosition{4, 8}, Bounds{Point{80, 88}, 2, 22}, resized, 200)
	assert result == none && !state.active
	_ = state.update(LogicalCursorPosition{}, Bounds{Point{}, 0, 20}, view, 300)
	assert state.target_geometry == none && state.last_frame_at == none
	_ = state.update(LogicalCursorPosition{}, Bounds{Point{f32(math.nan()), 0}, 2, 20}, view, 400)
	assert state.target_geometry == none
}

fn test_elapsed_frames_are_checked_and_capped() {
	mut state := new_state()
	state.last_frame_at = u64(100)
	assert state.elapsed_since_last_frame(99) == 0
	assert state.elapsed_since_last_frame(110) == 10
	assert state.elapsed_since_last_frame(1_000_000_000) == 33_000_000
}

fn test_mouse_selection_inherits_an_independent_snapshot() {
	mut states := new_states()
	view := viewport()
	states.reconcile_newest_selection(u64(1))
	_ = states.update(1, LogicalCursorPosition{}, Bounds{Point{}, 2, 20}, view, 0)
	_ = states.update(1, LogicalCursorPosition{0, 8}, Bounds{Point{80, 0}, 2, 20}, view, 100)
	states.capture_newest_state()
	states.remove(1)
	states.reconcile_newest_selection(u64(2))
	assert 2 in states.states
	original := states.states[2].clone()
	_ = states.update(2, LogicalCursorPosition{4, 8}, Bounds{Point{80, 80}, 2, 20}, view, 200)
	assert states.states[2].corners[0].target_position != original.corners[0].target_position
	states.reconcile_newest_selection(u64(3))
	states.retain(KeepSelection{ id: 3 })
	assert 2 !in states.states && 3 in states.states
	states.clear()
	assert states.states.len == 0 && states.newest_state == none
}

fn test_existing_newest_selection_keeps_its_own_state() {
	mut states := new_states()
	view := viewport()
	states.reconcile_newest_selection(u64(1))
	_ = states.update(1, LogicalCursorPosition{}, Bounds{Point{}, 2, 20}, view, 0)
	states.capture_newest_state()
	_ = states.update(2, LogicalCursorPosition{0, 8}, Bounds{Point{80, 0}, 2, 20}, view, 0)
	states.reconcile_newest_selection(u64(2))
	assert states.states[2].corners[0].current_position == AnimationPoint{80, 0}
	assert states.states[1].corners[0].current_position == AnimationPoint{}
}

fn test_retention_predicate_preserves_mutable_state_and_releases_capture() {
	mut states := new_states()
	view := viewport()
	_ = states.update(1, LogicalCursorPosition{}, Bounds{Point{}, 2, 20}, view, 0)
	_ = states.update(2, LogicalCursorPosition{0, 1}, Bounds{Point{10, 0}, 2, 20}, view, 0)
	weak := retain_with_captured_owner(mut states)
	assert states.states.len == 1
	assert weak.upgrade() == none
}

fn test_geometry_changes_without_cursor_motion_snap() {
	mut state := new_state()
	view := viewport()
	_ = state.update(LogicalCursorPosition{}, Bounds{Point{}, 2, 20}, view, 0)
	result := state.update(LogicalCursorPosition{}, Bounds{Point{10, 4}, 3, 20}, view, 100)
	assert result == none
	assert state.corners[0].current_position == AnimationPoint{10, 4}
}

fn test_overlap_is_strict_and_total_order_handles_signed_zero() {
	corners := [Point{0, 0}, Point{2, 0}, Point{2, 20}, Point{0, 20}]!
	assert animated_corners_overlap_target(Bounds{Point{1, 1}, 2, 20}, &corners)
	assert !animated_corners_overlap_target(Bounds{Point{2, 0}, 2, 20}, &corners)
	assert total_less(math.f32_from_bits(u32(0x80000000)), f32(0))
	assert !total_less(f32(0), math.f32_from_bits(u32(0x80000000)))
	assert AnimationPoint{}.normalized() == AnimationPoint{}
}
