// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

import sync.arc

pub enum CallbackKind {
	request_frame
	input
	active
	visibility
	hovered
	resize
	moved
	should_close
	close
	appearance
	button_layout
	activation
	action
	deactivation
}

pub struct CallbackEvent implements Owned {
pub:
	kind         CallbackKind
	frame        FrameOptions
	inputs       []Input
	flag         bool
	visibility   Visibility
	size         Size
	scale_factor f32
	actions      []ActionRequest
}

pub struct CallbackReply implements Owned {
pub:
	propagate    bool = true
	should_close bool = true
pub mut:
	trees []TreeUpdate
}

pub struct Callback implements Owned {
pub:
	native Resource
	call   fn (&Resource, CallbackEvent) CallbackReply = empty_callback
}

fn empty_callback(_ &Resource, event CallbackEvent) CallbackReply {
	drop_owned(event)
	return CallbackReply{}
}

struct CallbackSlot implements Owned {
mut:
	values []Callback
}

pub struct CallbackCell implements Owned {
mut:
	mutex NativeMutex
	slots []CallbackSlot
}

struct CallbackGuard['a] implements Owned, Drop {
mut:
	cell   &'a CallbackCell
	locked bool = true
}

fn new_callbacks() arc.Arc[x11window.CallbackCell] {
	owner := arc.new(CallbackCell{ slots: []CallbackSlot{len: 11} })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return owner
}

fn (cell &'a CallbackCell) borrow_mut['a]() CallbackGuard['a] {
	mut value := unsafe { cell }
	value.mutex.value.lock()
	return CallbackGuard{ cell: value }
}

@[markused]
fn (mut guard CallbackGuard) drop() {
	if guard.locked {
		guard.cell.mutex.value.unlock()
		guard.locked = false
	}
}

fn pop_callback(mut values []Callback) Callback { return values.pop() }

fn take_callbacks(owner &WindowPtr, kind CallbackKind) []Callback {
	mut guard := owner.callbacks.get().borrow_mut()
	mut result := []Callback{}
	if guard.cell.slots[int(kind)].values.len > 0 {
		result << pop_callback(mut guard.cell.slots[int(kind)].values)
	}
	drop_owned(guard)
	return result
}

fn set_callback(owner &WindowPtr, kind CallbackKind, callback Callback) {
	mut old := []Callback{}
	mut guard := owner.callbacks.get().borrow_mut()
	if guard.cell.slots[int(kind)].values.len > 0 {
		old << pop_callback(mut guard.cell.slots[int(kind)].values)
	}
	guard.cell.slots[int(kind)].values << callback
	drop_owned(guard)
	drop_owned(old)
}

fn restore_callbacks(owner &WindowPtr, kind CallbackKind, mut callbacks []Callback) {
	if callbacks.len > 0 { set_callback(owner, kind, pop_callback(mut callbacks)) }
}

fn invoke_callback(owner &WindowPtr, kind CallbackKind, event CallbackEvent, restore bool) CallbackReply {
	mut callbacks := take_callbacks(owner, kind)
	if callbacks.len == 0 {
		drop_owned(callbacks)
		drop_owned(event)
		return CallbackReply{}
	}
	result := callbacks[0].call(&callbacks[0].native, event)
	if restore { restore_callbacks(owner, kind, mut callbacks) }
	drop_owned(callbacks)
	return result
}

fn notify_callback(owner &WindowPtr, kind CallbackKind, event CallbackEvent) {
	reply := invoke_callback(owner, kind, event, true)
	drop_owned(reply)
}

pub fn (owner &WindowPtr) should_close() bool {
	reply := invoke_callback(owner, .should_close, CallbackEvent{ kind: .should_close }, true)
	result := reply.should_close
	drop_owned(reply)
	return result
}

pub fn (owner &WindowPtr) add_child(child u32) {
	mut guard := owner.state.get().borrow_mut()
	guard.data.children[child] = true
	drop_owned(guard)
}

pub fn (owner &WindowPtr) is_blocked() bool {
	guard := owner.state.get().borrow_mut()
	blocked := guard.data.children.len > 0
	drop_owned(guard)
	return blocked
}

pub fn (owner &WindowPtr) close() {
	guard := owner.state.get().borrow_mut()
	client := guard.data.client.clone()
	children := guard.data.children.keys()
	drop_owned(guard)
	if live := client.upgrade() {
		for child in children {
			lookup := owner.state.get().host.client_get_window(&live, child)
			if lookup.windows.len > 0 { lookup.windows[0].close() }
			drop_owned(lookup)
		}
		drop_owned(live)
	}
	drop_owned(client)
	drop_owned(children)
	reply := invoke_callback(owner, .close, CallbackEvent{ kind: .close }, false)
	drop_owned(reply)
}

pub fn (owner &WindowPtr) refresh(options FrameOptions) {
	mut callbacks := take_callbacks(owner, .request_frame)
	if callbacks.len == 0 {
		drop_owned(callbacks)
		return
	}
	// Expose events can present a frame before the refresh timer runs,
	// so every frame request must rebuild stale atlas references after recovery.
	mut guard := owner.state.get().borrow_mut()
	force_render := options.force_render || guard.data.force_render_after_recovery
	guard.data.force_render_after_recovery = false
	drop_owned(guard)
	reply := callbacks[0].call(&callbacks[0].native, CallbackEvent{ kind: .request_frame, frame: FrameOptions{ force_render: force_render } })
	drop_owned(reply)
	restore_callbacks(owner, .request_frame, mut callbacks)
	drop_owned(callbacks)
}

pub fn (owner &WindowPtr) handle_input(input Input) {
	defer { drop_owned(input) }
	if owner.is_blocked() { return }
	reply := invoke_callback(owner, .input, CallbackEvent{ kind: .input, inputs: [input.clone()] }, true)
	propagate := reply.propagate
	drop_owned(reply)
	if !propagate { return }
	if input.kind == .key_down {
		// only allow shift modifier when inserting text
		if input.modifiers.bits & ~shift_modifier == 0 {
			mut handlers := take_handlers(owner)
			if handlers.len > 0 && input.key_char.len > 0 {
				owner.state.get().host.input(&handlers[0].native, InputRequest{ kind: .replace_text, text: input.key_char[0].clone() })
			}
			restore_handlers(owner, mut handlers)
			drop_owned(handlers)
		}
	}
}

fn pop_handler(mut handlers []InputHandler) InputHandler { return handlers.pop() }

fn take_handlers(owner &WindowPtr) []InputHandler {
	mut guard := owner.state.get().borrow_mut()
	mut result := []InputHandler{}
	if guard.data.input_handlers.len > 0 { result << pop_handler(mut guard.data.input_handlers) }
	drop_owned(guard)
	return result
}

fn restore_handlers(owner &WindowPtr, mut handlers []InputHandler) {
	if handlers.len == 0 { return }
	handler := pop_handler(mut handlers)
	mut guard := owner.state.get().borrow_mut()
	mut replaced := []InputHandler{}
	if guard.data.input_handlers.len > 0 { replaced << pop_handler(mut guard.data.input_handlers) }
	guard.data.input_handlers << handler
	drop_owned(guard)
	drop_owned(replaced)
}

fn perform_ime(owner &WindowPtr, request InputRequest) {
	if owner.is_blocked() {
		drop_owned(request)
		return
	}
	mut handlers := take_handlers(owner)
	if handlers.len > 0 {
		owner.state.get().host.input(&handlers[0].native, request)
	} else {
		drop_owned(request)
	}
	restore_handlers(owner, mut handlers)
	drop_owned(handlers)
}

pub fn (owner &WindowPtr) handle_ime_commit(text string) {
	perform_ime(owner, InputRequest{ kind: .replace_text, text: text })
}

pub fn (owner &WindowPtr) handle_ime_preedit(text string) {
	perform_ime(owner, InputRequest{ kind: .replace_and_mark, text: text })
}

pub fn (owner &WindowPtr) handle_ime_unmark() { perform_ime(owner, InputRequest{ kind: .unmark }) }

pub fn (owner &WindowPtr) handle_ime_delete() {
	if owner.is_blocked() { return }
	mut handlers := take_handlers(owner)
	if handlers.len > 0 {
		reply := owner.state.get().host.input(&handlers[0].native, InputRequest{ kind: .marked_range })
		if range := reply.range {
			owner.state.get().host.input(&handlers[0].native, InputRequest{ kind: .replace_text, range: range })
		}
	}
	restore_handlers(owner, mut handlers)
	drop_owned(handlers)
}

pub fn (owner &WindowPtr) get_ime_area() ?Bounds {
	guard := owner.state.get().borrow_mut()
	scale := guard.data.scale_factor
	drop_owned(guard)
	mut handlers := take_handlers(owner)
	mut result := ?Bounds(none)
	if handlers.len > 0 {
		selection := owner.state.get().host.input(&handlers[0].native, InputRequest{ kind: .selected_range, ignore_disabled_input: true })
		if range := selection.range {
			reply := owner.state.get().host.input(&handlers[0].native, InputRequest{ kind: .bounds_for_range, range: range })
			if bounds := reply.bounds { result = scaled_bounds(bounds, scale) }
		}
	}
	restore_handlers(owner, mut handlers)
	drop_owned(handlers)
	return result
}

pub fn (owner &WindowPtr) notify_resize() {
	guard := owner.state.get().borrow_mut()
	size := guard.data.content_size()
	scale := guard.data.scale_factor
	drop_owned(guard)
	notify_callback(owner, .resize, CallbackEvent{ kind: .resize, size: size, scale_factor: scale })
}

pub fn (owner &WindowPtr) set_active(focus bool) {
	notify_callback(owner, .active, CallbackEvent{ kind: .active, flag: focus })
	adapters := accessibility_for(owner)
	if adapters.len > 0 { owner.state.get().host.a11y_focus(adapters[0].get(), focus) }
	drop_owned(adapters)
}

pub fn (owner &WindowPtr) set_hovered(focus bool) {
	notify_callback(owner, .hovered, CallbackEvent{ kind: .hovered, flag: focus })
}

pub fn (owner &WindowPtr) set_visibility(visibility Visibility) {
	mut guard := owner.state.get().borrow_mut()
	previous := guard.data.visibility
	guard.data.visibility = visibility
	drop_owned(guard)
	if previous == visibility { return }
	notify_callback(owner, .visibility, CallbackEvent{ kind: .visibility, visibility: visibility })
}

pub fn (owner &WindowPtr) set_appearance(appearance Appearance) {
	mut guard := owner.state.get().borrow_mut()
	guard.data.appearance = appearance
	drop_owned(guard)
	owner.update_transparency()
	mut again := owner.state.get().borrow_mut()
	again.data.appearance = appearance
	drop_owned(again)
	notify_callback(owner, .appearance, CallbackEvent{ kind: .appearance })
}

pub fn (owner &WindowPtr) set_button_layout() {
	notify_callback(owner, .button_layout, CallbackEvent{ kind: .button_layout })
}

pub struct ActivationHandler implements Owned {
pub:
	callback Callback
}

pub struct ActionHandler implements Owned {
pub:
	callback Callback
}

pub struct DeactivationHandler implements Owned {
pub:
	callback Callback
}

pub struct A11yHandlers implements Owned {
pub:
	activation   ActivationHandler
	action       ActionHandler
	deactivation DeactivationHandler
}

fn pop_tree(mut trees []TreeUpdate) TreeUpdate { return trees.pop() }

pub fn (handler &ActivationHandler) request_initial_tree() []TreeUpdate {
	mut reply := handler.callback.call(&handler.callback.native, CallbackEvent{ kind: .activation })
	mut result := []TreeUpdate{}
	for reply.trees.len > 0 { result << pop_tree(mut reply.trees) }
	result.reverse_in_place()
	drop_owned(reply)
	return result
}

pub fn (handler &ActionHandler) do_action(request ActionRequest) {
	reply := handler.callback.call(&handler.callback.native, CallbackEvent{ kind: .action, actions: [request] })
	drop_owned(reply)
}

pub fn (handler &DeactivationHandler) deactivate_accessibility() {
	reply := handler.callback.call(&handler.callback.native, CallbackEvent{ kind: .deactivation })
	drop_owned(reply)
}
