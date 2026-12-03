// SPDX-License-Identifier: GPL-3.0-or-later
module agentserverstore

import sync.arc

pub fn new_local_store(host Host, id u64, services []Native) !AgentServerStore {
	mut subscriptions := []Native{}
	settings := host.call(&Call{ op: .subscribe_settings, store_id: id })!
	subscriptions << adopt_native(&host, .subscription, settings.id)
	registry := host.read_registry()!
	if registry.registry_available {
		reply := host.call(&Call{ op: .subscribe_registry, store_id: id })!
		subscriptions << adopt_native(&host, .subscription, reply.id)
	}
	mut store := AgentServerStore{ host: host, lifetime: arc.new(StoreLifetime{ id: id }), id: id, kind: .local, services: services, subscriptions: subscriptions }
	store.agent_servers_settings_changed()!
	return store
}

pub fn new_remote_store(host Host, id u64, project_id u64, upstream Native, worktrees Native) AgentServerStore {
	return AgentServerStore{
		host:       host
		lifetime:   arc.new(StoreLifetime{ id: id })
		id:         id
		project_id: project_id
		kind:       .remote
		services:   [
			upstream,
			worktrees,
		]
	}
}

pub fn new_collab_store(host Host, id u64) AgentServerStore {
	return AgentServerStore{ host: host, lifetime: arc.new(StoreLifetime{ id: id }), id: id, kind: .collab }
}

pub fn init_remote(host &Host, session &Native) ! {
	host.call(&Call{
		op:       .register_remote_handlers
		resource: session.id()
		strings:  [
			'ExternalAgentsUpdated',
			'ExternalAgentLoadingStatusUpdated',
			'NewExternalAgentVersionAvailable',
		]
	})!
}

pub fn init_headless(host &Host, session &Native) ! {
	host.call(&Call{ op: .register_headless_handler, resource: session.id(), text: 'GetAgentServerCommand' })!
}

pub fn (store &AgentServerStore) node_runtime() ?Native {
	if store.kind != .local { return none }
	return service_clone(&store.services, .node_runtime) or { return none }
}

pub fn (store &AgentServerStore) agent_icon(name &AgentId) OptionalString {
	if entry := store.external_agents[name.value] { return entry.icon.clone() }
	return OptionalString{}
}

pub fn (store &AgentServerStore) agent_source(name &AgentId) ?ExternalAgentSource {
	if entry := store.external_agents[name.value] { return entry.source }
	return none
}

pub fn (store &AgentServerStore) agent_display_name(name &AgentId) OptionalString {
	if entry := store.external_agents[name.value] { return entry.display_name.clone() }
	return OptionalString{}
}

// The callback is the scope of the exclusive borrow. V cannot safely expose
// a pointer into a mutable map, so the entry is restored on both success/error.
pub fn (mut store AgentServerStore) get_external_agent(name &AgentId, update fn (mut ExternalAgentServer) !) !bool {
	if name.value !in store.external_agents { return false }
	mut entry := store.external_agents[name.value].clone()
	store.external_agents.delete(name.value.clone())
	update(mut entry.server) or {
		// Copy the error text while the entry is still in the callback's scope.
		// Opaque callback errors cannot carry a borrowed entry through this API.
		message := err.msg().clone()
		store.external_agents[name.value] = entry
		return error(message)
	}
	store.external_agents[name.value] = entry
	return true
}

pub fn (store &AgentServerStore) has_external_agents() bool { return store.external_agents.len > 0 }

pub fn (store &AgentServerStore) external_agents() []string { return store.external_agents.keys() }

pub fn (store &AgentServerStore) no_browser() !bool {
	if store.kind != .local || store.downstream_clients.len == 0 { return false }
	return !store.host.call(&Call{ op: .client_has_wsl_interop, resource: store.downstream_clients[0].id() })!.flag
}

// BEGIN agent_server_store comment L615
// Send the current list of external agents downstream, but only after a delay,
// END agent_server_store comment
// BEGIN agent_server_store comment L616
// to avoid having the message arrive before the downstream project's agent server store
// END agent_server_store comment
// BEGIN agent_server_store comment L617
// sets up its handlers.
// END agent_server_store comment
pub fn (mut store AgentServerStore) shared(project_id u64, client Native) ! {
	if store.kind != .local {
		return error('external agents over collab not implemented, should not be shared')
	}
	store.project_id = project_id
	store.downstream_clients.clear()
	store.downstream_clients << client.clone()
	core := store.host.core.get()
	// The host delivers after one second, then calls send_shared_agents against
	// the live store after checking this store value's retained weak lifetime.
	core.api.delay_shared_notification(core.id, SharedNotification{ lifetime: store.lifetime.downgrade(), store_id: store.id, project_id: project_id, client: client })!
}

pub fn (store &AgentServerStore) send_shared_agents(notification SharedNotification) ! {
	if !notification.is_alive() || notification.store_id != store.id {
		return error('shared notification belongs to another store')
	}
	store.host.call(&Call{ op: .send_agents_updated, resource: notification.client.id(), project_id: notification.project_id, strings: store.external_agents() }) or {
		store.host.log(.log_error, err.msg())
	}
}

pub fn migrate_agent_server_settings(mut settings AllAgentServersSettings, id &string) {
	registry_id := extension_registry_id(id)
	if !registry_id.present { return }
	mut old := []CustomAgentServerSettings{}
	if entry := settings.values[*id] { old << entry.clone() }
	// Remove the extension entry first, even when its registry replacement exists.
	settings.values.delete(*id)
	if registry_id.value in settings.values { return }
	// Retain old options, or explicitly install the default registry entry.
	settings.values[registry_id.value] = if old.len > 0 {
		old[0].clone()
	} else {
		CustomAgentServerSettings{ source: .registry }
	}
}

// BEGIN agent_server_store comment L279
// Take the old settings
// END agent_server_store comment
// BEGIN agent_server_store comment L281
// If they had both installed, just remove the extension settings, leave their registry settings alone
// END agent_server_store comment
// BEGIN agent_server_store comment L285
// Insert the old settings, or write new ones so it is "installed" via the registry
// END agent_server_store comment
pub fn (mut store AgentServerStore) migrate_agent_server_from_extensions(id &string) ! {
	if !extension_registry_id(id).present { return }
	// The atomic settings-update adapter invokes this selected-file transform
	// against the file's current value, avoiding a read/write lost-update race.
	core := store.host.core.get()
	core.api.update_settings_file(core.id, id.clone(), migrate_agent_server_settings)!
}

pub fn (mut store AgentServerStore) agent_servers_settings_changed() ! {
	if store.kind != .local {
		return error('should not be subscribed to agent server settings changes in non-local project')
	}
	settings := store.host.read_settings()!
	if store.old_settings.len > 0 && store.old_settings[0] == settings { return }
	store.reregister_agents()!
}

struct VersionReconnect implements Owned {
	name    string
	version string
mut:
	version_senders []Native
	loading_senders []Native
}

// BEGIN agent_server_store comment L370
// If we don't have agents from the registry loaded yet, trigger a
// END agent_server_store comment
// BEGIN agent_server_store comment L371
// refresh, which will cause this function to be called again
// END agent_server_store comment
// BEGIN agent_server_store comment L392
// Drain the existing versioned agents, extracting reconnect state
// END agent_server_store comment
// BEGIN agent_server_store comment L393
// from any active connection so we can preserve it or trigger a
// END agent_server_store comment
// BEGIN agent_server_store comment L394
// reconnect when the version changes.
// END agent_server_store comment
// BEGIN agent_server_store comment L502
// For each rebuilt versioned agent, compare the version. If it
// END agent_server_store comment
// BEGIN agent_server_store comment L503
// changed, notify the active connection to reconnect. Otherwise,
// END agent_server_store comment
// BEGIN agent_server_store comment L504
// transfer the channel to the new entry so future updates can use it.
// END agent_server_store comment
pub fn (mut store AgentServerStore) reregister_agents() ! {
	if store.kind != .local {
		return error('Non-local projects should never attempt to reregister. This is a bug!')
	}
	settings := store.host.read_settings()!
	available_registry := store.host.read_registry()!
	// Refresh may notify again later; rebuild using the currently available
	// registry snapshot without pretending that the fetch already completed.
	if settings.has_registry_agents() && available_registry.registry_available {
		store.host.call(&Call{ op: .refresh_registry })!
	}
	registry := store.host.read_registry()!
	mut reconnect := []VersionReconnect{}
	for name in store.external_agents.keys() {
		mut old := store.external_agents[name].clone()
		version := old.server.version()
		if !version.present { continue }
		versions := old.server.take_new_version_available_tx()
		loading := old.server.take_loading_status_tx()
		if versions.len > 0 || loading.len > 0 {
			reconnect << VersionReconnect{ name: name.clone(), version: version.value.clone(), version_senders: versions, loading_senders: loading }
		}
	}
	store.external_agents.clear()
	for name, entry in settings.values {
		if entry.source == .custom {
			environment := service_clone(&store.services, .environment)!
			store.external_agents[name] = new_external_agent_entry(ExternalAgentServer{ kind: .custom, name: name.clone(), custom_command: entry.custom_command.clone(), services: [environment] }, .custom, OptionalString{}, OptionalString{})
			continue
		}
		mut found := []RegistryAgent{}
		for agent in registry.registry_agents {
			if agent.id == name {
				found << agent.clone()
				break
			}
		}
		if found.len == 0 {
			if registry.registry_available {
				store.host.log(.log_debug, "Registry agent '${name}' not found in ACP registry")
			}
			continue
		}
		agent := found[0].clone()
		if agent.kind == .archive && !agent.supports_current_platform {
			store.host.log(.log_warning, "Registry agent '${name}' has no compatible binary for this platform")
			continue
		}
		base := store.host.call(&Call{ op: .external_agents_directory })!.text.clone()
		mut services := []Native{}
		for kind in [ResourceKind.filesystem, .node_runtime, .environment] {
			services << service_clone(&store.services, kind)!
		}
		if agent.kind == .archive { services << service_clone(&store.services, .http)! }
		server := ExternalAgentServer{
			kind:             agent.kind
			name:             name.clone()
			version_value:    agent.version.clone()
			installation_dir: path_join(&store.host, [
				base.clone(),
				'registry',
				sanitize_path_component(&name),
			])
			targets:          agent.targets.clone()
			settings_env:     entry.env.clone()
			distribution_env: agent.env.clone()
			package:          agent.package.clone()
			args:             agent.args.clone()
			services:         services
		}
		store.external_agents[name] = new_external_agent_entry(server, .registry, agent.icon.clone(), some_string(agent.name.clone()))
	}
	// A changed version consumes its one-shot reconnect sender. An unchanged
	// version takes both channels forward into the rebuilt concrete agent.
	for mut previous in reconnect {
		if previous.name !in store.external_agents { continue }
		mut entry := store.external_agents[previous.name].clone()
		version := entry.server.version()
		if !version.present { continue }
		if version.value != previous.version {
			if previous.version_senders.len > 0 {
				send_watch(&store.host, &previous.version_senders[0], &version)
			}
		} else {
			if previous.version_senders.len > 0 {
				entry.server.set_new_version_available_tx(previous.version_senders.pop())
			}
			if previous.loading_senders.len > 0 {
				entry.server.set_loading_status_tx(previous.loading_senders.pop())
			}
		}
		store.external_agents[previous.name] = entry
	}
	store.old_settings.clear()
	store.old_settings << settings
	if store.downstream_clients.len > 0 {
		store.host.call(&Call{ op: .send_agents_updated, resource: store.downstream_clients[0].id(), project_id: store.project_id, strings: store.external_agents() }) or { store.host.log(.log_error, err.msg()) }
	}
	store.host.call(&Call{ op: .emit_agents_updated, store_id: store.id })!
}

pub fn (mut store AgentServerStore) handle_external_agents_updated(names []string) ! {
	if store.kind != .remote { return error('unexpected ExternalAgentsUpdated message') }
	registry := store.host.read_registry()!
	mut next := map[string]ExternalAgentEntry{}
	for name in names {
		mut icon := OptionalString{}
		mut display := OptionalString{}
		mut source := ExternalAgentSource.custom
		mut versions := []Native{}
		mut loading := []Native{}
		if previous := store.external_agents[name] {
			mut entry := previous.clone()
			versions = entry.server.take_new_version_available_tx()
			loading = entry.server.take_loading_status_tx()
			icon = entry.icon.clone()
			display = entry.display_name.clone()
			source = entry.source
			// Each source map entry is removed on use, including duplicate names.
			store.external_agents.delete(name.clone())
		} else if registry.registry_available {
			for agent in registry.registry_agents {
				if agent.id == name {
					icon = agent.icon.clone()
					display = some_string(agent.name.clone())
					source = .registry
					break
				}
			}
		}
		server := ExternalAgentServer{ kind: .remote, name: name.clone(), project_id: store.project_id, services: clone_native_values(&store.services), new_version_senders: versions, loading_status_senders: loading }
		next[name] = new_external_agent_entry(server, source, icon, display)
	}
	store.external_agents = next
	store.host.call(&Call{ op: .emit_agents_updated, store_id: store.id })!
}

pub fn (mut store AgentServerStore) handle_loading_status_updated(name &string, status OptionalString) {
	if *name !in store.external_agents { return }
	mut entry := store.external_agents[*name].clone()
	mut senders := entry.server.take_loading_status_tx()
	if senders.len > 0 {
		sender := senders.pop()
		send_watch(&store.host, &sender, &status)
		entry.server.set_loading_status_tx(sender)
	}
	store.external_agents[*name] = entry
}

pub fn (mut store AgentServerStore) handle_new_version_available(name &string, version string) {
	if *name !in store.external_agents { return }
	mut entry := store.external_agents[*name].clone()
	mut senders := entry.server.take_new_version_available_tx()
	if senders.len > 0 {
		status := some_string(version)
		sender := senders.pop()
		send_watch(&store.host, &sender, &status)
		entry.server.set_new_version_available_tx(sender)
	}
	store.external_agents[*name] = entry
}

pub struct PendingServerCommand implements Owned {
pub:
	task     CommandTask
	root_dir OptionalString
}

pub fn (mut store AgentServerStore) begin_get_agent_server_command(name &string, root_dir OptionalString) !PendingServerCommand {
	if store.kind != .local {
		return error('unexpected GetAgentServerCommand request in a non-local project')
	}
	no_browser := store.no_browser()!
	if *name !in store.external_agents { return error('agent `${*name}` not found') }
	mut entry := store.external_agents[*name].clone()
	if store.downstream_clients.len > 0 {
		client := &store.downstream_clients[0]
		// Native watch receivers own their detached forwarding tasks. Version
		// forwarding receives once; loading-status forwarding loops until closure.
		version := create_forwarding_channel(&store.host, client, store.project_id, name, true)!
		entry.server.set_new_version_available_tx(version)
		loading := create_forwarding_channel(&store.host, client, store.project_id, name, false)!
		entry.server.set_loading_status_tx(loading)
	}
	mut environment := map[string]string{}
	if no_browser { environment['NO_BROWSER'] = '1' }
	task := entry.server.get_command(&store.host, []string{}, environment)!
	store.external_agents[*name] = entry
	return PendingServerCommand{ task: task, root_dir: root_dir }
}

// BEGIN agent_server_store comment L241
// A remote client launches agents itself, so this store never learns when they exit
// END agent_server_store comment
// BEGIN agent_server_store comment L242
// and keeps the lease of every version it resolved for one.
// END agent_server_store comment
pub fn (mut store AgentServerStore) finish_get_agent_server_command(resolved ResolvedAgentServerCommand, root OptionalString) !ProtoCommand {
	borrowed_leases := &resolved.installation_leases
	for lease in borrowed_leases {
		store.remote_client_installation_leases[lease.path] = lease.clone()
	}
	root_dir := if root.present {
		root.value.clone()
	} else {
		store.host.call(&Call{ op: .current_home })!.text.clone()
	}
	return ProtoCommand{
		path:     resolved.command.path.clone()
		args:     resolved.command.args.clone()
		env:      if resolved.command.has_env {
			resolved.command.env.clone()
		} else {
			map[string]string{}
		}
		root_dir: root_dir
	}
}

// A host must drop the mutable store borrow before awaiting the returned task,
// then reborrow it for finish_get_agent_server_command, matching Entity.update.
pub fn complete_get_agent_server_command(pending PendingServerCommand) !(ResolvedAgentServerCommand, OptionalString) {
	root := pending.root_dir.clone()
	result := await_command(pending.task)!
	return result, root
}

pub fn (notification &SharedNotification) is_alive() bool {
	if upgraded := notification.lifetime.upgrade() {
		mut lifetime := upgraded
		defer { lifetime.drop() }
		return lifetime.get().id == notification.store_id
	}
	return false
}
