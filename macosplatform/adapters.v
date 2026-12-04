// SPDX-License-Identifier: Apache-2.0
module macosplatform

import sync.arc

pub enum NativeOp {
	main_thread_marker
	register_class
	add_ivar
	add_method
	register_class_finish
	new_dispatcher
	new_text_system
	new_noop_text_system
	new_keyboard_layout
	keyboard_layout_id
	new_keyboard_mapper
	new_renderer_context
	new_background_executor
	new_foreground_executor
	general_pasteboard
	find_pasteboard
	new_notifications
	new_menu
	new_menu_item
	separator_item
	set_menu_delegate
	set_menu_title
	menu_add_item
	menu_set_submenu
	menu_set_title
	set_windows_menu
	set_services_menu
	set_main_menu
	new_action_menu_item
	disable_key_localization
	set_modifier_mask
	set_item_checked
	set_item_enabled
	set_item_tag
	bindings_for_action
	key_to_menu_equivalent
	os_version
	shared_application
	delegate
	new_delegate
	set_delegate
	set_platform_ivar
	clear_platform_ivar
	run_application
	run_loop
	terminate
	set_activation_policy
	spawn_process
	process_id
	current_exe
	activate
	hide
	hide_other_apps
	unhide_other_apps
	detect_graphical_environment
	primary_display
	all_displays
	screen_capture_sources
	active_window
	ordered_windows
	open_window
	effective_appearance
	native_appearance
	appearance_named
	set_appearance
	url_with_string
	open_url
	bundle_identifier
	application_for_bundle
	register_url_scheme
	open_panel
	save_panel
	panel_can_choose_directories
	panel_can_choose_files
	panel_multiple
	panel_create_directories
	panel_resolves_aliases
	panel_prompt
	panel_directory
	panel_name
	panel_begin
	panel_urls
	panel_url
	directory_url
	reveal_path
	run_open_command
	observe_thermal
	observe_power
	thermal_state
	power_mode
	begin_activity
	app_active
	app_hidden
	app_occlusion_visible
	key_window
	main_window
	window_number
	current_cursor
	native_cursor
	low_power_mode
	notification_show
	notification_dismiss
	notification_on_response
	main_bundle
	bundle_path
	auxiliary_executable
	recent_document
	set_cursor_style
	hide_cursor
	overlay_scrollbars
	pasteboard_read
	pasteboard_write
	write_credentials
	write_credentials_if_not_exists
	read_credentials
	delete_credentials
	user_default_exists
	user_default_set_false
	register_notification
	register_workspace_notification
	tis_copy_layout
	tis_copy_source
	tis_input_property
	uc_key_translate
	keyboard_type
	carbon_constant
}

pub struct NativeCall implements Owned {
pub:
	op            NativeOp
	objects       []arc.Arc[macosplatform.Resource]
	texts         []string
	bytes         []u8
	number        i64
	flag          bool
	modifiers     Modifiers
	style         CursorStyle
	handler       HandlerKind
	signature     NativeSignature
	window_params WindowParams
	notification  Notification
	clipboard     ClipboardItem
	translation   TranslationRequest
	platforms     []PlatformObject
	callbacks     []Callback
	handlers      []CompletionHandler
	cursor        []arc.Atomic[bool]
	actions       []Action
}

pub struct NativeReply implements Owned {
pub:
	objects        []arc.Arc[macosplatform.Resource]
	texts          []string
	bytes          []u8
	bindings       []Binding
	urls           []NativeUrl
	clipboard      []ClipboardItem
	number         i64
	flag           bool
	version        Version
	appearance     WindowAppearance
	thermal        ThermalState
	power          PowerMode
	translation    TranslationReply
	window_handles []u64
}

pub struct Host implements Copy {
pub:
	font_kit          bool
	screen_capture    bool
	call              fn (NativeCall) !NativeReply      = missing_native
	bindings          fn (&Resource, &Action) []Binding = missing_bindings
	enqueue           fn (Job, ExecutorKind) !Resource  = missing_queue
	detach            fn (Task)                         = missing_detach
	notification_send fn (NotificationRequest) Task     = missing_notification_send
	capture_sources   fn () Receiver                    = missing_capture_sources
	wait_io           fn () !      = missing_wait
	log               fn (&string) = missing_log
}

fn missing_native(call NativeCall) !NativeReply {
	op := call.op
	drop_owned(call)
	return error('missing macOS native adapter: ${op}')
}

fn missing_queue(job Job, _ ExecutorKind) !Resource {
	drop_owned(job)
	return error('missing macOS executor adapter')
}

fn missing_detach(task Task) { drop_owned(task) }

fn missing_notification_send(request NotificationRequest) Task {
	drop_owned(request)
	return failed_task('missing SystemNotificationState::send adapter')
}

fn missing_capture_sources() Receiver {
	signal := new_signal()
	signal.get().finish(failure('missing screen_capture::get_sources adapter'))
	return Receiver{ signal: signal }
}

fn missing_wait() ! { return error('missing macOS executor wait adapter') }

fn missing_log(_ &string) {}

fn missing_bindings(_ &Resource, _ &Action) []Binding {
	panic('missing Keymap::bindings_for_action adapter')
}

fn (host &Host) native(call NativeCall) arc.Arc[macosplatform.NativeReply] {
	return arc.new(host.call(call) or { panic(err) })
}

fn (host &Host) native_result(call NativeCall) !arc.Arc[macosplatform.NativeReply] {
	return arc.new(host.call(call)!)
}

fn (host &Host) perform(call NativeCall) {
	reply := host.native(call)
	drop_owned(reply)
}

fn (host &Host) object(call NativeCall) arc.Arc[macosplatform.Resource] {
	reply := host.native(call)
	defer { drop_owned(reply) }
	if reply.get().objects.len == 0 { panic('missing required macOS native object') }
	return reply.get().objects[0].clone()
}

fn (host &Host) optional_object(call NativeCall) []arc.Arc[macosplatform.Resource] {
	reply := host.native(call)
	defer { drop_owned(reply) }
	return clone_objects(&reply.get().objects)
}

fn (host &Host) flag(call NativeCall) bool {
	reply := host.native(call)
	value := reply.get().flag
	drop_owned(reply)
	return value
}

fn (host &Host) number(call NativeCall) i64 {
	reply := host.native(call)
	value := reply.get().number
	drop_owned(reply)
	return value
}

fn (host &Host) text(call NativeCall) string {
	reply := host.native(call)
	defer { drop_owned(reply) }
	if reply.get().texts.len == 0 { return '' }
	return reply.get().texts[0].clone()
}

fn (host &Host) log_message(message string) { host.log(&message) }

fn clone_objects(values &[]arc.Arc[macosplatform.Resource]) []arc.Arc[macosplatform.Resource] {
	mut output := []arc.Arc[macosplatform.Resource]{}
	for i := 0; i < values.len; i++ { output << values[i].clone() }
	return output
}
