// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc
import modules.gpui.gpuiplatform
import time

// PlatformRequest is the missing native-platform/executor boundary. A host drains
// requests and supplies snapshots/completions; an unimplemented task stays pending.
pub enum PlatformOperation {
	init_menus
	register_callbacks
	run
	set_initial_windowing
	request_windowing
	quit
	activate
	hide
	hide_others
	unhide_others
	screen_capture
	prevent_idle_sleep
	set_window_appearance
	read_clipboard_async
	write_clipboard
	write_primary
	write_find
	write_credentials
	write_credentials_if_not_exists
	read_credentials
	delete_credentials
	open_url
	register_url_scheme
	set_app_identity
	show_notification
	dismiss_notification
	prompt_paths
	prompt_new_path
	reveal_path
	open_with_system
	restart
	set_activation_policy
	set_menus
	set_dock_menu
	dock_menu_action
	add_recent_document
	jump_list
	spawn_foreground
	spawn_background
	spawn_priority
	wait_shutdown
	detach_tasks
	start_hang_monitor
	flush_hang_monitor
	enable_missing_glyphs
	disable_missing_glyphs
	receive_missing_glyphs
	load_asset
	build_window
	init_text_system
	profiler_install
	profiler_observe_power
	hot_reload_init
	dispatch_window_action
	invalidate_view
}

pub struct Task implements Owned, Drop {
pub:
	id             u64
	ready          bool
	error_message  string
	cancel_on_drop bool
pub mut:
	detached       bool
	completion     []TaskCompletion
	payload        []TaskPayload
	registry       []arc.Weak[PlatformCore]
	capture_owners []CallbackOwner
}

pub struct PlatformRequest implements Owned {
pub mut:
	id u64
pub:
	operation     PlatformOperation
	strings       []string
	bytes         []u8
	ids           []u64
	flag          bool
	number        i64
	clipboard     []ClipboardItem
	notifications []SystemNotification
	path_options  []PathPromptOptions
	windowing     []WindowingRequest
	menus         []Menu
	menu_items    []MenuItem
	key_bindings  []KeyBinding
	jump_entries  [][]string
pub mut:
	registry             []arc.Weak[PlatformCore]
	async_context        []AsyncApp
	owned_async_callback []OwnedAsyncCallback
mut:
	async_callback fn (mut AsyncApp) Value = empty_async_callback
pub mut:
	completion            []TaskCompletion
	launch_context        []AppCell
	owned_launch_callback []OwnedAppCallback
mut:
	launch_callback fn (mut App) = no_defer
pub:
	task_owners []Task
}

pub struct PlatformSnapshot implements IClone {
pub mut:
	family                      PlatformFamily = .other
	main_thread                 bool           = true
	deterministic_test_executor bool
	displays                    []Display
	primary_display_id          ?u64
	active_window_id            ?u64
	window_stack                []u64
	supports_window_stack       bool
	cursor_visible              bool = true
	screen_capture_supported    bool
	keyboard_layout             string
	keyboard_mapper             string
	thermal                     ThermalState
	power                       PowerMode
	appearance                  WindowAppearance
	button_layout               []string
	text_scale_factor           f32 = 1
	clipboard                   []ClipboardItem
	primary                     []ClipboardItem
	find_pasteboard             []ClipboardItem
	app_path                    []string
	compositor                  string
	os_name                     string
	target_name                 string
	auxiliary_paths             map[string]string
	auto_hide_scrollbars        bool
	mixed_paths                 bool
	graphical_environment       []GraphicalEnvironment
	menus                       []OwnedMenu
	timestamp                   i64
	profiler_enabled            bool
	platform_debug              string = 'null'
}

pub struct PlatformState {
mut:
	snapshot        PlatformSnapshot
	requests        []PlatformRequest
	next_request_id u64   = 1
	poll_foreground fn () = no_poll
	completions     map[u64]TaskCompletion
}

struct PlatformCore implements Owned, Drop {
	state shared PlatformState
}

pub struct PlatformHost implements Owned, IClone, Drop {
	core arc.Arc[PlatformCore]
}

pub type ClipboardItem = gpuiplatform.ClipboardItem
pub type GraphicalEnvironment = gpuiplatform.GraphicalEnvironment
pub type WindowingRequest = gpuiplatform.WindowingRequest

pub struct PlatformInfo {
pub:
	os     string
	target string
}

pub type SystemNotification = gpuiplatform.SystemNotification
pub type SystemNotificationResponse = gpuiplatform.SystemNotificationResponse
pub type PathPromptOptions = gpuiplatform.PathPromptOptions

pub struct Menu implements IClone {
pub:
	title string
	items []MenuItem
}

pub struct MenuItem implements IClone {
pub:
	label     string
	action    []Action
	children  []MenuItem
	separator bool
}

pub struct OwnedMenu implements IClone {
pub:
	title string
	items []MenuItem
}

pub fn new_platform(snapshot PlatformSnapshot) PlatformHost {
	return PlatformHost{ core: arc.new(PlatformCore{ state: PlatformState{ snapshot: snapshot } }) }
}

pub fn (host &PlatformHost) clone() PlatformHost { return clone_platform(host) }

fn clone_platform(host &PlatformHost) PlatformHost {
	return PlatformHost{ core: host.core.clone() }
}

@[markused]
pub fn (mut host PlatformHost) drop() { drop_platform(mut host) }

fn drop_platform(mut host PlatformHost) { host.core.drop() }

@[markused]
fn (mut core PlatformCore) drop() {
	lock core.state {
		core.state.requests.clear()
		core.state.completions.clear()
		core.state.snapshot.displays.clear()
		core.state.snapshot.clipboard.clear()
		core.state.snapshot.primary.clear()
		core.state.snapshot.find_pasteboard.clear()
		core.state.snapshot.menus.clear()
		core.state.snapshot.graphical_environment.clear()
	}
}

pub fn (host &PlatformHost) snapshot() PlatformSnapshot {
	core := host.core.get()
	rlock core.state {
		return core.state.snapshot.clone()
	}
}

pub fn (host &PlatformHost) set_snapshot(snapshot PlatformSnapshot) {
	core := host.core.get()
	lock core.state {
		core.state.snapshot = snapshot
	}
}

pub fn (host &PlatformHost) take_requests() []PlatformRequest {
	core := host.core.get()
	lock core.state {
		mut result := []PlatformRequest{cap: core.state.requests.len}
		for core.state.requests.len > 0 { result << core.state.requests.pop_left() }
		return result
	}
}

pub fn (host &PlatformHost) complete(task_id u64) { host.resolve(task_id, UnitReply{}) or {} }

fn (host &PlatformHost) request(operation PlatformOperation, strings []string, bytes []u8, ids []u64, flag bool, number i64) Task {
	return host.submit(PlatformRequest{ operation: operation, strings: strings, bytes: bytes, ids: ids, flag: flag, number: number })
}

pub fn (host &PlatformHost) submit(request PlatformRequest) Task {
	core := host.core.get()
	completion := new_completion()
	mut captures := []CallbackOwner{}
	if request.owned_async_callback.len > 0 {
		captures << request.owned_async_callback[0].owner.clone()
	}
	mut owned_request := request
	lock core.state {
		id := core.state.next_request_id
		core.state.next_request_id++
		core.state.completions[id] = completion.clone()
		owned_request.id = id
		owned_request.completion = [completion.clone()]
		owned_request.registry = [host.core.downgrade()]
		cancel_on_drop := owned_request.operation in [.spawn_foreground, .spawn_background,
			.spawn_priority]
		core.state.requests << owned_request
		return Task{ id: id, completion: [completion], cancel_on_drop: cancel_on_drop, registry: [host.core.downgrade()], capture_owners: captures }
	}
}

fn (host &PlatformHost) command(operation PlatformOperation) {
	host.request(operation, [], [], [], false, 0)
}

fn (host &PlatformHost) all_completed(tasks &[]Task) bool {
	for index in 0 .. tasks.len { if tasks[index].status() == .pending { return false } }
	return true
}

fn empty_async_callback(mut _ AsyncApp) Value { return EmptyValue{} }

pub fn (app &App) keyboard_layout(inspect fn (&string)) { inspect(&app.keyboard_layout_name) }

pub fn (app &App) copy_keyboard_layout() string { return app.keyboard_layout_name.clone() }

pub fn (app &App) keyboard_mapper(inspect fn (&string)) { inspect(&app.keyboard_mapper_name) }

pub fn (app &App) copy_keyboard_mapper() string { return app.keyboard_mapper_name.clone() }

pub fn (app &App) quit() { app.platform.command(.quit) }

pub fn (app &App) request_windowing(request WindowingRequest) Task {
	if app.windows_by_id.len > 0 {
		return Task{ ready: true, error_message: 'cannot switch windowing modes while windows are open' }
	}
	return app.platform.submit(PlatformRequest{ operation: .request_windowing, windowing: [request] })
}

pub fn (app &App) graphical_environment() []GraphicalEnvironment {
	return app.platform.snapshot().graphical_environment
}

pub fn (app &App) cursor_hide_mode() CursorHideMode { return app.cursor_mode }

pub fn (mut app App) set_cursor_hide_mode(mode CursorHideMode) { app.cursor_mode = mode }

pub fn (app &App) is_cursor_visible() bool { return app.platform.snapshot().cursor_visible }

pub fn (app &App) reduce_motion() bool { return app.reduced_motion }

pub fn (mut app App) set_reduce_motion(enabled bool) {
	if app.reduced_motion != enabled {
		app.reduced_motion = enabled
		app.refresh_windows()
	}
}

pub fn (app &App) activate(ignoring_other_apps bool) {
	app.platform.request(.activate, [], [], [], ignoring_other_apps, 0)
}

pub fn (app &App) hide() { app.platform.command(.hide) }

pub fn (app &App) hide_other_apps() { app.platform.command(.hide_others) }

pub fn (app &App) unhide_other_apps() { app.platform.command(.unhide_others) }

pub fn (app &App) displays() []Display { return app.platform.snapshot().displays }

pub fn (app &App) primary_display() ?Display {
	snapshot := app.platform.snapshot()
	id := snapshot.primary_display_id or { return none }
	for display in snapshot.displays { if display.id == id { return display } }
	return none
}

pub fn (app &App) is_screen_capture_supported() bool {
	return app.platform.snapshot().screen_capture_supported
}

pub fn (app &App) screen_capture_sources() Task {
	return app.platform.request(.screen_capture, [], [], [], false, 0)
}

pub fn (app &App) find_display(id u64) ?Display {
	for display in app.displays() { if display.id == id { return display } }
	return none
}

pub fn (app &App) thermal_state() ThermalState { return app.platform.snapshot().thermal }

pub fn (app &App) prevent_idle_sleep(reason &string) Task {
	return app.platform.request(.prevent_idle_sleep, [reason.clone()], [], [], false, 0)
}

pub fn (app &App) window_appearance() WindowAppearance { return app.platform.snapshot().appearance }

pub fn (app &App) set_window_appearance(appearance ?WindowAppearance) {
	app.platform.request(.set_window_appearance, if value := appearance {
		[value.str()]
	} else {
		[]string{}
	}, [], [], false, 0)
}

pub fn (app &App) button_layout() []string { return app.platform.snapshot().button_layout }

pub fn (app &App) text_scale_factor() f32 { return app.platform.snapshot().text_scale_factor }

pub fn (app &App) read_from_clipboard() []ClipboardItem { return app.platform.snapshot().clipboard }

pub fn (app &App) read_from_clipboard_async() Task {
	return app.platform.request(.read_clipboard_async, [], [], [], false, 0)
}

pub fn (mut app App) set_text_rendering_mode(mode TextRenderingMode) { app.text_rendering = mode }

pub fn (app &App) text_rendering_mode() TextRenderingMode { return app.text_rendering }

pub fn (app &App) power_mode() PowerMode { return app.cached_power }

pub fn (app &App) write_to_clipboard(item ClipboardItem) {
	app.platform.submit(PlatformRequest{ operation: .write_clipboard, clipboard: [item] })
}

pub fn (app &App) read_from_primary() []ClipboardItem { return app.platform.snapshot().primary }

pub fn (app &App) write_to_primary(item ClipboardItem) {
	app.platform.submit(PlatformRequest{ operation: .write_primary, clipboard: [item] })
}

pub fn (app &App) read_from_find_pasteboard() []ClipboardItem {
	return app.platform.snapshot().find_pasteboard
}

pub fn (app &App) write_to_find_pasteboard(item ClipboardItem) {
	app.platform.submit(PlatformRequest{ operation: .write_find, clipboard: [item] })
}

pub fn (app &App) write_credentials(url &string, username &string, password &[]u8) Task {
	return app.platform.request(.write_credentials, [url.clone(), username.clone()], password.clone(), [], false, 0)
}

pub fn (app &App) write_credentials_if_not_exists(url &string, username &string, password &[]u8) Task {
	return app.platform.request(.write_credentials_if_not_exists, [url.clone(), username.clone()], password.clone(), [], false, 0)
}

pub fn (app &App) read_credentials(url &string) Task {
	return app.platform.request(.read_credentials, [url.clone()], [], [], false, 0)
}

pub fn (app &App) delete_credentials(url &string) Task {
	return app.platform.request(.delete_credentials, [url.clone()], [], [], false, 0)
}

pub fn (app &App) open_url(url &string) {
	app.platform.request(.open_url, [url.clone()], [], [], false, 0)
}

pub fn (app &App) register_url_scheme(scheme &string) Task {
	return app.platform.request(.register_url_scheme, [scheme.clone()], [], [], false, 0)
}

pub fn (app &App) set_app_identity(identifier &string, name &string) {
	app.platform.request(.set_app_identity, [identifier.clone(), name.clone()], [], [], false, 0)
}

pub fn (app &App) show_system_notification(notification SystemNotification) {
	app.platform.submit(PlatformRequest{ operation: .show_notification, notifications: [notification] })
}

pub fn (app &App) dismiss_system_notification(tag &string) Task {
	return app.platform.request(.dismiss_notification, [tag.clone()], [], [], false, 0)
}

pub fn (app &App) app_path() !string {
	snapshot := app.platform.snapshot()
	if snapshot.app_path.len == 0 { return error('application is not running from a bundle') }
	return snapshot.app_path[0].clone()
}

pub fn (app &App) compositor_name() string { return app.platform.snapshot().compositor }

pub fn (app &App) platform_info() PlatformInfo {
	snapshot := app.platform.snapshot()
	return PlatformInfo{ os: snapshot.os_name, target: snapshot.target_name }
}

pub fn (app &App) path_for_auxiliary_executable(name &string) !string {
	snapshot := app.platform.snapshot()
	if value := snapshot.auxiliary_paths[*name] { return value.clone() }
	return error('auxiliary executable not found: ${name}')
}

pub fn (app &App) prompt_for_paths(options PathPromptOptions) Task {
	return app.platform.submit(PlatformRequest{ operation: .prompt_paths, path_options: [options] })
}

pub fn (app &App) prompt_for_new_path(directory &string, suggested_name []string) Task {
	return app.platform.request(.prompt_new_path, [directory.clone(),
		if suggested_name.len > 0 { suggested_name[0].clone() } else { '' }], [], [], false, 0)
}

pub fn (app &App) reveal_path(path &string) {
	app.platform.request(.reveal_path, [path.clone()], [], [], false, 0)
}

pub fn (app &App) open_with_system(path &string) {
	app.platform.request(.open_with_system, [path.clone()], [], [], false, 0)
}

pub fn (app &App) should_auto_hide_scrollbars() bool {
	return app.platform.snapshot().auto_hide_scrollbars
}

pub fn (mut app App) set_restart_path(path string) { app.restart_path = [path] }

pub fn (app &App) http_client() Resource { return app.http_client_resource.clone() }

pub fn (mut app App) set_http_client(client Resource) { app.http_client_resource = client }

pub fn (mut app App) set_quit_mode(mode QuitMode) { app.quit_mode = mode }

pub fn (app &App) set_activation_policy(policy ActivationPolicy) {
	app.platform.request(.set_activation_policy, [policy.str()], [], [], false, 0)
}

pub fn (app &App) svg_renderer() Resource { return app.svg_renderer_resource.clone() }

pub fn (app &App) background_executor(inspect fn (&Resource)) { inspect(&app.background) }

pub fn (app &App) clone_background_executor() Resource { return app.background.clone() }

pub fn (app &App) is_test() bool { return app.platform.snapshot().deterministic_test_executor }

pub fn (app &App) foreground_executor(inspect fn (&Resource)) {
	assert !app.quitting, "Can't spawn on main thread after on_app_quit"
	inspect(&app.foreground)
}

pub fn (app &App) clone_foreground_executor() Resource {
	assert !app.quitting, "Can't spawn on main thread after on_app_quit"
	return app.foreground.clone()
}

pub fn (app &App) asset_source(inspect fn (&Resource)) { inspect(&app.asset_source_resource) }

pub fn (app &App) clone_asset_source() Resource { return app.asset_source_resource.clone() }

pub fn (app &App) text_system(inspect fn (&Resource)) { inspect(&app.text_system_resource) }

pub fn (app &App) clone_text_system() Resource { return app.text_system_resource.clone() }

pub fn (app &App) foreground_journal() u64 { return app.foreground_journal_id }

pub fn (app &App) can_select_mixed_files_and_dirs() bool {
	return app.platform.snapshot().mixed_paths
}

pub fn (app &App) get_name() []string { return app.name.clone() }

pub fn (app &App) set_menus(menus []Menu) {
	app.platform.submit(PlatformRequest{ operation: .set_menus, menus: menus, key_bindings: app.keymap.clone() })
}

pub fn (app &App) get_menus() []OwnedMenu { return app.platform.snapshot().menus }

pub fn (app &App) set_dock_menu(menus []MenuItem) {
	app.platform.submit(PlatformRequest{ operation: .set_dock_menu, menu_items: menus, key_bindings: app.keymap.clone() })
}

pub fn (app &App) perform_dock_menu_action(action u64) {
	app.platform.request(.dock_menu_action, [], [], [action], false, 0)
}

pub fn (app &App) add_recent_document(path &string) {
	app.platform.request(.add_recent_document, [path.clone()], [], [], false, 0)
}

pub fn (app &App) update_jump_list(menus []MenuItem, entries [][]string) Task {
	return app.platform.submit(PlatformRequest{ operation: .jump_list, menu_items: menus, jump_entries: entries })
}

fn task_id(task &Task) u64 { return task.id }

fn no_poll() {}

@[unsafe]
pub fn (host &PlatformHost) set_foreground_poller(poll fn ()) {
	core := host.core.get()
	lock core.state {
		core.state.poll_foreground = poll
	}
}

fn (host &PlatformHost) foreground_poller() fn () {
	core := host.core.get()
	rlock core.state {
		return core.state.poll_foreground
	}
}

fn (host &PlatformHost) wait_for_tasks(tasks &[]Task, timeout_ms i64) bool {
	deadline := time.now().unix_milli() + timeout_ms
	poll := host.foreground_poller()
	for {
		if host.all_completed(tasks) { return true }
		if time.now().unix_milli() >= deadline { return false }
		poll()
		time.sleep(time.millisecond)
	}
}

fn retire_task(core &PlatformCore, id u64) {
	mut removed := []PlatformRequest{}
	lock core.state {
		core.state.completions.delete(id)
		mut retained := []PlatformRequest{}
		for core.state.requests.len > 0 {
			request := core.state.requests.pop_left()
			if request.id != id { retained << request } else { removed << request }
		}
		core.state.requests = retained
	}
	// Destructors may retire other tasks or invoke native release callbacks.
	// Drop removed requests after releasing the registry lock.
	removed.clear()
}

fn retire_request(request &PlatformRequest) {
	if request.registry.len == 0 { return }
	if owner := request.registry[0].upgrade() {
		mut retained := owner
		retire_task(retained.get(), request.id)
		retained.drop()
	}
}
