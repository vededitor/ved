// SPDX-License-Identifier: Apache-2.0
module gpuiapp

pub fn (app &App) has_active_drag() bool { return app.active_drag.len > 0 }

pub fn (app &App) active_drag_cursor_style() ?CursorStyle {
	if app.active_drag.len == 0 { return none }
	return app.active_drag[0].cursor_style
}

pub fn (mut app App) stop_active_drag(mut window Window) bool {
	if app.active_drag.len == 0 { return false }
	app.active_drag.clear()
	if app.platform_owned_drag.len > 0 && app.platform_owned_drag[0].source_window == window.handle.id && app.platform_owned_drag[0].state == .restored_in_source_window {
		app.platform_owned_drag.clear()
	}
	window.dirty = true
	window.operations << WindowOperation{ kind: .refresh }
	return true
}

pub fn (mut app App) hand_active_drag_to_platform(source_window u64) bool {
	if app.active_drag.len == 0 { return false }
	drag := app.active_drag.pop()
	app.platform_owned_drag = [PlatformOwnedDrag{ source_window: source_window, state: .suspended, drag: [drag] }]
	return true
}

pub fn (mut app App) restore_platform_drag(source_window u64) bool {
	if app.platform_owned_drag.len == 0 || app.platform_owned_drag[0].source_window != source_window {
		return false
	}
	state := app.platform_owned_drag[0].state
	app.platform_owned_drag[0].state = .restored_in_source_window
	if state != .suspended { return false }
	app.active_drag = [app.platform_owned_drag[0].drag.pop()]
	return true
}

pub fn (mut app App) hand_restored_drag_to_platform(source_window u64) bool {
	if app.platform_owned_drag.len == 0 || app.platform_owned_drag[0].source_window != source_window || app.platform_owned_drag[0].state != .restored_in_source_window {
		return false
	}
	if app.active_drag.len == 0 { return false }
	app.platform_owned_drag[0].drag = [app.active_drag.pop()]
	app.platform_owned_drag[0].state = .suspended
	return true
}

pub fn (mut app App) end_platform_drag(source_window u64) bool {
	if app.platform_owned_drag.len == 0 || app.platform_owned_drag[0].source_window != source_window {
		return false
	}
	app.platform_owned_drag.clear()
	app.active_drag.clear()
	return true
}

pub fn (mut app App) set_active_drag_cursor_style(style CursorStyle, mut window Window) bool {
	if app.active_drag.len == 0 { return false }
	app.active_drag[0].cursor_style = style
	window.dirty = true
	window.operations << WindowOperation{ kind: .refresh }
	return true
}

@[unsafe]
pub fn (mut app App) set_prompt_builder(renderer PromptRenderer) {
	app.owned_prompt_builder.clear()
	app.prompt_builder = [renderer]
	app.prompt_default = false
}

pub fn (mut app App) reset_prompt_builder() {
	app.prompt_builder.clear()
	app.owned_prompt_builder.clear()
	app.prompt_default = true
}

@[unsafe]
pub fn (mut app App) set_inspector_renderer(renderer InspectorRenderer) {
	app.owned_inspector_renderer.clear()
	app.inspector_renderer = [renderer]
}

@[unsafe]
pub fn (mut app App) register_inspector_element(type_id string, renderer InspectorRenderer) {
	app.owned_inspector_elements.delete(type_id)
	app.inspector_elements[type_id] = renderer
}
