// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import modules.agent.contextserveroauth as oauth
import sync.arc

pub struct CreatedServer implements Owned {
pub:
	server        arc.Arc[contextserverstore.Server]
	configuration arc.Arc[contextserverstore.Configuration]
}

fn require_store(target &arc.Weak[contextserverstore.StoreCell]) ! {
	owner := target.upgrade() or { return error('Context server store dropped') }
	drop_owned(owner)
}

struct CreationContext implements Owned {
	is_remote  bool
	project_id u64
	root       OptionalPath
	upstream   []arc.Arc[contextserverstore.Resource]
}

pub fn create_context_server(target arc.Weak[contextserverstore.StoreCell], id string, configuration arc.Arc[contextserverstore.Configuration], host &Host) !CreatedServer {
	defer { drop_owned(target) }
	context := creation_context(&target, configuration.get())!
	defer { drop_owned(context) }
	resolved := resolve_remote_configuration(&target, &id, configuration, &context, host)!
	server := construct_server(&target, &id, &resolved, &context, host)!
	return CreatedServer{ server: server, configuration: resolved }
}

fn creation_context(target &arc.Weak[contextserverstore.StoreCell], configuration &Configuration) !CreationContext {
	owner := target.upgrade() or { return error('Context server store dropped') }
	defer { drop_owned(owner) }
	guard := owner.get().borrow_mut()
	is_remote := guard.data.kind == .remote
	project_id := guard.data.project_id
	mut upstream := []arc.Arc[contextserverstore.Resource]{}
	if is_remote && configuration.remote() && configuration.kind != .http {
		upstream << guard.data.upstream[0].clone()
	}
	drop_owned(guard)
	return CreationContext{ is_remote: is_remote, project_id: project_id, root: resolve_root_path(&owner), upstream: upstream }
}

fn resolve_remote_configuration(target &arc.Weak[contextserverstore.StoreCell], id &string, configuration arc.Arc[contextserverstore.Configuration], context &CreationContext, host &Host) !arc.Arc[contextserverstore.Configuration] {
	if context.upstream.len == 0 { return configuration }
	response := host.remote_command(context.upstream[0].get(), RemoteCommandRequest{ project_id: context.project_id, server_id: id.clone(), root_dir: context.root.text() })!
	require_store(target)!
	command := Command{ path: response.path.clone(), args: response.args.clone(), env: Environment{ present: true, values: response.env.values.clone() } }
	launcher := host.build_stdio_command(context.upstream[0].get(), RemoteCommand{ program: response.path.clone(), args: response.args.clone(), env: response.env.values.clone(), working_dir: context.root.text() })!
	result := arc.new(Configuration{ kind: .custom, command_value: command, remote_flag: configuration.get().remote(), launcher: [RemoteStdioLauncher{ command: Command{ path: launcher.command.path.clone(), args: launcher.command.args.clone(), env: Environment{ present: true, values: launcher.command.env.values.clone() } }, stdin_prefix: launcher.stdin_prefix.clone() }] })
	drop_owned(configuration)
	return result
}

fn construct_server(target &arc.Weak[contextserverstore.StoreCell], id &string, configuration &arc.Arc[contextserverstore.Configuration], context &CreationContext, host &Host) !arc.Arc[contextserverstore.Server] {
	{
		live := target.upgrade() or { return error('Context server store dropped') }
		defer { drop_owned(live) }
		factory_guard := live.get().borrow_mut()
		if factory_guard.data.factories.len > 0 {
			server := factory_guard.data.factories[0].call(&factory_guard.data.factories[0].native, id, configuration.clone()) or {
				drop_owned(factory_guard)
				return err
			}
			drop_owned(factory_guard)
			return server
		}
		drop_owned(factory_guard)
	}
	mut providers := []arc.Arc[contextserverstore.Resource]{}
	defer { drop_owned(providers) }
	if configuration.get().kind == .http && !configuration.get().has_static_auth_header() {
		credentials := host.credentials()
		http := host.http_client()
		defer {
			drop_owned(credentials)
			drop_owned(http)
		}
		if session_option := load_session(&credentials, &configuration.get().url, host) {
			if session_option.present {
				host.log_message('${*id} loaded cached OAuth session from keychain')
				providers << create_oauth_token_provider(target.clone(), id, &configuration.get().url, session_option.value.clone(), http.clone(), credentials.clone(), host)!
			}
		} else {
			host.log_message('${*id} failed to load cached OAuth session: ${err.msg()}')
		}
	}
	live := target.upgrade() or { return error('Context server store dropped') }
	global_timeout := timeout_for_server(&live, id)
	drop_owned(live)
	if configuration.get().kind == .http {
		mut transferred := []arc.Arc[contextserverstore.Resource]{}
		for i := 0; i < providers.len; i++ { transferred << providers[i].clone() }
		return host.create_http(id, HttpSpec{ http: host.http_client(), url: configuration.get().url.serialized.clone(), headers: configuration.get().headers.clone(), timeout: bounded_timeout(configuration.get().timeout, global_timeout), providers: transferred })!
	}
	mut command := configuration.get().command_value.clone()
	mut prefix := ?[]u8(none)
	if configuration.get().kind == .custom && configuration.get().launcher.len > 0 {
		command = configuration.get().launcher[0].command.clone()
		prefix = configuration.get().launcher[0].stdin_prefix.clone()
	}
	command.timeout = bounded_timeout(command.timeout, global_timeout)
	// Don't pass remote paths as working directory for locally-spawned processes.
	directory := if context.is_remote { OptionalPath{} } else { context.root.clone() }
	return host.create_stdio(id, StdioSpec{ command: command, working_directory: directory, stdin_prefix: prefix })!
}

pub fn bounded_timeout(value ?u64, fallback u64) u64 {
	timeout := value or { fallback }
	return if timeout > max_timeout_secs { max_timeout_secs } else { timeout }
}

pub fn handle_get_context_server_command(owner &arc.Arc[contextserverstore.StoreCell], request &RemoteCommandRequest) !Command {
	guard := owner.get().borrow_mut()
	if guard.data.kind != .local || !guard.data.headless {
		drop_owned(guard)
		return error('unexpected GetContextServerCommand request in a non-local project')
	}
	registry := guard.data.registry.clone()
	worktrees := guard.data.worktrees.clone()
	mut settings := []Settings{}
	index := settings_index(&guard.data.settings, &request.server_id)
	if index >= 0 { settings << guard.data.settings[index].settings.clone() }
	drop_owned(guard)
	defer {
		drop_owned(registry)
		drop_owned(worktrees)
	}
	if settings.len == 0 {
		if descriptor := owner.get().host.descriptor(registry.get(), &request.server_id) {
			drop_owned(descriptor)
			settings << Settings{ kind: .extension }
		} else {
			return error('context server `${request.server_id}` not found')
		}
	}
	configuration := from_settings(settings.pop(), request.server_id.clone(), registry.clone(), worktrees.clone(), &owner.get().host) or { return error('failed to build configuration for `${request.server_id}`') }
	if configuration.kind == .http {
		return error("context server has no command (HTTP servers don't need RPC)")
	}
	return Command{ path: configuration.command_value.path.clone(), args: configuration.command_value.args.clone(), env: Environment{ present: true, values: configuration.command_value.env.values.clone() } }
}

fn create_oauth_token_provider(target arc.Weak[contextserverstore.StoreCell], id &string, server_url &oauth.Url, session oauth.OAuthSession, http arc.Arc[contextserverstore.Resource], credentials arc.Arc[contextserverstore.Resource], host &Host) !arc.Arc[contextserverstore.Resource] {
	mut channel := host.refresh_channel()!
	if channel.endpoints.len != 2 {
		return error('OAuth refresh channel must contain sender and receiver')
	}
	receiver := channel.endpoints.pop()
	sender := channel.endpoints.pop()
	task := schedule_weak(target, JobData{ kind: .persist, id: id.clone(), resources: [credentials], native: [receiver], url: server_url.clone() }, host)!
	host.detach(task)
	return host.new_token_provider(session, http, sender)!
}
