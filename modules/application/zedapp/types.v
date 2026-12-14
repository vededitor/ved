// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

import os

pub const native_platform = os.user_os()
pub const docs_url = 'https://zed.dev/docs/'
pub const status_url = 'https://status.zed.dev'
pub const merch_url = 'https://merch.zed.dev/'

// Stable native ownership identity for the source Arc<crashes::Client> global.
pub struct CrashHandler {
pub:
	client_id u64
}

pub struct ActionDefinition implements IClone {
pub:
	namespace   string
	name        string
	description string
}

pub fn (definition &ActionDefinition) qualified_name() string {
	return definition.namespace + '::' + definition.name
}

pub fn define_builtin_action_types(mut cx AppContext) {
	for definition in builtin_action_definitions(cx.debug_build) {
		cx.emit(HostRequest{
			operation: 'actions.define'
			text:      definition.qualified_name()
			data:      {
				'description': definition.description.clone()
			}
		})
	}
}

pub struct AppState implements IClone {
pub mut:
	id            u64
	fs_id         u64
	languages_id  u64
	user_store_id u64
	client_id     u64
}

pub struct WindowState implements IClone {
pub mut:
	id                      u64
	alive                   bool   = true
	kind                    string = 'multi_workspace'
	workspace_id            u64
	multi_workspace_id      u64
	active                  ?bool
	simple_fullscreen       bool
	fullscreen              bool
	focused_handle          u64
	focus_ancestors         []u64
	accessibility_tree_json ?string
	gpu_specs               ?GpuSpecs
	display_id              ?u64
	display_uuid            ?string
}

pub struct PaneState implements IClone {
pub mut:
	id            u64
	workspace_id  u64
	alive         bool = true
	items         []u64
	active_item   ?u64
	toolbar_items []string
}

pub struct WorkspaceState implements IClone {
pub mut:
	id                 u64
	alive              bool = true
	window_id          u64
	project_id         u64
	app_state_id       u64
	active_pane_id     u64
	project_group_key  string
	has_active_modal   bool
	editor_ids         []u64
	panels             map[string]u64
	actions            map[string]ActionBinding
	notifications      map[string]Notification
	left_status_items  []string
	right_status_items []string
	focus_handle       u64
}

pub struct WorktreeState implements IClone {
pub mut:
	id          u64
	alive       bool = true
	abs_path    string
	visible     bool = true
	root_is_dir bool
	entries     []string
}

pub struct SshConnection implements IClone {
pub mut:
	id      u64
	options map[string]string
}

pub struct ProjectState implements IClone {
pub mut:
	id                   u64
	alive                bool = true
	fs_id                u64
	languages_id         u64
	is_local             bool = true
	is_shared            bool
	is_via_collab        bool
	is_via_remote_server bool
	current_username     ?string
	remote_client        ?SshConnection
	worktrees            []WorktreeState
}

pub struct BufferState implements IClone {
pub mut:
	id                                 u64
	project_id                         u64
	alive                              bool = true
	text                               string
	file_path                          ?string
	language                           ?string
	capability                         string = 'read_write'
	content_language_detection_enabled bool
}

pub struct EditorState implements IClone {
pub mut:
	id                u64
	alive             bool = true
	project_id        u64
	workspace_id      u64
	buffer_id         u64
	singleton         bool = true
	title             string
	breadcrumb_header string
	read_only         bool
	should_serialize  bool = true
	selected_offset   int
	text_projection   ?string
}

pub struct FileMetadata {
pub:
	is_dir  bool
	is_fifo bool
}

pub struct ActionBinding implements IClone {
pub mut:
	name    string
	handler string
	data    map[string]string
}

pub struct UiBinding implements IClone {
pub mut:
	event   string
	handler string
	data    map[string]string
}

pub struct UiNode implements IClone {
pub mut:
	kind     string
	id       string
	text     string
	props    map[string]string
	flags    map[string]bool
	children []UiNode
	bindings []UiBinding
}

pub struct Notification implements IClone {
pub mut:
	id               string
	workspace_id     u64
	title            string
	body             string
	kind             string
	primary_label    string
	primary_icon     string
	primary_action   string
	secondary_label  string
	secondary_action string
	handler          string
	data             map[string]string
	content          ?UiNode
}

pub struct Task {
pub:
	id u64
}

pub struct TaskResult implements IClone {
pub:
	ok               bool = true
	error            string
	value            HostValue = HostUnit{}
	completion_order u64
}

pub struct DetachedTask implements IClone {
pub:
	task       Task
	context    string
	log_errors bool = true
}

// Context-owned snapshots stand in for native Entity/Arc services. Explicit
// request continuations retain IDs, not borrowed references to mutable maps.
pub struct AppContext {
pub mut:
	platform                        string = native_platform
	debug_build                     bool
	environment                     map[string]string
	can_select_mixed_files_and_dirs bool = true
	active_display_id               ?u64
	release_channel                 string = 'dev'
	release_channel_name            string = 'Zed Dev'
	app_id                          string = 'dev.zed.Zed-Dev'
	package_version                 string
	full_version                    string
	commit_sha                      ?string
	log_file                        string
	old_log_file                    string
	window_background               string
	paths                           map[string]string
	assets                          map[string]string
	app_states                      map[u64]AppState
	windows                         map[u64]WindowState
	window_order                    []u64
	workspaces                      map[u64]WorkspaceState
	panes                           map[u64]PaneState
	projects                        map[u64]ProjectState
	worktrees                       map[u64]WorktreeState
	buffers                         map[u64]BufferState
	editors                         map[u64]EditorState
	notifications                   map[string]Notification
	settings                        AppSettings
	workspace_runtime               WorkspaceRuntime
	actions_runtime                 ActionsRuntime
	settings_runtime                SettingsRuntime
	file_runtime                    FileRuntime
	host                            Host
	next_id                         u64 = 1
	tasks                           map[u64]bool
	completed_tasks                 map[u64]TaskResult
	task_completion_sequence        u64
	detached_tasks                  []DetachedTask
	logs                            []string
	warnings                        []string
	errors                          []string
}

pub fn (mut cx AppContext) alloc_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (cx &AppContext) workspace(id u64) !WorkspaceState {
	value := cx.workspaces[id] or { return error('Workspace was released') }
	if !value.alive { return error('Workspace was released') }
	return value.clone()
}

pub fn (cx &AppContext) window(id u64) !WindowState {
	value := cx.windows[id] or { return error('Window was released') }
	if !value.alive { return error('Window was released') }
	return value.clone()
}

pub fn (cx &AppContext) project(id u64) !ProjectState {
	value := cx.projects[id] or { return error('Project was released') }
	if !value.alive { return error('Project was released') }
	return value.clone()
}

pub fn (cx &AppContext) buffer(id u64) !BufferState {
	value := cx.buffers[id] or { return error('Buffer was released') }
	if !value.alive { return error('Buffer was released') }
	return value.clone()
}

pub fn (cx &AppContext) editor(id u64) !EditorState {
	value := cx.editors[id] or { return error('Editor was released') }
	if !value.alive { return error('Editor was released') }
	return value.clone()
}

pub fn (cx &AppContext) asset(path string) !string {
	return (cx.assets[path] or { return error('Bundled asset adapter is not connected: ${path}') }).clone()
}

pub fn (mut cx AppContext) show_notification(notification Notification) {
	if notification.workspace_id > 0 {
		mut workspace := cx.workspace(notification.workspace_id) or { return }
		workspace.notifications[notification.id] = notification.clone()
		cx.workspaces[workspace.id] = workspace.clone()
	} else {
		cx.notifications[notification.id] = notification.clone()
	}
	cx.emit(HostRequest{
		operation:    'notification.show'
		workspace_id: notification.workspace_id
		text:         notification.body.clone()
		title:        notification.title.clone()
		data:         {
			'id':             notification.id.clone()
			'primary_label':  notification.primary_label.clone()
			'primary_action': notification.primary_action.clone()
			'handler':        notification.handler.clone()
		}
	})
}

pub fn (mut cx AppContext) new_task() Task {
	$if !ownership ? {
		$compile_error('Build zedapp with V -ownership')
	}
	task := Task{ id: cx.alloc_id() }
	cx.tasks[task.id] = true
	return task
}

pub fn (mut cx AppContext) finish_task(task Task, value HostValue) {
	if task.id !in cx.tasks || task.id in cx.completed_tasks { return }
	cx.task_completion_sequence++
	cx.completed_tasks[task.id] = TaskResult{ value: value.clone(), completion_order: cx.task_completion_sequence }
}

pub fn (mut cx AppContext) fail_task(task Task, message string) {
	if task.id !in cx.tasks || task.id in cx.completed_tasks { return }
	cx.task_completion_sequence++
	cx.completed_tasks[task.id] = TaskResult{ ok: false, error: message.clone(), completion_order: cx.task_completion_sequence }
}

pub fn (cx &AppContext) task_result(task Task) ?TaskResult {
	result := cx.completed_tasks[task.id] or { return none }
	return result.clone()
}

pub fn (mut cx AppContext) ready_task(value HostValue) Task {
	task := cx.new_task()
	cx.finish_task(task, value.clone())
	return task
}

pub fn (mut cx AppContext) failed_task(message string) Task {
	task := cx.new_task()
	cx.fail_task(task, message)
	return task
}

pub fn (mut cx AppContext) detach_task(task Task, context string) {
	cx.detached_tasks << DetachedTask{ task: task, context: context.clone() }
}

pub fn (mut cx AppContext) ignore_task(task Task) {
	cx.detached_tasks << DetachedTask{ task: task, log_errors: false }
}

pub fn (mut cx AppContext) forget_task(task Task) {
	if task.id in cx.completed_tasks {
		cx.tasks.delete(task.id)
		cx.completed_tasks.delete(task.id)
	}
}

fn advance_detached_tasks(mut cx AppContext) bool {
	mut pending := []DetachedTask{}
	mut progressed := false
	for detached in cx.detached_tasks {
		if result := cx.task_result(detached.task) {
			if !result.ok && detached.log_errors {
				cx.errors << if detached.context.len > 0 {
					'${detached.context}: ${result.error}'
				} else {
					result.error.clone()
				}
			}
			progressed = true
		} else {
			pending << detached.clone()
		}
	}
	cx.detached_tasks = pending
	return progressed
}

// Hosts deliver native results, then pump until every ready continuation has
// advanced. Waiting requests stay pending; no native operation is fabricated.
pub fn pump(mut cx AppContext) {
	for {
		mut progress := advance_workspace_tasks(mut cx)
		progress = advance_action_tasks(mut cx) || progress
		progress = advance_settings_tasks(mut cx) || progress
		progress = advance_file_tasks(mut cx) || progress
		progress = advance_detached_tasks(mut cx) || progress
		if !progress { break }
	}
}
