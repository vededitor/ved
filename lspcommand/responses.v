// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

pub fn convert_symbol(symbol LspDocumentSymbol, flat bool, host &Host) DocumentSymbol {
	mut children := []DocumentSymbol{}
	if !flat { for child in symbol.children { children << convert_symbol(child, false, host) } }
	return DocumentSymbol{name: symbol.name, kind: host.adapters().symbol_from_lsp(symbol.kind), range: symbol.range, selection_range: if flat { symbol.range } else { symbol.selection_range }, children: children}
}
pub fn convert_symbol_to_proto(symbol DocumentSymbol, host &Host) ProtoDocumentSymbol {
	mut children := []ProtoDocumentSymbol{}
	for child in symbol.children { children << convert_symbol_to_proto(child, host) }
	return ProtoDocumentSymbol{name: symbol.name, kind: host.adapters().symbol_to_proto(symbol.kind), start: symbol.range.start, end: symbol.range.end, selection_start: symbol.selection_range.start, selection_end: symbol.selection_range.end, children: children}
}
pub fn deserialize_symbol_with_children(symbol ProtoDocumentSymbol, host &Host) !DocumentSymbol {
	start := symbol.start or { return error('invalid start') }
	end := symbol.end or { return error('invalid end') }
	selection_start := symbol.selection_start or { return error('invalid selection start') }
	selection_end := symbol.selection_end or { return error('invalid selection end') }
	mut children := []DocumentSymbol{}
	// A malformed root is an error, while malformed nested children are skipped.
	for child in symbol.children { if converted := deserialize_symbol_with_children(child, host) { children << converted } }
	return DocumentSymbol{name: symbol.name, kind: host.adapters().symbol_from_proto(symbol.kind), range: PointRange{start: start, end: end}, selection_range: PointRange{start: selection_start, end: selection_end}, children: children}
}
pub fn hover_blocks_from_marked_string(value LspMarkedString) ?Markup { if value.text.len == 0 { return none }; if language := value.language { return Markup{kind: .code, language: language, value: value.text} }; return Markup{kind: .markdown, value: value.text} }
pub fn hover_from_lsp(hover LspHover, buffer &BufferHandle) Hover {
	mut range := ?AnchorRange(none)
	if value := hover.range { range = anchor_range_from_lsp(value, buffer.snapshot()) }
	mut contents := []Markup{}
	if markup := hover.markup { contents << markup.clone() }
	else { for value in hover.marked_strings { if block := hover_blocks_from_marked_string(value) { contents << block } } }
	return Hover{contents: contents, range: range, language: clone_buffer_language(buffer)}
}
pub fn prepare_rename_from_lsp(command &Command, message ?LspPrepareRename, snapshot &Snapshot, server_id u64) !PrepareRenameResponse {
	if result := message {
		if range := result.range {
			if snapshot.clip_point(range.start, .left) == range.start && snapshot.clip_point(range.end, .left) == range.end { return PrepareRenameResponse{status: .success, range: anchor_range_from_lsp(range, snapshot), server_id: server_id} }
		} else if result.kind == .default_behavior {
			offset := snapshot.offset_for_point(command.position, .left)
			range, _ := snapshot.surrounding_word(snapshot, offset, false)!
			return PrepareRenameResponse{status: .success, range: AnchorRange{start: snapshot.anchor_at_offset(range.start, .right), end: snapshot.anchor_at_offset(range.end, .left)}, server_id: server_id}
		}
	}
	return PrepareRenameResponse{}
}
pub fn highlights_from_lsp(values []LspHighlight, snapshot &Snapshot) []DocumentHighlight {
	mut sorted := values.clone()
	sorted.sort_with_compare(fn (a &LspHighlight, b &LspHighlight) int { if a.range.start != b.range.start { return if a.range.start.less(b.range.start) { -1 } else { 1 } }; if a.range.end == b.range.end { return 0 }; return if b.range.end.less(a.range.end) { -1 } else { 1 } })
	mut result := []DocumentHighlight{}
	for item in sorted { result << DocumentHighlight{range: anchor_range_from_lsp(item.range, snapshot), kind: item.kind or { 2 }} }
	return result
}
pub fn code_actions_from_lsp(command &Command, values []LspAction, host &Host, server_id u64) ![]CodeAction {
	server := host.server_for_id(server_id) or { return error('Missing the language server that just returned a response ${server_id}: ${err}') }
	capabilities := server.capabilities()
	mut result := []CodeAction{}
	for action in values {
		if executable := action.command { if executable !in capabilities.execute_commands { continue } }
		else if action.kind == .command { continue }
		if requested := command.kinds {
			if kind := action.action_kind {
				mut accepted := false
				for candidate in requested { if code_action_kind_matches(&candidate, &kind) { accepted = true; break } }
				if !accepted { continue }
			}
		}
		result << CodeAction{server_id: server_id, range: command.range, action: action, resolved: action.kind == .command}
	}
	return result
}
pub fn code_lenses_from_lsp(values []LspAction, snapshot &Snapshot, server_id u64) []CodeAction {
	mut result := []CodeAction{}
	for lens in values {
		start := snapshot.clip_point(lens.range.start, .left)
		end := snapshot.clip_point(lens.range.end, .right)
		result << CodeAction{server_id: server_id, range: AnchorRange{start: snapshot.anchor_before(start), end: snapshot.anchor_after(end)}, action: LspAction{...lens, kind: .code_lens}, resolved: lens.command != none}
	}
	return result
}
pub fn linked_ranges_from_lsp(values []PointRange, snapshot &Snapshot) []AnchorRange {
	mut sorted := values.clone()
	sorted.sort_with_compare(fn (a &PointRange, b &PointRange) int { if a.start == b.start { return 0 }; return if a.start.less(b.start) { -1 } else { 1 } })
	mut result := []AnchorRange{}
	for range in sorted { result << AnchorRange{start: snapshot.anchor_before(snapshot.clip_point(range.start, .left)), end: snapshot.anchor_after(snapshot.clip_point(range.end, .left))} }
	return result
}
pub fn folding_ranges_from_lsp(values []LspFoldingRange, snapshot &Snapshot) []FoldingRange {
	last_row := snapshot.max_point().row
	mut result := []FoldingRange{}
	for range in values {
		if range.start_line >= range.end_line || range.start_line > last_row || range.end_line > last_row { continue }
		start := snapshot.clip_point(Point{row: range.start_line, column: range.start_character or { u32(0xffff_ffff) }}, .right)
		end := snapshot.clip_point(Point{row: range.end_line, column: range.end_character or { u32(0xffff_ffff) }}, .left)
		mut collapsed := ?string(none)
		if text := range.collapsed_text { if text.len > 0 { collapsed = collapse_newlines(&text) } }
		result << FoldingRange{range: AnchorRange{start: snapshot.anchor_after(start), end: snapshot.anchor_before(end)}, collapsed_text: collapsed}
	}
	return result
}
pub fn document_links_from_lsp(values []LspDocumentLink, snapshot &Snapshot) []DocumentLink {
	mut result := []DocumentLink{}
	for link in values {
		start := snapshot.clip_point(link.range.start, .left)
		end := snapshot.clip_point(link.range.end, .right)
		result << DocumentLink{range: AnchorRange{start: snapshot.anchor_after(start), end: snapshot.anchor_before(end)}, target: link.target, tooltip: link.tooltip, data: link.data, resolved: false}
	}
	return result
}
pub fn default_semantic_tokens_response() SemanticTokensResponse { return SemanticTokensResponse{kind: .delta} }
pub fn semantic_tokens_from_lsp(value SemanticTokensResponse, absent bool) !SemanticTokensResponse {
	if absent { return default_semantic_tokens_response() }
	if value.kind == .partial { return error('Unexpected semantic tokens response with partial result for inlay hints') }
	return value
}
pub fn inlay_hints_from_lsp(values []LspInlayHint, host &Host, buffer &BufferHandle, server_id u64) ![]InlayHint {
	server := language_server_for_buffer(host, buffer, server_id)!
	// TypeScript adds an unwanted space before type annotations. Preserve all
	// other padding instead of trimming potentially meaningful label spaces.
	force_no_left_padding := *server.adapter_name() == 'typescript-language-server'
	adapter := host.adapters()
	can_resolve := adapter.can_resolve_inlay(adapter.id, buffer, server_id)!
	snapshot := buffer.snapshot()
	last_row := snapshot.max_point().row
	mut result := []InlayHint{}
	for hint in values {
		if hint.position.row > last_row { continue }
		resolve := if can_resolve { ResolveState{kind: .can_resolve, server_id: server.id(), data: hint.data} } else { ResolveState{} }
		point, bias := hint_position_and_bias(&hint, snapshot)!
		position := snapshot.anchor_at_offset(snapshot.offset_for_point(point, .left), bias)
		if converted := lsp_to_project_hint(hint, position, snapshot, server_id, resolve, force_no_left_padding) { result << converted }
		else { host.log('lsp to project inlay hint conversion: ${err}') }
	}
	return result
}

pub fn (command Command) response_from_lsp(message LspResponse, host &Host, buffer &BufferHandle, server_id u64) !Response {
	mut response := Response{kind: command.kind}
	adapter := host.adapters()
	match command.kind {
		.prepare_call_hierarchy { for item in message.call_items { response.call_items << call_hierarchy_item_from_lsp(item, server_id, host)! } }
		.incoming_calls { response.calls = incoming_calls_from_lsp(message.calls, server_id, host)! }
		.outgoing_calls { response.calls = outgoing_calls_from_lsp(message.calls, server_id, buffer, host)! }
		.prepare_rename { response.prepare_rename = prepare_rename_from_lsp(&command, message.prepare_rename, buffer.snapshot(), server_id)! }
		.rename { if edit := message.workspace_edit { server := language_server_for_buffer(host, buffer, server_id)!; response.transaction = adapter.workspace_edit(adapter.id, &edit, &server, command.push_to_history)! } }
		.definitions, .declarations, .implementations, .type_definitions { response.definitions = location_links_from_lsp(message.definitions, host, buffer, server_id)! }
		.edit_prediction_definitions, .edit_prediction_type_definitions { response.edit_predictions = edit_prediction_definitions_from_lsp(message.definitions, host)! }
		.references {
			server := language_server_for_buffer(host, buffer, server_id)!
			for location in message.locations {
				target := host.open_buffer(&location.uri, server.id())!
				range := anchor_range_from_lsp(location.range, target.snapshot())
				response.locations << Location{buffer: target, range: range}
			}
		}
		.document_highlights { response.highlights = highlights_from_lsp(message.highlights, buffer.snapshot()) }
		.document_symbols { for symbol in message.symbols { response.symbols << convert_symbol(symbol, message.flat_symbols, host) } }
		.signature_help { if value := message.signature { result := adapter.make_signature(adapter.id, &value, server_id)!; response.signature = result.value } }
		.hover { if value := message.hover { response.hover = hover_from_lsp(value, buffer) } }
		.completions { values := message.completions or { LspCompletionResponse{} }; response.completions = completions_from_lsp(&command, &values, host, buffer, server_id)! }
		.code_actions { response.actions = code_actions_from_lsp(&command, message.actions, host, server_id)! }
		.on_type_formatting { if edits := message.text_edits { server := language_server_for_buffer(host, buffer, server_id)!; transaction := adapter.text_edits(adapter.id, buffer, edits, &server, command.push_to_history)!; response.optional_transaction = transaction.value } }
		.inlay_hints { response.hints = inlay_hints_from_lsp(message.hints, host, buffer, server_id)! }
		.semantic_tokens_full, .semantic_tokens_delta { response.tokens = semantic_tokens_from_lsp(message.tokens, message.absent)! }
		.code_lens { response.actions = code_lenses_from_lsp(message.actions, buffer.snapshot(), server_id) }
		.linked_editing_ranges { response.linked_ranges = linked_ranges_from_lsp(message.linked_ranges, buffer.snapshot()) }
		.document_diagnostics {
			path := buffer.snapshot().path or { return error('missing url on buffer ${buffer.id()}') }
			uri := file_path_to_lsp_url(&path)!
			response.diagnostics = document_diagnostics_from_lsp(message.diagnostic_report, server_id, uri, command.registration_id)
		}
		.document_color { for color in message.colors { response.colors << DocumentColor{lsp_range: color.lsp_range, color: color.color} } }
		.folding_ranges { response.folding_ranges = folding_ranges_from_lsp(message.folding_ranges, buffer.snapshot()) }
		.document_links { response.document_links = document_links_from_lsp(message.document_links, buffer.snapshot()) }
	}
	return response
}
