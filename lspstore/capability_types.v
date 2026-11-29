module lspstore

pub struct CompletionOptions implements IClone {
pub mut:
	trigger_characters    []string
	all_commit_characters []string
	resolve_provider      bool
}

pub struct CodeActionOptions implements IClone {
pub mut:
	code_action_kinds []string
	resolve_provider  bool
}

pub struct DiagnosticOptions implements IClone {
pub mut:
	identifier              ?string
	inter_file_dependencies bool
	workspace_diagnostics   bool
	registration_id         ?string
}

pub struct TextDocumentSyncOptions implements IClone {
pub mut:
	open_close           bool
	change               ?int
	will_save            bool
	will_save_wait_until bool
	save                 ?SaveOptions
}

pub struct SaveOptions implements IClone {
pub mut:
	supported    bool = true
	include_text bool
}

pub struct TextDocumentSyncCapability implements IClone {
pub mut:
	kind    ?int
	options ?TextDocumentSyncOptions
}

// Boolean providers represent either true or the presence of an LSP options
// object. Options whose contents affect this source remain typed below.
pub struct ServerCapabilities implements IClone {
pub mut:
	// Canonical LSP JSON retained at the external lsp crate boundary. Fields
	// outside this source's typed snapshot, including nested options, round-trip.
	raw_json                               string
	methods                                map[string]bool
	document_formatting_provider           bool
	document_range_formatting_provider     bool
	document_on_type_formatting_provider   bool
	on_type_trigger_characters             []string
	code_action_provider                   bool
	code_action_options                    ?CodeActionOptions
	completion_provider                    ?CompletionOptions
	hover_provider                         bool
	definition_provider                    bool
	declaration_provider                   bool
	type_definition_provider               bool
	implementation_provider                bool
	references_provider                    bool
	rename_provider                        bool
	prepare_rename_provider                bool
	document_highlight_provider            bool
	document_symbol_provider               bool
	workspace_symbol_provider              bool
	call_hierarchy_provider                bool
	linked_editing_range_provider          bool
	inlay_hint_provider                    bool
	inlay_hint_resolve_provider            bool
	code_lens_provider                     bool
	code_lens_resolve_provider             bool
	color_provider                         bool
	folding_range_provider                 bool
	document_link_provider                 bool
	document_link_resolve_provider         bool
	semantic_tokens_provider               bool
	semantic_tokens_full                   bool
	semantic_tokens_delta                  bool
	semantic_tokens_range                  bool
	semantic_token_types                   []string
	semantic_token_modifiers               []string
	diagnostic_provider                    ?DiagnosticOptions
	signature_help_provider                bool
	execute_command_provider               []string
	text_document_sync                     ?TextDocumentSyncCapability
	workspace_folders_supported            bool
	workspace_folders_change_notifications bool
	did_rename_files                       ?[]RenameRegistrationFilter
	will_rename_files                      ?[]RenameRegistrationFilter
	experimental                           string
}

pub fn (capabilities &ServerCapabilities) supports(method string) bool {
	if enabled := capabilities.methods[method] { return enabled }
	return match text_document_registration_method(method) {
		'textDocument/formatting' { capabilities.document_formatting_provider }
		'textDocument/rangeFormatting' { capabilities.document_range_formatting_provider }
		'textDocument/onTypeFormatting' { capabilities.document_on_type_formatting_provider }
		'textDocument/codeAction' {
			capabilities.code_action_provider || capabilities.code_action_options != none
		}
		'textDocument/completion' { capabilities.completion_provider != none }
		'textDocument/hover' { capabilities.hover_provider }
		'textDocument/definition' { capabilities.definition_provider }
		'textDocument/declaration' { capabilities.declaration_provider }
		'textDocument/typeDefinition' { capabilities.type_definition_provider }
		'textDocument/implementation' { capabilities.implementation_provider }
		'textDocument/references' { capabilities.references_provider }
		'textDocument/rename' { capabilities.rename_provider }
		'textDocument/documentHighlight' { capabilities.document_highlight_provider }
		'textDocument/documentSymbol' { capabilities.document_symbol_provider }
		'workspace/symbol' { capabilities.workspace_symbol_provider }
		'textDocument/prepareCallHierarchy' { capabilities.call_hierarchy_provider }
		'callHierarchy/incomingCalls', 'callHierarchy/outgoingCalls' {
			capabilities.call_hierarchy_provider
		}
		'textDocument/linkedEditingRange' { capabilities.linked_editing_range_provider }
		'textDocument/inlayHint' { capabilities.inlay_hint_provider }
		'inlayHint/resolve' { capabilities.inlay_hint_resolve_provider }
		'textDocument/codeLens' { capabilities.code_lens_provider }
		'codeLens/resolve' { capabilities.code_lens_resolve_provider }
		'textDocument/documentColor', 'textDocument/colorPresentation' {
			capabilities.color_provider
		}
		'textDocument/foldingRange' { capabilities.folding_range_provider }
		'textDocument/documentLink' { capabilities.document_link_provider }
		'documentLink/resolve' { capabilities.document_link_resolve_provider }
		'textDocument/semanticTokens' { capabilities.semantic_tokens_provider }
		'textDocument/diagnostic', 'workspace/diagnostic' {
			capabilities.diagnostic_provider != none
		}
		'textDocument/signatureHelp' { capabilities.signature_help_provider }
		'workspace/executeCommand' { capabilities.execute_command_provider.len > 0 }
		else { false }
	}
}

pub struct AdapterServerCapabilities implements IClone {
pub mut:
	server_capabilities ServerCapabilities
	code_action_kinds   []string
}

pub struct TextDocumentRegistration implements IClone {
pub mut:
	id                  string
	method              string
	document_selector   ?CompiledDocumentSelector
	server_capabilities ServerCapabilities
}

pub struct DynamicRegistrations implements IClone {
pub mut:
	text_documents           map[string][]TextDocumentRegistration
	did_change_watched_files map[string][]FileSystemWatcher
	workspace_diagnostics    map[string]DiagnosticOptions
	will_rename_files        map[string][]RenameRegistrationFilter
}
