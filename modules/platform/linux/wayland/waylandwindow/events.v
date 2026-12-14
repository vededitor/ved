// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub fn (owner &WaylandWindowStatePtr) handle_xdg_surface_event(event XdgSurfaceEvent) {
	if !event.configure { return }
	mut controls_guard := owner.state.write()
	mut controls_state := unsafe { controls_guard.get() }
	if controls := controls_state.in_progress_window_controls {
		controls_state.in_progress_window_controls = none
		controls_state.window_controls = controls
		controls_guard.drop()
		mut callbacks_guard := owner.callbacks.write()
		mut callbacks := unsafe { callbacks_guard.get() }
		if callbacks.appearance_changed.len > 0 { callbacks.appearance_changed[0].call() }
		callbacks_guard.drop()
	} else {
		controls_guard.drop()
	}
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	if mut configure := state.in_progress_configure {
		state.in_progress_configure = none
		got_unmaximized := state.maximized && !configure.maximized
		fullscreen_changed := state.fullscreen != configure.fullscreen
		mode_changed := fullscreen_changed || state.maximized != configure.maximized
		state.fullscreen = configure.fullscreen
		state.maximized = configure.maximized
		state.tiling = configure.tiling
		visibility_changed := state.visibility != configure.visibility
		state.visibility = configure.visibility
		throttled := configure.resizing && state.resize_throttle
		if throttled {
			state.surface_state.ack_configure(event.serial)
		} else {
			if configure.resizing { state.resize_throttle = true }
			if !configure.fullscreen && !configure.maximized {
				configure.size = if got_unmaximized {
					state.window_bounds.size
				} else {
					compute_outer_size(state.inset(), configure.size, state.tiling)
				}
				if size := configure.size { state.window_bounds = Bounds{ size: size } }
			}
		}
		resized := if size := configure.size { size != state.bounds.size } else { false }
		guard.drop()
		if visibility_changed { owner.report_visibility(configure.visibility) }
		if !throttled {
			if size := configure.size { owner.resize(size) }
		}
		if fullscreen_changed { owner.notify_resize() }
		if throttled { return }
		if mode_changed && !resized && !fullscreen_changed { owner.invoke_moved() }
	} else {
		guard.drop()
	}
	mut final_guard := owner.state.write()
	mut final_state := unsafe { final_guard.get() }
	final_state.surface_state.ack_configure(event.serial)
	geometry := nonempty_geometry(inset_by_tiling(local_bounds(final_state.bounds), final_state.inset(), final_state.tiling))
	final_state.surface_state.set_geometry(geometry)
	initial := owner.frame_state() == .unconfigured
	update_window(mut final_state)
	final_guard.drop()
	if initial { owner.frame(none, .native_callback) } else { owner.request_redraw() }
}

pub fn (owner &WaylandWindowStatePtr) handle_toplevel_decoration_event(event DecorationEvent) {
	if !event.configure { return }
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	if event.known && (event.mode == 1 || event.mode == 2) {
		state.decorations = if event.mode == 2 { .server } else { .client }
		guard.drop()
		owner.invoke_appearance_changed()
	} else {
		message := if event.known {
			'Unknown decoration mode'
		} else {
			'Unknown decoration mode: ${event.mode}'
		}
		state.globals.api.get().log_warning(&message)
		guard.drop()
		return
	}
	mut next := owner.state.write()
	mut current := unsafe { next.get() }
	update_window(mut current)
	next.drop()
	owner.request_redraw()
}

pub fn (owner &WaylandWindowStatePtr) handle_fractional_scale_event(event FractionalScaleEvent) {
	if event.preferred_scale {
		owner.rescale(f32(event.scale) / 120.0)
		owner.request_redraw()
	}
}

pub fn (owner &WaylandWindowStatePtr) handle_toplevel_event(event ToplevelEvent) bool {
	defer { release_owned(event) }
	match event.kind {
		.configure {
			mut size := ?Size(none)
			if event.width != 0 && event.height != 0 {
				size = Size{ width: f32(event.width), height: f32(event.height) }
			}
			mut tiling := Tiling{}
			mut fullscreen := false
			mut maximized := false
			mut resizing := false
			mut visibility := Visibility.visible
			states := extract_states[ToplevelStateDecoder, ToplevelState](&event.states, &ToplevelStateDecoder{})
			for value in states {
				match value {
					.maximized { maximized = true }
					.fullscreen { fullscreen = true }
					.resizing { resizing = true }
					.suspended { visibility = .hidden }
					.tiled_top { tiling.top = true }
					.tiled_left { tiling.left = true }
					.tiled_right { tiling.right = true }
					.tiled_bottom { tiling.bottom = true }
					else {}
				}
			}
			release_owned(states)
			if fullscreen || maximized { tiling = tiled() }
			mut guard := owner.state.write()
			defer { guard.drop() }
			mut state := unsafe { guard.get() }
			state.in_progress_configure = InProgressConfigure{ size: size, fullscreen: fullscreen, maximized: maximized, resizing: resizing, visibility: visibility, tiling: tiling }
			return false
		}
		.close {
			mut guard := owner.callbacks.write()
			mut callbacks := unsafe { guard.get() }
			if callbacks.should_close.len > 0 {
				mut callback := callbacks.should_close.pop()
				callbacks.should_close = []ShouldCloseCallback{}
				result := callback.call()
				callbacks.should_close = [callback]
				guard.drop()
				if result { owner.close() }
				return result
			}
			guard.drop()
			return true
		}
		.wm_capabilities {
			mut controls := WindowControls{ maximize: false, minimize: false, fullscreen: false, window_menu: false }
			states := extract_states[WmCapabilityDecoder, WmCapability](&event.capabilities, &WmCapabilityDecoder{})
			for value in states {
				match value {
					.maximize { controls.maximize = true }
					.minimize { controls.minimize = true }
					.fullscreen { controls.fullscreen = true }
					.window_menu { controls.window_menu = true }
				}
			}
			release_owned(states)
			mut guard := owner.state.write()
			defer { guard.drop() }
			mut state := unsafe { guard.get() }
			state.in_progress_window_controls = controls
			return false
		}
		.other { return false }
	}
}

pub fn (owner &WaylandWindowStatePtr) handle_layersurface_event(event LayerEvent) bool {
	match event.kind {
		.configure {
			mut size := ?Size(none)
			if event.width != 0 && event.height != 0 {
				size = Size{ width: f32(event.width), height: f32(event.height) }
			}
			mut guard := owner.state.write()
			mut state := unsafe { guard.get() }
			state.in_progress_configure = InProgressConfigure{ size: size }
			guard.drop()
			owner.handle_xdg_surface_event(XdgSurfaceEvent{ configure: true, serial: event.serial })
			return false
		}
		.closed { return true }
		.other { return false }
	}
}

pub fn (owner &WaylandWindowStatePtr) handle_popup_event(event PopupEvent) bool {
	match event.kind {
		.configure {
			mut size := ?Size(none)
			if event.width > 0 && event.height > 0 {
				size = Size{ width: f32(event.width), height: f32(event.height) }
			}
			mut guard := owner.state.write()
			defer { guard.drop() }
			mut state := unsafe { guard.get() }
			state.in_progress_configure = InProgressConfigure{ size: size }
			return false
		}
		.popup_done { return true }
		.repositioned, .other { return false }
	}
}

pub fn (owner &WaylandWindowStatePtr) handle_surface_event(event SurfaceEvent, outputs map[u64]Output) {
	defer { release_owned(outputs) }
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	match event.kind {
		.enter, .leave {
			if event.kind == .enter {
				if event.output !in outputs {
					guard.drop()
					return
				}
				state.outputs[event.output] = outputs[event.output].clone()
			} else {
				state.outputs.delete(event.output)
			}
			previous := if state.display.len > 0 { ?u64(state.display[0].id) } else { ?u64(none) }
			scale := state.primary_output_scale()
			current := if state.display.len > 0 { ?u64(state.display[0].id) } else { ?u64(none) }
			changed := previous != current
			state.update_subpixel_layout()
			legacy := state.surface.version() < 6
			if legacy { state.globals.api.get().surface_set_buffer_scale(&state.surface, scale) }
			guard.drop()
			if legacy { owner.rescale(f32(scale)) }
			if changed { owner.report_display_changed() }
			owner.request_redraw()
		}
		.preferred_buffer_scale {
			if !state.globals.fractional_scale_manager {
				state.globals.api.get().surface_set_buffer_scale(&state.surface, event.factor)
				guard.drop()
				owner.rescale(f32(event.factor))
				owner.request_redraw()
			} else {
				guard.drop()
			}
		}
		.other { guard.drop() }
	}
}

pub fn (owner &WaylandWindowStatePtr) handle_output_changed(id u64, output &Output) {
	mut guard := owner.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if id !in state.outputs { return }
	state.outputs[id] = output.clone()
	if state.display.len > 0 && state.display[0].id == id {
		state.display = [OutputEntry{ id: id, output: output.clone() }]
	}
}
