module lspstore

import json2
import sync.stdatomic

pub const server_launching_before_shutdown_timeout_ms = i64(5000)
pub const server_progress_throttle_timeout_ms = i64(100)
pub const workspace_diagnostics_token_start = 'id:'
pub const workspace_diagnostics_repull_delay_ms = i64(2000)
pub const cross_buffer_diagnostics_pull_delay_ms = i64(100)
pub const document_diagnostics_retrigger_limit = 3
pub const document_diagnostics_retrigger_delay_ms = i64(100)
pub const server_download_timeout_ms = i64(10000)

__global wire_refresh_sequence = u64(1)

// Refresh messages carry a monotonic id for backwards compatibility only: older peers
// use it to order refreshes, while current ones re-mark pending refreshes on arrival.
// The envelope's own message id cannot be used, as old peers compare the payload field.
pub fn next_wire_refresh_request_id() u64 {
	return stdatomic.add_u64(&wire_refresh_sequence, 1) - 1
}

pub enum ProgressTokenKind {
	number
	text
}

pub struct ProgressToken implements IClone {
pub mut:
	kind   ProgressTokenKind
	number int
	text   string
}

pub struct ProtoProgressToken implements IClone {
pub mut:
	value ?ProgressToken
}

pub fn (token &ProgressToken) str() string {
	return if token.kind == .number { token.number.str() } else { token.text.clone() }
}

pub fn (token &ProgressToken) key() string {
	return if token.kind == .number { 'n:${token.number}' } else { 's:${token.text}' }
}

pub fn ProgressToken.from_lsp(value ProgressToken) ProgressToken { return value }

pub fn (token &ProgressToken) to_lsp() ProgressToken { return token.clone() }

pub fn ProgressToken.from_proto(value ProtoProgressToken) ?ProgressToken {
	return value.value
}

pub fn (token &ProgressToken) to_proto() ProtoProgressToken {
	return ProtoProgressToken{ value: token.clone() }
}

pub enum FormatTrigger {
	save
	manual
}

pub fn FormatTrigger.from_proto(value int) FormatTrigger {
	return if value == 1 { .manual } else { .save }
}

pub enum LanguageServerStartMode {
	automatic
	explicit
}

pub struct BinarySettings implements IClone {
pub mut:
	path                  ?string
	arguments             ?[]string
	env                   ?map[string]string
	ignore_system_version ?bool
}

pub struct LspSettings implements IClone {
pub mut:
	binary                 ?BinarySettings
	initialization_options ?string
	settings               ?string
	pre_release            bool
}

// Settings that affect language server identity. Dynamic workspace configuration is
// deliberately outside this value: it can change without restarting the server.
pub struct LanguageServerSeedSettings implements IClone {
pub mut:
	binary                 ?BinarySettings
	initialization_options ?string
}

pub struct LanguageServerSeed implements IClone {
pub mut:
	worktree_id u64
	name        string
	toolchain   ?string
	settings    LanguageServerSeedSettings
}

pub fn (seed &LanguageServerSeed) key() string {
	mut canonical := seed.clone()
	if initialization := canonical.settings.initialization_options {
		canonical.settings.initialization_options = canonical_json_string(initialization.clone()) or { initialization.clone() }
	}
	return canonical_json_string(json2.encode(canonical)) or { json2.encode(seed) }
}

pub struct UnifiedLanguageServer implements IClone {
pub mut:
	id            u64
	project_roots map[string]bool
}

pub struct LanguageServerBinary implements IClone {
pub mut:
	path      string
	arguments []string
	env       ?map[string]string
}

pub enum BinaryStatusKind {
	none
	starting
	checking
	downloading
	downloaded
	failed
	stopping
	stopped
}

pub struct BinaryStatus implements IClone {
pub mut:
	kind  BinaryStatusKind
	error string
}

pub struct LanguageServerProgress implements IClone {
pub mut:
	is_disk_based_diagnostics_progress bool
	is_cancellable                     bool
	title                              ?string
	message                            ?string
	percentage                         ?int
	last_update_at                     i64
}

pub struct LanguageServerStatus implements IClone {
pub mut:
	name                           string
	language_name                  ?string
	server_version                 ?string
	server_readable_version        ?string
	pending_work                   map[string]LanguageServerProgress
	has_pending_diagnostic_updates bool
	progress_tokens                map[string]ProgressToken
	worktree                       ?u64
	binary                         ?LanguageServerBinary
	configuration                  ?string
	workspace_folders              map[string]bool
	process_id                     ?u32
}

pub enum LanguageServerStateKind {
	starting
	running
}

pub struct LanguageServerState implements IClone {
pub mut:
	kind    LanguageServerStateKind
	startup u64
	// List of language servers that will be added to the workspace once its initialization completes.
	pending_workspace_folders                  map[string]bool
	adapter                                    CachedLspAdapter
	server                                     LanguageServer
	simulate_disk_based_diagnostics_completion ?u64
	workspace_diagnostics_refresh_tasks        map[string]WorkspaceRefreshTask
}

pub fn (state &LanguageServerState) str() string {
	return if state.kind == .starting {
		'LanguageServerState::Starting'
	} else {
		'LanguageServerState::Running'
	}
}

pub fn (mut state LanguageServerState) add_workspace_folder(uri string, mut cx LspContext) {
	if state.kind == .starting {
		state.pending_workspace_folders[uri] = true
	} else {
		state.server.workspace_folders[uri.clone()] = true
		cx.servers[state.server.id] = state.server.clone()
		cx.emit('lsp.add_workspace_folder', state.server.id, {
			'uri': uri
		})
	}
}

pub fn (mut state LanguageServerState) remove_workspace_folder(uri string, mut cx LspContext) {
	if state.kind == .starting {
		state.pending_workspace_folders.delete(uri)
	} else {
		state.server.workspace_folders.delete(uri)
		cx.servers[state.server.id] = state.server.clone()
		cx.emit('lsp.remove_workspace_folder', state.server.id, {
			'uri': uri
		})
	}
}

pub enum LanguageServerLogKind {
	log
	trace
	rpc
}

pub struct LanguageServerLogType implements IClone {
pub mut:
	kind          LanguageServerLogKind
	message_type  int = 4
	verbose_info  ?string
	received      bool
	elapsed_nanos ?u64
}

pub struct ProtoLanguageServerLogType implements IClone {
pub mut:
	kind          LanguageServerLogKind
	level         int
	verbose_info  ?string
	rpc_kind      int
	elapsed_nanos ?u64
}

pub fn (log_type &LanguageServerLogType) to_proto() ProtoLanguageServerLogType {
	if log_type.kind == .log && log_type.message_type !in [1, 2, 3, 4] {
		eprintln('Unknown lsp log message type: ${log_type.message_type}')
	}
	return match log_type.kind {
		.log {
			ProtoLanguageServerLogType{
				kind:  .log
				level: match log_type.message_type {
					1 { 0 }
					2 { 1 }
					3 { 2 }
					else { 3 }
				}
			}
		}
		.trace { ProtoLanguageServerLogType{ kind: .trace, verbose_info: log_type.verbose_info } }
		.rpc {
			ProtoLanguageServerLogType{ kind: .rpc, rpc_kind: if log_type.received { 0 } else { 1 }, elapsed_nanos: log_type.elapsed_nanos }
		}
	}
}

pub fn LanguageServerLogType.from_proto(value ProtoLanguageServerLogType) LanguageServerLogType {
	return match value.kind {
		.log {
			LanguageServerLogType{
				kind:         .log
				message_type: match value.level {
					0 { 1 }
					1 { 2 }
					2 { 3 }
					else { 4 }
				}
			}
		}
		.trace { LanguageServerLogType{ kind: .trace, verbose_info: value.verbose_info } }
		.rpc {
			LanguageServerLogType{ kind: .rpc, received: value.rpc_kind != 1, elapsed_nanos: value.elapsed_nanos }
		}
	}
}

pub fn optional_token_key(value ?string) string {
	if text := value { return '1${text}' }
	return '0'
}

pub fn token_from_key(key string) ?string {
	if key.starts_with('1') { return key[1..].clone() }
	return none
}

pub struct LanguageServer implements IClone {
pub mut:
	id                     u64
	name                   string
	worktree_id            u64
	language_name          string
	capabilities           ServerCapabilities
	binary                 LanguageServerBinary
	workspace_folders      map[string]bool
	configuration          string
	initialization_options ?string
	initialized            bool
	request_timeout_ms     i64 = 120000
	protocol_handlers      []string
	version                ?string
	readable_version       ?string
	process_id             ?u32
	shutdown_requested     bool
}

pub fn (server &LanguageServer) server_id() u64 { return server.id }
