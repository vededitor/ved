// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership
module gpuigestures

import math

fn send(mut recognizer TouchGestureRecognizer, id u64, phase TouchPhase, x f32, y f32, at i64) []RecognizedTouchGesture {
	event := TouchEvent{ id: id, phase: phase, position: point(x, y) }
	return recognizer.handle_event_at(&event, at)
}

fn predict(mut recognizer TouchGestureRecognizer, raw f32, predicted f32, at i64) []RecognizedTouchGesture {
	event := TouchEvent{ id: 1, phase: .moved, position: point(0, raw), predicted_position: point(0, predicted) }
	return recognizer.handle_event_at(&event, at)
}

fn test_scroll_axis_locks_unlocks_and_timeout_boundary() {
	mut scroll := OngoingScroll{}
	mut first := point(10, 2)
	scroll.filter_at(mut first, .moved, 0)
	assert first == point(10, 0)
	mut subtle := point(1, 5)
	scroll.filter_at(mut subtle, .moved, 1_000_000)
	assert subtle == point(1, 0)
	mut switch_direction := point(1, 6)
	scroll.filter_at(mut switch_direction, .moved, 2_000_000)
	assert switch_direction == point(1, 6)
	mut unlocked := point(3, 2)
	scroll.filter_at(mut unlocked, .moved, 3_000_000)
	assert unlocked == point(3, 2)
	mut new_direction := point(2, 10)
	scroll.filter_at(mut new_direction, .moved, 31_000_000)
	assert new_direction == point(0, 10)
	mut zero := Point{}
	scroll.filter_at(mut zero, .moved, 59_000_000)
	mut after_zero := point(10, 2)
	scroll.filter_at(mut after_zero, .moved, 59_000_000)
	assert after_zero == point(10, 0)
	mut end := point(4, 3)
	scroll.filter_at(mut end, .ended, 60_000_000)
	assert end == point(4, 3)
	mut after_end := point(2, 3)
	scroll.filter_at(mut after_end, .moved, 61_000_000)
	assert after_end == point(0, 3)
}

fn test_tap_slop_and_multi_tap_limits() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	assert send(mut recognizer, 1, .started, 10, 10, 0).len == 0
	assert send(mut recognizer, 1, .moved, 12, 11, 20_000_000).len == 0
	first := send(mut recognizer, 1, .ended, 12, 11, 60_000_000)
	assert first.len == 1 && first[0].kind == .tap
	assert first[0].down.click_count == 1 && first[0].up.click_count == 1
	assert first[0].down.position == point(12, 11)
	assert !first[0].down.first_mouse
	_ = send(mut recognizer, 2, .started, 14, 11, 200_000_000)
	second := send(mut recognizer, 2, .ended, 14, 11, 240_000_000)
	assert second[0].down.click_count == 2
	_ = send(mut recognizer, 3, .started, 40, 11, 300_000_000)
	far := send(mut recognizer, 3, .ended, 40, 11, 340_000_000)
	assert far[0].down.click_count == 1
	_ = send(mut recognizer, 4, .started, 40, 11, 1_000_000_000)
	late := send(mut recognizer, 4, .ended, 40, 11, 1_040_000_000)
	assert late[0].down.click_count == 1
}

fn test_pan_includes_slop_and_preserves_initial_axis() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 100, 100, 0)
	first := send(mut recognizer, 1, .moved, 104, 120, 16_000_000)
	assert first[0].kind == .scroll
	assert first[0].scroll.delta == point(0, 20)
	assert first[0].scroll.position == point(100, 100)
	assert first[0].scroll.touch_phase == .started
	second := send(mut recognizer, 1, .moved, 134, 125, 32_000_000)
	assert second[0].scroll.delta == point(0, 5)
	end := send(mut recognizer, 1, .ended, 134, 125, 100_000_000)
	assert end[0].scroll.touch_phase == .ended
	assert !recognizer.has_momentum()
}

fn test_prediction_totals_converge_after_a_stopped_release() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 100, 0)
	first := predict(mut recognizer, 120, 128, 16_000_000)
	second := predict(mut recognizer, 130, 134, 32_000_000)
	end := send(mut recognizer, 1, .ended, 0, 130, 120_000_000)
	assert first[0].scroll.delta.y == 28
	assert second[0].scroll.delta.y == 6
	assert end[0].scroll.delta.y == -4
	assert first[0].scroll.delta.y + second[0].scroll.delta.y + end[0].scroll.delta.y == 30
	assert !recognizer.has_momentum()
}

fn test_predictions_cannot_reverse_a_forward_or_stationary_touch() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	_ = predict(mut recognizer, 20, 40, 16_000_000)
	second := predict(mut recognizer, 25, 30, 32_000_000)
	assert second[0].scroll.delta.y == 0
	stationary := predict(mut recognizer, 25, 28, 40_000_000)
	assert stationary[0].scroll.delta.y == 0
	reversed := predict(mut recognizer, 15, 10, 48_000_000)
	assert reversed[0].scroll.delta.y == -30
}

fn test_fling_overshoot_is_absorbed_and_ticking_finishes() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	_ = predict(mut recognizer, 20, 40, 16_000_000)
	_ = predict(mut recognizer, 40, 60, 32_000_000)
	end := send(mut recognizer, 1, .ended, 0, 40, 40_000_000)
	assert end[0].scroll.delta.y == 0
	assert recognizer.has_momentum()
	first := recognizer.tick_momentum_at(40_000_000) or { panic('missing momentum') }
	assert first.scroll.delta.y == 0
	later := recognizer.tick_momentum_at(100_000_000) or { panic('missing momentum') }
	assert later.scroll.delta.y > 0
	final_step := recognizer.tick_momentum_at(10_000_000_000) or { panic('missing final momentum') }
	assert final_step.scroll.touch_phase == .ended
	assert !recognizer.has_momentum()
	assert recognizer.tick_momentum_at(11_000_000_000) == none
}

fn start_fling(mut recognizer TouchGestureRecognizer) {
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	_ = send(mut recognizer, 1, .moved, 20, 2, 16_000_000)
	_ = send(mut recognizer, 1, .moved, 40, 4, 32_000_000)
	_ = send(mut recognizer, 1, .ended, 40, 4, 40_000_000)
	assert recognizer.has_momentum()
}

fn test_caught_fling_chooses_its_own_axis_without_slop_or_tap() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	start_fling(mut recognizer)
	caught := send(mut recognizer, 2, .started, 100, 100, 80_000_000)
	assert caught.len == 2
	assert caught[0].scroll.touch_phase == .ended
	assert caught[1].scroll.touch_phase == .started
	assert !recognizer.has_momentum()
	moved := send(mut recognizer, 2, .moved, 100, 101, 90_000_000)
	assert moved[0].scroll.delta == point(0, 1)
	end := send(mut recognizer, 2, .ended, 100, 101, 200_000_000)
	assert end[0].kind == .scroll
}

fn test_caught_fling_without_motion_does_not_tap() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	start_fling(mut recognizer)
	_ = send(mut recognizer, 2, .started, 100, 100, 80_000_000)
	assert send(mut recognizer, 2, .moved, 100, 100, 90_000_000).len == 0
	end := send(mut recognizer, 2, .ended, 100, 100, 100_000_000)
	assert end.len == 1 && end[0].kind == .scroll
	assert end[0].scroll.delta == Point{}
	assert !recognizer.has_momentum()
}

fn test_long_press_offer_claim_and_cancellation_match_touch_identity() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 7, .started, 10, 20, 100_000_000)
	pending := recognizer.pending_long_press_at(200_000_000) or { panic('no timer') }
	assert pending.id == 7 && pending.delay == 400_000_000
	assert recognizer.offer_long_press(8) == none
	offer := recognizer.offer_long_press(7) or { panic('no offer') }
	assert offer.kind == .long_press && offer.long_press.phase == .started
	assert recognizer.offer_long_press(7) == none
	assert recognizer.pending_long_press_at(700_000_000) == none
	recognizer.resolve_long_press(true)
	assert send(mut recognizer, 8, .cancelled, 11, 21, 710_000_000).len == 0
	moved := send(mut recognizer, 7, .moved, 15, 25, 720_000_000)
	assert moved[0].long_press.phase == .moved
	cancelled := send(mut recognizer, 7, .cancelled, 16, 26, 730_000_000)
	assert cancelled[0].long_press.phase == .cancelled
	assert recognizer.offer_long_press(7) == none
}

fn test_unclaimed_long_press_can_tap_or_pan() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	_ = recognizer.offer_long_press(1)
	recognizer.resolve_long_press(false)
	tap := send(mut recognizer, 1, .ended, 0, 0, 600_000_000)
	assert tap[0].kind == .tap
	_ = send(mut recognizer, 2, .started, 0, 0, 700_000_000)
	_ = recognizer.offer_long_press(2)
	recognizer.resolve_long_press(false)
	pan := send(mut recognizer, 2, .moved, 20, 0, 1_300_000_000)
	assert pan[0].kind == .scroll
}

fn test_claimed_drag_bypasses_scroll_and_emits_all_phases() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 5, 6, 0)
	assert recognizer.offer_touch_drag(99) == none
	offer := recognizer.offer_touch_drag(1) or { panic('no drag offer') }
	assert offer.touch_drag.phase == .started
	assert recognizer.offer_touch_drag(1) == none
	recognizer.resolve_touch_drag(true)
	moved := send(mut recognizer, 1, .moved, 100, 200, 16_000_000)
	assert moved[0].kind == .touch_drag
	assert moved[0].touch_drag.start_position == point(5, 6)
	end := send(mut recognizer, 1, .ended, 100, 200, 32_000_000)
	assert end[0].touch_drag.phase == .ended
	assert !recognizer.has_momentum()
}

fn test_unrelated_touches_cannot_resolve_pending_touch() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	assert send(mut recognizer, 2, .started, 100, 100, 1_000_000).len == 0
	assert send(mut recognizer, 2, .moved, 200, 200, 2_000_000).len == 0
	assert send(mut recognizer, 2, .ended, 200, 200, 3_000_000).len == 0
	assert send(mut recognizer, 2, .cancelled, 200, 200, 4_000_000).len == 0
	tap := send(mut recognizer, 1, .ended, 0, 0, 5_000_000)
	assert tap.len == 1 && tap[0].kind == .tap
}

fn test_velocity_tracks_acceleration_and_stops_after_a_gap() {
	mut tracker := VelocityTracker{}
	for i in 0 .. 6 {
		t := f32(i) * f32(0.016)
		tracker.push(i64(i) * 16_000_000, point(0, f32(5000) * t * t))
	}
	v := tracker.velocity()
	assert math.abs(v.y - f32(800)) < 0.2
	tracker.push(200_000_000, point(0, 50))
	assert tracker.velocity() == Point{}
	tracker.push(216_000_000, point(0, 66))
	assert math.abs(tracker.velocity().y - f32(1000)) < 0.1
	for i in 0 .. 30 { tracker.push(300_000_000 + i64(i) * 1_000_000, point(f32(i), 0)) }
	assert tracker.samples.len == velocity_max_samples
}

fn test_quadratic_degeneracy_and_two_sample_endpoint_fallback() {
	times := [f64(0), 0, 0]
	values := [f64(1), 2, 3]
	assert quadratic_velocity_at_newest(&times, &values) == none
	mut tracker := VelocityTracker{}
	tracker.push(0, point(1, 2))
	tracker.push(20_000_000, point(11, 22))
	assert tracker.velocity() == point(500, 1000)
}

fn test_both_physics_have_bounded_increasing_closed_form_curves() {
	for physics in [ios_scroll_physics(), android_scroll_physics()] {
		duration := physics.fling_duration(1000)
		assert duration > 0
		d0 := physics.fling_distance(1000, 0)
		d1 := physics.fling_distance(1000, duration / 2)
		d2 := physics.fling_distance(1000, duration)
		assert math.abs(d0) < 0.01
		assert d1 > d0 && d2 > d1
		assert physics.fling_distance(1000, duration * 2) == d2
	}
	assert ios_scroll_physics().fling_duration(10) == 0
	assert android_scroll_physics().fling_duration(0) == 0
	assert spline_distance_coefficient(1) == 1
	assert spline_distance_coefficient(2) == 1
}

fn test_momentum_total_is_independent_of_tick_frequency() {
	mut sparse := new_touch_gesture_recognizer(default_gesture_tuning())
	mut dense := new_touch_gesture_recognizer(default_gesture_tuning())
	start_fling(mut sparse)
	start_fling(mut dense)
	all := sparse.tick_momentum_at(10_000_000_000) or { panic('missing fling') }
	mut total := f32(0)
	for i in 1 .. 501 {
		if step := dense.tick_momentum_at(40_000_000 + i64(i) * 20_000_000) {
			total += step.scroll.delta.x
			assert step.scroll.delta.y == 0
		}
	}
	assert math.abs(total - all.scroll.delta.x) < 0.1
	assert !dense.has_momentum()
}

fn test_native_event_and_platform_defaults() {
	native := NullPlatformGestures{}
	assert native.tuning().touch_slop == 8
	assert !native.native_recognizers().tap
	assert all_gesture_kinds.tap && all_gesture_kinds.pinch
	assert default_long_press_event().phase == .started
	drag := TouchDragEvent{ phase: .moved, start_position: point(1, 2), position: point(3, 4) }
	input := drag.to_platform_input()
	assert input is TouchDragEvent
	back := BackGestureEvent{ phase: .committed, progress: 1 }
	back_input := back.to_platform_input()
	assert back_input is BackGestureEvent
	press := LongPressEvent{ phase: .ended }
	press_input := press.to_platform_input()
	assert press_input is LongPressEvent
}

fn test_cancelled_pan_and_drag_and_completed_long_press() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	_ = send(mut recognizer, 1, .moved, 0, 20, 16_000_000)
	pan := send(mut recognizer, 1, .cancelled, 0, 20, 32_000_000)
	assert pan[0].scroll.touch_phase == .cancelled
	assert !recognizer.has_momentum()
	assert send(mut recognizer, 1, .ended, 0, 20, 40_000_000).len == 0
	_ = send(mut recognizer, 2, .started, 0, 0, 50_000_000)
	_ = recognizer.offer_touch_drag(2)
	recognizer.resolve_touch_drag(true)
	drag := send(mut recognizer, 2, .cancelled, 10, 20, 60_000_000)
	assert drag[0].kind == .touch_drag && drag[0].touch_drag.phase == .cancelled
	_ = send(mut recognizer, 3, .started, 0, 0, 70_000_000)
	_ = recognizer.offer_long_press(3)
	recognizer.resolve_long_press(true)
	press := send(mut recognizer, 3, .ended, 10, 20, 80_000_000)
	assert press[0].kind == .long_press && press[0].long_press.phase == .ended
}

fn test_unoffered_claims_and_declined_drag_keep_pending_choices() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	recognizer.resolve_long_press(true)
	recognizer.resolve_touch_drag(true)
	assert recognizer.pending_long_press_at(0) != none
	_ = recognizer.offer_touch_drag(1)
	recognizer.resolve_touch_drag(false)
	pan := send(mut recognizer, 1, .moved, 20, 0, 16_000_000)
	assert pan[0].kind == .scroll
	assert recognizer.offer_long_press(1) == none
	assert recognizer.offer_touch_drag(1) == none
}

fn test_completed_id_cannot_claim_new_touch_and_timer_saturates() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	// Exactly the slop limit still qualifies for a tap.
	assert send(mut recognizer, 1, .moved, 8, 0, 10_000_000).len == 0
	_ = send(mut recognizer, 1, .ended, 8, 0, 20_000_000)
	_ = send(mut recognizer, 2, .started, 0, 0, 30_000_000)
	assert recognizer.offer_long_press(1) == none
	assert recognizer.offer_touch_drag(1) == none
	pending := recognizer.pending_long_press_at(1_000_000_000) or { panic('lost new touch') }
	assert pending.id == 2 && pending.delay == 0
	assert recognizer.offer_long_press(2) != none
}

fn test_fling_speed_ceiling_and_axis_lock_apply_before_momentum() {
	mut recognizer := new_touch_gesture_recognizer(default_gesture_tuning())
	_ = send(mut recognizer, 1, .started, 0, 0, 0)
	_ = send(mut recognizer, 1, .moved, 100, 10, 1_000_000)
	_ = send(mut recognizer, 1, .ended, 100, 10, 2_000_000)
	momentum := recognizer.momentum or { panic('missing fast fling') }
	assert momentum.speed == 8000
	assert momentum.direction == point(1, 0)
	end := recognizer.tick_momentum_at(10_000_000_000) or { panic('missing fling end') }
	assert end.scroll.delta.x > 3990 && end.scroll.delta.x < 4000
	assert end.scroll.delta.y == 0
}
