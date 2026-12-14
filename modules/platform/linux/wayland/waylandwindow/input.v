// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

fn (owner &WaylandWindowStatePtr) take_handler() ?InputHandlerOwner {
	mut guard := owner.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.input_handler.len == 0 { return none }
	value := state.input_handler.pop()
	state.input_handler = []InputHandlerOwner{}
	return value
}

fn (owner &WaylandWindowStatePtr) put_handler(handler InputHandlerOwner) {
	mut guard := owner.state.write()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.input_handler = [handler]
}

fn (owner &WaylandWindowStatePtr) update_ime_enabled() {
	mut guard := owner.state.read()
	if !guard.get().active {
		guard.drop()
		return
	}
	mut client := guard.get().client.require()
	guard.drop()
	mut enabled := false
	if mut handler := owner.take_handler() {
		enabled = handler.values[0].query_accepts_text_input()
		owner.put_handler(handler)
	}
	defer { client.drop() }
	if current := client.get().ime_enabled() {
		if current == enabled { return }
	}
	if enabled { client.get().enable_ime() } else { client.get().disable_ime() }
}

pub fn (owner &WaylandWindowStatePtr) handle_ime(input ImeInput) {
	defer { release_owned(input) }
	if owner.is_blocked() { return }
	if mut handler := owner.take_handler() {
		match input.kind {
			.insert_text { handler.values[0].replace_text_in_range(none, &input.text) }
			.set_marked_text {
				handler.values[0].replace_and_mark_text_in_range(none, &input.text, none)
			}
			.unmark_text { handler.values[0].unmark_text() }
			.delete_text {
				if range := handler.values[0].marked_text_range() {
					empty := ''
					handler.values[0].replace_text_in_range(range, &empty)
				}
			}
		}
		owner.put_handler(handler)
	}
}

pub fn (owner &WaylandWindowStatePtr) get_ime_area() ?Bounds {
	if mut handler := owner.take_handler() {
		bounds := handler.values[0].ime_candidate_bounds()
		owner.put_handler(handler)
		return bounds
	}
	return none
}

pub fn (owner &WaylandWindowStatePtr) handle_input(input PlatformInput) {
	defer { release_owned(input) }
	if owner.is_blocked() { return }
	mut guard := owner.callbacks.write()
	mut callbacks := unsafe { guard.get() }
	if callbacks.input.len > 0 {
		mut callback := callbacks.input.pop()
		callbacks.input = []InputCallback{}
		guard.drop()
		result := callback.call(input.clone())
		mut next := owner.callbacks.write()
		mut current := unsafe { next.get() }
		current.input = [callback]
		next.drop()
		if !result.propagate { return }
	} else {
		guard.drop()
	}
	if input.kind == .key_down && input.modifiers.shift_only() {
		if text := input.key_char {
			if mut handler := owner.take_handler() {
				handler.values[0].replace_text_in_range(none, &text)
				owner.put_handler(handler)
			}
		}
	}
}

pub fn (owner &WaylandWindowStatePtr) set_focused(focus bool) {
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	state.active = focus
	guard.drop()
	owner.invoke_active_status_change(focus)
	mut next := owner.state.write()
	defer { next.drop() }
	mut current := unsafe { next.get() }
	if current.accesskit_adapter.len > 0 {
		current.accesskit_adapter[0].values[0].update_window_focus_state(focus)
	}
}

pub fn (owner &WaylandWindowStatePtr) set_hovered(focus bool) {
	owner.invoke_hover_status_change(focus)
}

fn (owner &WaylandWindowStatePtr) report_display_changed() { owner.invoke_display_changed() }

fn (owner &WaylandWindowStatePtr) report_visibility(visibility Visibility) {
	owner.invoke_visibility_change(visibility)
}

pub fn (mut owner WaylandWindowStatePtr) set_appearance(appearance Appearance) {
	mut guard := owner.state.write()
	mut state := unsafe { guard.get() }
	state.appearance = appearance
	guard.drop()
	owner.invoke_appearance_changed()
}

pub fn (owner &WaylandWindowStatePtr) set_button_layout() { owner.invoke_button_layout_changed() }

pub fn (owner &WaylandWindowStatePtr) close() {
	mut guard := owner.state.read()
	mut clients := []ClientOwner{}
	if value := guard.get().client.upgrade() { clients << value }
	children := guard.get().children.keys()
	guard.drop()
	if clients.len > 0 {
		for id in children {
			if mut child := clients[0].get().window(id) {
				child.close()
				child.drop()
			}
		}
	}
	release_owned(clients)
	release_owned(children)
	mut callbacks_guard := owner.callbacks.write()
	defer { callbacks_guard.drop() }
	mut callbacks := unsafe { callbacks_guard.get() }
	if callbacks.close.len > 0 {
		mut callback := callbacks.close.pop()
		callbacks.close = []CloseCallback{}
		callback.call()
		release_owned[CloseCallback](callback)
	}
}
