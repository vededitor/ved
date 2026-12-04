// SPDX-License-Identifier: Apache-2.0
// Copyright Zed contributors. Modified V translation; see docs/gpui_gestures_upstream.json.
module gpuigestures

import math
import time

// Pixels and time are supplied at the platform boundary. Coordinates retain
// Rust's f32 precision; instants and durations are monotonic nanoseconds.
// Touch gesture recognition vocabulary.
// 
// GPUI recognizes gestures from raw `TouchEvent`s using
// a portable recognizer. Taps synthesize mouse presses and releases so
// existing click listeners and text selection work on mobile. Pans produce
// `ScrollEvent`s, including post-release
// momentum. Long presses and touch drags can be claimed by element listeners.
pub struct Point {
pub mut:
	x f32
	y f32
}

pub fn point(x f32, y f32) Point {
	return Point{ x: x, y: y }
}

pub fn (a Point) add(b Point) Point {
	return point(a.x + b.x, a.y + b.y)
}

pub fn (a Point) sub(b Point) Point {
	return point(a.x - b.x, a.y - b.y)
}

pub fn (a Point) magnitude() f64 {
	return math.sqrt(f64(a.x * a.x + a.y * a.y))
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
	id                 u64
	phase              TouchPhase
	position           Point
	predicted_position ?Point
}

pub struct Modifiers {
pub:
	control  bool
	alt      bool
	shift    bool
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
	button      MouseButton
	position    Point
	modifiers   Modifiers
	click_count uint
	first_mouse bool
}

pub struct MouseUpEvent {
pub:
	button      MouseButton
	position    Point
	modifiers   Modifiers
	click_count uint
}

pub enum ScrollSource {
	touch
}

pub enum ScrollDeltaKind {
	pixels
}

pub struct ScrollEvent {
pub:
	position    Point
	delta       Point
	delta_kind  ScrollDeltaKind
	modifiers   Modifiers
	touch_phase TouchPhase
	source      ScrollSource
}

// A direct touch drag claimed before a tap, long press, or scroll.
// A direct touch drag claimed by an element before touch input becomes a tap,
// long press, or scrolling gesture.
// The phase of the touch drag.
// The position where the touch started.
// The touch's current position.
pub struct TouchDragEvent implements Owned, IClone {
pub:
	phase          TouchPhase
	start_position Point
	position       Point
}

// Back events remain hit-tested at their start position throughout the gesture.
// A back-navigation gesture, such as the iOS swipe from the leading screen
// edge.
// 
// Elements receive it through
// `InteractiveElement::on_back_gesture`.
// The innermost element under `start_position` claims the whole
// gesture when it starts; the platform cancels the gesture if no element does.
// Every phase is delivered at the start position, so the claiming element
// should stay in place while it animates its contents.
// The phase of the gesture.
// Where the gesture started.
// How far the gesture has travelled toward going back, from 0 to 1.
// The phase of a `BackGestureEvent`.
// The gesture began. Claiming it here routes the remaining phases to the
// same element.
// The gesture moved; `BackGestureEvent.progress` changed.
// The gesture ended and the platform decided to go back.
// The gesture ended without going back.
pub struct BackGestureEvent implements Owned, IClone {
pub:
	phase          BackGesturePhase
	start_position Point
	progress       f32
}

pub enum BackGesturePhase {
	started
	progressed
	committed
	cancelled
}

// A phased long press recognized from a touch.
// A phased long-press gesture recognized from a touch.
// The phase of the long press.
// The position where the touch started.
// The touch's current position.
pub struct LongPressEvent implements Owned, IClone {
pub:
	phase          TouchPhase
	start_position Point
	position       Point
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
	return LongPressEvent{ phase: .started }
}

// GestureKinds declares which gestures the platform recognizes natively.
// The set of gesture kinds that participate in recognition.
// 
// Used by `PlatformGestures.native_recognizers` to declare which gestures
// the platform recognizes natively rather than leaving to gpui core's
// portable recognizers.
// Tap (and multi-tap), synthesized as mouse presses by the portable recognizer.
// Long press, surfaced as `LongPressEvent`.
// Pan/scroll (including fling momentum), surfaced as
// `ScrollEvent`s.
// Pinch to zoom, surfaced as `PinchEvent`s.
// No gestures; gpui core's portable recognizers handle everything.
// All gesture kinds.
pub struct GestureKinds {
pub:
	tap        bool
	long_press bool
	pan        bool
	pinch      bool
}

pub const no_gesture_kinds = GestureKinds{}
pub const all_gesture_kinds = GestureKinds{
	tap:        true
	long_press: true
	pan:        true
	pinch:      true
}

// Best-effort platform feel constants, with GPUI's iOS-flavored defaults.
// Feel constants consumed by gesture recognizers. Provided on a best-effort
// basis, depending on each platform's support, defaulting to GPUI's own
// (iOS flavored) values
// Distance a touch may travel before it stops being a potential tap and
// becomes a pan/drag.
// Maximum interval between taps for them to accumulate a tap count.
// Maximum distance between taps for them to accumulate a tap count.
// How long a touch must remain within `touch_slop` to be
// recognized as a long press.
// How scroll momentum decelerates after a fling.
// Minimum release velocity, in pixels per second, required to start
// scroll momentum.
pub struct GestureTuning {
pub:
	touch_slop          f32           = 8
	multi_tap_interval  i64           = 400_000_000
	multi_tap_slop      f32           = 16
	long_press_duration i64           = 500_000_000
	scroll_physics      ScrollPhysics = ios_scroll_physics()
	min_fling_velocity  f32           = 50
}

pub fn default_gesture_tuning() GestureTuning {
	return GestureTuning{}
}

// Platforms may implement these two borrowed read methods. Rust's default
// trait bodies are shared by NullPlatformGestures below.
// Platform gesture recognition services.
// 
// If your mobile platform supports native gesture recognition, use this
// to share it with GPUI.
// Feel constants for the portable recognizers on this platform.
// The gesture kinds this platform recognizes natively.
pub interface PlatformGestures {
	tuning() GestureTuning
	native_recognizers() GestureKinds
}

// No native recognizers and default tuning, for desktops and tests.
// A no-op `PlatformGestures` implementation: no native recognizers and
// default tuning. Suitable for desktop platforms and tests.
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
// A semantic event recognized from raw touches, ready to dispatch through
// the window's existing input paths.
// One step of a pan (or of its post-release momentum), delivered to
// scroll listeners at the pan's starting position.
// A recognized tap, delivered as a synthesized mouse press and release.
pub struct RecognizedTouchGesture implements Owned {
pub:
	kind       GestureKind
	scroll     ScrollEvent
	down       MouseDownEvent
	up         MouseUpEvent
	touch_drag TouchDragEvent
	long_press LongPressEvent
}

pub struct PendingLongPress {
pub:
	id    u64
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
		position:    position
		delta:       delta
		delta_kind:  .pixels
		modifiers:   Modifiers{}
		touch_phase: phase
		source:      .touch
	}
}

fn recognized_scroll(position Point, delta Point, phase TouchPhase) RecognizedTouchGesture {
	return RecognizedTouchGesture{
		kind:   .scroll
		scroll: scroll_event(position, delta, phase)
	}
}

fn recognized_long_press(start Point, position Point, phase TouchPhase) RecognizedTouchGesture {
	return RecognizedTouchGesture{
		kind:       .long_press
		long_press: LongPressEvent{ phase: phase, start_position: start, position: position }
	}
}

fn recognized_touch_drag(start Point, position Point, phase TouchPhase) RecognizedTouchGesture {
	return RecognizedTouchGesture{
		kind:       .touch_drag
		touch_drag: TouchDragEvent{ phase: phase, start_position: start, position: position }
	}
}
