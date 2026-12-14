// SPDX-License-Identifier: GPL-3.0-or-later
module agentserverstore

import sync.arc

// Primitive sibling-module operations. None implements a selected-file algorithm.
pub enum Operation {
	new_async_mutex
	lock_async_mutex
	create_dir
	is_dir
	is_file
	metadata
	read_dir
	read_dir_next
	lock_shared
	lock_exclusive
	try_lock_exclusive
	rename
	remove_file
	remove_dir
	start_default_environment
	await_default_environment
	platform_keys
	node_binary
	npm_environment
	run_npm
	read_package_executable
	github_release
	download_archive
	download_raw_binary
	start_remote_command
	await_remote_command
	visible_worktree_paths
	send_agents_updated
	emit_agents_updated
	watch_send
	subscribe_settings
	subscribe_registry
	refresh_registry
	register_remote_handlers
	register_headless_handler
	current_home
	external_agents_directory
	should_redact
	debug_string
	debug_path
	expand_tilde
	log_error
	log_warning
	log_debug
	log_info
	client_has_wsl_interop
	create_watch
	watch_receive
	send_new_version
	send_loading_status
}

pub struct Call implements IClone {
pub:
	op                   Operation
	resource             u64
	second_resource      u64
	project_id           u64
	store_id             u64
	path                 string
	other_path           string
	text                 string
	second_text          string
	strings              []string
	env                  map[string]string
	optional_text        OptionalString
	archive_kind         ArchiveKind
	recursive            bool
	ignore_if_not_exists bool
}

pub struct Reply implements IClone {
pub:
	flag          bool
	id            u64
	second_id     u64
	text          string
	optional_text OptionalString
	strings       []string
	env           map[string]string
	metadata      Metadata
	command       ProtoCommand
	assets        []ReleaseAsset
}

pub struct RegistrySnapshot implements IClone {
pub:
	registry_available bool
	registry_agents    []RegistryAgent
}

// Every callback must be capture-free. Its mutable/owned state lives in the
// retained host context addressed by u64 and is released by release_host.
// Do not put an owning V closure in a function field: V does not drop captures
// in ordinary FnType fields. Executor jobs below are concrete owned values.
pub struct NativeApi {
pub:
	request             fn (u64, &Call) !Reply            = missing_request
	read_settings       fn (u64) !AllAgentServersSettings = missing_settings
	read_registry       fn (u64) !RegistrySnapshot        = missing_registry
	parse_url           fn (u64, &string) !ParsedUrl      = missing_parse_url
	path_file_name      fn (u64, &string) OptionalString  = missing_path_component
	path_parent         fn (u64, &string) OptionalString  = missing_path_component
	path_with_file_name fn (u64, &string, &string) string = missing_with_file_name
	path_join           fn (u64, &[]string) string        = missing_join_path
	// These callbacks take their job by value and own it until run/cancellation.
	schedule_command          fn (u64, CommandJob) !u64                                     = missing_schedule
	await_command             fn (u64, u64) !ResolvedAgentServerCommand                     = missing_await
	detach_cleanup            fn (u64, CleanupJob) !                                        = missing_cleanup
	delay_shared_notification fn (u64, SharedNotification) !                                = missing_shared
	detach_watch_forward      fn (u64, WatchForwardJob) !                                   = missing_watch_forward
	update_settings_file      fn (u64, string, fn (mut AllAgentServersSettings, &string)) ! = missing_settings_update
	downgrade_resource        fn (u64, ResourceKind, u64) !u64 = missing_downgrade
	upgrade_resource          fn (u64, ResourceKind, u64) ?u64 = missing_upgrade
	release_weak              fn (u64, ResourceKind, u64)      = missing_release
	release_resource          fn (u64, ResourceKind, u64)      = missing_release
	release_host              fn (u64)                         = static_host_release
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('agentserverstore requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() {
	// NativeApi callbacks are capture-free function pointers. The explicit host
	// context owns all callback state and releases it exactly once here.
	core.api.release_host(core.id)
}

// Adopt an already retained native resource. Cloning shares precisely this lease.
pub fn adopt_native(host &Host, kind ResourceKind, id u64) Native {
	return Native{ core: arc.new(NativeCore{ host: host.clone(), kind: kind, id: id }) }
}

pub fn (value &Native) clone() Native { return Native{ core: value.core.clone() } }

pub fn (value &Native) id() u64 { return value.core.get().id }

pub fn (value &Native) kind() ResourceKind { return value.core.get().kind }

pub fn (value &Native) strong_count() u64 { return value.core.strong_count() }

pub fn (value &Native) downgrade() !WeakNative {
	resource := value.core.get()
	host := resource.host.core.get()
	token := host.api.downgrade_resource(host.id, resource.kind, resource.id)!
	return WeakNative{ core: arc.new(WeakNativeCore{ host: resource.host.clone(), token: token, kind: resource.kind }) }
}

pub fn (weak &WeakNative) clone() WeakNative { return WeakNative{ core: weak.core.clone() } }

pub fn (weak &WeakNative) upgrade() ?Native {
	lease := weak.core.get()
	host := lease.host.core.get()
	// Native upgrade checks the entity generation atomically and retains it.
	// A separately adopted strong wrapper also keeps that native generation alive.
	if id := host.api.upgrade_resource(host.id, lease.kind, lease.token) {
		return adopt_native(&lease.host, lease.kind, id)
	}
	return none
}

@[markused]
pub fn (mut value Native) drop() { value.core.drop() }

@[markused]
pub fn (mut weak WeakNative) drop() { weak.core.drop() }

@[markused]
fn (mut weak WeakNativeCore) drop() {
	host := weak.host.core.get()
	host.api.release_weak(host.id, weak.kind, weak.token)
	weak.host.drop()
}

@[markused]
fn (mut value NativeCore) drop() {
	core := value.host.core.get()
	core.api.release_resource(core.id, value.kind, value.id)
	value.host.drop()
}

pub fn (host &Host) call(request &Call) !Reply {
	core := host.core.get()
	return core.api.request(core.id, request)
}

fn missing_parse_url(_ u64, _ &string) !ParsedUrl { panic('missing exact url::Url parser adapter') }

fn missing_request(_ u64, call &Call) !Reply {
	return error('missing agent-server dependency: ${call.op}')
}

fn missing_schedule(_ u64, job CommandJob) !u64 {
	drop_owned(job)
	return error('missing command executor')
}

fn missing_await(_ u64, _ u64) !ResolvedAgentServerCommand {
	return error('missing command future await')
}

fn missing_cleanup(_ u64, job CleanupJob) ! {
	drop_owned(job)
	return error('missing background cleanup executor')
}

fn missing_shared(_ u64, notification SharedNotification) ! {
	drop_owned(notification)
	return error('missing delayed notification executor')
}

fn missing_watch_forward(_ u64, job WatchForwardJob) ! {
	drop_owned(job)
	return error('missing watch forwarding executor')
}

fn missing_settings_update(_ u64, id string, _ fn (mut AllAgentServersSettings, &string)) ! {
	drop_owned(id)
	return error('missing atomic settings file update')
}

fn missing_downgrade(_ u64, _ ResourceKind, _ u64) !u64 {
	return error('missing native weak-token adapter')
}

fn missing_upgrade(_ u64, _ ResourceKind, _ u64) ?u64 {
	panic('missing native atomic weak upgrade adapter')
}

fn missing_release(_ u64, kind ResourceKind, _ u64) { panic('missing native release for ${kind}') }

fn static_host_release(_ u64) {}

fn (host &Host) log(op Operation, message string) {
	host.call(&Call{ op: op, text: message.clone() }) or { panic(err) }
}

fn service_id(services &[]Native, kind ResourceKind) !u64 {
	for service in services { if service.kind() == kind { return service.id() } }
	return error('missing ${kind} service')
}

fn service_clone(services &[]Native, kind ResourceKind) !Native {
	for service in services { if service.kind() == kind { return service.clone() } }
	return error('missing ${kind} service')
}

fn lock_file(host &Host, filesystem &Native, path &string, op Operation) !Native {
	reply := host.call(&Call{ op: op, resource: filesystem.id(), path: path.clone() })!
	return adopt_native(host, .file_lock, reply.id)
}

fn try_lock_file(host &Host, filesystem &Native, path &string) ![]Native {
	reply := host.call(&Call{ op: .try_lock_exclusive, resource: filesystem.id(), path: path.clone() })!
	if !reply.flag { return []Native{} }
	return [adopt_native(host, .file_lock, reply.id)]
}

fn is_dir(host &Host, filesystem &Native, path &string) !bool {
	return host.call(&Call{ op: .is_dir, resource: filesystem.id(), path: path.clone() })!.flag
}

fn is_file(host &Host, filesystem &Native, path &string) !bool {
	return host.call(&Call{ op: .is_file, resource: filesystem.id(), path: path.clone() })!.flag
}

fn open_directory(host &Host, filesystem &Native, path &string) !Native {
	reply := host.call(&Call{ op: .read_dir, resource: filesystem.id(), path: path.clone() })!
	return adopt_native(host, .directory_stream, reply.id)
}

fn next_directory_entry(host &Host, stream &Native) !OptionalString {
	reply := host.call(&Call{ op: .read_dir_next, resource: stream.id() })!
	if !reply.flag { return OptionalString{} }
	return some_string(reply.text.clone())
}

fn metadata(host &Host, filesystem &Native, path &string) !Metadata {
	return host.call(&Call{ op: .metadata, resource: filesystem.id(), path: path.clone() })!.metadata
}

fn send_watch(host &Host, sender &Native, value &OptionalString) {
	// The source intentionally ignores send failures when a receiver has closed.
	host.call(&Call{ op: .watch_send, resource: sender.id(), optional_text: value.clone() }) or { return }
}

pub fn await_command(task CommandTask) !ResolvedAgentServerCommand {
	core := task.host.core.get()
	return core.api.await_command(core.id, task.lease.id())
}

// BEGIN agent_server_store comment L1476
// Taken before looking for the installation, so that a cleanup in another
// END agent_server_store comment
// BEGIN agent_server_store comment L1477
// process can't remove it between this check and the agent starting.
// END agent_server_store comment
// BEGIN agent_server_store comment L1480
// Not every file system supports locking. The agent still works without
// END agent_server_store comment
// BEGIN agent_server_store comment L1481
// a lease, and cleanup never removes a version it can't lock.
// END agent_server_store comment
// BEGIN agent_server_store comment L1491
// Installing replaces the version directory. If another connection or
// END agent_server_store comment
// BEGIN agent_server_store comment L1492
// Zed process installed this version at the same time, it would remove
// END agent_server_store comment
// BEGIN agent_server_store comment L1493
// the directory that the first agent is already running from.
// END agent_server_store comment
pub fn run_cleanup(job CleanupJob) {
	remove_stale_versioned_archive_cache_dirs(&job.host, &job.filesystem, &job.base_dir, &job.current_version_dir) or {
		job.host.log(.log_error, err.msg())
	}
}

pub fn create_forwarding_channel(host &Host, client &Native, project_id u64, name &string, version_only bool) !Native {
	reply := host.call(&Call{ op: .create_watch })!
	sender := adopt_native(host, .watch_sender, reply.id)
	receiver := adopt_native(host, .watch_receiver, reply.second_id)
	core := host.core.get()
	core.api.detach_watch_forward(core.id, WatchForwardJob{ host: host.clone(), client: client.clone(), receiver: receiver, project_id: project_id, name: name.clone(), version_only: version_only })!
	return sender
}

pub fn run_watch_forward(job WatchForwardJob) ! {
	if job.version_only {
		reply := job.host.call(&Call{ op: .watch_receive, resource: job.receiver.id() }) or { return }
		if reply.optional_text.present {
			job.host.call(&Call{ op: .send_new_version, resource: job.client.id(), project_id: job.project_id, text: job.name.clone(), optional_text: reply.optional_text.clone() })!
		}
		return
	}
	for {
		reply := job.host.call(&Call{ op: .watch_receive, resource: job.receiver.id() }) or { return }
		job.host.call(&Call{ op: .send_loading_status, resource: job.client.id(), project_id: job.project_id, text: job.name.clone(), optional_text: reply.optional_text.clone() })!
	}
}

fn missing_path_component(_ u64, _ &string) OptionalString {
	panic('missing std::path component adapter')
}

fn missing_with_file_name(_ u64, _ &string, _ &string) string {
	panic('missing std::path::with_file_name adapter')
}

fn missing_join_path(_ u64, _ &[]string) string { panic('missing std::path::join adapter') }

fn missing_settings(_ u64) !AllAgentServersSettings { return error('missing settings-store read') }

fn missing_registry(_ u64) !RegistrySnapshot { return error('missing agent-registry snapshot') }

pub fn (host &Host) read_settings() !AllAgentServersSettings {
	core := host.core.get()
	return core.api.read_settings(core.id)
}

pub fn (host &Host) read_registry() !RegistrySnapshot {
	core := host.core.get()
	return core.api.read_registry(core.id)
}
