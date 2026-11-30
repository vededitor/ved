// SPDX-License-Identifier: Apache-2.0
module macoswindow

pub fn convert_mouse_position(position Point, window_height f64) Point {
	return Point{ x: f64(f32(position.x)), y: f64(f32(window_height) - f32(position.y)) }
}

pub fn is_macos_version_at_least(runtime &Runtime, version Version) !bool {
	result := host_call(runtime, NativeCall{
		domain:   .platform
		name:     'isOperatingSystemAtLeastVersion'
		integers: [
			i64(version.major),
			version.minor,
			version.patch,
		]
	})!
	return result.boolean
}

pub fn display_id_for_screen(runtime &Runtime, screen &NativeHandle) ![]u32 {
	if screen.id == 0 { return []u32{} }
	return display_id_for_descriptions(native_objects(runtime, screen.id, 'deviceDescription')!, runtime)
}

fn display_id_for_descriptions(descriptions []NativeHandle, runtime &Runtime) ![]u32 {
	defer { drop_owned(descriptions) }
	if descriptions.len == 0 { return []u32{} }
	numbers := host_call(runtime, NativeCall{ target: descriptions[0].id, name: 'objectForKey:', strings: ['NSScreenNumber'] })!
	if numbers.objects.len == 0 { return []u32{} }
	value := native_integer(runtime, numbers.objects[0].id, 'unsignedIntegerValue')!
	return [u32(value)]
}

pub fn get_scale_factor(runtime &Runtime, native_window &NativeHandle) !f32 {
	return scale_factor_for_screens(native_objects(runtime, native_window.id, 'screen')!, runtime)
}

fn scale_factor_for_screens(screens []NativeHandle, runtime &Runtime) !f32 {
	defer { drop_owned(screens) }
	if screens.len == 0 { return f32(2) }
	factor := f32(native_number(runtime, screens[0].id, 'backingScaleFactor')!)
	return if factor == 0 { f32(2) } else { factor }
}

fn state_window_id(state &WindowState) u64 { return state.native_window_id }

fn state_bounds(state &WindowState, runtime &Runtime) !Rect {
	frame := native_rect(runtime, state_window_id(state), 'frame')!
	return bounds_for_screens(native_objects(runtime, state_window_id(state), 'screen')!, runtime, frame)
}

fn bounds_for_screens(screens []NativeHandle, runtime &Runtime, frame Rect) !Rect {
	defer { drop_owned(screens) }
	if screens.len == 0 {
		fallback := host_call(runtime, NativeCall{ domain: .platform, name: 'gpui.DEFAULT_WINDOW_SIZE' })!
		return Rect{ size: fallback.size }
	}
	screen_frame := native_rect(runtime, screens[0].id, 'frame')!
	mut adjusted := frame
	adjusted.origin.y = screen_frame.size.height - frame.origin.y - frame.size.height
	return Rect{ origin: Point{ x: f64(f32(adjusted.origin.x - screen_frame.origin.x)), y: f64(f32(adjusted.origin.y + screen_frame.origin.y)) }, size: rect_to_size(adjusted) }
}

pub fn rect_to_size(rect Rect) Size {
	return Size{ width: f64(f32(rect.size.width)), height: f64(f32(rect.size.height)) }
}

fn state_content_size(state &WindowState, runtime &Runtime) !Size {
	return content_size_for_views(native_objects(runtime, state_window_id(state), 'contentView')!, runtime)
}

fn content_size_for_views(views []NativeHandle, runtime &Runtime) !Size {
	defer { drop_owned(views) }
	if views.len == 0 { return Size{} }
	frame := native_rect(runtime, views[0].id, 'frame')!
	return rect_to_size(frame)
}

fn state_scale_factor(state &WindowState, runtime &Runtime) !f32 {
	if state.native_window.len == 0 { return error('native window has been released') }
	return get_scale_factor(runtime, &state.native_window[0])
}

fn state_is_fullscreen(state &WindowState, runtime &Runtime) !bool {
	style := native_style(runtime, state_window_id(state))!
	return style.has(.full_screen)
}

fn state_is_maximized(state &WindowState, runtime &Runtime) !bool {
	current := state_bounds(state, runtime)!
	return maximized_for_screens(native_objects(runtime, state_window_id(state), 'screen')!, runtime, current)
}

fn maximized_for_screens(screens []NativeHandle, runtime &Runtime, current Rect) !bool {
	defer { drop_owned(screens) }
	mut frame := Rect{}
	if screens.len > 0 { frame = native_rect(runtime, screens[0].id, 'visibleFrame')! }
	return current.size == rect_to_size(frame)
}

fn state_window_bounds(state &WindowState, runtime &Runtime) !WindowBounds {
	if state_is_fullscreen(state, runtime)! {
		return WindowBounds{ fullscreen: true, bounds: state.fullscreen_restore_bounds }
	}
	if saved := state.simple_fullscreen_state { return WindowBounds{ bounds: saved.bounds } }
	return WindowBounds{ bounds: state_bounds(state, runtime)! }
}

pub fn bounds(window &WindowRef) !Rect {
	core := window.core.get()
	rlock core.state {
		return state_bounds(&core.state, &core.runtime)
	}
}

pub fn content_size(window &WindowRef) !Size {
	core := window.core.get()
	rlock core.state {
		return state_content_size(&core.state, &core.runtime)
	}
}

pub fn scale_factor(window &WindowRef) !f32 {
	core := window.core.get()
	rlock core.state {
		return state_scale_factor(&core.state, &core.runtime)
	}
}

pub fn is_maximized(window &WindowRef) !bool {
	core := window.core.get()
	rlock core.state {
		return state_is_maximized(&core.state, &core.runtime)
	}
}

pub fn is_fullscreen(window &WindowRef) !bool {
	core := window.core.get()
	rlock core.state {
		return state_is_fullscreen(&core.state, &core.runtime)
	}
}

pub fn is_simple_fullscreen(window &WindowRef) bool {
	core := window.core.get()
	rlock core.state {
		return core.state.simple_fullscreen_state != none
	}
}

pub fn window_bounds(window &WindowRef) !WindowBounds {
	core := window.core.get()
	rlock core.state {
		return state_window_bounds(&core.state, &core.runtime)
	}
}

pub fn native_window(window &WindowRef) []NativeHandle { return native_window_owners(window) }

fn traffic_light_buttons(state &WindowState, runtime &Runtime) ![]TrafficLightButtons {
	mut close := host_call(runtime, NativeCall{ target: state_window_id(state), name: 'standardWindowButton:', strings: ['CloseButton'] })!
	mut minimize := host_call(runtime, NativeCall{ target: state_window_id(state), name: 'standardWindowButton:', strings: ['MiniaturizeButton'] })!
	mut zoom := host_call(runtime, NativeCall{ target: state_window_id(state), name: 'standardWindowButton:', strings: ['ZoomButton'] })!
	if close.objects.len == 0 || minimize.objects.len == 0 || zoom.objects.len == 0 {
		return []TrafficLightButtons{}
	}
	return [TrafficLightButtons{ close: close.objects.pop(), minimize: minimize.objects.pop(), zoom: zoom.objects.pop() }]
}

fn titlebar_container(runtime &Runtime, close_button &NativeHandle) ![]NativeHandle {
	return titlebar_for_button_containers(native_objects(runtime, close_button.id, 'superview')!, runtime)
}

fn titlebar_for_button_containers(button_containers []NativeHandle, runtime &Runtime) ![]NativeHandle {
	defer { drop_owned(button_containers) }
	if button_containers.len == 0 { return []NativeHandle{} }
	return native_objects(runtime, button_containers[0].id, 'superview')
}

fn capture_traffic_light_frames(state &WindowState, runtime &Runtime) ![]TrafficLightFrames {
	return capture_traffic_light_buttons(traffic_light_buttons(state, runtime)!, runtime)
}

fn capture_traffic_light_buttons(buttons []TrafficLightButtons, runtime &Runtime) ![]TrafficLightFrames {
	defer { drop_owned(buttons) }
	if buttons.len == 0 { return []TrafficLightFrames{} }
	return capture_traffic_light_containers(titlebar_container(runtime, &buttons[0].close)!, runtime, &buttons[0])
}

fn capture_traffic_light_containers(containers []NativeHandle, runtime &Runtime, buttons &TrafficLightButtons) ![]TrafficLightFrames {
	defer { drop_owned(containers) }
	if containers.len == 0 { return []TrafficLightFrames{} }
	return [TrafficLightFrames{ titlebar: native_rect(runtime, containers[0].id, 'frame')!, close: native_rect(runtime, buttons.close.id, 'frame')!, minimize: native_rect(runtime, buttons.minimize.id, 'frame')!, zoom: native_rect(runtime, buttons.zoom.id, 'frame')! }]
}

fn update_tracking(runtime &Runtime, buttons &TrafficLightButtons, container &NativeHandle) ! {
	for id in [container.id, buttons.close.id, buttons.minimize.id, buttons.zoom.id] {
		host_call(runtime, NativeCall{ target: id, name: 'updateTrackingAreas' })!
	}
}

fn update_native_titlebar_visibility(state &WindowState, runtime &Runtime) ! {
	close := host_call(runtime, NativeCall{ target: state_window_id(state), name: 'standardWindowButton:', strings: ['CloseButton'] })!
	if close.objects.len == 0 { return }
	update_native_titlebar_containers(titlebar_container(runtime, &close.objects[0])!, runtime, state.native_titlebar_visible)!
}

fn update_native_titlebar_containers(containers []NativeHandle, runtime &Runtime, visible bool) ! {
	defer { drop_owned(containers) }
	if containers.len > 0 {
		host_call(runtime, NativeCall{ target: containers[0].id, name: 'setHidden:', booleans: [!visible] })!
	}
}

fn restore_traffic_light(mut state WindowState, runtime &Runtime) ! {
	frames := state.traffic_light_frames or { return }
	state.traffic_light_frames = none
	restore_traffic_light_buttons(traffic_light_buttons(&state, runtime)!, runtime, frames)!
}

fn restore_traffic_light_buttons(buttons []TrafficLightButtons, runtime &Runtime, frames TrafficLightFrames) ! {
	defer { drop_owned(buttons) }
	if buttons.len == 0 { return }
	restore_traffic_light_containers(titlebar_container(runtime, &buttons[0].close)!, runtime, &buttons[0], frames)!
}

fn restore_traffic_light_containers(containers []NativeHandle, runtime &Runtime, buttons &TrafficLightButtons, frames TrafficLightFrames) ! {
	defer { drop_owned(containers) }
	if containers.len == 0 { return }
	host_call(runtime, NativeCall{ target: buttons.close.id, name: 'setFrame:', rect: frames.close })!
	host_call(runtime, NativeCall{ target: buttons.minimize.id, name: 'setFrame:', rect: frames.minimize })!
	host_call(runtime, NativeCall{ target: buttons.zoom.id, name: 'setFrame:', rect: frames.zoom })!
	host_call(runtime, NativeCall{ target: containers[0].id, name: 'setFrame:', rect: frames.titlebar })!
	update_tracking(runtime, buttons, &containers[0])!
}

fn move_traffic_light(mut state WindowState, runtime &Runtime) ! {
	if !state.native_titlebar_visible { update_native_titlebar_visibility(&state, runtime)! }
	position := state.traffic_light_position or { return }
	if state_is_fullscreen(&state, runtime)! && !state.is_exiting_fullscreen {
		restore_traffic_light(mut state, runtime)!
		return
	}
	if state.traffic_light_frames == none {
		captured := capture_traffic_light_frames(&state, runtime)!
		if captured.len > 0 { state.traffic_light_frames = captured[0] }
	}
	window_frame := native_rect(runtime, state_window_id(state), 'frame')!
	if state.traffic_light_frames == none { return }
	move_traffic_light_buttons(traffic_light_buttons(&state, runtime)!, runtime, position, window_frame)!
}

fn move_traffic_light_buttons(buttons []TrafficLightButtons, runtime &Runtime, position Point, window_frame Rect) ! {
	defer { drop_owned(buttons) }
	if buttons.len == 0 { return }
	move_traffic_light_containers(titlebar_container(runtime, &buttons[0].close)!, runtime, &buttons[0], position, window_frame)!
}

fn move_traffic_light_containers(containers []NativeHandle, runtime &Runtime, buttons &TrafficLightButtons, position Point, window_frame Rect) ! {
	defer { drop_owned(containers) }
	if containers.len == 0 { return }
	close := native_rect(runtime, buttons.close.id, 'frame')!
	minimize := native_rect(runtime, buttons.minimize.id, 'frame')!
	width := f32(close.size.width)
	height := f32(close.size.height)
	padding := f32(minimize.origin.x - close.origin.x - close.size.width)
	container_height := height + f32(position.y) + f32(position.y)
	mut titlebar := native_rect(runtime, containers[0].id, 'frame')!
	titlebar.size.height = f64(container_height)
	titlebar.origin.y = f64(f32(window_frame.size.height) - container_height)
	minimize_x := f32(position.x) + width + padding
	zoom_x := minimize_x + width + padding
	host_call(runtime, NativeCall{ target: containers[0].id, name: 'setFrame:', rect: titlebar })!
	host_call(runtime, NativeCall{ target: buttons.close.id, name: 'setFrameOrigin:', point: position })!
	host_call(runtime, NativeCall{ target: buttons.minimize.id, name: 'setFrameOrigin:', point: Point{ x: f64(minimize_x), y: position.y } })!
	host_call(runtime, NativeCall{ target: buttons.zoom.id, name: 'setFrameOrigin:', point: Point{ x: f64(zoom_x), y: position.y } })!
	update_tracking(runtime, buttons, &containers[0])!
}

fn apply_fullscreen_titlebar_opacity(state &WindowState, runtime &Runtime) ! {
	if is_macos_version_at_least(runtime, Version{ major: 15, minor: 3 })! {
		host_call(runtime, NativeCall{ target: state_window_id(state), name: 'setTitlebarAppearsTransparent:', booleans: [false] })!
	}
}

fn restore_windowed_titlebar_transparency(state &WindowState, runtime &Runtime) ! {
	if is_macos_version_at_least(runtime, Version{ major: 15, minor: 3 })! && state.transparent_titlebar {
		host_call(runtime, NativeCall{ target: state_window_id(state), name: 'setTitlebarAppearsTransparent:', booleans: [true] })!
	}
}

pub fn push_simple_fullscreen_presentation_options(runtime &Runtime) ! {
	core := runtime.core.get()
	lock core.app {
		if core.app.fullscreen_window_count > 0 {
			core.app.fullscreen_window_count++
		} else {
			saved := native_integer(runtime, 0, 'NSApplication.presentationOptions')!
			host_call(runtime, NativeCall{ name: 'NSApplication.setPresentationOptions:', integers: [i64(1 | (1 << 2))] })!
			core.app.fullscreen_window_count = 1
			core.app.saved_presentation_options = u64(saved)
		}
	}
}

pub fn pop_simple_fullscreen_presentation_options(runtime &Runtime) ! {
	core := runtime.core.get()
	lock core.app {
		if core.app.fullscreen_window_count == 0 { return }
		core.app.fullscreen_window_count--
		if core.app.fullscreen_window_count == 0 {
			host_call(runtime, NativeCall{ name: 'NSApplication.setPresentationOptions:', integers: [i64(core.app.saved_presentation_options)] })!
			core.app.saved_presentation_options = 0
		}
	}
}

fn state_toggle_simple_fullscreen(mut state WindowState, runtime &Runtime) ![]SimpleFullscreenPlan {
	if state_is_fullscreen(&state, runtime)! { return []SimpleFullscreenPlan{} }
	if saved := state.simple_fullscreen_state {
		state.simple_fullscreen_state = none
		return [SimpleFullscreenPlan{ saved: saved }]
	}
	return enter_simple_fullscreen_screens(native_objects(runtime, state_window_id(state), 'screen')!, mut state, runtime)
}

fn enter_simple_fullscreen_screens(screens []NativeHandle, mut state WindowState, runtime &Runtime) ![]SimpleFullscreenPlan {
	defer { drop_owned(screens) }
	if screens.len == 0 { return []SimpleFullscreenPlan{} }
	screen_frame := native_rect(runtime, screens[0].id, 'frame')!
	current_bounds := state_bounds(&state, runtime)!
	frame := native_rect(runtime, state_window_id(state), 'frame')!
	style := native_style(runtime, state_window_id(state))!
	state.simple_fullscreen_state = SimpleFullscreenState{ frame: frame, bounds: current_bounds, style: style }
	return [SimpleFullscreenPlan{ entering: true, screen_frame: screen_frame }]
}

pub fn apply_simple_fullscreen_plan(window &WindowRef, plan SimpleFullscreenPlan) ! {
	core := window.core.get()
	if plan.entering {
		push_simple_fullscreen_presentation_options(&core.runtime)!
		invoke(window, NativeCall{ target: window_id(window), name: 'setStyleMask:' })!
		invoke(window, NativeCall{ target: window_id(window), name: 'setFrame:display:', rect: plan.screen_frame, booleans: [true] })!
	} else {
		pop_simple_fullscreen_presentation_options(&core.runtime)!
		invoke(window, NativeCall{ target: window_id(window), name: 'setStyleMask:', style: plan.saved.style })!
		invoke(window, NativeCall{ target: window_id(window), name: 'setFrame:display:', rect: plan.saved.frame, booleans: [true] })!
	}
	send_native(window, 'makeKeyAndOrderFront:')!
	invoke(window, NativeCall{ target: window_id(window), name: 'makeFirstResponder:', objects: native_view_owners(window) })!
}
