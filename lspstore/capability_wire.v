module lspstore

import json2

// json2.Any decodes numbers through f64. Preserve their exact token instead so
// capabilities owned by external modules also retain large numeric IDs. Using
// the public scanner keeps JSON lexical validation in json2 and treats `_type`
// like any other object key, not a V sum-type discriminator.
struct CapabilityWireNumber implements IClone {
	token string
}

type CapabilityWireValue = []CapabilityWireValue
	| bool
	| CapabilityWireNumber
	| int
	| map[string]CapabilityWireValue
	| string
	| json2.Null

fn (value CapabilityWireValue) json_str() string {
	match value {
		[]CapabilityWireValue {
			mut entries := []string{}
			for entry in value { entries << entry.json_str() }
			return '[' + entries.join(',') + ']'
		}
		map[string]CapabilityWireValue {
			mut entries := []string{}
			for key, entry in value {
				entries << json2.encode(key.clone()) + ':' + entry.json_str()
			}
			return '{' + entries.join(',') + '}'
		}
		CapabilityWireNumber { return value.token.clone() }
		string { return json2.encode(value.clone()) }
		bool { return value.str() }
		int { return value.str() }
		json2.Null { return 'null' }
	}
}

fn decode_capability_wire_value(encoded string) !CapabilityWireValue {
	mut scanner := json2.new_scanner(encoded)
	first := scanner.next()!
	result := parse_capability_wire_value(mut scanner, first, 0)!
	if scanner.next()!.kind != .eof { return error('unexpected trailing capability JSON value') }
	return result
}

fn decode_capability_wire_object(encoded string) !map[string]CapabilityWireValue {
	value := decode_capability_wire_value(encoded)!
	if value !is map[string]CapabilityWireValue {
		return error('capabilities must be a JSON object')
	}
	return value.clone()
}

fn parse_capability_wire_value(mut scanner json2.Scanner, first json2.Token, depth int) !CapabilityWireValue {
	if depth > 128 { return error('capability JSON exceeds the maximum nesting depth') }
	match first.kind {
		.str { return CapabilityWireValue(first.literal()) }
		.int, .float { return CapabilityWireValue(CapabilityWireNumber{ token: first.literal() }) }
		.bool { return CapabilityWireValue(first.literal() == 'true') }
		.null { return CapabilityWireValue(json2.Null{}) }
		.lcbr {
			mut fields := map[string]CapabilityWireValue{}
			mut key := scanner.next()!
			if key.kind == .rcbr { return CapabilityWireValue(fields) }
			for {
				if key.kind != .str { return error('capability JSON object key must be a string') }
				if scanner.next()!.kind != .colon {
					return error('capability JSON object key has no colon')
				}
				first_value := scanner.next()!
				fields[key.literal()] = parse_capability_wire_value(mut scanner, first_value, depth + 1)!
				separator := scanner.next()!
				if separator.kind == .rcbr { return CapabilityWireValue(fields) }
				if separator.kind != .comma {
					return error('capability JSON object has no comma or closing brace')
				}
				key = scanner.next()!
			}
		}
		.lsbr {
			mut entries := []CapabilityWireValue{}
			mut next := scanner.next()!
			if next.kind == .rsbr { return CapabilityWireValue(entries) }
			for {
				entries << parse_capability_wire_value(mut scanner, next, depth + 1)!
				separator := scanner.next()!
				if separator.kind == .rsbr { return CapabilityWireValue(entries) }
				if separator.kind != .comma {
					return error('capability JSON array has no comma or closing bracket')
				}
				next = scanner.next()!
			}
		}
		else { return error('expected a capability JSON value') }
	}
	return error('unterminated capability JSON container')
}

// This is the external lsp_types::ServerCapabilities serde boundary. The port
// keeps fields used by lsp_store typed, while retaining the complete JSON object
// so external capabilities and option extensions are never discarded.
const capability_snapshot_fields = [
	'raw_json',
	'methods',
	'document_formatting_provider',
	'document_range_formatting_provider',
	'document_on_type_formatting_provider',
	'on_type_trigger_characters',
	'code_action_provider',
	'code_action_options',
	'completion_provider',
	'hover_provider',
	'definition_provider',
	'declaration_provider',
	'type_definition_provider',
	'implementation_provider',
	'references_provider',
	'rename_provider',
	'prepare_rename_provider',
	'document_highlight_provider',
	'document_symbol_provider',
	'workspace_symbol_provider',
	'call_hierarchy_provider',
	'linked_editing_range_provider',
	'inlay_hint_provider',
	'inlay_hint_resolve_provider',
	'code_lens_provider',
	'code_lens_resolve_provider',
	'color_provider',
	'folding_range_provider',
	'document_link_provider',
	'document_link_resolve_provider',
	'semantic_tokens_provider',
	'semantic_tokens_full',
	'semantic_tokens_delta',
	'semantic_tokens_range',
	'semantic_token_types',
	'semantic_token_modifiers',
	'diagnostic_provider',
	'signature_help_provider',
	'execute_command_provider',
	'text_document_sync',
	'workspace_folders_supported',
	'workspace_folders_change_notifications',
	'did_rename_files',
	'will_rename_files',
	'experimental',
]

fn capability_wire_value(fields &map[string]CapabilityWireValue, key string) CapabilityWireValue {
	return fields[key] or { CapabilityWireValue(json2.Null{}) }
}

fn capability_wire_object(value CapabilityWireValue) map[string]CapabilityWireValue {
	if value is map[string]CapabilityWireValue { return value.clone() }
	return map[string]CapabilityWireValue{}
}

fn capability_wire_bool(fields &map[string]CapabilityWireValue, key string) bool {
	value := capability_wire_value(fields, key)
	if value is bool { return value }
	return false
}

fn capability_wire_provider(fields &map[string]CapabilityWireValue, key string) bool {
	value := capability_wire_value(fields, key)
	if value is bool { return value }
	return value is map[string]CapabilityWireValue
}

fn capability_wire_strings(fields &map[string]CapabilityWireValue, key string) ![]string {
	value := capability_wire_value(fields, key.clone())
	if value is json2.Null { return []string{} }
	if value !is []CapabilityWireValue { return error('${key} must be an array') }
	mut result := []string{}
	for entry in value {
		if entry !is string { return error('${key} must contain strings') }
		result << entry.clone()
	}
	return result
}

fn capability_wire_optional_string(fields &map[string]CapabilityWireValue, key string) !Pending[string] {
	value := capability_wire_value(fields, key.clone())
	if value is json2.Null { return Pending[string]{} }
	if value !is string { return error('${key} must be a string') }
	return Pending[string]{ value: value.clone() }
}

fn capability_wire_optional_int(fields &map[string]CapabilityWireValue, key string) !Pending[int] {
	value := capability_wire_value(fields, key.clone())
	if value is json2.Null { return Pending[int]{} }
	if value is int { return Pending[int]{ value: value } }
	if value is CapabilityWireNumber {
		return Pending[int]{ value: json2.decode[int](value.token.clone())! }
	}
	return error('${key} must be an integer')
}

// Earlier host adapters supplied the V snapshot directly. Keep accepting that
// form at input, but always emit the protocol's camelCase capability schema.
pub fn decode_server_capabilities(encoded string) !ServerCapabilities {
	wire := decode_capability_wire_object(encoded.clone())!
	mut normalized := false
	for field in capability_snapshot_fields {
		if field != 'experimental' && field in wire {
			normalized = true
			break
		}
	}
	if normalized {
		mut result := json2.decode[ServerCapabilities](encoded)!
		mut original := if result.raw_json == '' {
			map[string]CapabilityWireValue{}
		} else {
			decode_capability_wire_object(result.raw_json.clone())!
		}
		for key, value in wire {
			if key !in capability_snapshot_fields { original[key.clone()] = value }
		}
		result.raw_json = CapabilityWireValue(original).json_str()
		return result
	}
	mut result := ServerCapabilities{
		raw_json:                             encoded
		document_formatting_provider:         capability_wire_provider(&wire, 'documentFormattingProvider')
		document_range_formatting_provider:   capability_wire_provider(&wire, 'documentRangeFormattingProvider')
		document_on_type_formatting_provider: capability_wire_provider(&wire, 'documentOnTypeFormattingProvider')
		code_action_provider:                 capability_wire_provider(&wire, 'codeActionProvider')
		hover_provider:                       capability_wire_provider(&wire, 'hoverProvider')
		definition_provider:                  capability_wire_provider(&wire, 'definitionProvider')
		declaration_provider:                 capability_wire_provider(&wire, 'declarationProvider')
		type_definition_provider:             capability_wire_provider(&wire, 'typeDefinitionProvider')
		implementation_provider:              capability_wire_provider(&wire, 'implementationProvider')
		references_provider:                  capability_wire_provider(&wire, 'referencesProvider')
		rename_provider:                      capability_wire_provider(&wire, 'renameProvider')
		document_highlight_provider:          capability_wire_provider(&wire, 'documentHighlightProvider')
		document_symbol_provider:             capability_wire_provider(&wire, 'documentSymbolProvider')
		workspace_symbol_provider:            capability_wire_provider(&wire, 'workspaceSymbolProvider')
		call_hierarchy_provider:              capability_wire_provider(&wire, 'callHierarchyProvider')
		linked_editing_range_provider:        capability_wire_provider(&wire, 'linkedEditingRangeProvider')
		inlay_hint_provider:                  capability_wire_provider(&wire, 'inlayHintProvider')
		code_lens_provider:                   capability_wire_provider(&wire, 'codeLensProvider')
		color_provider:                       capability_wire_provider(&wire, 'colorProvider')
		folding_range_provider:               capability_wire_provider(&wire, 'foldingRangeProvider')
		document_link_provider:               capability_wire_provider(&wire, 'documentLinkProvider')
		semantic_tokens_provider:             capability_wire_provider(&wire, 'semanticTokensProvider')
		signature_help_provider:              capability_wire_provider(&wire, 'signatureHelpProvider')
	}
	if completion := wire['completionProvider'] {
		if completion !is json2.Null {
			if completion !is map[string]CapabilityWireValue {
				return error('completionProvider must be an object')
			}
			result.completion_provider = CompletionOptions{
				trigger_characters:    capability_wire_strings(&completion, 'triggerCharacters')!
				all_commit_characters: capability_wire_strings(&completion, 'allCommitCharacters')!
				resolve_provider:      capability_wire_bool(&completion, 'resolveProvider')
			}
		}
	}
	if action := wire['codeActionProvider'] {
		if action is map[string]CapabilityWireValue {
			result.code_action_options = CodeActionOptions{
				code_action_kinds: capability_wire_strings(&action, 'codeActionKinds')!
				resolve_provider:  capability_wire_bool(&action, 'resolveProvider')
			}
		}
	}
	on_type := capability_wire_object(capability_wire_value(&wire, 'documentOnTypeFormattingProvider'))
	if first := capability_wire_optional_string(&on_type, 'firstTriggerCharacter')!.value {
		result.on_type_trigger_characters << first
	}
	result.on_type_trigger_characters << capability_wire_strings(&on_type, 'moreTriggerCharacter')!
	rename := capability_wire_object(capability_wire_value(&wire, 'renameProvider'))
	result.prepare_rename_provider = capability_wire_bool(&rename, 'prepareProvider')
	inlay := capability_wire_object(capability_wire_value(&wire, 'inlayHintProvider'))
	result.inlay_hint_resolve_provider = capability_wire_bool(&inlay, 'resolveProvider')
	lens := capability_wire_object(capability_wire_value(&wire, 'codeLensProvider'))
	result.code_lens_resolve_provider = capability_wire_bool(&lens, 'resolveProvider')
	link := capability_wire_object(capability_wire_value(&wire, 'documentLinkProvider'))
	result.document_link_resolve_provider = capability_wire_bool(&link, 'resolveProvider')
	semantic := capability_wire_object(capability_wire_value(&wire, 'semanticTokensProvider'))
	result.semantic_tokens_full = capability_wire_provider(&semantic, 'full')
	result.semantic_tokens_range = capability_wire_provider(&semantic, 'range')
	full := capability_wire_object(capability_wire_value(&semantic, 'full'))
	result.semantic_tokens_delta = capability_wire_bool(&full, 'delta')
	legend := capability_wire_object(capability_wire_value(&semantic, 'legend'))
	result.semantic_token_types = capability_wire_strings(&legend, 'tokenTypes')!
	result.semantic_token_modifiers = capability_wire_strings(&legend, 'tokenModifiers')!
	if diagnostic := wire['diagnosticProvider'] {
		if diagnostic !is json2.Null {
			if diagnostic !is map[string]CapabilityWireValue {
				return error('diagnosticProvider must be an object')
			}
			result.diagnostic_provider = DiagnosticOptions{
				identifier:              capability_wire_optional_string(&diagnostic, 'identifier')!.value
				inter_file_dependencies: capability_wire_bool(&diagnostic, 'interFileDependencies')
				workspace_diagnostics:   capability_wire_bool(&diagnostic, 'workspaceDiagnostics')
				registration_id:         capability_wire_optional_string(&diagnostic, 'id')!.value
			}
		}
	}
	commands := capability_wire_object(capability_wire_value(&wire, 'executeCommandProvider'))
	result.execute_command_provider = capability_wire_strings(&commands, 'commands')!
	if sync := wire['textDocumentSync'] {
		if sync !is json2.Null { result.text_document_sync = decode_capability_sync(sync)! }
	}
	workspace := capability_wire_object(capability_wire_value(&wire, 'workspace'))
	folders := capability_wire_object(capability_wire_value(&workspace, 'workspaceFolders'))
	result.workspace_folders_supported = capability_wire_bool(&folders, 'supported')
	change_notifications := capability_wire_value(&folders, 'changeNotifications')
	result.workspace_folders_change_notifications = if change_notifications is string {
		true
	} else if change_notifications is bool {
		change_notifications
	} else {
		false
	}
	operations := capability_wire_object(capability_wire_value(&workspace, 'fileOperations'))
	if rename_files := operations['didRename'] {
		if rename_files !is json2.Null {
			result.did_rename_files = decode_capability_rename_filters(rename_files)!
		}
	}
	if rename_files := operations['willRename'] {
		if rename_files !is json2.Null {
			result.will_rename_files = decode_capability_rename_filters(rename_files)!
		}
	}
	if experimental := wire['experimental'] { result.experimental = experimental.json_str() }
	return result
}

fn decode_capability_sync(value CapabilityWireValue) !TextDocumentSyncCapability {
	if value is map[string]CapabilityWireValue {
		mut options := TextDocumentSyncOptions{
			open_close:           capability_wire_bool(&value, 'openClose')
			change:               capability_wire_optional_int(&value, 'change')!.value
			will_save:            capability_wire_bool(&value, 'willSave')
			will_save_wait_until: capability_wire_bool(&value, 'willSaveWaitUntil')
		}
		if save := value['save'] {
			if save is bool {
				options.save = SaveOptions{ supported: save }
			} else if save is map[string]CapabilityWireValue {
				options.save = SaveOptions{ include_text: capability_wire_bool(&save, 'includeText') }
			} else if save !is json2.Null {
				return error('textDocumentSync.save must be a boolean or object')
			}
		}
		return TextDocumentSyncCapability{ options: options }
	}
	wrapper := {
		'kind': value
	}
	kind := capability_wire_optional_int(&wrapper, 'kind')!.value or { return error('textDocumentSync must be an integer or object') }
	return TextDocumentSyncCapability{ kind: kind }
}

fn decode_capability_rename_filters(value CapabilityWireValue) ![]RenameRegistrationFilter {
	if value !is map[string]CapabilityWireValue {
		return error('file operation registration must be an object')
	}
	filters := value['filters'] or { return error('file operation registration has no filters') }
	if filters !is []CapabilityWireValue { return error('file operation filters must be an array') }
	mut result := []RenameRegistrationFilter{}
	for filter in filters {
		if filter !is map[string]CapabilityWireValue {
			return error('file operation filter must be an object')
		}
		scheme := capability_wire_optional_string(&filter, 'scheme')!
		pattern := filter['pattern'] or { return error('file operation filter has no pattern') }
		if pattern !is map[string]CapabilityWireValue {
			return error('file operation pattern must be an object')
		}
		glob := capability_wire_optional_string(&pattern, 'glob')!.value or { return error('file operation pattern has no glob') }
		mut kind := ?FileOperationPatternKind(none)
		if matches := capability_wire_optional_string(&pattern, 'matches')!.value {
			kind = match matches {
				'file' { FileOperationPatternKind.file }
				'folder' { FileOperationPatternKind.folder }
				else { return error('unknown file operation pattern kind: ${matches}') }
			}
		}
		options := capability_wire_object(capability_wire_value(&pattern, 'options'))
		result << RenameRegistrationFilter{
			scheme:      scheme.value
			pattern:     glob
			kind:        kind
			ignore_case: capability_wire_bool(&options, 'ignoreCase')
		}
	}
	return result
}

// Keep absent/default fields absent and preserve existing option objects. Only
// values represented in the typed snapshot are changed; every other JSON node
// is carried forward unchanged, including nested registration and progress data.
fn capability_wire_set_bool(mut fields map[string]CapabilityWireValue, key string, value bool) {
	previous := capability_wire_value(&fields, key.clone())
	if value || previous is bool { fields[key] = CapabilityWireValue(value) }
}

fn capability_wire_set_strings(mut fields map[string]CapabilityWireValue, key string, values []string, required bool) {
	previous := capability_wire_value(&fields, key.clone())
	if values.len > 0 || required || previous is []CapabilityWireValue {
		mut entries := []CapabilityWireValue{}
		for value in values { entries << CapabilityWireValue(value.clone()) }
		fields[key] = CapabilityWireValue(entries)
	}
}

fn capability_wire_set_optional_string(mut fields map[string]CapabilityWireValue, key string, value ?string) {
	if present := value {
		fields[key] = CapabilityWireValue(present.clone())
	} else {
		previous := capability_wire_value(&fields, key.clone())
		if previous !is json2.Null { fields.delete(key) }
	}
}

fn capability_wire_clear(mut fields map[string]CapabilityWireValue, key string) {
	previous := capability_wire_value(&fields, key.clone())
	if previous !is json2.Null { fields.delete(key) }
}

fn capability_wire_set_provider(mut fields map[string]CapabilityWireValue, key string, enabled bool, options_only bool) {
	previous := capability_wire_value(&fields, key.clone())
	if enabled {
		if previous is map[string]CapabilityWireValue { return }
		fields[key] = if options_only {
			CapabilityWireValue(map[string]CapabilityWireValue{})
		} else {
			CapabilityWireValue(true)
		}
	} else if options_only {
		capability_wire_clear(mut fields, key)
	} else if previous is bool || previous is map[string]CapabilityWireValue {
		fields[key] = CapabilityWireValue(false)
	}
}

fn capability_wire_set_resolvable(mut fields map[string]CapabilityWireValue, key string, enabled bool, resolve bool, options_only bool, resolve_key string) {
	capability_wire_set_provider(mut fields, key.clone(), enabled, options_only)
	if !enabled { return }
	previous := capability_wire_value(&fields, key.clone())
	if resolve || previous is map[string]CapabilityWireValue {
		mut options := capability_wire_object(previous)
		capability_wire_set_bool(mut options, resolve_key, resolve)
		fields[key] = CapabilityWireValue(options)
	}
}

pub fn encode_server_capabilities(caps &ServerCapabilities) string {
	mut wire := if caps.raw_json == '' {
		map[string]CapabilityWireValue{}
	} else {
		decode_capability_wire_object(caps.raw_json.clone()) or { map[string]CapabilityWireValue{} }
	}
	providers := {
		'documentFormattingProvider':      caps.document_formatting_provider
		'documentRangeFormattingProvider': caps.document_range_formatting_provider
		'hoverProvider':                   caps.hover_provider
		'definitionProvider':              caps.definition_provider
		'declarationProvider':             caps.declaration_provider
		'typeDefinitionProvider':          caps.type_definition_provider
		'implementationProvider':          caps.implementation_provider
		'referencesProvider':              caps.references_provider
		'documentHighlightProvider':       caps.document_highlight_provider
		'documentSymbolProvider':          caps.document_symbol_provider
		'workspaceSymbolProvider':         caps.workspace_symbol_provider
		'callHierarchyProvider':           caps.call_hierarchy_provider
		'linkedEditingRangeProvider':      caps.linked_editing_range_provider
		'colorProvider':                   caps.color_provider
		'foldingRangeProvider':            caps.folding_range_provider
	}
	for key, enabled in providers {
		capability_wire_set_provider(mut wire, key.clone(), enabled, false)
	}
	capability_wire_set_provider(mut wire, 'signatureHelpProvider', caps.signature_help_provider, true)
	capability_wire_set_resolvable(mut wire, 'renameProvider', caps.rename_provider, caps.prepare_rename_provider, false, 'prepareProvider')
	capability_wire_set_resolvable(mut wire, 'inlayHintProvider', caps.inlay_hint_provider, caps.inlay_hint_resolve_provider, false, 'resolveProvider')
	capability_wire_set_resolvable(mut wire, 'codeLensProvider', caps.code_lens_provider, caps.code_lens_resolve_provider, true, 'resolveProvider')
	capability_wire_set_resolvable(mut wire, 'documentLinkProvider', caps.document_link_provider, caps.document_link_resolve_provider, true, 'resolveProvider')
	if completion := caps.completion_provider {
		mut options := capability_wire_object(capability_wire_value(&wire, 'completionProvider'))
		capability_wire_set_strings(mut options, 'triggerCharacters', completion.trigger_characters.clone(), false)
		capability_wire_set_strings(mut options, 'allCommitCharacters', completion.all_commit_characters.clone(), false)
		capability_wire_set_bool(mut options, 'resolveProvider', completion.resolve_provider)
		wire['completionProvider'] = CapabilityWireValue(options)
	} else {
		capability_wire_clear(mut wire, 'completionProvider')
	}
	if action := caps.code_action_options {
		mut options := capability_wire_object(capability_wire_value(&wire, 'codeActionProvider'))
		capability_wire_set_strings(mut options, 'codeActionKinds', action.code_action_kinds.clone(), false)
		capability_wire_set_bool(mut options, 'resolveProvider', action.resolve_provider)
		wire['codeActionProvider'] = CapabilityWireValue(options)
	} else {
		// None selects the boolean arm even if the original value was options.
		previous := capability_wire_value(&wire, 'codeActionProvider')
		if caps.code_action_provider || previous is bool || previous is map[string]CapabilityWireValue {
			wire['codeActionProvider'] = CapabilityWireValue(caps.code_action_provider)
		}
	}
	if caps.document_on_type_formatting_provider {
		mut options := capability_wire_object(capability_wire_value(&wire, 'documentOnTypeFormattingProvider'))
		if caps.on_type_trigger_characters.len > 0 {
			options['firstTriggerCharacter'] = CapabilityWireValue(caps.on_type_trigger_characters[0].clone())
			capability_wire_set_strings(mut options, 'moreTriggerCharacter', caps.on_type_trigger_characters[1..].clone(), false)
		} else {
			options.delete('firstTriggerCharacter')
			capability_wire_set_strings(mut options, 'moreTriggerCharacter', []string{}, false)
		}
		wire['documentOnTypeFormattingProvider'] = CapabilityWireValue(options)
	} else {
		capability_wire_clear(mut wire, 'documentOnTypeFormattingProvider')
	}
	encode_capability_semantic_tokens(mut wire, caps)
	if diagnostic := caps.diagnostic_provider {
		mut options := capability_wire_object(capability_wire_value(&wire, 'diagnosticProvider'))
		capability_wire_set_optional_string(mut options, 'identifier', diagnostic.identifier)
		options['interFileDependencies'] = CapabilityWireValue(diagnostic.inter_file_dependencies)
		options['workspaceDiagnostics'] = CapabilityWireValue(diagnostic.workspace_diagnostics)
		capability_wire_set_optional_string(mut options, 'id', diagnostic.registration_id)
		wire['diagnosticProvider'] = CapabilityWireValue(options)
	} else {
		capability_wire_clear(mut wire, 'diagnosticProvider')
	}
	commands := capability_wire_value(&wire, 'executeCommandProvider')
	if caps.execute_command_provider.len > 0 || commands is map[string]CapabilityWireValue {
		mut options := capability_wire_object(commands)
		capability_wire_set_strings(mut options, 'commands', caps.execute_command_provider.clone(), true)
		wire['executeCommandProvider'] = CapabilityWireValue(options)
	}
	if sync := caps.text_document_sync {
		wire['textDocumentSync'] = encode_capability_sync(&sync, capability_wire_value(&wire, 'textDocumentSync'))
	} else {
		capability_wire_clear(mut wire, 'textDocumentSync')
	}
	encode_capability_workspace(mut wire, caps)
	if caps.experimental != '' {
		wire['experimental'] = decode_capability_wire_value(caps.experimental.clone()) or { CapabilityWireValue(caps.experimental.clone()) }
	} else {
		capability_wire_clear(mut wire, 'experimental')
	}
	return CapabilityWireValue(wire).json_str()
}

fn encode_capability_semantic_tokens(mut wire map[string]CapabilityWireValue, caps &ServerCapabilities) {
	if !caps.semantic_tokens_provider {
		capability_wire_clear(mut wire, 'semanticTokensProvider')
		return
	}
	mut options := capability_wire_object(capability_wire_value(&wire, 'semanticTokensProvider'))
	mut legend := capability_wire_object(capability_wire_value(&options, 'legend'))
	capability_wire_set_strings(mut legend, 'tokenTypes', caps.semantic_token_types.clone(), true)
	capability_wire_set_strings(mut legend, 'tokenModifiers', caps.semantic_token_modifiers.clone(), true)
	options['legend'] = CapabilityWireValue(legend)
	capability_wire_set_provider(mut options, 'range', caps.semantic_tokens_range, false)
	if caps.semantic_tokens_full {
		full := capability_wire_value(&options, 'full')
		if caps.semantic_tokens_delta || full is map[string]CapabilityWireValue {
			mut full_options := capability_wire_object(full)
			capability_wire_set_bool(mut full_options, 'delta', caps.semantic_tokens_delta)
			options['full'] = CapabilityWireValue(full_options)
		} else {
			options['full'] = CapabilityWireValue(true)
		}
	} else {
		capability_wire_set_provider(mut options, 'full', false, false)
	}
	wire['semanticTokensProvider'] = CapabilityWireValue(options)
}

fn encode_capability_sync(sync &TextDocumentSyncCapability, previous CapabilityWireValue) CapabilityWireValue {
	if options := sync.options {
		mut fields := capability_wire_object(previous).clone()
		capability_wire_set_bool(mut fields, 'openClose', options.open_close)
		if change := options.change {
			fields['change'] = CapabilityWireValue(change)
		} else {
			capability_wire_clear(mut fields, 'change')
		}
		capability_wire_set_bool(mut fields, 'willSave', options.will_save)
		capability_wire_set_bool(mut fields, 'willSaveWaitUntil', options.will_save_wait_until)
		if save := options.save {
			prior_save := capability_wire_value(&fields, 'save')
			if !save.supported {
				fields['save'] = CapabilityWireValue(false)
			} else if save.include_text || prior_save is map[string]CapabilityWireValue {
				mut save_fields := capability_wire_object(prior_save).clone()
				capability_wire_set_bool(mut save_fields, 'includeText', save.include_text)
				fields['save'] = CapabilityWireValue(save_fields)
			} else {
				fields['save'] = CapabilityWireValue(true)
			}
		} else {
			capability_wire_clear(mut fields, 'save')
		}
		return CapabilityWireValue(fields)
	}
	if kind := sync.kind { return CapabilityWireValue(kind) }
	return CapabilityWireValue(json2.Null{})
}

fn encode_capability_workspace(mut wire map[string]CapabilityWireValue, caps &ServerCapabilities) {
	mut workspace := capability_wire_object(capability_wire_value(&wire, 'workspace'))
	prior_folders := capability_wire_value(&workspace, 'workspaceFolders')
	if caps.workspace_folders_supported || caps.workspace_folders_change_notifications || prior_folders is map[string]CapabilityWireValue {
		mut folders := capability_wire_object(prior_folders).clone()
		capability_wire_set_bool(mut folders, 'supported', caps.workspace_folders_supported)
		previous := capability_wire_value(&folders, 'changeNotifications')
		if caps.workspace_folders_change_notifications {
			// The string arm is a registration ID, not a boolean. Retain that ID
			// when the typed snapshot merely says notifications remain enabled.
			if previous !is string { folders['changeNotifications'] = CapabilityWireValue(true) }
		} else if previous is bool || previous is string {
			folders['changeNotifications'] = CapabilityWireValue(false)
		}
		workspace['workspaceFolders'] = CapabilityWireValue(folders)
	}
	mut operations := capability_wire_object(capability_wire_value(&workspace, 'fileOperations'))
	if filters := caps.did_rename_files {
		operations['didRename'] = encode_capability_rename_filters(filters, capability_wire_value(&operations, 'didRename'))
	} else {
		capability_wire_clear(mut operations, 'didRename')
	}
	if filters := caps.will_rename_files {
		operations['willRename'] = encode_capability_rename_filters(filters, capability_wire_value(&operations, 'willRename'))
	} else {
		capability_wire_clear(mut operations, 'willRename')
	}
	prior_operations := capability_wire_value(&workspace, 'fileOperations')
	if operations.len > 0 || prior_operations is map[string]CapabilityWireValue {
		workspace['fileOperations'] = CapabilityWireValue(operations)
	}
	prior_workspace := capability_wire_value(&wire, 'workspace')
	if workspace.len > 0 || prior_workspace is map[string]CapabilityWireValue {
		wire['workspace'] = CapabilityWireValue(workspace)
	}
}

fn encode_capability_rename_filters(filters []RenameRegistrationFilter, previous CapabilityWireValue) CapabilityWireValue {
	mut registration := capability_wire_object(previous).clone()
	old_filters := capability_wire_value(&registration, 'filters')
	mut old := []CapabilityWireValue{}
	if old_filters is []CapabilityWireValue { old = old_filters.clone() }
	mut entries := []CapabilityWireValue{}
	for index, filter in filters {
		mut fields := if index < old.len {
			capability_wire_object(old[index])
		} else {
			map[string]CapabilityWireValue{}
		}
		capability_wire_set_optional_string(mut fields, 'scheme', filter.scheme)
		mut pattern := capability_wire_object(capability_wire_value(&fields, 'pattern'))
		pattern['glob'] = CapabilityWireValue(filter.pattern.clone())
		if kind := filter.kind {
			pattern['matches'] = CapabilityWireValue(kind.str())
		} else {
			capability_wire_clear(mut pattern, 'matches')
		}
		prior_options := capability_wire_value(&pattern, 'options')
		if filter.ignore_case || prior_options is map[string]CapabilityWireValue {
			mut options := capability_wire_object(prior_options)
			capability_wire_set_bool(mut options, 'ignoreCase', filter.ignore_case)
			pattern['options'] = CapabilityWireValue(options)
		}
		fields['pattern'] = CapabilityWireValue(pattern)
		entries << CapabilityWireValue(fields)
	}
	registration['filters'] = CapabilityWireValue(entries)
	return CapabilityWireValue(registration)
}
