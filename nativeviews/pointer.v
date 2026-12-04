module nativeviews

fn hit_test_native_view(window &WindowRef, position_in_window Point) !OptionalId {
	mut guard := window.state.get().try_borrow_mut() or { return OptionalId{} }
	if !guard.data.native_views.is_showing_any() {
		drop_owned(guard)
		return OptionalId{}
	}
	position := Point{ x: position_in_window.x, y: guard.data.content_size.height - position_in_window.y }
	callback := guard.data.native_views.hit_test_callback
	guard.data.native_views.hit_test_callback = none
	drop_owned(guard)
	cb := callback or { return OptionalId{} }
	result := cb.invoke(cb.owner.get(), position) or {
		restore_hit_callback(window, cb)
		return err
	}
	restore_hit_callback(window, cb)
	state_guard := window.state.get().borrow_mut()
	mut id := ?u64(none)
	if selected := result.value {
		if state_guard.data.native_views.shown(selected) != none { id = selected }
	}
	drop_owned(state_guard)
	return OptionalId{ value: id }
}

fn restore_hit_callback(window &WindowRef, callback HitTestCallback) {
	mut guard := window.state.get().borrow_mut()
	guard.data.native_views.hit_test_callback = callback
	drop_owned(guard)
}

pub fn hit_test(runtime &Runtime, this u64, point Point) !u64 {
	superview := (runtime.call(NativeCall{ op: .superview, target: this })!).raw_object
	lookup := runtime.window_state_if_set(this)!
	defer { drop_owned(lookup) }
	window := lookup.window_owner() or { return (runtime.call(NativeCall{ op: .super_hit_test, target: this, point: point })!).raw_object }
	defer { drop_owned(window) }
	if superview != 0 {
		position := (runtime.call(NativeCall{ op: .convert_point_to_window, target: superview, point: point })!).point
		if (hit_test_native_view(&window, position)!).value != none { return 0 }
	}
	return (runtime.call(NativeCall{ op: .super_hit_test, target: this, point: point })!).raw_object
}

fn native_view_under_press(window &WindowRef, native_window u64, position Point) !OptionalId {
	content := (window.call(NativeCall{ op: .content_view, target: native_window })!).raw_object
	if content == 0 { return OptionalId{} }
	frame := (window.call(NativeCall{ op: .superview, target: content })!).raw_object
	root := if frame == 0 { content } else { frame }
	recipient := (window.call(NativeCall{ op: .hit_test, target: root, point: position })!).raw_object
	guard := window.state.get().try_borrow_mut() or { return OptionalId{} }
	result := guard.data.native_views.containing(recipient, &window.runtime) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	return result
}

fn update_pointer_over_view(window &WindowRef, position Point) ! {
	over_view := (hit_test_native_view(window, position)!).value != none
	mut guard := window.state.get().try_borrow_mut() or { return }
	if guard.data.native_views.pointer_over_view == over_view {
		drop_owned(guard)
		return
	}
	guard.data.native_views.pointer_over_view = over_view
	native_window := guard.data.native_window.get().id()
	gpui := guard.data.native_view.get().id()
	drop_owned(guard)
	_ := window.call(NativeCall{ op: .invalidate_cursor_rects, target: native_window, other: gpui })!
}

pub fn check_pointer_after_frame(window &WindowRef) ! {
	mut guard := window.state.get().try_borrow_mut() or { return }
	drew := guard.data.native_views.drew_since_pointer_check
	guard.data.native_views.drew_since_pointer_check = false
	native_window := guard.data.native_window.get().id()
	drop_owned(guard)
	if !drew { return }
	position := (window.call(NativeCall{ op: .mouse_location, target: native_window })!).point
	update_pointer_over_view(window, position)!
}

fn set_delivering_key_down(window &WindowRef, value bool) {
	mut guard := window.state.get().borrow_mut()
	guard.data.native_views.delivering_key_down = value
	drop_owned(guard)
}

fn take_key_release(window &WindowRef, code u16) bool {
	mut guard := window.state.get().try_borrow_mut() or { return false }
	count := guard.data.native_views.keys_taken_before_view.len
	guard.data.native_views.keys_taken_before_view = guard.data.native_views.keys_taken_before_view.filter(it != code)
	taken := count != guard.data.native_views.keys_taken_before_view.len
	drop_owned(guard)
	return taken
}

fn take_mouse_release_height(window &WindowRef, button i64) ?f64 {
	mut guard := window.state.get().try_borrow_mut() or { return none }
	taken := guard.data.native_views.take_button_pressed_in_view(button)
	height := guard.data.content_size.height
	drop_owned(guard)
	return if taken { height } else { none }
}

pub fn send_event(runtime &Runtime, this u64, event u64) ! {
	superclass := window_superclass(runtime, this)!
	lookup := runtime.window_state_if_set(this)!
	defer { drop_owned(lookup) }
	window := lookup.window_owner() or {
		_ := runtime.call(NativeCall{ op: .super_send_event, target: this, other: event, superclass: superclass })!
		return
	}
	defer { drop_owned(window) }
	key_result := key_down_for_native_view(&window, this, event)!
	if key := key_result.value {
		code := (runtime.call(NativeCall{ op: .key_code, target: event })!).key_code
		if offer_key_down_before_native_view(&window, key)! {
			note_key_taken_before_view(&window, code, true)
			return
		}
		note_key_taken_before_view(&window, code, false)
		set_delivering_key_down(&window, true)
		_ := runtime.call(NativeCall{ op: .super_send_event, target: this, other: event, superclass: superclass }) or {
			set_delivering_key_down(&window, false)
			return err
		}
		set_delivering_key_down(&window, false)
		return
	}
	event_type := (runtime.call(NativeCall{ op: .event_type, target: event })!).event_type
	if event_type == .key_up {
		code := (runtime.call(NativeCall{ op: .key_code, target: event })!).key_code
		if take_key_release(&window, code) {
			converted := runtime.call(NativeCall{ op: .platform_input_from_native, target: event })!
			if input := converted.input { _ := pass_input_to_gpui(&window, input)! }
			return
		}
	}
	if event_type == .flags_changed {
		_ := runtime.call(NativeCall{ op: .super_send_event, target: this, other: event, superclass: superclass })!
		changed := modifiers_changed_beside_view(&window, this, event)!
		if input := changed.value { _ := pass_input_to_gpui(&window, input)! }
		return
	}
	if event_type == .mouse_moved {
		position := (runtime.call(NativeCall{ op: .event_location, target: event })!).point
		update_pointer_over_view(&window, position)!
	}
	mut clicked := ?u64(none)
	if event_type in [.left_mouse_down, .right_mouse_down, .other_mouse_down] {
		position := (runtime.call(NativeCall{ op: .event_location, target: event })!).point
		if (hit_test_native_view(&window, position)!).value != none {
			clicked = (native_view_under_press(&window, this, position)!).value
		}
	}
	if clicked == none {
		mut release := OptionalInput{}
		if event_type in [.left_mouse_up, .right_mouse_up, .other_mouse_up] {
			button := (runtime.call(NativeCall{ op: .button_number, target: event })!).button
			if height := take_mouse_release_height(&window, button) {
				converted := runtime.call(NativeCall{ op: .platform_input_from_native, target: event, height: height })!
				release = OptionalInput{ value: converted.input }
			}
		}
		_ := runtime.call(NativeCall{ op: .super_send_event, target: this, other: event, superclass: superclass })!
		if input := release.value { _ := pass_input_to_gpui(&window, input)! }
		return
	}
	button := (runtime.call(NativeCall{ op: .button_number, target: event })!).button
	mut guard := window.state.get().borrow_mut()
	guard.data.native_views.clicked = clicked
	guard.data.native_views.note_button_pressed_in_view(button)
	height := guard.data.content_size.height
	drop_owned(guard)
	defer {
		mut finish_guard := window.state.get().borrow_mut()
		finish_guard.data.native_views.clicked = none
		drop_owned(finish_guard)
	}
	converted := runtime.call(NativeCall{ op: .platform_input_from_native, target: event, height: height })!
	if input := converted.input { _ := pass_input_to_gpui(&window, input)! }
	_ := runtime.call(NativeCall{ op: .super_send_event, target: this, other: event, superclass: superclass })!
}
