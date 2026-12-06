// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

import sync.arc

pub struct WindowsWindowState implements Owned {
pub mut:
	origin                    Point
	logical_size              Size
	min_size                  ?Size
	fullscreen_restore_bounds Bounds
	border_offset             WindowBorderOffset
	appearance                Appearance
	background_appearance     BackgroundAppearance
	scale_factor              f32
	restore_from_minimized    []Callback
	callbacks                 Callbacks
	frame_signal              Resource
	input_handler             []Resource
	ime_enabled               bool = true
	pending_surrogate         ?u16
	last_reported_modifiers   ?Modifiers
	last_reported_capslock    ?bool
	hovered                   bool
	last_visibility           ?Visibility
	direct_manipulation       Resource
	renderer                  Resource
	force_render_pending      bool
	click_state               ClickState
	current_cursor            ?u64
	cursor_visible            Resource
	nc_button_pressed         ?u32
	display                   Display
	invalidate_devices        Resource
	draw_coordinator          Resource
	fullscreen                ?StyleAndBounds
	initial_placement         ?WindowOpenStatus
	hwnd                      u64
	a11y                      []A11yState
	mouse_position            Point
}

pub struct WindowsWindowInner implements Owned, Drop {
pub:
	hwnd                   u64
	api                    Api
	dialog_owner           Resource
	drop_target_helper     Resource
	state                  SharedCell[WindowsWindowState]
	system_settings        Resource
	handle                 u64
	hide_title_bar         bool
	movable                bool
	resizable              bool
	minimizable            bool
	executor               Resource
	validation_number      u64
	main_receiver          Resource
	platform_window_handle u64
	parent                 ?u64
}

// Explicitly release the generic state cell from a concrete destructor so
// its renderer and callback payloads finalize with the last native window lease.
@[markused]
fn (mut inner WindowsWindowInner) drop() {
	inner.state.drop()
	inner.dialog_owner.drop()
	inner.drop_target_helper.drop()
	inner.system_settings.drop()
	inner.executor.drop()
	inner.main_receiver.drop()
	inner.api.drop()
}

fn contextual(failure IError, prefix string) IError {
	message := failure.msg().clone()
	result := error('${prefix}: ${message}')
	drop_owned(message)
	drop_owned(failure)
	return result
}

pub fn new_window_state(hwnd u64, context &CreateContext, native CreateStruct) !WindowsWindowState {
	api := &context.info.api
	scale := f32(native_int(api, Call{ kind: .dpi_for_window, hwnd: hwnd })) / f32(96)
	origin := logical_point(f32(native.x), f32(native.y), scale)
	logical_size := Size{f32(native.cx) / scale, f32(native.cy) / scale}
	renderer := native_owner(api, Call{ kind: .renderer_new, hwnd: hwnd, id: context.info.directx_devices.id(), bool_value: context.info.disable_direct_composition }) or { return contextual(err, 'Creating DirectX renderer') }
	manipulation := native_owner(api, Call{ kind: .direct_manipulation_new, hwnd: hwnd, float_value: scale }) or { return contextual(err, 'initializing Direct Manipulation') }
	return WindowsWindowState{
		origin:                    origin
		logical_size:              logical_size
		min_size:                  context.min_size
		fullscreen_restore_bounds: Bounds{ origin: origin, size: logical_size }
		appearance:                context.appearance
		scale_factor:              scale
		renderer:                  renderer
		direct_manipulation:       manipulation
		frame_signal:              native_owner(api, Call{ kind: .frame_signal_new })!
		click_state:               new_click_state(api)
		current_cursor:            context.info.current_cursor
		cursor_visible:            context.info.cursor_visible.clone()
		display:                   context.display
		invalidate_devices:        context.info.invalidate_devices.clone()
		draw_coordinator:          context.info.draw_coordinator.clone()
		hwnd:                      hwnd
	}
}

pub fn (state &WindowsWindowState) is_fullscreen() bool { return state.fullscreen != none }

pub fn (state &WindowsWindowState) is_maximized(api &Api) bool {
	return !state.is_fullscreen() && native_bool(api, Call{ kind: .is_zoomed, hwnd: state.hwnd })
}

pub fn (state &WindowsWindowState) bounds() Bounds {
	return Bounds{ origin: state.origin, size: state.logical_size }
}

// Source line 215: // Calculate the bounds used for saving and whether the window is maximized.
pub fn (state &WindowsWindowState) calculate_window_bounds(api &Api) (Bounds, bool) {
	response := logged(api, Call{ kind: .get_window_placement, hwnd: state.hwnd })

	return calculate_client_rect(response.placement.normal_position, &state.border_offset, state.scale_factor), response.placement.show_command == .show_maximized
}

pub fn (state &WindowsWindowState) window_bounds(api &Api) WindowBounds {
	bounds, maximized := state.calculate_window_bounds(api)
	if state.is_fullscreen() {
		return WindowBounds{ kind: .fullscreen, bounds: state.fullscreen_restore_bounds }
	}
	return WindowBounds{ kind: if maximized { .maximized } else { .windowed }, bounds: bounds }
}

// Source line 249: /// get the logical size of the app's drawable area.
// Source line 250: ///
// Source line 251: /// Currently, GPUI uses the logical size of the app to handle mouse interactions (such as
// Source line 252: /// whether the mouse collides with other elements of GPUI).
pub fn (state &WindowsWindowState) content_size() Size { return state.logical_size }

// Source line 259: /// Whether the window is being presented: shown and not minimized. Windows
// Source line 260: /// has no notification for a window fully covered by other windows, so
// Source line 261: /// that case reports `Visible`.
pub fn (inner &WindowsWindowInner) visibility() Visibility {
	return if is_window_presentable(&inner.api, inner.hwnd) { .visible } else { .hidden }
}

pub fn new_window_inner(context &CreateContext, hwnd u64, native CreateStruct) !WindowLease {
	state := new_window_state(hwnd, context, native)!
	return WindowLease{
		core: arc.new(WindowsWindowInner{
			hwnd:                   hwnd
			api:                    context.info.api.clone()
			state:                  shared_cell(state)
			dialog_owner:           native_owner(&context.info.api, Call{ kind: .dialog_owner_new, hwnd: hwnd })!
			drop_target_helper:     context.info.drop_target_helper.clone()
			system_settings:        native_owner(&context.info.api, Call{ kind: .system_settings_new })!
			handle:                 context.handle
			hide_title_bar:         context.hide_title_bar
			movable:                context.movable
			resizable:              context.resizable
			minimizable:            context.minimizable
			executor:               context.info.executor.clone()
			validation_number:      context.info.validation_number
			main_receiver:          context.info.main_receiver.clone()
			platform_window_handle: context.info.platform_window_handle
			parent:                 context.parent
		})
	}
}

pub fn (inner &'a WindowLease) system_settings['a]() &'a Resource {
	return &inner.borrow().system_settings
}

pub fn (inner &WindowLease) toggle_fullscreen() {
	inner.borrow().api.borrow().spawn(Job{ kind: .toggle_fullscreen, api: inner.borrow().api.clone(), owners: [inner.clone()], hwnd: inner.borrow().hwnd })
}

pub fn (inner &WindowLease) set_window_placement() ! {
	mut guard := write_recover(&inner.borrow().state)
	mut state := unsafe { guard.get() }
	status := state.initial_placement or {
		guard.drop()
		return
	}
	state.initial_placement = none
	guard.drop()
	api := &inner.borrow().api
	result := invoke(api, Call{ kind: .set_window_placement, hwnd: inner.borrow().hwnd, placement: status.placement }) or { return contextual(err, 'failed to set window placement') }
	drop_owned(result)
	match status.state {
		.maximized {
			shown := invoke(api, Call{ kind: .show_window, hwnd: inner.borrow().hwnd, show: .show_maximized })!
			drop_owned(shown)
		}
		.fullscreen { inner.toggle_fullscreen() }
		.windowed {}
	}
}
