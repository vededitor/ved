module lspstore

import json2
import os

// External adapter calls are resumable requests. These snapshots supply only the
// adapter's immutable metadata; a missing asynchronous result remains pending.
pub struct CachedLspAdapter implements IClone {
pub mut:
	name                                  string
	language_ids                          map[string]string
	code_action_kinds                     ?[]string
	completion_trigger_characters         []string
	disk_based_diagnostic_sources         []string
	disk_based_diagnostics_progress_token ?string
	is_extension                          bool
	configuration                         string
	initialization_options                ?string
}

pub fn (adapter &CachedLspAdapter) language_id(language_name string) string {
	return adapter.language_ids[language_name] or { language_name.to_lower() }
}

pub struct SshLspAdapter implements IClone {
pub mut:
	server_name                 string
	binary                      LanguageServerBinary
	initialization_options_json ?string
	action_kinds                ?[]string
}

pub fn SshLspAdapter.new(name string, binary LanguageServerBinary, initialization_options ?string, code_action_kinds ?string) SshLspAdapter {
	mut kinds := ?[]string(none)
	if encoded := code_action_kinds {
		if decoded := json2.decode[[]string](encoded) { kinds = decoded }
	}
	return SshLspAdapter{ server_name: name, binary: binary, initialization_options_json: initialization_options, action_kinds: kinds }
}

pub fn (adapter &SshLspAdapter) check_if_user_installed() ?LanguageServerBinary {
	return adapter.binary.clone()
}

pub fn (_ &SshLspAdapter) cached_server_binary() ?LanguageServerBinary { return none }

pub fn (_ &SshLspAdapter) fetch_latest_server_version() ! {
	return error('SshLspAdapter does not support fetch_latest_server_version')
}

pub fn (_ &SshLspAdapter) fetch_server_binary() !LanguageServerBinary {
	return error('SshLspAdapter does not support fetch_server_binary')
}

pub fn (adapter &SshLspAdapter) name() string { return adapter.server_name.clone() }

pub fn (adapter &SshLspAdapter) initialization_options() !Pending[string] {
	if encoded := adapter.initialization_options_json {
		decode_capability_wire_value(encoded.clone())!
		return Pending[string]{ value: encoded.clone() }
	}
	// The source completes with Ok(None); JSON null represents that completed
	// absence at this adapter boundary, rather than an unresolved host request.
	return Pending[string]{ value: 'null' }
}

pub fn (adapter &SshLspAdapter) code_action_kinds() ?[]string { return adapter.action_kinds }

pub struct LocalLspAdapterDelegate implements IClone {
pub mut:
	lsp_store_id           u64
	worktree               u64
	root_path              string
	root_is_file           bool
	entries                map[string]bool
	fs_id                  u64
	http_client_id         u64
	background_executor_id u64
	adapters               map[string]CachedLspAdapter
	download_dirs          map[string]string
	shell_env_request_id   u64
	environment            ?map[string]string
}

pub struct InstalledNpmPackage implements IClone {
pub mut:
	directory string
	version   string
}

pub enum NpmVersionStage {
	local
	which
	global_root
	global_version
	complete
}

pub struct NpmVersionOperation implements IClone {
pub mut:
	package_name     string
	stage            NpmVersionStage
	request_id       u64
	global_directory string
	result           ?InstalledNpmPackage
}

pub fn LocalLspAdapterDelegate.new(local &LocalLspStore, worktree_id u64, mut cx LspContext) !LocalLspAdapterDelegate {
	worktree := cx.worktrees[worktree_id] or { return error('worktree ${worktree_id} not found') }
	request_id := cx.begin_request(0, 'host.worktreeEnvironment', json2.encode({
		'worktree_id': worktree_id.str()
	}))
	mut entries := map[string]bool{}
	for path in worktree.entries.keys() { entries[path] = true }
	return LocalLspAdapterDelegate{
		root_is_file:           !worktree.is_dir
		entries:                entries
		background_executor_id: local.background_executor_id
		download_dirs:          local.server_download_dirs.clone()
		lsp_store_id:           local.owner_id
		worktree:               worktree_id
		root_path:              worktree.abs_path.clone()
		fs_id:                  local.fs_id
		http_client_id:         local.http_client_id
		adapters:               local.adapters.clone()
		shell_env_request_id:   request_id
	}
}

pub fn LocalLspAdapterDelegate.from_local_lsp(local &LocalLspStore, worktree_id u64, mut cx LspContext) !LocalLspAdapterDelegate {
	return LocalLspAdapterDelegate.new(local, worktree_id, mut cx)
}

pub fn (delegate &LocalLspAdapterDelegate) show_notification(message string, mut cx LspContext) {
	cx.emit('notification', delegate.lsp_store_id, {
		'message': message
	})
}

pub fn (delegate &LocalLspAdapterDelegate) http_client() u64 { return delegate.http_client_id }

pub fn (delegate &LocalLspAdapterDelegate) background_executor() u64 {
	return delegate.background_executor_id
}

pub fn (delegate &LocalLspAdapterDelegate) worktree_id() u64 { return delegate.worktree }

pub fn (delegate &LocalLspAdapterDelegate) worktree_root_path() string {
	return delegate.root_path.clone()
}

pub fn (delegate &LocalLspAdapterDelegate) resolve_relative_path(path string) string {
	if os.is_abs_path(path) { return path }
	return os.join_path(delegate.root_path, path)
}

pub fn (delegate &LocalLspAdapterDelegate) shell_env(cx &LspContext) !Pending[map[string]string] {
	if environment := delegate.environment {
		return Pending[map[string]string]{ value: environment.clone() }
	}
	pending_result := cx.request_result(delegate.shell_env_request_id)!
	if result := pending_result.value {
		if result == 'null' { return Pending[map[string]string]{ value: map[string]string{} } }
		return Pending[map[string]string]{ value: json2.decode[map[string]string](result)! }
	}
	return Pending[map[string]string]{}
}

pub fn (delegate &LocalLspAdapterDelegate) npm_package_installed_version(package_name string, mut cx LspContext) NpmVersionOperation {
	directory := os.join_path(delegate.root_path, 'node_modules')
	request_id := cx.begin_request(0, 'host.readPackageInstalledVersion', json2.encode({
		'directory': directory
		'package':   package_name.clone()
	}))
	return NpmVersionOperation{ package_name: package_name, request_id: request_id }
}

pub fn (delegate &LocalLspAdapterDelegate) resume_npm_package_installed_version(mut operation NpmVersionOperation, mut cx LspContext) !bool {
	for operation.stage != .complete {
		result := cx.request_result(operation.request_id)!.value or { return false }
		match operation.stage {
			.local {
				if result != 'null' {
					version := json2.decode[string](result)!
					operation.result = InstalledNpmPackage{ directory: os.join_path(delegate.root_path, 'node_modules'), version: version }
					operation.stage = .complete
				} else {
					operation.request_id = delegate.which('npm', mut cx)!.value or { return false }
					operation.stage = .which
				}
			}
			.which {
				if result == 'null' {
					cx.emit('log.warning', delegate.lsp_store_id, {
						'message': 'Failed to find npm executable for ${delegate.root_path}'
					})
					operation.stage = .complete
					continue
				}
				npm := json2.decode[string](result)!
				environment := (delegate.shell_env(&cx)!.value or { return false }).clone()
				operation.request_id = cx.begin_request(0, 'host.processOutput', json2.encode(ProcessOutputRequest{
					path:      npm
					arguments: [
						'root',
						'-g',
					]
					env:       environment
					cwd:       delegate.root_path.clone()
				}))
				operation.stage = .global_root
			}
			.global_root {
				output := json2.decode[ProcessOutput](result)!
				operation.global_directory = output.stdout.trim_space()
				operation.request_id = cx.begin_request(0, 'host.readPackageInstalledVersion', json2.encode({
					'directory': operation.global_directory.clone()
					'package':   operation.package_name.clone()
				}))
				operation.stage = .global_version
			}
			.global_version {
				if result != 'null' {
					version := json2.decode[string](result)!
					operation.result = InstalledNpmPackage{ directory: operation.global_directory.clone(), version: version }
				}
				operation.stage = .complete
			}
			.complete {}
		}
	}
	return true
}

pub struct ProcessOutputRequest implements IClone {
pub mut:
	path      string
	arguments []string
	env       map[string]string
	cwd       string
}

pub struct ProcessOutput implements IClone {
pub mut:
	success bool
	status  string
	stdout  string
	stderr  string
}

pub fn (delegate &LocalLspAdapterDelegate) which(command string, mut cx LspContext) !Pending[u64] {
	environment := (delegate.shell_env(&cx)!.value or { return Pending[u64]{} }).clone()
	working_dir := if delegate.root_is_file {
		os.dir(delegate.root_path)
	} else {
		delegate.root_path.clone()
	}
	return Pending[u64]{
		value: cx.begin_request(0, 'host.whichIn', json2.encode({
			'command': command
			'path':    environment['PATH'] or { '' }
			'cwd':     working_dir
		}))
	}
}

pub fn (delegate &LocalLspAdapterDelegate) try_exec(command LanguageServerBinary, mut cx LspContext) u64 {
	working_dir := if delegate.root_is_file {
		os.dir(delegate.root_path)
	} else {
		delegate.root_path.clone()
	}
	return cx.begin_request(0, 'host.processOutput', json2.encode(ProcessOutputRequest{ path: command.path, arguments: command.arguments, env: command.env or { map[string]string{} }, cwd: working_dir }))
}

pub fn (delegate &LocalLspAdapterDelegate) complete_try_exec(request_id u64, cx &LspContext) !Pending[bool] {
	result := cx.request_result(request_id)!.value or { return Pending[bool]{} }
	output := json2.decode[ProcessOutput](result)!
	if !output.success {
		return error('${output.status}, stdout: ${output.stdout}, stderr: ${output.stderr}')
	}
	return Pending[bool]{ value: true }
}

pub fn (delegate &LocalLspAdapterDelegate) status_source_id() u64 { return delegate.lsp_store_id }

pub fn (delegate &LocalLspAdapterDelegate) update_status(server_name string, status BinaryStatus, mut cx LspContext) {
	cx.emit('language_registry.binary_status', delegate.status_source_id(), {
		'server_name': server_name
		'status':      json2.encode(status)
	})
}

pub fn (delegate &LocalLspAdapterDelegate) registered_lsp_adapters() []CachedLspAdapter {
	mut names := delegate.adapters.keys()
	names.sort()
	mut result := []CachedLspAdapter{}
	for name in names { result << delegate.adapters[name].clone() }
	return result
}

pub fn (delegate &LocalLspAdapterDelegate) language_server_download_dir(name string, mut cx LspContext) ?u64 {
	directory := delegate.download_dirs[name] or { return none }
	return cx.begin_request(0, 'host.createDirAll', json2.encode({
		'path': directory
	}))
}

pub fn (delegate &LocalLspAdapterDelegate) complete_language_server_download_dir(name string, request_id u64, cx &LspContext) !Pending[string] {
	cx.request_result(request_id)!.value or { return Pending[string]{} }
	return Pending[string]{ value: delegate.download_dirs[name] or { return Pending[string]{} } }
}

pub fn (delegate &LocalLspAdapterDelegate) read_text_file(path string, mut cx LspContext) !u64 {
	if path !in delegate.entries { return error('no worktree entry for path ${path}') }
	absolute := os.join_path(delegate.root_path, path)
	return cx.begin_request(0, 'host.readTextFile', json2.encode({
		'path': absolute
	}))
}

pub fn language_server_settings(delegate &LocalLspAdapterDelegate, language string, local &LocalLspStore) ?LspSettings {
	return language_server_settings_for(delegate.worktree_id(), language, local)
}

pub fn language_server_settings_for(worktree_id u64, language string, local &LocalLspStore) ?LspSettings {
	settings := (local.settings_by_worktree[worktree_id] or { return none }).clone()
	return settings[language] or { return none }
}

pub enum AdapterConfigurationKind {
	initialization
	workspace
}

pub struct AdapterConfigurationOperation implements IClone {
pub mut:
	id            u64
	kind          AdapterConfigurationKind
	adapter       CachedLspAdapter
	delegate      LocalLspAdapterDelegate
	toolchain     ?string
	requested_uri ?string
	request_id    u64
	additional    []CachedLspAdapter
	index         int = -1
	value         ?string
	complete      bool
	error         string
}

pub fn (mut local LocalLspStore) initialization_options_for_adapter(adapter CachedLspAdapter, delegate LocalLspAdapterDelegate, mut cx LspContext) u64 {
	return local.begin_adapter_configuration(.initialization, adapter, delegate, none, none, mut cx)
}

pub fn (mut local LocalLspStore) workspace_configuration_for_adapter(adapter CachedLspAdapter, delegate LocalLspAdapterDelegate, toolchain ?string, requested_uri ?string, mut cx LspContext) u64 {
	return local.begin_adapter_configuration(.workspace, adapter, delegate, toolchain, requested_uri, mut cx)
}

pub fn (mut local LocalLspStore) begin_adapter_configuration(kind AdapterConfigurationKind, adapter CachedLspAdapter, delegate LocalLspAdapterDelegate, toolchain ?string, requested_uri ?string, mut cx LspContext) u64 {
	id := cx.allocate_id()
	method := if kind == .initialization {
		'adapter.initializationOptions'
	} else {
		'adapter.workspaceConfiguration'
	}
	request := cx.begin_request(0, method, json2.encode({
		'adapter':     adapter.name.clone()
		'worktree_id': delegate.worktree.str()
		'toolchain':   optional_token_key(toolchain)
		'scope_uri':   optional_token_key(requested_uri)
	}))
	mut additional := []CachedLspAdapter{}
	for other in delegate.registered_lsp_adapters() {
		if other.name != adapter.name { additional << other }
	}
	local.configuration_operations[id] = AdapterConfigurationOperation{ id: id, kind: kind, adapter: adapter, delegate: delegate, request_id: request, additional: additional }
	return id
}

pub fn (mut local LocalLspStore) resume_adapter_configuration(id u64, mut cx LspContext) !Pending[string] {
	mut operation := local.configuration_operations[id] or { return error('configuration operation ${id} not found') }
	if operation.complete { return Pending[string]{ value: operation.value or { 'null' } } }
	for {
		result := cx.request_result(operation.request_id) or {
			if operation.index < 0 {
				operation.error = err.msg()
				local.configuration_operations[id] = operation
				return err
			}
			cx.emit('log.error', local.owner_id, {
				'message': 'getting additional configuration for ${operation.adapter.name}: ${err.msg()}'
			})
			Pending[string]{ value: 'null' }
		}
		if encoded := result.value {
			if operation.index < 0 {
				json2.decode[json2.Any](encoded.clone())!
				if encoded != 'null' { operation.value = encoded.clone() }
			} else if encoded != 'null' {
				operation.value = merge_json_configuration(encoded, operation.value or { '{}' }, true)!
			}
			operation.index++
			if operation.index >= operation.additional.len {
				operation.complete = true
				value := operation.clone().value or { 'null' }
				local.configuration_operations[id] = operation
				return Pending[string]{ value: value }
			}
			other := operation.additional[operation.index]
			method := if operation.kind == .initialization {
				'adapter.additionalInitializationOptions'
			} else {
				'adapter.additionalWorkspaceConfiguration'
			}
			operation.request_id = cx.begin_request(0, method, json2.encode({
				'adapter':        other.name.clone()
				'target_adapter': operation.adapter.name.clone()
				'worktree_id':    operation.delegate.worktree.str()
			}))
		} else {
			local.configuration_operations[id] = operation
			return Pending[string]{}
		}
	}
	return Pending[string]{}
}

// The external util helper recursively merges objects; union additionally keeps
// unique array elements. JSON values are reserialized at this boundary so ownership
// never aliases adapter-owned configuration with the accumulating result.
pub fn merge_json_configuration(source string, target string, union_arrays bool) !string {
	source_value := json2.decode[json2.Any](source.clone())!
	target_value := json2.decode[json2.Any](target)!
	if source_value is map[string]json2.Any {
		if target_value is map[string]json2.Any {
			mut merged := map[string]string{}
			for key, value in target_value { merged[key] = value.json_str() }
			for key, value in source_value {
				encoded := value.json_str()
				if prior := merged[key] {
					merged[key] = merge_json_configuration(encoded, prior, union_arrays)!
				} else {
					merged[key] = encoded
				}
			}
			mut keys := merged.keys()
			keys.sort()
			mut fields := []string{}
			for key in keys { fields << json2.encode(key.clone()) + ':' + merged[key] }
			return '{' + fields.join(',') + '}'
		}
	} else if union_arrays && source_value is []json2.Any {
		if target_value is []json2.Any {
			mut elements := []string{}
			for value in target_value { elements << value.json_str() }
			for value in source_value {
				encoded := value.json_str()
				if encoded !in elements { elements << encoded }
			}
			return '[' + elements.join(',') + ']'
		}
	}
	return source
}

fn canonical_json_string(encoded string) !string {
	value := json2.decode[json2.Any](encoded)!
	if value is map[string]json2.Any {
		mut keys := value.keys()
		keys.sort()
		mut entries := []string{}
		for key in keys {
			item := value[key] or { continue }
			entries << json2.encode(key.clone()) + ':' + canonical_json_string(item.json_str())!
		}
		return '{' + entries.join(',') + '}'
	}
	if value is []json2.Any {
		mut entries := []string{}
		for item in value { entries << canonical_json_string(item.json_str())! }
		return '[' + entries.join(',') + ']'
	}
	return value.json_str()
}
