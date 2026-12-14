module windowsevents

import sync.arc

fn (window &Window) borrow_accessibility(try_only bool) ![]arc.Arc[windowsevents.NativeHandle] {
	mut guard := window.owner.get().borrow_mut()
	if guard.data.a11y_borrowed {
		drop_owned(guard)
		if try_only { return []arc.Arc[windowsevents.NativeHandle]{} }
		return error('accessibility state is already borrowed')
	}
	if guard.data.a11y.len == 0 {
		drop_owned(guard)
		return []arc.Arc[windowsevents.NativeHandle]{}
	}
	guard.data.a11y_borrowed = true
	owner := guard.data.a11y[0].clone()
	drop_owned(guard)
	return [owner]
}

fn (window &Window) release_accessibility() {
	mut guard := window.owner.get().borrow_mut()
	guard.data.a11y_borrowed = false
	drop_owned(guard)
}

fn (window &Window) update_accessibility_focus(active bool) ! {
	adapters := window.borrow_accessibility(true)!
	defer { drop_owned(adapters) }
	if adapters.len == 0 { return }
	events := window.call(NativeCall{ op: .a11y_focus_events, target: adapters[0].get().id(), boolean: active }) or {
		window.release_accessibility()
		return err
	}
	defer { drop_owned(events) }
	window.release_accessibility()
	if events.handles.len > 0 {
		_ := window.call(NativeCall{ op: .a11y_raise_events, target: events.handles[0].get().id() })!
	}
}

fn (window &Window) handle_activate_msg(wparam u64) !Handled {
	activated := loword(wparam) > 0
	window.update_accessibility_focus(activated)!
	if !activated {
		window.owner.get().shared_state.cursor_visible.get().store(true)
	} else {
		{
			mut guard := window.owner.get().borrow_mut()
			guard.data.value.last_reported_modifiers = none
			guard.data.value.last_reported_capslock = none
			drop_owned(guard)
		}
		owners := window.take_callback(.input)
		if owners.len > 0 {
			modifiers := window.current_modifiers() or {
				window.restore_callback(.input, owners)
				return err
			}
			capslock := window.current_capslock() or {
				window.restore_callback(.input, owners)
				return err
			}
			_ := window.finish_input(owners, Input{ kind: .modifiers_changed, modifiers: modifiers, capslock: capslock })!
		}
	}
	window.defer_task(.active, activated)!
	return unhandled()
}

fn (window &Window) handle_wm_getobject(wparam u64, lparam i64) !Handled {
	adapters := window.borrow_accessibility(false)!
	defer { drop_owned(adapters) }
	if adapters.len == 0 { return unhandled() }
	result := window.call(NativeCall{ op: .a11y_getobject, target: adapters[0].get().id(), wparam: wparam, lparam: lparam }) or {
		window.release_accessibility()
		return err
	}
	defer { drop_owned(result) }
	window.release_accessibility()
	if result.handles.len == 0 { return unhandled() }
	value := window.call(NativeCall{ op: .a11y_into_result, target: result.handles[0].get().id() })!.integer
	return done(value)
}
