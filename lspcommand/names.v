// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

pub fn (command &Command) display_name() string {
	return match command.kind {
		.prepare_call_hierarchy { 'Prepare call hierarchy' }
		.incoming_calls { 'Get incoming calls' }
		.outgoing_calls { 'Get outgoing calls' }
		.prepare_rename { 'Prepare rename' }
		.rename { 'Rename' }
		.definitions { 'Get definition' }
		.edit_prediction_definitions { 'Get edit prediction definition' }
		.declarations { 'Get declaration' }
		.implementations { 'Get implementation' }
		.type_definitions { 'Get type definition' }
		.edit_prediction_type_definitions { 'Get edit prediction type definition' }
		.references { 'Find all references' }
		.document_highlights { 'Get document highlights' }
		.document_symbols { 'Get document symbols' }
		.signature_help { 'Get signature help' }
		.hover { 'Get hover' }
		.completions { 'Get completion' }
		.code_actions { 'Get code actions' }
		.on_type_formatting { 'Formatting on typing' }
		.inlay_hints { 'Inlay hints' }
		.semantic_tokens_full { 'Semantic tokens full' }
		.semantic_tokens_delta { 'Semantic tokens delta' }
		.code_lens { 'Code Lens' }
		.linked_editing_ranges { 'Linked editing range' }
		.document_diagnostics { 'Get diagnostics' }
		.document_color { 'Document color' }
		.folding_ranges { 'Folding ranges' }
		.document_links { 'Document links' }
	}
}

pub fn (command &Command) method() string {
	return match command.kind {
		.prepare_call_hierarchy { 'textDocument/prepareCallHierarchy' }
		.incoming_calls { 'callHierarchy/incomingCalls' }
		.outgoing_calls { 'callHierarchy/outgoingCalls' }
		.prepare_rename { 'textDocument/prepareRename' }
		.rename { 'textDocument/rename' }
		.definitions { 'textDocument/definition' }
		.edit_prediction_definitions { 'textDocument/definition' }
		.declarations { 'textDocument/declaration' }
		.implementations { 'textDocument/implementation' }
		.type_definitions { 'textDocument/typeDefinition' }
		.edit_prediction_type_definitions { 'textDocument/typeDefinition' }
		.references { 'textDocument/references' }
		.document_highlights { 'textDocument/documentHighlight' }
		.document_symbols { 'textDocument/documentSymbol' }
		.signature_help { 'textDocument/signatureHelp' }
		.hover { 'textDocument/hover' }
		.completions { 'textDocument/completion' }
		.code_actions { 'textDocument/codeAction' }
		.on_type_formatting { 'textDocument/onTypeFormatting' }
		.inlay_hints { 'textDocument/inlayHint' }
		.semantic_tokens_full { 'textDocument/semanticTokens/full' }
		.semantic_tokens_delta { 'textDocument/semanticTokens/full/delta' }
		.code_lens { 'textDocument/codeLens' }
		.linked_editing_ranges { 'textDocument/linkedEditingRange' }
		.document_diagnostics { 'textDocument/diagnostic' }
		.document_color { 'textDocument/documentColor' }
		.folding_ranges { 'textDocument/foldingRange' }
		.document_links { 'textDocument/documentLink' }
	}
}
