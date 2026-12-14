// SPDX-License-Identifier: Apache-2.0
module ioswindow

import sync.arc

struct EnvironmentData {
mut:
	status_bar_style int
	current          []arc.Weak[PlatformState]
}

struct EnvironmentState implements Owned, Drop {
pub:
	api NativeApi
mut:
	native NativeHandle @[required]
	data   shared EnvironmentData
}

fn (mut state EnvironmentState) drop() {
	lock state.data {
		for state.data.current.len > 0 {
			mut current := state.data.current.pop()
			current.drop()
		}
		state.data.current = []arc.Weak[PlatformState]{}
	}
	state.native.drop()
}

pub struct IosEnvironment implements Owned, IClone, Drop {
mut:
	owner arc.Arc[EnvironmentState] @[required]
}

pub fn new_environment(runtime NativeHandle, api NativeApi) IosEnvironment {
	return IosEnvironment{ owner: arc.new(EnvironmentState{ native: runtime, api: api, data: EnvironmentData{} }) }
}

pub fn (environment &IosEnvironment) clone() IosEnvironment {
	return IosEnvironment{ owner: environment.owner.clone() }
}

pub fn (mut environment IosEnvironment) drop() { environment.owner.drop() }

struct PlatformData {
mut:
	windows []WindowReference
}

struct PlatformState implements Owned, Drop {
mut:
	environment arc.Arc[EnvironmentState] @[required]
	native      NativeHandle              @[required]
	data        shared PlatformData
}

fn (mut platform PlatformState) drop() {
	lock platform.data {
		for platform.data.windows.len > 0 {
			mut window := platform.data.windows.pop()
			window.drop()
		}
		platform.data.windows = []WindowReference{}
	}
	platform.native.drop()
	platform.environment.drop()
}

pub struct IosPlatform implements Owned, IClone, Drop {
mut:
	owner arc.Arc[PlatformState] @[required]
}

pub fn new_platform(environment &IosEnvironment, native NativeHandle) IosPlatform {
	return IosPlatform{ owner: arc.new(PlatformState{ environment: environment.owner.clone(), native: native, data: PlatformData{} }) }
}

pub fn (platform &IosPlatform) clone() IosPlatform {
	return IosPlatform{ owner: platform.owner.clone() }
}

pub fn (mut platform IosPlatform) drop() { platform.owner.drop() }

pub fn (environment &IosEnvironment) set_current_platform(platform &IosPlatform) {
	state := environment.owner.get()
	lock state.data {
		for state.data.current.len > 0 {
			mut current := state.data.current.pop()
			current.drop()
		}
		state.data.current << platform.owner.downgrade()
	}
}

pub fn (environment &IosEnvironment) clear_current_platform() {
	state := environment.owner.get()
	lock state.data {
		for state.data.current.len > 0 {
			mut current := state.data.current.pop()
			current.drop()
		}
	}
}

struct WindowIdentity {}

pub struct WindowReference implements Owned, IClone, Drop {
mut:
	references []arc.Weak[WindowState]
	identities []arc.Arc[WindowIdentity]
}

pub fn (reference &WindowReference) clone() WindowReference {
	mut refs := []arc.Weak[WindowState]{}
	mut identities := []arc.Arc[WindowIdentity]{}
	for i in 0 .. reference.references.len { refs << reference.references[i].clone() }
	for i in 0 .. reference.identities.len { identities << reference.identities[i].clone() }
	return WindowReference{ references: refs, identities: identities }
}

pub fn (mut reference WindowReference) drop() {
	for reference.references.len > 0 {
		mut item := reference.references.pop()
		item.drop()
	}
	for reference.identities.len > 0 {
		mut item := reference.identities.pop()
		item.drop()
	}
	reference.references = []arc.Weak[WindowState]{}
	reference.identities = []arc.Arc[WindowIdentity]{}
}

pub fn (reference &WindowReference) same(other &WindowReference) bool {
	if reference.identities.len == 0 || other.identities.len == 0 {
		return reference.identities.len == other.identities.len
	}
	return arc.ptr_eq(&reference.identities[0], &other.identities[0])
}

pub fn (reference &WindowReference) upgrade() ?WindowPin {
	if reference.references.len == 0 { return none }
	return WindowPin{ owner: reference.references[0].upgrade() or { return none } }
}

pub fn (reference &WindowReference) with_window[R](callback fn (&WindowPin) R) ?R {
	mut window := reference.upgrade() or { return none }
	defer { window.drop() }
	return callback(&window)
}

struct KeyboardDismissTouch implements Copy {
	id             u64
	start_position Point
}

struct WindowData {
mut:
	bounds                 Bounds
	scale_factor           f32
	force_next_frame       bool       = true
	visibility             Visibility = .visible
	display_id             u64
	keyboard_dismiss_touch ?KeyboardDismissTouch
	back_gesture_start     ?Point
	keyboard_height        f32
	mouse_position         Point
	modifiers              Modifiers
	observers              []NativeHandle
}

struct CallbackSlot {
mut:
	values     []Callback
	generation u64
}

struct CallbackData {
mut:
	slots              []CallbackSlot
	handlers           []InputHandler
	handler_generation u64
}

struct RendererData {
mut:
	renderers []NativeHandle
}

struct WindowState implements Owned, Drop {
mut:
	environment     arc.Arc[EnvironmentState] @[required]
	platform        arc.Weak[PlatformState]   @[required]
	identity        arc.Arc[WindowIdentity]   @[required]
	window          NativeHandle              @[required]
	view_controller NativeHandle              @[required]
	view            NativeHandle              @[required]
	text_input_view NativeHandle              @[required]
	data            shared WindowData
	callbacks       shared CallbackData
	renderer        shared RendererData
}

fn (mut state WindowState) drop() {
	lock state.callbacks {
		for mut slot in state.callbacks.slots {
			for slot.values.len > 0 {
				mut stored_callback := slot.values.pop()
				stored_callback.drop()
			}
			slot.values = []Callback{}
		}
		state.callbacks.slots = []CallbackSlot{}
		for state.callbacks.handlers.len > 0 {
			mut handler := state.callbacks.handlers.pop()
			handler.drop()
		}
		state.callbacks.handlers = []InputHandler{}
	}
	lock state.renderer {
		for state.renderer.renderers.len > 0 {
			mut renderer := state.renderer.renderers.pop()
			renderer.drop()
		}
		state.renderer.renderers = []NativeHandle{}
	}
	lock state.data {
		for state.data.observers.len > 0 {
			mut observer := state.data.observers.pop()
			observer.drop()
		}
		state.data.observers = []NativeHandle{}
	}
	state.text_input_view.drop()
	state.view.drop()
	state.view_controller.drop()
	state.window.drop()
	state.identity.drop()
	state.platform.drop()
	state.environment.drop()
}

pub struct WindowPin implements Owned, IClone, Drop {
mut:
	owner arc.Arc[WindowState] @[required]
}

pub fn (pin &WindowPin) clone() WindowPin { return WindowPin{ owner: pin.owner.clone() } }

pub fn (mut pin WindowPin) drop() { pin.owner.drop() }

pub fn (pin &WindowPin) downgrade() WindowReference {
	return WindowReference{ references: [pin.owner.downgrade()], identities: [pin.owner.get().identity.clone()] }
}

pub fn (pin &'a WindowPin) native_lease['a]() &'a NativeLease {
	return pin.owner.get().window.lease()
}

pub fn (pin &WindowPin) native_weak() NativeWeak { return pin.owner.get().window.downgrade() }

fn (pin &WindowPin) apply(object &NativeHandle, command NativeCommand) {
	state := pin.owner.get()
	env := state.environment.get()
	env.api.apply(&env.native, object, command, &[]NativeHandle{})
}

fn (pin &WindowPin) log(message string) {
	env := pin.owner.get().environment.get()
	env.api.log(&env.native, &message)
}

pub struct IosWindow implements Owned, Drop {
mut:
	states []WindowPin
	closed bool
}

pub fn (window &'a IosWindow) deref['a]() &'a WindowPin { return &window.states[0] }

pub fn (window &IosWindow) pin() WindowPin { return window.states[0].clone() }

pub fn (mut window IosWindow) drop() {
	if window.closed { return }
	window.closed = true
	if window.states.len > 0 {
		mut pin := window.states.pop()
		close_window(&pin)
		pin.drop()
	}
	window.states = []WindowPin{}
}

fn register_platform(platform &PlatformState, pin &WindowPin) {
	reference := pin.downgrade()
	lock platform.data {
		platform.data.windows << reference.clone()
	}
	env := platform.environment.get()
	env.api.register_window(&env.native, &platform.native, reference)
}

fn unregister_platform(platform &PlatformState, reference &WindowReference) {
	mut keep := []WindowReference{}
	lock platform.data {
		for platform.data.windows.len > 0 {
			mut item := platform.data.windows.pop_left()
			if item.same(reference) { item.drop() } else { keep << item }
		}
		platform.data.windows = keep
	}
	env := platform.environment.get()
	env.api.unregister_window(&env.native, &platform.native, reference)
}

fn close_window(pin &WindowPin) {
	state := pin.owner.get()
	env := state.environment.get()
	if mut platform := state.platform.upgrade() {
		mut reference := pin.downgrade()
		unregister_platform(platform.get(), &reference)
		reference.drop()
		platform.drop()
	}
	mut observers := NativeObjects{}
	lock state.data {
		for state.data.observers.len > 0 { observers.values << state.data.observers.pop_left() }
	}
	for observers.values.len > 0 {
		mut observer := observers.pop()
		env.api.remove_keyboard_observer(&env.native, &observer)
		observer.drop()
	}
	env.api.clear_window_reference(&env.native, &state.view_controller)
	env.api.clear_window_reference(&env.native, &state.view)
	env.api.clear_window_reference(&env.native, &state.text_input_view)
	pin.apply(&state.text_input_view, NativeCommand{ kind: .remove_from_superview })
}

pub struct KeyboardObserver implements Owned, Drop {
pub:
	kind KeyboardObserverKind
mut:
	window WindowReference
}

pub fn (mut observer KeyboardObserver) drop() { observer.window.drop() }

pub fn (observer &KeyboardObserver) notify(notification KeyboardNotification) {
	if observer.kind == .frame_change && (!notification.has_user_info || !notification.has_frame || !notification.frame_is_value) {
		return
	}
	mut window := observer.window.upgrade() or { return }
	defer { window.drop() }
	window.set_keyboard_height(if observer.kind == .hide { f32(0) } else { notification.height })
}

fn (pin &WindowPin) register_keyboard_observers() {
	state := pin.owner.get()
	env := state.environment.get()
	frame := env.api.add_keyboard_observer(&env.native, .frame_change, KeyboardObserver{ kind: .frame_change, window: pin.downgrade() })
	hide := env.api.add_keyboard_observer(&env.native, .hide, KeyboardObserver{ kind: .hide, window: pin.downgrade() })
	lock state.data {
		state.data.observers << frame
		state.data.observers << hide
	}
}

fn (pin &WindowPin) set_callback(kind CallbackKind, callback Callback) {
	state := pin.owner.get()
	lock state.callbacks {
		index := int(kind)
		state.callbacks.slots[index].generation++
		state.callbacks.slots[index].values = [callback]
	}
}

fn (pin &WindowPin) with_callback(kind CallbackKind, event CallbackEvent) ?CallbackResult {
	state := pin.owner.get()
	mut values := []Callback{}
	mut generation := u64(0)
	lock state.callbacks {
		index := int(kind)
		if state.callbacks.slots[index].values.len == 0 { return none }
		generation = state.callbacks.slots[index].generation
		values << state.callbacks.slots[index].values.pop()
	}
	mut owned := values.pop()
	defer { owned.drop() }
	mut delivered := event
	if kind == .request_frame {
		mut force := false
		lock state.data {
			force = state.data.force_next_frame
			state.data.force_next_frame = false
		}
		delivered = CallbackEvent{ ...event, frame: RequestFrameOptions{ force_render: force } }
	}
	if kind == .insets { delivered = CallbackEvent{ ...event, insets: pin.current_insets() } }
	result := owned.invoke(&owned.owner, pin, &delivered)
	lock state.callbacks {
		index := int(kind)
		if state.callbacks.slots[index].generation == generation {
			state.callbacks.slots[index].values << Callback{ owner: owned.owner.clone(), invoke: owned.invoke }
		}
	}
	return result
}

pub fn (pin &WindowPin) with_input_handler[R](callback fn (mut InputHandler) R) ?R {
	state := pin.owner.get()
	mut values := []InputHandler{}
	mut generation := u64(0)
	lock state.callbacks {
		if state.callbacks.handlers.len == 0 { return none }
		generation = state.callbacks.handler_generation
		values << state.callbacks.handlers.pop()
	}
	mut handler := values.pop()
	result := callback(mut handler)
	lock state.callbacks {
		if state.callbacks.handler_generation == generation {
			state.callbacks.handlers << handler
			return result
		}
	}
	handler.drop()
	return result
}
