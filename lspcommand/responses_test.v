// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

fn p_snapshot(id u64, text string) Snapshot { return Snapshot{id: id, generation: 2, text: text, word_classifier: plain_word_classifier, surrounding_word: plain_surrounding_word} }
fn p_buffer(id u64, text string) BufferHandle { return new_buffer(p_snapshot(id, text), 0, no_release) or { panic(err) } }
fn p_range(start u32, end u32) PointRange { return PointRange{start: Point{column: start}, end: Point{column: end}} }
fn p_open(_ u64, uri &string, _ u64) !BufferHandle { return p_buffer(if uri.contains('target') { u64(42) } else { u64(40) }, 'a😀bc\nnext\nlast'.to_owned()) }
fn p_remote(_ u64, id u64) !BufferHandle { return p_buffer(id, 'a😀bc\nnext\nlast'.to_owned()) }
fn p_server_for_id(_ u64, id u64) !ServerHandle { return new_server(ServerData{id: id, adapter_name: 'fixture'.to_owned(), capabilities: Capabilities{execute_commands: ['allowed']}}) }
fn p_server_for_buffer(id u64, _ &BufferHandle, server_id u64) !ServerHandle { return p_server_for_id(id, server_id) }
fn p_share(_ u64, _ &BufferHandle, _ u64) ! {}
fn p_from_lsp_kind(kind int) int { return kind + 100 }
fn p_to_lsp_kind(kind int) int { return kind - 100 }
fn p_from_proto_kind(kind int) int { return kind + 10 }
fn p_to_proto_kind(kind int) int { return kind - 10 }
fn p_worktree(_ u64, uri &string) !OptionalProjectPath {
    if uri.contains('missing') { return OptionalProjectPath{} }
    return OptionalProjectPath{value: ProjectPathMatch{path: ProjectPath{worktree_id: 9, path: 'src/main.v'.to_owned()}, visible: !uri.contains('hidden'), single_file: uri.contains('single')}}
}
fn p_host() Host { return new_host(HostAdapters{open_buffer: p_open, remote_buffer: p_remote, server_for_id: p_server_for_id, server_for_buffer: p_server_for_buffer, share_buffer: p_share, resolve_worktree: p_worktree, symbol_from_lsp: p_from_lsp_kind, symbol_to_lsp: p_to_lsp_kind, symbol_from_proto: p_from_proto_kind, symbol_to_proto: p_to_proto_kind}) }

fn test_definition_response_variants_and_selection_ranges() {
    assert definition_locations_from_lsp(none).len == 0
    scalar := definition_locations_from_lsp(LspDefinitionResponse{kind: .scalar, scalar: LspLocation{uri: 'file:///target'.to_owned(), range: p_range(1, 3)}})
    assert scalar.len == 1 && scalar[0].origin_range == none && scalar[0].target_range == p_range(1, 3)
    array := definition_locations_from_lsp(LspDefinitionResponse{kind: .array, locations: [LspLocation{uri: 'file:///a'.to_owned()}, LspLocation{uri: 'file:///b'.to_owned()}]})
    assert array.len == 2 && array[1].uri == 'file:///b'
    host := p_host()
    buffer := p_buffer(40, 'a😀bc'.to_owned())
    definitions := location_links_from_lsp(LspDefinitionResponse{kind: .links, links: [LspLocationLink{origin_selection_range: p_range(0, 1), target_uri: 'file:///target'.to_owned(), target_range: p_range(0, 5), target_selection_range: p_range(1, 3)}]}, &host, &buffer, 7) or { panic(err) }
    assert definitions.len == 1
    assert definitions[0].target.buffer.id() == 42
    assert definitions[0].target.range.start.offset == 1 && definitions[0].target.range.end.offset == 5
    origin := definitions[0].origin.to_owned() or { panic('missing origin') }
    assert origin.buffer.id() == 40 && origin.range.end.offset == 1
}

fn test_edit_prediction_worktree_filter_and_wire_validation() {
    host := p_host()
    definitions := edit_prediction_definitions_from_lsp(LspDefinitionResponse{kind: .array, locations: [
        LspLocation{uri: 'file:///visible'.to_owned(), range: p_range(1, 3)},
        LspLocation{uri: 'file:///hidden'.to_owned()}, LspLocation{uri: 'file:///single'.to_owned()}, LspLocation{uri: 'file:///missing'.to_owned()},
    ]}, &host) or { panic(err) }
    assert definitions.len == 1 && definitions[0].path.worktree_id == 9
    wire := edit_prediction_definitions_to_proto(definitions)
    roundtrip := edit_prediction_definitions_from_proto(wire) or { panic(err) }
    assert roundtrip.len == 1 && roundtrip[0].range == p_range(1, 3)
    if _ := edit_prediction_definitions_from_proto([ProtoEditPredictionDefinition{path: '../x'.to_owned(), start: Point{}, end: Point{}}]) { assert false } else { assert err.msg() == 'invalid path' }
    if _ := edit_prediction_definitions_from_proto([ProtoEditPredictionDefinition{path: 'x'.to_owned()}]) { assert false } else { assert err.msg() == 'missing definition start' }
}

fn test_call_hierarchy_roundtrip_and_incoming_outgoing_buffer_choice() {
    host := p_host()
    source := p_buffer(40, 'abcdef'.to_owned())
    item := LspCallHierarchyItem{name: 'callee'.to_owned(), kind: 2, uri: 'file:///target'.to_owned(), range: p_range(0, 5), selection_range: p_range(1, 3), data: JsonData{encoded: '{"token":1}'.to_owned()}}
    incoming := incoming_calls_from_lsp([LspCall{item: item.clone(), from_ranges: [p_range(1, 3)]}], 7, &host) or { panic(err) }
    outgoing := outgoing_calls_from_lsp([LspCall{item: item.clone(), from_ranges: [p_range(1, 3)]}], 7, &source, &host) or { panic(err) }
    assert incoming[0].from_ranges[0].buffer.id() == 42
    assert incoming[0].from_ranges[0].range.end.offset == 5
    assert outgoing[0].from_ranges[0].buffer.id() == 40
    assert outgoing[0].from_ranges[0].range.end.offset == 3
    wire := call_hierarchy_item_response_to_proto(&incoming[0].item, &host, 11)
    assert wire.kind == 92
    decoded := call_hierarchy_item_from_proto(wire, &host) or { panic(err) }
    assert decoded.kind == 2 && decoded.name == 'callee'
    assert (decoded.data or { panic('missing JSON') }).encoded == '{"token":1}'
    if _ := calls_from_proto([ProtoCall{}], &host, true) { assert false } else { assert err.msg() == 'missing from' }
    if _ := calls_from_proto([ProtoCall{}], &host, false) { assert false } else { assert err.msg() == 'missing to' }
}

fn test_location_wire_roundtrip_and_missing_target() {
    host := p_host()
    buffer := p_buffer(40, 'a😀bc'.to_owned())
    link := LocationLink{origin: some_location(Location{buffer: buffer.clone(), range: anchor_range_from_lsp(p_range(0, 1), buffer.snapshot())}), target: Location{buffer: buffer.clone(), range: anchor_range_from_lsp(p_range(1, 3), buffer.snapshot())}}
    wire := location_link_to_proto(link, &host, 1)
    decoded := location_link_from_proto(wire, &host) or { panic(err) }
    assert decoded.target.range.end.offset == 5 && decoded.origin.is_some()
    if _ := location_link_from_proto(ProtoLocationLink{}, &host) { assert false } else { assert err.msg() == 'missing target' }
    if _ := location_from_proto(ProtoLocation{buffer_id: 40}, &host) { assert false } else { assert err.msg() == 'missing location start' }
}

fn test_highlight_nesting_order_default_kind_and_wire_kind() {
    buffer := p_buffer(40, 'abcdef'.to_owned())
    highlights := highlights_from_lsp([LspHighlight{range: p_range(3, 4), kind: 3}, LspHighlight{range: p_range(1, 2)}, LspHighlight{range: p_range(1, 5), kind: 1}], buffer.snapshot())
    assert highlights.len == 3
    assert highlights[0].range.end.offset == 5 && highlights[1].range.end.offset == 2
    assert highlights[1].kind == 2
    host := p_host()
    wire := Response{kind: .document_highlights, highlights: highlights}.to_proto(&host, 1, &Version{}) or { panic(err) }
    assert wire.highlights[0].kind == 0 && wire.highlights[1].kind == 1
    decoded := Command{kind: .document_highlights}.response_from_proto(wire, &host, &buffer) or { panic(err) }
    assert decoded.highlights[2].kind == 3
}

fn test_symbols_recursive_kind_codecs_and_invalid_child_filtering() {
    host := p_host()
    symbol := LspDocumentSymbol{name: 'Parent'.to_owned(), kind: 2, range: p_range(0, 5), selection_range: p_range(1, 2), children: [LspDocumentSymbol{name: 'child'.to_owned(), kind: 3, range: p_range(2, 4), selection_range: p_range(2, 3)}]}
    nested := convert_symbol(symbol.clone(), false, &host)
    assert nested.kind == 102 && nested.children[0].kind == 103
    wire := convert_symbol_to_proto(nested, &host)
    decoded := deserialize_symbol_with_children(wire, &host) or { panic(err) }
    assert decoded.kind == 102 && decoded.children[0].selection_range == p_range(2, 3)
    flat := convert_symbol(symbol, true, &host)
    assert flat.children.len == 0 && flat.selection_range == flat.range
    parent := ProtoDocumentSymbol{name: 'valid'.to_owned(), start: Point{}, end: Point{column: 1}, selection_start: Point{}, selection_end: Point{}, children: [ProtoDocumentSymbol{name: 'invalid'.to_owned()}]}
    assert (deserialize_symbol_with_children(parent, &host) or { panic(err) }).children.len == 0
    if _ := deserialize_symbol_with_children(ProtoDocumentSymbol{}, &host) { assert false } else { assert err.msg() == 'invalid start' }
}

fn test_hover_empty_marked_strings_markup_and_wire_languages() {
    buffer := p_buffer(40, 'abcdef'.to_owned())
    hover := hover_from_lsp(LspHover{range: p_range(1, 2), marked_strings: [LspMarkedString{text: ''.to_owned()}, LspMarkedString{text: 'let x'.to_owned(), language: 'v'.to_owned()}, LspMarkedString{text: '**bold**'.to_owned()}]}, &buffer)
    assert hover.contents.len == 2 && hover.contents[0].kind == .code && hover.contents[1].kind == .markdown
    empty_markup := hover_from_lsp(LspHover{markup: Markup{kind: .plain_text, value: ''.to_owned()}}, &buffer)
    assert empty_markup.contents.len == 1
    host := p_host()
    wire := Response{kind: .hover, hover: hover}.to_proto(&host, 1, &Version{}) or { panic(err) }
    result := Command{kind: .hover}.response_from_proto(wire, &host, &buffer) or { panic(err) }
    decoded := if value := result.hover { value.clone() } else { panic('missing hover') }
    assert decoded.contents[0].language == 'v' && decoded.contents[0].kind == .code
    assert (Command{kind: .hover}.response_from_proto(ProtoResponse{}, &host, &buffer) or { panic(err) }).hover == none
}

fn test_code_actions_filter_commands_and_kinds() {
    host := p_host()
    command := Command{kind: .code_actions, kinds: ['refactor']}
    actions := code_actions_from_lsp(&command, [
        LspAction{kind: .command, title: 'command'.to_owned(), command: 'allowed'.to_owned()},
        LspAction{kind: .command, title: 'unsupported'.to_owned(), command: 'denied'.to_owned()},
        LspAction{kind: .action, title: 'extract'.to_owned(), action_kind: 'refactor.extract'.to_owned()},
        LspAction{kind: .action, title: 'quickfix'.to_owned(), action_kind: 'quickfix'.to_owned()},
        LspAction{kind: .action, title: 'unspecified'.to_owned()},
    ], &host, 7) or { panic(err) }
    assert actions.len == 3
    assert actions[0].resolved && !actions[1].resolved
    assert actions[1].action.title == 'extract' && actions[2].action.title == 'unspecified'
}

fn test_code_lens_linked_ranges_and_document_link_biases() {
    buffer := p_buffer(40, 'a😀b'.to_owned())
    lenses := code_lenses_from_lsp([LspAction{range: p_range(2, 2), command: 'allowed'.to_owned()}], buffer.snapshot(), 7)
    assert lenses[0].range.start.offset == 1 && lenses[0].range.start.bias == .left
    assert lenses[0].range.end.offset == 5 && lenses[0].range.end.bias == .right && lenses[0].resolved
    ranges := linked_ranges_from_lsp([p_range(3, 4), p_range(1, 2)], buffer.snapshot())
    assert ranges[0].start.offset == 1 && ranges[0].end.offset == 1
    links := document_links_from_lsp([LspDocumentLink{range: p_range(2, 2), target: 'https://example.com'.to_owned()}], buffer.snapshot())
    assert links[0].range.start.offset == 1 && links[0].range.start.bias == .right
    assert links[0].range.end.offset == 5 && links[0].range.end.bias == .left && !links[0].resolved
}

fn test_folding_range_filters_columns_and_parallel_wire_texts() {
    buffer := p_buffer(40, 'a😀b\nnext\nlast'.to_owned())
    ranges := folding_ranges_from_lsp([
        LspFoldingRange{start_line: 0, end_line: 2, collapsed_text: '  one\r\n\n two \n three  '.to_owned()},
        LspFoldingRange{start_line: 1, end_line: 1}, LspFoldingRange{start_line: 1, end_line: 99},
    ], buffer.snapshot())
    assert ranges.len == 1 && ranges[0].range.start.offset == 6 && ranges[0].range.end.offset == 16
    assert ranges[0].collapsed_text or { '' } == 'one two three'
    host := p_host()
    range := serialize_anchor_range(ranges[0].range)
    decoded := Command{kind: .folding_ranges}.response_from_proto(ProtoResponse{folding_ranges: [range, range], collapsed_texts: ['shown']}, &host, &buffer) or { panic(err) }
    assert decoded.folding_ranges.len == 2
    assert decoded.folding_ranges[0].collapsed_text or { '' } == 'shown'
    assert decoded.folding_ranges[1].collapsed_text == none
}

fn test_semantic_defaults_partial_error_and_pinned_wire_full_behavior() {
    empty := semantic_tokens_from_lsp(SemanticTokensResponse{}, true) or { panic(err) }
    assert empty.kind == .delta && empty.edits.len == 0 && empty.result_id == none
    if _ := semantic_tokens_from_lsp(SemanticTokensResponse{kind: .partial}, false) { assert false } else { assert err.msg().contains('partial result for inlay hints') }
    host := p_host()
    buffer := p_buffer(40, 'text'.to_owned())
    wire := Response{kind: .semantic_tokens_delta, tokens: SemanticTokensResponse{kind: .delta, result_id: 'next'.to_owned(), edits: [SemanticTokensEdit{start: 0, delete_count: 5, data: [u32(1), 2]}]}}.to_proto(&host, 1, &Version{}) or { panic(err) }
    assert wire.token_edits.len == 1 && wire.token_data.len == 0
    decoded := Command{kind: .semantic_tokens_delta}.response_from_proto(wire, &host, &buffer) or { panic(err) }
    assert decoded.tokens.kind == .full && decoded.tokens.data.len == 0 && decoded.tokens.edits.len == 0
    assert decoded.tokens.result_id or { '' } == 'next'
}

fn test_diagnostics_merging_priority_registration_and_workspace_replacement() {
    mut records := map[string]PulledDiagnostics{}
    process_unchanged_diagnostics_report(mut records, 7, 'file:///a'.to_owned(), 'old'.to_owned(), 'registration-a'.to_owned())
    process_full_diagnostics_report(mut records, 7, 'file:///a'.to_owned(), [Diagnostic{message: Markup{value: 'first'.to_owned()}}], 'new'.to_owned(), 'registration-b'.to_owned())
    process_full_diagnostics_report(mut records, 7, 'file:///a'.to_owned(), [Diagnostic{message: Markup{value: 'second'.to_owned()}}], none, none)
    process_unchanged_diagnostics_report(mut records, 7, 'file:///a'.to_owned(), 'ignored'.to_owned(), none)
    report := records['file:///a'] or { panic('missing report') }
    assert report.kind == .changed && report.diagnostics.len == 2
    assert report.result_id or { '' } == 'new'
    assert report.registration_id or { '' } == 'registration-a'
    workspace := deserialize_workspace_diagnostics_report([
        DiagnosticRecord{kind: .full, uri: 'file:///a'.to_owned(), items: [Diagnostic{}], version: 1},
        DiagnosticRecord{kind: .unchanged, uri: 'file:///a'.to_owned(), unchanged_result_id: 'last'.to_owned(), version: 2},
    ], 7, none)
    assert workspace.len == 1 && workspace[0].diagnostics.kind == .unchanged
    assert workspace[0].version or { 0 } == 2
}

fn test_diagnostic_json_tags_markup_and_inverted_diagnostic_wire_branch() {
    diagnostic := deserialize_lsp_diagnostic(ProtoDiagnostic{start: Point{}, end: Point{column: 1}, severity: 2, code: '42'.to_owned(), tags: [1, 99, 2], data: '{broken'.to_owned(), message: '**message**'.to_owned(), markup_message_kind: 1}) or { panic(err) }
    assert diagnostic.data == none && diagnostic.tags == [1, 2]
    assert diagnostic.message.is_markup && diagnostic.message.kind == .markdown
    assert diagnostic.code or { '' } == '42'
    diagnostic_wire := serialize_lsp_diagnostic(diagnostic) or { panic(err) }
    assert diagnostic_wire.markup_message_kind or { -1 } == 1 && diagnostic_wire.severity == 2
    host := p_host()
    diagnostic_encoded := diagnostics_to_proto([PulledDiagnostics{kind: .changed, server_id: 7, uri: 'file:///a'.to_owned(), result_id: 'result'.to_owned(), diagnostics: [Diagnostic{message: Markup{value: 'text'.to_owned()}}]}], &host)
    assert diagnostic_encoded[0].changed
    diagnostic_decoded := diagnostics_from_proto(diagnostic_encoded.clone(), &host)
    assert diagnostic_decoded.len == 1 && diagnostic_decoded[0].kind == .unchanged
    actual_changed := diagnostics_from_proto([ProtoPulledDiagnostics{changed: false, uri: 'file:///a'.to_owned(), diagnostics: [diagnostic_wire]}], &host)
    assert actual_changed.len == 1 && actual_changed[0].kind == .changed && actual_changed[0].diagnostics.len == 1
}

fn test_link_json_invalid_optional_data_and_required_ranges() {
    host := p_host()
    buffer := p_buffer(40, 'abc'.to_owned())
    range := serialize_anchor_range(anchor_range_from_lsp(p_range(0, 1), buffer.snapshot()))
    decoded := Command{kind: .document_links}.response_from_proto(ProtoResponse{document_links: [ProtoDocumentLink{range: range, data: 'bad json'.to_owned(), target: 'https://example.com'.to_owned()}]}, &host, &buffer) or { panic(err) }
    assert decoded.document_links.len == 1 && decoded.document_links[0].data == none && !decoded.document_links[0].resolved
    if _ := Command{kind: .document_links}.response_from_proto(ProtoResponse{document_links: [ProtoDocumentLink{}]}, &host, &buffer) { assert false } else { assert err.msg() == 'missing range' }
}

fn test_document_color_version_does_not_wait_and_invalid_ranges_filter() {
    host := p_host()
    buffer := p_buffer(40, 'abc'.to_owned())
    later := Version{entries: [VersionEntry{replica_id: 7, timestamp: 999}]}
    result := Command{kind: .document_color}.response_from_proto(ProtoResponse{version: later.clone(), colors: [ProtoDocumentColor{start: Point{}, end: Point{column: 1}, color: Color{red: 0.5, alpha: 1}}, ProtoDocumentColor{}]}, &host, &buffer) or { panic(err) }
    assert result.colors.len == 1 && result.colors[0].color.red == 0.5 && !result.colors[0].resolved
    wire := result.to_proto(&host, 1, &later) or { panic(err) }
    assert wire.version == later
}
