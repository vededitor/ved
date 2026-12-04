module nativeviews

fn key_down_for_native_view(window &WindowRef, native_window u64, event u64) !OptionalKeyDown {
	if (window.call(NativeCall{ op: .event_type, target: event })!).event_type != .key_down {
		return OptionalKeyDown{}
	}
	mut reconcile := false
	{
		guard := window.state.get().try_borrow_mut() or { return OptionalKeyDown{} }
		has_views := guard.data.native_views.views.len > 0
		if id := guard.data.native_views.focused {
			reconcile = guard.data.native_views.shown(id) != none
		}
		drop_owned(guard)
		if !has_views { return OptionalKeyDown{} }
	}
	if reconcile { reconcile_first_responder(window)! }
	guard := window.state.get().try_borrow_mut() or { return OptionalKeyDown{} }
	first := window.call(NativeCall{ op: .first_responder, target: native_window }) or {
		drop_owned(guard)
		return err
	}
	contained := guard.data.native_views.containing(first.raw_object, &window.runtime) or {
		drop_owned(guard)
		return err
	}
	height := guard.data.content_size.height
	drop_owned(guard)
	if contained.value == none { return OptionalKeyDown{} }
	converted := window.call(NativeCall{ op: .platform_input_from_native, target: event, height: height })!
	input := converted.input or { return OptionalKeyDown{} }
	return OptionalKeyDown{ value: if input.kind == .key_down {
		input.key_down.clone()
	} else {
		none
	} }
}

fn note_key_taken_before_view(window &WindowRef, key_code u16, taken bool) {
	mut guard := window.state.get().borrow_mut()
	guard.data.native_views.keys_taken_before_view = guard.data.native_views.keys_taken_before_view.filter(it != key_code)
	if taken { guard.data.native_views.keys_taken_before_view << key_code }
	drop_owned(guard)
}

fn (state &WindowState) modifiers_unchanged(input &PlatformInput) bool {
	if previous := state.previous_modifiers_changed_event {
		return previous.kind == .modifiers_changed && input.kind == .modifiers_changed && previous.modifiers == input.modifiers
	}
	return false
}

fn modifiers_changed_beside_view(window &WindowRef, native_window u64, event u64) !OptionalInput {
	mut guard := window.state.get().try_borrow_mut() or { return OptionalInput{} }
	result := modifiers_beside_locked(mut guard.data, native_window, event, &window.runtime) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return result
}

fn modifiers_beside_locked(mut state WindowState, window u64, event u64, runtime &Runtime) !OptionalInput {
	if state.native_views.views.len == 0 { return OptionalInput{} }
	first := (runtime.call(NativeCall{ op: .first_responder, target: window })!).raw_object
	contained := state.native_views.containing(first, runtime)!
	if contained.value == none { return OptionalInput{} }
	converted := runtime.call(NativeCall{ op: .platform_input_from_native, target: event })!
	input := converted.input or { return OptionalInput{} }
	if input.kind != .modifiers_changed || state.modifiers_unchanged(&input) {
		return OptionalInput{}
	}
	state.previous_modifiers_changed_event = input.clone()
	return OptionalInput{ value: input }
}

fn take_key_callback(window &WindowRef) ?KeyDownBeforeCallback {
	mut guard := window.state.get().borrow_mut()
	callback := guard.data.native_views.key_down_before_callback
	guard.data.native_views.key_down_before_callback = none
	drop_owned(guard)
	return callback
}

fn restore_key_callback(window &WindowRef, callback KeyDownBeforeCallback) {
	mut guard := window.state.get().borrow_mut()
	guard.data.native_views.key_down_before_callback = callback
	drop_owned(guard)
}

fn offer_key_down_before_native_view(window &WindowRef, key KeyDownEvent) !bool {
	callback := take_key_callback(window) or { return false }
	handled := callback.invoke(callback.owner.get(), key) or {
		restore_key_callback(window, callback)
		return err
	}
	restore_key_callback(window, callback)
	return handled
}

fn take_event_callback(window &WindowRef) ?EventCallback {
	mut guard := window.state.get().borrow_mut()
	callback := guard.data.event_callback
	guard.data.event_callback = none
	drop_owned(guard)
	return callback
}

fn restore_event_callback(window &WindowRef, callback EventCallback) {
	mut guard := window.state.get().borrow_mut()
	guard.data.event_callback = callback
	drop_owned(guard)
}

fn pass_key_down_to_gpui(window &WindowRef, key KeyDownEvent) !bool {
	return pass_input_to_gpui(window, PlatformInput{ kind: .key_down, key_down: key })
}

fn pass_input_to_gpui(window &WindowRef, input PlatformInput) !bool {
	callback := take_event_callback(window) or { return false }
	result := callback.invoke(callback.owner.get(), input) or {
		restore_event_callback(window, callback)
		return err
	}
	restore_event_callback(window, callback)
	return !result.propagate
}

fn native_view_with_keyboard_input(window &WindowRef, native_window u64) !OptionalObject {
	guard := window.state.get().try_borrow_mut() or { return OptionalObject{} }
	result := view_with_input_locked(guard.data, native_window, &window.runtime) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return result
}

fn view_with_input_locked(state &WindowState, window u64, runtime &Runtime) !OptionalObject {
	first := (runtime.call(NativeCall{ op: .first_responder, target: window })!).raw_object
	contained := state.native_views.containing(first, runtime)!
	id := contained.value or { return OptionalObject{} }
	for index in 0 .. state.native_views.views.len {
		if state.native_views.views[index].id == id {
			return OptionalObject{ value: state.native_views.views[index].view.clone() }
		}
	}
	return OptionalObject{}
}

pub fn window_perform_key_equivalent(runtime &Runtime, this u64, event u64) !bool {
	superclass := window_superclass(runtime, this)!
	lookup := runtime.window_state_if_set(this)!
	defer { drop_owned(lookup) }
	window := lookup.window_owner() or { return (runtime.call(NativeCall{ op: .super_perform_key_equivalent, target: this, other: event, superclass: superclass })!).boolean }
	defer { drop_owned(window) }
	converted := key_down_for_native_view(&window, this, event)!
	key := converted.value or { return (runtime.call(NativeCall{ op: .super_perform_key_equivalent, target: this, other: event, superclass: superclass })!).boolean }
	guard := window.state.get().borrow_mut()
	delivering := guard.data.native_views.delivering_key_down
	drop_owned(guard)
	if !delivering && offer_key_down_before_native_view(&window, key.clone())! {
		code := (runtime.call(NativeCall{ op: .key_code, target: event })!).key_code
		note_key_taken_before_view(&window, code, true)
		return true
	}
	view := native_view_with_keyboard_input(&window, this)!
	defer { drop_owned(view) }
	set_routing_key_equivalent(&window, true)
	mut performed := false
	if id := view.id() {
		performed = (runtime.call(NativeCall{ op: .perform_key_equivalent, target: id, other: event }) or {
			set_routing_key_equivalent(&window, false)
			return err
		}).boolean
	}
	if !performed {
		performed = (runtime.call(NativeCall{ op: .super_perform_key_equivalent, target: this, other: event, superclass: superclass }) or {
			set_routing_key_equivalent(&window, false)
			return err
		}).boolean
	}
	set_routing_key_equivalent(&window, false)
	if performed || delivering { return performed }
	retained := runtime.call(NativeCall{ op: .retain_object, target: event })!
	defer { drop_owned(retained) }
	{
		mut state_guard := window.state.get().borrow_mut()
		state_guard.data.native_views.passed_up_key_equivalent = retained.object_owner()
		drop_owned(state_guard)
	}
	return pass_key_down_to_gpui(&window, key)
}

fn set_routing_key_equivalent(window &WindowRef, value bool) {
	mut guard := window.state.get().borrow_mut()
	guard.data.native_views.routing_key_equivalent = value
	drop_owned(guard)
}

pub fn is_routing_key_equivalent(window &WindowRef) bool {
	guard := window.state.get().try_borrow_mut() or { return false }
	result := guard.data.native_views.routing_key_equivalent
	drop_owned(guard)
	return result
}

pub fn window_key_down(runtime &Runtime, this u64, event u64) ! {
	superclass := window_superclass(runtime, this)!
	lookup := runtime.window_state_if_set(this)!
	defer { drop_owned(lookup) }
	window := lookup.window_owner() or {
		_ := runtime.call(NativeCall{ op: .super_key_down, target: this, other: event, superclass: superclass })!
		return
	}
	defer { drop_owned(window) }
	converted := key_down_for_native_view(&window, this, event)!
	key := converted.value or {
		_ := runtime.call(NativeCall{ op: .super_key_down, target: this, other: event, superclass: superclass })!
		return
	}
	mut guard := window.state.get().borrow_mut()
	previous := OptionalObject{ value: guard.data.native_views.passed_up_key_equivalent }
	guard.data.native_views.passed_up_key_equivalent = none
	drop_owned(guard)
	defer { drop_owned(previous) }
	already_passed := previous.id() == ?u64(event)
	if !already_passed { _ := pass_key_down_to_gpui(&window, key)! }
}
