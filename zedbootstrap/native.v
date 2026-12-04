// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

import sync.arc
import time

// These are sibling/native leaves. Source-local branching and continuations live
// in this module; an unconnected leaf returns an explicit unavailable error.
pub enum Operation {
	enter_application
	has_app_state
	register_search_actions
	listener_send
	search_bar_new
	toolbar_add_item
	process_start
	force_cli_environment
	signal_shell_ready
	spawn_shared
	await_future
	try_open_request
	next_open_request
	get_crash_handler
	telemetry_identity
	local_task
	unsubscribe
	sandbox_launcher
	sandbox_linux
	prevent_root
	parse_args
	askpass
	crash_server
	record_etw
	attach_console
	print_environment
	custom_data_dir
	zed_cli_path
	set_askpass_program
	create_directory
	init_log
	log_stdout
	log_file
	trace_init
	increase_open_limit
	app_version
	system_specs
	thread_pool
	build_application
	application_assets
	restart_arguments
	database_new
	read_kvp
	write_kvp
	delete_kvp
	uuid
	single_instance
	crash_policy
	crash_init
	force_backtrace
	auxiliary_git
	filesystem_new
	watch_config
	shell_environment
	listener_new
	register_handler
	initialize
	http_client
	set_http_client
	languages_new
	language_download_dir
	node_runtime
	user_store
	workspace_store
	start_telemetry
	telemetry_event
	flush_telemetry
	trusted_worktrees
	initialize_trusted
	register_lsp_access
	node_options
	set_text_mode
	all_windows
	set_window_background
	set_server_url
	reconnect
	set_language_theme
	set_crash_user_info
	set_crash_handler
	menus
	activate
	schedule_local
	schedule_native
	add_fonts
	asset_list
	asset_load
	prewarm_fonts
	metadata
	read_directory
	load_bytes
	load_theme
	reload_theme
	begin_watch
	next_watch
	add_watch
	reload_languages
	canonicalize
	sanitize_path
	path_contains
	path_parent
	path_join
	expand_tilde
	parse_zed_link
	parse_open_request
	derive_paths
	has_workspace_for_roots
	is_directory
	discover_repository
	is_submodule_repository
	repository_identity
	normalize_path_list
	workspace_locations
	last_workspace
	serialized_workspaces
	active_window
	show_toast
	open_new
	onboarding
	restore_multiworkspace
	fill_remote_options
	open_remote
	apply_restored_state
	open_saved
	observe_project
	created_project
	restore_native_state
	activate_window
	cli_next
	handle_cli_connection
	handle_cli_request
	open_options
	open_paths
	item_errors
	connect
	join_channel
	active_or_new_workspace
	panels_task
	focus_agent_panel
	new_agent_thread
	skill_creator
	dock_action
	language_for_name
	lsp_store
	schema_request
	pretty_json
	create_buffer
	buffer_insert
	add_readonly_editor
	dispatch_action
	clone_and_open
	observe_workspace
	window_active
	active_repository
	commit_view
	channel_open
	notify_workspace_error
	credentials
	sign_in
	print_stderr
	print_stdout
	critical_window_prompt
	notification_proxy
	desktop_notification
	quit
	current_settings
	session_new
	current_session
	first_window
	restore_finished
	garbage_collect
	action_list
	humanize_action
	schema_definitions
	encode_actions_json
	load_library
	free_library
	detach_pending
	log_error
	log_warning
	log_info
	first_window_subscription
}

pub enum HandlerKind {
	open_urls
	reopen
	node_settings
	scrollbars
	private_user_info
	settings
	theme
	first_window
}

pub struct Call implements Owned, IClone {
pub:
	op         Operation
	target     Operation
	text       string
	other      string
	third      string
	strings    []string
	numbers    []u64
	number     u64
	flag       bool
	flag2      bool
	present    bool
	handler    HandlerKind
	raw        RawOpenRequest
	request    OpenRequest
	cli        CliRequest
	saved      SavedWorkspace
	saved_list []SavedWorkspace
	settings   Settings
	font       Font
	fonts      []Font
	node       NodeOptions
	window     Window
	windows    []Window
	resources  []arc.Arc[Resource]
	job        JobSpec
	actions    []ActionDefinition
	bytes      [][]u8
}

pub struct Reply implements Owned, IClone {
pub:
	failure       string
	ready         bool = true
	timed_out     bool
	pending_index int = -1
	present       bool
	flag          bool
	number        u64
	text          string
	strings       []string
	bytes         []u8
	args          Args
	settings      Settings
	request       OpenRequest
	cli           CliRequest
	raw           RawOpenRequest
	id            IdType
	version       Version
	windows       []Window
	window        Window
	saved         []SavedWorkspace
	entries       []DirectoryEntry
	resources     []arc.Arc[Resource]
	actions       []ActionDefinition
	project       RequestedProject
}

pub struct NativeLease implements Owned, Drop {
pub:
	resource arc.Arc[Resource] = arc.new(Resource{})
	cancel   fn (&Resource)    = no_release
pub mut:
	active bool = true
}

@[markused]
pub fn (mut lease NativeLease) drop() {
	if lease.active {
		lease.active = false
		lease.cancel(lease.resource.get())
	}
	lease.resource.drop()
}

pub struct Dispatch implements Owned, Drop {
pub mut:
	ready bool
	reply Reply
	tasks []NativeLease
}

@[markused]
pub fn (mut d Dispatch) drop() {
	for i in 0 .. d.tasks.len { d.tasks[i].drop() }
	d.tasks = []NativeLease{}
	d.reply = Reply{}
}

pub struct Backend implements Owned {
pub:
	resource arc.Arc[Resource]                   = arc.new(Resource{})
	start    fn (&Resource, &Call) !Dispatch     = missing_start
	poll     fn (&Resource, &NativeLease) !Reply = missing_poll
	now_ms   fn (&Resource) u64                  = monotonic_clock
	detach   fn (&Resource, &NativeLease) !      = missing_detach
}

fn missing_start(_ &Resource, c &Call) !Dispatch {
	return error('zedbootstrap: connect native ${c.op}')
}

fn missing_poll(_ &Resource, _ &NativeLease) !Reply {
	return error('zedbootstrap: connect native future polling')
}

fn missing_detach(_ &Resource, _ &NativeLease) ! {
	return error('zedbootstrap: connect native future detachment')
}

fn monotonic_clock(_ &Resource) u64 { return time.sys_mono_now() / 1_000_000 }

struct PendingError implements IError {}

fn (_ PendingError) msg() string { return 'zedbootstrap native operation is pending' }

fn (_ PendingError) code() int { return 17011 }

fn is_pending(e IError) bool { return e.code() == 17011 }

struct Step implements Owned, Drop {
mut:
	call      Call
	reply     Reply
	tasks     []NativeLease
	completed bool
	detached  bool
}

@[markused]
fn (mut s Step) drop() {
	for i in 0 .. s.tasks.len { s.tasks[i].drop() }
	s.tasks = []NativeLease{}
	s.reply = Reply{}
	s.call = Call{}
}

// A suspended local coroutine replays pure calculations. Each native effect is
// started once and its result is memoized, including errors and timeout choices.
// The serial cursor detects changed effect order instead of repeating a write.
pub struct Runner implements Owned, Drop {
mut:
	backend      arc.Arc[Backend]
	steps        []Step
	cursor       int
	cycle_prefix int
	budget       Number
	last_timeout int = -1
	closed       bool
pub:
	deadline Number
}

pub fn runner(backend arc.Arc[Backend], deadline Number) Runner {
	return Runner{ backend: backend, deadline: deadline }
}

@[markused]
pub fn (mut r Runner) drop() {
	if r.closed { return }
	r.closed = true
	for i in 0 .. r.steps.len { r.steps[i].drop() }
	r.steps = []Step{}
	r.backend.drop()
}

pub fn (r &'a Runner) backend_name['a]() &'a string { return &r.backend.get().resource.get().name }

pub fn (r &Runner) now_ms() u64 { return r.backend.get().now_ms(r.backend.get().resource.get()) }

pub fn (mut r Runner) effect(call Call) !Reply {
	reply := r.race(call, r.budget)!
	if reply.timed_out {
		r.last_timeout = reply.pending_index
		return TimeoutError{}
	}
	return reply
}

pub fn (mut r Runner) begin(call Call) !int {
	i := r.cursor
	r.cursor++
	if i == r.steps.len {
		mut dispatch := r.backend.get().start(r.backend.get().resource.get(), &call) or { Dispatch{ ready: true, reply: Reply{ failure: err.msg().clone() } } }
		defer { dispatch.drop() }
		mut step := Step{ call: call, completed: dispatch.ready, reply: dispatch.reply.clone() }
		if !dispatch.ready {
			if dispatch.tasks.len != 1 {
				return error('native pending response must own one future')
			}
			step.tasks << dispatch.tasks.pop()
		}
		r.steps << step
	} else {
		assert r.steps[i].call.op == call.op && r.steps[i].call.text == call.text && r.steps[i].call.other == call.other
		drop_owned(call)
	}
	return i
}

pub fn (mut r Runner) race(call Call, deadline Number) !Reply {
	index := r.begin(call)!
	return r.await_step(index, deadline)
}

pub fn (mut r Runner) await_step(i int, deadline Number) !Reply {
	if r.steps[i].completed { return r.steps[i].reply.clone() }
	reply := r.backend.get().poll(r.backend.get().resource.get(), &r.steps[i].tasks[0]) or { Reply{ failure: err.msg().clone() } }
	// select_biased!: a ready operation wins even at the deadline.
	if reply.ready {
		r.steps[i].reply = reply.clone()
		r.steps[i].completed = true
		r.steps[i].tasks[0].active = false
		r.steps[i].tasks[0].drop()
		r.steps[i].tasks = []NativeLease{}
		return reply
	}
	if deadline.present && r.now_ms() >= deadline.value {
		r.steps[i].reply = Reply{ timed_out: true, pending_index: i }
		r.steps[i].completed = true
		return r.steps[i].reply.clone()
	}
	return PendingError{}
}

pub fn (mut r Runner) detach_pending(index int) ! {
	if index < 0 || index >= r.steps.len { return error('invalid pending task') }
	if r.steps[index].detached { return }
	r.backend.get().detach(r.backend.get().resource.get(), &r.steps[index].tasks[0])!
	r.steps[index].detached = true
	r.steps[index].tasks[0].active = false
	r.steps[index].tasks[0].drop()
	r.steps[index].tasks = []NativeLease{}
}

fn (mut r Runner) checked(call Call) !Reply {
	reply := r.effect(call)!
	if reply.failure.len > 0 {
		message := reply.failure.clone()
		drop_owned(reply)
		return error(message)
	}
	return reply
}

fn (mut r Runner) ignore(call Call) ! { r.effect(call)! }

fn (mut r Runner) log_failure(reply &Reply, context string) ! {
	if reply.failure.len > 0 {
		r.ignore(Call{ op: .log_error, text: '${context}${reply.failure}' })!
	}
}

fn (mut r Runner) logged(call Call, context string) !Reply {
	reply := r.effect(call)!
	r.log_failure(&reply, context)!
	return reply
}

struct TimeoutError implements IError {}

fn (_ TimeoutError) msg() string { return 'startup restore deadline elapsed' }

fn (_ TimeoutError) code() int { return 17012 }

fn is_timeout(e IError) bool { return e.code() == 17012 }

pub fn (mut r Runner) cancel_pending(index int) {
	if index < 0 || index >= r.steps.len { return }
	for i in 0 .. r.steps[index].tasks.len { r.steps[index].tasks[i].drop() }
	r.steps[index].tasks = []NativeLease{}
}

fn (mut r Runner) finish_cycle() {
	for i in r.cycle_prefix .. r.steps.len { r.steps[i].drop() }
	r.steps.delete_many(r.cycle_prefix, r.steps.len - r.cycle_prefix)
	r.cursor = 0
}

fn (mut r Runner) poll_once(index int) !Reply {
	return r.await_step(index, Number{}) or {
		if is_pending(err) { return Reply{ ready: false, pending_index: index } }
		return err
	}
}

fn (r &Runner) pending_resources(index int) []arc.Arc[Resource] {
	if index < 0 || index >= r.steps.len || r.steps[index].tasks.len == 0 {
		return []arc.Arc[Resource]{}
	}
	return [r.steps[index].tasks[0].resource.clone()]
}

fn discard_reply(reply Reply) { drop_owned(reply) }

fn (mut r Runner) perform(call Call) ! {
	reply := r.checked(call)!
	drop_owned(reply)
}

fn (mut r Runner) log_and_discard(call Call, context string) ! {
	reply := r.logged(call, context)!
	drop_owned(reply)
}

fn (mut r Runner) flag(call Call) !bool {
	reply := r.checked(call)!
	value := reply.flag
	drop_owned(reply)
	return value
}

fn (mut r Runner) present(call Call) !bool {
	reply := r.checked(call)!
	value := reply.present
	drop_owned(reply)
	return value
}
