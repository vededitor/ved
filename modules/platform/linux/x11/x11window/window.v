// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

import sync.arc

pub fn (window &X11Window) bounds() Bounds {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.bounds
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) is_maximized() bool {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.is_maximized()
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) scale_factor() f32 {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.scale_factor
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) appearance() Appearance {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.appearance
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) is_active() bool {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.active
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) visibility() Visibility {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.visibility
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) is_hovered() bool {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.hovered
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) background_appearance() BackgroundAppearance {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.background
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) is_fullscreen() bool {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.fullscreen
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) on_request_frame(callback Callback) {
	set_callback(window.inner(), .request_frame, callback)
}

pub fn (window &X11Window) on_input(callback Callback) {
	set_callback(window.inner(), .input, callback)
}

pub fn (window &X11Window) on_active_status_change(callback Callback) {
	set_callback(window.inner(), .active, callback)
}

pub fn (window &X11Window) on_visibility_change(callback Callback) {
	set_callback(window.inner(), .visibility, callback)
}

pub fn (window &X11Window) on_hover_status_change(callback Callback) {
	set_callback(window.inner(), .hovered, callback)
}

pub fn (window &X11Window) on_resize(callback Callback) {
	set_callback(window.inner(), .resize, callback)
}

pub fn (window &X11Window) on_moved(callback Callback) {
	set_callback(window.inner(), .moved, callback)
}

pub fn (window &X11Window) on_should_close(callback Callback) {
	set_callback(window.inner(), .should_close, callback)
}

pub fn (window &X11Window) on_close(callback Callback) {
	set_callback(window.inner(), .close, callback)
}

pub fn (window &X11Window) on_appearance_changed(callback Callback) {
	set_callback(window.inner(), .appearance, callback)
}

pub fn (window &X11Window) on_button_layout_changed(callback Callback) {
	set_callback(window.inner(), .button_layout, callback)
}

pub fn (window &X11Window) window_bounds() WindowBounds {
	guard := window.inner().state.get().borrow_mut()
	result := WindowBounds{ maximized: guard.data.is_maximized(), bounds: guard.data.bounds }
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) inner_window_bounds() WindowBounds {
	guard := window.inner().state.get().borrow_mut()
	if guard.data.is_maximized() {
		result := WindowBounds{ maximized: true, bounds: guard.data.bounds }
		drop_owned(guard)
		return result
	}
	bounds := guard.data.bounds
	scale := guard.data.scale_factor
	insets := guard.data.last_insets
	drop_owned(guard)
	left := f32(insets[0]) / scale
	right := f32(insets[1]) / scale
	top := f32(insets[2]) / scale
	bottom := f32(insets[3]) / scale
	return WindowBounds{ bounds: Bounds{ origin: Point{ x: bounds.origin.x + left, y: bounds.origin.y + top }, size: Size{ width: bounds.size.width - (left + right), height: bounds.size.height - (top + bottom) } } }
}

pub fn (window &X11Window) content_size() Size {
	// After the wgpu migration, X11WindowState::content_size() returns logical pixels
	// (bounds.size is already divided by scale_factor in set_bounds), so no further
	// division is needed here. This matches the Wayland implementation.
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.content_size()
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) resize(size Size) {
	owner := window.inner()
	scale := window.scale_factor()
	physical := device_bounds(Bounds{ size: size }, scale)
	width := u32(physical.size.width)
	height := u32(physical.size.height)
	log_check(&owner.state.get().host, &owner.connection, 'X11 ConfigureWindow failed. width: ${width}, height: ${height}', XRequest{ kind: .configure_window, window: owner.window_id, configure: Configure{ width: width, height: height } })
	xcb_flush(&owner.state.get().host, &owner.connection)
}

pub fn (window &X11Window) display() ?arc.Arc[x11window.Display] {
	guard := window.inner().state.get().borrow_mut()
	result := guard.data.display.value.clone()
	drop_owned(guard)
	return result
}

pub fn (window &X11Window) mouse_position() Point {
	owner := window.inner()
	reply := get_reply(&owner.state.get().host, &owner.connection, 'X11 QueryPointer failed.', XRequest{ kind: .query_pointer, window: owner.window_id }) or {
		owner.state.get().host.log_message(.error, err.msg())
		return Point{}
	}
	scale := window.scale_factor()
	result := Point{ x: f32(reply.pointer.win_x) / scale, y: f32(reply.pointer.win_y) / scale }
	drop_owned(reply)
	return result
}

fn client_snapshot_for(owner &WindowPtr) ClientSnapshot {
	guard := owner.state.get().borrow_mut()
	client := guard.data.client.clone()
	drop_owned(guard)
	defer { drop_owned(client) }
	if strong := client.upgrade() {
		result := owner.state.get().host.client_snapshot(&strong)
		drop_owned(strong)
		return result
	}
	return ClientSnapshot{}
}

pub fn (window &X11Window) modifiers() Modifiers {
	return client_snapshot_for(window.inner()).modifiers
}

pub fn (window &X11Window) capslock() bool { return client_snapshot_for(window.inner()).capslock }

pub fn (window &X11Window) set_input_handler(handler InputHandler) {
	mut handlers := [handler]
	restore_handlers(window.inner(), mut handlers)
	drop_owned(handlers)
}

pub fn (window &X11Window) take_input_handler() []InputHandler {
	return take_handlers(window.inner())
}

pub fn (window &X11Window) prompt(_ PromptLevel, _ &string, _ ?&string, _ &[]PromptButton) []Resource {
	return []Resource{}
}

fn unchecked_request(owner &WindowPtr, message XRequest, log_failure bool) {
	outcome := owner.state.get().host.request(&owner.connection, message)
	if log_failure {
		for i := 0; i < outcome.failures.len; i++ {
			owner.state.get().host.log_message(.error, outcome.failures[i].detail.clone())
		}
	}
	drop_owned(outcome)
}

pub fn (window &X11Window) activate() {
	owner := window.inner()
	state := owner.state.get().borrow_mut()
	root := state.data.root_window
	atom := state.data.atoms.get(.net_active_window)
	drop_owned(state)
	unchecked_request(owner, XRequest{
		kind:       .send_event
		root:       root
		event_mask: root_event_mask
		message:    ClientMessage{
			window: owner.window_id
			atom:   atom
			data:   [
				u32(1),
				0,
				0,
				0,
				0,
			]!
		}
	}, true)
	xcb_flush(&owner.state.get().host, &owner.connection)
}

pub fn (window &X11Window) request_attention() {
	if window.is_active() { return }
	owner := window.inner()
	set_wm_hints_urgency(&owner.state.get().host, &owner.connection, owner.window_id, true)
}

pub fn (window &X11Window) set_title(title &string) {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	atoms := guard.data.atoms
	drop_owned(guard)
	change_property8(&owner.state.get().host, &owner.connection, owner.window_id, atoms.get(.wm_name), atoms.get(.string), title.bytes(), 'X11 ChangeProperty8 on WM_NAME failed.') or { owner.state.get().host.log_message(.error, err.msg()) }
	change_property8(&owner.state.get().host, &owner.connection, owner.window_id, atoms.get(.net_wm_name), atoms.get(.utf8_string), title.bytes(), 'X11 ChangeProperty8 on _NET_WM_NAME failed.') or { owner.state.get().host.log_message(.error, err.msg()) }
	xcb_flush(&owner.state.get().host, &owner.connection)
}

pub fn (window &X11Window) set_app_id(app_id &string) {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	atoms := guard.data.atoms
	drop_owned(guard)
	mut data := []u8{cap: app_id.len * 2 + 2}
	data << app_id.bytes() // instance https://unix.stackexchange.com/a/494170
	data << u8(0)
	data << app_id.bytes() // class
	data << u8(0)
	change_property8(&owner.state.get().host, &owner.connection, owner.window_id, atoms.get(.wm_class), atoms.get(.string), data, 'X11 ChangeProperty8 for WM_CLASS failed.') or { owner.state.get().host.log_message(.error, err.msg()) }
}

pub fn (window &X11Window) map_window() ! {
	owner := window.inner()
	check_reply(&owner.state.get().host, &owner.connection, 'X11 MapWindow failed.', XRequest{ kind: .map_window, window: owner.window_id })!
}

pub fn (window &X11Window) set_background_appearance(background BackgroundAppearance) {
	owner := window.inner()
	mut guard := owner.state.get().borrow_mut()
	guard.data.background = background
	drop_owned(guard)
	owner.update_transparency()
}

pub fn (window &X11Window) is_subpixel_rendering_supported() bool {
	snapshot := client_snapshot_for(window.inner())
	return snapshot.has_gpu && snapshot.dual_source_blending
}

pub fn (window &X11Window) minimize() {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	root := guard.data.root_window
	atom := guard.data.atoms.get(.wm_change_state)
	drop_owned(guard)
	log_check(&owner.state.get().host, &owner.connection, 'X11 SendEvent to minimize window failed.', XRequest{
		kind:       .send_event
		root:       root
		event_mask: root_event_mask
		message:    ClientMessage{
			window: owner.window_id
			atom:   atom
			data:   [
				u32(3),
				0,
				0,
				0,
				0,
			]!
		}
	})
}

pub fn (window &X11Window) zoom() {
	guard := window.inner().state.get().borrow_mut()
	atoms := guard.data.atoms
	drop_owned(guard)
	window.set_wm_hints('X11 SendEvent to maximize a window failed.', .toggle, atoms.get(.net_wm_state_maximized_vert), atoms.get(.net_wm_state_maximized_horz)) or { window.inner().state.get().host.log_message(.error, err.msg()) }
}

pub fn (window &X11Window) toggle_fullscreen() {
	guard := window.inner().state.get().borrow_mut()
	atom := guard.data.atoms.get(.net_wm_state_fullscreen)
	drop_owned(guard)
	window.set_wm_hints('X11 SendEvent to fullscreen a window failed.', .toggle, atom, 0) or { window.inner().state.get().host.log_message(.error, err.msg()) }
}

// A GPUI display on X11 is an X screen, which spans every monitor, and a
// window never changes screen.
pub fn (window &X11Window) on_display_changed(callback Callback) { drop_owned(callback) }

pub fn (window &X11Window) on_hit_test_window_control(callback Callback) { drop_owned(callback) }

pub fn (window &X11Window) show_window_menu(position Point) {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	root := guard.data.root_window
	atom := guard.data.atoms.get(.gtk_show_window_menu)
	drop_owned(guard)
	log_check(&owner.state.get().host, &owner.connection, 'X11 UngrabPointer failed.', XRequest{ kind: .ungrab_pointer })
	coords := window.get_root_position(position) or {
		owner.state.get().host.log_message(.error, err.msg())
		return
	}
	log_check(&owner.state.get().host, &owner.connection, 'X11 SendEvent to show window menu failed.', XRequest{
		kind:       .send_event
		root:       root
		event_mask: root_event_mask
		message:    ClientMessage{
			window: owner.window_id
			atom:   atom
			data:   [
				u32(xinput_all_device_groups),
				u32(coords.dst_x),
				u32(coords.dst_y),
				0,
				0,
			]!
		}
	})
}

pub fn (window &X11Window) start_window_move() {
	window.send_moveresize(8) or { window.inner().state.get().host.log_message(.error, err.msg()) }
}

pub fn (window &X11Window) start_window_resize(edge ResizeEdge) {
	window.send_moveresize(resize_edge_to_moveresize(edge)) or { window.inner().state.get().host.log_message(.error, err.msg()) }
}

pub fn (window &X11Window) update_ime_position(bounds Bounds) {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	client := guard.data.client.clone()
	drop_owned(guard)
	if strong := client.upgrade() {
		owner.state.get().host.client_ime_position(&strong, bounds)
		drop_owned(strong)
	}
	drop_owned(client)
}

pub fn (window &X11Window) play_system_bell() {
	// Volume 0% means don't increase or decrease from system volume
	unchecked_request(window.inner(), XRequest{ kind: .bell, volume: 0 }, false)
}
