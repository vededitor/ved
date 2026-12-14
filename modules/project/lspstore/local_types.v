module lspstore

pub struct LocalLspStore implements IClone {
pub mut:
	background_executor_id                   u64
	server_download_dirs                     map[string]string
	pull_diagnostics_enabled                 bool = true
	semantic_tokens_tree_sitter              map[string]bool
	owner_id                                 u64
	worktree_store                           u64
	toolchain_store                          u64
	http_client_id                           u64
	environment_id                           u64
	fs_id                                    u64
	languages_id                             u64
	yarn_id                                  u64
	prettier_store_id                        u64
	language_server_ids                      map[string]UnifiedLanguageServer
	language_server_seeds                    map[string]LanguageServerSeed
	language_servers                         map[u64]LanguageServerState
	buffers_being_formatted                  map[u64]bool
	last_workspace_edits_by_language_server  map[u64]ProjectTransaction
	language_server_watched_paths            map[u64]LanguageServerWatchedPaths
	watched_manifest_filenames               map[string]bool
	language_server_paths_watched_for_rename map[u64]RenamePathsWatchedForServer
	language_server_dynamic_registrations    map[u64]DynamicRegistrations
	initial_server_capabilities              map[u64]ServerCapabilities
	supplementary_language_servers           map[u64]LanguageServer
	next_diagnostic_group_id                 u64
	diagnostics                              map[u64]map[string][]ServerDiagnostics
	// buffer_id -> server_id -> chronological snapshots
	buffer_snapshots                      map[u64]map[u64][]LspBufferSnapshot
	registered_buffers                    map[u64]int
	buffers_opened_in_servers             map[u64]map[u64]bool
	buffer_pull_diagnostics_result_ids    map[u64]map[string]map[string]string
	workspace_pull_diagnostics_result_ids map[u64]map[string]map[string]string
	restricted_worktrees_tasks            map[u64]bool
	auto_start_language_servers           bool = true
	language_server_start_overrides       map[string]bool
	language_server_restart_tasks         []u64
	buffers_to_refresh_hash_set           map[u64]bool
	buffers_to_refresh_queue              []u64
	background_diagnostics_worker         u64
	lsp_tree                              []LanguageServerTreeNode
	server_delegates                      map[u64]LocalLspAdapterDelegate
	incoming_operations                   map[u64]IncomingLspOperation
	adapters                              map[string]CachedLspAdapter
	settings_by_worktree                  map[u64]map[string]LspSettings
	startup_operations                    map[u64]ServerStartupOperation
	binary_operations                     map[u64]ServerBinaryOperation
	configuration_operations              map[u64]AdapterConfigurationOperation
	workspace_edit_operations             map[u64]WorkspaceEditOperation
	code_action_operations                map[u64]ServerCodeActionOperation
	shutdown_operations                   map[u64]ServerShutdownOperation
	max_buffer_line_length                int = 10000
}

// The source LanguageServerTree belongs to another module. Its explicit node snapshot
// preserves identity, supported languages, and launch dispositions at that boundary.
pub struct LanguageServerTreeNode implements IClone {
pub mut:
	worktree_id u64
	path        string
	languages   []string
	server_id   ?u64
	server_name string
	disposition LaunchDisposition
}

pub struct LaunchDisposition implements IClone {
pub mut:
	worktree_id u64
	path        string
	server_name string
	settings    LspSettings
	toolchain   ?string
}

pub struct ServerAndAdapter implements IClone {
pub mut:
	server  LanguageServer
	adapter CachedLspAdapter
}

pub struct BufferFile implements IClone {
pub mut:
	worktree_id u64
	path        string
	abs_path    string
	is_local    bool = true
	path_style  PathStyle
	deleted     bool
	private     bool
}

pub enum ServerStartupStage {
	waiting_binary
	waiting_process
	waiting_configuration
	waiting_initialization_options
	waiting_initialize
	waiting_did_change_configuration
	complete
	failed
}

pub struct ServerStartupOperation implements IClone {
pub mut:
	id                         u64
	server_id                  u64
	stage                      ServerStartupStage
	request_id                 u64
	binary_operation_id        u64
	configuration_operation_id u64
	adapter                    CachedLspAdapter
	delegate                   LocalLspAdapterDelegate
	seed                       LanguageServerSeed
	settings                   LspSettings
	language_name              string
	worktree_abs_path          string
	binary                     LanguageServerBinary
	configuration              string
	initialization_options     ?string
	stderr_capture             string
	error                      string
	shutdown_requested         bool
	result                     ?LanguageServer
}

pub enum ServerBinaryStage {
	waiting_trust
	waiting_shell_env
	waiting_command
	waiting_download
	waiting_merged_env
	complete
	failed
}

pub struct ServerBinaryOperation implements IClone {
pub mut:
	id                    u64
	stage                 ServerBinaryStage
	request_id            u64
	worktree_id           u64
	worktree_abs_path     string
	adapter               CachedLspAdapter
	delegate              LocalLspAdapterDelegate
	settings              LspSettings
	toolchain             ?string
	allow_binary_download bool
	allow_path_lookup     bool
	pre_release           bool
	trust_gated           bool
	binary                ?LanguageServerBinary
	existing_binary       ?LanguageServerBinary
	existing_error        string
	download_request_id   u64
	download_deadline_ms  i64
	error                 string
}

pub struct ServerBinaryLookupResult implements IClone {
pub mut:
	binary              ?LanguageServerBinary
	error               string
	download_request_id ?u64
}

pub struct ServerShutdownOperation implements IClone {
pub mut:
	id           u64
	server_state LanguageServerState
	request_id   u64
	complete     bool
}

pub enum WorkspaceChangeKind {
	edit
	create
	rename
	delete
}

pub struct WorkspaceTextEdit implements IClone {
pub mut:
	edit            TextEdit
	is_snippet      bool
	parsed_snippet  ?ParsedWorkspaceSnippet
	snippet_invalid bool
}

pub struct WorkspaceDocumentChange implements IClone {
pub mut:
	kind                 WorkspaceChangeKind
	uri                  string
	new_uri              string
	version              ?int
	edits                []WorkspaceTextEdit
	overwrite            bool
	ignore_if_exists     bool
	recursive            bool
	ignore_if_not_exists bool
}

pub struct WorkspaceEdit implements IClone {
pub mut:
	document_changes ?[]WorkspaceDocumentChange
	changes          ?map[string][]TextEdit
}

pub enum WorkspaceEditStage {
	next_operation
	waiting_parent
	waiting_resource
	waiting_save
	waiting_refresh
	waiting_buffer
	waiting_snippet
	complete
	failed
}

pub struct WorkspaceEditOperation implements IClone {
pub mut:
	id               u64
	server_id        u64
	push_to_history  bool
	operations       []WorkspaceDocumentChange
	index            int
	stage            WorkspaceEditStage
	request_id       u64
	transaction      ProjectTransaction
	active_buffer_id u64
	open_request_id  u64
	active_entry     ?u64
	snippet_index    int
	error            string
}

pub struct ApplyWorkspaceEditResponse implements IClone {
pub mut:
	applied        bool
	failed_change  ?int
	failure_reason ?string
}

pub enum ServerCodeActionStage {
	resolve
	edit
	command
	complete
	failed
}

pub struct ServerCodeActionOperation implements IClone {
pub mut:
	id                u64
	server_id         u64
	buffer_id         u64
	actions           []CodeAction
	index             int
	stage             ServerCodeActionStage
	push_to_history   bool
	can_resolve       bool
	request_id        u64
	workspace_edit_id u64
	transaction       ProjectTransaction
	error             string
}

pub struct FileSystemWatcher implements IClone {
pub mut:
	pattern  string
	base_uri ?string
	kind     int = 7
}

pub struct WatcherWorktreePath implements IClone {
pub mut:
	worktree_id    u64
	literal_prefix string
	pattern        string
}

pub struct ParsedWorkspaceSnippet implements IClone {
pub mut:
	text     string
	tabstops string
}
