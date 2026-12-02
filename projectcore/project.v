// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

// Project owns every store lease. Shared native identity is retained by cloning
// Native's Arc; immutable inputs use &, and mutations require an exclusive mut.
fn new_project(host Host, options ProjectOptions) !Project {
	mut services := map[string]Native{}
	for item in options.handles { services[item.service.str()] = item.native.clone() }
	if Service.project.str() !in services {
		reply := host.request(NativeRequest{ op: .new_project_entity, service: .project })!
		services[Service.project.str()] = host.native(reply.id)
	}
	return Project{
		host_api:               host
		services:               services
		retained_models:        new_models()
		downloads:              new_downloads()
		search_query_history:   Project.new_search_history()
		search_include_history: Project.new_search_history()
		search_exclude_history: Project.new_search_history()
		remote_options:         options.remote_options.clone()
	}
}

fn (project &Project) call(service Service, op NativeOp, arguments NativeRequest) !NativeReply {
	mut request := arguments
	request.service = service
	request.op = op
	if service.str() in project.services {
		request.handles << project.services[service.str()].clone()
	}
	return project.host_api.request(request)
}

fn (project &Project) dependencies(services []Service) []Native {
	mut result := []Native{}
	for service in services {
		if service.str() in project.services { result << project.services[service.str()].clone() }
	}
	return result
}

fn (mut project Project) create_service(service Service, op NativeOp, dependencies []Service, arguments NativeRequest) ! {
	mut request := arguments
	request.handles = project.dependencies(dependencies)
	reply := project.call(service, op, request)!
	project.services[service.str()] = project.host_api.native(reply.id)
}

fn (mut project Project) subscribe(service Service, op NativeOp) ! {
	reply := project.call(service, op, NativeRequest{ handles: project.dependencies([.project]) })!
	for id in reply.handles { project.subscriptions << project.host_api.native(id) }
}

// project.rs adapted L344:C013
// [`lsp::notification::DidOpenTextDocument`] was sent to this server using the buffer data.
// end project.rs adapted L344:C013
// project.rs adapted L345:C014
// Zed's buffer-related data is updated accordingly.
// end project.rs adapted L345:C014
// project.rs adapted L361:C015
// Optional link to display as a button in the toast.
// end project.rs adapted L361:C015
// project.rs adapted L441:C016
// The remote server's `~/.agents/skills` changed.
// end project.rs adapted L441:C016
fn (mut project Project) emit(event Event) { project.events << event }

fn (project &Project) log(message string) {
	project.call(.project, .log, NativeRequest{ text: message }) or {}
}

pub fn Project.init(host &Host) ! {
	for handler in ['handle_add_collaborator', 'handle_update_project_collaborator',
		'handle_remove_collaborator', 'handle_update_project', 'handle_unshare_project',
		'handle_update_buffer', 'handle_update_worktree', 'handle_synchronize_buffers',
		'handle_search_candidate_buffers', 'handle_open_buffer_by_id', 'handle_open_buffer_by_path',
		'handle_open_new_buffer', 'handle_create_buffer_for_peer', 'handle_toggle_lsp_logs',
		'handle_create_image_for_peer', 'handle_find_search_candidates_chunk',
		'handle_find_search_candidates_cancel', 'handle_create_file_for_peer'] {
		request := handler in ['handle_update_buffer', 'handle_synchronize_buffers',
			'handle_search_candidate_buffers', 'handle_open_buffer_by_id', 'handle_open_buffer_by_path',
			'handle_open_new_buffer', 'handle_find_search_candidates_chunk']
		host.request(NativeRequest{ op: .register_handler, service: .client, text: handler, flag: request })!
	}
	for service in [Service.worktree, .buffer, .lsp, .git, .settings, .task, .toolchain, .dap,
		.breakpoint, .context_server] {
		host.request(NativeRequest{ op: .initialize, service: service })!
	}
}

// project.rs adapted L211:C001
// Semantics-aware entity that is relevant to one or more Worktree with the files.
// end project.rs adapted L211:C001
// project.rs adapted L212:C002
// Project is responsible for tasks, LSP and collab queries, synchronizing worktree states accordingly.
// end project.rs adapted L212:C002
// project.rs adapted L213:C003
// Maps Worktree entries with its own logic using entry ID and ProjectPath structs.
// end project.rs adapted L213:C003
// project.rs adapted L214:C004
// Source paragraph separator.
// end project.rs adapted L214:C004
// project.rs adapted L215:C005
// Can be either local (for the project opened on the same host) or remote.(for collab projects, browsed by multiple remote users).
// end project.rs adapted L215:C005
// project.rs adapted L231:C006
// todo lw explain the client_state x remote_client matrix, its super confusing
// end project.rs adapted L231:C006
pub fn Project.local(host Host, options ProjectOptions) !Project {
	flags := options.flags
	env := options.environment.clone()
	mut project := new_project(host, options)!
	project.subscribe(.project, .start_ordered_messages)!
	project.create_service(.snippets, .construct_local, [.filesystem], NativeRequest{})!
	project.create_service(.worktree, .construct_local, [.filesystem], NativeRequest{ flag: false })!
	if flags.init_worktree_trust {
		project.call(.trusted_worktrees, .track_worktree_trust, NativeRequest{ handles: project.dependencies([.worktree]) })!
	}
	project.subscribe(.worktree, .subscribe_events)!
	project.create_service(.context_server, .construct_local, [.worktree, .project], NativeRequest{ flag: false })!
	project.create_service(.environment, .construct_local, [.worktree], NativeRequest{ environment: env })!
	project.create_service(.manifest, .construct_local, [.worktree], NativeRequest{})!
	project.create_service(.toolchain, .construct_local, [.language_registry, .worktree, .environment,
		.manifest], NativeRequest{})!
	project.create_service(.buffer, .construct_local, [.worktree], NativeRequest{})!
	project.subscribe(.buffer, .subscribe_events)!
	project.create_service(.bookmark, .construct_local, [.worktree, .buffer], NativeRequest{})!
	project.create_service(.breakpoint, .construct_local, [.worktree, .buffer], NativeRequest{})!
	project.create_service(.dap, .construct_local, [.client, .node, .filesystem, .environment,
		.toolchain, .worktree, .breakpoint], NativeRequest{ flag: false })!
	project.subscribe(.dap, .subscribe_events)!
	project.create_service(.image, .construct_local, [.worktree], NativeRequest{})!
	project.subscribe(.image, .subscribe_events)!
	project.create_service(.prettier, .construct_local, [.node, .filesystem, .language_registry,
		.worktree], NativeRequest{})!
	project.create_service(.git, .construct_local, [.worktree, .buffer, .environment, .filesystem], NativeRequest{})!
	project.call(.git, .set_project, NativeRequest{ handles: project.dependencies([.project]) })!
	project.create_service(.task, .construct_local, [.buffer, .worktree, .toolchain, .environment,
		.git], NativeRequest{})!
	project.create_service(.settings, .construct_local, [.filesystem, .worktree, .task], NativeRequest{ flag: flags.watch_global_configs })!
	project.subscribe(.settings, .subscribe_events)!
	project.create_service(.lsp, .construct_local, [.buffer, .worktree, .prettier, .toolchain,
		.environment, .manifest, .language_registry, .client, .filesystem], NativeRequest{})!
	project.create_service(.agent_server, .construct_local, [.node, .filesystem, .environment,
		.client], NativeRequest{})!
	project.subscribe(.lsp, .subscribe_events)!
	project.subscribe(.project, .on_release)!
	return project
}

// project.rs adapted L1735:C093
// remote server -> local machine handlers
// end project.rs adapted L1735:C093
pub fn Project.remote(host Host, options ProjectOptions) !Project {
	flags := options.flags
	mut project := new_project(host, options)!
	if Service.remote.str() !in project.services {
		return error('remote project requires a RemoteClient lease')
	}
	project.subscribe(.project, .start_ordered_messages)!
	project.create_service(.snippets, .construct_local, [.filesystem], NativeRequest{})!
	project.create_service(.worktree, .construct_remote, [.remote], NativeRequest{ id: remote_server_project_id, style: project.path_style_from_options() })!
	project.subscribe(.worktree, .subscribe_events)!
	if flags.init_worktree_trust {
		project.call(.trusted_worktrees, .track_worktree_trust, NativeRequest{ id: remote_server_project_id, handles: project.dependencies([
			.worktree,
			.remote,
		]), text: project.remote_identity_value() })!
	}
	project.create_service(.buffer, .construct_remote, [.worktree, .remote], NativeRequest{ id: remote_server_project_id })!
	project.create_service(.image, .construct_remote, [.worktree, .remote], NativeRequest{ id: remote_server_project_id })!
	project.subscribe(.buffer, .subscribe_events)!
	project.create_service(.toolchain, .construct_remote, [.worktree, .remote], NativeRequest{ id: remote_server_project_id })!
	project.create_service(.context_server, .construct_remote, [.remote, .worktree, .project], NativeRequest{ id: remote_server_project_id })!
	project.create_service(.environment, .construct_local, [.worktree, .remote], NativeRequest{})!
	project.create_service(.lsp, .construct_remote, [.buffer, .worktree, .language_registry, .remote], NativeRequest{ id: remote_server_project_id })!
	project.subscribe(.lsp, .subscribe_events)!
	project.create_service(.bookmark, .construct_local, [.worktree, .buffer], NativeRequest{})!
	project.create_service(.breakpoint, .construct_remote, [.remote, .buffer, .worktree], NativeRequest{ id: remote_server_project_id })!
	project.create_service(.dap, .construct_remote, [.remote, .breakpoint, .worktree, .node, .client,
		.filesystem], NativeRequest{ id: remote_server_project_id })!
	project.create_service(.git, .construct_remote, [.worktree, .buffer, .remote], NativeRequest{ id: remote_server_project_id })!
	project.call(.git, .set_project, NativeRequest{ handles: project.dependencies([.project]) })!
	project.create_service(.task, .construct_remote, [.buffer, .worktree, .toolchain, .remote,
		.git], NativeRequest{ id: remote_server_project_id })!
	project.create_service(.settings, .construct_remote, [.filesystem, .worktree, .task, .remote], NativeRequest{ flag: false })!
	project.subscribe(.settings, .subscribe_events)!
	project.create_service(.agent_server, .construct_remote, [.remote, .worktree], NativeRequest{ id: remote_server_project_id })!
	project.subscribe(.remote, .subscribe_events)!
	project.subscribe(.project, .on_release)!
	project.subscribe(.project, .on_app_quit)!
	// Remote-server messages route to each concrete entity before handlers start.
	for service in [Service.project, .buffer, .worktree, .lsp, .dap, .breakpoint, .settings, .git,
		.agent_server] {
		project.call(.remote, .subscribe_entity, NativeRequest{ id: remote_server_project_id, handles: project.dependencies([service]) })!
	}
	for name in ['handle_create_buffer_for_peer', 'handle_create_image_for_peer',
		'handle_create_file_for_peer', 'handle_update_worktree', 'handle_update_project', 'handle_toast',
		'handle_global_skills_changed', 'handle_telemetry_event',
		'handle_language_server_prompt_request', 'handle_language_server_show_document_request',
		'handle_hide_toast', 'handle_update_buffer_from_remote_server', 'handle_trust_worktrees',
		'handle_restrict_worktrees', 'handle_find_search_candidates_chunk',
		'handle_find_search_candidates_cancel'] {
		request := name in ['handle_language_server_prompt_request',
			'handle_language_server_show_document_request', 'handle_update_buffer_from_remote_server',
			'handle_trust_worktrees', 'handle_restrict_worktrees', 'handle_find_search_candidates_chunk']
		project.call(.remote, .register_handler, NativeRequest{ text: name, flag: request })!
	}
	for service in [Service.buffer, .worktree, .lsp, .settings, .task, .toolchain, .dap, .breakpoint,
		.git, .agent_server] {
		project.call(service, .initialize_remote, NativeRequest{ handles: project.dependencies([.remote]) })!
	}
	return project
}

pub fn Project.in_room(host Host, remote_id u64, options ProjectOptions) !Project {
	host.request(NativeRequest{ service: .client, op: .connect, flag: true })!
	mut subscriptions := []Native{}
	for service in [Service.project, .buffer, .git, .worktree, .lsp, .settings, .dap, .breakpoint] {
		reply := host.request(NativeRequest{ service: .client, op: .subscribe_pending_entity, id: remote_id, text: service.str() })!
		subscriptions << host.native(reply.id)
	}
	committer := host.request(NativeRequest{ service: .git, op: .get_git_committer })!
	reply := host.request(NativeRequest{ service: .client, op: .join_project, id: remote_id, text: committer.text.clone(), text2: committer.payload.clone(), texts: current_project_features.clone() })!
	if reply.join.len == 0 { return error('missing JoinProjectResponse') }
	return Project.from_join_project_response(host, &reply.join[0], subscriptions, false, options)
}

// project.rs adapted L1903:C094
// In this remote case we pass None for the environment
// end project.rs adapted L1903:C094
pub fn Project.from_join_project_response(host Host, response &JoinResponse, subscriptions []Native, run_tasks bool, options ProjectOptions) !Project {
	mut project := new_project(host, options)!
	project.client_state = ClientState{ kind: .collab, remote_id: response.project_id, replica_id: response.replica_id, capability: .read_write }
	project.join_project_response_message_id = response.message_id
	style := if response.windows_paths { PathStyle.windows } else { PathStyle.unix }
	project.create_service(.worktree, .construct_remote, [.client], NativeRequest{ id: response.project_id, style: style, flag: true })!
	project.create_service(.buffer, .construct_remote, [.worktree, .client], NativeRequest{ id: response.project_id })!
	project.create_service(.image, .construct_remote, [.worktree, .client], NativeRequest{ id: response.project_id })!
	project.create_service(.environment, .construct_local, [.worktree], NativeRequest{ flag: true })!
	project.create_service(.bookmark, .construct_local, [.worktree, .buffer], NativeRequest{})!
	project.create_service(.breakpoint, .construct_remote, [.client, .buffer, .worktree], NativeRequest{ id: response.project_id })!
	project.create_service(.dap, .construct_collab, [.client, .breakpoint, .worktree, .filesystem], NativeRequest{ id: response.project_id })!
	project.create_service(.lsp, .construct_remote, [.buffer, .worktree, .language_registry, .client], NativeRequest{ id: response.project_id })!
	project.create_service(.git, .construct_remote, [.worktree, .buffer, .client], NativeRequest{ id: response.project_id })!
	if run_tasks {
		project.create_service(.task, .construct_remote, [.buffer, .worktree, .client, .git], NativeRequest{ id: response.project_id, flag: true })!
	} else {
		project.create_service(.task, .construct_noop, []Service{}, NativeRequest{})!
	}
	project.create_service(.settings, .construct_remote, [.filesystem, .worktree, .task], NativeRequest{ flag: true })!
	project.create_service(.agent_server, .construct_collab, []Service{}, NativeRequest{})!
	project.create_service(.snippets, .construct_local, [.filesystem], NativeRequest{})!
	project.call(.git, .set_project, NativeRequest{ handles: project.dependencies([.project]) })!
	project.create_service(.context_server, .construct_local, [.worktree, .project], NativeRequest{ flag: false })!
	project.subscribe(.project, .start_ordered_messages)!
	for service in [Service.worktree, .buffer, .lsp, .settings, .dap] {
		project.subscribe(service, .subscribe_events)!
	}
	project.subscribe(.project, .on_release)!
	project.set_role(response.role)!
	for worktree in response.worktrees {
		created := project.call(.worktree, .construct_remote_worktree, NativeRequest{ id: response.project_id, id2: u64(response.replica_id), style: style, worktrees: [worktree.clone()], handles: project.dependencies([.client]) })!
		for tree in created.worktrees { project.add_worktree(&tree)! }
	}
	project.call(.lsp, .set_language_server_statuses_from_proto, NativeRequest{ language_servers: response.language_servers.clone(), capabilities: response.capabilities.clone(), handles: project.dependencies([.project]) })!
	for i, subscription in subscriptions {
		service := [Service.project, .buffer, .git, .worktree, .lsp, .settings, .dap, .breakpoint][i]
		project.call(.client, .set_subscription_entity, NativeRequest{ id: subscription.id, handles: project.dependencies([service]) })!
		project.subscriptions << subscription.clone()
	}
	mut user_ids := []u64{}
	for collaborator in response.collaborators { user_ids << collaborator.user_id }
	project.call(.user_store, .get_users, NativeRequest{ ids: user_ids })!
	project.set_collaborators_from_proto(response.collaborators.clone())!
	return project
}

pub fn Project.new_search_history() SearchHistory { return SearchHistory{} }

pub fn (mut project Project) release() {
	if project.released { return }
	project.released = true
	if Service.remote.str() in project.services {
		project.call(.remote, .shutdown_processes, NativeRequest{ flag: true }) or { project.log(err.msg()) }
		project.services.delete(Service.remote.str())
	}
	match project.client_state.kind {
		.local {}
		.shared { project.unshare_internal() or {} }
		.collab {
			project.call(.client, .leave_project, NativeRequest{ id: project.client_state.remote_id }) or {}
			project.disconnected_from_host_internal()
		}
	}
}

// GPUI invokes release on entity teardown; an owned V Project additionally uses
// Drop so early returns and scope exits execute that same cleanup exactly once.
// A custom Drop suppresses V's generated field destruction, so every owning
// field is destructively reset after release has finished using the services.
@[markused]
pub fn (mut project Project) drop() {
	if project.storage_dropped { return }
	project.release()
	project.storage_dropped = true
	project.services = map[string]Native{}
	project.client_state = ClientState{}
	project.remote_options = []RemoteConnection{}
	project.collaborator_list = []Collaborator{}
	project.subscriptions = []Native{}
	project.search_query_history = SearchHistory{}
	project.search_include_history = SearchHistory{}
	project.search_exclude_history = SearchHistory{}
	project.last_worktree_paths = WorktreePaths{}
	project.retained_models.drop()
	project.downloads.drop()
	project.ordered_messages = []BufferOrderedMessage{}
	project.buffers_needing_diff = []WeakNative{}
	project.diff_buffer_ids = []u64{}
	project.agent_position = []AgentLocation{}
	project.events = []Event{}
	project.host_api.drop()
}

fn (project &Project) path_style_from_options() PathStyle {
	return if project.remote_options.len > 0 {
		project.remote_options[0].path_style
	} else {
		PathStyle.unix
	}
}

fn (project &Project) remote_identity_value() string {
	return if project.remote_options.len > 0 {
		project.remote_options[0].identity.clone()
	} else {
		''
	}
}

pub fn (project &Project) remote_id() Number {
	return Number{ present: project.client_state.kind != .local, value: project.client_state.remote_id }
}

pub fn (project &Project) supports_terminal() bool {
	return project.is_local() || project.is_via_remote_server()
}

pub fn (project &Project) replica_id() u16 {
	if project.client_state.kind == .collab { return project.client_state.replica_id }
	return if Service.remote.str() in project.services { u16(1) } else { u16(0) }
}

pub fn (project &Project) is_shared() bool { return project.client_state.kind != .local }

pub fn (project &Project) capability() Capability {
	return if project.client_state.kind == .collab {
		project.client_state.capability
	} else {
		Capability.read_write
	}
}

pub fn (project &Project) is_local() bool {
	return project.client_state.kind != .collab && Service.remote.str() !in project.services
}

// project.rs adapted L3164:C115
// Whether this project is a remote server (not counting collab).
// end project.rs adapted L3164:C115
pub fn (project &Project) is_via_remote_server() bool {
	return project.client_state.kind != .collab && Service.remote.str() in project.services
}

// project.rs adapted L3175:C116
// Whether this project is from collab (not counting remote servers).
// end project.rs adapted L3175:C116
pub fn (project &Project) is_via_collab() bool { return project.client_state.kind == .collab }

// project.rs adapted L3184:C117
// `!self.is_local()`
// end project.rs adapted L3184:C117
pub fn (project &Project) is_remote() bool {
	assert !project.is_local() == (project.is_via_collab() || project.is_via_remote_server())
	return !project.is_local()
}

pub fn (project &Project) remote_client_is_disconnected() bool {
	return Service.remote.str() in project.services && project.remote_disconnected
}

pub fn (project &Project) is_disconnected() bool {
	if project.client_state.kind == .collab { return project.client_state.sharing_has_stopped }
	if project.client_state.kind == .local && project.is_via_remote_server() {
		return project.remote_client_is_disconnected()
	}
	return false
}

pub fn (project &Project) is_read_only() bool {
	return project.is_disconnected() || project.capability() == .read_only
}

pub fn (project &Project) is_via_wsl_with_host_interop() bool {
	return project.is_via_remote_server() && project.remote_options.len > 0 && project.remote_options[0].has_wsl_interop
}

// project.rs adapted L3207:C118
// Whether this project is served by a WSL distribution.
// end project.rs adapted L3207:C118
pub fn (project &Project) is_via_wsl() bool {
	return project.remote_options.len > 0 && project.remote_options[0].kind == .wsl
}

pub fn (project &Project) remote_connection_options() []RemoteConnection {
	return project.remote_options.clone()
}

pub fn (project &Project) remote_connection_identity() Text {
	return if project.remote_options.len > 0 {
		some_text(project.remote_options[0].identity.clone())
	} else {
		Text{}
	}
}

pub fn (project &Project) remote_connection_state() !Text {
	if Service.remote.str() !in project.services { return Text{} }
	reply := project.call(.remote, .connection_state, NativeRequest{})!
	return some_text(reply.text.clone())
}

// project.rs adapted L2438:C099
// Reveals the given path in the system file manager.
// end project.rs adapted L2438:C099
// project.rs adapted L2439:C100
// Source paragraph separator.
// end project.rs adapted L2439:C100
// project.rs adapted L2440:C101
// On Windows with a WSL remote connection, this converts the POSIX path
// end project.rs adapted L2440:C101
// project.rs adapted L2441:C102
// to a Windows UNC path before revealing.
// end project.rs adapted L2441:C102
pub fn (project &Project) reveal_path(path &string) ! {
	mut reveal := path.clone()
	$if windows {
		if project.is_via_wsl() {
			result := project.call(.remote, .wsl_path_to_windows_path, NativeRequest{ text: path.clone() })!
			reveal = result.text.clone()
		}
	}
	project.call(.project, .reveal_path, NativeRequest{ text: reveal })!
}

pub fn (project &Project) collaborators() []Collaborator {
	return project.collaborator_list.clone()
}

pub fn (project &Project) host() ?Collaborator {
	for collaborator in project.collaborator_list {
		if collaborator.is_host { return collaborator }
	}
	return none
}

pub fn (project &Project) search_history(kind SearchInputKind) SearchHistory {
	return match kind {
		.query { project.search_query_history.clone() }
		.include { project.search_include_history.clone() }
		.exclude { project.search_exclude_history.clone() }
	}
}

pub fn (mut project Project) search_history_mut(kind SearchInputKind, callback fn (mut SearchHistory)) {
	match kind {
		.query { callback(mut project.search_query_history) }
		.include { callback(mut project.search_include_history) }
		.exclude { callback(mut project.search_exclude_history) }
	}
}

pub fn (mut project Project) shared(project_id u64) ! {
	if project.client_state.kind != .local { return error('project was already shared') }
	for service in [Service.project, .worktree, .buffer, .lsp, .settings, .dap, .breakpoint, .git] {
		reply := project.call(.client, .subscribe_entity, NativeRequest{ id: project_id, handles: project.dependencies([service]) })!
		project.subscriptions << project.host_api.native(reply.id)
	}
	for service in [Service.buffer, .worktree, .lsp, .breakpoint, .dap, .task, .settings, .git] {
		project.call(service, .shared_project, NativeRequest{ id: project_id, handles: project.dependencies([.client]) })!
	}
	project.client_state = ClientState{ kind: .shared, remote_id: project_id }
	project.emit(Event{ kind: .remote_id_changed, optional_id: some_number(project_id) })
}

pub fn (mut project Project) reshared(collaborators []Collaborator) ! {
	project.call(.buffer, .forget_shared_buffers, NativeRequest{})!
	project.set_collaborators_from_proto(collaborators)!
	project.call(.worktree, .send_project_updates, NativeRequest{})!
	id := project.remote_id()
	if id.present {
		for service in [Service.git, .settings] {
			project.call(service, .shared_project, NativeRequest{ id: id.value, handles: project.dependencies([.client]) })!
		}
	}
	project.emit(Event{ kind: .reshared })
}

pub fn (mut project Project) rejoined(message &RejoinedProject, message_id u32) ! {
	for tree in message.worktrees {
		project.call(.settings, .clear_local_settings, NativeRequest{ id: tree.id }) or { project.log(err.msg()) }
	}
	project.join_project_response_message_id = message_id
	project.set_worktrees_from_proto(message.worktrees.clone())!
	project.set_collaborators_from_proto(message.collaborators.clone())!
	project.call(.lsp, .set_language_server_statuses_from_proto, NativeRequest{ language_servers: message.language_servers.clone(), capabilities: message.capabilities.clone(), handles: project.dependencies([.project]) })!
	project.enqueue_buffer_ordered_message(BufferOrderedMessage{ kind: .resync })!
	project.emit(Event{ kind: .rejoined })
}

pub fn (mut project Project) unshare() ! {
	project.unshare_internal()!
	project.emit(Event{ kind: .remote_id_changed })
}

pub fn (mut project Project) unshare_internal() ! {
	if project.is_via_collab() { return error('attempted to unshare a remote project') }
	if project.client_state.kind != .shared {
		return error('attempted to unshare an unshared project')
	}
	remote_id := project.client_state.remote_id
	project.client_state = ClientState{}
	project.collaborator_list.clear()
	project.subscriptions.clear()
	for service in [Service.worktree, .buffer, .task, .breakpoint, .dap, .settings, .git] {
		if service == .buffer { project.call(.buffer, .forget_shared_buffers, NativeRequest{})! }
		project.call(service, .unshared, NativeRequest{})!
	}
	project.call(.client, .unshare_project, NativeRequest{ id: remote_id }) or {}
}

pub fn (mut project Project) disconnected_from_host() {
	if project.is_disconnected() { return }
	project.disconnected_from_host_internal()
	project.emit(Event{ kind: .disconnected_from_host })
}

pub fn (mut project Project) disconnected_from_host_internal() {
	if project.client_state.kind == .collab {
		project.client_state.sharing_has_stopped = true
		project.subscriptions.clear()
		project.collaborator_list.clear()
		for service in [Service.worktree, .buffer, .lsp] {
			project.call(service, .disconnected_from_host, NativeRequest{}) or { project.log(err.msg()) }
		}
	}
}

pub fn (mut project Project) set_role(role Role) ! {
	next := if role in [.member, .admin] { Capability.read_write } else { Capability.read_only }
	if project.client_state.kind == .collab {
		if project.client_state.capability == next { return }
		project.client_state.capability = next
		for buffer in project.opened_buffers()! {
			project.call(.buffer, .set_capability, NativeRequest{ id: buffer.id, capability: next })!
		}
	}
}

pub fn (mut project Project) close() { project.emit(Event{ kind: .closed }) }

pub fn (project &Project) active_entry() Number { return project.active_entry_id }

pub fn (mut project Project) set_collaborators_from_proto(messages []Collaborator) ! {
	mut collaborators := []Collaborator{}
	for message in messages {
		if !message.valid { return error('invalid collaborator') }
		mut existing := -1
		for i, value in collaborators {
			if value.peer_id == message.peer_id {
				existing = i
				break
			}
		}
		if existing >= 0 { collaborators[existing] = message } else { collaborators << message }
	}
	for old in project.collaborator_list {
		mut found := false
		for next in collaborators {
			if next.peer_id == old.peer_id {
				found = true
				break
			}
		}
		if !found { project.emit(Event{ kind: .collaborator_left, id: old.peer_id }) }
	}
	project.collaborator_list = collaborators
}
