// Zed crates/gpui_linux/src/linux/wayland/serial.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module waylandserial

import sync.arc

pub enum SerialKind {
	data_device
	input_method
	mouse_enter
	mouse_press
	key_press
}

pub struct Serial {
	raw u32
}

pub fn (serial Serial) as_raw() u32 { return serial.raw }

pub struct SelectionSerial {
	serial Serial
}

pub fn (serial SelectionSerial) as_raw() u32 { return serial.serial.as_raw() }

// Native Wayland proxy adapter: the host owns the protocol object and
// shares a handle with the tracker. Liveness is queried at activation time.
pub struct Surface {
pub:
	id u32
	alive arc.Atomic[bool]
}

pub fn (surface &Surface) clone() Surface {
	return Surface{id: surface.id, alive: surface.alive.clone()}
}

// The user interaction an xdg_activation_v1 token request must reference.
pub struct ActivationContext {
pub:
	serial Serial
	requesting_surface Surface
}

struct Press {
	serial Serial
	focused_surface ?Surface
}

// Helper for tracking of different serial kinds.
pub struct SerialTracker {
mut:
	serials map[SerialKind]Serial
	latest_press ?Press
}

pub fn new_tracker() SerialTracker { return SerialTracker{} }

pub fn (mut tracker SerialTracker) update(kind SerialKind, value u32) {
	tracker.update_with_focused_surface(kind, value, none)
}

// Like update, but for key and pointer presses also records the surface
// that had focus, which activation token requests must name alongside the serial.
pub fn (mut tracker SerialTracker) update_with_focused_surface(kind SerialKind, value u32, focused_surface ?Surface) {
	serial := Serial{raw: value}
	if kind == .key_press || kind == .mouse_press {
		tracker.latest_press = Press{serial: serial, focused_surface: focused_surface}
	}
	tracker.serials[kind] = serial
}

// Returns the latest tracked serial of the provided SerialKind.
//
// Returns a serial with a raw value of 0 if the kind has not been tracked.
pub fn (tracker &SerialTracker) get(kind SerialKind) Serial {
	return tracker.serials[kind] or { Serial{raw: 0} }
}

pub fn (tracker &SerialTracker) selection_serial() ?SelectionSerial {
	if press := tracker.latest_press {
		return SelectionSerial{serial: press.serial}
	}
	return none
}

// Returns the latest press if a still-alive surface had focus when it arrived.
pub fn (tracker &SerialTracker) activation_context() ?ActivationContext {
	if press := tracker.latest_press {
		if surface := press.focused_surface {
			if surface.alive.load() {
				return ActivationContext{serial: press.serial, requesting_surface: surface.clone()}
			}
		}
	}
	return none
}
