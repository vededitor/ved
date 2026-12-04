// SPDX-License-Identifier: Apache-2.0
// Copyright Zed contributors. Modified V translation; see docs/gpui_gestures_upstream.json.
module gpuigestures

import math
import time

// Pixels and time are supplied at the platform boundary. Coordinates retain
// Rust's f32 precision; instants and durations are monotonic nanoseconds.
pub struct Point {
pub mut:
	x f32
	y f32
}

pub fn point(x f32, y f32) Point {
	return Point{x: x, y: y}
}

pub fn (a Point) add(b Point) Point {
	return point(a.x + b.x, a.y + b.y)
}

pub fn (a Point) sub(b Point) Point {
	return point(a.x - b.x, a.y - b.y)
}

pub fn (a Point) magnitude() f64 {
	return math.sqrt(f64(a.x) * f64(a.x) + f64(a.y) * f64(a.y))
}

pub fn (a Point) is_zero() bool {
	return a.x == 0 && a.y == 0
}

pub enum Axis {
	vertical
	horizontal
}

pub enum TouchPhase {
	started
	moved
	ended
	cancelled
}

// Native event placeholders contain the complete data the recognizer consumes.
// The platform host supplies these values and dispatches the returned events.
pub struct TouchEvent {
pub:
	id u64
	phase TouchPhase
	position Point
	predicted_position ?Point
}

pub struct Modifiers {
pub:
	control bool
	alt bool
	shift bool
	platform bool
	function bool
}

pub enum MouseButton {
	left
	right
	middle
}

pub struct MouseDownEvent {
pub:
	button MouseButton
	position Point
	modifiers Modifiers
	click_count usize
	first_mouse bool
}

pub struct MouseUpEvent {
pub:
	button MouseButton
	position Point
	modifiers Modifiers
	click_count usize
}

pub enum ScrollSource {
	touch
}

pub enum ScrollDeltaKind {
	pixels
}

pub struct ScrollEvent {
pub:
	position Point
	delta Point
	delta_kind ScrollDeltaKind
	modifiers Modifiers
	touch_phase TouchPhase
	source ScrollSource
}

// A direct touch drag claimed before a tap, long press, or scroll.
pub struct TouchDragEvent {
pub:
	phase TouchPhase
	start_position Point
	position Point
}

// Back events remain hit-tested at their start position throughout the gesture.
pub struct BackGestureEvent {
pub:
	phase BackGesturePhase
	start_position Point
	progress f32
}

pub enum BackGesturePhase {
	started
	progressed
	committed
	cancelled
}

// A phased long press recognized from a touch.
pub struct LongPressEvent {
pub:
	phase TouchPhase
	start_position Point
	position Point
}

// Only the three input variants used by this source are declared here. The
// platform integration maps them to its full PlatformInput type.
pub type PlatformInput = BackGestureEvent | LongPressEvent | TouchDragEvent

pub interface InputEvent {
	to_platform_input() PlatformInput
}

pub fn (event TouchDragEvent) to_platform_input() PlatformInput {
	return event
}

pub fn (event BackGestureEvent) to_platform_input() PlatformInput {
	return event
}

pub fn (event LongPressEvent) to_platform_input() PlatformInput {
	return event
}

pub fn default_long_press_event() LongPressEvent {
	return LongPressEvent{phase: .started}
}

// GestureKinds declares which gestures the platform recognizes natively.
pub struct GestureKinds {
pub:
	tap bool
	long_press bool
	pan bool
	pinch bool
}

pub const no_gesture_kinds = GestureKinds{}
pub const all_gesture_kinds = GestureKinds{
	tap: true
	long_press: true
	pan: true
	pinch: true
}

// Best-effort platform feel constants, with GPUI's iOS-flavored defaults.
pub struct GestureTuning {
pub:
	touch_slop f32 = 8
	multi_tap_interval i64 = 400_000_000
	multi_tap_slop f32 = 16
	long_press_duration i64 = 500_000_000
	scroll_physics ScrollPhysics = ios_scroll_physics()
	min_fling_velocity f32 = 50
}

pub fn default_gesture_tuning() GestureTuning {
	return GestureTuning{}
}

// Platforms may implement these two borrowed read methods. Rust's default
// trait bodies are shared by NullPlatformGestures below.
pub interface PlatformGestures {
	tuning() GestureTuning
	native_recognizers() GestureKinds
}

// No native recognizers and default tuning, for desktops and tests.
pub struct NullPlatformGestures {}

pub fn (platform &NullPlatformGestures) tuning() GestureTuning {
	return default_gesture_tuning()
}

pub fn (platform &NullPlatformGestures) native_recognizers() GestureKinds {
	return no_gesture_kinds
}

pub enum GestureKind {
	scroll
	tap
	touch_drag
	long_press
}

// The returned batch owns these events and transfers as an array. A tagged
// record keeps the same four alternatives as Rust's enum without native APIs.
pub struct RecognizedTouchGesture {
pub:
	kind GestureKind
	scroll ScrollEvent
	down MouseDownEvent
	up MouseUpEvent
	touch_drag TouchDragEvent
	long_press LongPressEvent
}

pub struct PendingLongPress {
pub:
	id u64
	delay i64
}

pub fn monotonic_now() i64 {
	return time.sys_mono_now()
}

fn elapsed_since(now i64, earlier i64) i64 {
	return if now > earlier { now - earlier } else { i64(0) }
}

pub fn scroll_event(position Point, delta Point, phase TouchPhase) ScrollEvent {
	return ScrollEvent{
		position: position
		delta: delta
		delta_kind: .pixels
		modifiers: Modifiers{}
		touch_phase: phase
		source: .touch
	}
}

fn recognized_scroll(position Point, delta Point, phase TouchPhase) RecognizedTouchGesture {
	return RecognizedTouchGesture{
		kind: .scroll
		scroll: scroll_event(position, delta, phase)
	}
}

fn recognized_long_press(start Point, position Point, phase TouchPhase) RecognizedTouchGesture {
	return RecognizedTouchGesture{
		kind: .long_press
		long_press: LongPressEvent{phase: phase, start_position: start, position: position}
	}
}

fn recognized_touch_drag(start Point, position Point, phase TouchPhase) RecognizedTouchGesture {
	return RecognizedTouchGesture{
		kind: .touch_drag
		touch_drag: TouchDragEvent{phase: phase, start_position: start, position: position}
	}
}
