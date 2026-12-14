// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import sync.arc

fn (server &Server) as_running() ! {
	match server.kind {
		.starting { return error('copilot is still starting') }
		.disabled { return error('copilot is disabled') }
		.error {
			message := if server.errors.len > 0 { server.errors[0].get().value.clone() } else { '' }
			return error('copilot was not started because of an error: ${message}')
		}
		.running {}
	}
}

fn (server &Server) as_authenticated() ! {
	server.as_running()!
	if server.running[0].sign_in.kind != .authorized {
		return error('must sign in before using copilot')
	}
}

fn replace_server(owner &arc.Arc[copilotclient.ClientCell], next Server) {
	mut guard := owner.get().borrow_mut()
	old := guard.data.server.pop()
	guard.data.server << next
	drop_owned(guard)
	drop_owned(old)
}

pub fn set_global(id u64, fs arc.Arc[copilotclient.Resource], node arc.Arc[copilotclient.Resource], host &Host) !arc.Arc[copilotclient.ClientCell] {
	owner := new([]arc.Arc[copilotclient.Resource]{}, id, fs, node, host)!
	host.set_global(owner.clone())
	return owner
}

pub fn try_global(host &Host) ?arc.Arc[copilotclient.ClientCell] { return host.get_global() }

pub struct OptionalGlobal implements Owned {
pub:
	owners []arc.Arc[copilotclient.ClientCell]
}

pub fn try_get_or_init(app arc.Arc[copilotclient.AppState], host &Host) !OptionalGlobal {
	defer { drop_owned(app) }
	enabled := !host.settings().ai_disabled
	if owner := host.get_global() {
		if enabled { return OptionalGlobal{ owners: [owner] } }
		host.remove_global()
		drop_owned(owner)
		return OptionalGlobal{}
	}
	if enabled {
		return OptionalGlobal{ owners: [set_global(host.next_server_id(), app.get().fs.clone(), app.get().node_runtime.clone(), host)!] }
	}
	return OptionalGlobal{}
}

fn subscription(owner &arc.Arc[copilotclient.ClientCell], kind SubscriptionKind, source_id u64) !Resource {
	return owner.get().host.subscribe(SubscriptionSpec{ kind: kind, target: owner.downgrade(), source_id: source_id })!
}

pub fn new(project []arc.Arc[copilotclient.Resource], id u64, fs arc.Arc[copilotclient.Resource], node arc.Arc[copilotclient.Resource], host &Host) !arc.Arc[copilotclient.ClientCell] {
	owner := arc.new(ClientCell{ id: id, host: *host, state: ClientState{ fs: fs, node_runtime: node, server: [Server{}] } })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	mut subscriptions := []Resource{}
	subscriptions << subscription(&owner, .app_quit, id)!
	if project.len > 0 {
		subscriptions << subscription(&owner, .project_focus, project[0].get().id)!
	}
	if auth := host.get_global() {
		subscriptions << subscription(&owner, .global_auth, auth.get().id)!
		drop_owned(auth)
	}
	{
		mut guard := owner.get().borrow_mut()
		guard.data.subscriptions = subscriptions
		drop_owned(guard)
	}
	start_copilot(&owner, true, false)!
	host.detach_subscription(subscription(&owner, .settings, 0)!)
	host.detach_subscription(subscription(&owner, .self_notify, id)!)
	return owner
}

pub fn (cell &ClientCell) is_authenticated() bool {
	guard := cell.borrow_mut()
	authenticated := guard.data.server[0].kind == .running && guard.data.server[0].running[0].sign_in.kind == .authorized
	drop_owned(guard)
	return authenticated
}

pub fn (cell &ClientCell) status() Status {
	guard := cell.borrow_mut()
	result := status_for_server(&guard.data.server[0])
	drop_owned(guard)
	return result
}

fn status_for_server(server &Server) Status {
	match server.kind {
		.disabled { return Status{ kind: .disabled } }
		.starting { return Status{ kind: .starting, tasks: [server.tasks[0].clone()] } }
		.error {
			mut errors := []arc.Arc[copilotclient.Text]{}
			for i := 0; i < server.errors.len; i++ { errors << server.errors[i].clone() }
			return Status{ kind: .error, errors: errors }
		}
		.running {
			state := &server.running[0].sign_in
			return Status{ kind: state.kind, prompt: state.prompt.clone(), awaiting_signing_in: state.awaiting_signing_in }
		}
	}
}

// The returned Arc is an explicit shared owner. The source's borrowed accessor
// is also exposed by ServerView below when the caller needs a tied borrow.
fn lsp_owner(cell &ClientCell, authenticated bool) !arc.Arc[copilotclient.Resource] {
	guard := cell.borrow_mut()
	if authenticated {
		guard.data.server[0].as_authenticated() or {
			drop_owned(guard)
			return err
		}
	} else {
		guard.data.server[0].as_running() or {
			drop_owned(guard)
			return err
		}
	}
	server := guard.data.server[0].running[0].lsp.clone()
	drop_owned(guard)
	return server
}

pub struct ServerView['a] implements Owned, Drop {
	guard ClientGuard['a]
}

pub fn (cell &'a ClientCell) language_server['a]() ServerView['a] {
	return ServerView{ guard: cell.borrow_mut() }
}

pub fn (view &'b ServerView['a]) value['a, 'b]() ?&'b arc.Arc[copilotclient.Resource] {
	if view.guard.data.server[0].kind == .running {
		return &view.guard.data.server[0].running[0].lsp
	}
	return none
}

@[markused]
fn (mut view ServerView) drop() { view.guard.drop() }

pub fn start_copilot(owner &arc.Arc[copilotclient.ClientCell], check_provider bool, awaiting_sign_in bool) ! {
	settings := owner.get().host.settings()
	if settings.ai_disabled { return }
	{
		guard := owner.get().borrow_mut()
		disabled := guard.data.server[0].kind == .disabled
		drop_owned(guard)
		if !disabled { return }
	}
	if check_provider && !settings.provider_is_copilot { return }
	task := schedule_start(owner, false, awaiting_sign_in, build_env(&settings.copilot, &owner.get().host))!
	replace_server(owner, Server{ kind: .starting, tasks: [task] })
	owner.get().host.notify(owner.get().id)
}

pub fn reinstall(owner &arc.Arc[copilotclient.ClientCell]) !SharedTask {
	settings := owner.get().host.settings()
	task := schedule_start(owner, true, false, build_env(&settings.copilot, &owner.get().host))!
	replace_server(owner, Server{ kind: .starting, tasks: [task.clone()] })
	owner.get().host.notify(owner.get().id)
	return task
}

pub fn shutdown_language_server(owner &arc.Arc[copilotclient.ClientCell]) !ClientTask {
	mut servers := []arc.Arc[copilotclient.Resource]{}
	if server := lsp_owner(owner.get(), false) { servers << server }
	replace_server(owner, Server{})
	if servers.len == 0 { return ClientTask{ shared: ready_task('') } }
	return ClientTask{ shared: schedule(owner, JobData{ kind: .shutdown, resources: servers, await_shutdown: false })! }
}

pub fn on_settings_changed(owner &arc.Arc[copilotclient.ClientCell]) ! {
	host := owner.get().host
	settings := host.settings()
	if settings.ai_disabled {
		guard := owner.get().borrow_mut()
		disabled := guard.data.server[0].kind == .disabled
		drop_owned(guard)
		if !disabled {
			mut servers := []arc.Arc[copilotclient.Resource]{}
			if server := lsp_owner(owner.get(), false) { servers << server }
			replace_server(owner, Server{})
			if servers.len > 0 {
				task := schedule(owner, JobData{ kind: .shutdown, resources: servers, await_shutdown: true })!
				host.detach_task(ClientTask{ shared: task })
			}
			host.notify(owner.get().id)
		}
	} else {
		start_copilot(owner, true, false)!
		if server := lsp_owner(owner.get(), false) {
			notify_did_change_config_to_server(&server, &host) or {
				message := 'copilot setting change: did change configuration: ${err.msg()}'
				host.log(&message)
			}
			drop_owned(server)
		}
	}
	update_action_visibilities(&host)
}

pub fn update_action_visibilities(host &Host) { host.show_reinstall(!host.settings().ai_disabled) }

pub fn on_self_notify(owner &arc.Arc[copilotclient.ClientCell]) {
	update_action_visibilities(&owner.get().host)
}

pub fn on_auth_event(owner &arc.Arc[copilotclient.ClientCell]) ! {
	task := schedule(owner, JobData{ kind: .check_status, timeout_ms: owner.get().host.settings().request_timeout_ms })!
	owner.get().host.detach_task(ClientTask{ shared: task })
}

pub fn on_server_status(owner &arc.Arc[copilotclient.ClientCell], normal bool) ! {
	if normal {
		task := schedule(owner, JobData{ kind: .check_status, timeout_at_run: true })!
		owner.get().host.detach_task(ClientTask{ shared: task })
	}
}

pub fn on_show_document(uri &string, external ?bool, host &Host) bool {
	if external or { false } { host.open_url(uri) }
	return true
}

pub fn on_active_entry_changed(owner &arc.Arc[copilotclient.ClientCell], project_id u64, entry ?u64) {
	server := lsp_owner(owner.get(), true) or { return }
	defer { drop_owned(server) }
	host := owner.get().host
	mut uri := OptionalText{}
	if id := entry {
		if path := host.focus_path(project_id, id) {
			if value := host.file_uri(&path) { uri = OptionalText{ present: true, value: value } }
		}
	}
	host.notify_lsp(server.get(), Notification{ kind: .did_focus, uri: uri }) or {}
}
