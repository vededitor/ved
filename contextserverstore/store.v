// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import sync.arc

pub fn init(host &Host) { host.extension_init() }

pub fn init_headless(session &Resource, host &Host) { host.register_headless(session) }

pub fn local(worktrees arc.Arc[contextserverstore.Resource], project []arc.Weak[contextserverstore.Resource], headless bool, host Host) !arc.Arc[contextserverstore.StoreCell] {
	return new_internal(!headless, host.global_registry(), worktrees, project, .local, headless, 0, []arc.Arc[contextserverstore.Resource]{}, []Factory{}, host)!
}

pub fn remote(project_id u64, upstream arc.Arc[contextserverstore.Resource], worktrees arc.Arc[contextserverstore.Resource], project []arc.Weak[contextserverstore.Resource], host Host) !arc.Arc[contextserverstore.StoreCell] {
	return new_internal(true, host.global_registry(), worktrees, project, .remote, false, project_id, [upstream], []Factory{}, host)!
}

fn new_internal(maintain bool, registry arc.Arc[contextserverstore.Resource], worktrees arc.Arc[contextserverstore.Resource], project []arc.Weak[contextserverstore.Resource], kind StoreKind, headless bool, project_id u64, upstream []arc.Arc[contextserverstore.Resource], factories []Factory, host Host) !arc.Arc[contextserverstore.StoreCell] {
	$if !ownership ? {
		$compile_error('contextserverstore requires V -ownership')
	}
	settings := resolve_all_context_server_settings(&worktrees, &host)
	ai_disabled := host.ai_disabled()
	owner := arc.new(StoreCell{ id: host.new_id(), host: host, data: StoreData{ kind: kind, headless: headless, project_id: project_id, upstream: upstream, registry: registry, worktrees: worktrees, project: project, factories: factories, maintain_loop: maintain, settings: settings, ai_disabled: ai_disabled } })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	mut kinds := [SubscriptionKind.settings]
	if maintain {
		kinds << .registry
		kinds << .worktrees
	}
	for subscription_kind in kinds {
		guard := owner.get().borrow_mut()
		source_id := match subscription_kind {
			.settings { u64(0) }
			.registry { guard.data.registry.get().id }
			.worktrees { guard.data.worktrees.get().id }
		}
		drop_owned(guard)
		subscription := host.subscribe(SubscriptionSpec{ kind: subscription_kind, target: owner.downgrade(), source_id: source_id })!
		mut guard2 := owner.get().borrow_mut()
		guard2.data.subscriptions << subscription
		drop_owned(guard2)
	}
	if maintain && !host.ai_disabled() { available_context_servers_changed(&owner)! }
	return owner
}

pub fn shared(owner &arc.Arc[contextserverstore.StoreCell], project_id u64, client arc.Arc[contextserverstore.Resource]) {
	mut guard := owner.get().borrow_mut()
	if guard.data.kind == .local {
		guard.data.downstream = [Downstream{ project_id: project_id, client: client }]
	}
	drop_owned(guard)
}

pub fn is_remote_project(owner &arc.Arc[contextserverstore.StoreCell]) bool {
	guard := owner.get().borrow_mut()
	is_remote := guard.data.kind == .remote
	drop_owned(guard)
	return is_remote
}

pub fn configured_server_ids(owner &arc.Arc[contextserverstore.StoreCell]) []string {
	guard := owner.get().borrow_mut()
	mut ids := []string{}
	for i := 0; i < guard.data.settings.len; i++ {
		if guard.data.settings[i].settings.enabled { ids << guard.data.settings[i].id.clone() }
	}
	drop_owned(guard)
	return ids
}

pub fn get_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) ?arc.Arc[contextserverstore.Server] {
	guard := owner.get().borrow_mut()
	index := server_index(guard.data, id)
	if index < 0 {
		drop_owned(guard)
		return none
	}
	server := guard.data.servers[index].server_owner()
	drop_owned(guard)
	return server
}

pub fn get_running_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) ?arc.Arc[contextserverstore.Server] {
	guard := owner.get().borrow_mut()
	index := server_index(guard.data, id)
	if index < 0 || guard.data.servers[index].kind != .running {
		drop_owned(guard)
		return none
	}
	server := guard.data.servers[index].server_owner()
	drop_owned(guard)
	return server
}

pub fn status_for_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) ?Status {
	guard := owner.get().borrow_mut()
	index := server_index(guard.data, id)
	if index < 0 {
		drop_owned(guard)
		return none
	}
	status := status_from_state(&guard.data.servers[index])
	drop_owned(guard)
	return status
}

pub fn configuration_for_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) ?arc.Arc[contextserverstore.Configuration] {
	guard := owner.get().borrow_mut()
	index := server_index(guard.data, id)
	if index < 0 {
		drop_owned(guard)
		return none
	}
	configuration := guard.data.servers[index].configuration_owner()
	drop_owned(guard)
	return configuration
}

pub fn is_extension_provided(owner &arc.Arc[contextserverstore.StoreCell], id &string) bool {
	guard := owner.get().borrow_mut()
	index := settings_index(&guard.data.settings, id)
	if index >= 0 {
		result := guard.data.settings[index].settings.kind == .extension
		drop_owned(guard)
		return result
	}
	registry := guard.data.registry.clone()
	drop_owned(guard)
	defer { drop_owned(registry) }
	if descriptor := owner.get().host.descriptor(registry.get(), id) {
		drop_owned(descriptor)
		return true
	}
	return false
}

pub fn is_server_enabled(owner &arc.Arc[contextserverstore.StoreCell], id &string) bool {
	guard := owner.get().borrow_mut()
	index := settings_index(&guard.data.settings, id)
	if index >= 0 {
		result := guard.data.settings[index].settings.enabled
		drop_owned(guard)
		return result
	}
	registry := guard.data.registry.clone()
	drop_owned(guard)
	defer { drop_owned(registry) }
	if descriptor := owner.get().host.descriptor(registry.get(), id) {
		drop_owned(descriptor)
		return true
	}
	return false
}

fn populate_server_ids(owner &arc.Arc[contextserverstore.StoreCell]) {
	guard := owner.get().borrow_mut()
	registry := guard.data.registry.clone()
	mut ids := []string{}
	for i := 0; i < guard.data.servers.len; i++ { ids << guard.data.servers[i].id.clone() }
	for i := 0; i < guard.data.settings.len; i++ {
		if guard.data.settings[i].id !in ids { ids << guard.data.settings[i].id.clone() }
	}
	drop_owned(guard)
	for id in owner.get().host.registry_ids(registry.get()) { if id !in ids { ids << id } }
	drop_owned(registry)
	sort_server_ids(mut ids)
	mut write := owner.get().borrow_mut()
	write.data.server_ids = ids
	drop_owned(write)
}

pub fn running_servers(owner &arc.Arc[contextserverstore.StoreCell]) []arc.Arc[contextserverstore.Server] {
	guard := owner.get().borrow_mut()
	mut servers := []arc.Arc[contextserverstore.Server]{}
	for i := 0; i < guard.data.servers.len; i++ {
		if guard.data.servers[i].kind == .running {
			servers << guard.data.servers[i].server.clone()
		}
	}
	drop_owned(guard)
	return servers
}

pub fn settings_changed(owner &arc.Arc[contextserverstore.StoreCell]) ! {
	ai_disabled := owner.get().host.ai_disabled()
	guard := owner.get().borrow_mut()
	worktrees := guard.data.worktrees.clone()
	drop_owned(guard)
	settings := resolve_all_context_server_settings(&worktrees, &owner.get().host)
	drop_owned(worktrees)
	mut update := owner.get().borrow_mut()
	ai_was_disabled := update.data.ai_disabled
	update.data.ai_disabled = ai_disabled
	changed := !settings_equal(&update.data.settings, &settings)
	if changed { update.data.settings = settings }
	maintain := update.data.maintain_loop
	mut ids := []string{}
	if ai_disabled {
		for i := 0; i < update.data.servers.len; i++ { ids << update.data.servers[i].id.clone() }
	}
	drop_owned(update)
	// When AI is disabled, stop all running servers.
	if ai_disabled {
		for id in ids { stop_server(owner, &id) or { owner.get().host.log_message(err.msg()) } }
		return
	}
	// Trigger updates if AI was re-enabled or settings changed.
	if maintain && (ai_was_disabled || changed) { available_context_servers_changed(owner)! }
}

pub fn registry_changed(owner &arc.Arc[contextserverstore.StoreCell]) ! {
	if !owner.get().host.ai_disabled() { available_context_servers_changed(owner)! }
}

pub fn worktrees_changed(owner &arc.Arc[contextserverstore.StoreCell], event WorktreeEvent) ! {
	if event !in [.added, .removed] || owner.get().host.ai_disabled() { return }
	guard := owner.get().borrow_mut()
	worktrees := guard.data.worktrees.clone()
	drop_owned(guard)
	settings := resolve_all_context_server_settings(&worktrees, &owner.get().host)
	drop_owned(worktrees)
	mut write := owner.get().borrow_mut()
	write.data.settings = settings
	drop_owned(write)
	available_context_servers_changed(owner)!
}

pub fn resolve_root_path(owner &arc.Arc[contextserverstore.StoreCell]) OptionalPath {
	guard := owner.get().borrow_mut()
	worktrees := guard.data.worktrees.clone()
	mut projects := []arc.Arc[contextserverstore.Resource]{}
	if guard.data.project.len > 0 {
		if project := guard.data.project[0].upgrade() { projects << project }
	}
	drop_owned(guard)
	defer {
		drop_owned(worktrees)
		drop_owned(projects)
	}
	if projects.len > 0 {
		root := owner.get().host.active_project_directory(projects[0].get())
		if root.owners.len > 0 { return root }
	}
	visible := owner.get().host.visible_worktrees(worktrees.get())
	for i := 0; i < visible.len; i++ {
		if visible[i].root.owners.len > 0 { return visible[i].root.clone() }
	}
	return OptionalPath{}
}

pub fn timeout_for_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) u64 {
	guard := owner.get().borrow_mut()
	index := settings_index(&guard.data.settings, id)
	mut worktree_id := ?u64(none)
	if index >= 0 { worktree_id = guard.data.settings[index].worktree_id }
	drop_owned(guard)
	return owner.get().host.global_timeout(worktree_id)
}

fn update_server_state(owner &arc.Arc[contextserverstore.StoreCell], state ServerState) {
	id := state.id.clone()
	status := status_from_state(&state)
	mut guard := owner.get().borrow_mut()
	mut removed := []ServerState{}
	if old := take_state(mut guard.data, &id) { removed << old }
	guard.data.servers << state
	drop_owned(guard)
	drop_owned(removed)
	owner.get().host.emit(owner.get().id, Event{ server_id: id, status: status })
	owner.get().host.notify(owner.get().id)
}

pub fn stop_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) ! {
	mut guard := owner.get().borrow_mut()
	index := server_index(guard.data, id)
	if index >= 0 && guard.data.servers[index].kind == .stopped {
		drop_owned(guard)
		return
	}
	state := take_state(mut guard.data, id) or {
		drop_owned(guard)
		return error('Context server not found')
	}
	drop_owned(guard)
	server := state.server_owner()
	configuration := state.configuration_owner()
	mut message := ''
	owner.get().host.stop(server.get()) or { message = err.msg() }
	drop_owned(state)
	update_server_state(owner, ServerState{ id: id.clone(), kind: .stopped, server: server, configuration: configuration })
	if message != '' { return error(message) }
}

fn remove_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) ! {
	mut guard := owner.get().borrow_mut()
	state := take_state(mut guard.data, id) or {
		drop_owned(guard)
		return error('Context server not found')
	}
	mut directories := []WorkingDirectory{}
	for i := 0; i < guard.data.directories.len; i++ {
		if guard.data.directories[i].id != *id { directories << guard.data.directories[i].clone() }
	}
	guard.data.directories = directories
	drop_owned(guard)
	if state.configuration.get().kind == .http {
		task := schedule(owner, JobData{ kind: .clear_session, id: id.clone(), configurations: [state.configuration.clone()] })!
		owner.get().host.detach(task)
	}
	drop_owned(state)
	owner.get().host.emit(owner.get().id, Event{ server_id: id.clone(), status: Status{ kind: .stopped } })
	owner.get().host.notify(owner.get().id)
}
