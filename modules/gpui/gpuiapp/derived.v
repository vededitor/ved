// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc

pub fn clone_display_state(state &DisplayState) DisplayState {
	return DisplayState{ bounds: state.bounds, refresh_interval_ns: state.refresh_interval_ns }
}

pub fn new_missing_glyph_slot() MissingGlyphCallbackSlot {
	return MissingGlyphCallbackSlot{ current: arc.new_atomic(u64(0)) }
}

pub fn quit_mode_default() QuitMode { return .default_mode }

pub fn cursor_hide_mode_default() CursorHideMode { return .on_typing_and_action }

pub fn clone_system_window_tab(tab &SystemWindowTab) SystemWindowTab {
	return SystemWindowTab{ id: tab.id, title: tab.title.clone(), handle: tab.handle, last_active_at: tab.last_active_at }
}

pub fn clone_window_update_entry(entry &WindowUpdateEntry) WindowUpdateEntry {
	return WindowUpdateEntry{ window_id: entry.window_id, bounds: entry.bounds, display_id: entry.display_id }
}

pub fn clone_tooltip(tooltip &AnyTooltip) AnyTooltip {
	return AnyTooltip{ view: tooltip.view.clone(), mouse_position: tooltip.mouse_position, shared_callback: tooltip.shared_callback.clone(), check_visible_and_update: tooltip.check_visible_and_update }
}

pub fn input_preference_name(preference InputPreference) string { return preference.str() }

pub fn keystroke_event_debug(event &KeystrokeEvent) string {
	return 'KeystrokeEvent { keystroke: ${event.keystroke}, input_preference: ${event.input_preference}, action: ${event.action}, context_stack: ${event.context_stack} }'
}
