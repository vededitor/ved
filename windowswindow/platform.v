// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

pub fn (window &WindowsWindow) bounds() Bounds {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().bounds()
}

pub fn (window &WindowsWindow) is_maximized() bool {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().is_maximized(&window.deref().borrow().api)
}

pub fn (window &WindowsWindow) window_bounds() WindowBounds {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().window_bounds(&window.deref().borrow().api)
}

// Source line 647: /// get the logical size of the app's drawable area.
// Source line 648: ///
// Source line 649: /// Currently, GPUI uses the logical size of the app to handle mouse interactions (such as
// Source line 650: /// whether the mouse collides with other elements of GPUI).
pub fn (window &WindowsWindow) content_size() Size {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().content_size()
}

pub fn (mut window WindowsWindow) resize(size Size) {
	owner := window.deref().borrow()
	mut guard := read_recover(&owner.state)
	state := guard.get()
	bounds := device_bounds(Bounds{ origin: state.origin, size: size }, state.scale_factor)
	rect := calculate_window_rect(bounds, &state.border_offset)
	guard.drop()
	owner.api.borrow().spawn(Job{ kind: .resize, api: owner.api.clone(), hwnd: owner.hwnd, bounds: bounds, rect: rect, resources: [owner.executor.clone()] })
}

pub fn (window &WindowsWindow) scale_factor() f32 {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().scale_factor
}

pub fn (window &WindowsWindow) appearance() Appearance {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().appearance
}

pub fn (window &WindowsWindow) display() ?DisplayLease {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	mut owners := [display_lease(guard.get().display)]

	guard.drop()
	return owners.pop()
}

pub fn (window &WindowsWindow) mouse_position() Point {
	owner := window.deref().borrow()
	cursor := logged(&owner.api, Call{ kind: .cursor_position })

	client := logged(&owner.api, Call{ kind: .screen_to_client, hwnd: owner.hwnd, point: cursor.point })

	return logical_point(f32(client.point.x), f32(client.point.y), window.scale_factor())
}

pub fn (window &WindowsWindow) modifiers() Modifiers {
	response := logged(&window.deref().borrow().api, Call{ kind: .modifiers })

	return response.modifiers
}

pub fn (window &WindowsWindow) capslock() bool {
	return native_bool(&window.deref().borrow().api, Call{ kind: .capslock })
}

pub fn (mut window WindowsWindow) set_input_handler(handler Resource) {
	mut guard := write_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.input_handler = [handler]
}

pub fn (mut window WindowsWindow) take_input_handler() ?Resource {
	mut guard := write_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.input_handler.len == 0 { return none }
	return state.input_handler.pop()
}

// Source line 774: // the first few low integer values are reserved for known buttons
// Source line 775: // so for simplicity we just go backwards from -1
pub fn (window &WindowsWindow) prompt(level PromptLevel, message &string, detail &[]string, answers &[]PromptButton) ?Resource {
	owner := window.deref().borrow()
	mut channel := owner.api.borrow().prompt_channel()
	mut buttons := []NativeButton{cap: answers.len}
	mut has_cancel := false
	for index in 0 .. answers.len {
		button := &(*answers)[index]
		id := match button.kind {
			.ok { 1 }
			.cancel { 2 }
			.other { -index - 1 }
		}
		has_cancel = has_cancel || id == 2
		buttons << NativeButton{ id: id, label: button.label.clone() }
	}
	config := PromptConfig{ title: match level {
		.info { 'Info' }
		.warning { 'Warning' }
		.critical { 'Critical' }
	}, icon: level, message: message.clone(), detail: detail.clone(), buttons: buttons, has_cancel_button: has_cancel }
	owner.api.borrow().spawn(Job{ kind: .prompt, api: owner.api.clone(), hwnd: owner.hwnd, resources: [
		owner.dialog_owner.clone(),
		channel.sender,
		owner.executor.clone(),
	], prompt: [config] })
	return channel.receiver
}

// Source line 824: // If the window is minimized, restore it.
// Source line 833: // premium ragebait by windows, this is needed because the window
// Source line 834: // must have received an input event to be able to set itself to foreground
// Source line 835: // so let's just simulate user input as that seems to be the most reliable way
// Source line 836: // some more info: https://gist.github.com/Aetopia/1581b40f00cc0cadc93a0e8ccb65dc8c
// Source line 837: // bonus: this bug also doesn't manifest if you have vs attached to the process
// Source line 862: // todo(windows)
// Source line 863: // crate `windows 0.56` reports true as Err
pub fn (window &WindowsWindow) activate() {
	owner := window.deref().borrow()
	owner.api.borrow().spawn(Job{ kind: .activate, api: owner.api.clone(), hwnd: owner.hwnd, owners: [window.deref().clone()] })
}

pub fn (window &WindowsWindow) request_attention() {
	if window.is_active() { return }
	owner := window.deref().borrow()
	owner.api.borrow().spawn(Job{ kind: .attention, api: owner.api.clone(), hwnd: owner.hwnd, resources: [owner.executor.clone()] })
}

pub fn (window &WindowsWindow) is_active() bool {
	owner := window.deref().borrow()
	return owner.hwnd == native_id(&owner.api, Call{ kind: .active_window })
}

pub fn (window &WindowsWindow) visibility() Visibility {
	return window.deref().borrow().visibility()
}

pub fn (window &WindowsWindow) is_hovered() bool {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().hovered
}

pub fn (window &WindowsWindow) background_appearance() BackgroundAppearance {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().background_appearance
}

pub fn (_ &WindowsWindow) is_subpixel_rendering_supported() bool { return true }

pub fn (mut window WindowsWindow) set_title(title &string) {
	response := invoke(&window.deref().borrow().api, Call{ kind: .set_window_title, hwnd: window.get_raw_handle(), text: title.clone() }) or {
		log_error(&window.deref().borrow().api, contextual(err, 'Set title failed'))
		return
	}
	drop_owned(response)
}

// Source line 920: // using Dwm APIs for Mica and MicaAlt backdrops.
// Source line 921: // others follow the set_window_composition_attribute approach
// Source line 933: // DWMSBT_MAINWINDOW => MicaBase
// Source line 937: // DWMSBT_TABBEDWINDOW => MicaAlt
pub fn (window &WindowsWindow) set_background_appearance(appearance BackgroundAppearance) {
	owner := window.deref().borrow()
	mut guard := write_recover(&owner.state)
	mut state := unsafe { guard.get() }
	state.background_appearance = appearance
	guard.drop()
	match appearance {
		.opaque { set_window_composition_attribute(&owner.api, owner.hwnd, none, 0) }
		.transparent { set_window_composition_attribute(&owner.api, owner.hwnd, none, 2) }
		.blurred { set_window_composition_attribute(&owner.api, owner.hwnd, Rgba{}, 4) }
		.mica_backdrop { dwm_set_window_composition_attribute(&owner.api, owner.hwnd, 2) }
		.mica_alt_backdrop { dwm_set_window_composition_attribute(&owner.api, owner.hwnd, 4) }
	}
}

pub fn (window &WindowsWindow) minimize() {
	effect(&window.deref().borrow().api, Call{ kind: .show_window, hwnd: window.get_raw_handle(), show: .minimize })
}

pub fn (window &WindowsWindow) zoom() {
	owner := window.deref().borrow()
	if native_bool(&owner.api, Call{ kind: .is_visible, hwnd: owner.hwnd }) {
		effect(&owner.api, Call{ kind: .show_window, hwnd: owner.hwnd, show: .show_maximized })
		return
	}
	mut guard := write_recover(&owner.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if mut status := state.initial_placement {
		status.state = .maximized
		state.initial_placement = status
	}
}

pub fn (window &WindowsWindow) toggle_fullscreen() {
	owner := window.deref().borrow()
	if native_bool(&owner.api, Call{ kind: .is_visible, hwnd: owner.hwnd }) {
		window.deref().toggle_fullscreen()
		return
	}
	mut guard := write_recover(&owner.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if mut status := state.initial_placement {
		status.state = .fullscreen
		state.initial_placement = status
	}
}

pub fn (window &WindowsWindow) is_fullscreen() bool {
	mut guard := read_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	return guard.get().is_fullscreen()
}

fn (window &WindowsWindow) set_callback(kind CallbackKind, callback Callback) {
	mut guard := write_recover(&window.deref().borrow().state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	match kind {
		.request_frame { state.callbacks.request_frame = [callback] }
		.input { state.callbacks.input = [callback] }
		.active { state.callbacks.active = [callback] }
		.visibility { state.callbacks.visibility = [callback] }
		.hovered { state.callbacks.hovered = [callback] }
		.resize { state.callbacks.resize = [callback] }
		.moved { state.callbacks.moved = [callback] }
		.display_changed { state.callbacks.display_changed = [callback] }
		.should_close { state.callbacks.should_close = [callback] }
		.close { state.callbacks.close = [callback] }
		.hit_test { state.callbacks.hit_test = [callback] }
		.appearance { state.callbacks.appearance = [callback] }
		else {
			drop_owned(callback)
			panic('callback belongs to accessibility adapter')
		}
	}
}

pub fn (window &WindowsWindow) on_request_frame(callback Callback) {
	window.set_callback(.request_frame, callback)
}

pub fn (window &WindowsWindow) on_input(callback Callback) { window.set_callback(.input, callback) }

pub fn (window &WindowsWindow) on_active_status_change(callback Callback) {
	window.set_callback(.active, callback)
}

pub fn (window &WindowsWindow) on_visibility_change(callback Callback) {
	visibility := window.visibility()
	mut guard := write_recover(&window.deref().borrow().state)
	mut state := unsafe { guard.get() }
	state.last_visibility = visibility
	state.callbacks.visibility = [callback]
	guard.drop()
}

pub fn (window &WindowsWindow) on_hover_status_change(callback Callback) {
	window.set_callback(.hovered, callback)
}

pub fn (window &WindowsWindow) on_resize(callback Callback) {
	window.set_callback(.resize, callback)
}

pub fn (window &WindowsWindow) on_moved(callback Callback) { window.set_callback(.moved, callback) }

pub fn (window &WindowsWindow) on_display_changed(callback Callback) {
	window.set_callback(.display_changed, callback)
}

pub fn (window &WindowsWindow) on_should_close(callback Callback) {
	window.set_callback(.should_close, callback)
}

pub fn (window &WindowsWindow) on_close(callback Callback) { window.set_callback(.close, callback) }

pub fn (window &WindowsWindow) on_hit_test_window_control(callback Callback) {
	window.set_callback(.hit_test, callback)
}

pub fn (window &WindowsWindow) on_appearance_changed(callback Callback) {
	window.set_callback(.appearance, callback)
}

pub fn (window &WindowsWindow) draw(scene &Resource) {
	owner := window.deref().borrow()
	mut guard := read_recover(&owner.state)
	mut renderer := guard.get().renderer.clone()
	background := guard.get().background_appearance
	guard.drop()
	effect(&owner.api, Call{ kind: .renderer_draw, id: renderer.id(), other_id: scene.id(), background: background })
	renderer.drop()
}

pub fn (window &WindowsWindow) sprite_atlas() !Resource {
	owner := window.deref().borrow()
	mut guard := read_recover(&owner.state)
	defer { guard.drop() }
	return native_owner(&owner.api, Call{ kind: .renderer_atlas, id: guard.get().renderer.id() })
}

pub fn (window &WindowsWindow) get_raw_handle() u64 { return window.deref().borrow().hwnd }

pub fn (window &WindowsWindow) gpu_specs() ?GpuSpecs {
	owner := window.deref().borrow()
	mut guard := read_recover(&owner.state)
	defer { guard.drop() }
	mut response := invoke(&owner.api, Call{ kind: .renderer_gpu_specs, id: guard.get().renderer.id() }) or {
		log_error(&owner.api, err)
		return none
	}

	if response.gpu.len == 0 { return none }
	return response.gpu.pop()
}

pub fn (window &WindowsWindow) update_ime_position(bounds Bounds) {
	scale := window.scale_factor()
	point := DevicePoint{int(bounds.origin.x * scale), int(bounds.origin.y * scale) + int(bounds.size.height * scale) / 2}
	effect(&window.deref().borrow().api, Call{ kind: .update_ime_position, hwnd: window.get_raw_handle(), point: point })
}

// Source line 1076: // MB_OK: The sound specified as the Windows Default Beep sound.
pub fn (window &WindowsWindow) play_system_bell() {
	response := invoke(&window.deref().borrow().api, Call{ kind: .system_bell }) or {
		drop_owned(err)
		return
	}
	drop_owned(response)
}

pub fn (window &WindowsWindow) a11y_init(action Callback, activation Callback) {
	owner := window.deref().borrow()
	focused := native_id(&owner.api, Call{ kind: .foreground_window }) == owner.hwnd
	adapter := owner.api.borrow().create_a11y(owner.hwnd, focused, A11yActionHandler{ callback: action }) or {
		log_error(&owner.api, err)
		drop_owned(activation)
		return
	}
	mut guard := write_recover(&owner.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.a11y = [A11yState{ adapter: adapter, activation: A11yActivationHandler{ callback: activation } }]
}

// Source line 1106: // The borrow must be dropped before raising events, because
// Source line 1107: // `events.raise()` calls `UiaRaiseAutomationPropertyChangedEvent`
// Source line 1108: // which may send a nested `WM_GETOBJECT` back into this window
// Source line 1109: // procedure, re-entering `handle_wm_getobject` which also borrows
// Source line 1110: // `self.state.a11y`.
pub fn (window &WindowsWindow) a11y_tree_update(update Resource) {
	owner := window.deref().borrow()
	mut guard := write_recover(&owner.state)
	state := guard.get()
	mut events := []Resource{}
	if state.a11y.len > 0 {
		events = owner.api.borrow().update_a11y(&state.a11y[0].adapter, update)
	} else {
		drop_owned(update)
	}
	// Raising events may synchronously re-enter this window's accessibility
	// handler. Release the state guard before making that native call.
	guard.drop()
	for events.len > 0 {
		mut event := events.pop()
		effect(&owner.api, Call{ kind: .a11y_raise, id: event.id() })
		event.drop()
	}
	events = []Resource{}
}

// Source line 1117: // Windows UIA handles window bounds tracking automatically.
pub fn (_ &WindowsWindow) a11y_update_window_bounds() {}

pub fn (handler &A11yActivationHandler) request_initial_tree() ?Resource {
	mut result := handler.callback.invoke(CallbackEvent{ kind: .activation })

	if result.trees.len == 0 { return none }
	return result.trees.pop()
}

pub fn (handler &A11yActionHandler) do_action(request Resource) {
	result := handler.callback.invoke(CallbackEvent{ kind: .action, resource: [request] })
	drop_owned(result)
}
