module windowsplatform

import sync.arc

pub enum LogLevel {
	debug
	info
	warn
	error
}

// Each operation is one imported native/GPUI API, never a source-local loop.
pub enum NativeOp {
	ole_initialize
	ole_uninitialize
	directwrite_new
	noop_text_system_new
	priority_queue_new
	random_validation
	register_class
	dispatcher_new
	draw_coordinator_new
	load_cursor
	background_executor_new
	foreground_executor_new
	drop_target_helper_new
	get_system_power_status
	environment_variable
	get_current_package_full_name
	get_module_handle
	load_icon
	destroy_window
	unregister_suspend_resume
	unregister_power_setting
	register_suspend_resume
	register_power_setting
	post_message
	send_message
	default_window_procedure
	get_active_window
	lookup_window
	window_new
	window_key_down
	window_is_presentable
	redraw_window
	directx_new
	device_removed_reason
	vsync_provider_new
	wait_vsync
	capture_frame_signal
	record_frame_signal
	take_frame_signal
	sleep_millis
	graphical_environment
	get_window_station
	get_user_object_flags
	get_message
	translate_message
	dispatch_message
	peek_paint_message
	peek_input_message
	monotonic_millis
	queue_try_pop
	dispatcher_wake_store
	dispatcher_window
	run_runnable
	post_quit
	flush_log
	process_exit
	keyboard_layout
	unknown_keyboard_layout
	keyboard_mapper
	displays
	primary_display
	system_appearance
	screen_capture_sources
	menu_owned
	dock_menu_new
	jump_list_new
	update_jump_list
	action_boxed_clone
	notification_state_new
	set_app_user_model_id
	show_notification
	dismiss_notification
	notification_response
	current_exe
	process_id
	powershell
	spawn_process
	path_parent
	canonicalize_path
	simplify_path
	shell_execute
	desktop_folder
	parse_display_name
	open_folder_and_select_items
	file_open_dialog_new
	file_save_dialog_new
	dialog_set_options
	dialog_set_ok_button_label
	dialog_show
	dialog_get_results
	array_count
	array_item
	shell_item_display_name
	create_shell_item
	dialog_set_folder
	dialog_set_file_name
	dialog_set_file_types
	dialog_get_result
	ui_settings_new
	auto_hide_scrollbars
	set_cursor
	clipboard_write
	clipboard_read
	credentials_target_name
	system_time_filetime
	credential_write
	credential_read
	credential_delete
	power_set_request
	power_clear_request
	close_handle
}

pub struct NativeCall {
pub:
	op            NativeOp
	hwnd          u64
	message       Message
	objects       []Object
	values        []u64
	strings       []string
	paths         []NativeString
	entries       []WorkspaceEntry
	dock          []DockDescription
	commands      []CommandSpec
	credentials   []CredentialsWrite
	creation      []WindowCreationInfo
	window_params []WindowParams
	callbacks     []arc.Arc[windowsplatform.Callback]
	cursor        CursorStyle
	boolean       bool
}

pub struct NativeReply {
pub:
	present        bool
	boolean        bool
	number         u64
	integer        i64
	text           string
	native_strings []NativeString
	objects        []Object
	windows        []WindowRecord
	messages       []Message
	entries        []WorkspaceEntry
	credentials    []CredentialBuffer
	dock_menus     []DockMenu
	environment    GraphicalEnvironment
	appearance     Appearance
	status         FailureKind
}

pub struct DialogRequest implements IClone {
pub:
	save           bool
	options        PathPromptOptions
	directory      NativeString
	suggested_name ?string
	owners         []Object
}

pub struct Backend {
pub:
	resource        NativeResource
	call            fn (&NativeResource, &NativeCall) !NativeReply = missing_native
	log             fn (&NativeResource, LogLevel, &string)        = default_log
	create_window   fn (&NativeResource, &Environment, &PlatformWindowSpec, mut CreationContext) !u64 = missing_create_window
	get_userdata    fn (&NativeResource, u64) ?WeakInner                                  = missing_get_userdata
	set_userdata    fn (&NativeResource, u64, WeakInner) !                                = missing_set_userdata
	take_userdata   fn (&NativeResource, u64) ?WeakInner                                  = missing_take_userdata
	spawn_vsync     fn (&NativeResource, VSyncWorker) !                                   = missing_spawn_vsync
	schedule        fn (&NativeResource, QueueKind, WeakJob) !NativeResource              = missing_schedule
	detach          fn (&NativeResource, Job, NativeResource) !                           = missing_detach
	recover_devices fn (&NativeResource, &Environment, fn (&Environment) !Object) !Object = missing_recover_devices
	power_create    fn (&NativeResource, u32, u32, &[]u16) !u64                    = missing_power_create
	show_dialog     fn (&NativeResource, &Environment, &DialogRequest) !TaskResult = missing_show_dialog
}

pub struct Environment implements IClone, Drop {
	owner arc.Arc[windowsplatform.Backend]
}

pub fn new_environment(backend Backend) Environment {
	return Environment{ owner: arc.new(backend) }
}

@[markused]
fn (mut environment Environment) drop() { environment.owner.drop() }

pub fn (environment &Environment) strong_count() uint { return environment.owner.strong_count() }

fn missing_native(_ &NativeResource, call &NativeCall) !NativeReply {
	return error('missing windowsplatform native dependency: ${call.op}')
}

fn default_log(_ &NativeResource, level LogLevel, text &string) {
	eprintln('windowsplatform ${level}: ${*text}')
}

fn missing_create_window(_ &NativeResource, _ &Environment, _ &PlatformWindowSpec, mut _ CreationContext) !u64 {
	return error('missing windowsplatform CreateWindowExW dependency')
}

fn missing_get_userdata(_ &NativeResource, _ u64) ?WeakInner {
	panic('missing windowsplatform GetWindowLongPtrW dependency')
}

fn missing_set_userdata(_ &NativeResource, _ u64, owner WeakInner) ! {
	drop_owned(owner)
	return error('missing windowsplatform SetWindowLongPtrW dependency')
}

fn missing_take_userdata(_ &NativeResource, _ u64) ?WeakInner {
	panic('missing windowsplatform clear GWLP_USERDATA dependency')
}

fn missing_spawn_vsync(_ &NativeResource, worker VSyncWorker) ! {
	drop_owned(worker)
	return error('missing windowsplatform VSyncProvider thread spawn dependency')
}

fn missing_schedule(_ &NativeResource, _ QueueKind, job WeakJob) !NativeResource {
	drop_owned(job)
	return error('missing windowsplatform executor spawn dependency')
}

fn missing_detach(_ &NativeResource, job Job, resource NativeResource) ! {
	drop_owned(job)
	drop_owned(resource)
	return error('missing windowsplatform executor detach dependency')
}

fn missing_recover_devices(_ &NativeResource, _ &Environment, _ fn (&Environment) !Object) !Object {
	return error('missing windowsplatform try_to_recover_from_device_lost dependency')
}

fn missing_power_create(_ &NativeResource, _ u32, _ u32, _ &[]u16) !u64 {
	return error('missing windowsplatform PowerCreateRequest dependency')
}

fn missing_show_dialog(_ &NativeResource, _ &Environment, _ &DialogRequest) !TaskResult {
	return error('missing windowsplatform WindowsDialog.show_dialog dependency')
}

pub fn (environment &Environment) call(call NativeCall) !NativeReply {
	defer { drop_owned(call) }
	return environment.owner.get().call(&environment.owner.get().resource, &call)
}

fn (environment &Environment) log(level LogLevel, message string) {
	environment.owner.get().log(&environment.owner.get().resource, level, &message)
}

fn (environment &Environment) log_call(call NativeCall) {
	_ := environment.call(call) or {
		environment.log(.error, err.msg())
		return
	}
}

fn required_object(reply NativeReply, operation string) !Object {
	if reply.objects.len == 0 { return error('${operation} returned no native object') }
	return reply.objects[0].clone()
}

fn (environment &Environment) object(call NativeCall) !Object {
	op := call.op
	return required_object(environment.call(call)!, op.str())
}

fn (environment &Environment) post(message Message) ! {
	_ := environment.call(NativeCall{ op: .post_message, hwnd: message.hwnd, message: message })!
}

fn (environment &Environment) send(message Message) ! {
	_ := environment.call(NativeCall{ op: .send_message, hwnd: message.hwnd, message: message })!
}

fn (environment &Environment) default_proc(message &Message) !i64 {
	return environment.call(NativeCall{ op: .default_window_procedure, hwnd: message.hwnd, message: message.clone() })!.integer
}
