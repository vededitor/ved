// Zed extensions/html/src/html.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module htmlextension

import os
import x.json2

pub const binary_name = 'vscode-html-language-server'
pub const server_path = 'node_modules/@zed-industries/vscode-langservers-extracted/bin/vscode-html-language-server'
pub const package_name = '@zed-industries/vscode-langservers-extracted'

pub enum InstallationStatus {
	checking_for_update
	downloading
}

pub struct Command {
pub:
	command string
	args []string
	env map[string]string
}

// Missing sibling extension API. The host scopes npm and filesystem access
// to this extension's installation directory, and supplies owned LSP settings.
pub struct InstalledVersion {
pub:
	value ?string
}

pub struct LspSettings {
pub:
	settings ?json2.Any
}

pub interface ExtensionHost {
mut:
	which(worktree u64, name &string) ?string
	is_file(path &string) bool
	set_installation_status(server_id &string, status InstallationStatus)
	npm_package_latest_version(name &string) !string
	npm_package_installed_version(name &string) !InstalledVersion
	npm_install_package(name &string, version &string) !
	current_dir() !string
	node_binary_path() !string
	lsp_settings(server_id &string, worktree u64) !LspSettings
}

pub struct HtmlExtension {
mut:
	cached_binary_path ?string
}

pub fn new() HtmlExtension { return HtmlExtension{} }

pub fn (extension &HtmlExtension) server_exists(mut host ExtensionHost) bool {
	return host.is_file(server_path)
}

pub fn (mut extension HtmlExtension) server_script_path(server_id &string, mut host ExtensionHost) !string {
	exists := extension.server_exists(mut host)
	if extension.cached_binary_path != none && exists {
		return server_path.clone()
	}
	host.set_installation_status(server_id, .checking_for_update)
	version := host.npm_package_latest_version(package_name)!
	mut should_install := !exists
	if exists {
		installed := host.npm_package_installed_version(package_name)!
		if current := installed.value {
			should_install = current != version
		} else {
			should_install = true
		}
	}
	if should_install {
		host.set_installation_status(server_id, .downloading)
		mut installation_error := ?string(none)
		host.npm_install_package(package_name, &version) or {
			installation_error = err.msg()
		}
		if !extension.server_exists(mut host) {
			if failure := installation_error { return error(failure) }
			return error("installed package '${package_name}' did not contain expected path '${server_path}'")
		}
	}
	return server_path.clone()
}

pub fn (mut extension HtmlExtension) language_server_command(server_id &string, worktree u64, mut host ExtensionHost) !Command {
	if path := host.which(worktree, binary_name) {
		return Command{command: path, args: ['--stdio']}
	}
	path := extension.server_script_path(server_id, mut host)!
	directory := host.current_dir() or { panic(err.msg()) }
	absolute_path := os.join_path(directory, path)
	extension.cached_binary_path = absolute_path.clone()
	node := host.node_binary_path()!
	return Command{command: node, args: [absolute_path, '--stdio']}
}

pub fn (mut extension HtmlExtension) language_server_workspace_configuration(server_id &string, worktree u64, mut host ExtensionHost) !LspSettings {
	return host.lsp_settings(server_id, worktree)!
}

pub fn (mut extension HtmlExtension) language_server_initialization_options(_ &string, _ u64) ?json2.Any {
	return json2.Any({'provideFormatter': json2.Any(true)})
}

// The V extension registry constructs the owned HtmlExtension using new().
