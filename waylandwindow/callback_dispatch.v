// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub fn (window &WaylandWindow) on_request_frame[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.request_frame = [RequestFrameCallback(callback)]
}

pub fn (window &WaylandWindow) on_input[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.input = [InputCallback(callback)]
}

pub fn (window &WaylandWindow) on_active_status_change[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.active_status_change = [BoolCallback(callback)]
}

pub fn (window &WaylandWindow) on_visibility_change[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.visibility_change = [VisibilityCallback(callback)]
}

pub fn (window &WaylandWindow) on_hover_status_change[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.hover_status_change = [BoolCallback(callback)]
}

pub fn (window &WaylandWindow) on_resize[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.resize = [ResizeCallback(callback)]
}

pub fn (window &WaylandWindow) on_moved[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.moved = [VoidCallback(callback)]
}

pub fn (window &WaylandWindow) on_display_changed[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.display_changed = [VoidCallback(callback)]
}

pub fn (window &WaylandWindow) on_should_close[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.should_close = [ShouldCloseCallback(callback)]
}

pub fn (window &WaylandWindow) on_close[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.close = [CloseCallback(callback)]
}

pub fn (window &WaylandWindow) on_appearance_changed[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.appearance_changed = [VoidCallback(callback)]
}

pub fn (window &WaylandWindow) on_button_layout_changed[C](callback C) {
	mut guard := window.owner.callbacks.write()
	defer { guard.drop() }
	mut callbacks := unsafe { guard.get() }
	callbacks.button_layout_changed = [VoidCallback(callback)]
}

pub fn (_ &WaylandWindow) on_hit_test_window_control[C](callback C) { release_owned[C](callback) }

fn (owner &WaylandWindowStatePtr) invoke_moved() {
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.moved.len == 0 {
		guard.drop()
		return
	}
	mut callback := callbacks.moved.pop()
	callbacks.moved = []VoidCallback{}
	guard.drop()
	callback.call()
	mut next := owner.callbacks.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	current.moved = [callback]
}

fn (owner &WaylandWindowStatePtr) invoke_display_changed() {
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.display_changed.len == 0 {
		guard.drop()
		return
	}
	mut callback := callbacks.display_changed.pop()
	callbacks.display_changed = []VoidCallback{}
	guard.drop()
	callback.call()
	mut next := owner.callbacks.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	current.display_changed = [callback]
}

fn (owner &WaylandWindowStatePtr) invoke_appearance_changed() {
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.appearance_changed.len == 0 {
		guard.drop()
		return
	}
	mut callback := callbacks.appearance_changed.pop()
	callbacks.appearance_changed = []VoidCallback{}
	guard.drop()
	callback.call()
	mut next := owner.callbacks.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	current.appearance_changed = [callback]
}

fn (owner &WaylandWindowStatePtr) invoke_button_layout_changed() {
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.button_layout_changed.len == 0 {
		guard.drop()
		return
	}
	mut callback := callbacks.button_layout_changed.pop()
	callbacks.button_layout_changed = []VoidCallback{}
	guard.drop()
	callback.call()
	mut next := owner.callbacks.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	current.button_layout_changed = [callback]
}

fn (owner &WaylandWindowStatePtr) invoke_active_status_change(value bool) {
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.active_status_change.len == 0 {
		guard.drop()
		return
	}
	mut callback := callbacks.active_status_change.pop()
	callbacks.active_status_change = []BoolCallback{}
	guard.drop()
	callback.call(value)
	mut next := owner.callbacks.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	current.active_status_change = [callback]
}

fn (owner &WaylandWindowStatePtr) invoke_visibility_change(value Visibility) {
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.visibility_change.len == 0 {
		guard.drop()
		return
	}
	mut callback := callbacks.visibility_change.pop()
	callbacks.visibility_change = []VisibilityCallback{}
	guard.drop()
	callback.call(value)
	mut next := owner.callbacks.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	current.visibility_change = [callback]
}

fn (owner &WaylandWindowStatePtr) invoke_hover_status_change(value bool) {
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.hover_status_change.len == 0 {
		guard.drop()
		return
	}
	mut callback := callbacks.hover_status_change.pop()
	callbacks.hover_status_change = []BoolCallback{}
	guard.drop()
	callback.call(value)
	mut next := owner.callbacks.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	current.hover_status_change = [callback]
}

fn (owner &WaylandWindowStatePtr) invoke_resize(size Size, scale f32) {
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.resize.len == 0 {
		guard.drop()
		return
	}
	mut callback := callbacks.resize.pop()
	callbacks.resize = []ResizeCallback{}
	guard.drop()
	callback.call(size, scale)
	mut next := owner.callbacks.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	current.resize = [callback]
}
