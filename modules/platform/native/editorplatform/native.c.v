// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

$if linux || macos || windows {
	struct C.zp_event {
		kind            int
		key             u64
		modifiers       u32
		x               f64
		y               f64
		width           int
		height          int
		button          int
		click_count     int
		dx              f64
		dy              f64
		focused         int
		clipboard_reply int
		direct_text     int
		text            &char = unsafe { nil }
		text_len        uint
	}

	fn C.zp_open(&char, int, int, int) voidptr
	fn C.zp_error(voidptr) &char
	fn C.zp_close(voidptr)
	fn C.zp_poll(voidptr, int, &C.zp_event) int
	fn C.zp_event_clear(&C.zp_event)
	fn C.zp_resize(voidptr, int, int) int
	fn C.zp_begin_frame(voidptr, f64, f64, f64, f64) int
	fn C.zp_fill_rect(voidptr, f64, f64, f64, f64, f64, f64, f64, f64) int
	fn C.zp_draw_text(voidptr, &char, int, f64, f64, f64, f64, f64, f64, f64) int
	fn C.zp_draw_colored_text(voidptr, &char, int, f64, f64, f64, f64, f64, f64, f64, &C.zp_text_color, int) int
	fn C.zp_measure(voidptr, &char, int, f64, &f64, &f64, &f64) int
	fn C.zp_hit_test(voidptr, &char, int, f64, f64) int
	fn C.zp_caret_x(voidptr, &char, int, f64, int) f64
	fn C.zp_cluster_boundary(voidptr, &char, int, int, int) int
	fn C.zp_grapheme_boundaries(voidptr, &char, int, &i32) int
	fn C.zp_wrap_starts(voidptr, &char, int, f64, f64, &i32, int, int) int
	fn C.zp_clip(voidptr, f64, f64, f64, f64) int
	fn C.zp_unclip(voidptr) int
	fn C.zp_push_origin(voidptr, f64, f64) int
	fn C.zp_present(voidptr) int
	fn C.zp_title(voidptr, &char) int
	fn C.zp_clipboard_set(voidptr, &char, int) int
	fn C.zp_clipboard_request(voidptr) int
	fn C.zp_write_png(voidptr, &char) int
	fn C.zp_ink_pixels(voidptr) u64
	fn C.zp_pixel_checksum(voidptr) u64

	struct C.zp_text_color {
		start int
		end   int
		rgb   u32
		style int
	}

	fn native_error(handle voidptr) string { return unsafe { C.zp_error(handle).vstring().clone() } }

	pub fn open(title string, width int, height int) !Window {
		$if !ownership ? {
			$compile_error('editorplatform requires -ownership')
		}
		if title.contains('\x00') { return error('window title contains NUL') }
		handle := C.zp_open(title.str, width, height, 0)
		if handle == unsafe { nil } { return error(native_error(handle)) }
		return Window{ handle: handle, width: width, height: height }
	}

	pub fn headless(width int, height int) !Window {
		$if !ownership ? {
			$compile_error('editorplatform requires -ownership')
		}
		handle := C.zp_open(c'', width, height, 1)
		if handle == unsafe { nil } { return error(native_error(handle)) }
		return Window{ handle: handle, width: width, height: height, offscreen: true }
	}

	@[markused]
	pub fn (mut window Window) drop() {
		if window.handle != unsafe { nil } {
			C.zp_close(window.handle)
			window.handle = unsafe { nil }
		}
	}

	pub fn (mut window Window) poll(wait_ms int) !Event {
		if window.hosted { return window.next_hosted_event() }
		mut native := C.zp_event{}
		defer { C.zp_event_clear(&native) }
		result := C.zp_poll(window.handle, wait_ms, &native)
		if result < 0 { return error(native_error(window.handle)) }
		if result == 0 { return Event{} }
		if native.kind < 0 || native.kind > int(EventKind.mouse_leave) {
			return error('invalid native event kind')
		}
		text := if native.text == unsafe { nil } {
			''
		} else {
			unsafe { native.text.vstring_with_len(int(native.text_len)).clone() }
		}
		return Event{ kind: unsafe { EventKind(native.kind) }, text: text, key: native.key, modifiers: native.modifiers, x: native.x, y: native.y, width: native.width, height: native.height, button: native.button, click_count: native.click_count, wheel_x: native.dx, wheel_y: native.dy, focused: native.focused != 0, clipboard_reply: native.clipboard_reply != 0, direct_text: native.direct_text != 0 }
	}

	pub fn (mut window Window) resize(width int, height int) ! {
		if window.hosted {
			if C.zp_resize_scaled(window.handle, width, height, window.scale) == 0 {
				return error(native_error(window.handle))
			}
		} else if C.zp_resize(window.handle, width, height) == 0 {
			return error(native_error(window.handle))
		}
		window.width = width
		window.height = height
	}

	// Exclusive mutable borrows serialize shaping, hit testing and drawing
	// against the native resources owned by this Window.
	pub fn (mut window Window) measure_text(text &string, font_size f64) !Metrics {
		mut width := f64(0)
		mut height := f64(0)
		mut ascent := f64(0)
		if C.zp_measure(window.handle, text.str, text.len, font_size, &width, &height, &ascent) == 0 {
			return error(native_error(window.handle))
		}
		return Metrics{ width: width, height: height, ascent: ascent }
	}

	pub fn (mut window Window) hit_test(text &string, font_size f64, x f64) !int {
		index := C.zp_hit_test(window.handle, text.str, text.len, font_size, x)
		if index < 0 { return error(native_error(window.handle)) }
		return index
	}

	pub fn (mut window Window) caret_x(text &string, font_size f64, byte_offset int) !f64 {
		if byte_offset < 0 || byte_offset > text.len {
			return error('caret byte offset is outside text')
		}
		if byte_offset < text.len && (*text)[byte_offset] & 0xc0 == 0x80 {
			return error('caret byte offset splits UTF-8')
		}
		value := C.zp_caret_x(window.handle, text.str, text.len, font_size, byte_offset)
		if value < -1.0e100 { return error(native_error(window.handle)) }
		return value
	}

	pub fn (mut window Window) cluster_boundary(text &string, byte_offset int, direction int) !int {
		if byte_offset < 0 || byte_offset > text.len {
			return error('cluster byte offset is outside text')
		}
		index := C.zp_cluster_boundary(window.handle, text.str, text.len, byte_offset, direction)
		if index < 0 { return error(native_error(window.handle)) }
		return index
	}

	// Return the UTF-8 byte offsets of the native cursor stops, including both ends.
	pub fn (mut window Window) grapheme_boundaries(text &string) ![]i32 {
		if text.len > int(C.ZP_CLIP_LIMIT) { return error('Text must be at most 16 MiB') }
		mut offsets := []i32{len: text.len + 1}
		count := C.zp_grapheme_boundaries(window.handle, text.str, text.len, unsafe { &i32(offsets.data) })
		if count < 0 {
			drop_owned(offsets)
			return error(native_error(window.handle))
		}
		offsets.trim(count)
		return offsets
	}

	// Return the UTF-8 start of each display row in one document line.
	pub fn (mut window Window) wrap_starts(text &string, font_size f64, width f64) ![]i32 {
		return window.text_wrap_starts(text, font_size, width, false)
	}

	pub fn (mut window Window) wrap_ui_starts(text &string, font_size f64, width f64) ![]i32 {
		return window.text_wrap_starts(text, font_size, width, true)
	}

	fn (mut window Window) text_wrap_starts(text &string, font_size f64, width f64, ui_font bool) ![]i32 {
		mut offsets := []i32{len: 16}
		count := C.zp_wrap_starts(window.handle, text.str, text.len, font_size, width,
			unsafe { &i32(offsets.data) }, offsets.len, int(ui_font))
		if count < 1 {
			drop_owned(offsets)
			return error(native_error(window.handle))
		}
		if count > offsets.len {
			offsets = []i32{len: count}
			written := C.zp_wrap_starts(window.handle, text.str, text.len, font_size, width,
				unsafe { &i32(offsets.data) }, offsets.len, int(ui_font))
			if written != count {
				drop_owned(offsets)
				return error('Native line wrap offsets changed during layout.')
			}
		}
		offsets.trim(count)
		return offsets
	}

	pub fn (mut window Window) begin_frame(color Color) ! {
		if C.zp_begin_frame(window.handle, color.r, color.g, color.b, color.a) == 0 {
			return error(native_error(window.handle))
		}
	}

	pub fn (mut window Window) fill_rect(rect Rect, color Color) ! {
		if C.zp_fill_rect(window.handle, rect.x, rect.y, rect.width, rect.height, color.r, color.g, color.b, color.a) == 0 {
			return error(native_error(window.handle))
		}
	}

	pub fn (mut window Window) draw_text(text &string, x f64, y f64, font_size f64, color Color) ! {
		if C.zp_draw_text(window.handle, text.str, text.len, x, y, font_size, color.r, color.g, color.b, color.a) == 0 {
			return error(native_error(window.handle))
		}
	}

	// Draw one shaped line with foreground overrides in ordered, disjoint ranges.
	pub fn (mut window Window) draw_colored_text(text &string, x f64, y f64, font_size f64, color Color, ranges &[]TextColor) ! {
		if ranges.len == 0 {
			window.draw_text(text, x, y, font_size, color)!
			return
		}
		mut native := []C.zp_text_color{cap: ranges.len}
		mut previous_end := 0
		for range in *ranges {
			if range.start < previous_end || range.end <= range.start || range.end > text.len {
				return error('Text colors require ordered, nonoverlapping ranges within the line')
			}
			if (*text)[range.start] & 0xc0 == 0x80
				|| (range.end < text.len && (*text)[range.end] & 0xc0 == 0x80) {
				return error('Text color range splits UTF-8')
			}
			native << C.zp_text_color{ start: range.start, end: range.end, rgb: range.rgb, style: range.style_bits() }
			previous_end = range.end
		}
		// Both native renderers consume these ranges before returning.
		colors := unsafe { &native[0] }
		if C.zp_draw_colored_text(window.handle, text.str, text.len, x, y, font_size, color.r, color.g, color.b, color.a,
			colors, native.len) == 0 {
			return error(native_error(window.handle))
		}
	}

	pub fn (mut window Window) push_clip(rect Rect) ! {
		if C.zp_clip(window.handle, rect.x, rect.y, rect.width, rect.height) == 0 {
			return error(native_error(window.handle))
		}
	}

	// Draw relative to (x, y) until the matching pop_clip.
	pub fn (mut window Window) push_origin(x f64, y f64) ! {
		if C.zp_push_origin(window.handle, x, y) == 0 { return error(native_error(window.handle)) }
	}

	pub fn (mut window Window) pop_clip() ! {
		if C.zp_unclip(window.handle) == 0 { return error(native_error(window.handle)) }
	}

	pub fn (mut window Window) present() ! {
		if window.hosted {
			window.frame_ready = true
			return
		}
		if C.zp_present(window.handle) == 0 { return error(native_error(window.handle)) }
	}

	pub fn (mut window Window) set_title(title &string) ! {
		if title.contains('\x00') { return error('native string contains NUL') }
		if window.hosted {
			window.services.set_title(title.clone())
			return
		}
		if C.zp_title(window.handle, title.str) == 0 { return error(native_error(window.handle)) }
	}

	pub fn (mut window Window) set_clipboard(text &string) ! {
		if window.hosted {
			if !window.services.set_clipboard(text.clone()) { return error('Cannot write text to the clipboard') }
			return
		}
		if C.zp_clipboard_set(window.handle, text.str, text.len) == 0 {
			return error(native_error(window.handle))
		}
	}

	pub fn (mut window Window) request_clipboard() ! {
		if window.hosted {
			window.queue_clipboard_reply()
			return
		}
		if C.zp_clipboard_request(window.handle) == 0 { return error(native_error(window.handle)) }
	}

	pub fn (mut window Window) save_png(path &string) ! {
		if path.contains('\x00') { return error('native string contains NUL') }
		if C.zp_write_png(window.handle, path.str) == 0 { return error(native_error(window.handle)) }
	}

	pub fn (window &Window) ink_pixels() !u64 {
		value := C.zp_ink_pixels(window.handle)
		if value == ~u64(0) { return error(native_error(window.handle)) }
		return value
	}

	pub fn (window &Window) pixel_checksum() !u64 {
		value := C.zp_pixel_checksum(window.handle)
		if value == ~u64(0) { return error(native_error(window.handle)) }
		return value
	}
}
