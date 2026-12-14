// SPDX-License-Identifier: GPL-3.0-or-later
module headlessproject

import sync
import sync.arc

// Used mostly to keep alive the toolchain store for RPC handlers.
// Local variant is used within LSP store, but that's a separate entity.
pub fn init(host &Host) ! {
	host.api.initialize(.settings, []Entity{}, []WeakEntity{})!
	host.api.initialize(.log_store, []Entity{}, []WeakEntity{})!
}

fn (project &HeadlessProject) create_service(kind ServiceKind, strong []ServiceKind, weak []ServiceKind, shared bool) ! {
	mut dependencies := []Entity{}
	for dependency in strong { dependencies << project.service(dependency) }
	mut weak_dependencies := []WeakEntity{}
	for dependency in weak {
		mut value := project.service(dependency)
		weak_dependencies << value.downgrade()
		value.drop()
	}
	mut resource := project.state.get().host.get().api.create(kind, dependencies, weak_dependencies, &CreateOptions{
		shared:        shared
		project_id:    remote_server_project_id
		headless:      true
		path:          if kind == .extensions {
			project.state.get().host.get().extensions_path
		} else {
			''
		}
		startup_nanos: project.state.get().startup_nanos
	})!
	defer { resource.drop() }
	if shared {
		mut session := project.service(.session)
		defer { session.drop() }
		project.state.get().host.get().api.share(&resource, &session, remote_server_project_id)!
	}
	project.add_service(resource.clone())
}

// local_machine -> ssh handlers
// todo(debugger): Re init breakpoint store when we set it up for collab
pub fn new_project(host arc.Arc[Host], app HeadlessAppState, initialize_trust bool) !HeadlessProject {
	project := HeadlessProject{ state: arc.new(ProjectState{ mutex: sync.new_mutex(), host: host, startup_nanos: app.startup_nanos, entry_counter: arc.new(EntryCounter{}) }) }
	project.add_service(app.fs.clone())
	project.add_service(app.session.clone())
	project.add_service(app.http_client.clone())
	project.add_service(app.node_runtime.clone())
	project.add_service(app.languages.clone())
	project.add_service(app.extension_host_proxy.clone())
	api := &project.state.get().host.get().api
	api.initialize(.debug_adapter_extension, [project.service(.extension_proxy)], []WeakEntity{})!
	api.initialize(.languages, [project.service(.languages), project.service(.filesystem),
		project.service(.node_runtime)], []WeakEntity{})!
	project.create_service(.worktree_store, [ServiceKind.filesystem], []ServiceKind{}, true)!
	if initialize_trust {
		store := project.service(.worktree_store)
		session := project.service(.session)
		api.track_worktree_trust(&store, &session, remote_server_project_id)
	}
	project.create_service(.environment, []ServiceKind{}, [ServiceKind.worktree_store], false)!
	project.create_service(.manifest_tree, [ServiceKind.worktree_store], []ServiceKind{}, false)!
	project.create_service(.toolchain_store, [ServiceKind.languages, .worktree_store, .environment,
		.manifest_tree], []ServiceKind{}, false)!
	project.create_service(.buffer_store, [ServiceKind.worktree_store], []ServiceKind{}, true)!
	project.create_service(.breakpoint_store, [ServiceKind.worktree_store, .buffer_store], []ServiceKind{}, true)!
	project.create_service(.dap_store, [ServiceKind.http, .node_runtime, .filesystem, .environment,
		.toolchain_store, .worktree_store, .breakpoint_store], []ServiceKind{}, true)!
	project.create_service(.git_store, [ServiceKind.worktree_store, .buffer_store, .environment,
		.filesystem], []ServiceKind{}, true)!
	project.create_service(.prettier_store, [ServiceKind.node_runtime, .filesystem, .languages,
		.worktree_store], []ServiceKind{}, false)!
	project.create_service(.task_store, [ServiceKind.worktree_store, .toolchain_store, .environment,
		.git_store], [ServiceKind.buffer_store], true)!
	project.create_service(.settings_observer, [ServiceKind.filesystem, .worktree_store, .task_store], []ServiceKind{}, true)!
	project.create_service(.lsp_store, [ServiceKind.buffer_store, .worktree_store, .prettier_store,
		.toolchain_store, .environment, .manifest_tree, .languages, .http, .filesystem], []ServiceKind{}, true)!
	api.initialize(.agent_registry, [project.service(.filesystem), project.service(.http)], []WeakEntity{})!
	project.create_service(.agent_server_store, [ServiceKind.node_runtime, .filesystem, .environment,
		.http], []ServiceKind{}, true)!
	project.create_service(.context_server_store, [ServiceKind.worktree_store], []ServiceKind{}, true)!
	lsp := project.service(.lsp_store)
	api.subscribe_lsp(&lsp, project.downgrade())
	api.initialize(.language_extension, [project.service(.extension_proxy),
		project.service(.languages)], [lsp.downgrade()])!
	buffer_store := project.service(.buffer_store)
	api.subscribe_buffer_store(&buffer_store, project.downgrade())
	project.create_service(.extensions, [ServiceKind.filesystem, .http, .extension_proxy,
		.node_runtime], []ServiceKind{}, false)!
	project.create_service(.global_skills, [ServiceKind.filesystem, .session], []ServiceKind{}, false)!
	project.create_service(.profiling_collector, []ServiceKind{}, []ServiceKind{}, false)!
	session := project.service(.session)
	for kind in [ServiceKind.worktree_store, .buffer_store, .project, .lsp_store, .task_store,
		.toolchain_store, .dap_store, .breakpoint_store, .settings_observer, .git_store,
		.agent_server_store, .context_server_store] {
		if kind == .project {
			api.subscribe_project(&session, project.downgrade(), remote_server_project_id)
		} else {
			resource := project.service(kind)
			api.subscribe_entity(&session, &resource, remote_server_project_id)
		}
	}
	extensions := project.service(.extensions)
	for kind in [HandlerKind.list_remote_directory, .get_path_metadata, .shutdown_remote_server,
		.ping, .get_processes, .get_remote_profiling_data, .add_worktree, .remove_worktree,
		.open_buffer_by_path, .open_new_buffer, .find_search_candidates, .open_server_settings,
		.get_directory_environment, .get_terminal_shell, .toggle_lsp_logs, .open_image_by_path,
		.trust_worktrees, .restrict_worktrees, .download_file_by_path, .find_search_candidates_cancel,
		.update_buffer, .close_buffer, .sync_extensions, .install_extension, .spawn_kernel,
		.kill_kernel] {
		style := match kind {
			.list_remote_directory, .get_path_metadata, .shutdown_remote_server, .ping,
			.get_processes, .get_remote_profiling_data, .remove_worktree, .spawn_kernel,
			.kill_kernel {
				HandlerStyle.weak_project
			}
			.toggle_lsp_logs, .find_search_candidates_cancel, .close_buffer {
				HandlerStyle.entity_message
			}
			.sync_extensions, .install_extension { HandlerStyle.weak_extensions }
			else { HandlerStyle.entity_request }
		}
		if style == .weak_extensions {
			api.register_handler(&session, Registration{ kind: kind, style: style, target: .extensions, entities: [extensions.downgrade()] })
		} else if kind == .update_buffer || kind == .close_buffer {
			api.register_handler(&session, Registration{ kind: kind, style: style, target: .buffer_store, entities: [buffer_store.downgrade()] })
		} else {
			api.register_handler(&session, Registration{ kind: kind, style: style, target: .project, projects: [project.downgrade()] })
		}
	}
	for kind in [InitKind.buffer_store, .worktree_store, .settings_observer, .lsp_store, .task_store,
		.toolchain_store, .dap_store, .breakpoint_store, .git_store, .agent_server_store,
		.context_server_store] {
		api.initialize(kind, [session.clone()], []WeakEntity{})!
	}
	queue := arc.new(api.batch_queue(1))
	search_sender := api.spawn(Job{
		kind:     .search_sender
		hosts:    [project.state.get().host.clone()]
		entities: [
			buffer_store.clone(),
			session.clone(),
		]
		queues:   [queue.clone()]
	})
	mut state := unsafe { project.state.get() }
	state.search_queue = [queue]
	state.search_sender = [search_sender]
	return project
}

pub fn (project &HeadlessProject) on_buffer_added(buffer &Entity) {
	project.state.get().host.get().api.subscribe_buffer(buffer, project.downgrade())
}

pub fn (project &HeadlessProject) on_buffer_event(buffer &Entity, operation string, is_local bool) {
	if !is_local { return }
	api := &project.state.get().host.get().api
	info := api.buffer_info(buffer)
	message := Message{ kind: .update_buffer, project_id: remote_server_project_id, id: info.id, operations: [api.serialize_operation(operation)] }
	api.detach(Job{ kind: .request, hosts: [project.state.get().host.clone()], entities: [project.service(.session)], message: message })
}

pub fn prompt_to_proto(level PromptLevel) ProtoPromptLevel {
	return match level {
		.info { .info }
		.warning { .warning }
		.critical { .critical }
	}
}

pub fn (project &HeadlessProject) on_lsp_store_event(event &LspEvent) {
	api := &project.state.get().host.get().api
	mut session := project.service(.session)
	defer { session.drop() }
	mut lsp := project.service(.lsp_store)
	defer { lsp.drop() }
	match event.kind {
		.added, .supplementary_added {
			if api.log_store_available() {
				api.add_language_server(lsp.downgrade(), event.id, event.name, if event.kind == .added {
					event.worktree_id
				} else {
					none
				})
			}
		}
		.removed, .supplementary_removed {
			if api.log_store_available() { api.remove_language_server(lsp.downgrade(), event.id) }
			message := Message{ kind: .update_language_server, project_id: remote_server_project_id, id: event.id, variant: 'removed' }
			api.send(&session, &message) or { api.log('error', '${err}') }
		}
		.metadata_updated {}
		.update {
			message := Message{ kind: .update_language_server, project_id: remote_server_project_id, id: event.id, name: event.name, variant: event.variant }
			api.send(&session, &message) or { api.log('error', '${err}') }
		}
		.notification {
			message := Message{ kind: .toast, project_id: remote_server_project_id, notification_id: 'lsp', text: event.message }
			api.send(&session, &message) or { api.log('error', '${err}') }
		}
		.show_document {
			message := Message{
				kind:            .show_document
				project_id:      remote_server_project_id
				uri:             event.uri
				external:        event.external
				take_focus:      event.take_focus
				selection_start: if selected := event.selection {
					?Point(selected.start)
				} else {
					none
				}
				selection_end:   if selected := event.selection {
					?Point(selected.end)
				} else {
					none
				}
			}
			api.detach(Job{ kind: .show_document, hosts: [project.state.get().host.clone()], entities: [session.clone()], message: message, responders: [event.responders[0].clone()] })
		}
		.prompt {
			mut actions := []string{}
			for action in event.actions { actions << action.title }
			message := Message{ kind: .prompt, project_id: remote_server_project_id, actions: actions, level: prompt_to_proto(event.level), lsp_name: event.lsp_name, text: event.message }
			api.detach(Job{ kind: .prompt, hosts: [project.state.get().host.clone()], entities: [session.clone()], message: message, responders: [event.responders[0].clone()] })
		}
		.other {}
	}
}
