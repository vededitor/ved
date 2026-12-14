// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import modules.llm.chatcompletion
import sync.arc

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

fn no_release(_ u64) {}

@[markused]
fn (mut resource Resource) drop() {
	if !resource.released {
		resource.release(resource.id)
		resource.released = true
	}
}

pub struct Text implements IClone {
pub:
	value string
}

pub struct OptionalText implements IClone {
pub:
	present bool
	value   string
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct Anchor implements Copy {
pub:
	id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct Command implements IClone {
pub:
	command   string
	arguments []chatcompletion.JsonValue
}

pub struct BufferSnapshot implements IClone {
pub:
	native  arc.Arc[copilotclient.Resource]
	version u64
	text    string
}

fn (snapshot &BufferSnapshot) clone() BufferSnapshot {
	return BufferSnapshot{ native: snapshot.native.clone(), version: snapshot.version, text: snapshot.text.clone() }
}

pub struct BufferInfo implements IClone {
pub:
	local_path  OptionalText
	language_id OptionalText
	version     u64
}

pub struct Edit implements Copy {
pub:
	old_start        Point
	old_end          Point
	new_start        Point
	new_start_offset int
	new_end_offset   int
}

pub struct ContentChange implements IClone {
pub:
	range PointRange
	text  string
}

pub struct BufferSettings implements Copy {
pub:
	tab_size  u32 = 4
	hard_tabs bool
}

pub enum CompletionSource {
	next_edit_suggestion
	inline_completion
}

pub struct EditPrediction implements IClone {
pub:
	buffer   arc.Arc[copilotclient.Resource]
	range    AnchorRange
	text     string
	command  []Command
	snapshot BufferSnapshot
	source   CompletionSource
}

fn (prediction &EditPrediction) clone() EditPrediction {
	return EditPrediction{ buffer: prediction.buffer.clone(), range: prediction.range, text: prediction.text.clone(), command: prediction.command.clone(), snapshot: prediction.snapshot.clone(), source: prediction.source }
}

pub struct Completion implements IClone {
pub:
	uuid  string
	range AnchorRange
	text  string
}

pub struct CopilotSettings implements IClone {
pub:
	proxy                        ?string
	proxy_no_verify              ?bool
	enterprise_uri               ?string
	enable_next_edit_suggestions ?bool
}

pub struct Settings implements IClone {
pub:
	ai_disabled         bool
	provider_is_copilot bool
	copilot             CopilotSettings
	request_timeout_ms  u64 = 120000
}

pub struct Environment implements IClone {
pub:
	present bool
	values  map[string]string
}

pub enum NativeSignInKind {
	ok
	maybe_ok
	already_signed_in
	not_authorized
	not_signed_in
}

pub struct NativeSignInStatus implements IClone {
pub:
	kind NativeSignInKind
	user OptionalText
}

pub struct DeviceFlow implements IClone {
pub:
	user_code        string
	verification_uri string
}

pub enum StatusKind {
	disabled
	starting
	error
	signed_out
	signing_in
	unauthorized
	authorized
}

pub struct Status implements IClone {
pub:
	kind                StatusKind
	tasks               []SharedTask
	errors              []arc.Arc[copilotclient.Text]
	prompt              []DeviceFlow
	awaiting_signing_in bool
}

fn (status &Status) clone() Status {
	mut tasks := []SharedTask{}
	for i := 0; i < status.tasks.len; i++ { tasks << status.tasks[i].clone() }
	mut errors := []arc.Arc[copilotclient.Text]{}
	for i := 0; i < status.errors.len; i++ { errors << status.errors[i].clone() }
	return Status{ kind: status.kind, tasks: tasks, errors: errors, prompt: status.prompt.clone(), awaiting_signing_in: status.awaiting_signing_in }
}

pub fn (status &Status) is_authorized() bool { return status.kind == .authorized }

pub fn (status &Status) is_configured() bool {
	return status.kind in [.starting, .error, .signing_in, .authorized]
}

pub enum ServerKind {
	disabled
	starting
	error
	running
}

struct SignInState implements Owned {
mut:
	kind                StatusKind = .signed_out
	prompt              []DeviceFlow
	tasks               []SharedTask
	awaiting_signing_in bool
}

struct RunningServer implements Owned {
mut:
	lsp        arc.Arc[copilotclient.Resource]
	sign_in    SignInState
	registered []RegisteredBuffer
}

struct Server implements Owned {
mut:
	kind    ServerKind
	tasks   []SharedTask
	errors  []arc.Arc[copilotclient.Text]
	running []RunningServer
}

struct TrackedBuffer implements Owned {
	id   u64
	weak arc.Weak[copilotclient.Resource]
}

struct RegisteredBuffer implements Owned {
mut:
	id               u64
	uri              string
	language_id      string
	snapshot         BufferSnapshot
	snapshot_version i32
	subscriptions    []Resource
	pending          []ClientTask
}

pub enum Event {
	signed_in
	signed_out
}

pub enum BufferEvent {
	edited
	saved
	file_handle_changed
	language_changed
	other
}

pub enum RequestKind {
	check_status
	sign_in
	sign_out
	next_edit_suggestions
	inline_completions
	execute_command
}

pub struct LspRequest implements Owned {
pub:
	kind              RequestKind
	local_checks_only bool
	uri               string
	version           i32
	position          Point
	automatic         bool
	tab_size          u32
	insert_spaces     bool
	command           string
	arguments         []chatcompletion.JsonValue
}

pub struct NativeCompletion implements IClone {
pub:
	range   PointRange
	text    string
	command []Command
}

pub struct LspResponse implements IClone {
pub:
	sign_in     NativeSignInStatus
	prompt      DeviceFlow
	completions []NativeCompletion
}

pub struct ResponsePoll implements Owned {
pub:
	ready         bool
	response      LspResponse
	error_message string
}

pub enum NotificationKind {
	did_focus
	did_open
	did_change
	did_save
	did_close
	did_change_configuration
}

pub struct Notification implements Owned {
pub:
	kind          NotificationKind
	uri           OptionalText
	language_id   string
	version       i32
	text          string
	changes       []ContentChange
	configuration chatcompletion.JsonValue
}

pub struct LanguageServerBinary implements Owned {
pub:
	path        string
	arguments   []string
	environment Environment
}

pub struct Initialization implements Owned {
pub:
	editor_name           string = 'zed'
	editor_version        string
	plugin_name           string = 'zed-copilot'
	plugin_version        string = '0.0.1'
	show_document_support bool   = true
	default_flag_one      bool
	default_flag_two      bool
	configuration         chatcompletion.JsonValue
}

pub enum SubscriptionKind {
	app_quit
	project_focus
	global_auth
	settings
	self_notify
	buffer_event
	buffer_release
	server_status
	show_document
}

pub struct SubscriptionSpec implements Owned {
pub:
	kind      SubscriptionKind
	target    arc.Weak[copilotclient.ClientCell]
	source_id u64
}

pub struct AppState implements Owned {
pub:
	fs           arc.Arc[copilotclient.Resource]
	node_runtime arc.Arc[copilotclient.Resource]
}

pub struct Host implements Copy {
pub:
	settings            fn () Settings                           = default_settings
	env                 fn (&string) ?string                     = absent_env
	editor_version      fn () string                             = default_editor_version
	platform            fn () string                             = default_platform
	architecture        fn () string                             = default_architecture
	copilot_dir         fn () string                             = missing_directory
	next_server_id      fn () u64                                = zero_id
	notify              fn (u64)                                 = no_release
	emit                fn (u64, Event)                          = no_event
	log                 fn (&string)                             = ignore_log
	show_reinstall      fn (bool)                                = ignore_visibility
	get_global          fn () ?arc.Arc[copilotclient.ClientCell] = absent_global
	set_global          fn (arc.Arc[copilotclient.ClientCell])   = missing_global
	remove_global       fn () = ignore_action
	subscribe           fn (SubscriptionSpec) !Resource                         = missing_subscription
	detach_subscription fn (Resource)                                           = missing_detach_subscription
	enqueue             fn (Job) !Resource                                      = missing_enqueue
	detach_task         fn (ClientTask)                                         = missing_detach_task
	wait_for_jobs       fn () !                                                 = missing_wait
	npm_latest          fn (&Resource, &string) !string                         = missing_npm_latest
	npm_should_install  fn (&Resource, &string, &string, &string, &string) bool = missing_npm_should_install
	npm_install         fn (&Resource, &string, &[]string) !                    = missing_npm_install
	create_dir          fn (&Resource, &string) !    = missing_create_dir
	is_file             fn (&Resource, &string) bool = missing_is_file
	remove_all_matching fn (&string)                 = missing_remove_all
	new_server          fn (u64, &string, LanguageServerBinary, &string) !arc.Arc[copilotclient.Resource]          = missing_server
	initialize          fn (arc.Arc[copilotclient.Resource], Initialization, u64) !arc.Arc[copilotclient.Resource] = missing_initialize
	begin_request       fn (&Resource, LspRequest, u64) !Resource = missing_request
	poll_response       fn (&Resource) !ResponsePoll              = missing_poll
	wait_io             fn () !                             = missing_wait
	notify_lsp          fn (&Resource, Notification) !      = missing_notification
	shutdown            fn (&Resource, bool) !              = missing_shutdown
	open_url            fn (&string)                        = ignore_log
	focus_path          fn (u64, u64) ?string               = missing_focus_path
	file_uri            fn (&string) !string                = missing_uri
	parse_uri           fn (&string) !string                = missing_uri
	buffer_info         fn (&Resource) !BufferInfo          = missing_buffer_info
	snapshot            fn (&Resource) !BufferSnapshot      = missing_snapshot
	edits_since         fn (&BufferSnapshot, u64) ![]Edit   = missing_edits
	settings_at_zero    fn (&BufferSnapshot) BufferSettings = default_buffer_settings
	point_for_anchor    fn (&BufferSnapshot, Anchor) Point  = missing_point
	clip_point_left     fn (&BufferSnapshot, Point) Point   = missing_clip
	anchor_before       fn (&BufferSnapshot, Point) Anchor  = missing_anchor
	anchor_after        fn (&BufferSnapshot, Point) Anchor  = missing_anchor
}
