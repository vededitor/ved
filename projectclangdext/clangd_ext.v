// Port of crates/project/src/lsp_store/clangd_ext.rs (rank 1378).
module projectclangdext

pub const clangd_server_name = 'clangd'
pub const inactive_region_message = 'inactive region'
pub const inactive_diagnostic_severity = 3
pub const inactive_regions_method = 'textDocument/inactiveRegions'

pub struct Position {
pub:
	line u32
	character u32
}

pub struct Range {
pub:
	start Position
	end Position
}

pub struct TextDocument {
pub:
	uri string
	version ?int
}

pub struct InactiveRegionsParams {
pub:
	text_document TextDocument @[json: 'textDocument']
	regions []Range
}

// InactiveRegions is a clangd extension that marks regions of inactive code.
pub struct InactiveRegions {}

pub struct Diagnostic {
pub:
	is_unnecessary bool
	severity int
	message string
	source ?string
}

pub struct LspDiagnostic {
pub:
	range Range
	severity ?int
	message string
	source ?string
	tags []int
}

pub fn is_inactive_region(diag &Diagnostic) bool {
	if !diag.is_unnecessary || diag.severity != inactive_diagnostic_severity || diag.message != inactive_region_message {
		return false
	}
	if source := diag.source { return source == clangd_server_name }
	return false
}

pub fn is_lsp_inactive_region(diag &LspDiagnostic) bool {
	severity := diag.severity or { return false }
	if severity != inactive_diagnostic_severity || diag.message != inactive_region_message { return false }
	if source := diag.source { return source == clangd_server_name }
	return false
}

pub struct DocumentDiagnosticsUpdate {
pub:
	server_id u64
	uri string
	version ?int
	diagnostics []LspDiagnostic
	disk_based_sources []string
	result_id ?string
	registration_id ?u64
}

pub enum DiagnosticSourceKind {
	pushed
}

// Host owns the cached adapter, language server, and store. Registrations
// carry weak store IDs; each notification resolves the store before merging.
pub interface ClangdHost {
mut:
	register_notification(server_id u64, method &string, weak_store_id u64, adapter_id u64)
	upgrade_store(weak_store_id u64) ?u64
	disk_based_diagnostic_sources(adapter_id u64) []string
	merge_lsp_diagnostics(store_id u64, source DiagnosticSourceKind, update DocumentDiagnosticsUpdate, keep fn (&Diagnostic) bool) !
	log_error(message string)
}

pub fn register_notifications(weak_store_id u64, server_name &string, server_id u64, adapter_id u64, mut host ClangdHost) {
	if *server_name != clangd_server_name { return }
	host.register_notification(server_id, inactive_regions_method, weak_store_id, adapter_id)
}

fn keep_existing(diag &Diagnostic) bool {
	return !is_inactive_region(diag)
}

pub fn on_inactive_regions(weak_store_id u64, server_id u64, adapter_id u64, params InactiveRegionsParams, mut host ClangdHost) {
	store_id := host.upgrade_store(weak_store_id) or { return }
	mut diagnostics := []LspDiagnostic{cap: params.regions.len}
	for region in params.regions {
		diagnostics << LspDiagnostic{range: region, severity: inactive_diagnostic_severity, source: clangd_server_name, message: inactive_region_message, tags: [1]}
	}
	update := DocumentDiagnosticsUpdate{
		server_id: server_id
		uri: params.text_document.uri.clone()
		version: params.text_document.version
		diagnostics: diagnostics
		disk_based_sources: host.disk_based_diagnostic_sources(adapter_id)
	}
	host.merge_lsp_diagnostics(store_id, .pushed, update, keep_existing) or {
		host.log_error(err.msg())
	}
}
