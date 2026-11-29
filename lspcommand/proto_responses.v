// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

pub fn (response Response) to_proto(host &Host, peer_id u64, buffer_version &Version) !ProtoResponse {
	adapter := host.adapters()
	mut message := ProtoResponse{kind: response.kind}
	if response.kind in [.completions, .code_actions, .inlay_hints, .semantic_tokens_full, .semantic_tokens_delta, .code_lens, .linked_editing_ranges, .document_color, .folding_ranges, .document_links] { message.version = buffer_version.clone() }
	match response.kind {
		.prepare_call_hierarchy { for item in response.call_items { message.call_items << call_hierarchy_item_response_to_proto(&item, host, peer_id) } }
		.incoming_calls, .outgoing_calls { message.calls = calls_to_proto(response.calls, host, peer_id) }
		.prepare_rename {
			if response.prepare_rename.status == .success {
				message.can_rename = true
				message.start = response.prepare_rename.range.start
				message.end = response.prepare_rename.range.end
				message.server_id = response.prepare_rename.server_id
				message.version = buffer_version.clone()
			} else { message.only_unprepared_rename_supported = response.prepare_rename.status == .only_unprepared_supported }
		}
		.rename { message.transaction = adapter.serialize_transaction(adapter.id, &response.transaction, peer_id)! }
		.definitions, .declarations, .implementations, .type_definitions { message.definitions = location_links_to_proto(response.definitions, host, peer_id) }
		.edit_prediction_definitions, .edit_prediction_type_definitions { message.edit_predictions = edit_prediction_definitions_to_proto(response.edit_predictions) }
		.references { for location in response.locations { message.locations << location_to_proto(&location, host, peer_id) } }
		.document_highlights { for highlight in response.highlights { message.highlights << ProtoHighlight{start: highlight.range.start, end: highlight.range.end, kind: if highlight.kind in [1, 2, 3] { highlight.kind - 1 } else { 0 }} } }
		.document_symbols { for symbol in response.symbols { message.symbols << convert_symbol_to_proto(symbol, host) } }
		.signature_help { if signature := response.signature { message.signature = adapter.serialize_signature(adapter.id, &signature)! } }
		.hover {
			if hover := response.hover {
				if range := hover.range { message.start = range.start; message.end = range.end }
				for block in hover.contents {
					mut language := ?string(none)
					if block.kind == .code { language = block.language.clone() }
					message.hover_contents << ProtoHoverBlock{text: block.value.clone(), is_markdown: block.kind == .markdown, language: language}
				}
			}
		}
		.completions { for completion in response.completions.completions { message.completions << adapter.serialize_completion(adapter.id, &completion)! }; message.can_reuse = !response.completions.is_incomplete }
		.code_actions, .code_lens { for action in response.actions { message.actions << adapter.serialize_code_action(adapter.id, &action)! } }
		.on_type_formatting { if transaction := response.optional_transaction { message.transaction = adapter.serialize_buffer_transaction(adapter.id, &transaction)! } }
		.inlay_hints { for hint in response.hints { message.hints << project_to_proto_hint(hint, host)! } }
		.semantic_tokens_full, .semantic_tokens_delta {
			message.result_id = response.tokens.result_id
			if response.tokens.kind == .full { message.token_data = response.tokens.data } else { message.token_edits = response.tokens.edits }
		}
		.linked_editing_ranges { for range in response.linked_ranges { message.linked_ranges << serialize_anchor_range(range) } }
		.document_diagnostics { message.diagnostics = diagnostics_to_proto(response.diagnostics, host) }
		.document_color { for color in response.colors { message.colors << ProtoDocumentColor{start: color.lsp_range.start, end: color.lsp_range.end, color: color.color} } }
		.folding_ranges { for range in response.folding_ranges { message.folding_ranges << serialize_anchor_range(range.range); message.collapsed_texts << (range.collapsed_text or { '' }) } }
		.document_links {
			for link in response.document_links {
				mut data := ?string(none)
				if value := link.data { data = value.encoded.clone() }
				message.document_links << ProtoDocumentLink{range: serialize_anchor_range(link.range), target: link.target, tooltip: link.tooltip, data: data}
			}
		}
	}
	return message
}
pub fn (command Command) response_from_proto(message ProtoResponse, host &Host, buffer &BufferHandle) !Response {
	adapter := host.adapters()
	mut result := Response{kind: command.kind}
	// Only these response families wait for the envelope's version. Inlay
	// responses additionally join every edit's clock before performing the wait.
	if command.kind in [.completions, .code_actions, .semantic_tokens_full, .semantic_tokens_delta, .code_lens, .linked_editing_ranges, .folding_ranges, .document_links] { host.wait_version_only(buffer, &message.version)! }
	match command.kind {
		.prepare_call_hierarchy { for item in message.call_items { result.call_items << call_hierarchy_item_from_proto(item, host)! } }
		.incoming_calls, .outgoing_calls { result.calls = calls_from_proto(message.calls, host, command.kind == .incoming_calls)! }
		.prepare_rename {
			if message.can_rename {
				host.wait_version_only(buffer, &message.version)!
				start := required_anchor(message.start, 'Missing start or end position in remote project PrepareRenameResponse')!
				end := required_anchor(message.end, 'Missing start or end position in remote project PrepareRenameResponse')!
				result.prepare_rename = PrepareRenameResponse{status: .success, range: AnchorRange{start: start, end: end}, server_id: message.server_id}
			} else if message.only_unprepared_rename_supported { result.prepare_rename = PrepareRenameResponse{status: .only_unprepared_supported} }
		}
		.rename { transaction := message.transaction or { return error('missing transaction') }; result.transaction = adapter.deserialize_transaction(adapter.id, &transaction, command.push_to_history)! }
		.definitions, .declarations, .implementations, .type_definitions { result.definitions = location_links_from_proto(message.definitions, host)! }
		.edit_prediction_definitions, .edit_prediction_type_definitions { result.edit_predictions = edit_prediction_definitions_from_proto(message.edit_predictions)! }
		.references {
			for location in message.locations {
				target := host.remote_buffer(location.buffer_id)!
				start := required_anchor(location.start, 'missing target start')!
				end := required_anchor(location.end, 'missing target end')!
				ready := host.wait_anchors(&target, [start, end])!
				result.locations << Location{buffer: ready, range: AnchorRange{start: start, end: end}}
			}
		}
		.document_highlights {
			for highlight in message.highlights {
				start := required_anchor(highlight.start, 'missing target start')!
				end := required_anchor(highlight.end, 'missing target end')!
				host.wait_anchors_only(buffer, [start.clone(), end.clone()])!
				result.highlights << DocumentHighlight{range: AnchorRange{start: start, end: end}, kind: if highlight.kind in [0, 1, 2] { highlight.kind + 1 } else { 1 }}
			}
		}
		.document_symbols { for symbol in message.symbols { result.symbols << deserialize_symbol_with_children(symbol, host)! } }
		.signature_help { if signature := message.signature { data := adapter.deserialize_signature(adapter.id, &signature)!; converted := adapter.make_signature(adapter.id, &data, ?u64(none))!; result.signature = converted.value } }
		.hover {
			if message.hover_contents.len > 0 {
                // Capture the language owner before waiting for anchors: the
                // native buffer may change languages while that wait is pending.
                retained_language := clone_buffer_language(buffer)
				mut contents := []Markup{}
				for block in message.hover_contents {
					if language := block.language { contents << Markup{kind: .code, language: language.clone(), value: block.text.clone()} }
					else { contents << Markup{kind: if block.is_markdown { MarkupKind.markdown } else { MarkupKind.plain_text }, value: block.text.clone()} }
				}
				mut range := ?AnchorRange(none)
				if start := message.start { if end := message.end { if valid_anchor(&start) && valid_anchor(&end) { range = AnchorRange{start: start.clone(), end: end.clone()}; host.wait_anchors_only(buffer, [start.clone(), end.clone()])! } } }
				result.hover = Hover{contents: contents, range: range, language: retained_language}
			}
		}
		.completions {
			mut completions := []Completion{}
			for completion in message.completions { completions << adapter.deserialize_completion(adapter.id, &completion)! }
			result.completions = CompletionResponse{completions: completions, is_incomplete: !message.can_reuse}
		}
		.code_actions, .code_lens { for action in message.actions { result.actions << adapter.deserialize_code_action(adapter.id, &action)! } }
		.on_type_formatting { if transaction := message.transaction { result.optional_transaction = adapter.deserialize_buffer_transaction(adapter.id, &transaction)! } }
		.inlay_hints { wait_for_hints_version(message.hints.clone(), &message.version, buffer, host)!; for hint in message.hints { result.hints << proto_to_project_hint(hint, host)! } }
		.semantic_tokens_full, .semantic_tokens_delta {
			// This is intentionally Full for both commands, matching the pinned
			// Rust decoder even when its proto envelope contains delta edits.
			result.tokens = SemanticTokensResponse{kind: .full, data: message.token_data, result_id: message.result_id}
		}
		.linked_editing_ranges {
			for value in message.linked_ranges {
				if range := deserialize_anchor_range(value) { result.linked_ranges << range }
			}
			for range in result.linked_ranges { host.wait_anchors_only(buffer, [range.start, range.end])! }
		}
		.document_diagnostics { result.diagnostics = diagnostics_from_proto(message.diagnostics, host) }
		.document_color { for color in message.colors { start := color.start or { continue }; end := color.end or { continue }; result.colors << DocumentColor{lsp_range: PointRange{start: start, end: end}, color: color.color} } }
		.folding_ranges {
			for i, value in message.folding_ranges {
				range := deserialize_anchor_range(value)!
				mut text := ?string(none)
				if i < message.collapsed_texts.len && message.collapsed_texts[i].len > 0 { text = message.collapsed_texts[i].clone() }
				result.folding_ranges << FoldingRange{range: range, collapsed_text: text}
			}
		}
		.document_links {
			for link in message.document_links {
				range := link.range or { return error('missing range') }
				mut data := ?JsonData(none)
				if encoded := link.data { if parsed := json_data(encoded.clone()) { data = parsed } }
				result.document_links << DocumentLink{range: deserialize_anchor_range(range)!, target: link.target, tooltip: link.tooltip, data: data, resolved: false}
			}
		}
	}
	return result
}
