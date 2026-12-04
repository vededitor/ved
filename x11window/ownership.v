// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

import sync
import sync.arc

struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if mutex.initialized {
		mutex.value.destroy()
		mutex.initialized = false
	}
}

// The wrapper makes the native display Arc's release an explicit owning boundary.
// It also ensures the generic Arc Drop specialization is retained in focused builds.
struct DisplayOwner implements Owned, Drop {
mut:
	value arc.Arc[x11window.Display]
}

@[markused]
fn (mut display DisplayOwner) drop() { display.value.drop() }

pub struct WindowState implements Owned {
mut:
	parents                      []WindowPtr
	children                     map[u32]bool
	client                       arc.Weak[x11window.Resource]
	executor                     arc.Arc[x11window.Resource]
	atoms                        Atoms
	root_window                  u32
	screen_index                 int
	visual_id                    u32
	counter_id                   u32
	last_sync_counter            ?SyncValue
	bounds                       Bounds
	scale_factor                 f32
	renderers                    []arc.Arc[x11window.Renderer]
	display                      DisplayOwner
	input_handlers               []InputHandler
	appearance                   Appearance
	background                   BackgroundAppearance
	maximized_vertical           bool
	maximized_horizontal         bool
	hidden                       bool
	active                       bool
	visibility                   Visibility
	hovered                      bool
	force_render_after_recovery  bool
	fullscreen                   bool
	client_decorations_supported bool
	decorations                  WindowDecorations
	edge_constraints             ?EdgeConstraints
	handle                       u64
	last_insets                  [4]u32
	accessibility                []arc.Arc[x11window.Resource]
}

fn (state &WindowState) is_transparent() bool { return state.background != .opaque }

fn (state &WindowState) is_maximized() bool {
	// A maximized window that gets minimized will still retain its maximized state.
	return !state.hidden && state.maximized_vertical && state.maximized_horizontal
}

fn (state &WindowState) content_size() Size { return state.bounds.size }

pub struct StateCell implements Owned {
pub:
	host Host
mut:
	mutex NativeMutex
	data  WindowState
}

struct StateGuard['a] implements Owned, Drop {
mut:
	cell   &'a StateCell
	data   &'a WindowState
	locked bool = true
}

fn (cell &'a StateCell) borrow_mut['a]() StateGuard['a] {
	mut inner := unsafe { cell }
	inner.mutex.value.lock()
	return StateGuard{ cell: cell, data: unsafe { &inner.data } }
}

@[markused]
fn (mut guard StateGuard) drop() {
	if guard.locked {
		mut cell := unsafe { guard.cell }
		cell.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct WindowView['a] implements Owned, Drop {
mut:
	guard StateGuard['a]
}

@[markused]
fn (mut view WindowView) drop() { view.guard.drop() }

pub fn (owner &'a WindowPtr) view['a]() WindowView['a] {
	return WindowView{ guard: owner.state.get().borrow_mut() }
}

pub fn (view &'a WindowView['a]) state['a]() &'a WindowState { return view.guard.data }

pub struct WindowPtr implements IClone, Drop {
pub mut:
	state      arc.Arc[x11window.StateCell]
	callbacks  arc.Arc[x11window.CallbackCell]
	connection arc.Arc[x11window.Resource]
pub:
	window_id u32
mut:
	released bool
}

pub fn (owner &WindowPtr) clone() WindowPtr {
	return WindowPtr{ state: owner.state.clone(), callbacks: owner.callbacks.clone(), connection: owner.connection.clone(), window_id: owner.window_id }
}

@[markused]
fn (mut owner WindowPtr) drop() {
	if owner.released { return }
	owner.released = true
	owner.state.drop()
	owner.callbacks.drop()
	owner.connection.drop()
}

pub struct X11Window implements Owned, Drop {
mut:
	owners   []WindowPtr
	released bool
}

fn (window &'a X11Window) inner['a]() &'a WindowPtr { return &window.owners[0] }

pub fn (window &X11Window) state_ptr() WindowPtr { return window.inner().clone() }

@[markused]
fn (mut window X11Window) drop() {
	if window.released { return }
	window.released = true
	if window.owners.len > 0 {
		owner := window.owners.pop()
		shutdown_window(&owner)
		drop_owned(owner)
	}
	unsafe { window.owners.free() }
}

pub struct CloseJob implements Owned {
pub:
	owner WindowPtr
}

pub fn run_close_job(job CloseJob) {
	defer { drop_owned(job) }
	job.owner.close()
}

fn take_renderer(mut renderers []arc.Arc[x11window.Renderer]) arc.Arc[x11window.Renderer] {
	return renderers.pop()
}

fn drain_renderers(mut renderers []arc.Arc[x11window.Renderer]) []arc.Arc[x11window.Renderer] {
	mut result := []arc.Arc[x11window.Renderer]{}
	for renderers.len > 0 { result << take_renderer(mut renderers) }
	return result
}

fn renderer_for(owner &WindowPtr) []arc.Arc[x11window.Renderer] {
	guard := owner.state.get().borrow_mut()
	mut result := []arc.Arc[x11window.Renderer]{}
	if guard.data.renderers.len > 0 { result << guard.data.renderers[0].clone() }
	drop_owned(guard)
	return result
}

fn shutdown_window(owner &WindowPtr) {
	mut guard := owner.state.get().borrow_mut()
	mut parents := []WindowPtr{}
	if guard.data.parents.len > 0 { parents << guard.data.parents[0].clone() }
	// The renderer's GPU objects use the X connection, and a display mode switch closes the
	// connection once no window is left in the client's window map, so both go now.
	renderers := drain_renderers(mut guard.data.renderers)
	client := guard.data.client.clone()
	executor := guard.data.executor.clone()
	drop_owned(guard)
	if parents.len > 0 {
		mut parent := parents[0].state.get().borrow_mut()
		parent.data.children.delete(owner.window_id)
		drop_owned(parent)
	}
	drop_owned(parents)
	drop_owned(renderers)
	host := owner.state.get().host
	if _ := destroy_window(&host, &owner.connection, owner.window_id) {
	} else {
		host.log_message(.error, err.msg())
	}
	if live_client := client.upgrade() {
		host.client_drop_window(&live_client, owner.window_id)
		drop_owned(live_client)
	}
	drop_owned(client)
	if task := host.enqueue_close(&executor, CloseJob{ owner: owner.clone() }) {
		host.detach(task)
	} else {
		host.log_message(.error, err.msg())
	}
	drop_owned(executor)
}

fn destroy_window(host &Host, connection &arc.Arc[x11window.Resource], window u32) !bool {
	check_reply(host, connection, 'X11 DestroyWindow failure.', XRequest{ kind: .destroy_window, window: window })!
	xcb_flush(host, connection)
	return true
}

pub fn (window &'a X11Window) window_handle['a]() !WindowHandle['a] {
	owner := window.inner()
	if owner.window_id == 0 { return error('window handle unavailable') }
	return WindowHandle{ connection: owner.connection.get(), window_id: owner.window_id }
}

pub fn (window &'a X11Window) display_handle['a]() !DisplayHandle['a] {
	owner := window.inner()
	if owner.connection.get().raw_pointer == 0 { return error('display handle unavailable') }
	guard := owner.state.get().borrow_mut()
	screen_id := i32(guard.data.display.value.get().id)
	drop_owned(guard)
	return DisplayHandle{ connection: owner.connection.get(), screen_id: screen_id }
}
