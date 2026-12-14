module nativeviews

import sync.arc

pub fn set_focused(window &WindowRef, id ?u64) ! {
	{
		mut guard := window.state.get().borrow_mut()
		if guard.data.native_views.focused != id { guard.data.native_views.declined = none }
		guard.data.native_views.focused = id
		drop_owned(guard)
	}
	reconcile_first_responder(window)!
}

pub fn reconcile_first_responder(window &WindowRef) ! {
	{
		mut guard := window.state.get().borrow_mut()
		already := guard.data.native_views.reconciling
		guard.data.native_views.reconciling = true
		drop_owned(guard)
		if already { return }
	}
	defer {
		mut guard := window.state.get().borrow_mut()
		guard.data.native_views.reconciling = false
		drop_owned(guard)
	}
	for _ in 0 .. 2 { if !request_first_responder_for_focus(window)! { break } }
}

struct ResponderTarget {
	native_window u64
	gpui_view     u64
	view          ?arc.Arc[nativeviews.NativeObject]
	request       bool
}

fn (target &ResponderTarget) object_id() u64 {
	if owner := target.view { return owner.get().id() }
	return target.gpui_view
}

fn responder_target(state &WindowState, runtime &Runtime) !ResponderTarget {
	native_window := state.native_window.get().id()
	gpui := state.native_view.get().id()
	current := (runtime.call(NativeCall{ op: .first_responder, target: native_window })!).raw_object
	holder := state.native_views.holder(current, native_window, gpui, runtime)!
	selection := input_target_for_focus(state.native_views.focused_view(), holder)
	target := selection.value or { return ResponderTarget{} }
	if target.kind == .gpui_view {
		return ResponderTarget{ native_window: native_window, gpui_view: gpui, request: true }
	}
	index := state.native_views.shown(target.id) or { return ResponderTarget{} }
	return ResponderTarget{ native_window: native_window, gpui_view: gpui, view: state.native_views.views[index].view.clone(), request: true }
}

fn request_first_responder_for_focus(window &WindowRef) !bool {
	guard := window.state.get().borrow_mut()
	target := responder_target(guard.data, &window.runtime) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	defer { drop_owned(target) }
	if !target.request { return false }
	object := target.object_id()
	_ := window.call(NativeCall{ op: .make_first_responder, target: target.native_window, other: object })!
	return true
}

fn give_up_first_responder(runtime &Runtime, native_window u64, gpui u64, view u64) ! {
	current := (runtime.call(NativeCall{ op: .first_responder, target: native_window })!).raw_object
	if current == 0 || !(runtime.call(NativeCall{ op: .is_view, target: current })!).boolean {
		return
	}
	if (runtime.call(NativeCall{ op: .is_descendant, target: current, other: view })!).boolean {
		_ := runtime.call(NativeCall{ op: .make_first_responder, target: native_window, other: gpui })!
	}
}

struct FocusSnapshot {
	usable             bool
	current            InputHolder
	requested          InputHolder
	focused            ?FocusedNativeView
	clicked            ?u64
	requested_is_shown bool
}

fn focus_snapshot(state &WindowState, window u64, responder u64, runtime &Runtime) !FocusSnapshot {
	if state.native_views.views.len == 0 { return FocusSnapshot{} }
	current := (runtime.call(NativeCall{ op: .first_responder, target: window })!).raw_object
	holder := state.native_views.holder(current, state.native_window.get().id(), state.native_view.get().id(), runtime)!
	requested := state.native_views.holder(responder, state.native_window.get().id(), state.native_view.get().id(), runtime)!
	return FocusSnapshot{ usable: true, current: holder, requested: requested, focused: state.native_views.focused_view(), clicked: state.native_views.clicked, requested_is_shown: requested.kind == .native_view && state.native_views.shown(requested.id) != none }
}

pub fn make_first_responder(runtime &Runtime, this u64, responder u64) !bool {
	superclass := window_superclass(runtime, this)!
	lookup := runtime.window_state_if_set(this)!
	defer { drop_owned(lookup) }
	window := lookup.window_owner() or { return (runtime.call(NativeCall{ op: .super_make_first_responder, target: this, other: responder, superclass: superclass })!).boolean }
	defer { drop_owned(window) }
	guard := window.state.get().try_borrow_mut() or { return (runtime.call(NativeCall{ op: .super_make_first_responder, target: this, other: responder, superclass: superclass })!).boolean }
	snapshot := focus_snapshot(guard.data, this, responder, runtime) or {
		drop_owned(guard)
		return err
	}
	drop_owned(guard)
	if !snapshot.usable {
		return (runtime.call(NativeCall{ op: .super_make_first_responder, target: this, other: responder, superclass: superclass })!).boolean
	}
	voice_over := (runtime.call(NativeCall{ op: .voice_over_enabled })!).boolean && snapshot.requested_is_shown
	if !may_take_input(snapshot.requested, snapshot.current, snapshot.focused, snapshot.clicked, voice_over) {
		return false
	}
	accepted := (runtime.call(NativeCall{ op: .super_make_first_responder, target: this, other: responder, superclass: superclass })!).boolean
	if !accepted { return false }
	if snapshot.requested.kind == .native_view {
		requested := snapshot.requested.id
		mut state_guard := window.state.get().borrow_mut()
		current := runtime.call(NativeCall{ op: .first_responder, target: this }) or {
			drop_owned(state_guard)
			return err
		}
		contained := state_guard.data.native_views.containing(current.raw_object, runtime) or {
			drop_owned(state_guard)
			return err
		}
		took_input := contained.value == ?u64(requested)
		if !took_input {
			state_guard.data.native_views.declined = requested
		} else if state_guard.data.native_views.declined == ?u64(requested) {
			state_guard.data.native_views.declined = none
		}
		drop_owned(state_guard)
		previously_focused := if focused := snapshot.focused {
			focused.id == requested
		} else {
			false
		}
		if took_input && !previously_focused { call_focused(&window, requested)! }
	}
	reconcile_first_responder(&window)!
	return accepted
}

fn call_focused(window &WindowRef, id u64) ! {
	mut guard := window.state.get().borrow_mut()
	callback := guard.data.native_views.focused_callback
	guard.data.native_views.focused_callback = none
	drop_owned(guard)
	if cb := callback {
		cb.invoke(cb.owner.get(), id) or {
			restore_focused(window, cb)
			return err
		}
		restore_focused(window, cb)
	}
}

fn restore_focused(window &WindowRef, callback FocusedCallback) {
	mut guard := window.state.get().borrow_mut()
	guard.data.native_views.focused_callback = callback
	drop_owned(guard)
}
