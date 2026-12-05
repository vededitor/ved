// SPDX-License-Identifier: GPL-3.0-or-later
module copilotsignin

import sync.arc

pub const copilot_sign_up_url = 'https://github.com/features/copilot'
pub const error_label = 'Copilot Edit Predictions had issues starting. You can try reinstalling it and signing in again.'

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() {
	if !lease.released {
		lease.released = true
		lease.release(lease.id)
	}
}

pub struct Entity implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease] @[required]
}

pub type WeakEntity = arc.Weak[NativeLease]

pub fn entity(lease NativeLease) Entity { return Entity{ owner: arc.new(lease) } }

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

pub fn (value &Entity) id() u64 { return value.owner.get().id }

pub fn (value &Entity) downgrade() WeakEntity { return value.owner.downgrade() }

pub fn (value &Entity) strong_count() int { return value.owner.strong_count() }

pub fn (value &'a Entity) borrowed_resource['a]() &'a NativeLease { return value.owner.get() }

pub fn (mut value Entity) drop() { value.owner.drop() }

// The missing serde_json::Value stays a typed immutable native value. Only the
// imported JSON decoder interprets it; source request/response branches are local.
pub struct JsonValue implements Owned, IClone {
pub:
	native Entity @[required]
}

pub struct Command implements Owned, IClone {
pub:
	title         string
	command       string
	has_arguments bool
	arguments     []JsonValue
}

pub type ProgressToken = int | string

pub struct ExecuteCommandParams implements Owned {
pub mut:
	command         string
	arguments       []JsonValue
	work_done_token ?ProgressToken
}

pub fn (mut params ExecuteCommandParams) release() {
	params.command = ''
	params.arguments = []JsonValue{}
	params.work_done_token = none
}

pub struct PromptUserDeviceFlow implements Owned, IClone {
pub:
	user_code string
	command   Command
}

pub struct DeviceFlow implements Owned, IClone {
pub:
	device_code      string
	user_code        string
	verification_uri string
	interval         u64
}

pub enum StatusKind {
	starting
	error
	disabled
	signed_out
	signing_in
	unauthorized
	authorized
}

pub struct Status implements Owned, IClone {
pub:
	kind StatusKind = .disabled
	// Exactly one shared native Task<()> when Starting, otherwise empty.
	starting_tasks      []Entity
	prompts             []PromptUserDeviceFlow
	awaiting_signing_in bool
	message             string
}

pub enum ChatStatusKind {
	starting
	signed_out
	signing_in
	authorized
	error
}

pub struct ChatStatus implements Owned, IClone {
pub:
	kind        ChatStatusKind
	device_flow DeviceFlow
	message     string
}

pub enum SignInStatusKind {
	ok
	maybe_ok
	already_signed_in
	not_authorized
	not_signed_in
}

pub struct SignInStatus implements Owned, IClone {
pub:
	kind SignInStatusKind
	user ?string
}

pub struct WindowHandle {
pub:
	id u64
}

pub struct Bounds {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub struct WindowOptions implements Owned {
pub:
	bounds               Bounds
	floating             bool
	resizable            bool
	movable              bool
	transparent_titlebar bool
	title                ?string
	app_id               ?string
}

pub enum Product {
	prediction
	chat
}

pub enum Observation {
	code_verification
	chat_verification
	prediction_configuration
	chat_configuration
}

pub enum TaskState {
	pending
	ready
	failed
}

pub struct TaskResult implements Owned {
pub:
	state       TaskState
	error       string
	debug_error string
}

pub struct ExecuteResponse implements Owned {
pub mut:
	state  TaskState
	values []JsonValue
	error  string
}

pub fn (mut response ExecuteResponse) release() {
	response.values = []JsonValue{}
	response.error = ''
}

pub enum ToastId {
	copilot_status
}

pub struct ToastCallback implements Owned {
pub:
	workspace Entity @[required]
	message   ?string
}

pub struct WindowFactory implements Owned {
pub:
	product Product
	model   Entity @[required]
}

pub type Verification = CopilotCodeVerification | CopilotChatCodeVerification

pub struct DismissHook implements Owned {
pub:
	product Product
	window  WindowHandle
	owner   WeakEntity @[required]
}

// An owned closure environment models Box<dyn Fn(&mut App) -> bool + 'static>.
pub struct Authentication implements Owned {
pub:
	environment Entity @[required]
	call        fn (&NativeLease, mut Host) bool @[required]
}

pub struct CopilotCodeVerification implements Owned {
pub:
	identity     Entity @[required]
	window       WindowHandle
	focus        Entity      @[required]
	copilot      Entity      @[required]
	subscription NativeLease @[required]
pub mut:
	status          Status
	connect_clicked bool
	sign_up_url     ?string
}

pub struct CopilotChatCodeVerification implements Owned {
pub:
	identity     Entity @[required]
	window       WindowHandle
	focus        Entity      @[required]
	copilot_chat Entity      @[required]
	subscription NativeLease @[required]
pub mut:
	status          ChatStatus
	connect_clicked bool
}

pub enum ConfigurationMode {
	chat
	edit_prediction
}

pub struct ConfigurationView implements Owned {
pub:
	identity         Entity         @[required]
	is_authenticated Authentication @[required]
	edit_prediction  bool
	subscriptions    []NativeLease
pub mut:
	copilot_status []Status
	chat_status    []ChatStatus
	/// When `true`, renders a compact control suitable for an inline settings
	/// row: no explanatory labels (those live in the row's left column) and
	/// content-sized buttons instead of full-width ones.
	is_compact bool
}

pub interface Host {
mut:
	copilot_status(model &Entity) Status
	chat_status(model &Entity) ChatStatus
	start_copilot(model &Entity, sign_in bool, force bool)
	sign_in(model &Entity) Entity
	sign_out(model &Entity) Entity
	reinstall(model &Entity) Entity
	chat_sign_in(model &Entity)
	chat_sign_out(model &Entity) Entity
	detach_task(task Entity, log_errors bool)
	poll_unit(task &Entity) bool
	poll_result(task &Entity) TaskResult
	spawn_startup(task StartupContinuation)
	spawn_sign_out(task SignOutContinuation)
	spawn_execute(task ExecuteContinuation)
	window_alive(window WindowHandle) bool
	window_bounds(window WindowHandle) Bounds
	app_id() string
	open_window(options WindowOptions, factory WindowFactory) !
	workspace_for_window(window WindowHandle) ?Entity
	defer_toast(callback ToastCallback)
	show_toast(workspace &Entity, id ToastId, message string)
	dismiss_toast(workspace &Entity, id ToastId)
	show_error(workspace &Entity, message string)
	log_error(message string)
	register_window_should_close(window WindowHandle, product Product)
	subscribe_dismiss(hook DismissHook) NativeLease
	detach_subscription(subscription NativeLease)
	observe_model(model &Entity, target WeakEntity, observation Observation) NativeLease
	new_focus() Entity
	notify(target &Entity)
	emit_dismiss(target &Entity)
	remove_window(window WindowHandle)
	focus(window WindowHandle, handle &Entity)
	read_clipboard() ?string
	write_clipboard(text string)
	refresh(window WindowHandle)
	open_url(url string)
	request_timeout_ms() u64
	language_server(model &Entity) ?Entity
	begin_execute_command(server &Entity, params ExecuteCommandParams, timeout_ms u64) Entity
	poll_execute_command(request &Entity) ExecuteResponse
	decode_sign_in_status(value &JsonValue) !SignInStatus
	update_sign_in_status(model &Entity, status SignInStatus)
	try_app_state() ?Entity
	global_app_state() Entity
	try_get_or_init_copilot(app_state &Entity) ?Entity
	try_global_copilot() ?Entity
	global_chat() ?Entity
}
