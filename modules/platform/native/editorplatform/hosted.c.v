// SPDX-License-Identifier: GPL-3.0-or-later
// A hosted raster draws the editor for a window owned by UI2. UI2 delivers
// input, owns the clipboard and title, and presents the copied pixels.
module editorplatform

$if linux || macos || windows {
	fn C.zp_resize_scaled(voidptr, int, int, f64) int
	fn C.zp_pixel_size(voidptr, &i32, &i32) int
	fn C.zp_copy_rgba(voidptr, &u8, uint) int
	fn C.zp_x11_display_available() int

	pub fn hosted(width int, height int, services HostServices) !Window {
		$if !ownership ? {
			$compile_error('editorplatform requires -ownership')
		}
		if voidptr(services.set_title) == unsafe { nil } || voidptr(services.set_clipboard) == unsafe { nil }
			|| voidptr(services.clipboard_text) == unsafe { nil } {
			return error('A hosted editor window requires title and clipboard services')
		}
		handle := C.zp_open(c'', width, height, 2)
		if handle == unsafe { nil } { return error(native_error(handle)) }
		return Window{ handle: handle, width: width, height: height, hosted: true, services: services }
	}

	// The host's window system can open a window. UI2's X11 backend aborts
	// without a display, so Linux probes one first.
	pub fn ensure_window_system() ! {
		$if linux {
			if C.zp_x11_display_available() == 0 {
				return error('Cannot open X11 DISPLAY. Start an X11/XWayland session or use --render output.png.')
			}
		}
	}

	pub fn (window &Window) is_hosted() bool { return window.hosted }

	// Let the host move the window with the pointer, as a press on a native
	// title bar does. Call while handling that press.
	pub fn (window &Window) start_window_drag() bool {
		if !window.hosted || voidptr(window.services.start_window_drag) == unsafe { nil } { return false }
		return window.services.start_window_drag()
	}

	// Zoom or restore the window, as a double click on a native title bar does.
	pub fn (window &Window) toggle_maximize_window() bool {
		if !window.hosted || voidptr(window.services.toggle_maximize_window) == unsafe { nil } { return false }
		return window.services.toggle_maximize_window()
	}

	pub fn (window &Window) scale() f64 { return window.scale }

	// Rasterize at a backing scale: the host window's, or a Retina render's.
	// Layout stays in points.
	pub fn (mut window Window) set_scale(scale f64) ! {
		if !window.hosted && !window.offscreen { return error('A native window follows its own backing scale') }
		if scale == window.scale { return }
		if C.zp_resize_scaled(window.handle, window.width, window.height, scale) == 0 {
			return error(native_error(window.handle))
		}
		window.scale = scale
	}

	// Events are delivered in order. Text is owned by the queued event.
	pub fn (mut window Window) push_event(event Event) {
		window.queue << event
	}

	pub fn (window &Window) pending_events() int { return window.queue.len }

	fn (mut window Window) next_hosted_event() Event {
		if window.queue.len == 0 { return Event{} }
		event := window.queue[0].clone()
		window.queue.delete(0)
		return event
	}

	pub fn (window &Window) frame_pending() bool { return window.frame_ready }

	// Report whether present() completed a frame since the last call.
	pub fn (mut window Window) take_frame() bool {
		ready := window.frame_ready
		window.frame_ready = false
		return ready
	}

	pub fn (window &Window) pixel_size() !(int, int) {
		if !window.hosted && !window.offscreen { return error('Pixel copies require a raster surface') }
		mut width := i32(0)
		mut height := i32(0)
		if C.zp_pixel_size(window.handle, &width, &height) == 0 { return error(native_error(window.handle)) }
		return int(width), int(height)
	}

	// Copy the current frame as premultiplied RGBA rows. The buffer is resized as needed.
	pub fn (window &Window) copy_rgba(mut pixels []u8) !(int, int) {
		width, height := window.pixel_size()!
		needed := width * height * 4
		if pixels.len != needed { pixels = []u8{len: needed} }
		if C.zp_copy_rgba(window.handle, pixels.data, uint(needed)) == 0 {
			return error(native_error(window.handle))
		}
		return width, height
	}

	// The hosted clipboard is synchronous; the editor still receives an event.
	fn (mut window Window) queue_clipboard_reply() {
		text := window.services.clipboard_text() or { '' }
		if text.len > int(C.ZP_CLIP_LIMIT) || text.contains('\x00') {
			window.queue << Event{ kind: .input_error, clipboard_reply: true, text: 'Clipboard must contain UTF-8 text without NUL and at most 16 MiB.' }
			return
		}
		window.queue << Event{ kind: .clipboard, clipboard_reply: true, text: text }
	}
}
