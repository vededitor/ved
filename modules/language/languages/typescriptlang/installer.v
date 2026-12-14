// SPDX-License-Identifier: GPL-3.0-or-later
module typescriptlang

import os
import json2

pub fn typescript_server_binary_arguments(path &string) []string {
	return [path.clone(), '--stdio']
}

pub fn (a &Adapter) name() string { return server_name }

pub fn (a &Adapter) tsdk_path(worktree_root &string) ?string {
	yarn := call(&a.host, &Request{ op: .read_text, path: '.yarn/sdks/typescript/lib/typescript.js' }) or { Reply{} }
	tsdk := if yarn.present { '.yarn/sdks/typescript/lib' } else { 'node_modules/typescript/lib' }
	// typescript-language-server doesn't support TypeScript 7+, which no longer
	// ships `tsserver.js`.
	exists := call(&a.host, &Request{ op: .is_file, path: os.join_path(*worktree_root, tsdk, 'tsserver.js') }) or { return none }
	if exists.present { return tsdk }
	return none
}

pub fn (a &Adapter) fetch_latest_server_version() !Versions {
	ts := call(&a.host, &Request{ op: .npm_latest, package: 'typescript', requirement: '^6' })!
	server := call(&a.host, &Request{ op: .npm_latest, package: server_name })!
	return Versions{ typescript_version: ts.text.clone(), server_version: server.text.clone() }
}

pub fn (a &Adapter) check_if_version_installed(version &Versions, directory &string) InstallTask {
	return InstallTask{ host: a.host.clone(), versions: version.clone(), directory: directory.clone(), check_only: true }
}

pub fn (a &Adapter) fetch_server_binary(version Versions, directory string) InstallTask {
	return InstallTask{ host: a.host.clone(), versions: version, directory: directory }
}

pub fn (task InstallTask) run() !BinaryResult {
	path := os.join_path(task.directory, new_server_path)
	if task.check_only {
		// Pin rather than Latest so an unusable TypeScript 7.x install gets downgraded.
		ts := call(&task.host, &Request{ op: .should_install, package: 'typescript', path: path.clone(), directory: task.directory.clone(), version: task.versions.typescript_version.clone(), pin: true })!
		if ts.present { return BinaryResult{} }
		server := call(&task.host, &Request{ op: .should_install, package: server_name, path: path.clone(), directory: task.directory.clone(), version: task.versions.server_version.clone() })!
		if server.present { return BinaryResult{} }
	} else {
		_ = call(&task.host, &Request{
			op:        .npm_install
			directory: task.directory.clone()
			packages:  {
				'typescript': task.versions.typescript_version.clone()
				server_name:  'latest'
			}
		})!
	}
	node := call(&task.host, &Request{ op: .node_binary }) or {
		if task.check_only { return BinaryResult{} }
		return err
	}
	return BinaryResult{ present: true, binary: Binary{ path: node.text.clone(), arguments: typescript_server_binary_arguments(&path) } }
}

pub fn (a &Adapter) cached_server_binary(directory string) ?Binary {
	return get_cached_ts_server_binary(&directory, &a.host)
}

pub fn get_cached_ts_server_binary(directory &string, host &Host) ?Binary {
	for relative in [new_server_path, old_server_path] {
		path := os.join_path(*directory, relative)
		exists := call(host, &Request{ op: .exists, path: path.clone() }) or { continue }
		if exists.present {
			node := call(host, &Request{ op: .node_binary }) or { return none }
			return Binary{ path: node.text.clone(), arguments: typescript_server_binary_arguments(&path) }
		}
	}
	_ = call(host, &Request{ op: .log, path: 'missing executable in directory ${*directory}' }) or { Reply{} }
	return none
}

pub fn (a &Adapter) code_action_kinds() []string {
	return ['quickfix', 'refactor', 'refactor.extract', 'source']
}

pub fn (a &Adapter) label_for_completion(item &Completion) ?CodeLabel {
	highlight := match item.kind {
		.class, .interface_, .enum_, .constructor { 'type' }
		.constant { 'constant' }
		.function, .method { 'function' }
		.property, .field { 'property' }
		.variable { 'variable' }
		else { return none }
	}
	id := call(&a.host, &Request{ op: .highlight_id, path: highlight }) or { return none }
	if !id.present { return none }
	text := if item.description.present {
		'${item.label} ${item.description.value}'
	} else if item.detail.present {
		'${item.label} ${item.detail.value}'
	} else {
		item.label.clone()
	}
	mut filter := Range{ end: item.label.len }
	if item.filter_text.present {
		if index := text.index(item.filter_text.value) {
			filter = Range{ start: index, end: index + item.filter_text.value.len }
		}
	}
	return CodeLabel{ text: text.clone(), filter_range: filter, runs: [Run{ range: Range{ end: item.label.len }, id: id.text.clone() }] }
}

pub fn (a &Adapter) initialization_options(worktree_root &string) Json {
	path := if tsdk := a.tsdk_path(worktree_root) { json2.encode(tsdk) } else { 'null' }
	return Json{ raw: '{"provideFormatter":true,"hostInfo":"zed","tsserver":{"path":${path}},"preferences":{"includeInlayParameterNameHints":"all","includeInlayParameterNameHintsWhenArgumentMatchesName":true,"includeInlayFunctionParameterTypeHints":true,"includeInlayVariableTypeHints":true,"includeInlayVariableTypeHintsWhenTypeMatchesName":true,"includeInlayPropertyDeclarationTypeHints":true,"includeInlayFunctionLikeReturnTypeHints":true,"includeInlayEnumMemberValueHints":true}}' }
}

pub fn (a &Adapter) workspace_configuration() !Json {
	reply := call(&a.host, &Request{ op: .workspace_settings, package: server_name })!
	return Json{
		raw: if reply.present {
			reply.text.clone()
		} else {
			'{"completions":{"completeFunctionCalls":true}}'
		}
	}
}

pub fn (a &Adapter) language_ids() map[string]string {
	return {
		'TypeScript': 'typescript'
		'JavaScript': 'javascript'
		'TSX':        'typescriptreact'
	}
}

pub fn (a &Adapter) is_opt_in_for(language &string) bool {
	return *language in ['TypeScript', 'JavaScript', 'TSX']
}
