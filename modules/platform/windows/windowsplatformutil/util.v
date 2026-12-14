// Zed crates/gpui_windows/src/util.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module windowsplatformutil

pub struct MessageWord {
pub:
	value u64
}
pub fn (w MessageWord) hiword() u16 { return u16((w.value >> 16) & 0xffff) }
pub fn (w MessageWord) loword() u16 { return u16(w.value & 0xffff) }
pub fn (w MessageWord) signed_hiword() i16 { return i16(w.hiword()) }
pub fn (w MessageWord) signed_loword() i16 { return i16(w.loword()) }

pub enum CursorStyle {
	arrow
	ibeam
	ibeam_vertical
	crosshair
	pointing_hand
	drag_link
	resize_left
	resize_right
	resize_left_right
	resize_column
	resize_up
	resize_down
	resize_up_down
	resize_row
	resize_up_left_down_right
	resize_up_right_down_left
	operation_not_allowed
}
pub enum CursorResource { arrow ibeam cross hand sizewe sizens sizenwse sizenesw no }
pub enum WindowAppearance { dark vibrant_dark light vibrant_light }
pub struct Color {
pub:
	r u8
	g u8
	b u8
}
pub struct LogicalPoint {
pub:
	x f32
	y f32
}
// Native Windows/V UI host; shared cursor resources are OS-owned.
pub interface WindowsHost {
	get_window_long_ptr(hwnd usize, index int) isize
	get_window_long32(hwnd usize, index int) int
	foreground_color() !Color
mut:
	set_window_long_ptr(hwnd usize, index int, value isize) isize
	set_window_long32(hwnd usize, index int, value int) int
	load_shared_cursor(resource CursorResource) !usize
	set_dwm_dark_mode(hwnd usize, enabled bool) !
	log_error(message &string)
}

pub fn get_window_long(hwnd usize, index int, host &WindowsHost) isize {
	$if x64 || arm64 {
		return host.get_window_long_ptr(hwnd, index)
	} $else {
		return isize(host.get_window_long32(hwnd, index))
	}
}
pub fn set_window_long(hwnd usize, index int, value isize, mut host WindowsHost) isize {
	$if x64 || arm64 {
		return host.set_window_long_ptr(hwnd, index, value)
	} $else {
		return isize(host.set_window_long32(hwnd, index, int(value)))
	}
}
pub fn windows_credentials_target_name(url &string) string { return 'zed:url=${*url}' }
pub struct CursorCache {
mut:
	handles map[int]usize
}
pub fn (mut cache CursorCache) load_cursor(style CursorStyle, mut host WindowsHost) ?usize {
	resource := match style {
		.ibeam, .ibeam_vertical { CursorResource.ibeam }
		.crosshair { CursorResource.cross }
		.pointing_hand, .drag_link { CursorResource.hand }
		.resize_left, .resize_right, .resize_left_right, .resize_column { CursorResource.sizewe }
		.resize_up, .resize_down, .resize_up_down, .resize_row { CursorResource.sizens }
		.resize_up_left_down_right { CursorResource.sizenwse }
		.resize_up_right_down_left { CursorResource.sizenesw }
		.operation_not_allowed { CursorResource.no }
		else { CursorResource.arrow }
	}
	key := int(resource)
	if handle := cache.handles[key] { return handle }
	handle := host.load_shared_cursor(resource) or {
		message := err.msg()
		host.log_error(&message)
		usize(0)
	}
	cache.handles[key] = handle
	return handle
}
// This function is used to configure the dark mode for the window built-in title bar.
pub fn configure_dwm_dark_mode(hwnd usize, appearance WindowAppearance, mut host WindowsHost) {
	host.set_dwm_dark_mode(hwnd, appearance in [.dark, .vibrant_dark]) or {
		message := err.msg()
		host.log_error(&message)
	}
}
pub fn logical_point(x f32, y f32, scale_factor f32) LogicalPoint {
	return LogicalPoint{x: x / scale_factor, y: y / scale_factor}
}
// https://learn.microsoft.com/en-us/windows/apps/desktop/modernize/apply-windows-themes
pub fn system_appearance(host &WindowsHost) !WindowAppearance {
	color := host.foreground_color()!
	// If the foreground is light, then is_color_light will evaluate to true,
	// meaning Dark mode is enabled.
	return if is_color_light(&color) { WindowAppearance.dark } else { WindowAppearance.light }
}
fn is_color_light(color &Color) bool {
	return 5 * u32(color.g) + 2 * u32(color.r) + u32(color.b) > 8 * 128
}
