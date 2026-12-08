// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/src/interactive.rs; original comments are in source_comments.v.
module gpuiinteractive

import math
import sync.arc

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub fn (b Bounds) bottom_left() Point { return Point{b.origin.x, b.origin.y + b.size.height} }

pub struct Modifiers {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct Capslock {
pub:
	on bool
}

pub struct Keystroke implements IClone {
pub:
	key       string
	key_char  ?string
	modifiers Modifiers
}

pub struct KeyDownEvent implements IClone {
pub:
	keystroke              Keystroke
	is_held                bool
	prefer_character_input bool
}

pub struct KeyUpEvent implements IClone {
pub:
	keystroke Keystroke
}

pub struct ModifiersChangedEvent {
pub:
	modifiers Modifiers
	capslock  Capslock
}

pub enum TouchPhase {
	moved
	started
	ended
	cancelled
}

pub type TouchId = u64

pub struct TouchEvent {
pub:
	id                 TouchId
	phase              TouchPhase
	position           Point
	predicted_position ?Point
	force              ?f32
}

pub enum MouseButton {
	left
	right
	middle
	navigate_back
	navigate_forward
}

pub enum NavigationDirection {
	back
	forward
}

pub enum KeyboardButton {
	enter
	space
}

pub struct MouseDownEvent {
pub:
	button      MouseButton
	position    Point
	modifiers   Modifiers
	click_count u64
	first_mouse bool
}

pub struct MouseUpEvent {
pub:
	button      MouseButton
	position    Point
	modifiers   Modifiers
	click_count u64
}

pub struct MouseClickEvent {
pub:
	down MouseDownEvent
	up   MouseUpEvent
}

pub enum PressureStage {
	zero
	normal
	force
}

pub struct MousePressureEvent {
pub:
	pressure  f32
	stage     PressureStage
	position  Point
	modifiers Modifiers
}

pub struct KeyboardClickEvent {
pub:
	button KeyboardButton
	bounds Bounds
}

pub struct TouchClickEvent {
pub:
	position   Point
	tap_count  u64
	long_press bool
}

pub type ClickEvent = KeyboardClickEvent | MouseClickEvent | TouchClickEvent

pub fn default_click_event() ClickEvent { return KeyboardClickEvent{} }

pub fn (event &ClickEvent) modifiers() Modifiers {
	return match event {
		MouseClickEvent { event.up.modifiers }
		else { Modifiers{} }
	}
}

pub fn (event &ClickEvent) position() Point {
	return match event {
		KeyboardClickEvent { event.bounds.bottom_left() }
		MouseClickEvent { event.up.position }
		TouchClickEvent { event.position }
	}
}

pub fn (event &ClickEvent) mouse_position() ?Point {
	if event is MouseClickEvent { return event.up.position }
	return none
}

pub fn (event &ClickEvent) is_right_click() bool {
	if event is MouseClickEvent { return event.down.button == .right && event.up.button == .right }
	return false
}

pub fn (event &ClickEvent) is_middle_click() bool {
	if event is MouseClickEvent {
		return event.down.button == .middle && event.up.button == .middle
	}
	return false
}

pub fn (event &ClickEvent) is_secondary() bool {
	if event is TouchClickEvent { return event.long_press }
	return event.is_right_click()
}

pub fn (event &ClickEvent) standard_click() bool {
	return match event {
		KeyboardClickEvent { true }
		MouseClickEvent { event.down.button == .left && event.up.button == .left }
		TouchClickEvent { !event.long_press }
	}
}

pub fn (event &ClickEvent) first_focus() bool {
	if event is MouseClickEvent { return event.down.first_mouse }
	return false
}

pub fn (event &ClickEvent) click_count() u64 {
	return match event {
		KeyboardClickEvent { u64(1) }
		MouseClickEvent { event.up.click_count }
		TouchClickEvent { event.tap_count }
	}
}

pub fn (event &ClickEvent) is_keyboard() bool { return event is KeyboardClickEvent }

pub fn mouse_buttons() []MouseButton {
	return [.left, .right, .middle, .navigate_back, .navigate_forward]
}

pub fn (event MouseDownEvent) is_focusing() bool { return event.button == .left }

pub fn (event MouseUpEvent) is_focusing() bool { return event.button == .left }

pub struct MouseMoveEvent {
pub:
	position       Point
	pressed_button ?MouseButton
	modifiers      Modifiers
}

pub fn (event MouseMoveEvent) dragging() bool {
	return if button := event.pressed_button { button == .left } else { false }
}

pub enum ScrollSource {
	pointer
	touch
}

pub enum ScrollUnit {
	lines
	pixels
}

pub struct ScrollDelta {
pub:
	unit  ScrollUnit
	delta Point
}

pub fn default_scroll_delta() ScrollDelta { return ScrollDelta{} }

pub fn (delta ScrollDelta) precise() bool { return delta.unit == .pixels }

pub fn (delta ScrollDelta) pixel_delta(line_height f32) Point {
	if delta.unit == .pixels { return delta.delta }
	return Point{line_height * delta.delta.x, line_height * delta.delta.y}
}

fn same_sign(a f32, b f32) bool {
	if math.is_nan(f64(a)) || math.is_nan(f64(b)) { return false }
	return math.signbit(f64(a)) == math.signbit(f64(b))
}

pub fn (delta ScrollDelta) coalesce(other ScrollDelta) ScrollDelta {
	if delta.unit != other.unit { return other }
	return ScrollDelta{other.unit, Point{if same_sign(delta.delta.x, other.delta.x) {
		delta.delta.x + other.delta.x
	} else {
		other.delta.x
	}, if same_sign(delta.delta.y, other.delta.y) {
		delta.delta.y + other.delta.y
	} else {
		other.delta.y
	}}}
}

pub struct ScrollEvent {
pub:
	position    Point
	delta       ScrollDelta
	modifiers   Modifiers
	touch_phase TouchPhase
	source      ScrollSource
}

pub type ScrollWheelEvent = ScrollEvent

pub struct PinchEvent {
pub:
	position  Point
	delta     f32
	modifiers Modifiers
	phase     TouchPhase
}

pub struct MouseExitEvent {
pub:
	position       Point
	pressed_button ?MouseButton
	modifiers      Modifiers
}

pub fn (event &'a ModifiersChangedEvent) deref['a]() &'a Modifiers { return &event.modifiers }

pub fn (event &'a ScrollEvent) deref['a]() &'a Modifiers { return &event.modifiers }

pub fn (event &'a PinchEvent) deref['a]() &'a Modifiers { return &event.modifiers }

pub fn (event &'a MouseExitEvent) deref['a]() &'a Modifiers { return &event.modifiers }

// Typed mirrors of sibling gesture values at the platform boundary.
pub struct LongPressEvent {
pub:
	phase          TouchPhase
	start_position Point
	position       Point
}

pub struct TouchDragEvent {
pub:
	phase          TouchPhase
	start_position Point
	position       Point
}

pub enum BackGesturePhase {
	started
	progressed
	committed
	cancelled
}

pub struct BackGestureEvent {
pub:
	phase          BackGesturePhase
	start_position Point
	progress       f32
}

pub struct ExternalPaths implements IClone, Drop {
pub mut:
	values []string
}

pub fn (paths &'a ExternalPaths) paths['a]() &'a []string { return &paths.values }

pub struct Empty {}

pub fn (paths &ExternalPaths) render() Empty { return Empty{} }

pub struct FileDragEntry implements IClone {
pub:
	path         string
	is_directory bool
}

pub struct FileDragPaths implements IClone, Drop {
pub mut:
	values []FileDragEntry
}

pub fn file_drag_paths(entries []FileDragEntry) FileDragPaths { return FileDragPaths{entries} }

pub fn (paths &'a FileDragPaths) entries['a]() &'a []FileDragEntry { return &paths.values }

pub type ExternalDragPayload = FileDragPaths

pub enum FileDropKind {
	entered
	pending
	submit
	exited
	ended
}

pub struct FileDropEvent implements IClone {
pub:
	kind     FileDropKind
	position Point
	paths    ExternalPaths
}

pub type InputPayload = BackGestureEvent
	| FileDropEvent
	| KeyDownEvent
	| KeyUpEvent
	| LongPressEvent
	| ModifiersChangedEvent
	| MouseDownEvent
	| MouseExitEvent
	| MouseMoveEvent
	| MousePressureEvent
	| MouseUpEvent
	| PinchEvent
	| ScrollEvent
	| TouchDragEvent
	| TouchEvent

pub interface InputEvent {
	to_platform_input() PlatformInput
}

pub fn platform_input[T](event T) PlatformInput { return event.to_platform_input() }

pub fn (event KeyDownEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event KeyUpEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event ModifiersChangedEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event TouchEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event MouseDownEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event MouseUpEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event MousePressureEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event MouseMoveEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event ScrollEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event PinchEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event MouseExitEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event FileDropEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event &'a PlatformInput) mouse_event['a]() ?&'a PlatformInput {
	match *event.owner.get() {
		KeyDownEvent, KeyUpEvent, ModifiersChangedEvent, TouchEvent { return none }
		else { return event }
	}
}

pub fn (event &'a PlatformInput) keyboard_event['a]() ?&'a PlatformInput {
	match *event.owner.get() {
		KeyDownEvent, KeyUpEvent, ModifiersChangedEvent { return event }
		else { return none }
	}
}

pub fn (event &PlatformInput) kind_name() string {
	return match *event.owner.get() {
		KeyDownEvent { 'key_down' }
		KeyUpEvent { 'key_up' }
		ModifiersChangedEvent { 'modifiers_changed' }
		MouseDownEvent { 'mouse_down' }
		MouseUpEvent { 'mouse_up' }
		MousePressureEvent { 'mouse_pressure' }
		MouseMoveEvent { 'mouse_move' }
		MouseExitEvent { 'mouse_exited' }
		ScrollEvent { 'scroll' }
		PinchEvent { 'pinch' }
		LongPressEvent { 'long_press' }
		TouchDragEvent { 'touch_drag' }
		BackGestureEvent { 'back_gesture' }
		FileDropEvent { 'file_drop' }
		TouchEvent { 'touch' }
	}
}

pub fn (event &'a PlatformInput) touch_event['a]() ?&'a PlatformInput {
	if event.kind_name() == 'touch' { return event }
	return none
}

@[markused]
pub fn (mut paths ExternalPaths) drop() {
	paths.values.clear()
	unsafe { paths.values.free() }
}

@[markused]
pub fn (mut paths FileDragPaths) drop() {
	paths.values.clear()
	unsafe { paths.values.free() }
}

pub struct PlatformInput implements Owned, IClone, Drop {
	owner arc.Arc[InputPayload] @[required]
}

pub fn (event &PlatformInput) clone() PlatformInput {
	return PlatformInput{ owner: event.owner.clone() }
}

@[markused]
pub fn (mut event PlatformInput) drop() { event.owner.drop() }

pub fn (event &'a PlatformInput) payload['a]() &'a InputPayload { return event.owner.get() }

pub fn (event LongPressEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event TouchDragEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}

pub fn (event BackGestureEvent) to_platform_input() PlatformInput {
	return PlatformInput{ owner: arc.new(InputPayload(event)) }
}
