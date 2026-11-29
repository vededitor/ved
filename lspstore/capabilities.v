module lspstore

pub fn remote_text_document_capabilities_match(initial ?ServerCapabilities, merged ?ServerCapabilities, registrations ?[]TextDocumentRegistration, context ?DocumentSelectorContext, method string) bool {
	if initial_capabilities := initial {
		if initial_capabilities.supports(method) { return true }
		entries := registrations or { return false }
		for registration in entries {
			if selector_context := context {
				if !document_selector_matches(registration.document_selector, selector_context) {
					continue
				}
			}
			if registration.server_capabilities.supports(method) { return true }
		}
		return false
	}
	capabilities := merged or { return false }
	return capabilities.supports(method)
}

pub fn dynamic_text_document_registration_allows_buffer(registration &TextDocumentRegistration, buffer &Buffer, adapter &CachedLspAdapter, cx &LspContext) bool {
	return document_selector_matches(registration.document_selector, document_selector_context_for_buffer(buffer, adapter, cx))
}

pub fn text_document_registration_method(method string) string {
	return match method {
		'textDocument/prepareRename' { 'textDocument/rename' }
		'textDocument/semanticTokens/full', 'textDocument/semanticTokens/full/delta',
		'textDocument/semanticTokens/range' {
			'textDocument/semanticTokens'
		}
		else { method.clone() }
	}
}

pub fn text_document_capabilities_for_buffer(local &LocalLspStore, method string, buffer &Buffer, adapter &CachedLspAdapter, server &LanguageServer, cx &LspContext) []AdapterServerCapabilities {
	mut output := []AdapterServerCapabilities{}
	kinds := adapter.code_action_kinds or { []string{} }
	if capabilities := local.initial_server_capabilities[server.id] {
		output << AdapterServerCapabilities{ server_capabilities: capabilities, code_action_kinds: kinds.clone() }
	}
	if registrations := local.language_server_dynamic_registrations[server.id] {
		for registration in registrations.text_documents[text_document_registration_method(method)] {
			if dynamic_text_document_registration_allows_buffer(registration, buffer, adapter, cx) {
				output << AdapterServerCapabilities{ server_capabilities: registration.server_capabilities.clone(), code_action_kinds: kinds.clone() }
			}
		}
	}
	return output
}

pub fn applicable_lsp_command_capabilities_for_buffer(local &LocalLspStore, method string, buffer &Buffer, adapter &CachedLspAdapter, server &LanguageServer, cx &LspContext) []AdapterServerCapabilities {
	mut output := []AdapterServerCapabilities{}
	for capabilities in text_document_capabilities_for_buffer(local, method, buffer, adapter, server, cx) {
		if capabilities.server_capabilities.supports(method) { output << capabilities.clone() }
	}
	return output
}

pub fn lsp_command_allowed_for_buffer(local &LocalLspStore, method string, buffer &Buffer, adapter &CachedLspAdapter, server &LanguageServer, cx &LspContext) bool {
	return applicable_lsp_command_capabilities_for_buffer(local, method, buffer, adapter, server, cx).len > 0
}

pub fn buffer_supports_lsp_formatting(local &LocalLspStore, buffer &Buffer, adapter &CachedLspAdapter, server &LanguageServer, cx &LspContext) bool {
	for capabilities in text_document_capabilities_for_buffer(local, 'textDocument/formatting', buffer, adapter, server, cx) {
		if server_capabilities_support_formatting(capabilities.server_capabilities) { return true }
	}
	return false
}

pub fn buffer_supports_lsp_range_formatting(local &LocalLspStore, buffer &Buffer, adapter &CachedLspAdapter, server &LanguageServer, cx &LspContext) bool {
	for capabilities in text_document_capabilities_for_buffer(local, 'textDocument/rangeFormatting', buffer, adapter, server, cx) {
		if server_capabilities_support_range_formatting(capabilities.server_capabilities) {
			return true
		}
	}
	return false
}

pub fn completion_trigger_characters_for_buffer(local &LocalLspStore, server_id u64, adapter &CachedLspAdapter, buffer &Buffer, cx &LspContext) []string {
	mut triggers := map[string]bool{}
	if capabilities := local.initial_server_capabilities[server_id] {
		if options := capabilities.completion_provider { extend_triggers(mut triggers, options) }
	}
	if registrations := local.language_server_dynamic_registrations[server_id] {
		for registration in registrations.text_documents['textDocument/completion'] {
			if dynamic_text_document_registration_allows_buffer(registration, buffer, adapter, cx) {
				if options := registration.server_capabilities.completion_provider {
					extend_triggers(mut triggers, options)
				}
			}
		}
	}
	mut result := triggers.keys()
	result.sort()
	return result
}

pub fn extend_triggers(mut triggers map[string]bool, options &CompletionOptions) {
	for trigger in options.trigger_characters { triggers[trigger] = true }
}

pub fn server_capabilities_support_formatting(capabilities &ServerCapabilities) bool {
	return capabilities.document_formatting_provider
}

pub fn server_capabilities_support_range_formatting(capabilities &ServerCapabilities) bool {
	return capabilities.document_range_formatting_provider
}

pub fn lsp_ranges_conflict(a &LspRange, b &LspRange) bool {
	if a.start == a.end || b.start == b.end {
		return point_cmp(a.start, b.end) <= 0 && point_cmp(b.start, a.end) <= 0
	}
	return lsp_ranges_overlap(a, b)
}

pub fn lsp_ranges_overlap(a &LspRange, b &LspRange) bool {
	return point_cmp(a.start, b.end) < 0 && point_cmp(b.start, a.end) < 0
}

pub fn save_options(capabilities &ServerCapabilities) ?SaveOptions {
	sync := capabilities.text_document_sync or { return none }
	options := sync.options or { return none }
	return options.save
}

pub fn did_save_include_text_for_buffer(local &LocalLspStore, buffer &Buffer, adapter &CachedLspAdapter, server &LanguageServer, cx &LspContext) ?bool {
	opened := server.id in local.buffers_opened_in_servers[buffer.id]
	context := document_selector_context_for_buffer(buffer, adapter, cx)
	mut chosen := ?SaveOptions(none)
	if registrations := local.language_server_dynamic_registrations[server.id] {
		entries := registrations.text_documents['textDocument/didSave']
		for i := entries.len - 1; i >= 0; i-- {
			registration := entries[i]
			matches := if registration.document_selector != none {
				document_selector_matches(registration.document_selector, context)
			} else {
				opened
			}
			if matches {
				if options := save_options(registration.server_capabilities) {
					chosen = options
					break
				}
			}
		}
	}
	mut options := SaveOptions{}
	if registered := chosen {
		options = registered
	} else if opened {
		capabilities := local.initial_server_capabilities[server.id] or { return none }
		options = save_options(capabilities) or { return none }
	} else {
		return none
	}
	if !options.supported { return none }
	return options.include_text
}

pub fn text_document_sync_kind_for_buffer(local &LocalLspStore, buffer &Buffer, adapter &CachedLspAdapter, server &LanguageServer, cx &LspContext) ?int {
	capabilities := text_document_capabilities_for_buffer(local, 'textDocument/didChange', buffer, adapter, server, cx)
	for i := capabilities.len - 1; i >= 0; i-- {
		if sync := capabilities[i].server_capabilities.text_document_sync {
			if kind := sync.kind { return kind }
			if options := sync.options {
				if change := options.change { return change }
			}
		}
	}
	return none
}
