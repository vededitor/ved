// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui_linux/src/linux/display_connection.rs.
module linuxplatform

/// Returns the display server `environment` selects among the windowed modes in `modes`:
/// Wayland, then X11.
// Backend.headless represents no matching graphical backend. The caller
// checks whether the current transition permits that fallback.
pub fn select_backend(modes WindowingModes, environment &GraphicalEnvironment, features Features) Backend {
	if features.wayland && modes.wayland && environment.values['WAYLAND_DISPLAY'].bytes.len != 0 {
		return .wayland
	}
	if features.x11 && modes.x11 && environment.values['DISPLAY'].bytes.len != 0 {
		return .x11
	}
	return .headless
}

/// A display server that [`DisplayConnection`] can connect to.
pub enum Backend {
	headless
	wayland
	x11
}

/// The display server a `LinuxPlatform` is connected to.
///
/// Every connection follows the same lifecycle, so that switching display modes acquires and
/// releases the same things at the same points:
///
/// - **Attach** (`attach` on the Wayland or X11 connection): connect, create the connection's
///   state, then register its event sources on the platform's loop. If a step fails, dropping
///   the partial connection undoes the earlier ones.
/// - **Detach** (drop): the platform refuses to switch while a window is open. A closed window
///   has already released everything bound to the connection, including its GPU objects, so
///   nothing waits. The platform takes the connection out of its `RefCell` before dropping it,
///   because dropping can call back into the platform. Dropping removes the event sources, stops
///   the desktop portal listener, hands the clipboard to a clipboard manager (X11, on a
///   background thread) and closes the connection.
///
/// Nothing tied to a display server outlives its connection. What does, in `LinuxCommon`, is
/// session-independent: the executors, the text system, callbacks and the power listener.
pub struct Connection implements Owned, IClone, Drop {
pub:
	backend  Backend
	resource Resource
}

pub fn (connection &Connection) clone() Connection {
	return Connection{ backend: connection.backend, resource: connection.resource.clone() }
}

@[markused]
pub fn (mut connection Connection) drop() { connection.resource.drop() }

pub fn (connection &Connection) is_headless() bool {
	return connection.backend == .headless
}

/// Whether a window is open.
fn (platform &LinuxPlatform) has_windows() !bool {
	return platform.connection_bool(Call{ op: .has_windows })
}

fn (platform &LinuxPlatform) window_identifier() !Reply {
	return platform.connection_call(Call{ op: .window_identifier })
}

// Keep a lease across native callbacks without holding the platform lock.
fn (platform &LinuxPlatform) connection_call(call Call) !Reply {
	mut connection := platform.connection_clone()
	defer { connection.drop() }
	return connection.dispatch(&platform.inner.get().host, call)
}

/// Evaluates `$connected` with `$connection` bound to the Wayland or X11 connection, or
/// `$headless` while headless, optionally binding the headless state.
fn (connection &Connection) dispatch(host &Host, call Call) !Reply {
	mut request := call
	defer { request.drop() }
	request.backend = connection.backend
	if connection.is_headless() {
		match request.op {
			.compositor_name { return Reply{ text: 'headless' } }
			/// The environment this connection was made in, or `None` while headless.
			.graphical_environment, .active_window, .window_stack, .read_primary,
			.read_clipboard, .window_identifier { return Reply{ status: .absent } }
			.set_cursor_style, .hide_cursor_until_mouse_moves, .open_uri, .reveal_path,
			.write_primary, .write_clipboard { return Reply{} }
			.is_cursor_visible { return Reply{ flag: true } }
			.is_screen_capture_supported { return Reply{ flag: false } }
			.keyboard_layout { request.text = 'unknown' }
			.has_windows, .displays, .primary_display, .open_window {}
			else { return error('unexpected headless operation: ${request.op}') }
		}
	}
	request.subjects << connection.resource.clone()
	return host.invoke(host.resource.get(), &request)
}
