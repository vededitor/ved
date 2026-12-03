// SPDX-License-Identifier: GPL-3.0-or-later
module agentserverstore

pub fn (agent &ExternalAgentServer) version() OptionalString {
	return if agent.kind == .archive || agent.kind == .npx {
		some_string(agent.version_value.clone())
	} else {
		OptionalString{}
	}
}

pub fn (mut agent ExternalAgentServer) take_new_version_available_tx() []Native {
	if agent.kind == .custom { return []Native{} }
	result := clone_native_values(&agent.new_version_senders)
	agent.new_version_senders.clear()
	return result
}

pub fn (mut agent ExternalAgentServer) set_new_version_available_tx(sender Native) {
	// The trait's custom implementation intentionally ignores this optional hook.
	if agent.kind == .custom { return }
	agent.new_version_senders.clear()
	agent.new_version_senders << sender
}

pub fn (mut agent ExternalAgentServer) take_loading_status_tx() []Native {
	if agent.kind == .custom || agent.kind == .npx { return []Native{} }
	result := clone_native_values(&agent.loading_status_senders)
	agent.loading_status_senders.clear()
	return result
}

pub fn (mut agent ExternalAgentServer) set_loading_status_tx(sender Native) {
	if agent.kind == .custom || agent.kind == .npx { return }
	agent.loading_status_senders.clear()
	agent.loading_status_senders << sender
}

pub fn (agent &'a ExternalAgentServer) as_any['a]() &'a ExternalAgentServer { return agent }

// Dynamic mutable inspection stays inside a capture-free callback's borrow.
pub fn (mut agent ExternalAgentServer) as_any_mut(update fn (mut ExternalAgentServer)) {
	update(mut agent)
}

pub fn (mut agent ExternalAgentServer) prepare_command(host &Host, extra_args []string, extra_env map[string]string) !CommandJob {
	mut strong := []Native{}
	mut weak := []WeakNative{}
	{
		// Explicit array borrowing keeps iterator elements as loans. A value
		// iterator would create extra resource owners that outlive this capture.
		services := &agent.services
		for service in services {
			if (agent.kind != .remote && service.kind() == .environment) || (agent.kind == .remote && service.kind() == .remote_client) {
				weak << service.downgrade()!
			} else {
				strong << service.clone()
			}
		}
	}
	mut loading := []Native{}
	if agent.kind == .archive { loading = agent.take_loading_status_tx() }
	snapshot := ExternalAgentServer{
		kind:                   agent.kind
		name:                   agent.name.clone()
		custom_command:         agent.custom_command.clone()
		version_value:          agent.version_value.clone()
		installation_dir:       agent.installation_dir.clone()
		targets:                agent.targets.clone()
		settings_env:           agent.settings_env.clone()
		distribution_env:       agent.distribution_env.clone()
		package:                agent.package.clone()
		args:                   agent.args.clone()
		project_id:             agent.project_id
		services:               strong
		loading_status_senders: loading
	}
	return CommandJob{ host: host.clone(), agent: snapshot, extra_args: extra_args, extra_env: extra_env, weak_dependencies: weak }
}

// BEGIN agent_server_store comment L1648
// Every project and connection calls this, and concurrent `npm install`s in the same
// END agent_server_store comment
// BEGIN agent_server_store comment L1649
// directory can leave packages half-extracted (e.g. without a package.json).
// END agent_server_store comment
pub fn (mut agent ExternalAgentServer) get_command(host &Host, extra_args []string, extra_env map[string]string) !CommandTask {
	job := agent.prepare_command(host, extra_args, extra_env)!
	core := host.core.get()
	ticket := core.api.schedule_command(core.id, job)!
	return CommandTask{ host: host.clone(), lease: adopt_native(host, .command_task, ticket) }
}

pub fn run_command(job CommandJob) !ResolvedAgentServerCommand {
	return match job.agent.kind {
		.custom { run_custom_command(&job) }
		.archive { run_archive_command(&job) }
		.npx { run_npx_command(&job) }
		.remote { run_remote_command(&job) }
	}
}

fn default_environment(job &CommandJob) !map[string]string {
	if job.weak_dependencies.len != 1 { return error('missing weak project environment') }
	mut environment := job.weak_dependencies[0].upgrade() or { return error('project environment was dropped') }
	defer { environment.drop() }
	started := job.host.call(&Call{ op: .start_default_environment, resource: environment.id() })!
	mut task := adopt_native(&job.host, .environment_task, started.id)
	defer { task.drop() }
	// Entity.update lends the upgraded entity only while obtaining the task.
	// The task retains its own real captures; the entity loan ends before await.
	environment.drop()
	reply := job.host.call(&Call{ op: .await_default_environment, resource: task.id() })!
	// An unavailable default environment is an empty map, as unwrap_or_default.
	return reply.env.clone()
}

fn merge_environment(mut environment map[string]string, overrides &map[string]string) {
	for key, value in overrides { environment[key] = value.clone() }
}

fn run_custom_command(job &CommandJob) !ResolvedAgentServerCommand {
	mut environment := default_environment(job)!
	if job.agent.custom_command.has_env {
		merge_environment(mut environment, &job.agent.custom_command.env)
	}
	merge_environment(mut environment, &job.extra_env)
	mut args := job.agent.custom_command.args.clone()
	args << job.extra_args.clone()
	return without_installation_lease(AgentServerCommand{ path: job.agent.custom_command.path.clone(), args: args, has_env: true, env: environment })
}

fn run_remote_command(job &CommandJob) !ResolvedAgentServerCommand {
	worktrees := service_id(&job.agent.services, .worktree_store)!
	paths := job.host.call(&Call{ op: .visible_worktree_paths, resource: worktrees })!
	root := if paths.strings.len > 0 {
		some_string(paths.strings[0].clone())
	} else {
		OptionalString{}
	}
	if job.weak_dependencies.len != 1 { return error('missing weak remote client') }
	mut upstream := job.weak_dependencies[0].upgrade() or { return error('remote client was dropped') }
	defer { upstream.drop() }
	started := job.host.call(&Call{ op: .start_remote_command, resource: upstream.id(), project_id: job.agent.project_id, text: job.agent.name.clone(), optional_text: root })!
	mut task := adopt_native(&job.host, .remote_request_task, started.id)
	defer { task.drop() }
	upstream.drop()
	reply := job.host.call(&Call{ op: .await_remote_command, resource: task.id() })!
	mut args := reply.command.args.clone()
	args << job.extra_args.clone()
	mut environment := reply.command.env.clone()
	merge_environment(mut environment, &job.extra_env)
	return without_installation_lease(AgentServerCommand{ path: reply.command.path.clone(), args: args, has_env: true, env: environment })
}

// BEGIN agent_server_store comment L1904
// Additional environment variables to pass to the agent.
// END agent_server_store comment
// BEGIN agent_server_store comment L1905
//
// END agent_server_store comment
// BEGIN agent_server_store comment L1906
// Default: {}
// END agent_server_store comment
fn run_archive_command(job &CommandJob) !ResolvedAgentServerCommand {
	host := &job.host
	mut environment := default_environment(job)!
	mut filesystem := service_clone(&job.agent.services, .filesystem)!
	defer { filesystem.drop() }
	mut node := service_clone(&job.agent.services, .node_runtime)!
	defer { node.drop() }
	mut http := service_clone(&job.agent.services, .http)!
	defer { http.drop() }
	directory := job.agent.installation_dir.clone()
	host.call(&Call{ op: .create_dir, resource: filesystem.id(), path: directory.clone() })!
	platforms := host.call(&Call{ op: .platform_keys })!.strings.clone()
	if platforms.len == 0 { return error('unsupported platform') }
	mut targets := []RegistryTargetConfig{}
	for platform in platforms {
		if target := job.agent.targets[platform] {
			targets << target.clone()
			break
		}
	}
	if targets.len == 0 {
		return error("no target specified for platform '${platforms.join("' or '")}'. Available platforms: ${job.agent.targets.keys().join(', ')}")
	}
	target := targets[0].clone()
	merge_environment(mut environment, &target.env)
	merge_environment(mut environment, &job.extra_env)
	merge_environment(mut environment, &job.agent.settings_env)
	version := some_string(job.agent.version_value.clone())
	version_dir := versioned_archive_cache_dir(host, &directory, &version, &target.archive, &target.sha256)
	mut leases := []AgentInstallationLease{}
	// Acquire before is_dir: no process may clean up this version between
	// the existence check and the eventual agent launch. Unsupported locking
	// is logged; cleanup likewise cannot remove a version it cannot lock.
	if lease := acquire_installation_lease(host, &filesystem, &version_dir) {
		leases << lease
	} else {
		host.log(.log_error, err.msg())
	}
	if !is_dir(host, &filesystem, &version_dir)! {
		if job.agent.loading_status_senders.len > 0 {
			status := some_string('Installing ${job.agent.version_value}…')
			send_watch(host, &job.agent.loading_status_senders[0], &status)
		}
		{
			// Install replaces the version directory. Serialize and recheck so
			// a second process does not overwrite an installation already in use.
			lock_path := path_join(host, [directory.clone(), installation_lock_file_name])
			mut installation_locks := []Native{}
			if guard := lock_file(host, &filesystem, &lock_path, .lock_exclusive) {
				installation_locks << guard
			} else {
				host.log(.log_error, err.msg())
			}
			defer { installation_locks.clear() }
			if !is_dir(host, &filesystem, &version_dir)! {
				checksum := if target.sha256.present {
					target.sha256.clone()
				} else {
					github_release_asset_sha256(host, &http, &target.archive)
				}
				kind := registry_archive_kind_for_url(host, &target.archive)!
				host.call(&Call{
					op:              if kind.kind == .raw_binary {
						Operation.download_raw_binary
					} else {
						Operation.download_archive
					}
					resource:        http.id()
					second_resource: filesystem.id()
					path:            version_dir.clone()
					text:            target.archive.clone()
					second_text:     kind.file_name.clone()
					optional_text:   checksum
					archive_kind:    kind.kind
				})!
			}
		}
	}
	mut command_path := ''.to_owned()
	if target.cmd == 'node' {
		command_path = host.call(&Call{ op: .node_binary, resource: node.id() })!.text.clone()
	} else {
		if target.cmd.contains('..') {
			return error("command path cannot contain '..': ${target.cmd}")
		}
		if !target.cmd.starts_with('./') && !target.cmd.starts_with('.\\') {
			return error("command must be relative (start with './'): ${target.cmd}")
		}
		command_path = path_join(host, [version_dir.clone(), target.cmd[2..].clone()])
		if !is_file(host, &filesystem, &command_path)! {
			return error('Missing command ${command_path} after extraction')
		}
	}
	core := host.core.get()
	core.api.detach_cleanup(core.id, CleanupJob{ host: host.clone(), filesystem: filesystem.clone(), base_dir: directory.clone(), current_version_dir: version_dir.clone() }) or { host.log(.log_error, err.msg()) }
	mut args := target.args.clone()
	args << job.extra_args.clone()
	return ResolvedAgentServerCommand{ command: AgentServerCommand{ path: command_path, args: args, has_env: true, env: environment }, installation_leases: leases }
}

fn run_npx_command(job &CommandJob) !ResolvedAgentServerCommand {
	host := &job.host
	// Initialize cleanup owners before fallible awaits. This also avoids the
	// compiler emitting cleanup for a chained-result local before its C declaration.
	mut base := ''.to_owned()
	mut executable := ''.to_owned()
	mut node_binary := ''.to_owned()
	mut mutex_owners := []Native{}
	mut install_guards := []Native{}
	defer {
		install_guards.clear()
		mutex_owners.clear()
	}
	mut environment := default_environment(job)!
	mut filesystem := service_clone(&job.agent.services, .filesystem)!
	defer { filesystem.drop() }
	mut node := service_clone(&job.agent.services, .node_runtime)!
	defer { node.drop() }
	base = host.call(&Call{ op: .external_agents_directory })!.text.clone()
	install_dir := path_join(host, [base.clone(), 'registry', 'npx',
		sanitize_path_component(&job.agent.name)])
	// Concurrent npm installs can leave half-extracted packages. The keyed
	// mutex is shared by every project and held until executable resolution ends.
	mutex_owners << npx_install_lock(host, &install_dir)!
	install_guards << lock_retained_npx_install_mutex(&mutex_owners)!
	host.call(&Call{ op: .create_dir, resource: filesystem.id(), path: install_dir.clone() })!
	package := bounded_npm_package_spec(&job.agent.package)
	modules_dir := path_join(host, [install_dir.clone(), 'node_modules'])
	install_npx_package(host, &node, &install_dir, &package.package_spec)!
	incomplete := find_incomplete_npm_package(host, &filesystem, &modules_dir)!
	if incomplete.present {
		host.log(.log_warning, 'npm package at ${rust_debug_path(host, &incomplete.value)} is missing its package.json, reinstalling ${package.package_name}')
		host.call(&Call{ op: .remove_dir, resource: filesystem.id(), path: modules_dir.clone(), recursive: true, ignore_if_not_exists: true }) or { return error('removing ${rust_debug_path(host, &modules_dir)}: ${err}') }
		install_npx_package(host, &node, &install_dir, &package.package_spec)!
	}
	executable = host.call(&Call{ op: .read_package_executable, resource: node.id(), path: modules_dir.clone(), text: package.package_name.clone() })!.text.clone()
	node_binary = host.call(&Call{ op: .node_binary, resource: node.id() })!.text.clone()
	npm_env := host.call(&Call{ op: .npm_environment, path: node_binary.clone() })!.env.clone()
	merge_environment(mut environment, &npm_env)
	merge_environment(mut environment, &job.agent.distribution_env)
	merge_environment(mut environment, &job.extra_env)
	merge_environment(mut environment, &job.agent.settings_env)
	mut args := [executable]
	args << job.agent.args.clone()
	args << job.extra_args.clone()
	return without_installation_lease(AgentServerCommand{ path: node_binary, args: args, has_env: true, env: environment })
}
