// SPDX-License-Identifier: Apache-2.0
module ioswindow

import sync.arc

pub fn new_view_controller(environment &IosEnvironment) NativeHandle {
	env := environment.owner.get()
	assert env.api.is_main_thread(&env.native), 'UIKit requires the main thread'
	return env.api.create(&env.native, .view_controller, NativeBounds{}, &[]NativeHandle{})
}

pub fn new_metal_view(environment &IosEnvironment, frame NativeBounds) NativeHandle {
	env := environment.owner.get()
	assert env.api.is_main_thread(&env.native), 'UIKit requires the main thread'
	return env.api.create(&env.native, .metal_view, frame, &[]NativeHandle{})
}

pub fn layer_class() LayerClass { return .ca_metal_layer }

fn reports_corner_radii(env &EnvironmentState, view &NativeHandle) bool {
	return env.api.snapshot(&env.native, view).responds_corner_radii
}

pub fn new_window(_handle u64, _params &WindowParams, platform &IosPlatform) !IosWindow {
	platform_state := platform.owner.get()
	env := platform_state.environment.get()
	mut environment := IosEnvironment{ owner: platform_state.environment.clone() }
	defer { environment.drop() }
	mut initial_display := env.api.main_display(&env.native)
	defer { initial_display.drop() }
	initial_bounds := initial_display.bounds
	initial_scale := initial_display.scale
	if !env.api.is_main_thread(&env.native) { panic('UIKit requires the main thread') }
	mut scenes := env.api.window_scene(&env.native, &platform_state.native)
	defer { scenes.drop() }
	mut chosen_display := if scenes.len() > 0 {
		env.api.scene_display(&env.native, &scenes.values[0])
	} else {
		env.api.main_screen_display(&env.native)
	}
	defer { chosen_display.drop() }
	native_bounds := chosen_display.bounds
	scale := chosen_display.scale
	mut window := env.api.create(&env.native, if scenes.len() > 0 {
		NativeObjectKind.window_with_scene
	} else {
		NativeObjectKind.window_with_frame
	}, native_bounds, &scenes.values)
	defer { window.drop() }
	if scenes.len() > 0 {
		env.api.apply(&env.native, &window, NativeCommand{ kind: .set_frame, bounds: native_bounds }, &[]NativeHandle{})
	}
	metal_frame := NativeBounds{ size: native_bounds.size }
	mut view := new_metal_view(&environment, metal_frame)
	defer { view.drop() }
	mut layer := env.api.related(&env.native, &view, .layer)
	defer { layer.drop() }
	env.api.apply(&env.native, &layer, NativeCommand{ kind: .set_contents_scale, scalar: f64(scale) }, &[]NativeHandle{})
	if !env.api.snapshot(&env.native, &layer).metal_layer {
		return error('UIKit view must have a CAMetalLayer')
	}
	mut renderer := env.api.renderer(&env.native, &layer, false)!
	defer { renderer.drop() }
	env.api.drawable_size(&env.native, &renderer, PixelSize{ width: i32(native_bounds.size.width * scale), height: i32(native_bounds.size.height * scale) })
	env.api.apply(&env.native, &view, NativeCommand{ kind: .set_autoresizing, flexible_width: true, flexible_height: true }, &[]NativeHandle{})
	env.api.apply(&env.native, &view, NativeCommand{ kind: .set_user_interaction, enabled: true }, &[]NativeHandle{})
	env.api.apply(&env.native, &view, NativeCommand{ kind: .set_multiple_touch, enabled: true }, &[]NativeHandle{})
	if reports_corner_radii(env, &view) {
		env.api.apply(&env.native, &view, NativeCommand{ kind: .set_corner_configuration }, &[]NativeHandle{})
	}
	mut scroll := create_with_related(env, .scroll_recognizer, NativeBounds{}, &view)
	defer { scroll.drop() }
	env.api.apply(&env.native, &scroll, NativeCommand{ kind: .set_scroll_types, all_scroll_types: true }, &[]NativeHandle{})
	env.api.apply(&env.native, &scroll, NativeCommand{ kind: .set_allowed_touch_types, no_touch_types: true }, &[]NativeHandle{})
	env.api.apply(&env.native, &scroll, NativeCommand{ kind: .set_cancels_touches, enabled: false }, &[]NativeHandle{})
	apply_with_related(env, &view, NativeCommand{ kind: .add_gesture }, &scroll)
	mut back := create_with_related(env, .back_recognizer, NativeBounds{}, &view)
	defer { back.drop() }
	edge := if env.api.snapshot(&env.native, &view).right_to_left {
		BackEdge.right
	} else {
		BackEdge.left
	}
	env.api.apply(&env.native, &back, NativeCommand{ kind: .set_back_edge, edge: edge }, &[]NativeHandle{})
	apply_with_related(env, &back, NativeCommand{ kind: .set_delegate }, &view)
	apply_with_related(env, &view, NativeCommand{ kind: .add_gesture }, &back)
	mut controller := new_view_controller(&environment)
	defer { controller.drop() }
	apply_with_related(env, &controller, NativeCommand{ kind: .set_controller_view }, &view)
	apply_with_related(env, &window, NativeCommand{ kind: .set_root_controller }, &controller)
	env.api.apply(&env.native, &window, NativeCommand{ kind: .make_key_visible }, &[]NativeHandle{})
	text_frame := NativeBounds{ size: NativeSize{ width: 1, height: 1 } }
	mut text_input := env.api.create(&env.native, .text_input_view, text_frame, &[]NativeHandle{})
	defer { text_input.drop() }
	env.api.apply(&env.native, &text_input, NativeCommand{ kind: .set_alpha, scalar: 0.01 }, &[]NativeHandle{})
	env.api.apply(&env.native, &text_input, NativeCommand{ kind: .set_user_interaction, enabled: true }, &[]NativeHandle{})
	apply_with_related(env, &view, NativeCommand{ kind: .add_subview }, &text_input)
	mut actual_display := env.api.window_display(&env.native, &window)
	defer { actual_display.drop() }
	state := WindowState{ environment: platform_state.environment.clone(), platform: platform.owner.downgrade(), identity: arc.new(WindowIdentity{}), window: window.clone(), view_controller: controller.clone(), view: view.clone(), text_input_view: text_input.clone(), data: WindowData{ bounds: initial_bounds, scale_factor: initial_scale, display_id: actual_display.id }, callbacks: CallbackData{ slots: []CallbackSlot{len: 13} }, renderer: RendererData{ renderers: [renderer.clone()] } }
	return IosWindow{ states: [WindowPin{ owner: arc.new(state) }] }
}

pub fn (window &IosWindow) register() {
	pin := window.deref()
	state := pin.owner.get()
	env := state.environment.get()
	if mut platform := state.platform.upgrade() {
		register_platform(platform.get(), pin)
		platform.drop()
	}
	env.api.set_window_reference(&env.native, &state.view_controller, pin.downgrade())
	env.api.set_window_reference(&env.native, &state.view, pin.downgrade())
	env.api.set_window_reference(&env.native, &state.text_input_view, pin.downgrade())
	pin.register_keyboard_observers()
}

pub fn (pin &WindowPin) attach_to_scene(scene &NativeHandle) {
	state := pin.owner.get()
	env := state.environment.get()
	apply_with_related(env, &state.window, NativeCommand{ kind: .set_window_scene }, scene)
	pin.apply(&state.window, NativeCommand{ kind: .make_key_visible })
	pin.handle_layout_change()
}

pub fn preferred_status_bar_style(environment &IosEnvironment) NativeStatusBarStyle {
	env := environment.owner.get()
	rlock env.data {
		return if env.data.status_bar_style == 1 {
			NativeStatusBarStyle.light_content
		} else {
			NativeStatusBarStyle.dark_content
		}
	}
}

pub fn set_status_bar_style(environment &IosEnvironment, style StatusBarContentStyle) {
	env := environment.owner.get()
	mut platforms := []arc.Weak[PlatformState]{}
	lock env.data {
		env.data.status_bar_style = if style == .light { 1 } else { 0 }
		if env.data.current.len > 0 { platforms << env.data.current[0].clone() }
	}
	if platforms.len == 0 { return }
	mut weak := platforms.pop()
	defer { weak.drop() }
	mut platform := weak.upgrade() or { return }
	defer { platform.drop() }
	state := platform.get()
	mut windows := []WindowReference{}
	rlock state.data {
		for i in 0 .. state.data.windows.len { windows << state.data.windows[i].clone() }
	}
	for windows.len > 0 {
		mut reference := windows.pop_left()
		mut registered := false
		rlock state.data {
			for i in 0 .. state.data.windows.len {
				item := &state.data.windows[i]
				if item.same(&reference) {
					registered = true
					break
				}
			}
		}
		if registered {
			if mut pin := reference.upgrade() {
				view_state := pin.owner.get()
				pin.apply(&view_state.view_controller, NativeCommand{ kind: .request_status_bar_update })
				pin.drop()
			}
		}
		reference.drop()
	}
}

pub fn view_did_layout_subviews(environment &IosEnvironment, controller &NativeHandle, reference &WindowReference) {
	env := environment.owner.get()
	env.api.apply(&env.native, controller, NativeCommand{ kind: .super_layout }, &[]NativeHandle{})
	if mut pin := reference.upgrade() {
		pin.handle_layout_change()
		pin.drop()
	}
}

pub fn trait_collection_did_change(environment &IosEnvironment, view &NativeHandle, reference &WindowReference, previous &[]NativeHandle) {
	env := environment.owner.get()
	env.api.apply(&env.native, view, NativeCommand{ kind: .super_trait_change }, previous)
	if env.api.color_appearance_changed(&env.native, view, previous) {
		if mut pin := reference.upgrade() {
			pin.notify_appearance_changed()
			pin.drop()
		}
	}
}

pub fn metal_handle_touches(reference &WindowReference, touches &[]NativeHandle, event ?&NativeHandle) {
	for touch in touches {
		if mut pin := reference.upgrade() {
			pin.handle_touch(touch, event)
			pin.drop()
		}
	}
}

pub fn touches_began(reference &WindowReference, touches &[]NativeHandle, event ?&NativeHandle) {
	metal_handle_touches(reference, touches, event)
}

pub fn touches_moved(reference &WindowReference, touches &[]NativeHandle, event ?&NativeHandle) {
	metal_handle_touches(reference, touches, event)
}

pub fn touches_ended(reference &WindowReference, touches &[]NativeHandle, event ?&NativeHandle) {
	metal_handle_touches(reference, touches, event)
}

pub fn touches_cancelled(reference &WindowReference, touches &[]NativeHandle, event ?&NativeHandle) {
	metal_handle_touches(reference, touches, event)
}

pub fn metal_handle_scroll(reference &WindowReference, recognizer &NativeHandle) {
	if mut pin := reference.upgrade() {
		pin.handle_scroll(recognizer)
		pin.drop()
	}
}

pub fn metal_handle_back_gesture(reference &WindowReference, recognizer &NativeHandle) {
	if mut pin := reference.upgrade() {
		pin.handle_back_gesture(recognizer)
		pin.drop()
	}
}

pub fn gesture_recognizer_should_begin(reference &WindowReference, recognizer &NativeHandle) bool {
	mut pin := reference.upgrade() or { return false }
	defer { pin.drop() }
	return pin.begin_back_gesture(recognizer)
}

fn create_with_related(env &EnvironmentState, kind NativeObjectKind, frame NativeBounds, related &NativeHandle) NativeHandle {
	mut borrowed_arguments := NativeObjects{ values: [related.clone()] }
	defer { borrowed_arguments.drop() }
	return env.api.create(&env.native, kind, frame, &borrowed_arguments.values)
}

fn apply_with_related(env &EnvironmentState, object &NativeHandle, command NativeCommand, related &NativeHandle) {
	mut borrowed_arguments := NativeObjects{ values: [related.clone()] }
	defer { borrowed_arguments.drop() }
	env.api.apply(&env.native, object, command, &borrowed_arguments.values)
}
