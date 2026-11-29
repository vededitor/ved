module lspstore

pub enum LspStoreMode {
	local
	remote
}

pub fn (mode LspStoreMode) is_local() bool { return mode == .local }

pub struct RemoteLspStore implements IClone {
pub mut:
	upstream_client     bool
	upstream_project_id u64
}

pub struct ProtoClientLink implements IClone {
pub:
	project_id u64
}

pub struct SyncedServerCapabilities implements IClone {
pub mut:
	server_capabilities         ServerCapabilities
	initial_server_capabilities ?ServerCapabilities
	text_document_registrations ?map[string][]TextDocumentRegistration
}

pub struct TransportRequest implements IClone {
pub mut:
	id          u64
	buffer_id   u64
	server_id   u64
	method      string
	status      ?string
	remote      bool
	complete    bool
	error       string
	deadline_ms i64
}

pub struct RequestPolicy implements IClone {
pub mut:
	early_response   ?string
	conversion_error string
	status           ?string
}

pub struct StoreSettings implements IClone {
pub mut:
	modeline_lines        int = 5
	request_timeout_ms    i64 = 120000
	semantic_token_rules  string
	semantic_tokens_mode  string
	language_reload_count u64
}

pub struct LanguageSelection implements IClone {
pub mut:
	language_name string
	loaded        bool
}

pub struct ModelineSettings implements IClone {
pub mut:
	mode   ?string
	values map[string]string
}

pub struct ShutdownTask implements IClone {
pub mut:
	id              u64
	server_id       u64
	name            string
	state           ?LanguageServerState
	request_id      u64
	deadline_ms     i64
	waiting_startup bool
	complete        bool
	reported        bool
}

pub struct RestartTask implements IClone {
pub mut:
	id           u64
	shutdown_ids []u64
	buffer_ids   []u64
	selectors    []LanguageServerSelector
	start_mode   LanguageServerStartMode
	complete     bool
}

pub struct LanguageServerSelector implements IClone {
pub mut:
	id   ?u64
	name ?string
}

pub struct VersionWait implements IClone {
pub mut:
	id             u64
	buffer_id      u64
	version        u64
	version_vector map[u64]u64
	ready          bool
}

pub struct LocalQuery implements IClone {
pub mut:
	id             u64
	buffer_id      u64
	buffer_version u64
	version_vector map[u64]u64
	server_id      ?u64
	sender_id      u64
	request_id     u64
	method         string
	payload        string
	children       []u64
	operation_id   u64
	transport_id   u64
	range          ?LspRange
	started        bool
	cancelled      bool
	complete       bool
	stop_previous  bool
	position       ?PointUtf16
}

pub struct RenameQuery implements IClone {
pub mut:
	id             u64
	requests       []u64
	servers        []u64
	index          int
	edit_operation u64
	transaction    ProjectTransaction
	complete       bool
}

// GPUI entity references become numeric host handles. Mutable source-owned state
// stays in this aggregate; calls borrow it through `mut` under V ownership mode.
pub struct LspStore implements IClone {
pub mut:
	id                                     u64
	mode                                   LspStoreMode
	local                                  LocalLspStore
	remote                                 RemoteLspStore
	last_formatting_failure                ?string
	downstream_client_connected            bool
	downstream_project_id                  u64
	nonce                                  []u8
	buffer_store_id                        u64
	worktree_store_id                      u64
	languages_registry_id                  u64
	language_server_statuses               map[u64]LanguageServerStatus
	active_entry                           ?u64
	diagnostic_summaries                   map[u64]map[string]map[u64]DiagnosticSummary
	lsp_server_capabilities                map[u64]ServerCapabilities
	lsp_server_initial_capabilities        map[u64]ServerCapabilities
	lsp_server_text_document_registrations map[u64]map[string][]TextDocumentRegistration
	lsp_data                               map[u64]BufferLspData
	buffer_reload_tasks                    map[u64]u64
	next_hint_id                           u64
	pending_requests                       map[u64]RequestOperation
	completions_by_request                 map[u64][]CompletionResponse
	resolved_completions                   map[u64][]Completion
	hint_chunks                            map[u64][]InlayChunk
	hint_resolves                          map[u64]HintResolveOperation
	transport_requests                     map[u64]TransportRequest
	request_policies                       map[string]RequestPolicy
	settings                               StoreSettings
	workspace_config_refresh_pending       bool
	workspace_config_requests              []u64
	workspace_config_servers               map[u64]u64
	rebase_nodes                           ?[]LanguageServerTreeNode
	previous_language_reload_count         u64
	language_selections                    map[u64]LanguageSelection
	open_handles                           map[u64]u64
	background_diagnostics_due_at          i64
	background_diagnostics_active_request  u64
	refresh_completions                    map[u64]RefreshCompletion
	disk_diagnostic_due_at                 map[u64]i64
	shutdown_tasks                         map[u64]ShutdownTask
	restart_tasks                          map[u64]RestartTask
	version_waits                          map[u64]VersionWait
	local_queries                          map[u64]LocalQuery
	rename_queries                         map[u64]RenameQuery
	semantic_token_rules                   string
	semantic_tokens_mode                   string
	semantic_stylizers                     map[u64]string
}

pub enum BufferStoreEventKind {
	added
	changed_file_path
	dropped
	other
}

pub struct BufferStoreEvent implements IClone {
pub mut:
	kind      BufferStoreEventKind
	buffer_id u64
	old_file  ?BufferFile
}

pub enum BufferEventKind {
	edited
	line_ending_changed
	saved
	reloaded
	settings_changed
	other
}

pub enum WorktreeStoreEventKind {
	added
	removed
	update_sent
	updated_entries
	other
}

pub struct WorktreeStoreEvent implements IClone {
pub mut:
	kind        WorktreeStoreEventKind
	worktree_id u64
	changes     []ChangedEntry
}

pub enum PathChange {
	loaded
	added
	removed
	updated
	added_or_updated
}

pub struct ChangedEntry implements IClone {
pub mut:
	path     string
	entry_id u64
	change   PathChange
}

pub enum PathEventKind {
	created
	removed
	changed
	rescan
}

pub struct PathEvent implements IClone {
pub mut:
	path string
	kind ?PathEventKind
}

pub enum WorkDoneKind {
	begin
	report
	end
}

pub struct WorkDoneProgress implements IClone {
pub mut:
	kind        WorkDoneKind
	title       ?string
	message     ?string
	cancellable ?bool
	percentage  ?int
}

pub struct ProgressParams implements IClone {
pub mut:
	token            ProgressToken
	work_done        ?WorkDoneProgress
	workspace_report ?WorkspaceDiagnosticReport
}

pub struct ProtoLanguageServer implements IClone {
pub mut:
	id            u64
	name          string
	worktree_id   ?u64
	language_name ?string
}
