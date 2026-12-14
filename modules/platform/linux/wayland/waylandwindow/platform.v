// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub fn (window &WaylandWindow) bounds() Bounds {
	mut guard := window.borrow()
	defer { guard.drop() }
	return copied_bounds(guard.get().bounds)
}

pub fn (window &WaylandWindow) is_maximized() bool {
	mut guard := window.borrow()
	defer { guard.drop() }
	return guard.get().maximized
}

pub fn (window &WaylandWindow) window_bounds() WindowBounds {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if state.fullscreen {
		return WindowBounds{ kind: .fullscreen, bounds: copied_bounds(state.window_bounds) }
	}
	if state.maximized {
		return WindowBounds{ kind: .maximized, bounds: copied_bounds(state.window_bounds) }
	}
	return WindowBounds{ kind: .windowed, bounds: copied_bounds(state.bounds) }
}

pub fn (window &WaylandWindow) inner_window_bounds() WindowBounds {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if state.fullscreen {
		return WindowBounds{ kind: .fullscreen, bounds: copied_bounds(state.window_bounds) }
	}
	if state.maximized {
		return WindowBounds{ kind: .maximized, bounds: copied_bounds(state.window_bounds) }
	}
	return WindowBounds{ kind: .windowed, bounds: inset_all(state.bounds, state.inset()) }
}

pub fn (window &WaylandWindow) content_size() Size {
	mut guard := window.borrow()
	defer { guard.drop() }
	return copied_size(guard.get().bounds.size)
}

pub fn (window &WaylandWindow) scale_factor() f32 {
	mut guard := window.borrow()
	defer { guard.drop() }
	return guard.get().scale
}

pub fn (window &WaylandWindow) appearance() Appearance {
	mut guard := window.borrow()
	defer { guard.drop() }
	return guard.get().appearance
}

pub fn (window &WaylandWindow) display() ?Shared[Display] {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	mut selected := []OutputEntry{}
	if state.display.len > 0 {
		selected << state.display[0].clone()
	} else {
		mut client := state.client.require()
		if output := client.get().sole_output() { selected << output }
		client.drop()
	}
	if selected.len == 0 { return none }
	value := selected.pop()
	selected = []OutputEntry{}
	bounds := Bounds{ origin: Point{ x: f32(value.output.bounds.origin.x) / state.scale, y: f32(value.output.bounds.origin.y) / state.scale }, size: Size{ width: f32(value.output.bounds.size.width) / state.scale, height: f32(value.output.bounds.size.height) / state.scale } }
	result := shared(Display{ id: value.id, name: value.output.name.clone(), bounds: bounds, refresh_interval: value.output.refresh_interval })
	release_owned(value)
	release_owned(selected)
	return result
}

pub fn (window &WaylandWindow) mouse_position() Point {
	mut guard := window.borrow()
	mut client := guard.get().client.require()
	guard.drop()
	defer { client.drop() }
	return client.get().mouse_location() or { Point{} }
}

pub fn (window &WaylandWindow) modifiers() Modifiers {
	mut guard := window.borrow()
	mut client := guard.get().client.require()
	guard.drop()
	defer { client.drop() }
	return client.get().modifiers()
}

pub fn (window &WaylandWindow) capslock() Capslock {
	mut guard := window.borrow()
	mut client := guard.get().client.require()
	guard.drop()
	defer { client.drop() }
	return client.get().capslock()
}

pub fn (mut window WaylandWindow) set_input_handler(handler InputHandlerOwner) {
	window.owner.put_handler(handler)
}

pub fn (mut window WaylandWindow) take_input_handler() ?InputHandlerOwner {
	return window.owner.take_handler()
}

pub fn (_ &WaylandWindow) prompt(_ PromptLevel, _ &string, _ ?&string, _ &[]PromptButton) ?PromptReceiver {
	return none
}

pub fn (window &WaylandWindow) activate() {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if !state.globals.activation { return }
	if app_id := state.app_id {
		mut token := state.globals.api.get().get_activation_token(state.surface.id())
		state.globals.api.get().activation_set_app_id(&token, &app_id)
		mut client := state.client.require()
		if context := client.get().activation_context() {
			state.globals.api.get().activation_set_serial(&token, context.serial, &state.globals.seat)
			state.globals.api.get().activation_set_surface(&token, &context.requesting_surface)
			release_owned(context)
		} else {
			state.globals.api.get().activation_set_surface(&token, &state.surface)
		}
		client.drop()
		state.globals.api.get().activation_commit(&token)
		token.drop()
	}
}

pub fn (_ &WaylandWindow) request_attention() {}

pub fn (window &WaylandWindow) is_active() bool {
	mut guard := window.borrow()
	defer { guard.drop() }
	return guard.get().active
}

pub fn (window &WaylandWindow) visibility() Visibility {
	mut guard := window.borrow()
	defer { guard.drop() }
	return guard.get().visibility
}

pub fn (window &WaylandWindow) is_hovered() bool {
	mut guard := window.borrow()
	defer { guard.drop() }
	return guard.get().hovered
}

pub fn (mut window WaylandWindow) set_title(title &string) {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if top := state.surface_state.toplevel() {
		state.globals.api.get().toplevel_set_title(top, title)
	}
}

pub fn (mut window WaylandWindow) set_app_id(app_id &string) {
	mut guard := window.borrow_mut()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if top := state.surface_state.toplevel() {
		state.globals.api.get().toplevel_set_app_id(top, app_id)
	}
	state.app_id = app_id.clone()
}

pub fn (window &WaylandWindow) set_background_appearance(appearance BackgroundAppearance) {
	mut guard := window.borrow_mut()
	mut state := unsafe { guard.get() }
	if state.background_appearance == appearance {
		guard.drop()
		return
	}
	state.background_appearance = appearance
	update_window(mut state)
	guard.drop()
	window.owner.request_redraw()
}

pub fn (window &WaylandWindow) background_appearance() BackgroundAppearance {
	mut guard := window.borrow()
	defer { guard.drop() }
	return guard.get().background_appearance
}

pub fn (window &WaylandWindow) is_subpixel_rendering_supported() bool {
	mut guard := window.borrow()
	mut client := guard.get().client.require()
	guard.drop()
	defer { client.drop() }
	return client.get().supports_dual_source_blending()
}

pub fn (window &WaylandWindow) minimize() {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if top := state.surface_state.toplevel() { state.globals.api.get().toplevel_set_minimized(top) }
}

pub fn (window &WaylandWindow) zoom() {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if top := state.surface_state.toplevel() {
		if !state.maximized {
			state.globals.api.get().toplevel_set_maximized(top)
		} else {
			state.globals.api.get().toplevel_unset_maximized(top)
		}
	}
}

pub fn (window &WaylandWindow) toggle_fullscreen() {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if top := state.surface_state.toplevel() {
		if !state.fullscreen {
			state.globals.api.get().toplevel_set_fullscreen(top, none)
		} else {
			state.globals.api.get().toplevel_unset_fullscreen(top)
		}
	}
}

pub fn (window &WaylandWindow) is_fullscreen() bool {
	mut guard := window.borrow()
	defer { guard.drop() }
	return guard.get().fullscreen
}

pub fn (window &WaylandWindow) sprite_atlas() Shared[PlatformAtlas] {
	mut guard := window.borrow_mut()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	assert state.renderer.len > 0, 'the renderer is only taken when the window is dropped'
	return state.renderer[0].values[0].sprite_atlas()
}

pub fn (window &WaylandWindow) show_window_menu(position Point) {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	mut client := state.client.require()
	defer { client.drop() }
	serial := client.get().mouse_press_serial()
	if top := state.surface_state.toplevel() {
		state.globals.api.get().toplevel_show_window_menu(top, &state.globals.seat, serial, IntPoint{ x: integer(position.x), y: integer(position.y) })
	}
}

pub fn (window &WaylandWindow) start_window_move() {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	mut client := state.client.require()
	defer { client.drop() }
	serial := client.get().mouse_press_serial()
	if top := state.surface_state.toplevel() {
		state.globals.api.get().toplevel_move(top, &state.globals.seat, serial)
	}
}

pub fn (_ &WaylandWindow) can_start_external_drag() bool { return true }

pub fn (window &WaylandWindow) start_external_drag(payload &ExternalDragPayload) bool {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	mut client := state.client.require()
	defer { client.drop() }
	return client.get().start_external_drag(&state.surface, payload)
}

pub fn (window &WaylandWindow) start_window_resize(edge ResizeEdge) {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if top := state.surface_state.toplevel() {
		mut client := state.client.require()
		state.globals.api.get().toplevel_resize(top, &state.globals.seat, client.get().mouse_press_serial(), edge.to_xdg())
		client.drop()
	}
}

pub fn (window &WaylandWindow) set_exclusive_zone(zone f32) {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if state.surface_state.set_exclusive_zone(integer(zone)) {
		state.globals.api.get().surface_commit(&state.surface)
	}
}

pub fn (window &WaylandWindow) set_exclusive_edge(edge Anchor) {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if state.surface_state.set_exclusive_edge(edge) {
		state.globals.api.get().surface_commit(&state.surface)
	}
}

pub fn (window &WaylandWindow) set_input_region(region ?&[]Bounds) {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if rectangles := region {
		mut native := state.globals.api.get().create_region()
		for rectangle in rectangles {
			state.globals.api.get().region_add(&native, integer_bounds(rectangle))
		}
		state.globals.api.get().surface_set_input_region(&state.surface, &native)
		state.globals.api.get().region_destroy(&native)
		native.drop()
	} else {
		state.globals.api.get().surface_set_input_region(&state.surface, none)
	}
	state.globals.api.get().surface_commit(&state.surface)
}

pub fn (window &WaylandWindow) window_decorations() Decorations {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	return Decorations{ kind: state.decorations, tiling: if state.decorations == .client {
		copied_tiling(state.tiling)
	} else {
		Tiling{}
	} }
}

pub fn (window &WaylandWindow) request_decorations(decorations WindowDecorations) {
	mut guard := window.borrow_mut()
	mut state := unsafe { guard.get() }
	if decoration := state.surface_state.decoration() {
		state.globals.api.get().decoration_set_mode(decoration, decorations.to_xdg())
		state.decorations = decorations
	} else {
		if decorations == .server {
			message := 'Server-side decorations requested, but the Wayland server does not support them. Falling back to client-side decorations.'
			state.globals.api.get().log_info(&message)
		}
		state.decorations = .client
	}
	update_window(mut state)
	guard.drop()
	window.owner.request_redraw()
}

pub fn (window &WaylandWindow) window_controls() WindowControls {
	mut guard := window.borrow()
	defer { guard.drop() }
	return copied_controls(guard.get().window_controls)
}

pub fn (window &WaylandWindow) set_client_inset(inset f32) {
	mut guard := window.borrow_mut()
	mut state := unsafe { guard.get() }
	if current := state.client_inset {
		if current == inset {
			guard.drop()
			return
		}
	}
	state.client_inset = inset
	update_window(mut state)
	guard.drop()
	window.owner.request_redraw()
}

pub fn (window &WaylandWindow) set_client_corner_radii(radii Corners) {
	mut guard := window.borrow_mut()
	mut state := unsafe { guard.get() }
	if state.client_corner_radii == radii {
		guard.drop()
		return
	}
	state.client_corner_radii = radii
	update_window(mut state)
	guard.drop()
	window.owner.request_redraw()
}

pub fn (window &WaylandWindow) update_ime_position(bounds Bounds) {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if !state.active { return }
	mut client := state.client.require()
	client.get().update_ime_position(bounds)
	client.drop()
}

pub fn (window &WaylandWindow) gpu_specs() ?GpuSpecs {
	mut guard := window.borrow_mut()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.renderer.len == 0 { return none }
	return state.renderer[0].values[0].gpu_specs()
}

pub fn (window &WaylandWindow) play_system_bell() {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	if !state.globals.system_bell { return }
	if state.surface_state.toplevel() != none {
		state.globals.api.get().system_bell_ring(&state.surface)
	} else {
		state.globals.api.get().system_bell_ring(none)
	}
}

pub fn (window &WaylandWindow) a11y_init(callbacks A11yCallbacks) {
	mut guard := window.borrow_mut()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	value := state.globals.api.get().new_accessibility(callbacks.activation, callbacks.action, callbacks.deactivation)
	state.accesskit_adapter = [value]
}

pub fn (window &WaylandWindow) a11y_tree_update(update TreeUpdate) {
	mut guard := window.borrow_mut()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.accesskit_adapter.len > 0 {
		state.accesskit_adapter[0].values[0].update_if_active(update)
	} else {
		release_owned(update)
	}
}

pub fn (_ &WaylandWindow) a11y_update_window_bounds() {}
