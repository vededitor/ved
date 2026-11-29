// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

fn c_snapshot(text string) Snapshot {
    return Snapshot{id: 40, generation: 1, text: text, version: Version{entries: [VersionEntry{replica_id: 1, timestamp: 2}]}, word_classifier: plain_word_classifier, surrounding_word: plain_surrounding_word}
}
fn c_buffer(text string) BufferHandle { return new_buffer(c_snapshot(text), 0, no_release) or { panic(err) } }
fn c_server(capabilities Capabilities) ServerHandle { return new_server(ServerData{id: 7, adapter_name: 'fixture'.to_owned(), capabilities: capabilities}) or { panic(err) } }
fn c_server_capable(_ u64, _ &BufferHandle, id u64, _ &Command) !bool { return id == 7 }
fn c_format_settings(_ u64, _ &BufferHandle) !FormattingSettings { return FormattingSettings{tab_size: 8, hard_tabs: true, ensure_final_newline_on_save: true} }
fn c_range(start u32, end u32) PointRange { return PointRange{start: Point{column: start}, end: Point{column: end}} }

fn test_command_capability_matrix() {
    kinds := [CommandKind.prepare_call_hierarchy, .prepare_rename, .rename, .definitions, .edit_prediction_definitions, .declarations, .implementations, .type_definitions, .edit_prediction_type_definitions, .references, .document_highlights, .document_symbols, .hover, .inlay_hints, .linked_editing_ranges, .document_color, .folding_ranges]
    empty := Capabilities{}
    for kind in kinds {
        command := Command{kind: kind}
        assert !command.check_capabilities(&empty)
        key := match kind { .prepare_rename { CommandKind.rename } .edit_prediction_definitions { CommandKind.definitions } .edit_prediction_type_definitions { CommandKind.type_definitions } else { kind } }
        disabled := Capabilities{providers: {key: Provider{kind: .disabled}}}
        enabled := Capabilities{providers: {key: Provider{kind: .enabled}}}
        registration := Capabilities{providers: {key: Provider{kind: .registration}}}
        assert !command.check_capabilities(&disabled)
        assert command.check_capabilities(&enabled)
        assert command.check_capabilities(&registration)
        assert command.display_name().len > 0
        assert command.method().len > 0
    }
    for kind in [CommandKind.incoming_calls, .outgoing_calls] { assert Command{kind: kind}.check_capabilities(&empty) }
    for kind in [CommandKind.signature_help, .completions, .code_lens, .document_diagnostics, .document_links] {
        assert !Command{kind: kind}.check_capabilities(&empty)
        present := Capabilities{providers: {kind: Provider{kind: .options}}}
        assert Command{kind: kind}.check_capabilities(&present)
    }
    assert Command{kind: .references}.status() or { '' } == 'Finding references...'
    assert Command{kind: .hover}.status() == none
    assert Command{}.language_server_to_query() == .first_capable
}

fn test_code_action_hierarchy_and_borrowed_capability_precedence() {
    requested := 'refactor'
    descendant := 'refactor.extract'
    unrelated := 'refactoring'
    quickfix := 'quickfix'
    assert code_action_kind_matches(&requested, &requested)
    assert code_action_kind_matches(&requested, &descendant)
    assert !code_action_kind_matches(&requested, &unrelated)
    assert !code_action_kind_matches(&descendant, &requested)
    capabilities := Capabilities{providers: {CommandKind.code_actions: Provider{kind: .options, resolve_provider: true, action_kinds: ['refactor.extract']}}, dynamic_code_action_kinds: ['quickfix']}
    kinds := supported_code_action_kinds(&capabilities)
    assert kinds.is_some()
    assert kinds.len() == 1
    assert kinds.matches(&requested)
    assert !kinds.matches(&quickfix)
    assert Command{kind: .code_actions, kinds: ['refactor']}.check_capabilities(&capabilities)
    assert !Command{kind: .code_actions, kinds: ['quickfix']}.check_capabilities(&capabilities)
    assert can_resolve_actions(&capabilities)
    dynamic := Capabilities{providers: {CommandKind.code_actions: Provider{kind: .enabled}}, dynamic_code_action_kinds: ['quickfix']}
    assert Command{kind: .code_actions, kinds: ['quickfix']}.check_capabilities(&dynamic)
    assert !can_resolve_actions(&dynamic)
}

fn test_resolve_and_semantic_token_capabilities() {
    capabilities := Capabilities{providers: {
        CommandKind.completions: Provider{kind: .options, resolve_provider: true}
        CommandKind.code_lens: Provider{kind: .options, resolve_provider: true}
        CommandKind.inlay_hints: Provider{kind: .registration, resolve_provider: true}
        CommandKind.semantic_tokens_full: Provider{kind: .options, full_tokens: .enabled}
    }}
    assert can_resolve_completions(&capabilities)
    assert can_resolve_lens(&capabilities)
    assert can_resolve_inlays(&capabilities)
    assert Command{kind: .semantic_tokens_full}.check_capabilities(&capabilities)
    assert !Command{kind: .semantic_tokens_delta}.check_capabilities(&capabilities)
    delta := Capabilities{providers: {CommandKind.semantic_tokens_full: Provider{kind: .registration, full_tokens: .delta, delta: true}}}
    assert Command{kind: .semantic_tokens_full}.check_capabilities(&delta)
    assert Command{kind: .semantic_tokens_delta}.check_capabilities(&delta)
    unset := Capabilities{providers: {CommandKind.semantic_tokens_full: Provider{kind: .options, full_tokens: .delta}}}
    assert !Command{kind: .semantic_tokens_delta}.check_capabilities(&unset)
    assert !can_resolve_inlays(&Capabilities{providers: {CommandKind.inlay_hints: Provider{kind: .enabled, resolve_provider: true}}})
}

fn test_on_type_trigger_substring_and_formatting_flags() {
    capabilities := Capabilities{providers: {CommandKind.on_type_formatting: Provider{kind: .options, first_trigger_character: ';\n', more_trigger_characters: ['{}']}}}
    semicolon := ';'
    closing := '}'
    unrelated := 'x'
    assert supports_on_type_formatting(&semicolon, &capabilities)
    assert supports_on_type_formatting(&closing, &capabilities)
    assert !supports_on_type_formatting(&unrelated, &capabilities)
    options := lsp_formatting_options(&FormattingSettings{tab_size: 3, hard_tabs: true, remove_trailing_whitespace_on_save: true, ensure_final_newline_on_save: false})
    assert options.tab_size == 3 && !options.insert_spaces
    assert options.trim_trailing_whitespace or { false }
    assert options.trim_final_newlines != none && !(options.trim_final_newlines or { true })
    assert options.insert_final_newline != none && !(options.insert_final_newline or { true })
}

fn test_uri_encoding_and_relative_path_rejection() {
    path := '/a b/😀#?.v'
    root := '/'
    relative := 'relative.rs'
    assert file_path_to_lsp_url(&path) or { panic(err) } == 'file:///a%20b/%F0%9F%98%80%23%3F.v'
    assert make_text_document_identifier(&root) or { panic(err) } == 'file:///'
    if _ := file_path_to_lsp_url(&relative) { assert false } else { assert err.msg().contains('Invalid file path') }
}

fn test_utf16_surrogate_clipping_and_anchor_biases() {
    snapshot := c_snapshot('a😀b\nβz'.to_owned())
    assert snapshot.offset_for_point(Point{column: 2}, .left) == 1
    assert snapshot.offset_for_point(Point{column: 2}, .right) == 5
    assert snapshot.clip_point(Point{column: 2}, .left) == Point{column: 1}
    assert snapshot.clip_point(Point{column: 2}, .right) == Point{column: 3}
    assert snapshot.max_point() == Point{row: 1, column: 2}
    range := anchor_range_from_lsp(c_range(1, 3), &snapshot)
    assert range.start.offset == 1 && range.start.bias == .right
    assert range.end.offset == 5 && range.end.bias == .left
    assert range_to_points(range, &snapshot) or { panic(err) } == c_range(1, 3)
}

fn test_prepare_rename_default_variant_and_capability_fallback() {
    snapshot := c_snapshot('alpha😀'.to_owned())
    command := Command{kind: .prepare_rename, position: Point{column: 2}}
    fallback := command.response_without_request([Capabilities{}]) or { panic('missing fallback') }
    assert fallback.status == .only_unprepared_supported
    supported := Capabilities{providers: {CommandKind.rename: Provider{kind: .options, prepare_provider: true}}}
    assert command.response_without_request([supported]) == none
    exact := prepare_rename_from_lsp(&command, LspPrepareRename{range: c_range(0, 5)}, &snapshot, 7) or { panic(err) }
    assert exact.status == .success && exact.range.end.offset == 5
    invalid := prepare_rename_from_lsp(&command, LspPrepareRename{range: c_range(0, 6)}, &snapshot, 7) or { panic(err) }
    assert invalid.status == .invalid_position
    // Rust ignores the boolean payload of DefaultBehavior, including false.
    defaulted := prepare_rename_from_lsp(&command, LspPrepareRename{kind: .default_behavior, default_behavior: false}, &snapshot, 7) or { panic(err) }
    assert defaulted.status == .success
    assert defaulted.range.start.offset == 0 && defaulted.range.end.offset == 9
}

fn test_request_fields_and_distinct_anchor_biases() {
    buffer := c_buffer('alpha beta'.to_owned())
    server := c_server(Capabilities{})
    host := new_host(HostAdapters{})
    reference := Command{kind: .references, position: Point{column: 3}}
    path := '/a.v'
    lsp := reference.to_lsp(&path, &buffer, &server) or { panic(err) }
    assert lsp.include_declaration && lsp.uri == 'file:///a.v'
    assert lsp.position or { panic('missing position') } == Point{column: 3}
    reference_proto := reference.to_proto(11, &buffer, &host)
    assert (reference_proto.position or { panic('missing position') }).bias == .left
    signature := Command{kind: .signature_help, position: Point{column: 3}}
    signature_proto := signature.to_proto(11, &buffer, &host)
    assert (signature_proto.position or { panic('missing position') }).bias == .right
    assert reference_proto.version == buffer.snapshot().version
    assert Command{kind: .folding_ranges}.to_proto(11, &buffer, &host).version == buffer.snapshot().version
    assert Command{kind: .document_diagnostics}.to_proto(11, &buffer, &host).version == buffer.snapshot().version
    completion := Command{kind: .completions, anchor: buffer.snapshot().anchor_before(Point{column: 4}), context: CompletionContext{trigger_kind: .incomplete, trigger_character: '.'}}
    assert completion.to_proto(11, &buffer, &host).trigger_character == none
}

fn test_proto_validation_precedes_version_wait_except_source_special_cases() {
    buffer := c_buffer('alpha'.to_owned())
    host := new_host(HostAdapters{})
    later := Version{entries: [VersionEntry{replica_id: 1, timestamp: 999}]}
    if _ := command_from_proto(ProtoRequest{kind: .hover, version: later.clone()}, &buffer, &host) { assert false } else { assert err.msg() == 'invalid position' }
    if _ := command_from_proto(ProtoRequest{kind: .code_actions, version: later.clone()}, &buffer, &host) { assert false } else { assert err.msg() == 'invalid start' }
    if _ := command_from_proto(ProtoRequest{kind: .signature_help, version: later.clone()}, &buffer, &host) { assert false } else { assert err.msg().contains('waiting for version for buffer 40: missing adapter: wait_for_version') }
    if _ := command_from_proto(ProtoRequest{kind: .incoming_calls, version: later.clone()}, &buffer, &host) { assert false } else { assert err.msg() == 'missing adapter: wait_for_version' }
    if _ := command_from_proto(ProtoRequest{kind: .linked_editing_ranges, version: later.clone()}, &buffer, &host) { assert false } else { assert err.msg() == 'invalid position' }
    if _ := command_from_proto(ProtoRequest{kind: .linked_editing_ranges, position: Anchor{}, version: later.clone()}, &buffer, &host) { assert false } else { assert err.msg() == 'missing adapter: wait_for_version' }
    assert (command_from_proto(ProtoRequest{kind: .document_color, version: later.clone()}, &buffer, &host) or { panic(err) }).kind == .document_color
    if _ := command_from_proto(ProtoRequest{kind: .document_diagnostics}, &buffer, &host) { assert false } else { assert err.msg().contains('previous_result_id') }
}

fn test_proto_rename_server_validation_and_formatting_settings() {
    buffer := c_buffer('alpha'.to_owned())
    local := new_host(HostAdapters{server_capable: c_server_capable, formatting_settings: c_format_settings})
    remote := new_host(HostAdapters{local: false})
    position := buffer.snapshot().anchor_before(Point{column: 2})
    rejected := command_from_proto(ProtoRequest{kind: .rename, position: position, server_id: 99, new_name: 'beta'.to_owned()}, &buffer, &local) or { panic(err) }
    assert rejected.server_id == none && !rejected.push_to_history
    forwarded := command_from_proto(ProtoRequest{kind: .rename, position: position, server_id: 99}, &buffer, &remote) or { panic(err) }
    assert forwarded.server_id or { u64(0) } == 99
    formatting := command_from_proto(ProtoRequest{kind: .on_type_formatting, position: position, trigger: ';'.to_owned()}, &buffer, &local) or { panic(err) }
    assert formatting.options.tab_size == 8 && !formatting.options.insert_spaces
    assert !formatting.push_to_history
}

fn test_code_action_diagnostic_server_markup_and_intersection() {
    snapshot := Snapshot{id: 40, text: 'abcdef'.to_owned(), diagnostics: [
        BufferDiagnostic{server_id: 7, diagnostic: Diagnostic{range: c_range(1, 2), message: Markup{is_markup: true, kind: .markdown, value: '**same**'.to_owned()}}},
        BufferDiagnostic{server_id: 8, diagnostic: Diagnostic{range: c_range(2, 3), message: Markup{is_markup: true, kind: .markdown, value: '**foreign**'.to_owned()}}},
        BufferDiagnostic{server_id: 7, diagnostic: Diagnostic{range: c_range(5, 6), message: Markup{value: 'outside'.to_owned()}}},
    ]}
    buffer := new_buffer(snapshot, 0, no_release) or { panic(err) }
    server := c_server(Capabilities{})
    command := Command{kind: .code_actions, range: AnchorRange{start: buffer.snapshot().anchor_before(Point{column: 1}), end: buffer.snapshot().anchor_after(Point{column: 3})}, kinds: ['quickfix']}
    path := '/test.v'
    request := command.to_lsp(&path, &buffer, &server) or { panic(err) }
    assert request.diagnostics.len == 2
    assert request.diagnostics[0].message.is_markup
    assert !request.diagnostics[1].message.is_markup
    assert request.diagnostics[1].message.value == '**foreign**'
}
