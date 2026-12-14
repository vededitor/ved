// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/languages/src/bash.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module bashlanguage

import os
import sync.arc

pub const package_name = 'bash-language-server'
pub const node_module_relative_server_path = 'bash-language-server/out/cli.js'

pub struct TaskTemplate {
pub:
	label string
	command string
	tags []string
}

pub fn bash_task_context() []TaskTemplate {
	return [TaskTemplate{label: 'execute selection', command: '\$ZED_SELECTED_TEXT'},
		TaskTemplate{label: "run '\$ZED_FILE'", command: '\$ZED_FILE', tags: ['bash-script']}]
}

pub struct NodeRuntime implements Drop {
pub:
	id u64
	release fn (u64) = fn (_ u64) {}
}

pub fn (mut node NodeRuntime) drop() { node.release(node.id) }

pub struct Version implements IClone {
pub:
	major u64
	minor u64
	patch u64
	pre string
	build string
}

pub struct LanguageServerBinary {
pub:
	path string
	env map[string]string
	arguments []string
}

// Settings are supplied as JSON by the external language-server settings service.
// Null is the serde_json::Value default used when no settings are configured.
pub struct SettingsValue implements IClone {
pub:
	json string = 'null'
}

pub struct BashLspAdapter {
	node arc.Arc[NodeRuntime]
}

pub fn new(node arc.Arc[NodeRuntime]) BashLspAdapter { return BashLspAdapter{node: node} }

pub interface Host {
mut:
	shell_env() map[string]string
	which(package &string) ?string
	path_exists(path &string) bool
	binary_path(node &NodeRuntime) !string
	should_install_npm_package(node &NodeRuntime, package &string, server_path &string, container &string, version &Version) bool
	npm_package_latest_version(node &NodeRuntime, package &string) !Version
	npm_install_latest_packages(node &NodeRuntime, container &string, packages &[]string) !
	language_server_settings(name &string) ?SettingsValue
	log_error(message &string)
}

fn server_path(container &string) string {
	return os.join_path(container, 'node_modules', node_module_relative_server_path)
}

pub fn get_cached_server_binary(container_dir string, env map[string]string, node &NodeRuntime, mut host Host) ?LanguageServerBinary {
	path := server_path(&container_dir)
	if !host.path_exists(&path) {
		message := 'missing executable in directory ${path}'
		host.log_error(&message)
		return none
	}
	binary := host.binary_path(node) or { message := err.msg(); host.log_error(&message); return none }
	return LanguageServerBinary{path: binary, env: env, arguments: [path, 'start']}
}

pub fn (adapter &BashLspAdapter) cached_server_binary(container_dir string, mut host Host) ?LanguageServerBinary {
	env := host.shell_env()
	return get_cached_server_binary(container_dir, env, adapter.node.get(), mut host)
}

pub fn (_ &BashLspAdapter) check_if_user_installed(mut host Host) ?LanguageServerBinary {
	path := host.which(&package_name)?
	env := host.shell_env()
	return LanguageServerBinary{path: path, env: env, arguments: ['start']}
}

pub struct VersionCheckTask {
	node arc.Arc[NodeRuntime]
	version Version
	container_dir string
}

pub fn (adapter &BashLspAdapter) check_if_version_installed(version &Version, container_dir &string) VersionCheckTask {
	return VersionCheckTask{node: adapter.node.clone(), version: version.clone(), container_dir: container_dir.clone()}
}

pub fn (task VersionCheckTask) run(mut host Host) ?LanguageServerBinary {
	path := server_path(&task.container_dir)
	if host.should_install_npm_package(task.node.get(), &package_name, &path, &task.container_dir, &task.version) { return none }
	env := host.shell_env()
	binary := host.binary_path(task.node.get()) or { return none }
	return LanguageServerBinary{path: binary, env: env, arguments: [path, 'start']}
}

pub fn (adapter &BashLspAdapter) fetch_latest_server_version(mut host Host) !Version {
	return host.npm_package_latest_version(adapter.node.get(), &package_name)
}

pub struct InstallTask {
	node arc.Arc[NodeRuntime]
	container_dir string
}

pub fn (adapter &BashLspAdapter) fetch_server_binary(_latest_version Version, container_dir string) InstallTask {
	return InstallTask{node: adapter.node.clone(), container_dir: container_dir}
}

pub fn (task InstallTask) run(mut host Host) !LanguageServerBinary {
	path := server_path(&task.container_dir)
	packages := [package_name]
	host.npm_install_latest_packages(task.node.get(), &task.container_dir, &packages)!
	env := host.shell_env()
	binary := host.binary_path(task.node.get())!
	return LanguageServerBinary{path: binary, env: env, arguments: [path, 'start']}
}

pub fn (_ &BashLspAdapter) name() string { return package_name }

pub fn (adapter &BashLspAdapter) workspace_configuration(mut host Host) !SettingsValue {
	name := adapter.name()
	return host.language_server_settings(&name) or { SettingsValue{} }
}

pub struct MissingHost {}

fn missing() IError { return error('Bash Node/runtime or LSP delegate adapter is not connected') }
pub fn (_ &MissingHost) shell_env() map[string]string { panic(missing().msg()) }
pub fn (_ &MissingHost) which(_ &string) ?string { panic(missing().msg()) }
pub fn (_ &MissingHost) path_exists(_ &string) bool { panic(missing().msg()) }
pub fn (_ &MissingHost) binary_path(_ &NodeRuntime) !string { return missing() }
pub fn (_ &MissingHost) should_install_npm_package(_ &NodeRuntime, _ &string, _ &string, _ &string, _ &Version) bool { panic(missing().msg()) }
pub fn (_ &MissingHost) npm_package_latest_version(_ &NodeRuntime, _ &string) !Version { return missing() }
pub fn (_ &MissingHost) npm_install_latest_packages(_ &NodeRuntime, _ &string, _ &[]string) ! { return missing() }
pub fn (_ &MissingHost) language_server_settings(_ &string) ?SettingsValue { panic(missing().msg()) }
pub fn (_ &MissingHost) log_error(_ &string) {}
