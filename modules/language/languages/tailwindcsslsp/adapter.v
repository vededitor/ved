// Zed crates/languages/src/tailwindcss.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module tailwindcsslsp

import os
pub const server_path = 'node_modules/@tailwindcss/language-server/bin/css-language-server'
pub const server_name = 'tailwindcss-intellisense-css'
pub const package_name = '@tailwindcss/language-server'
pub fn server_binary_arguments(path &string) []string { return [path.clone(),'--stdio'] }

pub struct LanguageServerBinary {
pub:
	path string
	env ?map[string]string
	arguments []string
}
// Node runtime, filesystem, project settings and JSON merge adapters.
pub interface Runtime {
	npm_package_latest_version(package &string) !string
	which(name &string) ?string
	shell_env() map[string]string
	npm_install_latest_packages(dir &string, packages &[]string) !
	binary_path() !string
	should_install_npm_package(package &string, server &string, dir &string, version &string) bool
	exists(path &string) bool
	settings(server &string) ?string
	merge_json(default_json &string, overrides &string) !string
	log_error(message &string)
}
// Implements the LSP adapter for the Tailwind CSS LSP fork: https://github.com/zed-industries/zed/pull/39517#issuecomment-3368206678
pub struct TailwindCssLspAdapter {
pub:
	node_id u64
}
pub fn new(node_id u64) TailwindCssLspAdapter { return TailwindCssLspAdapter{node_id:node_id} }
pub fn (a &TailwindCssLspAdapter) name() string { return server_name }
pub fn (a &TailwindCssLspAdapter) fetch_latest_server_version(host &Runtime) !string {
	name := package_name
	return host.npm_package_latest_version(&name)
}
pub fn (a &TailwindCssLspAdapter) check_if_user_installed(host &Runtime) ?LanguageServerBinary {
	name := server_name
	path := host.which(&name) or { return none }
	return LanguageServerBinary{path:path,env:host.shell_env(),arguments:['--stdio']}
}
pub fn (a &TailwindCssLspAdapter) fetch_server_binary(container_dir &string, host &Runtime) !LanguageServerBinary {
	path := os.join_path(container_dir.clone(),server_path)
	packages := [package_name]
	host.npm_install_latest_packages(container_dir,&packages)!
	return LanguageServerBinary{path:host.binary_path()!,arguments:server_binary_arguments(&path)}
}
pub fn (a &TailwindCssLspAdapter) check_if_version_installed(version &string, container_dir &string, host &Runtime) ?LanguageServerBinary {
	path := os.join_path(container_dir.clone(),server_path)
	package := package_name
	if host.should_install_npm_package(&package,&path,container_dir,version) { return none }
	node := host.binary_path() or { return none }
	return LanguageServerBinary{path:node,arguments:server_binary_arguments(&path)}
}
pub fn (a &TailwindCssLspAdapter) cached_server_binary(container_dir &string,host &Runtime) ?LanguageServerBinary {
	return get_cached_server_binary(container_dir,host)
}
pub fn (a &TailwindCssLspAdapter) initialization_options() string { return '{"provideFormatter":true}' }
pub fn (a &TailwindCssLspAdapter) workspace_configuration(host &Runtime) !string {
	default_config := '{"css":{"lint":{}},"less":{"lint":{}},"scss":{"lint":{}}}'
	name := server_name
	if overrides := host.settings(&name) { return host.merge_json(&default_config,&overrides) }
	return default_config
}
fn get_cached_server_binary(dir &string,host &Runtime) ?LanguageServerBinary {
	path := os.join_path(dir.clone(),server_path)
	if !host.exists(&path) {
		message := 'missing executable in directory ${path}'
		host.log_error(&message)
		return none
	}
	node := host.binary_path() or {
		message := err.msg()
		host.log_error(&message)
		return none
	}
	return LanguageServerBinary{path:node,arguments:server_binary_arguments(&path)}
}
