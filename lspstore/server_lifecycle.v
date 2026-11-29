module lspstore

import json2
import os

// Returns the running language server for the given ID. A starting server is absent.
pub fn (local &LocalLspStore) running_language_server_for_id(id u64) ?LanguageServer {
	state := local.language_servers[id] or { return none }
	if state.kind == .running { return state.server.clone() }
	return none
}

pub fn (local &LocalLspStore) language_server_for_id(id u64) ?LanguageServer {
	if server := local.running_language_server_for_id(id) { return server }
	if server := local.supplementary_language_servers[id] { return server.clone() }
	return none
}

pub fn (local &LocalLspStore) can_start_language_server(name string) bool {
	return local.language_server_start_overrides[name] or { local.auto_start_language_servers }
}

pub fn (mut local LocalLspStore) get_or_insert_language_server(worktree_id u64, delegate LocalLspAdapterDelegate, disposition LaunchDisposition, language_name string, start_mode LanguageServerStartMode, mut cx LspContext) ?u64 {
	seed := LanguageServerSeed{ worktree_id: worktree_id, name: disposition.server_name.clone(), toolchain: disposition.toolchain, settings: LanguageServerSeedSettings{ binary: disposition.settings.binary, initialization_options: disposition.settings.initialization_options } }
	key := seed.key()
	if start_mode == .explicit { local.language_server_start_overrides[seed.name.clone()] = true }
	if mut existing := local.language_server_ids[key] {
		existing.project_roots[disposition.path.clone()] = true
		local.language_server_ids[key] = existing
		return existing.id
	}
	if start_mode == .automatic && !local.can_start_language_server(seed.name.clone()) {
		return none
	}
	adapter := local.adapters[disposition.server_name] or {
		cx.emit('log.error', local.owner_id, {
			'message': 'Expected to find LSP adapter ${disposition.server_name}'
		})
		return none
	}
	server_id := local.start_language_server(worktree_id, delegate, adapter, disposition.settings, seed, language_name, mut cx) or {
		cx.emit('log.error', local.owner_id, {
			'message': err.msg()
		})
		return none
	}
	mut inserted := local.language_server_ids[key] or { return none }
	inserted.project_roots[disposition.path] = true
	local.language_server_ids[key] = inserted
	return server_id
}

pub fn (local &LocalLspStore) update_binary_status(server_name string, status BinaryStatus, mut cx LspContext) {
	cx.emit('language_registry.binary_status', local.owner_id, {
		'server_name': server_name
		'status':      json2.encode(status)
	})
}

pub fn (mut local LocalLspStore) start_language_server(worktree_id u64, delegate LocalLspAdapterDelegate, adapter CachedLspAdapter, settings LspSettings, key LanguageServerSeed, language_name string, mut cx LspContext) !u64 {
	worktree := cx.worktrees[worktree_id] or { return error('worktree ${worktree_id} not found') }
	server_id := cx.allocate_id()
	if !worktree.trusted {
		local.restricted_worktrees_tasks[worktree_id] = true
	} else {
		local.restricted_worktrees_tasks.delete(worktree_id)
	}
	binary_id := local.get_language_server_binary(worktree_id, worktree.abs_path.clone(), adapter.clone(), settings.clone(), key.toolchain, delegate.clone(), true, !worktree.trusted, mut cx)
	operation_id := cx.allocate_id()
	local.startup_operations[operation_id] = ServerStartupOperation{ id: operation_id, server_id: server_id, binary_operation_id: binary_id, adapter: adapter.clone(), delegate: delegate, seed: key.clone(), settings: settings, language_name: language_name, worktree_abs_path: worktree.abs_path.clone() }
	local.language_servers[server_id] = LanguageServerState{ kind: .starting, startup: operation_id, adapter: adapter.clone() }
	seed_key := key.key()
	local.language_server_seeds[seed_key.clone()] = key
	if seed_key !in local.language_server_ids {
		local.language_server_ids[seed_key] = UnifiedLanguageServer{ id: server_id }
	}
	if worktree.trusted {
		local.update_binary_status(adapter.name.clone(), BinaryStatus{ kind: .starting }, mut cx)
	}
	return server_id
}

pub fn (mut local LocalLspStore) get_language_server_binary(worktree_id u64, worktree_abs_path string, adapter CachedLspAdapter, settings LspSettings, toolchain ?string, delegate LocalLspAdapterDelegate, allow_binary_download bool, wait_until_worktree_trust bool, mut cx LspContext) u64 {
	id := cx.allocate_id()
	mut allow_lookup := true
	if configured := settings.binary {
		if ignore := configured.ignore_system_version { allow_lookup = !ignore }
	}
	local.binary_operations[id] = ServerBinaryOperation{
		id:                    id
		stage:                 if wait_until_worktree_trust {
			.waiting_trust
		} else {
			.waiting_shell_env
		}
		worktree_id:           worktree_id
		worktree_abs_path:     worktree_abs_path
		adapter:               adapter
		settings:              settings.clone()
		toolchain:             toolchain
		delegate:              delegate
		allow_binary_download: allow_binary_download
		allow_path_lookup:     allow_lookup
		pre_release:           settings.pre_release
		trust_gated:           wait_until_worktree_trust
	}
	return id
}

pub fn (mut local LocalLspStore) trust_worktree(worktree_id u64, mut cx LspContext) {
	if mut worktree := cx.worktrees[worktree_id] {
		worktree.trusted = true
		cx.worktrees[worktree_id] = worktree
	}
	local.restricted_worktrees_tasks.delete(worktree_id)
}

pub fn (mut local LocalLspStore) resume_language_server_binary(id u64, mut cx LspContext) !Pending[LanguageServerBinary] {
	mut operation := local.binary_operations[id] or { return error('binary operation ${id} not found') }
	if operation.stage == .failed { return error(operation.error) }
	if operation.stage == .complete {
		return Pending[LanguageServerBinary]{ value: operation.binary }
	}
	for {
		local.binary_operations[id] = operation.clone()
		match operation.stage {
			.waiting_trust {
				worktree := cx.worktrees[operation.worktree_id] or { return error('worktree removed while awaiting trust') }
				if !worktree.trusted {
					local.binary_operations[id] = operation
					return Pending[LanguageServerBinary]{}
				}
				local.restricted_worktrees_tasks.delete(operation.worktree_id)
				operation.stage = .waiting_shell_env
				if configured := operation.settings.binary {
					if _ := configured.path {
						operation.delegate.update_status(operation.adapter.name.clone(), BinaryStatus{ kind: .starting }, mut cx)
					}
				}
			}
			.waiting_shell_env {
				if configured := operation.settings.binary {
					if path := configured.path {
						mut environment := (operation.delegate.shell_env(&cx)!.value or {
							local.binary_operations[id] = operation
							return Pending[LanguageServerBinary]{}
						}).clone()
						if overrides := configured.env {
							for key, value in overrides { environment[key] = value.clone() }
						}
						binary := LanguageServerBinary{ path: operation.delegate.resolve_relative_path(path), arguments: configured.arguments or { []string{} }, env: environment }
						operation.binary = binary.clone()
						operation.stage = .complete
						local.binary_operations[id] = operation
						return Pending[LanguageServerBinary]{ value: binary }
					}
				}
				operation.request_id = cx.begin_request(0, 'adapter.getLanguageServerCommand', json2.encode({
					'adapter':               operation.adapter.name.clone()
					'worktree_id':           operation.worktree_id.str()
					'toolchain':             optional_token_key(operation.toolchain)
					'allow_path_lookup':     operation.allow_path_lookup.str()
					'allow_binary_download': operation.allow_binary_download.str()
					'pre_release':           operation.pre_release.str()
				}))
				operation.stage = .waiting_command
			}
			.waiting_command {
				encoded := cx.request_result(operation.request_id)!.value or {
					local.binary_operations[id] = operation
					return Pending[LanguageServerBinary]{}
				}
				lookup := json2.decode[ServerBinaryLookupResult](encoded)!
				operation.delegate.update_status(operation.adapter.name.clone(), BinaryStatus{}, mut cx)
				operation.existing_binary = lookup.clone().binary
				operation.existing_error = lookup.error.clone()
				if request_id := lookup.download_request_id {
					operation.download_request_id = request_id
					operation.download_deadline_ms = cx.now_ms + server_download_timeout_ms
					operation.stage = .waiting_download
				} else if binary := lookup.binary {
					operation.binary = binary
					operation.stage = .waiting_merged_env
				} else {
					return error(lookup.error)
				}
			}
			.waiting_download {
				download_result := cx.request_result(operation.download_request_id)!
				if result := download_result.value {
					operation.binary = json2.decode[LanguageServerBinary](result)!
					operation.stage = .waiting_merged_env
				} else if existing := operation.existing_binary {
					if cx.now_ms >= operation.download_deadline_ms {
						// Return the existing binary and leave the downloader running in the background.
						operation.binary = existing
						operation.stage = .waiting_merged_env
						cx.emit('host.detach_request', operation.download_request_id, {})
					} else {
						local.binary_operations[id] = operation
						return Pending[LanguageServerBinary]{}
					}
				} else {
					local.binary_operations[id] = operation
					return Pending[LanguageServerBinary]{}
				}
			}
			.waiting_merged_env {
				mut binary := operation.binary or { return error('binary resolver produced no executable') }
				mut environment := (operation.delegate.shell_env(&cx)!.value or {
					local.binary_operations[id] = operation
					return Pending[LanguageServerBinary]{}
				}).clone()
				if binary_env := binary.env {
					for key, value in binary_env { environment[key] = value.clone() }
				}
				if configured := operation.settings.binary {
					if arguments := configured.arguments { binary.arguments = arguments.clone() }
					if overrides := configured.env {
						for key, value in overrides { environment[key] = value.clone() }
					}
				}
				binary.env = environment
				operation.binary = binary.clone()
				operation.stage = .complete
				local.binary_operations[id] = operation
				return Pending[LanguageServerBinary]{ value: binary }
			}
			.complete { return Pending[LanguageServerBinary]{ value: operation.binary } }
			.failed { return error(operation.error) }
		}
	}
	return Pending[LanguageServerBinary]{}
}

// Returning None means one of the source awaits is unresolved. The state machine
// follows launch -> configuration -> options -> initialize -> didChangeConfiguration.
pub fn (mut local LocalLspStore) resume_start_language_server(startup_id u64, mut cx LspContext) !Pending[LanguageServer] {
	mut operation := local.startup_operations[startup_id] or { return error('startup ${startup_id} not found') }
	if operation.stage == .failed { return error(operation.error) }
	if operation.stage == .complete {
		return Pending[LanguageServer]{ value: operation.result }
	}
	for {
		local.startup_operations[startup_id] = operation.clone()
		match operation.stage {
			.waiting_binary {
				binary := local.resume_language_server_binary(operation.binary_operation_id, mut cx)!.value or {
					local.startup_operations[startup_id] = operation
					return Pending[LanguageServer]{}
				}
				operation.binary = binary.clone()
				operation.request_id = cx.begin_request(operation.server_id, 'host.spawnLanguageServer', json2.encode({
					'name':              operation.adapter.name.clone()
					'binary':            json2.encode(binary)
					'cwd':               operation.worktree_abs_path.clone()
					'code_action_kinds': json2.encode(operation.adapter.code_action_kinds)
				}))
				operation.stage = .waiting_process
			}
			.waiting_process {
				cx.request_result(operation.request_id)!.value or {
					local.startup_operations[startup_id] = operation
					return Pending[LanguageServer]{}
				}
				operation.configuration_operation_id = local.workspace_configuration_for_adapter(operation.adapter.clone(), operation.delegate.clone(), operation.seed.toolchain, none, mut cx)
				operation.stage = .waiting_configuration
			}
			.waiting_configuration {
				configuration := local.resume_adapter_configuration(operation.configuration_operation_id, mut cx)!.value or {
					local.startup_operations[startup_id] = operation
					return Pending[LanguageServer]{}
				}
				operation.configuration = configuration
				operation.configuration_operation_id = local.initialization_options_for_adapter(operation.adapter.clone(), operation.delegate.clone(), mut cx)
				operation.stage = .waiting_initialization_options
			}
			.waiting_initialization_options {
				configuration := local.resume_adapter_configuration(operation.configuration_operation_id, mut cx)!.value or {
					local.startup_operations[startup_id] = operation
					return Pending[LanguageServer]{}
				}
				mut options := if configuration == 'null' {
					?string(none)
				} else {
					?string(configuration)
				}
				if overrides := operation.settings.initialization_options {
					options = if existing := options {
						merge_json_configuration(overrides, existing, false)!
					} else {
						overrides
					}
				}
				operation.initialization_options = options
				mut server := LanguageServer{ id: operation.server_id, name: operation.adapter.name.clone(), language_name: operation.language_name.clone(), binary: operation.binary.clone(), configuration: operation.configuration.clone(), initialization_options: operation.initialization_options }
				if state := local.language_servers[server.id] {
					server.workspace_folders = state.pending_workspace_folders.clone()
				}
				server.worktree_id = operation.seed.worktree_id
				local.setup_lsp_messages(mut server, operation.delegate.clone(), operation.adapter.clone(), mut cx)
				cx.servers[server.id] = server.clone()
				// Initialization parameter construction is an external adapter hook. The
				// host receives the exact configuration before starting the initialize RPC.
				operation.request_id = cx.begin_request(server.id, 'host.prepareAndInitializeLanguageServer', json2.encode({
					'server':                 json2.encode(server.clone())
					'pull_diagnostics':       local.pull_diagnostics_enabled.str()
					'augments_syntax_tokens': (local.semantic_tokens_tree_sitter[operation.language_name] or { false }).str()
				}))
				operation.stage = .waiting_initialize
			}
			.waiting_initialize {
				result := cx.request_result(operation.request_id)!.value or {
					local.startup_operations[startup_id] = operation
					return Pending[LanguageServer]{}
				}
				mut server := json2.decode[LanguageServer](result)!
				if server.id != operation.server_id {
					return error('initialize returned a mismatched server id')
				}
				server.initialized = true
				server.configuration = operation.configuration.clone()
				cx.servers[server.id] = server.clone()
				operation.result = server.clone()
				operation.request_id = cx.begin_request(server.id, 'host.sendLspNotification', json2.encode({
					'method':  'workspace/didChangeConfiguration'
					'payload': operation.configuration.clone()
				}))
				operation.stage = .waiting_did_change_configuration
			}
			.waiting_did_change_configuration {
				cx.request_result(operation.request_id)!.value or {
					local.startup_operations[startup_id] = operation
					return Pending[LanguageServer]{}
				}
				server := operation.clone().result or { return error('initialized server missing') }
				operation.stage = .complete
				operation.stderr_capture = ''
				local.startup_operations[startup_id] = operation
				return Pending[LanguageServer]{ value: server }
			}
			.complete {
				return Pending[LanguageServer]{ value: operation.result }
			}
			.failed { return error(operation.error) }
		}
	}
	return Pending[LanguageServer]{}
}

pub fn (mut store LspStore) resume_local_server_startup(startup_id u64, mut cx LspContext) !Pending[u64] {
	server_result := store.local.resume_start_language_server(startup_id, mut cx) or {
		mut operation := store.local.startup_operations[startup_id] or { return err }
		initialization_failed := operation.stage == .waiting_initialize
		operation.stage = .failed
		operation.error = err.msg()
		message := if operation.stderr_capture.len == 0 {
			err.msg()
		} else {
			'${err.msg()}\n-- stderr --\n${operation.stderr_capture}'
		}
		operation.delegate.update_status(operation.adapter.name.clone(), BinaryStatus{ kind: .failed, error: message.clone() }, mut cx)
		if initialization_failed {
			store.cleanup_lsp_data(operation.server_id)
			cx.emit('language_server_removed', operation.server_id, {})
		}
		cx.emit('log.error', operation.server_id, {
			'message': message
		})
		store.local.startup_operations[startup_id] = operation
		return err
	}
	server := server_result.value or { return Pending[u64]{} }
	operation := store.local.startup_operations[startup_id] or { return error('startup disappeared') }
	state := store.local.language_servers[server.id] or { return Pending[u64]{} }
	store.insert_newly_running_language_server(operation.adapter, server.clone(), server.id, operation.seed, operation.language_name, state.pending_workspace_folders, mut cx)
	return Pending[u64]{ value: server.id }
}

pub fn (mut local LocalLspStore) setup_lsp_messages(mut server LanguageServer, delegate LocalLspAdapterDelegate, adapter CachedLspAdapter, mut cx LspContext) {
	local.server_delegates[server.id] = delegate.clone()
	server.protocol_handlers = ['textDocument/publishDiagnostics', 'workspace/configuration',
		'workspace/workspaceFolders', 'window/workDoneProgress/create', 'client/registerCapability',
		'client/unregisterCapability', 'workspace/applyEdit', 'workspace/inlayHint/refresh',
		'workspace/codeLens/refresh', 'workspace/semanticTokens/refresh', 'workspace/diagnostic/refresh',
		'window/showMessageRequest', 'window/showDocument', 'window/showMessage', '$/progress',
		'window/logMessage', '$/logTrace']
	cx.emit('host.register_lsp_handlers', server.id, {
		'handlers':    json2.encode(server.protocol_handlers)
		'owner_id':    local.owner_id.str()
		'adapter':     adapter.name.clone()
		'worktree_id': delegate.worktree.str()
	})
	for extension_name in ['vue', 'json', 'rust_analyzer', 'clangd'] {
		cx.emit('host.register_lsp_extension', server.id, {
			'extension': extension_name
		})
	}
}

pub fn (mut local LocalLspStore) shutdown_language_servers_on_quit(mut cx LspContext) []u64 {
	states := local.language_servers.values()
	local.language_servers.clear()
	mut requests := []u64{}
	for state in states { requests << local.shutdown_server(state, mut cx) }
	return requests
}

pub fn (mut local LocalLspStore) shutdown_server(state LanguageServerState, mut cx LspContext) u64 {
	id := cx.allocate_id()
	mut operation := ServerShutdownOperation{ id: id, server_state: state.clone() }
	if state.kind == .running {
		operation.request_id = cx.begin_request(state.server.id, 'host.shutdownLanguageServer', '{}')
	}
	local.shutdown_operations[id] = operation
	return id
}

pub fn (mut local LocalLspStore) resume_shutdown_server(id u64, mut cx LspContext) !bool {
	mut operation := local.shutdown_operations[id] or { return error('shutdown ${id} not found') }
	if operation.complete { return true }
	if operation.request_id == 0 {
		server_result := local.resume_start_language_server(operation.server_state.startup, mut cx) or {
			operation.complete = true
			local.shutdown_operations[id] = operation
			return true
		}
		server := server_result.value or { return false }
		operation.request_id = cx.begin_request(server.id, 'host.shutdownLanguageServer', '{}')
	}
	shutdown_result := cx.request_result(operation.request_id)!
	if _ := shutdown_result.value {
		operation.complete = true
		local.shutdown_operations[id] = operation
		return true
	}
	local.shutdown_operations[id] = operation
	return false
}

pub fn (local &LocalLspStore) language_servers_for_worktree(worktree_id u64) []LanguageServer {
	mut servers := []LanguageServer{}
	for key, state in local.language_server_ids {
		seed := local.language_server_seeds[key] or { continue }
		if seed.worktree_id != worktree_id { continue }
		if server := local.running_language_server_for_id(state.id) { servers << server }
	}
	return servers
}

pub fn (local &LocalLspStore) language_server_ids_for_project_path(worktree_id u64, path string, language_name string, cx &LspContext) []u64 {
	if worktree_id !in cx.worktrees { return []u64{} }
	mut ids := []u64{}
	for node in local.lsp_tree {
		if node.worktree_id != worktree_id || language_name !in node.languages { continue }
		if node.path.len > 0 && path != node.path && !path.starts_with(node.path.trim_right('/') + '/') {
			continue
		}
		if id := node.server_id {
			if id !in ids { ids << id }
		}
	}
	return ids
}

pub fn (local &LocalLspStore) language_server_ids_for_buffer(buffer_id u64, cx &LspContext) []u64 {
	buffer := cx.buffers[buffer_id] or { return []u64{} }
	file := buffer.file_snapshot() or { return []u64{} }
	if buffer.language_name.len == 0 { return []u64{} }
	parent := os.dir(file.path)
	return local.language_server_ids_for_project_path(file.worktree_id, if parent == '.' {
		''
	} else {
		parent
	}, buffer.language_name.clone(), cx)
}

pub fn (local &LocalLspStore) server_pulls_workspace_diagnostics(server_id u64) bool {
	state := local.language_servers[server_id] or { return false }
	return state.kind == .running && state.workspace_diagnostics_refresh_tasks.len > 0
}

pub fn (local &LocalLspStore) language_servers_for_buffer(buffer_id u64, cx &LspContext) []ServerAndAdapter {
	mut result := []ServerAndAdapter{}
	for server_id in local.language_server_ids_for_buffer(buffer_id, cx) {
		state := local.language_servers[server_id] or { continue }
		if state.kind == .running {
			result << ServerAndAdapter{ server: state.server.clone(), adapter: state.adapter.clone() }
		}
	}
	return result
}
