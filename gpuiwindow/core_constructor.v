// SPDX-License-Identifier: Apache-2.0
// Modified V translation of Zed GPUI window.rs; see docs/window_upstream.json.
module gpuiwindow

import json2

pub fn default_bounds(active_window_bounds ?WindowBounds, display ?DisplaySnapshot) WindowBounds {
	fallback := Bounds{ size: default_window_size }
	mut display_bounds := fallback
	mut default_placement := fallback
	if actual := display {
		display_bounds = actual.visible_bounds
		default_placement = actual.default_bounds
	}
	base := if active := active_window_bounds {
		active
	} else {
		WindowBounds{ bounds: default_placement }
	}
	proposed := Point{ x: base.bounds.origin.x + 25, y: base.bounds.origin.y + 25 }
	fits_x := proposed.x + base.bounds.size.width <= display_bounds.right()
	fits_y := proposed.y + base.bounds.size.height <= display_bounds.bottom()
	origin := if fits_x && fits_y {
		proposed
	} else if !fits_x && fits_y {
		Point{ x: display_bounds.origin.x, y: base.bounds.origin.y }
	} else if fits_x && !fits_y {
		Point{ x: base.bounds.origin.x, y: display_bounds.origin.y }
	} else {
		display_bounds.origin
	}
	return WindowBounds{ kind: base.kind, bounds: Bounds{ origin: origin, size: base.bounds.size } }
}

pub struct NativeOpenWindow implements IClone {
pub mut:
	handle AnyWindowHandle
	params WindowParams
}

// Symbolic AccessKit constants are resolved by the native adapter. No numeric
// ROOT_NODE_ID or TreeId is invented for an unported external module.
pub struct InitialAccessibilityTree implements IClone {
pub mut:
	root_key  string = 'ROOT_NODE_ID'
	role      string = 'Window'
	label     ?string
	tree_key  string = 'TreeId::ROOT'
	focus_key string = 'ROOT_NODE_ID'
}

pub fn Window.new(handle AnyWindowHandle, options WindowOptions, mut cx App) !Window {
	$if !ownership ? {
		$compile_error('Build this translation with V -ownership')
	}
	initialize_models(mut cx)
	initial_title := if bar := options.titlebar { bar.title } else { ?string(none) }
	active_placement := cx.core.active_window_placement
	mut target_display_id := options.display_id
	if target_display_id == none && options.window_bounds == none {
		if active := active_placement { target_display_id = active.display_id }
	}
	mut chosen_display_id := ?u64(none)
	if id := target_display_id {
		if id in cx.core.displays { chosen_display_id = id }
	}
	if chosen_display_id == none {
		if id := cx.core.primary_display_id {
			if id in cx.core.displays { chosen_display_id = id }
		}
	}
	display_id := if id := chosen_display_id { ?u64(id) } else { target_display_id }
	display := if id := chosen_display_id {
		(&cx.core).display_snapshot(id)
	} else {
		?DisplaySnapshot(none)
	}
	mut active_bounds := ?WindowBounds(none)
	if active := active_placement {
		if active.display_id == display_id { active_bounds = active.bounds }
	}
	window_bounds := options.window_bounds or { default_bounds(active_bounds, display) }
	params := WindowParams{
		bounds:                 window_bounds.bounds
		titlebar:               options.titlebar
		kind:                   options.kind.clone()
		is_movable:             options.is_movable
		app_owns_titlebar_drag: options.app_owns_titlebar_drag
		is_resizable:           options.is_resizable
		is_minimizable:         options.is_minimizable
		focus:                  options.focus
		show:                   options.show
		display_id:             display_id
		window_min_size:        options.window_min_size
		app_id:                 options.app_id
		icon:                   options.icon
		tabbing_identifier:     if cx.core.platform == .macos {
			options.tabbing_identifier
		} else {
			none
		}
		use_display_p3:         cx.core.platform == .macos && options.use_display_p3
	}
	snapshot := cx.native_value[PlatformWindowSnapshot](HostRequest{ kind: 'platform.open_window', window_id: handle.id, payload: json2.encode(NativeOpenWindow{ handle: handle.clone(), params: params }) })!
	if !snapshot.available { return error('native window opening returned no platform window') }
	mut constructor_complete := false
	mut constructed_text_system := u64(0)
	mut constructed_invalidator := u64(0)
	defer {
		if !constructor_complete {
			if constructed_invalidator != 0 {
				cx.models.invalidators.delete(constructed_invalidator)
			}
			if constructed_text_system != 0 {
				cx.emit(HostEffect{ kind: 'window_text_system.release', entity_id: constructed_text_system })
			}
			if profiler := (&cx.core).window_profiler_ids[handle.id] {
				cx.emit(HostEffect{ kind: 'window_profiler.release', window_id: handle.id, entity_id: profiler })
				cx.core.window_profiler_ids.delete(handle.id)
			}
			cx.emit(HostEffect{ kind: 'platform_window.release', window_id: handle.id, entity_id: snapshot.id })
			cx.emit(HostEffect{ kind: 'window_native_state.release', window_id: handle.id })
			cx.flush_native_effects() or { cx.log_error('dropping incomplete native window: ' + err.msg()) }
		}
	}
	cx.emit(HostEffect{ kind: 'system_tabs.init_visible', window_id: handle.id, flag: snapshot.tab_bar_visible })
	if tabs := snapshot.tabbed_windows {
		cx.emit(HostEffect{ kind: 'system_tabs.add_tab', window_id: handle.id, payload: json2.encode(tabs.clone()) })
	}
	text_system := cx.native_value[NativeId](HostRequest{ kind: 'window_text_system.new', window_id: handle.id, entity_id: cx.core.text_system_id })!
	constructed_text_system = text_system.value
	invalidator := WindowInvalidator.new(handle.id, mut cx)
	constructed_invalidator = invalidator.id
	mut window := Window{
		state:       WindowState{
			handle:             handle.clone()
			platform:           cx.core.platform
			platform_window_id: snapshot.id
			display_id:         snapshot.display_id
			is_resizable:       options.is_resizable
			is_minimizable:     options.is_minimizable
			last_window_bounds: window_bounds
			sprite_atlas_id:    snapshot.sprite_atlas_id
			text_system_id:     text_system.value

			viewport_size:            snapshot.content_size
			active:                   snapshot.active
			visibility:               snapshot.visibility
			hovered:                  snapshot.hovered
			appearance:               snapshot.appearance
			scale_factor:             snapshot.scale_factor
			input_rate_tracker:       InputRateTracker.new(cx.now_ns)
			inactive_frame_interval:  options.inactive_frame_interval
			low_power_frame_interval: options.low_power_frame_interval
			thermal_frame_interval:   options.thermal_frame_interval
			initial_window_title:     initial_title
		}
		invalidator: invalidator
		input:       InputState{
			default_prevented: true
			mouse_position:    snapshot.mouse_position
			modifiers:         snapshot.modifiers
			capslock:          snapshot.capslock
			a11y:              A11yState{ enabled: !cx.core.accessibility_force_disabled, window_title: initial_title }
		}
	}
	if cx.core.profiler_enabled {
		cx.emit(HostEffect{ kind: 'profiler.record_window_visibility', window_id: handle.id, payload: json2.encode(snapshot.visibility) })
	}
	window.request_decorations(options.window_decorations or { WindowDecorations.server }, mut cx)
	window.set_background_appearance(options.window_background, mut cx)
	match window_bounds.kind {
		.fullscreen { window.platform_effect('platform_window.toggle_fullscreen', '', mut cx) }
		.maximized { window.zoom_window(mut cx) }
		.windowed {}
	}
	if cx.core.platform != .web && !cx.core.accessibility_force_disabled {
		tree := InitialAccessibilityTree{ label: initial_title }
		cx.emit(HostEffect{
			kind:       'platform_window.a11y_init'
			window_id:  handle.id
			entity_id:  snapshot.id
			payload:    json2.encode(tree)
			properties: {
				'activation':   'a11y_activate'
				'deactivation': 'a11y_deactivate'
				'action':       'a11y_action'
			}
		})
		for channel in ['activation', 'deactivation', 'action'] {
			cx.emit(HostEffect{ kind: 'foreground.a11y_channel_loop', window_id: handle.id, text: channel })
		}
	}
	// Each registration is delivered to platform_callback_event below. Native
	// close/appearance callbacks enqueue without taking an App borrow; the host
	// drains their ingress queue after its current update unwinds.
	for event in ['close', 'request_frame', 'visual_viewport_changed', 'insets_changed', 'resize',
		'moved', 'display_changed', 'appearance_changed', 'button_layout_changed',
		'active_status_change', 'visibility_change', 'hover_status_change', 'input',
		'hit_test_window_control', 'hit_test_native_view', 'key_down_before_native_view',
		'native_view_focused', 'move_tab_to_new_window', 'merge_all_windows', 'select_next_tab',
		'select_previous_tab', 'toggle_tab_bar'] {
		cx.emit(HostEffect{ kind: 'platform_window.register_callback', window_id: handle.id, entity_id: snapshot.id, text: event.clone() })
		if event == 'request_frame' { invalidator.set_platform_waker(snapshot.frame_waker, mut cx) }
	}
	if app_id := options.app_id { window.set_app_id(app_id.clone(), mut cx) }
	cx.flush_native_effects()!
	cx.native_call(HostRequest{ kind: 'platform_window.map_window', window_id: handle.id, entity_id: snapshot.id })!
	cx.native_call(HostRequest{ kind: 'taffy.new', window_id: handle.id })!
	first_tree := cx.native_value[DispatchTree](HostRequest{
		kind:      'dispatch_tree.new'
		window_id: handle.id
		ids:       [
			cx.core.keymap_id,
			cx.core.actions_id,
		]
	})!
	second_tree := cx.native_value[DispatchTree](HostRequest{
		kind:      'dispatch_tree.new'
		window_id: handle.id
		ids:       [
			cx.core.keymap_id,
			cx.core.actions_id,
		]
	})!
	window.rendered_frame = Frame.new(first_tree)
	window.next_frame = Frame.new(second_tree)
	if cx.core.profiler_enabled {
		profiler := cx.native_value[NativeId](HostRequest{ kind: 'window_profiler.new', window_id: handle.id })!
		cx.core.window_profiler_ids[handle.id] = profiler.value
	}
	// The adapter obtains platform gesture tuning or the sibling module's
	// actual default, then constructs its recognizer; no guessed tuning is used.
	window.input.touch_gestures = cx.native_value[GestureState](HostRequest{ kind: 'touch_gesture_recognizer.new_with_platform_tuning', window_id: handle.id })!
	cx.core.windows_alive[handle.id] = true
	constructor_complete = true
	return window
}
