// SPDX-License-Identifier: GPL-3.0-or-later
// Rust: crates/zed/src/visual_test_runner.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module visualtestrunner

import sync.arc

// Each operation is one sibling/native API primitive. The V scenario methods
// own ordering, branching, arguments, timing, result aggregation and cleanup.
// Callbacks are capture-free. They borrow requests only for the duration of the
// call. Native async starts copy their arguments; Task retains actual captures.
pub enum Operation {
	window_workspace
	new_view
	window_workspaces
	workspace_project
	worktree_path
	worktree_visible
	new_read_file_stream
	upsert_local_tool_call
	load_fonts
	init_settings
	has_settings_store
	install_test_settings
	new_real_fs
	set_global_fs
	new_languages
	new_fake_clock
	new_fake_http_404
	new_client
	new_session
	new_user_store
	new_workspace_store
	init_theme
	init_client
	set_global_app_state
	init_subsystem
	install_pane_search_callbacks
	load_prompt_builder
	register_llm_token_listener
	init_language_models
	init_agent_registry
	init_agent_ui
	bind_key
	disable_agent_notifications
	run_until_parked
	advance_clock
	allow_parking
	forbid_parking
	new_project
	new_workspace
	new_multi_workspace
	activate_workspace
	open_window
	refresh_window
	draw_window
	remove_window
	find_or_create_worktree
	worktrees
	worktree_root_name
	open_path
	activate_item
	load_project_panel
	load_agent_panel
	add_panel
	open_panel
	close_panel
	remove_worktree
	simulate_mouse_move
	dispatch_open_settings
	windows
	window_is_settings
	update_flags
	deploy_project_diff
	workspace_editors
	show_diff_review_overlay
	diff_review_prompt_editor
	insert_text
	submit_diff_review_comment
	set_diff_review_comments_expanded
	new_action_log
	new_read_file_tool
	run_read_file_tool
	try_receive_tool_event
	new_stub_connection
	set_next_prompt_tool_call
	open_external_thread
	active_thread_view
	active_thread
	send_message
	thread_tool_call_ids
	expand_tool_call
	override_tool_permissions
	navigate_settings_subpage
	push_terminal_tool_config
	focus_next
	simulate_input
	new_sidebar
	register_sidebar
	toggle_sidebar
	save_thread
	capture_screenshot
	load_image
	save_image
	log_error
	print_line
}

pub enum ResourceKind {
	view
	event_stream
	event_receiver
	context
	filesystem
	languages
	clock
	http_client
	client
	session
	user_store
	workspace_store
	project
	workspace
	multi_workspace
	window
	worktree
	panel
	item
	editor
	action_log
	read_file_tool
	connection
	thread_view
	thread
	sidebar
	prompt_builder
}

pub struct Request {
pub:
	op           Operation
	target       u64
	other        u64
	ids          []u64
	text         string
	path         string
	strings      []string
	flag         bool
	second_flag  bool
	index        int
	end_index    int
	milliseconds int
	x            f32
	y            f32
	width        f32
	height       f32
	view         RenderView
	image        Image
	tool_call    ToolCall
	thread       SavedThread
	// Explicit strong captures preserve Entity/Arc/Rc lifetimes across tasks.
	captures      []Handle
	weak_captures []WeakHandle
}

pub struct Reply implements IClone {
pub:
	id      u64
	ids     []u64
	found   bool
	text    string
	strings []string
	image   Image
	event   ToolEvent
}

pub struct NativeApi {
pub:
	open_external_thread fn (u64, u64, u64, StubAgentServer) ! = missing_external_thread
	downgrade            fn (u64, ResourceKind, u64) !u64      = missing_downgrade
	upgrade              fn (u64, ResourceKind, u64) ?u64      = missing_upgrade
	release_weak         fn (u64, u64)                         = missing_task_release
	create_context       fn () !u64                    = missing_create_context
	configure_logging    fn () !                       = missing_configure_logging
	retain               fn (u64, ResourceKind, u64) ! = missing_retain
	open_window          fn (u64, OpenWindow) !u64     = missing_open_window
	install_prompt       fn (u64, u64, PromptAction) ! = missing_prompt
	perform              fn (u64, &Request) !Reply     = missing_perform
	start                fn (u64, &Request) !u64       = missing_start
	wait                 fn (u64, u64) !Reply          = missing_wait
	cancel_task          fn (u64, u64)                 = missing_task_release
	release_task         fn (u64, u64)                 = missing_task_release
	release              fn (u64, ResourceKind, u64)   = missing_release
	release_context      fn (u64)                      = missing_context_release
}

struct HostCore implements Drop {
	id u64
mut:
	api NativeApi
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('visualtestrunner requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() {
	core.api.release_context(core.id)
	core.api = NativeApi{}
}

struct HandleCore implements Drop {
	host Host
	kind ResourceKind
	id   u64
}

// A native identifier is backed by one strong native reference, released once
// when the last V Arc owner disappears. clone shares the allocation, not a copy
// of the editor/project object. These handles are never integer-only owners.
pub struct Handle implements Owned, IClone, Drop {
	core arc.Arc[HandleCore]
}

pub fn adopt_handle(host &Host, kind ResourceKind, id u64) Handle {
	return Handle{ core: arc.new(HandleCore{ host: host.clone(), kind: kind, id: id }) }
}

fn retain_handle(host &Host, kind ResourceKind, id u64) !Handle {
	core := host.core.get()
	retain_id := id
	core.api.retain(core.id, kind, retain_id)!
	return adopt_handle(host, kind, id)
}

fn clone_handles(handles &[]Handle) []Handle {
	mut copies := []Handle{cap: handles.len}
	for handle in handles { copies << handle.clone() }
	return copies
}

pub fn (handle &Handle) clone() Handle { return Handle{ core: handle.core.clone() } }

pub fn (handle &Handle) id() u64 { return handle.core.get().id }

pub fn (handle &Handle) strong_count() u64 { return handle.core.strong_count() }

@[markused]
pub fn (mut handle Handle) drop() { handle.core.drop() }

@[markused]
fn (mut core HandleCore) drop() {
	host := core.host.core.get()
	host.api.release(host.id, core.kind, core.id)
	core.host.drop()
}

struct WeakCore implements Drop {
	host  Host
	kind  ResourceKind
	token u64
}

// This owns a native WeakEntity lease, never a strong Entity. In particular,
// upgrading follows the native entity lifetime even after a temporary V Handle
// wrapper disappears. The Arc shares only the weak lease and its host context.
pub struct WeakHandle implements Owned, IClone, Drop {
	core arc.Arc[WeakCore]
}

fn weak_handle(host &Host, kind ResourceKind, id u64) !WeakHandle {
	core := host.core.get()
	token := core.api.downgrade(core.id, kind, id)!
	return WeakHandle{ core: arc.new(WeakCore{ host: host.clone(), kind: kind, token: token }) }
}

pub fn (handle &Handle) downgrade() !WeakHandle {
	core := handle.core.get()
	return weak_handle(&core.host, core.kind, core.id)
}

pub fn (weak &WeakHandle) clone() WeakHandle { return WeakHandle{ core: weak.core.clone() } }

pub fn (weak &WeakHandle) token() u64 { return weak.core.get().token }

pub fn (weak &WeakHandle) upgrade() ?Handle {
	core := weak.core.get()
	host := core.host.core.get()
	id := host.api.upgrade(host.id, core.kind, core.token) or { return none }
	return adopt_handle(&core.host, core.kind, id)
}

@[markused]
pub fn (mut weak WeakHandle) drop() { weak.core.drop() }

@[markused]
fn (mut core WeakCore) drop() {
	host := core.host.core.get()
	host.api.release_weak(host.id, core.token)
	core.host.drop()
}

pub struct Task implements Owned, Drop {
	host Host
	id   u64
mut:
	request   Request
	completed bool
	released  bool
}

pub fn start_task(host &Host, request Request) !Task {
	core := host.core.get()
	id := core.api.start(core.id, &request)!
	return Task{ host: host.clone(), id: id, request: request }
}

pub fn (mut task Task) wait() !Reply {
	if task.completed || task.released { return error('visual-test task already consumed') }
	core := task.host.core.get()
	reply := core.api.wait(core.id, task.id) or {
		task.completed = true
		return err
	}
	task.completed = true
	return reply
}

@[markused]
pub fn (mut task Task) drop() {
	if task.released { return }
	core := task.host.core.get()
	if !task.completed { core.api.cancel_task(core.id, task.id) }
	core.api.release_task(core.id, task.id)
	task.released = true
	task.request = Request{}
	task.host.drop()
}

pub struct Context implements Owned {
pub:
	host         Host
	output_dir   string = 'target/visual_tests'
	manifest_dir string = '.'
	// The original image asset is provided by the assets module; no substitute
	// image is generated. Empty input reports an explicit missing dependency.
	embedded_test_image  []u8
	visual_tests_enabled bool = true
}

pub fn new_context(host Host, output_dir string, manifest_dir string, embedded_image []u8) Context {
	return Context{
		host:                host
		output_dir:          output_dir
		manifest_dir:        manifest_dir
		embedded_test_image: embedded_image
	}
}

pub fn (cx &Context) perform(request Request) !Reply {
	core := cx.host.core.get()
	return core.api.perform(core.id, &request)
}

// Bind discarded owning return values so their complete payload is destroyed
// at the expression boundary, as in Rust's unused expression statements.
fn discard_reply(reply Reply) {
	owned := reply
	_ := owned.id
}

fn discard_handle(handle Handle) {
	owned := handle
	_ := owned.id()
}

fn (cx &Context) call(request Request) ! { discard_reply(cx.perform(request)!) }

fn (cx &Context) log_call(request Request) {
	cx.call(request) or { cx.log_error(err.msg()) }
}

fn (cx &Context) log_error(message string) {
	cx.call(Request{ op: .log_error, text: message }) or { eprintln(err.msg()) }
}

fn (cx &Context) print_line(message string) {
	cx.call(Request{ op: .print_line, text: message }) or { println(err.msg()) }
}

fn (cx &Context) park() ! { cx.call(Request{ op: .run_until_parked })! }

fn (cx &Context) advance(milliseconds int) ! {
	cx.call(Request{ op: .advance_clock, milliseconds: milliseconds })!
	cx.park()!
}

fn (cx &Context) settle(count int, milliseconds int) ! {
	for _ in 0 .. count { cx.advance(milliseconds)! }
}

fn (cx &Context) resource(kind ResourceKind, request Request) !Handle {
	reply := cx.perform(request)!
	return adopt_handle(&cx.host, kind, reply.id)
}

fn (cx &Context) block(request Request) !Reply {
	mut task := start_task(&cx.host, request)!
	cx.call(Request{ op: .allow_parking })!
	// The executor still forbids parking after an error, matching the branches
	// that capture block_test's result before propagating it in the Rust file.
	reply := task.wait() or {
		cx.call(Request{ op: .forbid_parking }) or { cx.log_error(err.msg()) }
		return err
	}
	cx.call(Request{ op: .forbid_parking })!
	return reply
}

fn missing_perform(_ u64, request &Request) !Reply {
	return error('missing visual-test native primitive: ${request.op}')
}

fn missing_start(_ u64, request &Request) !u64 {
	return error('missing visual-test asynchronous primitive: ${request.op}')
}

fn missing_wait(_ u64, _ u64) !Reply { return error('missing visual-test executor block_test') }

fn missing_task_release(_ u64, _ u64) { panic('missing visual-test task release') }

fn missing_release(_ u64, _ ResourceKind, _ u64) {
	panic('missing visual-test native resource release')
}

fn missing_context_release(_ u64) {}

fn missing_retain(_ u64, _ ResourceKind, _ u64) ! {
	return error('missing native entity retain primitive')
}

fn missing_create_context() !u64 {
	return error('missing VisualTestAppContext::with_asset_source(current_platform(false), Assets)')
}

fn missing_configure_logging() ! { return error('missing logging initialization primitive') }

fn missing_downgrade(_ u64, _ ResourceKind, _ u64) !u64 {
	return error('missing native weak-entity creation primitive')
}

fn missing_upgrade(_ u64, _ ResourceKind, _ u64) ?u64 { return none }
