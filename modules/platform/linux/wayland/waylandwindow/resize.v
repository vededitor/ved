// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub fn (owner &WaylandWindowStatePtr) set_size_and_scale(size ?Size, scale ?f32) {
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	if (size or { state.bounds.size }) == state.bounds.size && (scale or { state.scale }) == state.scale {
		guard.drop()
		return
	}
	if value := size { state.bounds.size = value }
	if value := scale { state.scale = value }
	if state.renderer.len > 0 {
		state.renderer[0].values[0].update_drawable_size(device_size(state.bounds.size, state.scale))
	}
	next_size := state.bounds.size
	next_scale := state.scale
	guard.drop()
	owner.invoke_resize(next_size, next_scale)
	mut next := owner.state.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	if current.viewport.len > 0 {
		current.globals.api.get().viewport_set_destination(&current.viewport[0], IntSize{ width: integer(next_size.width), height: integer(next_size.height) })
	}
	update_window(mut current)
}

fn (owner &WaylandWindowStatePtr) notify_resize() {
	mut guard := owner.state.read()
	size := guard.get().bounds.size
	scale := guard.get().scale
	guard.drop()
	owner.invoke_resize(size, scale)
}

pub fn (owner &WaylandWindowStatePtr) resize(size Size) { owner.set_size_and_scale(size, none) }

pub fn (owner &WaylandWindowStatePtr) rescale(scale f32) { owner.set_size_and_scale(none, scale) }

pub fn (mut window WaylandWindow) resize(size Size) {
	mut guard := window.borrow_mut()
	mut state := unsafe { guard.get() }
	if state.surface_state.kind == .popup {
		if window.owner.is_configured() {
			parent_geometry := if state.parent.len > 0 {
				state.parent[0].window_geometry()
			} else {
				Bounds{}
			}
			state.surface_state.reposition_popup(&state.globals, size, parent_geometry)
		}
		guard.drop()
		return
	}
	geometry := nonempty_geometry(inset_by_tiling(Bounds{ size: size }, state.inset(), state.tiling))
	state.surface_state.set_geometry(geometry)
	mut executor := state.globals.executor.clone()
	guard.drop()
	executor.enqueue(DeferredJob{ kind: .resize, owner: window.owner.clone(), size: size })
	executor.drop()
}
