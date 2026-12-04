module nativeviews

pub fn gpui_view_is_focused(state &WindowState, runtime &Runtime) !bool {
	native_window := state.native_window.get().id()
	if !(runtime.call(NativeCall{ op: .is_key_window, target: native_window })!).boolean {
		return false
	}
	if state.native_views.views.len == 0 { return true }
	return (runtime.call(NativeCall{ op: .first_responder, target: native_window })!).raw_object == state.native_view.get().id()
}

fn accessibility_events(state &WindowState, first_responder bool, runtime &Runtime) !OptionalObject {
	focused := first_responder && (runtime.call(NativeCall{ op: .is_key_window, target: state.native_window.get().id() })!).boolean
	adapter := state.accessibility_adapter_id() or { return OptionalObject{} }
	result := runtime.call(NativeCall{ op: .accessibility_update_focus, target: adapter, boolean: focused })!
	defer { drop_owned(result) }
	return OptionalObject{ value: result.object_owner() }
}

fn update_accessibility_focus(window &WindowRef, first_responder bool) ! {
	guard := window.state.get().try_borrow_mut() or { return }
	events := accessibility_events(guard.data, first_responder, &window.runtime) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	defer { drop_owned(events) }
	if id := events.id() { _ := window.call(NativeCall{ op: .accessibility_raise, target: id })! }
}

pub fn become_first_responder(runtime &Runtime, this u64) !bool {
	accepted := (runtime.call(NativeCall{ op: .super_become_first_responder, target: this })!).boolean
	lookup := runtime.window_state_if_set(this)!
	defer { drop_owned(lookup) }
	window := lookup.window_owner() or { return accepted }
	defer { drop_owned(window) }
	guard := window.state.get().try_borrow_mut() or { return accepted }
	has_views := guard.data.native_views.views.len > 0
	drop_owned(guard)
	if !accepted || !has_views { return accepted }
	update_accessibility_focus(&window, true)!
	runtime.backend.get().schedule(&runtime.backend.get().owner, DeferredModifiers{ window: window.clone() })!
	return accepted
}

pub fn (task DeferredModifiers) run() ! {
	window := task.window
	defer { drop_owned(window) }
	modifiers := (window.call(NativeCall{ op: .current_modifiers })!).modifiers
	capslock := (window.call(NativeCall{ op: .current_capslock })!).boolean
	input := PlatformInput{ kind: .modifiers_changed, modifiers: ModifiersChangedEvent{ modifiers: modifiers, capslock: capslock } }
	mut guard := window.state.get().borrow_mut()
	if guard.data.modifiers_unchanged(&input) {
		drop_owned(guard)
		return
	}
	guard.data.previous_modifiers_changed_event = input.clone()
	callback := guard.data.event_callback
	guard.data.event_callback = none
	drop_owned(guard)
	if cb := callback {
		_ := cb.invoke(cb.owner.get(), input) or {
			restore_event_callback(&window, cb)
			return err
		}
		restore_event_callback(&window, cb)
	}
}

pub fn resign_first_responder(runtime &Runtime, this u64) !bool {
	accepted := (runtime.call(NativeCall{ op: .super_resign_first_responder, target: this })!).boolean
	lookup := runtime.window_state_if_set(this)!
	defer { drop_owned(lookup) }
	window := lookup.window_owner() or { return accepted }
	defer { drop_owned(window) }
	mut has_views := false
	if guard := window.state.get().try_borrow_mut() {
		has_views = guard.data.native_views.views.len > 0
		drop_owned(guard)
	}
	if accepted && has_views {
		_ := runtime.call(NativeCall{ op: .unmark_text, target: this })!
		context := (runtime.call(NativeCall{ op: .input_context, target: this })!).raw_object
		_ := runtime.call(NativeCall{ op: .discard_marked_text, target: context })!
		update_accessibility_focus(&window, false)!
	}
	return accepted
}
