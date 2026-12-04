// SPDX-License-Identifier: Apache-2.0
// Copyright Zed contributors. Modified V translation.
module gpuigestures

import math

pub const scroll_event_separation = i64(28_000_000)

pub fn dominant_axis(delta Point) Axis {
	return if math.abs(delta.x) <= math.abs(delta.y) { Axis.vertical } else { Axis.horizontal }
}

pub fn lock_delta_to_axis(mut delta Point, axis Axis) {
	match axis {
		.vertical { delta.x = 0 }
		.horizontal { delta.y = 0 }
	}
}

pub fn movements_oppose(left Point, right Point) bool {
	return left.x * right.x + left.y * right.y < 0
}

// Tracks the dominant axis across the events in a scroll gesture.
// Tracks the dominant axis across the events in a scroll gesture.
pub struct OngoingScroll {
mut:
	last_event ?i64
	axis       ?Axis
}

// Touch phases delimit gestures; platforms emitting only Moved use a timeout.
// Filters the given delta to the dominant axis of the current scroll gesture.
// 
// Gestures are delimited by their touch phase when available, with a timeout
// fallback for platforms that only emit `TouchPhase.moved`.
pub fn (mut scroll OngoingScroll) filter(mut delta Point, phase TouchPhase) {
	scroll.filter_at(mut delta, phase, monotonic_now())
}

pub fn (mut scroll OngoingScroll) filter_at(mut delta Point, phase TouchPhase, now i64) {
	if phase == .ended || phase == .cancelled {
		scroll.last_event = none
		scroll.axis = none
		return
	}
	x := math.abs(delta.x)
	y := math.abs(delta.y)
	if x == 0 && y == 0 {
		if phase == .started {
			scroll.last_event = none
			scroll.axis = none
		}
		return
	}
	mut starts_new_gesture := phase == .started
	if last := scroll.last_event {
		starts_new_gesture = starts_new_gesture || elapsed_since(now, last) >= scroll_event_separation
	} else {
		starts_new_gesture = true
	}
	mut axis := scroll.axis
	if starts_new_gesture {
		axis = dominant_axis(delta)
	} else if f32_max(x, y) >= 6 {
		if locked := axis {
			if (locked == .vertical && x > y && x >= y * f32(1.9))
				|| (locked == .horizontal && y > x && y >= x * f32(1.9)) {
				axis = none
			}
		}
	}
	scroll.last_event = now
	scroll.axis = axis
	if locked := axis {
		lock_delta_to_axis(mut delta, locked)
	}
}

fn f32_max(left f32, right f32) f32 {
	if math.is_nan(f64(left)) { return right }
	if math.is_nan(f64(right)) { return left }
	return if left > right { left } else { right }
}

fn f32_min(left f32, right f32) f32 {
	if math.is_nan(f64(left)) { return right }
	if math.is_nan(f64(right)) { return left }
	return if left < right { left } else { right }
}
