module windowsplatform

import sync.arc

pub const credential_blob_limit = 5 * 512
pub const platform_window_class_name = 'Zed::PlatformWindow'
pub const main_task_timeout_ms = u64(10)

pub enum OperatingSystem {
	windows
}

pub enum PlatformTarget {
	native
}

pub struct PlatformInfo {
pub:
	os     OperatingSystem
	target PlatformTarget
}

pub enum ThermalState {
	nominal
}

pub enum PowerMode {
	high_power
	low_power
}

pub enum Appearance {
	light
	dark
	vibrant_light
	vibrant_dark
}

pub enum CursorStyle {
	arrow
	ibeam
	crosshair
	pointing_hand
	resize_left_right
	resize_up_down
	other
}

pub enum QueueKind {
	foreground
	background
}

pub enum WindowingMode {
	headless
	windowed
}

pub struct GraphicalEnvironment implements IClone {
pub:
	session_id ?u32
}

pub struct WindowingRequest implements IClone {
pub:
	mode        WindowingMode
	environment GraphicalEnvironment
}

// Windows paths/arguments are UTF-16 code units, including unpaired surrogates.
// They must not round-trip through UTF-8 merely to cross an adapter boundary.
pub struct NativeString implements IClone {
pub:
	units []u16
}

pub struct WorkspaceEntry implements IClone {
pub:
	paths []NativeString
}

pub struct MenuItem implements IClone {
pub:
	object Object
}

pub struct Menu implements IClone {
pub:
	object Object
}

pub struct DockMenu implements IClone {
pub:
	name        string
	description string
	action      Object
}

pub struct DockDescription implements IClone {
pub:
	name        string
	description string
}

pub struct ClipboardItem implements IClone {
pub:
	object Object
}

pub struct SystemNotification implements IClone {
pub:
	object Object
}

pub struct WindowParams implements IClone {
pub:
	object Object
}

pub struct PathPromptOptions implements IClone {
pub:
	multiple    bool
	directories bool
	prompt      ?string
}

pub struct AppIdentity implements IClone {
pub:
	identifier string
	name       string
}

pub struct Credentials implements IClone {
pub:
	username string
	password []u8
}

pub enum FailureKind {
	other
	not_found_hresult
	cancelled_hresult
	file_not_found_raw
	insufficient_buffer
	no_package
}

pub struct NativeFailure implements IError {
pub:
	kind        FailureKind
	message     string
	native_code int
}

pub fn (failure NativeFailure) msg() string { return failure.message.clone() }

pub fn (failure NativeFailure) code() int { return failure.native_code }

fn failure_is(err IError, kind FailureKind) bool {
	if err is NativeFailure { return err.kind == kind }
	return false
}

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = missing_release
mut:
	released bool
}

fn missing_release(id u64) {
	if id != 0 { panic('missing windowsplatform native resource release dependency') }
}

@[markused]
fn (mut resource NativeResource) drop() {
	if resource.released { return }
	resource.released = true
	resource.release(resource.id)
}

pub struct NativeHandle {
pub:
	resource NativeResource
	raw      u64
}

pub struct Object implements IClone, Drop {
	owner arc.Arc[windowsplatform.NativeHandle]
}

pub fn new_object(resource NativeResource, raw u64) Object {
	return Object{ owner: arc.new(NativeHandle{ resource: resource, raw: raw }) }
}

pub fn (object &Object) raw() u64 { return object.owner.get().raw }

pub fn (object &Object) strong_count() uint { return object.owner.strong_count() }

pub fn (object &'a Object) native_handle['a]() &'a NativeHandle { return object.owner.get() }

@[markused]
fn (mut object Object) drop() { object.owner.drop() }

pub struct Platform implements Owned, Drop {
	owner arc.Arc[windowsplatform.PlatformCell]
mut:
	closed bool
}

pub struct Inner implements IClone, Drop {
	owner arc.Arc[windowsplatform.InnerCell]
}

pub struct WeakInner implements IClone, Drop {
	owner arc.Weak[windowsplatform.InnerCell]
}

pub struct WindowCollection implements IClone, Drop {
	owner arc.Arc[windowsplatform.WindowsCell]
}

pub struct WeakWindows implements IClone, Drop {
	owner arc.Weak[windowsplatform.WindowsCell]
}

pub struct Flag implements IClone, Drop {
	owner arc.Arc[windowsplatform.AtomicFlag]
}

pub struct TrackedWindow implements IClone {
pub:
	handle       u64
	frame_signal Object
	presentable  Flag
}

pub fn (window &TrackedWindow) as_raw() u64 { return window.handle }

pub struct WindowRecord implements IClone {
pub:
	handle        u64
	entity        u64
	hovered       bool
	objects       []Object
	dialog_owners []Object
	frame_signals []Object
}

pub struct WindowCreationInfo implements IClone {
pub:
	icon                       u64
	executor                   Object
	current_cursor             ?u64
	cursor_visible             Flag
	drop_target_helper         Object
	validation_number          u64
	main_receiver              Object
	platform_window_handle     u64
	disable_direct_composition bool
	directx_devices            Object
	invalidate_devices         Flag
	draw_coordinator           Object
}

// Symbolic message identifiers are translated to their Win32/crate constants
// by the native adapter. raw_message retains unknown identifiers for logging.
pub enum MessageKind {
	other
	nc_create
	nc_destroy
	key_down
	sys_key_down
	power_broadcast
	display_change
	query_end_session
	end_session
	close_one_window
	task_dispatched
	dock_menu_action
	keyboard_layout_changed
	displays_changed
	gpu_device_lost
	presentability_changed
	force_update_window
	cursor_style_changed
}

pub enum PowerEvent {
	other
	suspend
	resume_automatic
	setting_change
}

pub struct PowerSetting implements IClone {
pub:
	present              bool
	guid_is_power_saving bool
	data_length          u32
	data                 []u8
}

pub struct Message implements IClone {
pub:
	hwnd          u64
	kind          MessageKind
	raw_message   u32
	wparam        u64
	lparam        i64
	power_event   PowerEvent
	power_setting PowerSetting
	objects       []Object
}

pub struct Handled {
pub:
	present bool
	value   i64
}

fn handled(value i64) Handled { return Handled{ present: true, value: value } }

pub enum CallbackKind {
	open_urls
	quit
	reopen
	app_menu_action
	will_open_app_menu
	validate_app_menu_command
	keyboard_layout_change
	system_sleep
	system_wake
	low_power_mode_change
	displays_changed
	system_notification_response
	finish_launching
}

pub struct CallbackEvent implements IClone {
pub:
	kind    CallbackKind
	strings []string
	objects []Object
}

pub struct CallbackReply {
pub:
	boolean bool
}

pub struct Callback {
pub:
	resource NativeResource
	invoke   fn (&NativeResource, &Inner, &CallbackEvent) !CallbackReply = missing_callback
}

fn missing_callback(_ &NativeResource, _ &Inner, event &CallbackEvent) !CallbackReply {
	return error('missing windowsplatform callback dependency: ${event.kind}')
}

struct CallbackSlot {
mut:
	owners []arc.Arc[windowsplatform.Callback]
}

pub struct PlatformSnapshot implements IClone {
pub:
	headless                   bool
	windowed                   bool
	handle                     u64
	icon                       u64
	validation_number          u64
	disable_direct_composition bool
	has_package_identity       bool
	initial_windowing          ?WindowingMode
	vsync_running              bool
	low_power_mode             bool
	current_cursor             ?u64
	cursor_visible             bool
	app_identity               ?AppIdentity
}

pub struct CredentialBuffer {
pub:
	allocation       Object
	username_present bool
	username         []u16
	password_present bool
	password         []u8
	password_size    u32
}

pub struct CredentialsWrite implements IClone {
pub:
	username        []u16
	target_name     []u16
	password        []u8
	last_written    u64
	flags           u32
	credential_type u32 = 1
	persist         u32 = 2
}

pub struct CommandSpec implements IClone {
pub:
	program     NativeString
	arguments   []NativeString
	environment map[string]NativeString
}

pub struct TaskResult {
pub:
	present     bool
	paths       []NativeString
	entries     []WorkspaceEntry
	credentials []Credentials
	objects     []Object
pub mut:
	activities []PowerRequest
}

pub struct TaskPoll {
pub:
	ready bool
pub mut:
	results []TaskResult
}

pub struct Task implements Owned, Drop {
mut:
	jobs     []Job
	result   arc.Arc[windowsplatform.ResultCell]
	cancel   Flag
	leases   []NativeResource
	backend  Environment
	detached bool
	released bool
}

pub struct Job implements IClone, Drop {
	owner arc.Arc[windowsplatform.JobCell]
}

pub struct WeakJob implements IClone, Drop {
	owner arc.Weak[windowsplatform.JobCell]
}

pub enum JobKind {
	quit
	restart
	open_url
	reveal_path
	open_with_system
	jump_list
	write_credentials
	read_credentials
	delete_credentials
	open_dialog
	save_dialog
}

pub struct VSyncWorker implements Owned, Drop {
mut:
	devices           []Object
	stop              Flag
	windows           WeakWindows
	invalidate        Flag
	platform_window   u64
	validation_number u64
	backend           Environment
	released          bool
}

pub struct CreationContext {
pub:
	windows           WeakWindows
	validation_number u64
pub mut:
	senders     []Object
	receivers   []Object
	devices     []Object
	dispatchers []Object
	inners      []Inner
	errors      []string
}

pub struct PlatformWindowSpec {
pub:
	extended_style u32
	class_name     string
	style          u32
	x              int
	y              int
	width          int
	height         int
	parent         u64
	menu           u64
	instance       u64
}
