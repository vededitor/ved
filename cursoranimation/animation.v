// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed cursor_animation.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Physics adapted from vscode-neovide-cursor, Copyright (c) 2025 LengineerC.
// The upstream MIT permission is retained in LICENSE-MIT.
module cursoranimation

import math

#include <math.h>

fn C.expf(f32) f32
fn C.hypotf(f32, f32) f32

const max_frame_duration = u64(33_000_000)
const spring_reset_epsilon = f32(0.001)
const spring_active_epsilon = f32(0.01)
const corner_active_distance = f32(0.5)
const geometry_epsilon = f32(0.01)
const short_move_threshold = f32(8.0)
const leading_snap_threshold = f32(0.5)
const snap_animation_length_seconds = f32(0.02)
const animation_reset_threshold_seconds = f32(0.075)
const max_trail_distance_factor = f32(100.0)
const rank_trail_factors = [f32(1.0), 0.9, 0.5, 0.3]!
const animation_length_seconds = f32(0.125)
const short_animation_length_seconds = f32(0.05)
const trail_size = f32(1.0)

// Value adapters for GPUI Point<Pixels>, Bounds<Pixels>, and Point<f64>.
pub struct Point {
pub:
	x f32
	y f32
}

pub struct DoublePoint {
pub:
	x f64
	y f64
}

pub struct Bounds {
pub:
	origin Point
	width  f32
	height f32
}

pub struct LogicalCursorPosition {
pub:
	row    u32
	column u32
}

pub struct CursorViewport {
pub:
	content_origin        Point
	text_bounds           Bounds
	scroll_position       DoublePoint
	scroll_pixel_position DoublePoint
	line_height           f32
	em_advance            f32
}

pub fn new_viewport(content_origin Point, text_bounds Bounds, scroll_position DoublePoint,
	scroll_pixel_position DoublePoint, line_height f32, em_advance f32) CursorViewport {
	return CursorViewport{content_origin, text_bounds, scroll_position, scroll_pixel_position, line_height, em_advance}
}

fn finite32(value f32) bool {
	return !math.is_nan(f64(value)) && !math.is_inf(f64(value), 0)
}

fn finite64(value f64) bool {
	return !math.is_nan(value) && !math.is_inf(value, 0)
}

fn (viewport CursorViewport) is_finite() bool {
	return finite32(viewport.content_origin.x) && finite32(viewport.content_origin.y)
		&& finite32(viewport.text_bounds.origin.x) && finite32(viewport.text_bounds.origin.y)
		&& finite32(viewport.text_bounds.width) && finite32(viewport.text_bounds.height)
		&& finite64(viewport.scroll_position.x) && finite64(viewport.scroll_position.y)
		&& finite64(viewport.scroll_pixel_position.x) && finite64(viewport.scroll_pixel_position.y)
		&& finite32(viewport.line_height) && finite32(viewport.em_advance)
}

fn (viewport CursorViewport) has_same_layout(other CursorViewport) bool {
	return viewport.content_origin == other.content_origin && viewport.text_bounds == other.text_bounds
		&& viewport.line_height == other.line_height && viewport.em_advance == other.em_advance
}

struct AnimationPoint {
	x f32
	y f32
}

fn (p AnimationPoint) length() f32 {
	return C.hypotf(p.x, p.y)
}

fn (p AnimationPoint) normalized() AnimationPoint {
	length := p.length()
	if length == 0 || !finite32(length) {
		return AnimationPoint{}
	}
	return AnimationPoint{p.x / length, p.y / length}
}

fn (p AnimationPoint) is_finite() bool {
	return finite32(p.x) && finite32(p.y)
}

fn (p AnimationPoint) add(other AnimationPoint) AnimationPoint {
	return AnimationPoint{p.x + other.x, p.y + other.y}
}

fn (p AnimationPoint) sub(other AnimationPoint) AnimationPoint {
	return AnimationPoint{p.x - other.x, p.y - other.y}
}

struct CursorGeometry {
mut:
	origin AnimationPoint
	width  f32
	height f32
}

fn geometry_from_bounds(bounds Bounds) CursorGeometry {
	return CursorGeometry{AnimationPoint{bounds.origin.x, bounds.origin.y}, bounds.width, bounds.height}
}

fn (geometry CursorGeometry) center() AnimationPoint {
	return AnimationPoint{geometry.origin.x + geometry.width / 2, geometry.origin.y + geometry.height / 2}
}

fn (geometry CursorGeometry) is_finite() bool {
	return geometry.origin.is_finite() && finite32(geometry.width) && finite32(geometry.height)
		&& geometry.width > 0 && geometry.height > 0
}

fn (geometry CursorGeometry) has_same_size(other CursorGeometry) bool {
	return nearly_equal(geometry.width, other.width) && nearly_equal(geometry.height, other.height)
}

fn (geometry CursorGeometry) has_same_origin(other CursorGeometry) bool {
	return nearly_equal(geometry.origin.x, other.origin.x) && nearly_equal(geometry.origin.y, other.origin.y)
}

struct DampedSpringAnimation {
mut:
	position f32
	velocity f32
}

fn (mut spring DampedSpringAnimation) update(elapsed_seconds f32, animation_length f32) bool {
	if !finite32(elapsed_seconds) || elapsed_seconds < 0 || !finite32(animation_length)
		|| animation_length <= elapsed_seconds || f32_abs(spring.position) < spring_reset_epsilon {
		spring.reset()
		return false
	}
	if elapsed_seconds == 0 {
		return f32_abs(spring.position) >= spring_active_epsilon
	}
	angular_frequency := f32(4.0) / animation_length
	initial_position := spring.position
	combined_velocity := spring.position * angular_frequency + spring.velocity
	decay := C.expf(-angular_frequency * elapsed_seconds)
	spring.position = (initial_position + combined_velocity * elapsed_seconds) * decay
	spring.velocity = decay * (-initial_position * angular_frequency -
		combined_velocity * elapsed_seconds * angular_frequency + combined_velocity)
	if !finite32(spring.position) || !finite32(spring.velocity)
		|| f32_abs(spring.position) < spring_reset_epsilon {
		spring.reset()
		return false
	}
	return f32_abs(spring.position) >= spring_active_epsilon
}

fn (mut spring DampedSpringAnimation) reset() {
	spring.position = 0
	spring.velocity = 0
}

struct Corner {
mut:
	relative_position    AnimationPoint
	current_position     AnimationPoint
	target_position      AnimationPoint
	horizontal_animation DampedSpringAnimation
	vertical_animation   DampedSpringAnimation
	animation_length     f32
}

fn new_corner(relative_position AnimationPoint) Corner {
	return Corner{ relative_position: relative_position }
}

fn (corner Corner) destination(geometry CursorGeometry) AnimationPoint {
	center := geometry.center()
	return AnimationPoint{center.x + corner.relative_position.x * geometry.width, center.y + corner.relative_position.y * geometry.height}
}

fn (corner Corner) direction_alignment(geometry CursorGeometry) f32 {
	travel_direction := corner.destination(geometry).sub(corner.current_position).normalized()
	corner_direction := corner.relative_position.normalized()
	return travel_direction.x * corner_direction.x + travel_direction.y * corner_direction.y
}

fn (mut corner Corner) snap(geometry CursorGeometry) {
	destination := corner.destination(geometry)
	corner.current_position = destination
	corner.target_position = destination
	corner.horizontal_animation.reset()
	corner.vertical_animation.reset()
}

fn (mut corner Corner) retarget(geometry CursorGeometry, rank int) {
	destination := corner.destination(geometry)
	horizontal_jump := (destination.x - corner.target_position.x) / f32_max(geometry.width, f32(1.1920929e-7))
	vertical_jump := (destination.y - corner.target_position.y) / f32_max(geometry.height, f32(1.1920929e-7))
	normalized_jump := AnimationPoint{horizontal_jump, vertical_jump}.normalized()
	corner_direction := corner.relative_position.normalized()
	leading_alignment := normalized_jump.x * corner_direction.x + normalized_jump.y * corner_direction.y
	is_short_jump := f32_abs(horizontal_jump) <= short_move_threshold && f32_abs(vertical_jump) <= spring_reset_epsilon
	base_animation_length := if is_short_jump {
		f32_min(animation_length_seconds, short_animation_length_seconds)
	} else {
		animation_length_seconds
	}
	reference_animation_length := if leading_alignment > leading_snap_threshold {
		snap_animation_length_seconds
	} else {
		base_animation_length * rank_trail_factors[if rank < 3 { rank } else { 3 }]
	}
	corner.animation_length = base_animation_length + (reference_animation_length - base_animation_length) * trail_size
	if corner.animation_length > animation_reset_threshold_seconds {
		corner.horizontal_animation.reset()
		corner.vertical_animation.reset()
	}
	corner.target_position = destination
	corner.horizontal_animation.position = destination.x - corner.current_position.x
	corner.vertical_animation.position = destination.y - corner.current_position.y
}

fn (mut corner Corner) update(elapsed_seconds f32, max_trail_distance f32) bool {
	corner.horizontal_animation.update(elapsed_seconds, corner.animation_length)
	corner.vertical_animation.update(elapsed_seconds, corner.animation_length)
	corner.horizontal_animation.position = f32_clamp(corner.horizontal_animation.position, -max_trail_distance, max_trail_distance)
	corner.vertical_animation.position = f32_clamp(corner.vertical_animation.position, -max_trail_distance, max_trail_distance)
	corner.current_position = AnimationPoint{corner.target_position.x - corner.horizontal_animation.position, corner.target_position.y - corner.vertical_animation.position}
	return f32_abs(corner.horizontal_animation.position) > corner_active_distance
		|| f32_abs(corner.vertical_animation.position) > corner_active_distance
}

// Rust derives Clone rather than Copy. The marker preserves consuming ownership
// even though this fixed-size snapshot contains only copyable fields today.
pub struct CursorAnimationState implements Owned {
mut:
	corners               [4]Corner
	target_geometry       ?CursorGeometry
	last_logical_position ?LogicalCursorPosition
	last_viewport         ?CursorViewport
	last_frame_at         ?u64
	active                bool
}

pub fn (state &CursorAnimationState) clone() CursorAnimationState {
	return CursorAnimationState{
		corners:               state.corners
		target_geometry:       state.target_geometry
		last_logical_position: state.last_logical_position
		last_viewport:         state.last_viewport
		last_frame_at:         state.last_frame_at
		active:                state.active
	}
}

pub struct CursorAnimationStates {
mut:
	states              map[u64]CursorAnimationState
	newest_selection_id ?u64
	newest_state        ?CursorAnimationState
}

pub fn new_states() CursorAnimationStates {
	return CursorAnimationStates{}
}

pub fn (mut states CursorAnimationStates) reconcile_newest_selection(newest_selection_id ?u64) {
	// Mouse selection begins with a fresh pending selection id. Seed that id from an
	// independent snapshot of the previous newest cursor's geometry and velocity. The
	// snapshot survives selection replacement and visibility filtering, so click animation
	// does not depend on whether a render-time SelectionLayout happens to compare equal to
	// the pending selection.
	if id := newest_selection_id {
		if states.newest_selection_id != newest_selection_id && id !in states.states {
			mut inherited := false
			if previous_id := states.newest_selection_id {
				if previous_id in states.states {
					states.states[id] = states.states[previous_id].clone()
					inherited = true
				}
			}
			if !inherited {
				if previous := states.newest_state {
					states.states[id] = previous.clone()
				}
			}
		}
	}
	states.newest_selection_id = newest_selection_id
}

pub fn (mut states CursorAnimationStates) capture_newest_state() {
	if id := states.newest_selection_id {
		if id in states.states {
			states.newest_state = states.states[id].clone()
		}
	}
}

// Monotonic nanoseconds adapt std::time::Instant; every update must use the
// same clock. The checked subtraction preserves backwards-clock handling.
pub fn (mut states CursorAnimationStates) update(selection_id u64, logical_position LogicalCursorPosition,
	target_bounds Bounds, viewport CursorViewport, now u64) ?[4]Point {
	// Explicitly clone the fixed-size snapshot, mutate it, then replace the map
	// entry. No borrowed map value escapes or survives a map insertion.
	mut state := if selection_id in states.states {
		states.states[selection_id].clone()
	} else {
		new_state()
	}
	result := state.update(logical_position, target_bounds, viewport, now)
	states.states[selection_id] = state
	return result
}

pub fn (mut states CursorAnimationStates) remove(selection_id u64) {
	states.states.delete(selection_id)
}

// An owning callable translates Rust's consumed FnMut. Implementations declare
// Drop and destroy their captured owners in drop(), like a Rust closure's
// generated destructor. The explicit method keeps that destruction reachable
// when the callable is stored behind an interface.
pub interface SelectionFilter {
mut:
	keep(id u64) bool
	drop()
}

pub fn (mut states CursorAnimationStates) retain(keep SelectionFilter) {
	mut predicate := keep
	for id in states.states.keys() {
		if !predicate.keep(id) {
			states.states.delete(id)
		}
	}
	// Rust drops its consumed FnMut here. The intrinsic destroys the dynamic
	// implementation and its captured owners after the final mutable borrow.
	drop_owned(predicate)
}

pub fn (mut states CursorAnimationStates) clear() {
	states.states.clear()
	states.newest_selection_id = none
	states.newest_state = none
}

pub fn new_state() CursorAnimationState {
	return CursorAnimationState{
		corners: [new_corner(AnimationPoint{-0.5, -0.5}), new_corner(AnimationPoint{0.5, -0.5}),
			new_corner(AnimationPoint{0.5, 0.5}), new_corner(AnimationPoint{-0.5, 0.5})]!
	}
}

pub fn (mut state CursorAnimationState) update(logical_position LogicalCursorPosition,
	target_bounds Bounds, viewport CursorViewport, now u64) ?[4]Point {
	target_geometry := geometry_from_bounds(target_bounds)
	if !target_geometry.is_finite() || !viewport.is_finite() {
		state.reset()
		return none
	}
	mut previous_geometry := state.target_geometry or {
		state.snap(logical_position, target_geometry, viewport, now)
		return none
	}
	previous_viewport := state.last_viewport or {
		state.snap(logical_position, target_geometry, viewport, now)
		return none
	}
	mut logical_position_changed := true
	if previous := state.last_logical_position {
		logical_position_changed = previous != logical_position
	}
	viewport_changed := previous_viewport != viewport
	if viewport_changed {
		if !previous_viewport.has_same_layout(viewport) {
			state.snap(logical_position, target_geometry, viewport, now)
			return none
		}
		state.translate(AnimationPoint{f32(previous_viewport.scroll_pixel_position.x - viewport.scroll_pixel_position.x), f32(previous_viewport.scroll_pixel_position.y - viewport.scroll_pixel_position.y)})
		if geometry := state.target_geometry {
			previous_geometry = geometry
		}
	}
	geometry_changed := !previous_geometry.has_same_origin(target_geometry) || !previous_geometry.has_same_size(target_geometry)
	if !logical_position_changed && geometry_changed {
		state.snap(logical_position, target_geometry, viewport, now)
		return none
	}
	state.last_logical_position = logical_position
	state.last_viewport = viewport
	state.target_geometry = target_geometry
	if logical_position_changed && geometry_changed {
		elapsed := if state.active { state.elapsed_since_last_frame(now) } else { u64(0) }
		state.retarget(target_geometry)
		state.advance(elapsed)
		state.last_frame_at = now
	} else if state.active {
		elapsed := state.elapsed_since_last_frame(now)
		state.advance(elapsed)
		state.last_frame_at = now
	}
	if state.active {
		return [
			Point{state.corners[0].current_position.x, state.corners[0].current_position.y},
			Point{state.corners[1].current_position.x, state.corners[1].current_position.y},
			Point{state.corners[2].current_position.x, state.corners[2].current_position.y},
			Point{state.corners[3].current_position.x, state.corners[3].current_position.y},
		]!
	}
	return none
}

fn (mut state CursorAnimationState) translate(delta AnimationPoint) {
	for mut corner in state.corners {
		corner.current_position = corner.current_position.add(delta)
		corner.target_position = corner.target_position.add(delta)
	}
	if geometry := state.target_geometry {
		mut translated := geometry
		translated.origin = translated.origin.add(delta)
		state.target_geometry = translated
	}
}

pub fn (mut state CursorAnimationState) reset() {
	state.target_geometry = none
	state.last_logical_position = none
	state.last_viewport = none
	state.last_frame_at = none
	state.active = false
	for mut corner in state.corners {
		corner.horizontal_animation.reset()
		corner.vertical_animation.reset()
	}
}

fn (mut state CursorAnimationState) snap(logical_position LogicalCursorPosition,
	geometry CursorGeometry, viewport CursorViewport, now u64) {
	for mut corner in state.corners {
		corner.snap(geometry)
	}
	state.target_geometry = geometry
	state.last_logical_position = logical_position
	state.last_viewport = viewport
	state.last_frame_at = now
	state.active = false
}

struct Alignment {
	index int
	value f32
}

fn total_less(left f32, right f32) bool {
	// Rust f32::total_cmp includes signed zero and every NaN encoding.
	mut l := i32(math.f32_bits(left))
	mut r := i32(math.f32_bits(right))
	l ^= i32(u32(l >> 31) >> 1)
	r ^= i32(u32(r >> 31) >> 1)
	return l < r
}

fn (mut state CursorAnimationState) retarget(geometry CursorGeometry) {
	mut aligned := [Alignment{0, state.corners[0].direction_alignment(geometry)},
		Alignment{1, state.corners[1].direction_alignment(geometry)},
		Alignment{2, state.corners[2].direction_alignment(geometry)},
		Alignment{3, state.corners[3].direction_alignment(geometry)}]!
	// Stable insertion sort preserves the source ordering for equal alignments.
	for i in 1 .. 4 {
		mut j := i
		for j > 0 && total_less(aligned[j].value, aligned[j - 1].value) {
			temp := aligned[j]
			aligned[j] = aligned[j - 1]
			aligned[j - 1] = temp
			j--
		}
	}
	mut ranks := [4]int{}
	for rank, item in aligned {
		ranks[item.index] = rank
	}
	for index, mut corner in state.corners {
		corner.retarget(geometry, ranks[index])
	}
	state.active = false
	for corner in state.corners {
		if corner.horizontal_animation.position != 0 || corner.vertical_animation.position != 0 {
			state.active = true
		}
	}
}

fn (state &CursorAnimationState) elapsed_since_last_frame(now u64) u64 {
	if last := state.last_frame_at {
		if now >= last {
			delta := now - last
			return if delta < max_frame_duration { delta } else { max_frame_duration }
		}
	}
	return 0
}

fn (mut state CursorAnimationState) advance(elapsed u64) {
	elapsed_seconds := f32(elapsed) / f32(1_000_000_000)
	max_trail_distance := if geometry := state.target_geometry {
		f32_max(geometry.width, geometry.height) * max_trail_distance_factor
	} else {
		f32(0)
	}
	state.active = false
	for mut corner in state.corners {
		active := corner.update(elapsed_seconds, max_trail_distance)
		state.active = active || state.active
	}
	if !state.active {
		if geometry := state.target_geometry {
			for mut corner in state.corners {
				corner.snap(geometry)
			}
		}
	}
}

fn nearly_equal(left f32, right f32) bool {
	return f32_abs(left - right) <= geometry_epsilon
}

pub fn animated_corners_overlap_target(target_bounds Bounds, corners &[4]Point) bool {
	mut min_x := corners[0].x
	mut max_x := corners[0].x
	mut min_y := corners[0].y
	mut max_y := corners[0].y
	for corner in corners {
		min_x = f32_min(min_x, corner.x)
		max_x = f32_max(max_x, corner.x)
		min_y = f32_min(min_y, corner.y)
		max_y = f32_max(max_y, corner.y)
	}
	// GPUI Bounds::intersects uses strict overlap; touching edges are disjoint.
	// Preserve the f32 subtraction/addition of GPUI Bounds::from_corners.
	width := max_x - min_x
	height := max_y - min_y
	return min_x < target_bounds.origin.x + target_bounds.width && min_x + width > target_bounds.origin.x
		&& min_y < target_bounds.origin.y + target_bounds.height && min_y + height > target_bounds.origin.y
}

fn f32_min(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

fn f32_max(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

fn f32_clamp(value f32, low f32, high f32) f32 {
	return if value < low {
		low
	} else if value > high {
		high
	} else {
		value
	}
}

fn f32_abs(value f32) f32 {
	return math.f32_from_bits(math.f32_bits(value) & u32(0x7fffffff))
}
