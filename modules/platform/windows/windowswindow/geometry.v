// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

pub fn logical_point(x f32, y f32, scale f32) Point { return Point{x / scale, y / scale} }

pub fn device_bounds(value Bounds, scale f32) DeviceBounds {
	return DeviceBounds{ origin: DevicePoint{int(value.origin.x * scale), int(value.origin.y * scale)}, size: DeviceSize{int(value.size.width * scale), int(value.size.height * scale)} }
}

// Source line 1531: // NOTE:
// Source line 1532: // The reason we're not using `AdjustWindowRectEx()` here is
// Source line 1533: // that the size reported by this function is incorrect.
// Source line 1534: // You can test it, and there are similar discussions online.
// Source line 1535: // See: https://stackoverflow.com/questions/12423584/how-to-set-exact-client-size-for-overlapped-window-winapi
// Source line 1536: //
// Source line 1537: // So we manually calculate these values here.
pub fn calculate_window_rect(value DeviceBounds, offset &WindowBorderOffset) Rect {
	left := offset.width / 2
	top := offset.height / 2
	return Rect{ left: value.origin.x - left, top: value.origin.y - top, right: value.origin.x + value.size.width + offset.width - left, bottom: value.origin.y + value.size.height + offset.height - top }
}

pub fn calculate_client_rect(rect Rect, offset &WindowBorderOffset, scale f32) Bounds {
	left := rect.left + offset.width / 2
	top := rect.top + offset.height / 2
	right := rect.right - (offset.width - offset.width / 2)
	bottom := rect.bottom - (offset.height - offset.height / 2)
	return Bounds{ origin: logical_point(f32(left), f32(top), scale), size: Size{f32(right - left) / scale, f32(bottom - top) / scale} }
}

pub fn (mut value WindowBorderOffset) update(hwnd u64, api &Api) ! {
	window := invoke(api, Call{ kind: .get_window_rect, hwnd: hwnd })!

	client := invoke(api, Call{ kind: .get_client_rect, hwnd: hwnd })!

	value.width = (window.rect.right - window.rect.left) - (client.rect.right - client.rect.left)
	value.height = (window.rect.bottom - window.rect.top) - (client.rect.bottom - client.rect.top)
}

// Source line 1586: // the bounds may be not inside the display
// Source line 1592: // `bounds` is expressed in logical pixels for `display`, so it must be converted
// Source line 1593: // to device pixels using that display's own scale factor. The window's current
// Source line 1594: // scale factor can't be used here: `CreateWindowExW` was called with
// Source line 1595: // `CW_USEDEFAULT`, so at this point the window may still be sitting on whichever
// Source line 1596: // monitor Windows picked by default, which can have a different DPI than `display`
// Source line 1597: // and would otherwise throw off the physical position (e.g. leaving the window
// Source line 1598: // partially off-screen when moved to a monitor with a different scale factor).
pub fn retrieve_window_placement(hwnd u64, display Display, initial Bounds, offset &WindowBorderOffset, api &Api) !Placement {
	response := invoke(api, Call{ kind: .get_window_placement, hwnd: hwnd })!

	mut placement := response.placement
	bounds := if display.contains(initial) { initial } else { display.default_bounds }
	placement.normal_position = calculate_window_rect(device_bounds(bounds, display.scale), offset)
	return placement
}

pub fn new_click_state(api &Api) ClickState {
	return ClickState{ tolerance_width: int(native_int(api, Call{ kind: .double_click_width })), tolerance_height: int(native_int(api, Call{ kind: .double_click_height })), interval_ms: native_int(api, Call{ kind: .double_click_interval }), last_click_ms: native_int(api, Call{ kind: .clock_ms }) }
}

pub fn (value &ClickState) is_double_click(position DevicePoint, now_ms i64) bool {
	dx := i64(value.last_position.x) - i64(position.x)
	dy := i64(value.last_position.y) - i64(position.y)
	return now_ms - value.last_click_ms < value.interval_ms && abs_i64(dx) <= value.tolerance_width && abs_i64(dy) <= value.tolerance_height
}

fn abs_i64(value i64) i64 { return if value < 0 { -value } else { value } }

// Source line 1317: /// update self and return the needed click count
pub fn (mut value ClickState) update(button MouseButton, position DevicePoint, api &Api) u64 {
	if value.button == button && value.is_double_click(position, native_int(api, Call{ kind: .clock_ms })) {
		value.current_count++
	} else {
		value.current_count = 1
	}
	value.last_click_ms = native_int(api, Call{ kind: .clock_ms })
	value.last_position = position
	value.button = button
	return value.current_count
}

// Source line 1333: // SPI_SETDOUBLECLKWIDTH
// Source line 1337: // SPI_SETDOUBLECLKHEIGHT
// Source line 1341: // SPI_SETDOUBLECLICKTIME
pub fn (mut value ClickState) system_update(wparam u64, api &Api) {
	match wparam {
		29 { value.tolerance_width = int(native_int(api, Call{ kind: .double_click_width })) }
		30 { value.tolerance_height = int(native_int(api, Call{ kind: .double_click_height })) }
		32 { value.interval_ms = native_int(api, Call{ kind: .double_click_interval }) }
		else {}
	}
}

// Source line 1686: /// Whether the window's contents can reach the screen: it's shown, not
// Source line 1687: /// minimized, and not cloaked by DWM, which hides windows on other virtual
// Source line 1688: /// desktops without changing their visible state.
pub fn is_window_presentable(api &Api, hwnd u64) bool {
	return native_bool(api, Call{ kind: .is_visible, hwnd: hwnd }) && !native_bool(api, Call{ kind: .is_iconic, hwnd: hwnd }) && !is_cloaked(api, hwnd)
}

pub fn is_cloaked(api &Api, hwnd u64) bool {
	reply := invoke(api, Call{ kind: .is_cloaked, hwnd: hwnd }) or {
		drop_owned(err)
		return false
	}

	return reply.int_value != 0
}

// Source line 1675: // When the platform title bar is hidden, Windows may think that our application is meant to appear 'fullscreen'
// Source line 1676: // and will stop the taskbar from appearing on top of our window. Prevent this.
// Source line 1677: // https://devblogs.microsoft.com/oldnewthing/20250522-00/?p=111211
pub fn set_non_rude_hwnd(api &Api, hwnd u64, enabled bool) {
	effect(api, Call{ kind: if enabled { .set_non_rude } else { .remove_non_rude }, hwnd: hwnd, text: 'NonRudeHWND', id: if enabled {
		u64(1)
	} else {
		u64(0)
	} })
}

// Source line 1608: // DWMWA_SYSTEMBACKDROP_TYPE is available only on version 22621 or later
// Source line 1609: // using SetWindowCompositionAttributeType as a fallback
pub fn dwm_set_window_composition_attribute(api &Api, hwnd u64, backdrop u32) {
	version := invoke(api, Call{ kind: .os_build }) or {
		drop_owned(err)
		return
	}

	if version.int_value < 22621 { return }
	response := invoke(api, Call{ kind: .set_backdrop, hwnd: hwnd, flags: backdrop }) or {
		drop_owned(err)
		return
	}
	drop_owned(response)
}

pub fn set_window_composition_attribute(api &Api, hwnd u64, color ?Rgba, state u32) {
	version := invoke(api, Call{ kind: .os_build }) or {
		drop_owned(err)
		return
	}

	if version.int_value < 17763 { return }
	module_handle := invoke(api, Call{ kind: .user32_module, text: 'user32.dll' }) or {
		log_error(api, err)
		return
	}

	address := logged(api, Call{ kind: .composition_function, id: module_handle.id, text: 'SetWindowCompositionAttribute' })

	if address.id == 0 { return }
	c := color or { Rgba{} }
	acrylic := state == 4
	alpha := if acrylic && c.a == 0 { u8(1) } else { c.a }
	accent := AccentPolicy{ accent_state: state, accent_flags: if acrylic { u32(0) } else { u32(2) }, gradient_color: u32(c.r) | (u32(c.g) << 8) | (u32(c.b) << 16) | (u32(alpha) << 24) }
	response := invoke(api, Call{ kind: .set_composition, hwnd: hwnd, id: address.id, flags: 0x13, accent: accent }) or {
		drop_owned(err)
		return
	}
	drop_owned(response)
}
