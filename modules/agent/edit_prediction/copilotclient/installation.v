// SPDX-License-Identifier: GPL-3.0-or-later
module copilotclient

import modules.llm.chatcompletion
import modules.agent.copilotchat
import json2
import sync.arc

pub fn build_env(settings &CopilotSettings, host &Host) Environment {
	proxy := settings.proxy or { return Environment{} }
	mut kind := ''
	if proxy.starts_with('http:') {
		kind = 'HTTP_PROXY'
	} else if proxy.starts_with('https:') {
		kind = 'HTTPS_PROXY'
	} else {
		message := 'Unsupported protocol scheme for language server proxy (must be http or https)'
		host.log(&message)
	}
	mut values := map[string]string{}
	if kind.len > 0 {
		values[kind] = proxy.clone()
		if settings.proxy_no_verify or { false } { values['NODE_TLS_REJECT_UNAUTHORIZED'] = '0' }
	}
	for variable in [copilotchat.copilot_oauth_env_var, copilotchat.github_copilot_oauth_env_var] {
		if token := host.env(&variable) {
			values[variable] = token
			break
		}
	}
	return Environment{ present: values.len > 0, values: values }
}

fn optional_json(value ?string) string {
	if text := value { return json2.encode(text) }
	return 'null'
}

pub fn notify_did_change_config_to_server(server &arc.Arc[copilotclient.Resource], host &Host) ! {
	settings := host.settings().copilot
	json := '{"http":{"proxy":' + optional_json(settings.proxy) + ',"proxyStrictSSL":' + (!(settings.proxy_no_verify or { false })).str() + '},"github-enterprise":{"uri":' + optional_json(settings.enterprise_uri) + '}}'
	value := chatcompletion.parse_json(&json)!
	host.notify_lsp(server.get(), Notification{ kind: .did_change_configuration, configuration: value }) or {}
}

pub fn clear_copilot_dir(host &Host) {
	path := host.copilot_dir()
	host.remove_all_matching(&path)
}

fn join_path(base &string, segments []string, windows bool) string {
	separator := if windows { '\\' } else { '/' }
	trimmed := if windows { base.trim_right('/\\') } else { base.trim_right('/') }
	return trimmed + separator + segments.join(separator)
}

pub fn copilot_lsp_native_binary_path(host &Host) !string {
	operating_system := host.platform()
	platform := match operating_system {
		'linux' { 'linux' }
		'macos' { 'darwin' }
		'windows' { 'win32' }
		else { return error('unsupported Copilot language server platform: ${operating_system}') }
	}
	cpu := host.architecture()
	architecture := match cpu {
		'aarch64' { 'arm64' }
		'x86_64' { 'x64' }
		else { return error('unsupported Copilot language server architecture: ${cpu}') }
	}
	package := 'copilot-language-server-${platform}-${architecture}'
	executable := if operating_system == 'windows' {
		'copilot-language-server.exe'
	} else {
		'copilot-language-server'
	}
	directory := host.copilot_dir()
	return join_path(&directory, ['node_modules', '@github', package, executable], operating_system == 'windows')
}

pub fn get_copilot_lsp(fs arc.Arc[copilotclient.Resource], node arc.Arc[copilotclient.Resource], host &Host) !string {
	defer {
		drop_owned(fs)
		drop_owned(node)
	}
	package := '@github/copilot-language-server'
	version := host.npm_latest(node.get(), &package)!
	directory := host.copilot_dir()
	server_path := join_path(&directory, ['node_modules', '@github', 'copilot-language-server',
		'dist', 'language-server.js'], host.platform() == 'windows')
	binary_path := copilot_lsp_native_binary_path(host)!
	host.create_dir(fs.get(), &directory)!
	should_install := !host.is_file(fs.get(), &binary_path) || host.npm_should_install(node.get(), &package, &server_path, &directory, &version)
	if should_install {
		packages := [package]
		host.npm_install(node.get(), &directory, &packages)!
	}
	if host.is_file(fs.get(), &binary_path) { return binary_path }
	return error('GitHub Copilot native language server binary was not installed')
}

pub fn id_for_language(language_id &OptionalText) string {
	return if language_id.present { language_id.value.clone() } else { 'plaintext' }
}

pub fn uri_for_buffer(buffer &arc.Arc[copilotclient.Resource], host &Host) !string {
	info := host.buffer_info(buffer.get())!
	if info.local_path.present { return host.file_uri(&info.local_path.value)! }
	uri := 'buffer://${buffer.get().id}'
	return host.parse_uri(&uri)!
}
