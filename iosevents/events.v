// Conversion from UIKit events to V UI input events.
// Zed crates/gpui_ios/src/ios/events.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module iosevents

// A release faster than this, in points per second toward going back, commits
// a back gesture regardless of how far it travelled.
const back_commit_velocity = 300.0

// Native UIKit adapter types. All values are snapshots from V UI's iOS host;
// no Objective-C pointer escapes a borrow and no Rust event runtime is used.
pub struct Point {
pub:
	x f32
	y f32
}

pub enum GestureState {
	possible
	began
	changed
	ended
	cancelled
	failed
}

pub enum BackGesturePhase {
	progressed
	committed
	cancelled
}

pub struct BackGestureEvent {
pub:
	phase BackGesturePhase
	start_position Point
	progress f32
}

pub struct EdgePanSnapshot {
pub:
	right_edge bool
	width f64
	translation_x f64
	velocity_x f64
	state GestureState
}

fn clamp01(value f64) f64 {
	if value < 0 { return 0 }
	if value > 1 { return 1 }
	return value
}

// Converts a step of the screen-edge back gesture, whose Started phase was
// already delivered when the recognizer asked to begin.
//
// Like UINavigationController, a release commits when the gesture is past
// halfway without flicking back, or when it flicks forward quickly. Returns
// none for states that carry no step.
pub fn back_event(recognizer &EdgePanSnapshot, start_position Point) ?BackGestureEvent {
	// Gestures from the right edge move content leftward toward going back.
	direction := if recognizer.right_edge { -1.0 } else { 1.0 }
	width := if recognizer.width > 1 { recognizer.width } else { 1.0 }
	travel := recognizer.translation_x * direction
	progress := clamp01(travel / width)
	phase := match recognizer.state {
		.began, .changed { BackGesturePhase.progressed }
		.ended {
			velocity := recognizer.velocity_x * direction
			if velocity > back_commit_velocity || (progress > 0.5 && velocity > -back_commit_velocity) {
				BackGesturePhase.committed
			} else { BackGesturePhase.cancelled }
		}
		.cancelled, .failed { BackGesturePhase.cancelled }
		else { return none }
	}
	return BackGestureEvent{phase: phase, start_position: start_position, progress: f32(progress)}
}

pub enum NativeTouchPhase {
	began
	moved
	stationary
	ended
	cancelled
	other
}

pub enum TouchPhase {
	started
	moved
	ended
	cancelled
}

pub struct TouchSnapshot {
pub:
	native_id u64
	location Point
	phase NativeTouchPhase
	maximum_force f64
	force f64
}

pub fn touch_location_in_view(touch &TouchSnapshot) Point { return touch.location }

pub fn touch_phase(touch &TouchSnapshot) TouchPhase {
	return match touch.phase {
		.began { .started }
		.moved, .stationary { .moved }
		.ended { .ended }
		else { .cancelled }
	}
}

pub fn touch_id(touch &TouchSnapshot) u64 { return touch.native_id }

pub struct NativeModifiers {
pub:
	control bool
	alternate bool
	shift bool
	command bool
}

pub struct Modifiers {
pub:
	control bool
	alt bool
	shift bool
	platform bool
	function bool
}

pub struct PanSnapshot {
pub:
	state GestureState
	location Point
	translation Point
	flags NativeModifiers
}

pub interface PanHost {
mut:
	snapshot() PanSnapshot
	reset_translation()
}

pub enum ScrollSource {
	pointer
}

pub struct ScrollEvent {
pub:
	position Point
	delta Point
	modifiers Modifiers
	touch_phase TouchPhase
	source ScrollSource
}

// Converts one step of a trackpad or mouse-wheel scroll gesture.
//
// The recognizer's translation is reset after each step, so every event carries
// only the movement since the previous one. UIKit reports the translation in
// the direction the content should move, which matches GPUI's pixel deltas.
// Returns none for states that carry no scroll.
pub fn scroll_event(mut recognizer PanHost) ?ScrollEvent {
	snapshot := recognizer.snapshot()
	phase := match snapshot.state {
		.began { TouchPhase.started }
		.changed { TouchPhase.moved }
		.ended { TouchPhase.ended }
		.cancelled, .failed { TouchPhase.cancelled }
		else { return none }
	}
	recognizer.reset_translation()
	return ScrollEvent{
		position: snapshot.location
		delta: snapshot.translation
		modifiers: modifiers(snapshot.flags)
		touch_phase: phase
		source: .pointer
	}
}

fn modifiers(flags NativeModifiers) Modifiers {
	return Modifiers{control: flags.control, alt: flags.alternate, shift: flags.shift,
		platform: flags.command, function: false}
}

pub fn touch_force(touch &TouchSnapshot) ?f32 {
	if touch.maximum_force <= 0 { return none }
	return f32(clamp01(touch.force / touch.maximum_force))
}
