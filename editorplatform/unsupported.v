// SPDX-License-Identifier: GPL-3.0-or-later
module editorplatform

// Typed placeholders preserve a compilable API on other targets. They must not
// pretend to create a window, draw pixels, or operate an unavailable clipboard.
$if !linux && !macos {
	pub fn open(_ string, _ int, _ int) !Window {
		return error('native editor host requires macOS or Linux X11/XWayland')
	}
	pub fn (window &Window) scale() f64 { return window.scale }
	pub fn (window &Window) start_window_drag() bool { return false }
	pub fn (window &Window) toggle_maximize_window() bool { return false }
	pub fn headless(_ int, _ int) !Window {
		return error('headless editor requires macOS or Linux')
	}
	@[markused]
	pub fn (mut window Window) drop() { window.handle = unsafe { nil } }
	pub fn (mut _ Window) poll(_ int) !Event {
		return error('missing native editor platform adapter: poll')
	}
	pub fn (mut _ Window) resize(_ int, _ int) ! {
		return error('missing native editor platform adapter: resize')
	}
	pub fn (mut _ Window) begin_frame(_ Color) ! {
		return error('missing native editor platform adapter: begin_frame')
	}
	pub fn (mut _ Window) fill_rect(_ Rect, _ Color) ! {
		return error('missing native editor platform adapter: fill_rect')
	}
	pub fn (mut _ Window) draw_text(_ &string, _ f64, _ f64, _ f64, _ Color) ! {
		return error('missing native editor platform adapter: draw_text')
	}
	pub fn (mut _ Window) draw_colored_text(_ &string, _ f64, _ f64, _ f64, _ Color, _ &[]TextColor) ! {
		return error('missing native editor platform adapter: draw_colored_text')
	}
	pub fn (mut _ Window) measure_text(_ &string, _ f64) !Metrics {
		return error('missing native editor platform adapter: measure_text')
	}
	pub fn (mut _ Window) hit_test(_ &string, _ f64, _ f64) !int {
		return error('missing native editor platform adapter: hit_test')
	}
	pub fn (mut _ Window) caret_x(_ &string, _ f64, _ int) !f64 {
		return error('missing native editor platform adapter: caret_x')
	}
	pub fn (mut _ Window) cluster_boundary(_ &string, _ int, _ int) !int {
		return error('missing native editor platform adapter: cluster_boundary')
	}
	pub fn (mut _ Window) grapheme_boundaries(_ &string) ![]i32 {
		return error('missing native editor platform adapter: grapheme_boundaries')
	}
	pub fn (mut _ Window) wrap_starts(_ &string, _ f64, _ f64) ![]i32 {
		return error('missing native editor platform adapter: wrap_starts')
	}
	pub fn (mut _ Window) wrap_ui_starts(_ &string, _ f64, _ f64) ![]i32 {
		return error('missing native editor platform adapter: wrap_ui_starts')
	}
	pub fn (mut _ Window) push_clip(_ Rect) ! {
		return error('missing native editor platform adapter: push_clip')
	}
	pub fn (mut _ Window) push_origin(_ f64, _ f64) ! {
		return error('missing native editor platform adapter: push_origin')
	}
	pub fn (mut _ Window) pop_clip() ! {
		return error('missing native editor platform adapter: pop_clip')
	}
	pub fn (mut _ Window) present() ! {
		return error('missing native editor platform adapter: present')
	}
	pub fn (mut _ Window) set_title(_ &string) ! {
		return error('missing native editor platform adapter: set_title')
	}
	pub fn (mut _ Window) set_clipboard(_ &string) ! {
		return error('missing native editor platform adapter: set_clipboard')
	}
	pub fn (mut _ Window) request_clipboard() ! {
		return error('missing native editor platform adapter: request_clipboard')
	}
	pub fn (mut _ Window) save_png(_ &string) ! {
		return error('missing native editor platform adapter: save_png')
	}
	pub fn (_ &Window) ink_pixels() !u64 {
		return error('missing native editor raster adapter: ink_pixels')
	}
	pub fn (_ &Window) pixel_checksum() !u64 {
		return error('missing native editor raster adapter: pixel_checksum')
	}
}
