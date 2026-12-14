module lspstore

import json2

pub fn serialize_symbol(symbol &Symbol) SerializedSymbol {
	return SerializedSymbol{
		language_server_name: symbol.language_server_name.clone()
		source_worktree_id:   symbol.source_worktree_id
		language_server_id:   symbol.source_language_server_id
		name:                 symbol.name.clone()
		kind:                 symbol.kind
		start:                symbol.range.start
		end:                  symbol.range.end
		worktree_id:          if symbol.path.kind == .in_project {
			symbol.path.worktree_id
		} else {
			u64(0)
		}
		path:                 symbol.path.path.clone()
		signature:            if symbol.path.kind == .outside_project {
			symbol.path.signature.clone()
		} else {
			[]u8{}
		}
		container_name:       symbol.container_name
	}
}

pub fn deserialize_symbol(value SerializedSymbol) !CoreSymbol {
	if value.signature.len != 0 && value.signature.len != 32 {
		return error('invalid signature')
	}
	if value.signature.len == 0 && !valid_relative_symbol_path(value.path) {
		return error('invalid symbol path')
	}
	start := value.start or { return error('invalid start') }
	end := value.end or { return error('invalid end') }
	return CoreSymbol{
		language_server_name:      value.language_server_name.clone()
		source_worktree_id:        value.source_worktree_id
		source_language_server_id: value.language_server_id
		path:                      SymbolLocation{
			kind:        if value.signature.len == 0 { .in_project } else { .outside_project }
			worktree_id: value.worktree_id
			path:        value.path.clone()
			signature:   value.signature.clone()
		}
		name:                      value.name.clone()
		kind:                      value.kind
		range:                     LspRange{ start: start, end: end }
		container_name:            value.container_name
	}
}

fn valid_relative_symbol_path(path string) bool {
	if path.starts_with('/') || path.contains('\u0000') || path.contains('\\') { return false }
	for part in path.split('/') {
		if part == '..' || part == '.' { return false }
	}
	return true
}

pub fn serialize_completion(completion &CoreCompletion) SerializedCompletion {
	mut value := SerializedCompletion{
		old_replace_start: completion.replace_range.start
		old_replace_end:   completion.replace_range.end
		new_text:          completion.new_text.clone()
		resolved:          completion.source.resolved
	}
	match completion.source.kind {
		.lsp {
			value.source = 0
			value.server_id = completion.source.server_id
			value.lsp_completion = encode_completion_item(completion.source.lsp_completion)
			if completion.source.lsp_defaults != '' {
				value.lsp_defaults = completion.source.lsp_defaults.clone()
			}
			if r := completion.source.insert_range {
				value.old_insert_start = r.start
				value.old_insert_end = r.end
			}
		}
		.custom {
			value.source = 1
			value.resolved = true
		}
		.buffer_word {
			value.source = 2
			value.buffer_word_start = completion.source.word_range.start
			value.buffer_word_end = completion.source.word_range.end
		}
		.dap {
			value.source = 3
			value.sort_text = completion.source.sort_text.clone()
		}
	}
	return value
}

pub fn deserialize_completion(value SerializedCompletion) !CoreCompletion {
	start := value.old_replace_start or { return error('invalid old start') }
	end := value.old_replace_end or { return error('invalid old end') }
	mut source := CompletionSource{ resolved: value.resolved }
	if a := value.old_insert_start {
		if b := value.old_insert_end { source.insert_range = LspRange{ start: a, end: b } }
	}
	match value.source {
		0 {
			source.kind = .lsp
			source.server_id = value.server_id
			source.lsp_completion = decode_completion_item(value.lsp_completion)!
			if defaults := value.lsp_defaults {
				json2.decode[json2.Any](defaults.clone())!
				source.lsp_defaults = defaults.clone()
			}
		}
		1 { source.kind = .custom }
		2 {
			source.kind = .buffer_word
			a := value.buffer_word_start or { return error('invalid buffer word start') }
			b := value.buffer_word_end or { return error('invalid buffer word end') }
			source.word_range = LspRange{ start: a, end: b }
		}
		3 {
			source.kind = .dap
			source.sort_text = value.sort_text or { return error('expected sort text to exist') }
		}
		else { return error('Unexpected completion source ${value.source}') }
	}
	return CoreCompletion{ replace_range: LspRange{ start: start, end: end }, new_text: value.new_text.clone(), source: source }
}

pub fn serialize_code_action(action &CodeAction) SerializedCodeAction {
	return SerializedCodeAction{
		server_id:  action.server_id
		start:      action.range.start
		end:        action.range.end
		lsp_action: encode_lsp_action(action.lsp_action)
		kind:       int(action.lsp_action.kind)
		resolved:   action.resolved
	}
}

pub fn deserialize_code_action(value SerializedCodeAction) !CodeAction {
	start := value.start or { return error('invalid start') }
	end := value.end or { return error('invalid end') }
	if value.kind !in [0, 1, 2] { return error('Unknown action kind ${value.kind}') }
	mut action := decode_lsp_action(value.lsp_action)!
	action.kind = match value.kind {
		1 { LspActionKind.command }
		2 { LspActionKind.code_lens }
		else { LspActionKind.action }
	}
	return CodeAction{ server_id: value.server_id, range: LspRange{ start: start, end: end }, resolved: value.resolved, lsp_action: action }
}

fn decode_completion_item(value string) !LspCompletionItem {
	decoded := json2.decode[json2.Any](value)!
	fields := decoded.as_map()
	mut item := LspCompletionItem{
		label:              fields['label'] or { json2.Any('') }.str()
		detail:             fields['detail'] or { json2.Any('') }.str()
		filter_text:        fields['filterText'] or { json2.Any('') }.str()
		sort_text:          fields['sortText'] or { json2.Any('') }.str()
		insert_text:        fields['insertText'] or { json2.Any('') }.str()
		insert_text_format: fields['insertTextFormat'] or { json2.Any(1) }.int()
		raw_json:           value.clone()
	}
	if edit := fields['textEdit'] {
		e := edit.as_map()
		mut replace := LspRange{}
		if r := e['replace'] {
			replace = decode_protocol_range(r)!
		} else if r := e['range'] {
			replace = decode_protocol_range(r)!
		}
		mut text_edit := CompletionTextEdit{ new_text: e['newText'] or { json2.Any('') }.str(), replace: replace }
		if insert := e['insert'] { text_edit.insert = decode_protocol_range(insert)! }
		item.text_edit = text_edit
	}
	if edits := fields['additionalTextEdits'] {
		for edit in edits.as_array() {
			e := edit.as_map()
			if range := e['range'] {
				item.additional_text_edits << TextEdit{ range: decode_protocol_range(range)!, new_text: e['newText'] or { json2.Any('') }.str() }
			}
		}
	}
	if docs := fields['documentation'] {
		if docs is string {
			item.documentation = documentation_from_text(docs, false, true)
		} else {
			d := docs.as_map()
			item.documentation = documentation_from_text(d['value'] or { json2.Any('') }.str(), d['kind'] or { json2.Any('') }.str() == 'markdown', false)
		}
	}
	if data := fields['data'] { item.data = json2.encode(data) }
	if mode := fields['insertTextMode'] { item.insert_text_mode = mode.int() }
	return item
}

fn documentation_from_text(text string, markdown bool, trim_single bool) CompletionDocumentation {
	if markdown { return CompletionDocumentation{ kind: .multi_line_markdown, text: text.clone() } }
	if text.split_into_lines().len <= 1 {
		return CompletionDocumentation{
			kind: .single_line
			text: if trim_single {
				text.trim_space()
			} else {
				text.clone()
			}
		}
	}
	return CompletionDocumentation{ kind: .multi_line_plain_text, text: text.clone() }
}

fn decode_protocol_range(value json2.Any) !LspRange {
	fields := value.as_map()
	a := fields['start'] or { return error('missing range start') }
	b := fields['end'] or { return error('missing range end') }
	return LspRange{ start: decode_protocol_point(a)!, end: decode_protocol_point(b)! }
}

fn decode_protocol_point(value json2.Any) !PointUtf16 {
	fields := value.as_map()
	row := fields['line'] or { fields['row'] or { return error('missing point row') } }.int()
	column := fields['character'] or { fields['column'] or { return error('missing point column') } }.int()
	if row < 0 || column < 0 { return error('negative LSP position') }
	return PointUtf16{ row: row, column: column }
}

fn encode_completion_item(item LspCompletionItem) string {
	if item.raw_json != '' { return item.raw_json.clone() }
	mut fields := map[string]json2.Any{}
	fields['label'] = item.label.clone()
	fields['detail'] = item.detail.clone()
	fields['insertText'] = item.insert_text.clone()
	fields['filterText'] = item.filter_text.clone()
	fields['sortText'] = item.sort_text.clone()
	fields['insertTextFormat'] = item.insert_text_format
	if mode := item.insert_text_mode { fields['insertTextMode'] = mode }
	if edit := item.text_edit {
		mut e := map[string]json2.Any{}
		e['newText'] = edit.new_text.clone()
		e['range'] = protocol_range_value(edit.replace)
		if insert := edit.insert {
			e.delete('range')
			e['insert'] = protocol_range_value(insert)
			e['replace'] = protocol_range_value(edit.replace)
		}
		fields['textEdit'] = e
	}
	mut edits := []json2.Any{}
	for edit in item.additional_text_edits {
		edits << json2.Any({
			'range':   protocol_range_value(edit.range)
			'newText': json2.Any(edit.new_text.clone())
		})
	}
	fields['additionalTextEdits'] = edits
	if docs := item.documentation {
		fields['documentation'] = json2.Any({
			'kind':  json2.Any(if docs.kind in [.multi_line_markdown, .non_interactive_markdown] {
				'markdown'
			} else {
				'plaintext'
			})
			'value': json2.Any(docs.text.clone())
		})
	}
	if item.data != '' {
		fields['data'] = json2.decode[json2.Any](item.data) or { json2.Any(item.data.clone()) }
	}
	return json2.encode(fields.clone())
}

pub fn completion_item_with_defaults(source &CompletionSource) LspCompletionItem {
	mut item := source.lsp_completion.clone()
	if source.lsp_defaults == '' { return item }
	defaults := json2.decode[map[string]json2.Any](source.lsp_defaults) or { return item }
	if item.insert_text_mode == none {
		if mode := defaults['insertTextMode'] { item.insert_text_mode = mode.int() }
	}
	if item.data == '' {
		if data := defaults['data'] { item.data = json2.encode(data) }
	}
	fields := json2.decode[map[string]json2.Any](item.raw_json) or { map[string]json2.Any{} }
	if 'insertTextFormat' !in fields {
		if format := defaults['insertTextFormat'] { item.insert_text_format = format.int() }
	}
	return item
}

fn protocol_range_value(range LspRange) json2.Any {
	return json2.Any({
		'start': protocol_point_value(range.start)
		'end':   protocol_point_value(range.end)
	})
}

fn protocol_point_value(point PointUtf16) json2.Any {
	return json2.Any({
		'line':      json2.Any(point.row)
		'character': json2.Any(point.column)
	})
}

fn encode_lsp_action(action LspAction) string {
	if action.raw_json != '' { return action.raw_json.clone() }
	if action.kind == .command {
		if command := action.command { return encode_lsp_command(command) }
	}
	mut fields := map[string]json2.Any{}
	fields['title'] = action.title.clone()
	if action.code_action_kind != '' { fields['kind'] = action.code_action_kind.clone() }
	if command := action.command {
		fields['command'] = json2.decode[json2.Any](encode_lsp_command(command)) or { json2.Any(map[string]json2.Any{}) }
	}
	if edit := action.edit { fields['edit'] = encode_workspace_edit(edit) }
	if range := action.range { fields['range'] = protocol_range_value(range) }
	if preferred := action.is_preferred { fields['isPreferred'] = preferred }
	if disabled := action.disabled_reason {
		fields['disabled'] = json2.Any({
			'reason': json2.Any(disabled.clone())
		})
	}
	if action.data != '' {
		fields['data'] = json2.decode[json2.Any](action.data) or { json2.Any(action.data.clone()) }
	}
	return json2.encode(fields)
}

fn decode_lsp_action(value string) !LspAction {
	fields := json2.decode[map[string]json2.Any](value.clone())!
	top_command := decode_lsp_command(json2.Any(fields.clone())) or { LspCommand{} }
	mut action := LspAction{ title: (fields['title'] or { json2.Any('') }).str(), raw_json: value.clone() }
	if kind := fields['kind'] {
		if kind is string { action.code_action_kind = kind.clone() }
	}
	if command := fields['command'] {
		if command is string {
			action.kind = .command
			action.command = top_command
		} else {
			action.command = decode_lsp_command(command)!
		}
	}
	if edit := fields['edit'] { action.edit = decode_workspace_edit(edit)! }
	if data := fields['data'] { action.data = json2.encode(data) }
	if range := fields['range'] { action.range = decode_protocol_range(range)! }
	if preferred := fields['isPreferred'] { action.is_preferred = preferred.bool() }
	if disabled := fields['disabled'] {
		action.disabled_reason = (disabled.as_map()['reason'] or { json2.Any('') }).str()
	}
	return action
}

fn decode_lsp_command(value json2.Any) !LspCommand {
	fields := value.as_map()
	command := fields['command'] or { return error('missing command') }
	mut result := LspCommand{ title: (fields['title'] or { json2.Any('') }).str(), command: command.str() }
	if args := fields['arguments'] {
		for arg in args.as_array() { result.arguments << json2.encode(arg) }
	}
	return result
}

fn decode_protocol_edit(value json2.Any) !TextEdit {
	fields := value.as_map()
	range := fields['range'] or { return error('missing edit range') }
	mut edit := TextEdit{ range: decode_protocol_range(range)!, new_text: (fields['newText'] or { json2.Any('') }).str() }
	if annotation := fields['annotationId'] { edit.annotation_id = annotation.str() }
	return edit
}

fn decode_workspace_edit(value json2.Any) !WorkspaceEdit {
	fields := value.as_map()
	mut result := WorkspaceEdit{}
	if changes := fields['changes'] {
		mut output := map[string][]TextEdit{}
		for uri, values in changes.as_map() {
			mut edits := []TextEdit{}
			for edit in values.as_array() { edits << decode_protocol_edit(edit)! }
			output[uri] = edits
		}
		result.changes = output
	}
	if changes := fields['documentChanges'] {
		mut output := []WorkspaceDocumentChange{}
		for value_change in changes.as_array() {
			fields_change := value_change.as_map()
			kind := (fields_change['kind'] or { json2.Any('') }).str()
			mut change := WorkspaceDocumentChange{}
			if kind in ['create', 'rename', 'delete'] {
				change.kind = match kind {
					'create' { WorkspaceChangeKind.create }
					'rename' { WorkspaceChangeKind.rename }
					else { WorkspaceChangeKind.delete }
				}
				change.uri = (fields_change['uri'] or { fields_change['oldUri'] or { json2.Any('') } }).str()
				change.new_uri = (fields_change['newUri'] or { json2.Any('') }).str()
				if options := fields_change['options'] {
					opts := options.as_map()
					change.overwrite = (opts['overwrite'] or { json2.Any(false) }).bool()
					change.ignore_if_exists = (opts['ignoreIfExists'] or { json2.Any(false) }).bool()
					change.ignore_if_not_exists = (opts['ignoreIfNotExists'] or { json2.Any(false) }).bool()
					change.recursive = (opts['recursive'] or { json2.Any(false) }).bool()
				}
			} else {
				document := fields_change['textDocument'] or { return error('missing edited document') }
				doc := document.as_map()
				change.uri = (doc['uri'] or { return error('missing edited URI') }).str()
				if version := doc['version'] {
					if version !is json2.Null { change.version = version.int() }
				}
				if edits := fields_change['edits'] {
					for edit in edits.as_array() {
						change.edits << WorkspaceTextEdit{ edit: decode_protocol_edit(edit)! }
					}
				}
			}
			output << change
		}
		result.document_changes = output
	}
	return result
}

fn encode_protocol_edit(edit TextEdit) json2.Any {
	mut fields := map[string]json2.Any{}
	fields['range'] = protocol_range_value(edit.range)
	fields['newText'] = edit.new_text.clone()
	if annotation := edit.annotation_id { fields['annotationId'] = annotation.clone() }
	return json2.Any(fields)
}

fn encode_workspace_edit(edit WorkspaceEdit) json2.Any {
	mut fields := map[string]json2.Any{}
	if changes := edit.changes {
		mut output := map[string]json2.Any{}
		for uri, edits in changes {
			output[uri] = json2.Any(edits.map(encode_protocol_edit(it.clone())))
		}
		fields['changes'] = output
	}
	if changes := edit.document_changes {
		mut output := []json2.Any{}
		for change in changes {
			mut value := map[string]json2.Any{}
			if change.kind == .edit {
				mut document := map[string]json2.Any{}
				document['uri'] = change.uri.clone()
				document['version'] = if version := change.version {
					json2.Any(version)
				} else {
					json2.Any(json2.null)
				}
				value['textDocument'] = document
				value['edits'] = json2.Any(change.edits.map(encode_protocol_edit(it.edit.clone())))
			} else {
				value['kind'] = match change.kind {
					.create { 'create' }
					.rename { 'rename' }
					else { 'delete' }
				}
				if change.kind == .rename {
					value['oldUri'] = change.uri.clone()
					value['newUri'] = change.new_uri.clone()
				} else {
					value['uri'] = change.uri.clone()
				}
				value['options'] = json2.Any({
					'overwrite':         json2.Any(change.overwrite)
					'ignoreIfExists':    json2.Any(change.ignore_if_exists)
					'recursive':         json2.Any(change.recursive)
					'ignoreIfNotExists': json2.Any(change.ignore_if_not_exists)
				})
			}
			output << json2.Any(value)
		}
		fields['documentChanges'] = output
	}
	return json2.Any(fields)
}
