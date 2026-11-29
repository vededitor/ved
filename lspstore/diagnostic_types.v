module lspstore

// Source-local diagnostic ownership. Every collected diagnostic owns its strings,
// related locations, and payload; snapshots are borrowed during conversion.
pub enum DiagnosticSeverity {
	error
	warning
	information
	hint
}

pub enum DiagnosticSourceKind {
	other
	pushed
	pulled
}

pub struct Diagnostic implements IClone {
pub mut:
	source           ?string
	source_kind      DiagnosticSourceKind
	code             ?string
	code_is_number   bool
	code_description ?string
	severity         DiagnosticSeverity
	message          string
	markdown         ?string
	group_id         u64
	is_primary       bool
	is_disk_based    bool
	is_unnecessary   bool
	underline        bool = true
	data             ?string
	registration_id  ?string
}

pub struct DiagnosticRelatedInformation implements IClone {
pub mut:
	uri              string
	range            LspRange
	message          string
	adapter_markdown ?string
}

pub struct DiagnosticEntry implements IClone {
pub mut:
	range               LspRange
	diagnostic          Diagnostic
	related_information []RelatedInformation
}

pub struct LspDiagnostic implements IClone {
pub mut:
	range            LspRange
	severity         ?DiagnosticSeverity
	code             ?string
	code_is_number   bool
	code_description ?string
	source           ?string
	message          string
	markup_kind      string
	// Adapter interpretation belongs to the external language adapter; its
	// result is supplied here so conversion does not guess markdown or styling.
	adapter_markdown    ?string
	adapter_underline   bool = true
	data                ?string
	tags                []int
	related_information []DiagnosticRelatedInformation
}

pub struct PublishDiagnosticsParams implements IClone {
pub mut:
	uri         string
	version     ?int
	diagnostics []LspDiagnostic
}

pub struct DocumentDiagnostics implements IClone {
pub mut:
	diagnostics       []DiagnosticEntry
	document_abs_path string
	version           ?int
}

pub struct DocumentDiagnosticsUpdate implements IClone {
pub mut:
	diagnostics        DocumentDiagnostics
	result_id          ?string
	registration_id    ?string
	server_id          u64
	disk_based_sources []string
}

pub struct LspDiagnosticsUpdate implements IClone {
pub mut:
	diagnostics        PublishDiagnosticsParams
	result_id          ?string
	registration_id    ?string
	server_id          u64
	disk_based_sources []string
}

pub struct ServerDiagnostics implements IClone {
pub mut:
	server_id   u64
	diagnostics []DiagnosticEntry
}

pub struct DiagnosticSummary implements IClone {
pub mut:
	error_count   u32
	warning_count u32
}

pub struct ProtoDiagnosticSummary implements IClone {
pub mut:
	path               string
	language_server_id u64
	error_count        u32
	warning_count      u32
}

pub struct PathDiagnosticSummary implements IClone {
pub mut:
	path      ProjectPath
	server_id u64
	summary   DiagnosticSummary
}

pub enum DiagnosticRetentionKind {
	none
	non_pulled
	other_registration
	workspace_report
	pushed_adapter
}

pub struct DiagnosticRetention implements IClone {
pub mut:
	kind               DiagnosticRetentionKind
	registration_id    ?string
	unchanged_uris     map[string]bool
	retained_group_ids map[u64]bool
}

pub fn (retention &DiagnosticRetention) retain(uri string, diagnostic &Diagnostic) bool {
	return match retention.kind {
		.none { false }
		.non_pulled { diagnostic.source_kind != .pulled }
		.other_registration {
			diagnostic.source_kind != .pulled || optional_token_key(diagnostic.registration_id) != optional_token_key(retention.registration_id)
		}
		.workspace_report {
			diagnostic.source_kind != .pulled || optional_token_key(diagnostic.registration_id) != optional_token_key(retention.registration_id) || uri in retention.unchanged_uris
		}
		.pushed_adapter {
			diagnostic.source_kind == .pulled || diagnostic.group_id in retention.retained_group_ids
		}
	}
}

pub struct WorkspaceDocumentReport implements IClone {
pub mut:
	uri         string
	version     ?int
	unchanged   bool
	result_id   ?string
	diagnostics []LspDiagnostic
}

pub struct WorkspaceDiagnosticReport implements IClone {
pub mut:
	items []WorkspaceDocumentReport
}

pub enum WorkspaceRefreshPhase {
	idle
	backoff
	requesting
	repull
	closed
}

pub struct WorkspaceRefreshTask implements IClone {
pub mut:
	id                    u64
	server_id             u64
	registration_id       ?string
	identifier            ?string
	current_request_token ?string
	phase                 WorkspaceRefreshPhase
	refresh_queue         []u64
	waiters               []u64
	queued_waiters        []u64
	request_id            u64
	due_at                i64
	last_progress_at      i64
	attempts              int
	requests              u64
	timeout_ms            i64
	refresh_requested     bool
}

pub enum WorkspacePullOutcome {
	success
	timeout
	connection_reset
	cancelled_retrigger
	denied
	failure
}

pub struct RefreshCompletion implements IClone {
pub mut:
	id       u64
	children []u64
	complete bool
	success  bool = true
}

pub struct LspBufferSnapshot implements IClone {
pub mut:
	version  int
	snapshot BufferSnapshot
}

pub struct BufferSnapshot implements IClone {
pub mut:
	version        u64
	version_vector map[u64]u64
	syntax_runs    []LabelRun
	text           string
	line_ending    string = '\n'
}
