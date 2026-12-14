// SPDX-License-Identifier: GPL-3.0-or-later
module waylandwindow

pub interface RequestFrameCallback {
mut:
	call(options RequestFrameOptions)
}

pub interface InputCallback {
mut:
	call(input PlatformInput) DispatchResult
}

pub interface BoolCallback {
mut:
	call(value bool)
}

pub interface VisibilityCallback {
mut:
	call(value Visibility)
}

pub interface ResizeCallback {
mut:
	call(size Size, scale f32)
}

pub interface VoidCallback {
mut:
	call()
}

pub interface ShouldCloseCallback {
mut:
	call() bool
}

pub interface CloseCallback {
mut:
	call()
}

pub interface HitTestCallback {
mut:
	call() ?WindowControlArea
}

pub interface ActivationCallback {
	call() ?TreeUpdate
}

pub interface ActionCallback {
	call(request ActionRequest)
}

pub interface DeactivationCallback {
	call()
}

pub struct Callbacks implements Owned, Drop {
mut:
	request_frame         []RequestFrameCallback
	input                 []InputCallback
	active_status_change  []BoolCallback
	visibility_change     []VisibilityCallback
	hover_status_change   []BoolCallback
	resize                []ResizeCallback
	moved                 []VoidCallback
	display_changed       []VoidCallback
	should_close          []ShouldCloseCallback
	close                 []CloseCallback
	appearance_changed    []VoidCallback
	button_layout_changed []VoidCallback
}

@[markused]
pub fn (mut callbacks Callbacks) drop() {
	callbacks.request_frame = []RequestFrameCallback{}
	callbacks.input = []InputCallback{}
	callbacks.active_status_change = []BoolCallback{}
	callbacks.visibility_change = []VisibilityCallback{}
	callbacks.hover_status_change = []BoolCallback{}
	callbacks.resize = []ResizeCallback{}
	callbacks.moved = []VoidCallback{}
	callbacks.display_changed = []VoidCallback{}
	callbacks.should_close = []ShouldCloseCallback{}
	callbacks.close = []CloseCallback{}
	callbacks.appearance_changed = []VoidCallback{}
	callbacks.button_layout_changed = []VoidCallback{}
}

pub struct TrivialActivationHandler implements Owned, Drop {
mut:
	callbacks []ActivationCallback
}

pub fn activation_handler[C](value C) TrivialActivationHandler {
	return TrivialActivationHandler{ callbacks: [ActivationCallback(value)] }
}

pub fn (mut value TrivialActivationHandler) request_initial_tree() ?TreeUpdate {
	return value.callbacks[0].call()
}

@[markused]
pub fn (mut value TrivialActivationHandler) drop() { value.callbacks = []ActivationCallback{} }

pub struct TrivialActionHandler implements Owned, Drop {
mut:
	callbacks []ActionCallback
}

pub fn action_handler[C](value C) TrivialActionHandler {
	return TrivialActionHandler{ callbacks: [ActionCallback(value)] }
}

pub fn (mut value TrivialActionHandler) do_action(request ActionRequest) {
	value.callbacks[0].call(request)
}

@[markused]
pub fn (mut value TrivialActionHandler) drop() { value.callbacks = []ActionCallback{} }

pub struct TrivialDeactivationHandler implements Owned, Drop {
mut:
	callbacks []DeactivationCallback
}

pub fn deactivation_handler[C](value C) TrivialDeactivationHandler {
	return TrivialDeactivationHandler{ callbacks: [DeactivationCallback(value)] }
}

pub fn (mut value TrivialDeactivationHandler) deactivate_accessibility() {
	value.callbacks[0].call()
}

@[markused]
pub fn (mut value TrivialDeactivationHandler) drop() { value.callbacks = []DeactivationCallback{} }

pub struct A11yCallbacks implements Owned {
pub:
	activation   TrivialActivationHandler
	action       TrivialActionHandler
	deactivation TrivialDeactivationHandler
}
