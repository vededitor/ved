// SPDX-License-Identifier: GPL-3.0-or-later
module golang

import os
import encoding.utf8

pub fn server_binary_arguments() []string { return ['-mode=stdio'] }

pub fn (a &Adapter) name() string { return server_name }

pub fn semantic_token_rules(host &Host) !Json {
	reply := call(host, &Request{ op: .semantic_rules, path: 'go/semantic_token_rules.json' })!
	return Json{ raw: reply.text.clone() }
}

pub fn (a &Adapter) fetch_latest_server_version(state &NotificationState) !Text {
	go_binary := call(&a.host, &Request{ op: .which, path: 'go' })!
	if !go_binary.present {
		message := 'Could not install the Go language server `gopls`, because `go` was not found.'
		if state.shown.compare_and_swap(false, true) {
			_ = call(&a.host, &Request{ op: .notification, text: message }) or { Reply{} }
		}
		return error(message)
	}
	release := call(&a.host, &Request{ op: .latest_release, path: 'golang/tools' })!
	if release.text.starts_with('gopls/v') {
		return Text{ present: true, value: release.text[7..] }
	}
	_ = call(&a.host, &Request{ op: .log, text: "couldn't infer gopls version from GitHub release tag name '${release.text}'" }) or { Reply{} }
	return Text{}
}

pub fn (a &Adapter) check_if_user_installed() ?Binary {
	result := call(&a.host, &Request{ op: .which, path: server_name }) or { return none }
	if !result.present { return none }
	return Binary{ path: result.text.clone(), arguments: server_binary_arguments() }
}

pub fn (a &Adapter) fetch_server_binary(version Text, container_dir string) FetchTask {
	return FetchTask{ host: a.host.clone(), version: version, container_dir: container_dir, windows: a.windows }
}

pub fn (task FetchTask) run() !Binary {
	located := call(&task.host, &Request{ op: .which, path: 'go' })!
	go_binary := if located.present { located.text.clone() } else { 'go' }
	output := call(&task.host, &Request{ op: .command, path: go_binary.clone(), args: ['version'] }) or { return error('failed to get go version via `go version` command`: ${err}') }
	go_version := parse_version_output(&output.text)!
	if task.version.present {
		binary_path := os.join_path(task.container_dir, 'gopls_${task.version.value}_go_${go_version}')
		metadata := call(&task.host, &Request{ op: .is_file, path: binary_path.clone() }) or { Reply{} }
		if metadata.present {
			entries := call(&task.host, &Request{ op: .read_dir, path: task.container_dir.clone() }) or { Reply{} }
			for entry in entries.entries {
				if entry.path != binary_path && os.file_name(entry.path) != 'gobin' {
					_ = call(&task.host, &Request{ op: .remove, path: entry.path.clone() }) or { Reply{} }
				}
			}
			return Binary{ path: binary_path, arguments: server_binary_arguments() }
		}
	} else if binary := get_cached_server_binary(&task.host, &task.container_dir) {
		return binary
	}
	gobin := os.join_path(task.container_dir, 'gobin')
	_ = call(&task.host, &Request{ op: .mkdir, path: gobin.clone() })!
	install := call(&task.host, &Request{
		op:   .command
		path: go_binary.clone()
		args: [
			'install',
			'golang.org/x/tools/gopls@latest',
		]
		env:  {
			'GO111MODULE': 'on'
			'GOBIN':       gobin.clone()
		}
	})!
	if !install.success {
		_ = call(&task.host, &Request{ op: .log, text: 'failed to install gopls via `go install`. stdout: ${install.text}, stderr: ${install.stderr}' }) or { Reply{} }
		return error('failed to install gopls with `go install`. Is `go` installed and in the PATH? Check logs for more information.')
	}
	installed := os.join_path(gobin, if task.windows { 'gopls.exe' } else { 'gopls' })
	version_output := call(&task.host, &Request{ op: .command, path: installed.clone(), args: ['version'] }) or { return error('failed to run installed gopls binary: ${err}') }
	version := parse_version_output(&version_output.text)!
	target := os.join_path(task.container_dir, 'gopls_${version}_go_${go_version}')
	_ = call(&task.host, &Request{ op: .rename, path: installed.clone(), destination: target.clone() })!
	return Binary{ path: target, arguments: server_binary_arguments() }
}

pub fn (a &Adapter) cached_server_binary(container_dir string) ?Binary {
	return get_cached_server_binary(&a.host, &container_dir)
}

pub fn get_cached_server_binary(host &Host, container_dir &string) ?Binary {
	entries := call(host, &Request{ op: .read_dir, path: container_dir.clone() }) or { return none }
	mut last := Text{}
	for entry in entries.entries {
		if entry.is_file && os.file_name(entry.path).starts_with('gopls_') {
			last = Text{ present: true, value: entry.path.clone() }
		}
	}
	if !last.present { return none }
	return Binary{ path: last.value.clone(), arguments: server_binary_arguments() }
}

// The returned version owns its bytes; Rust's borrowed regex match is copied at
// this API boundary so process output can be released as soon as parsing ends.
pub fn parse_version_output(output &string) !string {
	if !utf8.validate_str(*output) { return error('version command produced invalid utf8 output') }
	for start in 0 .. output.len {
		if (*output)[start] < `0` || (*output)[start] > `9` { continue }
		mut i := start
		mut groups := 0
		for groups < 3 {
			begin := i
			for i < output.len && (*output)[i] >= `0` && (*output)[i] <= `9` { i++ }
			if begin == i { break }
			groups++
			if groups == 3 { return (*output)[start..i] }
			if i >= output.len || (*output)[i] != `.` { break }
			i++
		}
	}
	return error("failed to parse version output '${*output}'")
}

pub fn (a &Adapter) initialization_options(semantic_tokens_enabled bool) !Json {
	defaults := '{"usePlaceholders":false,"hints":{"assignVariableTypes":true,"compositeLiteralFields":true,"compositeLiteralTypes":true,"constantValues":true,"functionTypeParameters":true,"parameterNames":true,"rangeVariableTypes":true},"codelenses":{"test":true},"semanticTokens":${semantic_tokens_enabled}}'
	settings := call(&a.host, &Request{ op: .initialization_settings, path: server_name })!
	return Json{
		raw: if settings.present {
			merge_json(&settings.text, &defaults)
		} else {
			defaults.clone()
		}
	}
}

pub fn (a &Adapter) workspace_configuration() !Json {
	settings := call(&a.host, &Request{ op: .workspace_settings, path: server_name })!
	return Json{ raw: if settings.present { settings.text.clone() } else { 'null' } }
}
