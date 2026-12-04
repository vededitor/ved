// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub enum NativeOp {
	active_project_directory
	settings
	http_client
	workspace_fs
	project_environment
	local_directory_environment
	process_environment
	new_focus
	new_navigable_entry
	new_picker
	bind_picker
	focus
	contains_focused
	key_binding
	notify
	dismiss_event
	dispatch_confirm
	dispatch_secondary_confirm
	visible_worktrees
	worktree_for_id
	read_default_configuration
	apply_template
	open_path
	oci_token
	oci_manifest
	oci_templates_blob
	oci_features_blob
	poll_operation
	cancel_operation
	log_error
	format_devcontainer_error
}

pub struct NativeRequest implements Owned, Drop {
pub mut:
	op               NativeOp
	objects          []Object
	path             string
	registry         string
	repository       string
	token            string
	digest           string
	text             string
	environment      map[string]string
	entries          []TemplateEntry
	contexts         []DevContainerContext
	errors           []DevContainerError
	picker_callbacks []PickerCallbacks
	tree_id          u64
	flag             bool
	shell_system     bool
mut:
	released bool
}

pub struct NativeReply implements Owned, Drop {
pub mut:
	objects             []Object
	pending             []Object
	strings             []string
	errors              []string
	environment         map[string]string
	environment_present bool
	process_environment []RawEnvironmentEntry
	settings            SettingsContent
	worktrees           []WorktreeInfo
	templates           []DevContainerTemplate
	features            []DevContainerFeature
	layers              []string
	project_files       []string
	flag                bool
mut:
	released bool
}

pub struct Backend implements Owned {
pub:
	resource         NativeResource
	request          fn (&NativeResource, &NativeRequest) !NativeReply = missing_native_request
	spawn            fn (&NativeResource, Job) !                       = missing_spawn
	install          fn (&NativeResource, InitializeAction) !          = missing_install
	active_workspace fn (&NativeResource, WorkspaceAction) !           = missing_active_workspace
	toggle_modal     fn (&NativeResource, Object, ModalFactory) !      = missing_toggle_modal
}

pub struct MissingDependency {
pub:
	name string
}

pub fn (failure MissingDependency) msg() string { return 'Missing dependency: ${failure.name}' }

pub fn (failure MissingDependency) code() int { return 9001 }

fn missing_native_request(resource &NativeResource, request &NativeRequest) !NativeReply {
	return MissingDependency{ name: 'dev_container native ${request.op}' }
}

fn missing_spawn(resource &NativeResource, job Job) ! {
	defer { drop_owned(job) }
	return error('Missing dependency: GPUI detached task scheduler')
}

fn missing_install(resource &NativeResource, action InitializeAction) ! {
	defer { drop_owned(action) }
	return error('Missing dependency: App::on_action')
}

fn missing_active_workspace(resource &NativeResource, action WorkspaceAction) ! {
	defer { drop_owned(action) }
	return error('Missing dependency: workspace::with_active_or_new_workspace')
}

fn missing_toggle_modal(resource &NativeResource, workspace Object, factory ModalFactory) ! {
	defer {
		drop_owned(workspace)
		drop_owned(factory)
	}
	return error('Missing dependency: Workspace::toggle_modal')
}

pub fn (host &Host) request(request NativeRequest) !NativeReply {
	defer { drop_owned(request) }
	return host.backend().request(&host.backend().resource, &request)!
}

fn (host &Host) discard(request NativeRequest) ! {
	reply := host.request(request)!
	drop_owned(reply)
}

fn (host &Host) object(request NativeRequest) !Object {
	mut reply := host.request(request)!
	defer { drop_owned(reply) }
	if reply.objects.len != 1 { return error('Native object reply requires exactly one owner') }
	return reply.objects.pop()
}

fn (host &Host) notify() ! { host.discard(NativeRequest{ op: .notify })! }

fn (host &Host) log_error(message &string) {
	reply := host.request(NativeRequest{ op: .log_error, text: message.clone() }) or { return }
	drop_owned(reply)
}

fn (host &Host) focus(object &Object) ! {
	host.discard(NativeRequest{ op: .focus, objects: [object.clone()] })!
}

fn (host &Host) contains_focused(object &Object) !bool {
	reply := host.request(NativeRequest{ op: .contains_focused, objects: [object.clone()] })!
	result := reply.flag
	drop_owned(reply)
	return result
}

fn (host &Host) spawn(job Job) ! { host.backend().spawn(&host.backend().resource, job)! }

@[markused]
pub fn (mut request NativeRequest) drop() {
	if request.released { return }
	request.released = true
	release_objects(mut request.objects)
	release_template_entries(mut request.entries)
	for request.contexts.len > 0 {
		value := request.contexts.pop()
		drop_owned(value)
	}
	unsafe { request.contexts.free() }
	for request.picker_callbacks.len > 0 {
		value := request.picker_callbacks.pop()
		drop_owned(value)
	}
	unsafe { request.picker_callbacks.free() }
	for request.errors.len > 0 {
		value := request.errors.pop()
		drop_owned(value)
	}
	unsafe {
		request.errors.free()
		request.path.free()
		request.registry.free()
		request.repository.free()
		request.token.free()
		request.digest.free()
		request.text.free()
	}
	release_environment(mut request.environment)
}

@[markused]
pub fn (mut reply NativeReply) drop() {
	if reply.released { return }
	reply.released = true
	release_objects(mut reply.objects)
	release_objects(mut reply.pending)
	release_strings(mut reply.strings)
	release_strings(mut reply.errors)
	release_environment(mut reply.environment)
	for reply.process_environment.len > 0 {
		value := reply.process_environment.pop()
		drop_owned(value)
	}
	for reply.worktrees.len > 0 {
		value := reply.worktrees.pop()
		drop_owned(value)
	}
	for reply.templates.len > 0 {
		value := reply.templates.pop()
		drop_owned(value)
	}
	for reply.features.len > 0 {
		value := reply.features.pop()
		drop_owned(value)
	}
	release_strings(mut reply.layers)
	release_strings(mut reply.project_files)
	unsafe {
		reply.process_environment.free()
		reply.worktrees.free()
		reply.templates.free()
		reply.features.free()
	}
}

fn release_environment(mut values map[string]string) {
	moved := values.move()
	unsafe { values.free() }
	drop_owned(moved)
}

pub struct NativeOperation implements Owned, Drop {
	host Host
mut:
	pending  []Object
	ready    []NativeReply
	released bool
}

fn start_operation(host &Host, request NativeRequest) !NativeOperation {
	mut reply := host.request(request)!
	if reply.pending.len > 0 {
		pending := reply.pending.pop()
		drop_owned(reply)
		return NativeOperation{ host: host.clone(), pending: [pending] }
	}
	return NativeOperation{ host: host.clone(), ready: [reply] }
}

fn (mut operation NativeOperation) poll() !bool {
	if operation.ready.len > 0 { return true }
	if operation.pending.len != 1 { return error('Native operation has no pending or ready state') }
	mut reply := operation.host.request(NativeRequest{ op: .poll_operation, objects: [operation.pending[0].clone()] })!
	if reply.pending.len > 0 {
		drop_owned(reply)
		return false
	}
	release_objects(mut operation.pending)
	operation.ready << reply
	return true
}

fn (mut operation NativeOperation) take() !NativeReply {
	if operation.ready.len != 1 {
		return error('Native operation is not ready or already consumed')
	}
	return operation.ready.pop()
}

@[markused]
pub fn (mut operation NativeOperation) drop() {
	if operation.released { return }
	operation.released = true
	if operation.pending.len > 0 {
		operation.host.discard(NativeRequest{ op: .cancel_operation, objects: [operation.pending[0].clone()] }) or {}
	}
	release_objects(mut operation.pending)
	for operation.ready.len > 0 {
		mut value := operation.ready.pop()
		value.drop()
	}
	unsafe { operation.ready.free() }
	operation.host.drop()
}
