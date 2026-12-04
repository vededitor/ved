// SPDX-License-Identifier: GPL-3.0-or-later
// Typed, fallible boundaries for genuinely missing workspace, GPUI, FS, DB,
// project, settings, and remote modules. No unavailable call reports success.
module multiworkspace

import sync.arc

pub enum CallKind {
	settings
	snapshot
	path_list
	global_fs
	global_kvp
	set_multi_workspace
	set_sidebar_focus
	refresh_window_state
	window_focused
	focus_contains
	focus_rendered
	focus
	fallback_focus
	window_is_multi_workspace
	window_available
	window_remove
	notify
	emit
	telemetry
	update_sidebar_position
	clear_workspace_binding
	clear_workspace_serialize_tasks
	database_clear_binding
	flush_workspace_serialization
	write_multi_workspace_state
	prepare_window_close
	flush_windows_serialization
	prepare_workspace_close
	new_local_workspace
	new_local_project
	new_workspace
	new_remote_project
	connect_remote
	resolve_abs_path
	metadata
	open_remote_project
	visibility_for_paths
	open_paths
	show_error
	panel
	active_modal
	add_panel
	focus_panel
	toggle_modal
	toggle_dock
	active_item
	items_of_type
	workspace_actions
	setup_ui_font
	theme_text_color
	new_dragged_sidebar
	stop_propagation
	log_error
}

pub struct Call implements Owned, IClone, Drop {
pub mut:
	kind            CallKind
	objects         []Native
	paths           []Path
	path_lists      []PathList
	groups          []ProjectGroupKey
	remote          []RemoteOptions
	weak_workspaces []WeakNative
	owners          []WeakMultiWorkspace
	active_ids      []Shared[u64]
	serialization   []SerializedState
	window_id       u64
	entity_id       u64
	database_id     ?u64
	event           EventKind
	side            SidebarSide
	dock            DockPosition
	open_mode       OpenMode
	close_intent    CloseIntent
	flag            bool
	secondary       bool
	count           int
	text            string
	type_key        string
	action          string
}

pub struct Reply implements Owned, IClone, Drop {
pub mut:
	present    bool
	flag       bool
	native     []Native
	snapshots  []WorkspaceSnapshot
	path_lists []PathList
	settings   Settings
	text       string
}

pub struct PollReply implements Owned, IClone, Drop {
pub mut:
	status        Status
	present       bool
	flag          bool
	native        []Native
	errors        []string
	error_message string
}

pub struct Backend implements Owned, IClone, Drop {
pub mut:
	resource      Native = native(NativeResource{ kind: 'unavailable' })
	call          fn (&NativeResource, &Call) !Reply       = missing_call
	poll          fn (&NativeResource, &Native) !PollReply = missing_poll
	is_ready      fn (&NativeResource, &Native) !bool      = missing_ready
	launch        fn (&NativeResource, &Task) !Native      = missing_launch
	detach        fn (&NativeResource, &Native, bool) !    = missing_detach
	bind          fn (&NativeResource, &Binding) !Native   = missing_bind
	defer_call    fn (&NativeResource, &Deferred) !        = missing_defer
	release_error fn (&NativeResource, &string)            = release_error
}

fn missing_call(_ &NativeResource, call &Call) !Reply {
	return error('multi-workspace sibling adapter unavailable: ${call.kind}')
}

fn missing_poll(_ &NativeResource, _ &Native) !PollReply {
	return error('native task polling adapter unavailable')
}

fn missing_ready(_ &NativeResource, _ &Native) !bool {
	return error('native task readiness adapter unavailable')
}

fn missing_launch(_ &NativeResource, _ &Task) !Native {
	return error('native task scheduler unavailable')
}

fn missing_detach(_ &NativeResource, _ &Native, _ bool) ! {
	return error('native task detach adapter unavailable')
}

fn missing_bind(_ &NativeResource, _ &Binding) !Native {
	return error('native subscription adapter unavailable')
}

fn missing_defer(_ &NativeResource, _ &Deferred) ! {
	return error('native window defer adapter unavailable')
}

fn release_error(_ &NativeResource, message &string) { eprintln(*message) }

pub fn backend(host Backend) arc.Arc[Backend] { return arc.new(host) }

pub fn (host &Backend) invoke(request Call) !Reply {
	mut owned := request
	defer { owned.drop() }
	return host.call(host.resource.resource(), &owned)!
}

pub fn (host &Backend) perform(request Call) ! {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
}

pub fn (host &Backend) one_native(request Call) !Native {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	if reply.native.len != 1 { return error('native adapter must return exactly one owner') }
	return reply.native[0].clone()
}

pub fn (host &Backend) native_list(request Call) !NativeList {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	return NativeList{ values: reply.native.clone() }
}

pub fn (host &Backend) flag(request Call) !bool {
	mut reply := host.invoke(request)!
	defer { reply.drop() }
	return reply.flag
}

pub fn (host &Backend) get_settings() !Settings {
	mut reply := host.invoke(Call{ kind: .settings })!
	defer { reply.drop() }
	return reply.settings
}

pub fn (host &Backend) workspace_snapshot(workspace &Native) !WorkspaceSnapshot {
	mut reply := host.invoke(Call{ kind: .snapshot, objects: [workspace.clone()] })!
	defer { reply.drop() }
	if reply.snapshots.len != 1 {
		return error('workspace snapshot adapter returned no unique snapshot')
	}
	return reply.snapshots[0].clone()
}

pub fn (host &Backend) make_path_list(paths &[]Path) !PathList {
	mut reply := host.invoke(Call{ kind: .path_list, paths: paths.clone() })!
	defer { reply.drop() }
	if reply.path_lists.len != 1 { return error('PathList adapter returned no unique path list') }
	if reply.path_lists[0].paths.len != reply.path_lists[0].order.len {
		return error('PathList adapter returned an invalid order')
	}
	return reply.path_lists[0].clone()
}

pub fn (host &Backend) start(task Task) !Native {
	mut owned := task
	defer { owned.drop() }
	return host.launch(host.resource.resource(), &owned)!
}

pub fn (host &Backend) detach_task(task &Native, log_errors bool) ! {
	host.detach(host.resource.resource(), task, log_errors)!
}

fn (host &Backend) detached(task Task, log_errors bool) ! {
	mut scheduled := host.start(task)!
	defer { scheduled.drop() }
	host.detach_task(&scheduled, log_errors)!
}

fn (value &'a MultiWorkspace) host['a]() &'a Backend { return value.owner.get().host.get() }

fn (value &MultiWorkspace) notify() ! {
	value.host().perform(Call{ kind: .notify, window_id: value.session().window_id })!
}

fn (value &MultiWorkspace) emit(kind EventKind, workspace []Native, source []WeakNative, id u64) ! {
	value.host().perform(Call{ kind: .emit, window_id: value.session().window_id, event: kind, objects: workspace, weak_workspaces: source, entity_id: id })!
}
