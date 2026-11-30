// SPDX-License-Identifier: Apache-2.0
module macoswindow

import sync.arc

pub fn resize(window &WindowRef, size Size) ! {
	schedule(window, .resize, size, []i64{}, []bool{})!
}

pub fn merge_all_windows(window &WindowRef) ! {
	schedule(window, .merge_windows, Size{}, []i64{}, []bool{})!
}

pub fn move_tab_to_new_window(window &WindowRef) ! {
	schedule(window, .move_tab, Size{}, []i64{}, []bool{})!
}

pub fn toggle_window_tab_overview(window &WindowRef) ! {
	send_native(window, 'toggleTabOverview:')!
}

pub fn set_tabbing_identifier(window &WindowRef, identifier []string) ! {
	assert identifier.len <= 1
	invoke(window, NativeCall{ name: 'NSWindow.setAllowsAutomaticWindowTabbing:', booleans: [identifier.len > 0] })!
	invoke(window, NativeCall{ target: window_id(window), name: 'setTabbingIdentifier:', strings: identifier })!
}

pub fn set_native_titlebar_visibility(window &WindowRef, visible bool) ! {
	core := window.core.get()
	lock core.state {
		core.state.native_titlebar_visible = visible
		update_native_titlebar_visibility(&core.state, &core.runtime)!
	}
}

pub fn set_traffic_light_position(window &WindowRef, position Point) ! {
	core := window.core.get()
	lock core.state {
		core.state.traffic_light_position = position
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn appearance(window &WindowRef) !WindowAppearance {
	reply := invoke(window, NativeCall{ domain: .platform, target: window_id(window), name: 'window_appearance_from_native_effectiveAppearance' })!
	return reply.appearance
}

pub fn display(window &WindowRef) ![]u32 {
	core := window.core.get()
	return display_with_screens(native_objects(&core.runtime, window_id(window), 'screen')!, &core.runtime)
}

fn display_with_screens(screens []NativeHandle, runtime &Runtime) ![]u32 {
	defer { drop_owned(screens) }
	if screens.len == 0 { return []u32{} }
	return display_id_for_screen(runtime, &screens[0])
}

pub fn mouse_position(window &WindowRef) !Point {
	reply := invoke(window, NativeCall{ target: window_id(window), name: 'mouseLocationOutsideOfEventStream' })!
	size := content_size(window)!
	return convert_mouse_position(reply.point, size.height)
}

pub fn current_modifiers(runtime &Runtime) !Modifiers {
	reply := host_call(runtime, NativeCall{ name: 'NSEvent.modifierFlags' })!
	bits := u64(reply.integer)
	return Modifiers{ control: bits & (u64(1) << 18) != 0, alt: bits & (u64(1) << 19) != 0, shift: bits & (u64(1) << 17) != 0, platform: bits & (u64(1) << 20) != 0, function: bits & (u64(1) << 23) != 0 }
}

pub fn current_capslock(runtime &Runtime) !bool {
	reply := host_call(runtime, NativeCall{ name: 'NSEvent.modifierFlags' })!
	return u64(reply.integer) & (u64(1) << 16) != 0
}

pub fn modifiers(window &WindowRef) !Modifiers {
	return current_modifiers(&window.core.get().runtime)
}

pub fn capslock(window &WindowRef) !bool { return current_capslock(&window.core.get().runtime) }

pub fn set_input_handler(window &WindowRef, handler InputHandler) {
	core := window.core.get()
	lock core.state {
		core.state.input_handler = [handler]
	}
}

pub fn take_input_handler(window &WindowRef) []InputHandler {
	core := window.core.get()
	lock core.state {
		values := core.state.input_handler.clone()
		core.state.input_handler.clear()
		return values
	}
}

pub fn prompt(window &WindowRef, level PromptLevel, message &string, detail []string, answers &[]PromptButton) !PromptReceiver {
	assert detail.len <= 1
	mut focus_index := -1
	for index := answers.len - 1; index >= 0; index-- {
		if !answers[index].cancel {
			if index > 0 { focus_index = index }
			break
		}
	}
	core := window.core.get()
	alert := required_object(&core.runtime, NativeCall{ name: 'NSAlert.new' })!
	invoke(window, NativeCall{ target: alert.id, name: 'setAlertStyle:', strings: [level.str()] })!
	invoke(window, NativeCall{ target: alert.id, name: 'setMessageText:', strings: [message.clone()] })!
	if detail.len > 0 {
		invoke(window, NativeCall{ target: alert.id, name: 'setInformativeText:', strings: detail.clone() })!
	}
	mut focus_buttons := []NativeHandle{}
	for index, answer in answers {
		button := required_object(&core.runtime, NativeCall{ target: alert.id, name: 'addButtonWithTitle:', strings: [answer.label.clone()] })!
		invoke(window, NativeCall{ target: button.id, name: 'setTag:', integers: [i64(index)] })!
		if answer.cancel {
			invoke(window, NativeCall{ target: button.id, name: 'setKeyEquivalent:', strings: ['\x1b'] })!
		} else if index == focus_index {
			focus_buttons = [button.clone()]
		}
	}
	if focus_buttons.len > 0 {
		prompt_set_initial_responder_with_windows(native_objects(&core.runtime, alert.id, 'window')!, window, &focus_buttons)!
	}
	result := arc.new_atomic(i64(-2))
	receiver := PromptReceiver{ result: result.clone() }
	sender := PromptSender{ state: arc.new(PromptState{ result: result }) }
	task := Task{ kind: .prompt, runtime: clone_runtime(&core.runtime), state: [clone_window_state(window)], targets: [alert], closed: [core.closed.clone()], prompt_senders: [sender] }
	core.runtime.core.get().host.schedule(task)!
	return receiver
}

fn prompt_set_initial_responder_with_windows(alert_windows []NativeHandle, window &WindowRef, focus_buttons &[]NativeHandle) ! {
	defer { drop_owned(alert_windows) }
	if alert_windows.len > 0 {
		invoke(window, NativeCall{ target: alert_windows[0].id, name: 'setInitialFirstResponder:', objects: focus_buttons.clone() })!
	}
}

pub fn activate(window &WindowRef) ! { schedule(window, .activate, Size{}, []i64{}, []bool{})! }

pub fn request_attention(window &WindowRef) ! {
	if is_active(window)! { return }
	schedule(window, .attention, Size{}, []i64{}, []bool{})!
}

pub fn is_active(window &WindowRef) !bool {
	return native_boolean(&window.core.get().runtime, window_id(window), 'isKeyWindow')
}

pub fn visibility(window &WindowRef) !WindowVisibility {
	visible := native_boolean(&window.core.get().runtime, window_id(window), 'occlusionState.Visible')!
	return if visible { .visible } else { .hidden }
}

pub fn is_hovered(_window &WindowRef) bool { return false }

pub fn set_title(window &WindowRef, title &string) ! {
	invoke(window, NativeCall{ name: 'NSApplication.changeWindowsItem:title:filename:', target: window_id(window), strings: [title.clone()], booleans: [false] })!
	invoke(window, NativeCall{ target: window_id(window), name: 'setTitle:', strings: [title.clone()] })!
	core := window.core.get()
	lock core.state {
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn get_title(window &WindowRef) !string {
	return native_text(&window.core.get().runtime, window_id(window), 'title')
}

pub fn set_app_id(_window &WindowRef, _id &string) {}

pub fn set_background_appearance(window &WindowRef, appearance BackgroundAppearance) ! {
	core := window.core.get()
	lock core.state {
		core.state.background = appearance
	}
	opaque := appearance == .opaque
	renderer_call(window, 'update_transparency', [!opaque], Size{})!
	invoke(window, NativeCall{ target: window_id(window), name: 'setOpaque:', booleans: [opaque] })!
	invoke(window, NativeCall{
		target:  window_id(window)
		name:    'setBackgroundColor.sRGB:'
		numbers: [
			f64(0),
			0,
			0,
			if opaque { f64(1) } else { f64(0.0001) },
		]
	})!
	invoke(window, NativeCall{ domain: .native_views, name: 'clear_background' })!
	mut old_blur := []NativeHandle{}
	lock core.state {
		old_blur = core.state.blurred_view.clone()
	}
	if appearance != .blurred {
		if old_blur.len > 0 {
			invoke(window, NativeCall{ target: old_blur[0].id, name: 'removeFromSuperview' })!
			lock core.state {
				core.state.blurred_view.clear()
			}
		}
	} else if old_blur.len == 0 {
		set_blurred_background_with_views(native_objects(&core.runtime, window_id(window), 'contentView')!, window)!
	}
}

fn set_blurred_background_with_views(views []NativeHandle, window &WindowRef) ! {
	defer { drop_owned(views) }
	if views.len == 0 { return error('window has no content view') }
	core := window.core.get()
	frame := native_rect(&core.runtime, views[0].id, 'bounds')!
	blur := required_object(&core.runtime, NativeCall{ name: 'BlurredView.alloc_initWithFrame:', rect: frame })!
	invoke(window, NativeCall{
		target:  blur.id
		name:    'setAutoresizingMask:'
		strings: [
			'ViewWidthSizable',
			'ViewHeightSizable',
		]
	})!
	invoke(window, NativeCall{ target: views[0].id, name: 'addSubview:positioned:relativeTo:', objects: [blur.clone()], strings: ['Below'] })!
	lock core.state {
		core.state.blurred_view = [blur]
	}
}

pub fn background_appearance(window &WindowRef) BackgroundAppearance {
	core := window.core.get()
	rlock core.state {
		return core.state.background
	}
}

pub fn is_subpixel_rendering_supported(_window &WindowRef) bool { return false }

pub fn set_edited(window &WindowRef, edited bool) ! {
	invoke(window, NativeCall{ target: window_id(window), name: 'setDocumentEdited:', booleans: [edited] })!
	core := window.core.get()
	lock core.state {
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn set_document_path(window &WindowRef, path []string) ! {
	assert path.len <= 1
	text := if path.len == 0 { '' } else { path[0].clone() }
	invoke(window, NativeCall{ target: window_id(window), name: 'setRepresentedFilename:', strings: [text] })!
	core := window.core.get()
	lock core.state {
		move_traffic_light(mut core.state, &core.runtime)!
	}
}

pub fn show_character_palette(window &WindowRef) ! {
	schedule(window, .palette, Size{}, []i64{}, []bool{})!
}

pub fn minimize(window &WindowRef) ! { send_native(window, 'miniaturize:')! }

pub fn zoom(window &WindowRef) ! { schedule(window, .zoom, Size{}, []i64{}, []bool{})! }

pub fn toggle_fullscreen(window &WindowRef) ! {
	schedule(window, .fullscreen, Size{}, []i64{}, []bool{})!
}

pub fn toggle_simple_fullscreen(window &WindowRef) ! {
	schedule(window, .simple_fullscreen, Size{}, []i64{}, []bool{})!
}

pub fn tabbed_windows(window &WindowRef) ![][]SystemWindowTab {
	reply := invoke(window, NativeCall{ target: window_id(window), name: 'tabbedWindows' })!
	if !reply.present { return [][]SystemWindowTab{} }
	mut tabs := []SystemWindowTab{}
	for tab in reply.windows {
		if tab.gpui_window {
			tabs << SystemWindowTab{ handle: tab.handle, title: tab.title.clone() }
		}
	}
	return [tabs]
}

pub fn tab_bar_visible(window &WindowRef) !bool {
	core := window.core.get()
	return tab_bar_visible_with_groups(native_objects(&core.runtime, window_id(window), 'tabGroup')!, &core.runtime)
}

fn tab_bar_visible_with_groups(groups []NativeHandle, runtime &Runtime) !bool {
	defer { drop_owned(groups) }
	if groups.len == 0 { return false }
	return native_boolean(runtime, groups[0].id, 'isTabBarVisible')
}

pub fn draw(window &WindowRef, scene &Scene) ! {
	core := window.core.get()
	mut kind := FrameKind.display_link
	rlock core.state {
		kind = core.state.frame_kind
	}
	links := frame_owners(window)
	if kind == .view && links.len > 0 {
		invoke(window, NativeCall{ domain: .display_link, target: links[0].id, name: 'did_present' })!
	}
	layout := invoke(window, NativeCall{ domain: .native_views, name: 'plan_layout', scene: scene.clone() })!
	invoke(window, NativeCall{ domain: .native_views, name: 'update_background', scene: scene.clone() })!
	invoke(window, NativeCall{ domain: .native_views, name: 'scene_drawn', scene: scene.clone() })!
	renderers := renderer_owners(window)
	if renderers.len == 0 { return error('window renderer has been destroyed') }
	invoke(window, NativeCall{ domain: .renderer, target: renderers[0].id, name: 'draw', scene: scene.clone() })!
	invoke(window, NativeCall{ domain: .native_views, name: 'apply_layout', bytes: layout.bytes.clone() })!
}

pub fn attach_native_view(window &WindowRef, id u64, view NativeHandle) ![]NativeHandle {
	reply := invoke(window, NativeCall{ domain: .native_views, name: 'attach', integers: [i64(id)], objects: [view] })!
	return reply.objects.clone()
}

pub fn set_focused_native_view(window &WindowRef, id ?u64) ! {
	mut ids := []i64{}
	if value := id { ids << i64(value) }
	invoke(window, NativeCall{ domain: .native_views, name: 'set_focused', integers: ids })!
}

pub fn schedule_frame(window &WindowRef) ! {
	core := window.core.get()
	mut kind := FrameKind.display_link
	rlock core.state {
		kind = core.state.frame_kind
	}
	links := frame_owners(window)
	if kind == .view && links.len > 0 {
		invoke(window, NativeCall{ domain: .display_link, target: links[0].id, name: 'wake' })!
	}
}

pub fn frame_waker(window &WindowRef) []FrameWaker {
	core := window.core.get()
	mut kind := FrameKind.display_link
	rlock core.state {
		kind = core.state.frame_kind
	}
	links := frame_owners(window)
	if kind != .view || links.len == 0 { return []FrameWaker{} }
	return [FrameWaker{ runtime: clone_runtime(&core.runtime), link: downgrade_native(&links[0]) }]
}

pub fn wake_frame(waker &FrameWaker) ! { wake_frame_owners(upgrade_native(&waker.link), waker)! }

fn wake_frame_owners(links []NativeHandle, waker &FrameWaker) ! {
	defer { drop_owned(links) }
	if links.len > 0 {
		host_call(&waker.runtime, NativeCall{ domain: .display_link, target: links[0].id, name: 'wake', objects: links.clone() })!
	}
}

pub fn sprite_atlas(window &WindowRef) !NativeHandle {
	reply := renderer_call(window, 'sprite_atlas', []bool{}, Size{})!
	mut objects := reply.objects.clone()
	if objects.len == 0 { return error('renderer has no sprite atlas') }
	return objects.pop()
}

pub fn gpu_specs(_window &WindowRef) []string { return []string{} }

pub fn update_ime_position(window &WindowRef, _bounds Rect) ! {
	schedule(window, .update_ime, Size{}, []i64{}, []bool{})!
}

pub fn titlebar_double_click(window &WindowRef, is_resizable bool, is_minimizable bool) ! {
	if is_simple_fullscreen(window) { return }
	schedule(window, .titlebar_double_click, Size{}, []i64{}, [is_resizable, is_minimizable])!
}

pub fn start_window_move(window &WindowRef) ! {
	if is_simple_fullscreen(window) { return }
	reply := invoke(window, NativeCall{ name: 'NSApplication.currentEvent' })!
	invoke(window, NativeCall{ target: window_id(window), name: 'performWindowDragWithEvent:', objects: reply.objects.clone() })!
}

pub fn can_start_external_drag(_window &WindowRef) bool { return true }

pub fn play_system_bell(window &WindowRef) ! { invoke(window, NativeCall{ name: 'NSBeep' })! }

pub fn a11y_update_window_bounds(_window &WindowRef) {} // NSAccessibility tracks this automatically.

pub fn on_request_frame(window &WindowRef, callback Callback) {
	set_callback(window, .request_frame, callback)
}

pub fn on_input(window &WindowRef, callback Callback) { set_callback(window, .input, callback) }

pub fn on_active_status_change(window &WindowRef, callback Callback) {
	set_callback(window, .active, callback)
}

pub fn on_resize(window &WindowRef, callback Callback) { set_callback(window, .resize, callback) }

pub fn on_display_changed(window &WindowRef, callback Callback) {
	set_callback(window, .display_changed, callback)
}

pub fn on_moved(window &WindowRef, callback Callback) { set_callback(window, .moved, callback) }

pub fn on_should_close(window &WindowRef, callback Callback) {
	set_callback(window, .should_close, callback)
}

pub fn on_close(window &WindowRef, callback Callback) { set_callback(window, .close, callback) }

pub fn on_appearance_changed(window &WindowRef, callback Callback) {
	set_callback(window, .appearance_changed, callback)
}

pub fn on_move_tab_to_new_window(window &WindowRef, callback Callback) {
	set_callback(window, .move_tab, callback)
}

pub fn on_merge_all_windows(window &WindowRef, callback Callback) {
	set_callback(window, .merge_all, callback)
}

pub fn on_select_next_tab(window &WindowRef, callback Callback) {
	set_callback(window, .select_next_tab, callback)
}

pub fn on_select_previous_tab(window &WindowRef, callback Callback) {
	set_callback(window, .select_previous_tab, callback)
}

pub fn on_toggle_tab_bar(window &WindowRef, callback Callback) {
	set_callback(window, .toggle_tab_bar, callback)
}

pub fn on_hit_test_native_view(window &WindowRef, callback Callback) {
	set_callback(window, .hit_test_native_view, callback)
}

pub fn on_native_view_focused(window &WindowRef, callback Callback) {
	set_callback(window, .native_view_focused, callback)
}

pub fn on_key_down_before_native_view(window &WindowRef, callback Callback) {
	set_callback(window, .key_down_before_native_view, callback)
}

pub fn on_visibility_change(window &WindowRef, callback Callback) ! {
	current := visibility(window)!
	core := window.core.get()
	lock core.state {
		core.state.last_visibility = current
	}
	set_callback(window, .visibility, callback)
}

pub fn on_hover_status_change(_window &WindowRef, _callback Callback) {}

pub fn on_hit_test_window_control(_window &WindowRef, _callback Callback) {}
