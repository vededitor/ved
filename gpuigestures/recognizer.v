// SPDX-License-Identifier: Apache-2.0
// Copyright Zed contributors. Modified V translation.
module gpuigestures

import math

enum TouchGestureStateKind {
	idle
	pending
	panning
	caught
	long_pressing
	touch_dragging
}

// The latest raw position reported for this touch.
// The position pan output has scrolled to so far. While panning this
// may run ahead of the raw touch by the event's predicted position;
// the release event targets the raw position again, so the total
// scrolled distance always converges to the finger's actual travel.
// Retained across stationary samples so prediction corrections cannot
// reverse a pan when integer browser coordinates repeat.
struct ActiveTouch {
mut:
	id               u64
	start_position   Point
	last_position    Point
	emitted_position Point
	last_movement    Point
	velocity_tracker VelocityTracker
}

// A tagged owned state replaces Rust's enum. Only the tag's fields are read.
// Resetting to Idle drops the previous ActiveTouch and its owned sample queue.
// The touch is still within `touch_slop` of where it started: it can
// still resolve into either a tap or a pan.
// The touch exceeded `touch_slop`: it is a pan until it ends, and its
// movement flows out as scroll events.
// The touch caught a fling: it is a pan from its first pixel, and can
// never be a tap, but its axis is its own — decided by its first
// movement, not inherited from the fling it stopped.
struct TouchGestureState {
mut:
	kind               TouchGestureStateKind
	touch              ActiveTouch
	deadline           i64
	long_press_offered bool
	touch_drag_offered bool
	axis               Axis
}

struct CompletedTap {
	position Point
	time     i64
	count    uint
}

// One fling in progress. The trajectory is a closed-form curve of elapsed
// time — each tick evaluates it and emits the increment — so the fling is
// exactly frame-rate independent: a stalled frame simply resumes further
// along the same curve.
// Where the pan started; synthesized scroll events keep hit-testing
// there so momentum stays with the container the gesture began on.
// Unit vector of the release velocity.
// Release speed in pixels per second.
// Distance already emitted along `direction`, in pixels.
struct Momentum {
	position   Point
	direction  Point
	speed      f32
	started_at i64
	duration   i64
mut:
	emitted_distance f32
}

// One touch competes between tap/pan/long-press/direct drag. Taps synthesize
// mouse events. Extra touches and pinch are deliberately not recognized yet.
// The portable recognizer behind raw touch input: it watches the
// `TouchEvent` stream for one touch at a time and resolves it into either
// a tap or a pan, following the competition model described in the module
// docs. Pans continue into post-release momentum when the touch lifts at
// speed; the window drives that phase through `tick_momentum`.
// 
// Taps are currently surfaced as synthesized mouse presses rather than
// `ClickEvent::Touch`, which keeps every existing
// mouse-driven behavior (click listeners, caret placement, double-tap
// selection) working before elements grow a direct tap-delivery path.
// Pinch recognition is not implemented yet, and additional touches are ignored
// while one is being recognized.
pub struct TouchGestureRecognizer {
	tuning GestureTuning
mut:
	state    TouchGestureState
	momentum ?Momentum
	last_tap ?CompletedTap
}

pub fn new_touch_gesture_recognizer(tuning GestureTuning) TouchGestureRecognizer {
	return TouchGestureRecognizer{ tuning: tuning }
}

pub fn (mut recognizer TouchGestureRecognizer) handle_event(event &TouchEvent) []RecognizedTouchGesture {
	return recognizer.handle_event_at(event, monotonic_now())
}

// Explicit monotonic time makes all production transitions usable by a host's
// scheduler and by deterministic behavioral checks.
// A touch that catches a fling is a drag from the
// first pixel: waiting out the slop would freeze the
// content mid-scroll and then jump. It can also never
// be a tap; releasing it just leaves the content
// stopped, as on Android and iOS. Which way it pans
// is its own to decide: a finger that stops a
// sideways fling and moves up scrolls up.
// Carry the full movement so far into the first scroll
// step: the content catches up to the finger instead
// of losing the slop distance.
// The first movement picks the axis; from here on this
// is an ordinary pan, so let the pan arm emit it.
// Prediction error must not reverse content while the raw
// touch still advances. Fall back to the raw position so a
// real finger reversal remains responsive.
// Never moved: the content it stopped stays where it is.
pub fn (mut recognizer TouchGestureRecognizer) handle_event_at(event &TouchEvent, now i64) []RecognizedTouchGesture {
	mut recognized := []RecognizedTouchGesture{cap: 2}
	match event.phase {
		.started {
			mut caught_fling := false
			if momentum := recognizer.momentum {
				recognized << recognized_scroll(momentum.position, Point{}, .ended)
				recognizer.momentum = none
				caught_fling = true
			}
			if recognizer.state.kind == .idle {
				mut tracker := VelocityTracker{}
				tracker.push(now, event.position)
				recognizer.state = TouchGestureState{
					kind:     if caught_fling { .caught } else { .pending }
					touch:    ActiveTouch{
						id:               event.id
						start_position:   event.position
						last_position:    event.position
						emitted_position: event.position
						velocity_tracker: tracker
					}
					deadline: now + recognizer.tuning.long_press_duration
				}
				if caught_fling {
					// Catching a fling pans from the first pixel, never taps,
					// and chooses its own axis from its first movement.
					recognized << recognized_scroll(event.position, Point{}, .started)
				}
			}
		}
		.moved {
			if recognizer.state.kind == .idle || recognizer.state.touch.id != event.id {
				return recognized
			}
			match recognizer.state.kind {
				.pending {
					recognizer.state.touch.velocity_tracker.push(now, event.position)
					recognizer.state.touch.last_position = event.position
					accumulated := event.position.sub(recognizer.state.touch.start_position)
					if accumulated.magnitude() > f64(recognizer.tuning.touch_slop) {
						// The first scroll carries all movement, including slop.
						mut target := event.predicted_position or { event.position }
						axis := dominant_axis(accumulated)
						mut delta := target.sub(recognizer.state.touch.start_position)
						lock_delta_to_axis(mut delta, axis)
						recognizer.state.touch.last_movement = accumulated
						lock_delta_to_axis(mut recognizer.state.touch.last_movement, axis)
						if movements_oppose(delta, recognizer.state.touch.last_movement) {
							target = event.position
							delta = accumulated
							lock_delta_to_axis(mut delta, axis)
						}
						recognizer.state.touch.emitted_position = target
						recognized << recognized_scroll(recognizer.state.touch.start_position, delta, .started)
						recognizer.state.kind = .panning
						recognizer.state.axis = axis
					}
				}
				.caught {
					accumulated := event.position.sub(recognizer.state.touch.start_position)
					if !accumulated.is_zero() {
						// The first movement selects the axis, then ordinary
						// pan logic emits the same event.
						recognizer.state.kind = .panning
						recognizer.state.axis = dominant_axis(accumulated)
						return recognizer.handle_event_at(event, now)
					}
				}
				.panning {
					axis := recognizer.state.axis
					mut raw_delta := event.position.sub(recognizer.state.touch.last_position)
					lock_delta_to_axis(mut raw_delta, axis)
					if !raw_delta.is_zero() { recognizer.state.touch.last_movement = raw_delta }
					recognizer.state.touch.velocity_tracker.push(now, event.position)
					recognizer.state.touch.last_position = event.position
					mut target := event.predicted_position or { event.position }
					mut delta := target.sub(recognizer.state.touch.emitted_position)
					lock_delta_to_axis(mut delta, axis)
					// Prediction corrections must not reverse scrolling while
					// the raw touch advances. Real finger reversals still work.
					if movements_oppose(delta, recognizer.state.touch.last_movement) {
						target = event.position
						delta = target.sub(recognizer.state.touch.emitted_position)
						lock_delta_to_axis(mut delta, axis)
						if movements_oppose(delta, recognizer.state.touch.last_movement) {
							target = recognizer.state.touch.emitted_position
							delta = Point{}
						}
					}
					recognizer.state.touch.emitted_position = target
					recognized << recognized_scroll(recognizer.state.touch.start_position, delta, .moved)
				}
				.long_pressing {
					recognizer.state.touch.last_position = event.position
					recognized << recognized_long_press(recognizer.state.touch.start_position, event.position, .moved)
				}
				.touch_dragging {
					recognizer.state.touch.last_position = event.position
					recognized << recognized_touch_drag(recognizer.state.touch.start_position, event.position, .moved)
				}
				.idle {}
			}
		}
		.ended {
			if recognizer.state.kind == .idle || recognizer.state.touch.id != event.id {
				return recognized
			}
			match recognizer.state.kind {
				.pending {
					mut tap_count := uint(1)
					if tap := recognizer.last_tap {
						if elapsed_since(now, tap.time) <= recognizer.tuning.multi_tap_interval
							&& event.position.sub(tap.position).magnitude() <= f64(recognizer.tuning.multi_tap_slop) {
							tap_count = tap.count + 1
						}
					}
					recognizer.last_tap = CompletedTap{ position: event.position, time: now, count: tap_count }
					recognized << RecognizedTouchGesture{
						kind: .tap
						down: MouseDownEvent{ button: .left, position: event.position, click_count: tap_count, first_mouse: false }
						up:   MouseUpEvent{ button: .left, position: event.position, click_count: tap_count }
					}
				}
				.caught {
					// No movement: leave the stopped content where it is.
					recognized << recognized_scroll(recognizer.state.touch.start_position, Point{}, .ended)
				}
				.panning {
					recognized << recognizer.finish_pan(event, now)
				}
				.long_pressing {
					recognized << recognized_long_press(recognizer.state.touch.start_position, event.position, .ended)
				}
				.touch_dragging {
					recognized << recognized_touch_drag(recognizer.state.touch.start_position, event.position, .ended)
				}
				.idle {}
			}
			recognizer.state = TouchGestureState{}
		}
		.cancelled {
			if recognizer.state.kind == .idle || recognizer.state.touch.id != event.id {
				return recognized
			}
			match recognizer.state.kind {
				.panning, .caught {
					recognized << recognized_scroll(recognizer.state.touch.start_position, Point{}, .cancelled)
				}
				.long_pressing {
					recognized << recognized_long_press(recognizer.state.touch.start_position, event.position, .cancelled)
				}
				.touch_dragging {
					recognized << recognized_touch_drag(recognizer.state.touch.start_position, event.position, .cancelled)
				}
				.pending, .idle {}
			}
			recognizer.state = TouchGestureState{}
		}
	}
	return recognized
}

// The release deliberately contributes no velocity
// sample: it usually repeats the last movement's position
// with a later timestamp, which would dilute the
// estimate. But a release long after the last movement
// means the finger had already stopped, so nothing
// flings.
// Prediction may have left the content ahead of
// the raw release position. Emitting that
// correction here would visibly snap the content
// backwards just as the fling launches, so fold
// it into the fling instead: start the curve
// already advanced by the overshoot, keeping the
// total travel exact while staying monotonic.
fn (mut recognizer TouchGestureRecognizer) finish_pan(event &TouchEvent, now i64) RecognizedTouchGesture {
	// Release adds no velocity sample: it repeats the previous position and
	// dilutes the estimate. A long pause before release suppresses the fling.
	mut finger_stopped := true
	if latest := recognizer.state.touch.velocity_tracker.latest_sample_time() {
		finger_stopped = elapsed_since(now, latest) > velocity_assume_stopped_gap
	}
	mut velocity := if finger_stopped {
		Point{}
	} else {
		recognizer.state.touch.velocity_tracker.velocity()
	}
	lock_delta_to_axis(mut velocity, recognizer.state.axis)
	speed := f32(math.sqrt(f64(velocity.x * velocity.x + velocity.y * velocity.y)))
	mut release_delta := event.position.sub(recognizer.state.touch.emitted_position)
	lock_delta_to_axis(mut release_delta, recognizer.state.axis)
	if speed >= recognizer.tuning.min_fling_velocity {
		direction := point(velocity.x / speed, velocity.y / speed)
		clamped_speed := f32_min(speed, max_fling_velocity)
		duration := recognizer.tuning.scroll_physics.fling_duration(clamped_speed)
		if duration != 0 {
			total_distance := recognizer.tuning.scroll_physics.fling_distance(clamped_speed, duration)
			// Absorb prediction overshoot into the curve instead of snapping
			// backward at launch; total travel remains exact and monotonic.
			overshoot := -(release_delta.x * direction.x + release_delta.y * direction.y)
			mut emitted_distance := f32(0)
			if overshoot > 0 && overshoot < total_distance {
				release_delta = release_delta.add(point(direction.x * overshoot, direction.y * overshoot))
				emitted_distance = overshoot
			}
			recognizer.momentum = Momentum{
				position:         recognizer.state.touch.start_position
				direction:        direction
				speed:            clamped_speed
				started_at:       now
				duration:         duration
				emitted_distance: emitted_distance
			}
		}
	}
	return recognized_scroll(recognizer.state.touch.start_position, release_delta, .ended)
}

pub fn (recognizer &TouchGestureRecognizer) pending_long_press() ?PendingLongPress {
	return recognizer.pending_long_press_at(monotonic_now())
}

pub fn (recognizer &TouchGestureRecognizer) pending_long_press_at(now i64) ?PendingLongPress {
	if recognizer.state.kind != .pending || recognizer.state.long_press_offered { return none }
	return PendingLongPress{
		id:    recognizer.state.touch.id
		delay: elapsed_since(recognizer.state.deadline, now)
	}
}

pub fn (mut recognizer TouchGestureRecognizer) offer_long_press(id u64) ?RecognizedTouchGesture {
	if recognizer.state.kind != .pending || recognizer.state.touch.id != id
		|| recognizer.state.long_press_offered {
		return none
	}
	recognizer.state.long_press_offered = true
	return recognized_long_press(recognizer.state.touch.start_position, recognizer.state.touch.last_position, .started)
}

pub fn (mut recognizer TouchGestureRecognizer) resolve_long_press(claimed bool) {
	if claimed && recognizer.state.kind == .pending && recognizer.state.long_press_offered {
		recognizer.state.kind = .long_pressing
	}
}

pub fn (mut recognizer TouchGestureRecognizer) offer_touch_drag(id u64) ?RecognizedTouchGesture {
	if recognizer.state.kind != .pending || recognizer.state.touch.id != id
		|| recognizer.state.touch_drag_offered {
		return none
	}
	recognizer.state.touch_drag_offered = true
	return recognized_touch_drag(recognizer.state.touch.start_position, recognizer.state.touch.last_position, .started)
}

pub fn (mut recognizer TouchGestureRecognizer) resolve_touch_drag(claimed bool) {
	if claimed && recognizer.state.kind == .pending && recognizer.state.touch_drag_offered {
		recognizer.state.kind = .touch_dragging
	}
}

pub fn (recognizer &TouchGestureRecognizer) has_momentum() bool {
	return recognizer.momentum != none
}

// The final momentum tick closes the synthetic scroll stream with Ended.
// Advances post-fling momentum by one frame, returning the scroll step
// to dispatch, or `none` when no momentum is in progress. The final step
// carries `TouchPhase.ended` to close the synthetic scroll stream.
pub fn (mut recognizer TouchGestureRecognizer) tick_momentum() ?RecognizedTouchGesture {
	return recognizer.tick_momentum_at(monotonic_now())
}

// Prediction overshoot can start momentum ahead of its curve. Hold
// that position until the curve catches up instead of stepping back.
pub fn (mut recognizer TouchGestureRecognizer) tick_momentum_at(now i64) ?RecognizedTouchGesture {
	mut momentum := recognizer.momentum or { return none }
	elapsed := elapsed_since(now, momentum.started_at)
	distance := recognizer.tuning.scroll_physics.fling_distance(momentum.speed, elapsed)
	// Hold an overshoot ahead of the curve until the curve catches up.
	step := f32_max(distance - momentum.emitted_distance, 0)
	momentum.emitted_distance = f32_max(momentum.emitted_distance, distance)
	delta := point(momentum.direction.x * step, momentum.direction.y * step)
	position := momentum.position
	if elapsed >= momentum.duration {
		recognizer.momentum = none
		return recognized_scroll(position, delta, .ended)
	}
	recognizer.momentum = momentum
	return recognized_scroll(position, delta, .moved)
}
