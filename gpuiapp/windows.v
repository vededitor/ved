// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import json2

pub fn (app &App) windows() []WindowHandle {
	mut result := []WindowHandle{}
	for id in app.windows_by_id.keys() { if handle := app.window_handles[id] { result << handle } }
	return result
}

pub fn (app &App) window_stack() ?[]WindowHandle {
	snapshot := app.platform.snapshot()
	if !snapshot.supports_window_stack { return none }
	mut stack := []WindowHandle{}
	for id in snapshot.window_stack { if handle := app.window_handles[id] { stack << handle } }
	return stack
}

pub fn (app &App) active_window() ?WindowHandle {
	id := app.platform.snapshot().active_window_id or { return none }
	return app.window_handles[id] or { WindowHandle{ id: id } }
}

pub fn (app &App) active_window_placement() ?WindowUpdateEntry {
	handle := app.active_window() or { return none }
	for index := app.window_update_stack.len - 1; index >= 0; index-- {
		if app.window_update_stack[index].window_id == handle.id {
			return app.window_update_stack[index]
		}
	}
	if handle.id !in app.windows_by_id || app.windows_by_id[handle.id].len == 0 { return none }
	// The key/index is validated above; the borrow remains tied to this source, and no map mutation occurs while it is used.
	window := unsafe { &app.windows_by_id[handle.id][0] }
	return WindowUpdateEntry{ window_id: handle.id, bounds: window.bounds, display_id: window.display_id }
}

pub fn (app &App) active_display() ?Display {
	placement := app.active_window_placement() or { return none }
	id := placement.display_id or { return none }
	return app.find_display(id)
}

pub fn (mut app App) sync_window_update_entry(window &Window) {
	for index := app.window_update_stack.len - 1; index >= 0; index-- {
		if app.window_update_stack[index].window_id == window.handle.id {
			app.window_update_stack[index].bounds = window.bounds
			app.window_update_stack[index].display_id = window.display_id
			return
		}
	}
}

pub fn (mut app App) open_window(options WindowOptions, build_root fn (mut Window, mut App) Entity) !WindowHandle {
	app.start_update()
	id := app.next_window_id
	app.next_window_id++
	app.windows_by_id[id] = []Window{}
	handle := WindowHandle{ id: id }
	mut window := app.window_new(handle, options, mut app) or {
		app.windows_by_id.delete(u64(id) + 0)
		app.finish_update()
		return err
	}
	app.window_update_stack << WindowUpdateEntry{ window_id: id, bounds: window.bounds, display_id: window.display_id }
	root := build_root(mut window, mut app)
	app.window_update_stack.pop()
	window.root = [root]
	app.defer_owned(new_owned_app_callback(CallbackCapture{ ids: [id] }, unsafe { static_app_dispatch(defer_window_appearance) }))
	// A window must draw once before return. On Windows the request-frame race
	// otherwise leaves DispatchTree without a root and crashes the first event.
	window.frames_drawn++
	window.operations << WindowOperation{ kind: .draw }
	window.operations << WindowOperation{ kind: .clear_frame }
	app.window_handles[id] = handle
	app.windows_by_id[id] = [window]
	app.finish_update()
	return handle
}

pub fn (mut app App) ensure_window(entity_id u64, window_id u64) {
	if entity_id !in app.current_window_by_entity {
		app.current_window_by_entity[entity_id] = window_id
	}
}

pub fn (mut app App) with_window(entity_id u64, callback fn (mut Window, mut App)) bool {
	id := app.current_window_by_entity[entity_id] or { return false }
	app.update_window_id(id, callback) or { return false }
	return true
}

pub fn (mut app App) update_window(handle WindowHandle, callback fn (mut Window, mut App)) ! {
	app.update_window_id(handle.id, callback)!
}

pub fn (mut app App) update_window_id(id u64, callback fn (mut Window, mut App)) ! {
	if !app.update_window_erased(id, callback) { return error('window not found') }
}

pub fn (mut app App) update_window_erased(id u64, callback fn (mut Window, mut App)) bool {
	app.start_update()
	if id !in app.windows_by_id || app.windows_by_id[id].len == 0 {
		app.finish_update()
		return false
	}
	mut window := app.windows_by_id[id].pop()
	assert window.root.len == 1, 'window has no root view'
	app.window_update_stack << WindowUpdateEntry{ window_id: id, bounds: window.bounds, display_id: window.display_id }
	callback(mut window, mut app)
	result := app.trail_window(id, window)
	app.finish_update()
	return result
}

fn (mut app App) trail_window(id u64, window Window) bool {
	mut pending := []Window{}
	pending << window
	app.window_update_stack.pop()
	if pending[0].removed {
		app.end_platform_drag(pending[0].handle.id)
		app.window_handles.delete(u64(id) + 0)
		app.windows_by_id.delete(u64(id) + 0)
		tracked := app.tracked_entities[id] or { []u64{} }
		app.tracked_entities.delete(u64(id) + 0)
		for entity_id in tracked {
			if entity_id in app.window_invalidators_by_entity {
				app.window_invalidators_by_entity[entity_id] = app.window_invalidators_by_entity[entity_id].filter(it != id)
			}
			if app.current_window_by_entity[entity_id] == id {
				app.current_window_by_entity.delete(entity_id)
			}
		}
		app.invoke_observers(.window_closed, 0, '', ObserverEvent{ window_id: id })
		quit_on_empty := match app.quit_mode {
			.explicit { false }
			.last_window_closed { true }
			.default_mode { app.platform.snapshot().family != .macos }
		}
		if quit_on_empty && app.windows_by_id.len == 0 { app.quit() }
	} else {
		if id !in app.windows_by_id {
			pending.clear()
			return false
		}
		// Materialize the whole-owner move before assigning the empty slot.
		// The pinned compiler omits a nested map-array append with a pop value.
		restored := pending.pop()
		app.windows_by_id[id] = [restored]
	}
	pending.clear()
	return true
}

pub fn (app &App) read_window[R](handle WindowHandle, type_id &string, callback fn (&Entity, &App) R) !R {
	validate_scoped_result[R]()
	if handle.id !in app.windows_by_id { return error('window not found') }
	assert app.windows_by_id[handle.id].len == 1, 'attempted to read a window that is already on the stack'
	// The key/index is validated above; the borrow remains tied to this source, and no map mutation occurs while it is used.
	root := unsafe { &app.windows_by_id[handle.id][0].root[0] }
	if root.type_id != *type_id { return error("root view's type has changed") }
	return callback(root, app)
}

pub fn (mut app App) clear_pending_keystrokes() {
	handles := app.windows()
	for handle in handles {
		app.update_window(handle, fn (mut window Window, mut _ App) {
			window.pending_keystrokes.clear()
		}) or {}
	}
}

pub fn (mut app App) drop_image(image Resource, current_window ?u64) {
	mut owner := image
	for id in app.windows_by_id.keys() {
		if app.windows_by_id[id].len > 0 {
			app.windows_by_id[id][0].dropped_images << owner.id
			app.windows_by_id[id][0].operations << WindowOperation{ kind: .drop_image, entity_id: owner.id }
		}
	}
	if id := current_window {
		app.platform.request(.invalidate_view, ['drop_image'], [], [id, owner.id], false, 0)
	}
	owner.drop()
}

pub struct DiagnosticPoint {
pub:
	x f32
	y f32
}

pub struct DiagnosticSize {
pub:
	width  f32
	height f32
}

pub struct DiagnosticBounds {
pub:
	origin DiagnosticPoint
	size   DiagnosticSize
}

pub struct DisplayDebug {
pub:
	id                       u64
	uuid                     ?string @[json_null]
	bounds                   DiagnosticBounds
	visible_bounds           DiagnosticBounds
	refresh_interval_seconds ?f64 @[json_null]
}

pub struct PowerModeDebug {
pub:
	cached   string
	platform string
}

pub struct AppDebug {
pub:
	compositor         string
	thermal_state      string
	power_mode         PowerModeDebug
	window_appearance  string
	cursor_visible     bool
	active_window_id   ?u64   @[json_null]
	window_stack       ?[]u64 @[json_null]
	primary_display_id ?u64   @[json_null]
	displays           []DisplayDebug
	windows            []json2.Any
	platform           json2.Any
}

fn diagnostic_bounds(bounds Bounds) DiagnosticBounds {
	return DiagnosticBounds{ origin: DiagnosticPoint{ x: bounds.x, y: bounds.y }, size: DiagnosticSize{ width: bounds.width, height: bounds.height } }
}

fn diagnostic_enum_name(name string) string {
	mut parts := []string{}
	for part in name.split('_') { parts << part.capitalize() }
	return parts.join('')
}

pub fn (app &App) debug_state() string {
	snapshot := app.platform.snapshot()
	mut displays := []DisplayDebug{}
	for index in 0 .. snapshot.displays.len {
		display := &snapshot.displays[index]
		interval := if ns := display.state.refresh_interval_ns {
			?f64(f64(ns) / 1_000_000_000.0)
		} else {
			?f64(none)
		}
		uuid := if display.uuid.len > 0 { ?string(display.uuid.clone()) } else { ?string(none) }
		displays << DisplayDebug{ id: display.id, uuid: uuid, bounds: diagnostic_bounds(display.state.bounds), visible_bounds: diagnostic_bounds(display.visible_bounds), refresh_interval_seconds: interval }
	}
	mut windows := []json2.Any{}
	for id in app.windows_by_id.keys() {
		if app.windows_by_id[id].len == 0 {
			windows << json2.Any({
				'id':       json2.Any(id)
				'updating': json2.Any(true)
			})
		} else {
			// The native Window module owns its diagnostic object. Preserve the
			// complete JSON value, including platform-specific nested fields.
			raw := app.window_debug(unsafe { &app.windows_by_id[id][0] })
			windows << json2.decode[json2.Any](raw) or { panic('invalid Window::debug_state adapter JSON: ${err}') }
		}
	}
	platform := json2.decode[json2.Any](snapshot.platform_debug) or { panic('invalid Platform::debug_state adapter JSON: ${err}') }
	stack := if snapshot.supports_window_stack {
		?[]u64(snapshot.window_stack.clone())
	} else {
		?[]u64(none)
	}
	return json2.encode(AppDebug{ compositor: snapshot.compositor, thermal_state: diagnostic_enum_name(snapshot.thermal.str()), power_mode: PowerModeDebug{ cached: diagnostic_enum_name(app.cached_power.str()), platform: diagnostic_enum_name(snapshot.power.str()) }, window_appearance: diagnostic_enum_name(snapshot.appearance.str()), cursor_visible: snapshot.cursor_visible, active_window_id: snapshot.active_window_id, window_stack: stack, primary_display_id: snapshot.primary_display_id, displays: displays, windows: windows, platform: platform })
}

fn missing_window_new(_ WindowHandle, _ WindowOptions, mut _ App) !Window {
	return error('Window::new adapter unavailable: install app.window_new')
}

fn defer_window_appearance(mut capture CallbackCapture, mut app App) {
	app.update_window_id(capture.ids[0], fn (mut window Window, mut _ App) {
		window.operations << WindowOperation{ kind: .appearance_changed }
	}) or {}
}

fn missing_window_debug_state(_ &Window) string {
	panic('Window::debug_state adapter unavailable: install app.set_window_debug')
}

@[markused]
pub fn (mut window Window) drop() {
	window.root.clear()
	window.operations.clear()
}
