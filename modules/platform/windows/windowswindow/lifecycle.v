// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

__global class_registration = shared_cell(false)

// Source line 1510: // this should never fail
pub fn get_module_handle(api &Api) u64 {
	reply := invoke(api, Call{ kind: .module_handle, text: 'ZedModule' }) or {
		log_error(api, err)
		panic('Unable to get module handle')
	}

	return reply.id
}

pub fn register_window_class(api &Api, icon u64) {
	mut guard := write_recover(&class_registration)
	defer { guard.drop() }
	mut registered := unsafe { guard.get() }
	if *registered { return }
	brush := native_id(api, Call{ kind: .create_brush, flags: 0 })
	effect(api, Call{ kind: .register_class, id: icon, other_id: get_module_handle(api), hwnd: brush, flags: 3, text: window_class_name })
	unsafe { *registered = true }
}

// Source line 443: // Native popups are not implemented on Windows yet. Rejecting lets callers fall back to
// Source line 444: // gpui's in-window popovers.
// Source line 469: // Disable the parent window to make this dialog modal
// Source line 566: // Failure to create a `WindowsWindowState` can cause window creation to fail,
// Source line 567: // so check the inner result first.
pub fn new_window(params WindowParams, creation CreationInfo) !WindowsWindow {
	if params.kind == .anchored_popup {
		drop_owned(creation)
		return error('native anchored popup is not supported on Windows')
	}
	register_window_class(&creation.api, creation.icon)
	mut parent := ?u64(none)
	if params.kind == .dialog {
		active := native_id(&creation.api, Call{ kind: .active_window })
		if active != 0 {
			effect(&creation.api, Call{ kind: .enable_window, hwnd: active, bool_value: false })
			parent = active
		}
	}
	hide_title_bar := if params.titlebar.len > 0 { params.titlebar[0].transparent } else { true }
	title := if params.titlebar.len > 0 && params.titlebar[0].title.len > 0 {
		params.titlebar[0].title[0].clone()
	} else {
		''
	}
	mut style := u32(0)
	mut extended := u32(0)
	if params.kind == .popup {
		extended = ws_ex_toolwindow | ws_ex_topmost
	} else {
		style = ws_sysmenu
		if params.resizable { style |= ws_thickframe | ws_maximizebox }
		if params.minimizable { style |= ws_minimizebox }
		if params.kind == .dialog {
			style |= ws_popup | ws_caption
			extended = ws_ex_dlgmodalframe
		} else {
			extended = ws_ex_appwindow
		}
	}
	if !creation.disable_direct_composition { extended |= ws_ex_noredirectionbitmap }
	module_handle := get_module_handle(&creation.api)
	mut display := ?Display(none)
	if display_id := params.display_id {
		reply := invoke(&creation.api, Call{ kind: .display_by_id, id: display_id }) or {
			drop_owned(err)
			Reply{}
		}
		display = reply.display
		drop_owned(reply)
	}
	if display == none {
		reply := invoke(&creation.api, Call{ kind: .primary_display }) or {
			drop_owned(err)
			Reply{}
		}
		display = reply.display
		drop_owned(reply)
	}
	selected_display := display or {
		drop_owned(creation)
		return error('failed to find any monitor')
	}
	appearance_reply := invoke(&creation.api, Call{ kind: .system_appearance }) or {
		drop_owned(err)
		Reply{}
	}
	appearance := appearance_reply.appearance
	drop_owned(appearance_reply)
	mut context := CreateContext{
		info:           creation
		display:        selected_display
		appearance:     appearance
		handle:         params.handle
		hide_title_bar: hide_title_bar
		movable:        params.movable
		resizable:      params.resizable
		minimizable:    params.minimizable
		min_size:       params.min_size
		parent:         parent
	}

	request := CreateRequest{ extended_style: extended, style: style, title: title, parent: parent, module_handle: module_handle }

	mut api := context.info.api.clone()
	defer { api.drop() }
	// CreateWindowEx invokes WM_NCCREATE synchronously and stores its result in
	// the borrowed context. Inspect that result before the outer Win32 result.
	mut creation_errors := []IError{}
	hwnd := api.borrow().create_window(&request, mut context) or {
		creation_errors << err
		u64(0)
	}

	if context.errors.len > 0 { return context.errors.pop() }
	if creation_errors.len > 0 { return creation_errors.pop() }
	if context.inner.len == 0 { return error('WM_NCCREATE did not initialize window state') }
	mut inner := context.inner.pop()
	defer { inner.drop() }
	register_drag_drop(&inner)!
	set_non_rude_hwnd(&api, hwnd, true)
	effect(&api, Call{ kind: .configure_dark_mode, hwnd: hwnd, appearance: appearance })
	mut border := WindowBorderOffset{}
	border.update(hwnd, &api)!
	mut placement := retrieve_window_placement(hwnd, selected_display, params.bounds, &border, &api)!
	mut guard := write_recover(&inner.borrow().state)
	mut state := unsafe { guard.get() }
	state.border_offset = border
	if !params.show {
		state.initial_placement = WindowOpenStatus{ placement: placement, state: .windowed }
	}
	guard.drop()
	if params.show {
		if !params.focus { placement.show_command = .show_no_activate }
		response := invoke(&api, Call{ kind: .set_window_placement, hwnd: hwnd, placement: placement })!
		drop_owned(response)
	}
	return WindowsWindow{ owners: [inner.clone()] }
}

// The native bridge owns each userdata Weak until WM_NCDESTROY. It never stores
// a pointer into a stack frame or treats a raw HWND as an owning reference.
pub fn window_procedure_create(mut context CreateContext, hwnd u64, native CreateStruct, wparam u64, lparam i64) i64 {
	inner := new_window_inner(&context, hwnd, native) or {
		context.errors << err
		return 0
	}
	context.info.api.borrow().set_user_data(hwnd, inner.downgrade())
	context.inner << inner
	return native_int(&context.info.api, Call{ kind: .default_window_procedure, hwnd: hwnd, message: wm_nccreate, wparam: wparam, lparam: lparam })
}

pub fn window_procedure(api &Api, hwnd u64, message u32, wparam u64, lparam i64) i64 {
	mut weak := api.borrow().user_data(hwnd) or { return native_int(api, Call{ kind: .default_window_procedure, hwnd: hwnd, message: message, wparam: wparam, lparam: lparam }) }
	defer { weak.drop() }
	mut result := i64(0)
	if mut inner := weak.upgrade() {
		if message == wm_ncdestroy {
			effect(&inner.borrow().api, Call{ kind: .dialog_close, hwnd: hwnd, id: inner.borrow().dialog_owner.id() })
		}
		result = native_int(&inner.borrow().api, Call{ kind: .handle_message, hwnd: hwnd, message: message, wparam: wparam, lparam: lparam })
		inner.drop()
	} else {
		result = native_int(api, Call{ kind: .default_window_procedure, hwnd: hwnd, message: message, wparam: wparam, lparam: lparam })
	}
	if message == wm_ncdestroy { api.borrow().clear_user_data(hwnd) }
	return result
}

pub fn window_from_hwnd(api &Api, hwnd u64) ?WindowLease {
	if hwnd == 0 { return none }
	mut weak := api.borrow().user_data(hwnd) or { return none }
	defer { weak.drop() }
	return weak.upgrade()
}

// Source line 1519: // The lifetime of `IDropTarget` is handled by Windows, it won't release until
// Source line 1520: // we call `RevokeDragDrop`.
// Source line 1521: // So, it's safe to drop it here.
pub fn register_drag_drop(window &WindowLease) ! {
	window.borrow().api.borrow().register_drag_drop(window.borrow().hwnd, WindowsDragDropHandler{ owner: window.clone() }) or { return contextual(err, 'unable to register drag-drop event') }
}

// Source line 615: // `DestroyWindow` below sends `WM_SHOWWINDOW`; without a callback the
// Source line 616: // resulting visibility report has nothing to notify.
// Source line 618: // clone this `Rc` to prevent early release of the pointer
@[markused]
pub fn (mut window WindowsWindow) drop() {
	if window.owners.len == 0 { return }
	mut inner := window.owners.pop()
	effect(&inner.borrow().api, Call{ kind: .dialog_close, hwnd: inner.borrow().hwnd, id: inner.borrow().dialog_owner.id() })
	effect(&inner.borrow().api, Call{ kind: .show_window, hwnd: inner.borrow().hwnd, show: .hide })
	mut guard := write_recover(&inner.borrow().state)
	mut state := unsafe { guard.get() }
	state.callbacks.visibility = []Callback{}
	guard.drop()
	inner.borrow().api.borrow().spawn(Job{ kind: .destroy, api: inner.borrow().api.clone(), hwnd: inner.borrow().hwnd, owners: [inner.clone()] })
	inner.drop()
	window.owners = []WindowLease{}
}
