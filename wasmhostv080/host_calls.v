// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhostv080

fn same_unit(value Unit) Unit { return value }

fn same_text(value string) string { return value }

fn same_optional_text(value OptionalText) OptionalText { return value }

fn path_text(value NativePath) string { return value.to_string_lossy() }

fn version_text(value VersionText) string { return value.text }

fn optional_version_text(value OptionalVersion) OptionalText {
	mut texts := []string{cap: value.values.len}
	for i in 0 .. value.values.len { texts << value.values[i].text.clone() }
	return OptionalText{ values: texts }
}

fn environment_pairs(value map[string]string) []EnvVar {
	mut pairs := []EnvVar{cap: value.len}
	for key, entry in value { pairs << EnvVar{ key: key.clone(), value: entry.clone() } }
	return pairs
}

pub fn key_value_insert(state &WasmState, resource Resource, key string, value string, mut host Host) CallTask[Unit, Unit] {
	store := host.resource(&state.native, resource, .key_value_store) or {
		return failed_task[Unit, Unit](state.native.clone(), failure_from(err), true, same_unit)
	}
	pending := host.begin_insert(store, key, value)
	return call_task[Unit, Unit](state.native.clone(), pending, same_unit, false)
}

pub fn key_value_drop(_ &WasmState, _ Resource) CallPoll[Unit] {
	// We only ever hand out borrows of key-value stores.
	return call_ready[Unit](Unit{})
}

pub fn project_worktree_ids(state &WasmState, resource Resource, mut host Host) CallPoll[[]u64] {
	mut project := host.resource(&state.native, resource, .project) or { return call_error[[]u64](failure_from(err), true, false) }
	defer { project.drop() }
	return call_ready[[]u64](host.project_worktree_ids(&project))
}

pub fn project_drop(_ &WasmState, _ Resource) CallPoll[Unit] {
	// We only ever hand out borrows of projects.
	return call_ready[Unit](Unit{})
}

pub fn worktree_id(state &WasmState, resource Resource, mut host Host) CallPoll[u64] {
	mut worktree := host.resource(&state.native, resource, .worktree) or { return call_error[u64](failure_from(err), true, false) }
	defer { worktree.drop() }
	return call_ready[u64](host.worktree_id(&worktree))
}

pub fn worktree_root_path(state &WasmState, resource Resource, mut host Host) CallPoll[string] {
	mut worktree := host.resource(&state.native, resource, .worktree) or { return call_error[string](failure_from(err), true, false) }
	defer { worktree.drop() }
	return call_ready[string](host.worktree_root_path(&worktree))
}

pub fn worktree_read_text_file(state &WasmState, resource Resource, path string, mut host Host) CallTask[string, string] {
	mut worktree := host.resource(&state.native, resource, .worktree) or {
		return failed_task[string, string](state.native.clone(), failure_from(err), true, same_text)
	}
	relative := host.relative_unix_path(path) or {
		worktree.drop()
		return failed_task[string, string](state.native.clone(), failure_from(err), true, same_text)
	}
	pending := host.begin_read_text(worktree, relative)
	return call_task[string, string](state.native.clone(), pending, same_text, true)
}

pub fn worktree_shell_env(state &WasmState, resource Resource, mut host Host) CallTask[map[string]string, []EnvVar] {
	worktree := host.resource(&state.native, resource, .worktree) or {
		return failed_task[map[string]string, []EnvVar](state.native.clone(), failure_from(err), true, environment_pairs)
	}
	pending := host.begin_shell_env(worktree)
	return call_task[map[string]string, []EnvVar](state.native.clone(), pending, environment_pairs, false)
}

pub fn worktree_which(state &WasmState, resource Resource, binary_name string, mut host Host) CallTask[OptionalText, OptionalText] {
	worktree := host.resource(&state.native, resource, .worktree) or {
		return failed_task[OptionalText, OptionalText](state.native.clone(), failure_from(err), true, same_optional_text)
	}
	pending := host.begin_which(worktree, binary_name)
	return call_task[OptionalText, OptionalText](state.native.clone(), pending, same_optional_text, false)
}

pub fn worktree_drop(_ &WasmState, _ Resource) CallPoll[Unit] {
	// We only ever hand out borrows of worktrees.
	return call_ready[Unit](Unit{})
}

pub fn response_stream_drop(_ &WasmState, _ Resource) CallPoll[Unit] {
	return call_ready[Unit](Unit{})
}

pub fn node_binary_path(state &WasmState, mut host Host) CallTask[NativePath, string] {
	pending := host.begin_node_binary(&state.native)
	return call_task[NativePath, string](state.native.clone(), pending, path_text, false)
}

pub fn npm_package_latest_version(state &WasmState, package string, mut host Host) CallTask[VersionText, string] {
	pending := host.begin_npm_latest(&state.native, package)
	return call_task[VersionText, string](state.native.clone(), pending, version_text, false)
}

pub fn npm_package_installed_version(state &WasmState, package string, mut host Host) CallTask[OptionalVersion, OptionalText] {
	directory := host.work_dir(&state.native)
	pending := host.begin_npm_installed(&state.native, directory, package)
	return call_task[OptionalVersion, OptionalText](state.native.clone(), pending, optional_version_text, false)
}

pub fn npm_install_package(state &WasmState, package string, version string, mut host Host) CallTask[Unit, Unit] {
	host.grant_npm_install(&state.native, &package) or {
		return failed_task[Unit, Unit](state.native.clone(), failure_from(err), true, same_unit)
	}
	directory := host.work_dir(&state.native)
	pending := host.begin_npm_install(&state.native, directory, [EnvVar{ key: package, value: version }])
	return call_task[Unit, Unit](state.native.clone(), pending, same_unit, false)
}

pub fn latest_github_release(state &WasmState, repo string, options GithubReleaseOptions, mut host Host) CallTask[NativeGithubRelease, GithubRelease] {
	pending := host.begin_latest_release(&state.native, repo, options.require_assets, options.pre_release)
	return call_task[NativeGithubRelease, GithubRelease](state.native.clone(), pending, github_release_from_native, false)
}

pub fn github_release_by_tag_name(state &WasmState, repo string, tag string, mut host Host) CallTask[NativeGithubRelease, GithubRelease] {
	pending := host.begin_release_by_tag(&state.native, repo, tag)
	return call_task[NativeGithubRelease, GithubRelease](state.native.clone(), pending, github_release_from_native, false)
}

pub fn current_platform(mut host Host) CallPoll[Platform] {
	os_name := host.os_name()
	os := match os_name {
		'macos' { PlatformOs.mac }
		'linux' { PlatformOs.linux }
		'windows' { PlatformOs.windows }
		else { return call_error[Platform](failure('unsupported os'), true, false) }
	}
	architecture := match host.architecture_name() {
		'aarch64' { Architecture.aarch64 }
		'x86_64' { Architecture.x8664 }
		else { return call_error[Platform](failure('unsupported architecture'), true, false) }
	}
	return call_ready[Platform](Platform{ os: os, architecture: architecture })
}

pub fn run_command(state &WasmState, command Command, mut host Host) CallTask[NativeProcessOutput, ProcessOutput] {
	host.grant_exec(&state.native, &command.command, &command.args) or {
		return failed_task[NativeProcessOutput, ProcessOutput](state.native.clone(), failure_from(err), false, process_output_from_native)
	}
	pending := host.begin_command(&state.native, command)
	return call_task[NativeProcessOutput, ProcessOutput](state.native.clone(), pending, process_output_from_native, false)
}

pub fn resolve_tcp_template(state &WasmState, template TcpArgumentsTemplate, mut host Host) CallTask[NativeTcpArguments, TcpArguments] {
	pending := host.begin_resolve_tcp(tcp_template_to_native(template))
	return call_task[NativeTcpArguments, TcpArguments](state.native.clone(), pending, tcp_arguments_from_native, false)
}

pub fn set_language_server_installation_status(state &WasmState, name string, status LanguageServerInstallationStatus, mut host Host) CallPoll[Unit] {
	mapped := match status.kind {
		.checking_for_update { BinaryStatus{ kind: .checking_for_update } }
		.downloading { BinaryStatus{ kind: .downloading } }
		.none { BinaryStatus{ kind: .none } }
		.failed { BinaryStatus{ kind: .failed, error: status.error.clone() } }
	}
	host.update_language_server_status(&state.native, name, mapped)
	return call_ready[Unit](Unit{})
}
