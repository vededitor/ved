// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

// These requests correspond to Win32, DirectX, direct-manipulation, display,
// and sibling-module calls. Window state transitions remain in this module.
pub enum NativeCall {
	dpi_for_window
	renderer_new
	direct_manipulation_new
	frame_signal_new
	dialog_owner_new
	system_settings_new
	get_window_placement
	set_window_placement
	get_window_rect
	get_client_rect
	get_window_style
	set_window_style
	set_window_pos
	is_zoomed
	is_visible
	is_iconic
	is_cloaked
	show_window
	active_window
	foreground_window
	enable_window
	set_active_window
	set_focus
	send_alt_input
	set_foreground_window
	flash_window
	cursor_position
	screen_to_client
	modifiers
	capslock
	display_by_id
	primary_display
	system_appearance
	module_handle
	create_brush
	register_class
	set_non_rude
	remove_non_rude
	configure_dark_mode
	set_window_title
	os_build
	user32_module
	composition_function
	set_composition
	set_backdrop
	dialog_close
	revoke_drag_drop
	destroy_window
	default_window_procedure
	handle_message
	renderer_draw
	renderer_image
	renderer_atlas
	renderer_gpu_specs
	update_ime_position
	system_bell
	a11y_update
	a11y_raise
	query_drop_data
	get_drop_data
	drop_helper_enter
	drop_helper_over
	drop_helper_leave
	drop_helper_drop
	clock_ms
	double_click_width
	double_click_height
	double_click_interval
}

pub struct Call implements Owned {
pub:
	kind           NativeCall
	hwnd           u64
	id             u64
	other_id       u64
	flags          u32
	style          u32
	extended_style u32
	message        u32
	wparam         u64
	lparam         i64
	bool_value     bool
	int_value      int
	float_value    f32
	show           ShowCommand
	point          DevicePoint
	rect           Rect
	placement      Placement
	background     BackgroundAppearance
	appearance     Appearance
	accent         AccentPolicy
	text           string
}

pub struct Reply implements Owned {
pub mut:
	id          u64
	bool_value  bool
	int_value   i64
	float_value f32
	point       DevicePoint
	rect        Rect
	placement   Placement
	display     ?Display
	appearance  Appearance
	modifiers   Modifiers
	paths       []string
	resources   []Resource
	gpu         []GpuSpecs
	images      []Image
}

pub interface NativeApi {
	invoke(request &Call) !Reply
	create_window(request &CreateRequest, mut context CreateContext) !u64
	set_user_data(hwnd u64, weak WeakWindow)
	user_data(hwnd u64) ?WeakWindow
	clear_user_data(hwnd u64)
	register_drag_drop(hwnd u64, handler WindowsDragDropHandler) !
	spawn(job Job)
	prompt_channel() PromptChannel
	run_prompt(owner &Resource, sender &Resource, config &PromptConfig) !PromptResult
	send_prompt(sender &Resource, index int)
	wait_dialog_idle(owner &Resource)
	create_a11y(hwnd u64, focused bool, handler A11yActionHandler) !Resource
	update_a11y(adapter &Resource, update Resource) []Resource
	log_error(message &string)
}

fn invoke(api &Api, call Call) !Reply {
	return api.borrow().invoke(&call)
}

fn log_error(api &Api, failure IError) {
	message := failure.msg().clone()
	api.borrow().log_error(&message)
	drop_owned(message)
	drop_owned(failure)
}

fn logged(api &Api, call Call) Reply {
	return invoke(api, call) or {
		log_error(api, err)
		Reply{}
	}
}

fn effect(api &Api, call Call) {
	reply := logged(api, call)
	drop_owned(reply)
}

fn native_bool(api &Api, call Call) bool {
	reply := logged(api, call)

	return reply.bool_value
}

fn native_int(api &Api, call Call) i64 {
	reply := logged(api, call)

	return reply.int_value
}

fn native_id(api &Api, call Call) u64 {
	reply := logged(api, call)

	return reply.id
}

fn native_owner(api &Api, call Call) !Resource {
	mut reply := invoke(api, call)!

	if reply.resources.len == 0 { return error('native adapter did not return its resource owner') }
	return reply.resources.pop()
}
