// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

pub struct WindowsDragDropHandler implements Owned {
	owner WindowLease
}

pub fn (handler &WindowsDragDropHandler) handle_drag_drop(input CallbackEvent) {
	mut guard := write_recover(&handler.owner.borrow().state)
	mut state := unsafe { guard.get() }
	if state.callbacks.input.len == 0 {
		guard.drop()
		drop_owned(input)
		return
	}
	callback := state.callbacks.input.pop()
	guard.drop()
	result := callback.invoke(input)
	drop_owned(result)
	mut restore := write_recover(&handler.owner.borrow().state)
	mut restored := unsafe { restore.get() }
	restored.callbacks.input = [callback]
	restore.drop()
}

pub fn (handler &WindowsDragDropHandler) drag_enter(data &Resource, position DevicePoint, mut effect_value DropEffect) ! {
	inner := handler.owner.borrow()
	if data.id() == 0 { return error('invalid data object') }
	accepted := native_bool(&inner.api, Call{ kind: .query_drop_data, id: data.id() })
	if accepted {
		effect_value.value = 1
		mut reply := invoke(&inner.api, Call{ kind: .get_drop_data, id: data.id() }) or {
			log_error(&inner.api, err)
			return
		}

		if reply.resources.len == 0 { return }
		mut medium := reply.resources.pop()
		if medium.id() == 0 {
			medium.drop()
			return
		}
		paths := reply.paths.clone()
		medium.drop()
		cursor := logged(&inner.api, Call{ kind: .screen_to_client, hwnd: inner.hwnd, point: position })

		mut guard := read_recover(&inner.state)
		scale := guard.get().scale_factor
		guard.drop()
		handler.handle_drag_drop(CallbackEvent{ kind: .input, file_drop: .entered, position: logical_point(f32(cursor.point.x), f32(cursor.point.y), scale), paths: paths })
	} else {
		effect_value.value = 0
	}
	effect(&inner.api, Call{ kind: .drop_helper_enter, hwnd: inner.hwnd, id: inner.drop_target_helper.id(), other_id: data.id(), point: position, flags: effect_value.value })
}

pub fn (handler &WindowsDragDropHandler) drag_over(position DevicePoint, mut effect_value DropEffect) ! {
	inner := handler.owner.borrow()
	effect_value.value = 1
	effect(&inner.api, Call{ kind: .drop_helper_over, id: inner.drop_target_helper.id(), point: position, flags: effect_value.value })
	handler.dispatch_at(.pending, position)
}

pub fn (handler &WindowsDragDropHandler) drag_leave() ! {
	inner := handler.owner.borrow()
	effect(&inner.api, Call{ kind: .drop_helper_leave, id: inner.drop_target_helper.id() })
	handler.handle_drag_drop(CallbackEvent{ kind: .input, file_drop: .exited })
}

pub fn (handler &WindowsDragDropHandler) drag_drop(data &Resource, position DevicePoint, mut effect_value DropEffect) ! {
	if data.id() == 0 { return error('invalid data object') }
	inner := handler.owner.borrow()
	effect_value.value = 1
	effect(&inner.api, Call{ kind: .drop_helper_drop, id: inner.drop_target_helper.id(), other_id: data.id(), point: position, flags: effect_value.value })
	handler.dispatch_at(.submit, position)
}

fn (handler &WindowsDragDropHandler) dispatch_at(kind FileDropKind, position DevicePoint) {
	inner := handler.owner.borrow()
	cursor := logged(&inner.api, Call{ kind: .screen_to_client, hwnd: inner.hwnd, point: position })

	mut guard := read_recover(&inner.state)
	scale := guard.get().scale_factor
	guard.drop()
	handler.handle_drag_drop(CallbackEvent{ kind: .input, file_drop: kind, position: logical_point(f32(cursor.point.x), f32(cursor.point.y), scale) })
}
