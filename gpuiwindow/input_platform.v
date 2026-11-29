// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub struct OptionalGpuSpecs implements IClone {
pub mut:
	value ?GpuSpecs
}

pub struct OptionalSystemWindowTabs implements IClone {
pub mut:
	value ?[]SystemWindowTab
}

pub fn (window &Window) activate_window(mut cx App) {
	window.platform_effect('platform_window.activate', '', mut cx)
}

pub fn (window &Window) request_attention(mut cx App) {
	window.platform_effect('platform_window.request_attention', '', mut cx)
}

pub fn (window &Window) minimize_window(mut cx App) {
	window.platform_effect('platform_window.minimize', '', mut cx)
}

pub fn (window &Window) toggle_fullscreen(mut cx App) {
	window.platform_effect('platform_window.toggle_fullscreen', '', mut cx)
}

// On macOS this borderless fullscreen spans the menu bar and notch without
// creating a separate Mission Control space; the platform owns that behavior.
pub fn (window &Window) toggle_simple_fullscreen(mut cx App) {
	window.platform_effect('platform_window.toggle_simple_fullscreen', '', mut cx)
}

pub fn (mut window Window) invalidate_character_coordinates(mut cx App) {
	callback := cx.register_callback(RegisteredCallback{ internal: .invalidate_character_coordinates })
	window.on_next_frame(callback, mut cx)
}

fn (mut window Window) update_character_coordinates(mut cx App) ! {
	handler := cx.input.input_handler(window.window_id_value()) or { return }
	cx.set_input_handler(window.window_id_value(), none)
	bounds := window.query_selected_bounds(handler.id, mut cx) or {
		cx.set_input_handler(window.window_id_value(), handler)
		return err
	}
	if value := bounds.value {
		window.platform_effect('platform_window.update_ime_position', json2.encode(value), mut cx)
	}
	cx.set_input_handler(window.window_id_value(), handler)
}

fn (mut window Window) query_selected_bounds(handler_id u64, mut cx App) !NativeInputBounds {
	if callbacks := (&cx.input).handler_callbacks(handler_id) {
		if callback := callbacks.selected_bounds {
			return callback(handler_id, mut window, mut cx)!
		}
	}
	return cx.native_value[NativeInputBounds](HostRequest{ kind: 'input_handler.selected_bounds', window_id: window.window_id_value(), handler_id: handler_id })!
}

pub fn (window &Window) gpu_specs(mut cx App) !OptionalGpuSpecs {
	return cx.native_value[OptionalGpuSpecs](HostRequest{ kind: 'platform_window.gpu_specs', window_id: window.window_id_value() })!
}

pub fn (window &Window) titlebar_double_click(mut cx App) {
	cx.emit(HostEffect{
		kind:       'platform_window.titlebar_double_click'
		window_id:  window.window_id_value()
		properties: {
			'is_resizable':   window.state.is_resizable.str()
			'is_minimizable': window.state.is_minimizable.str()
		}
	})
}

pub fn (window &Window) window_title(mut cx App) !string {
	value := cx.native_value[NativeInputString](HostRequest{ kind: 'platform_window.get_title', window_id: window.window_id_value() })!
	return value.value.clone()
}

pub fn (window &Window) tabbed_windows(mut cx App) !OptionalSystemWindowTabs {
	return cx.native_value[OptionalSystemWindowTabs](HostRequest{ kind: 'platform_window.tabbed_windows', window_id: window.window_id_value() })!
}

pub fn (window &Window) tab_bar_visible(mut cx App) !bool {
	value := cx.native_value[NativeInputBool](HostRequest{ kind: 'platform_window.tab_bar_visible', window_id: window.window_id_value() })!
	return value.value
}

pub fn (window &Window) merge_all_windows(mut cx App) {
	window.platform_effect('platform_window.merge_all_windows', '', mut cx)
}

pub fn (window &Window) move_tab_to_new_window(mut cx App) {
	window.platform_effect('platform_window.move_tab_to_new_window', '', mut cx)
}

pub fn (window &Window) toggle_window_tab_overview(mut cx App) {
	window.platform_effect('platform_window.toggle_window_tab_overview', '', mut cx)
}

pub fn (window &Window) set_tabbing_identifier(identifier ?string, mut cx App) {
	window.platform_effect('platform_window.set_tabbing_identifier', json2.encode(NativeOptionalInputString{ value: identifier }), mut cx)
}

pub fn (window &Window) play_system_bell(mut cx App) {
	window.platform_effect('platform_window.play_system_bell', '', mut cx)
}
