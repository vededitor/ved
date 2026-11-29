// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub fn (mut window Window) refresh_visibility(mut cx App) ! {
	snapshot := window.native_snapshot(mut cx)!
	if window.state.visibility != snapshot.visibility {
		window.state.visibility = snapshot.visibility
		if cx.core.profiler_enabled {
			cx.emit(HostEffect{ kind: 'profiler.record_window_visibility', window_id: window.window_id_value(), payload: json2.encode(snapshot.visibility) })
		}
		window.notify_observers('visibility', CallbackInput{ data: json2.encode(snapshot.visibility) }, mut cx)!
	}
	if cx.core.profiler_enabled && (window.invalidator.is_dirty(&cx) || window.state.needs_present) {
		cx.emit(HostEffect{ kind: 'profiler.record_frame_pending', window_id: window.window_id_value(), duration_ns: cx.now_ns })
	}
}

pub fn (window &Window) visibility() WindowVisibility { return window.state.visibility }

pub fn (window &Window) is_visible() bool { return window.state.visibility == .visible }

pub fn (mut window Window) is_maximized(mut cx App) !bool {
	return window.native_snapshot(mut cx)!.maximized
}

pub fn (window &Window) request_decorations(decorations WindowDecorations, mut cx App) {
	window.platform_effect('platform_window.request_decorations', json2.encode(decorations), mut cx)
}

pub fn (window &Window) set_exclusive_zone(zone f32, mut cx App) {
	window.platform_effect('platform_window.set_exclusive_zone', json2.encode(zone), mut cx)
}

pub fn (window &Window) set_exclusive_edge(edge string, mut cx App) {
	if window.state.platform == .linux {
		window.platform_effect('platform_window.set_exclusive_edge', edge, mut cx)
	}
}

pub fn (window &Window) start_window_resize(edge string, mut cx App) {
	if window.state.is_resizable {
		window.platform_effect('platform_window.start_window_resize', edge, mut cx)
	}
}

pub struct NativeInputRegion implements IClone {
pub mut:
	region ?[]Bounds
}

pub fn (window &Window) set_input_region(region ?[]Bounds, mut cx App) {
	// None restores the full region; Some([]) deliberately accepts no input.
	payload := if rects := region {
		json2.encode(NativeInputRegion{ region: rects.clone() })
	} else {
		'{"region":null}'
	}
	window.platform_effect('platform_window.set_input_region', payload, mut cx)
}

pub fn (mut window Window) window_bounds(mut cx App) !WindowBounds {
	return window.native_snapshot(mut cx)!.window_bounds
}

pub fn (window &Window) last_window_bounds() WindowBounds { return window.state.last_window_bounds }

pub fn (window &Window) display_id() ?u64 { return window.state.display_id }

pub fn (mut window Window) inner_window_bounds(mut cx App) !WindowBounds {
	return window.native_snapshot(mut cx)!.inner_window_bounds
}

pub struct NativeOptionalBytes implements IClone {
pub mut:
	value ?[]u8
}

pub fn (mut window Window) native_window_state(mut cx App) !NativeOptionalBytes {
	return NativeOptionalBytes{ value: window.native_snapshot(mut cx)!.native_state }
}

pub fn (window &Window) restore_native_window_state(state []u8, mut cx App) {
	window.platform_effect('platform_window.restore_native_window_state', json2.encode(state.clone()), mut cx)
}

pub fn (mut window Window) bounds_changed(mut cx App) ! {
	snapshot := window.native_snapshot(mut cx)!
	if window.state.scale_factor != snapshot.scale_factor {
		window.state.scale_factor = snapshot.scale_factor
		if !window.render.layout_engine_taken {
			cx.native_call(HostRequest{ kind: 'taffy.clear_layout_cache', window_id: window.window_id_value() })!
		}
	}
	window.state.viewport_size = snapshot.content_size
	window.state.last_window_bounds = snapshot.window_bounds
	cx.native_call(HostRequest{ kind: 'app.sync_window_update_entry', window_id: window.window_id_value(), payload: json2.encode(WindowUpdateEntry{ viewport_size: window.state.viewport_size, scale_factor: window.state.scale_factor, last_window_bounds: window.state.last_window_bounds }) })!
	window.input.mouse_position = snapshot.mouse_position
	window.refresh(mut cx)
	window.notify_observers('bounds', CallbackInput{}, mut cx)!
}

pub struct WindowUpdateEntry {
pub mut:
	viewport_size      Size
	scale_factor       f32
	last_window_bounds WindowBounds
}

pub struct NativeDisplays implements IClone {
pub mut:
	displays           []DisplaySnapshot
	primary_display_id ?u64
}

pub fn (mut window Window) display_changed(mut cx App) ! {
	display_id := window.native_snapshot(mut cx)!.display_id
	moved := display_id != window.state.display_id
	window.state.display_id = display_id
	if !moved { return }
	if id := display_id {
		if (&cx.core).display_snapshot(id) == none {
			// Window and display notifications are unordered. Refresh App's
			// display records before invoking observers of the moved window.
			displays := cx.native_value[NativeDisplays](HostRequest{ kind: 'app.displays_changed' })!
			cx.core.displays.clear()
			for display in displays.displays { cx.core.displays[display.id] = display.clone() }
			cx.core.primary_display_id = displays.primary_display_id
		}
	}
	window.notify_display_observers(mut cx)!
}

pub fn (mut window Window) notify_display_observers(mut cx App) ! {
	window.notify_observers('display', CallbackInput{}, mut cx)!
}

pub fn (window &Window) refresh_interval(cx &App) ?i64 {
	id := window.state.display_id or { return none }
	display := cx.core.display_snapshot(id) or { return none }
	return display.refresh_interval_ns
}

pub fn (mut window Window) bounds(mut cx App) !Bounds {
	return window.native_snapshot(mut cx)!.bounds
}

pub fn (mut window Window) insets(mut cx App) !WindowInsets {
	return window.native_snapshot(mut cx)!.insets
}

pub fn (window &Window) rendered_scene() Scene { return window.rendered_frame.scene.clone() }

pub fn (mut window Window) resize(size Size, mut cx App) {
	window.platform_effect('platform_window.resize', json2.encode(size), mut cx)
}

pub fn (mut window Window) is_fullscreen(mut cx App) !bool {
	return window.native_snapshot(mut cx)!.fullscreen
}

pub fn (mut window Window) is_simple_fullscreen(mut cx App) !bool {
	return window.native_snapshot(mut cx)!.simple_fullscreen
}

pub fn (mut window Window) appearance_changed(mut cx App) ! {
	window.state.appearance = window.native_snapshot(mut cx)!.appearance
	window.notify_observers('appearance', CallbackInput{}, mut cx)!
}

pub fn (mut window Window) button_layout_changed(mut cx App) ! {
	window.notify_observers('button_layout', CallbackInput{}, mut cx)!
}

pub fn (window &Window) appearance() WindowAppearance { return window.state.appearance }

pub fn (window &Window) viewport_size() Size { return window.state.viewport_size }

pub fn (mut window Window) visual_viewport_bounds(mut cx App) !Bounds {
	return window.native_snapshot(mut cx)!.visual_viewport_bounds
}

pub fn (mut window Window) fully_visible_bounds(mut cx App) !Bounds {
	snapshot := window.native_snapshot(mut cx)!
	insets := snapshot.insets.effective()
	viewport := window.viewport_size()
	left := f32_min(f32_max(insets.left, 0), viewport.width)
	top := f32_min(f32_max(insets.top, 0), viewport.height)
	right := f32_max(viewport.width - f32_max(insets.right, 0), left)
	bottom := f32_max(viewport.height - f32_max(insets.bottom, 0), top)
	safe_bounds := Bounds.from_corners(Point{ x: left, y: top }, Point{ x: right, y: bottom })
	mut visible := safe_bounds.intersect(snapshot.visual_viewport_bounds)
	visible.size.width = f32_max(visible.size.width, 0)
	visible.size.height = f32_max(visible.size.height, 0)
	return visible
}

pub fn (window &Window) request_virtual_keyboard(mut cx App) {
	window.platform_effect('platform_window.show_soft_keyboard', '', mut cx)
}

pub fn (window &Window) dismiss_virtual_keyboard(mut cx App) {
	window.platform_effect('platform_window.hide_soft_keyboard', '', mut cx)
}

pub fn (window &Window) is_window_active() bool { return window.state.active }

pub fn (window &Window) is_window_hovered() bool {
	return if window.state.platform in [.windows, .linux, .freebsd] {
		window.state.hovered
	} else {
		window.is_window_active()
	}
}

pub fn (window &Window) zoom_window(mut cx App) {
	window.platform_effect('platform_window.zoom', '', mut cx)
}

pub fn (window &Window) show_window_menu(position Point, mut cx App) {
	window.platform_effect('platform_window.show_window_menu', json2.encode(position), mut cx)
}

pub fn (window &Window) start_window_move(mut cx App) {
	window.platform_effect('platform_window.start_window_move', '', mut cx)
}

pub fn (mut window Window) set_client_inset(inset f32, mut cx App) {
	window.state.client_inset = inset
	window.platform_effect('platform_window.set_client_inset', json2.encode(inset), mut cx)
}

pub fn (mut window Window) set_client_corner_radii(radii Corners, mut cx App) {
	window.platform_effect('platform_window.set_client_corner_radii', json2.encode(radii), mut cx)
}

pub fn (window &Window) client_inset() ?f32 { return window.state.client_inset }

pub fn (mut window Window) window_decorations(mut cx App) !Decorations {
	return window.native_snapshot(mut cx)!.decorations
}

pub fn (window &Window) is_resizable() bool { return window.state.is_resizable }

pub fn (window &Window) is_minimizable() bool { return window.state.is_minimizable }

pub fn (mut window Window) window_controls(mut cx App) !WindowControls {
	return window.native_snapshot(mut cx)!.controls
}

pub fn (mut window Window) set_window_title(title string, mut cx App) {
	window.platform_effect('platform_window.set_title', title.clone(), mut cx)
	window.input.a11y.window_title = title.clone()
	cx.emit(HostEffect{ kind: 'a11y.set_window_title', window_id: window.window_id_value(), text: title })
}

pub fn (window &Window) set_traffic_light_position(position Point, mut cx App) {
	if window.state.platform == .macos {
		window.platform_effect('platform_window.set_traffic_light_position', json2.encode(position), mut cx)
	}
}

pub fn (window &Window) set_native_titlebar_visibility(visible bool, mut cx App) {
	if window.state.platform == .macos {
		window.platform_effect('platform_window.set_native_titlebar_visibility', json2.encode(visible), mut cx)
	}
}

pub fn (mut window Window) set_app_id(app_id string, mut cx App) {
	window.platform_effect('platform_window.set_app_id', app_id, mut cx)
}

pub fn (window &Window) set_background_appearance(appearance WindowBackgroundAppearance, mut cx App) {
	window.platform_effect('platform_window.set_background_appearance', json2.encode(appearance), mut cx)
}

pub fn (mut window Window) set_window_edited(edited bool, mut cx App) {
	window.platform_effect('platform_window.set_edited', json2.encode(edited), mut cx)
}

pub struct NativeDocumentPath implements IClone {
pub mut:
	path ?string
}

pub fn (window &Window) set_document_path(path ?string, mut cx App) {
	window.platform_effect('platform_window.set_document_path', json2.encode(NativeDocumentPath{ path: path }), mut cx)
}

pub struct NativeOptionalDisplay implements IClone {
pub mut:
	value ?DisplaySnapshot
}

pub fn (window &Window) display(mut cx App) !NativeOptionalDisplay {
	displays := cx.native_value[NativeDisplays](HostRequest{ kind: 'platform.displays' })!
	for display in displays.displays {
		if ?u64(display.id) == window.state.display_id {
			return NativeOptionalDisplay{ value: display.clone() }
		}
	}
	return NativeOptionalDisplay{}
}

pub fn (window &Window) show_character_palette(mut cx App) {
	window.platform_effect('platform_window.show_character_palette', '', mut cx)
}

pub fn (window &Window) scale_factor() f32 { return window.state.scale_factor }

pub fn (window &Window) rem_size() f32 {
	if window.render.rem_size_override_stack.len > 0 {
		return window.render.rem_size_override_stack.last()
	}
	return window.state.rem_size
}

pub fn (mut window Window) set_rem_size(rem_size f32) { window.state.rem_size = rem_size }

fn debug_json[T](value T) !json2.Any { return json2.decode[json2.Any](json2.encode(value))! }

// Cached and native values remain adjacent, so stale cached state is visible.
pub fn (mut window Window) debug_state(mut cx App) !string {
	platform := window.native_snapshot(mut cx)!
	mut result := map[string]json2.Any{}
	result['id'] = debug_json(window.window_id_value())!
	result['title'] = debug_json(platform.title.clone())!
	result['bounds'] = debug_json(platform.bounds)!
	result['window_bounds'] = debug_json(platform.window_bounds.str())!
	result['content_size'] = debug_json(platform.content_size)!
	result['viewport_size'] = debug_json(window.state.viewport_size)!
	result['scale_factor'] = debug_json({
		'cached':   window.state.scale_factor
		'platform': platform.scale_factor
	})!
	mut display_ids := map[string]json2.Any{}
	display_ids['cached'] = if id := window.state.display_id {
		json2.Any(id)
	} else {
		json2.Any(json2.Null{})
	}
	display_ids['platform'] = if id := platform.display_id {
		json2.Any(id)
	} else {
		json2.Any(json2.Null{})
	}
	result['display_id'] = json2.Any(display_ids)
	result['active'] = debug_json({
		'cached':   window.state.active
		'platform': platform.active
	})!
	result['hovered'] = debug_json({
		'cached':   window.state.hovered
		'platform': platform.hovered
	})!
	result['visibility'] = debug_json({
		'cached':   window.state.visibility.str()
		'platform': platform.visibility.str()
	})!
	result['appearance'] = debug_json({
		'cached':   window.state.appearance.str()
		'platform': platform.appearance.str()
	})!
	result['is_fullscreen'] = debug_json(platform.fullscreen)!
	result['is_maximized'] = debug_json(platform.maximized)!
	result['mouse_position'] = debug_json({
		'cached':   window.input.mouse_position
		'platform': platform.mouse_position
	})!
	result['modifiers'] = debug_json({
		'cached':   window.input.modifiers
		'platform': platform.modifiers
	})!
	result['cursor_style'] = if style := window.rendered_frame.cursor_style(window) {
		json2.Any(style)
	} else {
		json2.Any(json2.Null{})
	}
	result['frame'] = debug_json(WindowDebugFrame{ dirty: window.invalidator.is_dirty(&cx), needs_present: window.state.needs_present, refreshing: window.render.refreshing, next_frame_callbacks: window.state.next_frame_callbacks.len })!
	result['gpu'] = if platform.gpu.payload != '' {
		json2.decode[json2.Any](platform.gpu.payload)!
	} else {
		json2.Any(json2.Null{})
	}
	result['platform'] = if platform.debug_payload != '' {
		json2.decode[json2.Any](platform.debug_payload)!
	} else {
		json2.Any(json2.Null{})
	}
	return json2.encode(result)
}

pub struct NativeOptionalString implements IClone {
pub mut:
	value ?string
}

pub struct WindowDebugFrame {
pub mut:
	dirty                bool
	needs_present        bool
	refreshing           bool
	next_frame_callbacks int
}
