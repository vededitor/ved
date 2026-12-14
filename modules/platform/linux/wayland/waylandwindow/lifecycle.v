// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub struct WaylandWindow implements Owned, Drop {
	owner WaylandWindowStatePtr
mut:
	dropped bool
}

pub fn (window &WaylandWindow) state_ptr() WaylandWindowStatePtr { return window.owner.clone() }

pub fn (window &WaylandWindow) borrow() ReadGuard[WaylandWindowState] {
	return window.owner.state.read()
}

fn (window &WaylandWindow) borrow_mut() WriteGuard[WaylandWindowState] {
	return window.owner.state.write()
}

pub struct NewWindow implements Owned {
pub:
	window WaylandWindow
	id     u64
}

pub fn new_window(handle u64, globals Globals, gpu_context GpuContext, hint ?CompositorGpuHint, client ClientLink, params WindowParams, appearance Appearance, parent []WaylandWindowStatePtr, popup_grab []PopupGrab, target_output []OutputHandle) !NewWindow {
	surface := globals.api.get().create_surface()
	role := build_surface_state(&surface, &globals, &params, &parent, &popup_grab, &target_output) or {
		globals.api.get().surface_destroy(&surface)
		release_owned(surface)
		release_owned(globals)
		release_owned(gpu_context)
		release_owned(hint)
		release_owned(client)
		release_owned(params)
		release_owned(parent)
		release_owned(popup_grab)
		release_owned(target_output)
		return err
	}
	if globals.fractional_scale_manager {
		mut fractional := globals.api.get().get_fractional_scale(&surface)
		fractional.drop()
	}
	mut viewports := []Viewport{}
	if globals.viewporter { viewports << globals.api.get().get_viewport(&surface) }
	ping := globals.frame_ping.clone()
	api := globals.api.clone()
	id := surface.id()
	mut retained := surface.clone()
	state := new_window_state(handle, surface, role, appearance, viewports, client, globals, gpu_context, hint, params, parent) or {
		retained.drop()
		release_owned(ping)
		release_owned(api)
		release_owned(popup_grab)
		release_owned(target_output)
		return err
	}
	owner := WaylandWindowStatePtr{ state: cell(state), callbacks: cell(Callbacks{}), frame_loop: cell(FrameLoop.unconfigured), frame_ping: ping }
	api.get().surface_commit(&retained)
	retained.drop()
	release_owned(api)
	release_owned(popup_grab)
	release_owned(target_output)
	return NewWindow{ window: WaylandWindow{ owner: owner }, id: id }
}

pub enum DeferredKind {
	close
	resize
}

pub struct DeferredJob implements Owned, Drop {
	kind  DeferredKind
	owner WaylandWindowStatePtr
	size  Size
}

pub fn (job &DeferredJob) run() {
	match job.kind {
		.close { job.owner.close() }
		.resize { job.owner.resize(job.size) }
	}
}

@[markused]
pub fn (mut job DeferredJob) drop() { job.owner.drop() }

@[markused]
pub fn (mut window WaylandWindow) drop() {
	if window.dropped { return }
	window.dropped = true
	window.owner.set_frame_state(.parked)
	mut guard := window.owner.state.write()
	mut state := unsafe { guard.get() }
	id := state.surface.id()
	if state.parent.len > 0 {
		mut parent_guard := state.parent[0].state.write()
		mut parent := unsafe { parent_guard.get() }
		parent.children.delete(id)
		parent_guard.drop()
	}
	mut client := state.client.clone()
	mut executor := state.globals.executor.clone()
	state.destroy_native()
	guard.drop()
	if mut live := client.upgrade() {
		live.get().drop_window(id)
		live.drop()
	}
	executor.enqueue(DeferredJob{ kind: .close, owner: window.owner.clone() })
	executor.drop()
	client.drop()
	window.owner.drop()
}

pub struct WindowHandle['a] {
	owner   &'a WaylandWindow
	pointer usize
}

pub struct DisplayHandle['a] {
	owner   &'a WaylandWindow
	pointer usize
}

pub fn (window &'a WaylandWindow) window_handle['a]() !WindowHandle['a] {
	mut guard := window.borrow()
	defer { guard.drop() }
	pointer := guard.get().surface.address()
	if isnil(pointer) { return error('handle unavailable') }
	return WindowHandle['a]{ owner: window, pointer: usize(pointer) }
}

pub fn (window &'a WaylandWindow) display_handle['a]() !DisplayHandle['a] {
	mut guard := window.borrow()
	defer { guard.drop() }
	state := guard.get()
	pointer := state.globals.api.get().surface_display(&state.surface) or { return error('handle unavailable') }
	if isnil(pointer) { return error('handle unavailable') }
	return DisplayHandle['a]{ owner: window, pointer: usize(pointer) }
}

pub fn (value &WindowHandle['a]) address['a]() voidptr { return voidptr(value.pointer) }

pub fn (value &DisplayHandle['a]) address['a]() voidptr { return voidptr(value.pointer) }

fn build_surface_state(surface &Surface, globals &Globals, params &WindowParams, parents &[]WaylandWindowStatePtr, grabs &[]PopupGrab, outputs &[]OutputHandle) !WaylandSurfaceState {
	return new_surface_state(surface, globals, params, first_borrowed(parents), first_borrowed(grabs), first_borrowed(outputs))
}

// Read-only slice storage remains borrowed until the native constructor call
// returns. The array cannot be resized through this lifetime-bound reference.
fn first_borrowed['a, T](values &'a []T) ?&'a T {
	if values.len == 0 { return none }
	return unsafe { &values[0] }
}

pub fn (value NewWindow) take_window() WaylandWindow { return value.window }
