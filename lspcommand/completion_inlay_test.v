// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

__global (
    i_wait_replica_one u64
    i_wait_replica_two u64
)
fn i_snapshot(text string) Snapshot { return Snapshot{id: 40, generation: 1, text: text, version: Version{entries: [VersionEntry{replica_id: 1, timestamp: 2}]}, word_classifier: plain_word_classifier, surrounding_word: plain_surrounding_word} }
fn i_buffer(text string) BufferHandle { return new_buffer(i_snapshot(text), 0, no_release) or { panic(err) } }
fn i_range(start u32, end u32) PointRange { return PointRange{start: Point{column: start}, end: Point{column: end}} }
fn i_server(_ u64, id u64) !ServerHandle { return new_server(ServerData{id: id, adapter_name: 'fixture'.to_owned()}) }
fn i_process(_ u64, _ u64, items []CompletionItem) ![]CompletionItem { return items }
fn i_wait(_ u64, buffer &BufferHandle, version &Version) !BufferHandle {
    for entry in version.entries { if entry.replica_id == 1 { i_wait_replica_one = entry.timestamp }; if entry.replica_id == 2 { i_wait_replica_two = entry.timestamp } }
    return new_buffer(Snapshot{id: buffer.id(), generation: buffer.snapshot().generation, text: buffer.snapshot().text.clone(), version: version.clone()}, 0, no_release)
}
fn i_host() Host { return new_host(HostAdapters{server_for_id: i_server, process_completions: i_process, wait_version: i_wait}) }
fn i_shifted_anchor(snapshot &Snapshot, anchor Anchor) !int {
    if anchor.buffer_id != snapshot.id { return error('wrong fixture buffer') }
    return if anchor.generation == 1 && anchor.offset >= 4 { int(anchor.offset) - 1 } else { int(anchor.offset) }
}
fn i_shifted_validity(_ &Snapshot, anchor Anchor) bool { return !(anchor.generation == 1 && anchor.offset == 4 && anchor.bias == .left) }

fn test_completion_default_edit_text_precedence_and_invalid_utf16_ranges() {
    snapshot := i_snapshot('a😀b'.to_owned())
    defaults := CompletionDefaults{edit_range: CompletionTextEdit{replace: i_range(1, 3), insert: i_range(1, 1)}, data: JsonData{encoded: '{"default":1}'.to_owned()}}
    item := CompletionItem{label: 'label'.to_owned(), insert_text: 'not-default-text'.to_owned(), text_edit_text: 'preferred'.to_owned()}
    edit := completion_text_edit(&item, defaults.clone()) or { panic('missing edit') }
    assert edit.new_text == 'preferred'
    parsed := parse_completion_text_edit(&edit, &snapshot) or { panic('invalid edit') }
    assert parsed.replace_range.start.offset == 1 && parsed.replace_range.end.offset == 5
    assert parsed.insert_range != none
    assert parse_completion_text_edit(&CompletionTextEdit{replace: i_range(1, 2)}, &snapshot) == none
    assert parse_completion_text_edit(&CompletionTextEdit{replace: i_range(1, 3), insert: i_range(1, 2)}, &snapshot) == none
    explicit_item := CompletionItem{label: 'label'.to_owned(), text_edit: CompletionTextEdit{replace: i_range(0, 1), new_text: 'explicit'.to_owned()}}
    assert (completion_text_edit(&explicit_item, defaults.clone()) or { panic('missing explicit') }).new_text == 'explicit'
    without_text_edit_text := CompletionItem{label: 'label'.to_owned(), insert_text: 'ignored'.to_owned()}
    assert (completion_text_edit(&without_text_edit_text, defaults.clone()) or { panic('missing default') }).new_text == 'label'
}

fn test_completions_filter_bad_ranges_share_defaults_and_normalize_edits() {
    buffer := i_buffer('a😀b'.to_owned())
    host := i_host()
    command := Command{kind: .completions, anchor: buffer.snapshot().anchor_after(Point{column: 3})}
    message := LspCompletionResponse{defaults: CompletionDefaults{data: JsonData{encoded: '{"default":1}'.to_owned()}}, items: [
        CompletionItem{label: 'valid'.to_owned(), text_edit: CompletionTextEdit{replace: i_range(1, 3), new_text: 'a\r\nb\rc'.to_owned()}},
        CompletionItem{label: 'invalid'.to_owned(), text_edit: CompletionTextEdit{replace: i_range(1, 2), new_text: 'bad'.to_owned()}},
        CompletionItem{label: 'fallback'.to_owned(), insert_text: 'replacement'.to_owned(), data: JsonData{encoded: '{"own":2}'.to_owned()}},
    ]}
    response := completions_from_lsp(&command, &message, &host, &buffer, 7) or { panic(err) }
    assert response.is_incomplete && response.completions.len == 2
    assert response.completions[0].new_text == 'a\nb\nc'
    assert (response.completions[0].item.data or { panic('missing default') }).encoded == '{"default":1}'
    assert (response.completions[1].item.data or { panic('missing item data') }).encoded == '{"own":2}'
    assert response.completions[1].new_text == 'replacement'
    first := response.completions[0].cloned_defaults() or { panic('missing shared defaults') }
    second := response.completions[1].cloned_defaults() or { panic('missing shared defaults') }
    assert first.owner.strong_count() >= 4
    assert first.get().data == second.get().data
}

fn test_completion_prefix_revalidation_rejects_deleted_separator_join() {
    original := i_snapshot('foo bar'.to_owned())
    token := new_requested_completion_token(original.anchor_after(Point{column: 6}), &original) or { panic(err) }
    assert token.prefix.start.offset == 4 && token.prefix.start.bias == .right
    changed := Snapshot{id: 40, generation: 2, text: 'foobar'.to_owned(), version: Version{entries: [VersionEntry{replica_id: 1, timestamp: 3}]}, anchor_resolver: i_shifted_anchor, anchor_validity: i_shifted_validity, word_classifier: plain_word_classifier, surrounding_word: plain_surrounding_word}
    assert token.fallback_ranges(&changed) == none
    mut responses := [CompletionResponse{completions: [
        Completion{item: CompletionItem{label: 'inferred'.to_owned()}},
        Completion{item: CompletionItem{label: 'explicit'.to_owned(), text_edit: CompletionTextEdit{replace: i_range(0, 1)}}},
        Completion{is_lsp: false, item: CompletionItem{label: 'local'.to_owned()}},
    ]}]
    token.retain_valid_completions(mut responses, &changed)
    assert responses[0].is_incomplete && responses[0].completions.len == 2
    assert responses[0].completions[0].item.label == 'explicit' && responses[0].completions[1].item.label == 'local'
}

fn test_completion_prefix_revalidation_updates_fallback_ranges() {
    original := i_snapshot('alpha'.to_owned())
    token := new_requested_completion_token(original.anchor_after(Point{column: 2}), &original) or { panic(err) }
    mut changed := original.clone()
    changed.version = Version{entries: [VersionEntry{replica_id: 1, timestamp: 3}]}
    mut responses := [CompletionResponse{completions: [Completion{item: CompletionItem{label: 'replacement'.to_owned()}}]}]
    token.retain_valid_completions(mut responses, &changed)
    assert responses[0].completions.len == 1 && !responses[0].is_incomplete
    assert responses[0].completions[0].replace_range.end.offset == 5
    assert (responses[0].completions[0].insert_range or { panic('missing insert range') }).end.offset == 2
}

fn test_inlay_bias_kind_padding_and_surrounding_word() {
    snapshot := i_snapshot('&str value'.to_owned())
    _, type_bias := hint_position_and_bias(&LspInlayHint{position: Point{column: 1}, kind: 1}, &snapshot) or { panic(err) }
    _, parameter_bias := hint_position_and_bias(&LspInlayHint{position: Point{column: 1}, kind: 2}, &snapshot) or { panic(err) }
    _, suffix_bias := hint_position_and_bias(&LspInlayHint{position: Point{column: 1}, padding_left: true}, &snapshot) or { panic(err) }
    _, prefix_bias := hint_position_and_bias(&LspInlayHint{position: Point{column: 4}, padding_right: true}, &snapshot) or { panic(err) }
    _, word_end_bias := hint_position_and_bias(&LspInlayHint{position: Point{column: 4}}, &snapshot) or { panic(err) }
    _, word_start_bias := hint_position_and_bias(&LspInlayHint{position: Point{column: 1}}, &snapshot) or { panic(err) }
    assert type_bias == .right && parameter_bias == .left && suffix_bias == .right && prefix_bias == .left
    assert word_end_bias == .right && word_start_bias == .left
    assert project_hint_kind(99) == none
}

fn test_inlay_edits_sort_merge_normalize_and_preserve_empty_anchor() {
    snapshot := i_snapshot('abcdef'.to_owned())
    position := snapshot.anchor_after(Point{column: 3})
    hint := lsp_to_project_hint(LspInlayHint{kind: 1, label: LspInlayLabel{text: ': Type'.to_owned()}, padding_left: true, padding_right: true, text_edits: [
        TextEdit{range: i_range(2, 3), new_text: 'b\r\n'.to_owned()}, TextEdit{range: i_range(0, 2), new_text: 'a'.to_owned()}, TextEdit{range: i_range(5, 5), new_text: '!'.to_owned()},
    ]}, position, &snapshot, 7, ResolveState{}, true) or { panic(err) }
    edits := if value := hint.text_edits { value.clone() } else { panic('missing edits') }
    assert edits.edits.len == 2 && edits.edits[0].new_text == 'ab\n'
    assert edits.edits[0].range.start.offset == 0 && edits.edits[0].range.end.offset == 3
    assert edits.edits[1].range.start == edits.edits[1].range.end && edits.edits[1].range.start.bias == .right
    assert edits.buffer_version == snapshot.version
    assert !hint.padding_left && hint.padding_right
    if _ := lsp_to_project_hint(LspInlayHint{text_edits: [TextEdit{range: i_range(0, 3)}, TextEdit{range: i_range(2, 4)}]}, position, &snapshot, 7, ResolveState{}, false) { assert false } else { assert err.msg() == 'overlapping inlay hint text edits' }
    if _ := lsp_to_project_hint(LspInlayHint{text_edits: [TextEdit{range: i_range(4, 2)}]}, position, &snapshot, 7, ResolveState{}, false) { assert false } else { assert err.msg().contains('invalid inlay hint text edit range') }
}

fn test_inlay_roundtrip_json_resolve_tooltips_and_server_locations() {
    snapshot := i_snapshot('abcdef'.to_owned())
    host := i_host()
    inlay := lsp_to_project_hint(LspInlayHint{kind: 2, label: LspInlayLabel{kind: .parts, parts: [LspLabelPart{value: 'parameter:'.to_owned(), tooltip: Tooltip{is_markup: true, content: Markup{kind: .markdown, value: '**help**'.to_owned()}}, location: LspLocation{uri: 'file:///target'.to_owned(), range: i_range(1, 2)}}]}, text_edits: [TextEdit{range: i_range(0, 0), new_text: '!'.to_owned()}]}, snapshot.anchor_before(Point{column: 1}), &snapshot, 7, ResolveState{kind: .can_resolve, server_id: 7, data: JsonData{encoded: '{"id":8}'.to_owned()}}, false) or { panic(err) }
    hint_wire := project_to_proto_hint(inlay, &host) or { panic(err) }
    assert hint_wire.kind or { '' } == 'parameter'
    hint_decoded := proto_to_project_hint(hint_wire, &host) or { panic(err) }
    assert hint_decoded.resolve_state.kind == .can_resolve && hint_decoded.resolve_state.server_id == 7
    assert (hint_decoded.resolve_state.data or { panic('missing resolve data') }).encoded == '{"id":8}'
    assert (hint_decoded.label.parts[0].location or { panic('missing location') }).server_id == 7
    restored := project_to_lsp_hint(hint_decoded, &snapshot) or { panic(err) }
    assert restored.kind or { 0 } == 2 && restored.label.parts[0].location != none
    assert (restored.text_edits or { panic('missing edits') })[0].range == i_range(0, 0)
}

fn test_inlay_protocol_null_data_missing_label_and_invalid_resolve() {
    host := i_host()
    position := Anchor{buffer_id: 40}
    null_hint := proto_to_project_hint(ProtoInlayHint{position: position, label: ProtoInlayLabel{text: 'hint'.to_owned()}, resolve_state: ProtoResolveState{state: 1, lsp: ProtoLspResolveState{server_id: 7, value: 'null'.to_owned()}}}, &host) or { panic(err) }
    assert null_hint.resolve_state.data == none
    if _ := proto_to_project_hint(ProtoInlayHint{position: position, resolve_state: ProtoResolveState{}}, &host) { assert false } else { assert err.msg() == 'missing label' }
    if _ := proto_to_project_hint(ProtoInlayHint{position: position, resolve_state: ProtoResolveState{state: 9}}, &host) { assert false } else { assert err.msg().contains('Unexpected resolve state') }
    if _ := proto_to_project_hint(ProtoInlayHint{position: position, resolve_state: ProtoResolveState{state: 1}}, &host) { assert false } else { assert err.msg().contains('No lsp resolve data') }
    // Rust parses even an unused LSP resolve payload before discarding it.
    if _ := proto_to_project_hint(ProtoInlayHint{position: position, resolve_state: ProtoResolveState{state: 0, lsp: ProtoLspResolveState{value: '{bad'.to_owned()}}}, &host) { assert false }
}

fn test_inlay_version_wait_joins_every_text_edit_clock() {
    i_wait_replica_one = 0
    i_wait_replica_two = 0
    host := i_host()
    buffer := i_buffer('text'.to_owned())
    hints := [ProtoInlayHint{text_edits: ProtoInlayEdits{buffer_version: Version{entries: [VersionEntry{replica_id: 1, timestamp: 5}]}}}, ProtoInlayHint{text_edits: ProtoInlayEdits{buffer_version: Version{entries: [VersionEntry{replica_id: 2, timestamp: 9}]}}}]
    completed := wait_for_hints_version(hints, &Version{entries: [VersionEntry{replica_id: 1, timestamp: 3}]}, &buffer, &host) or { panic(err) }
    assert i_wait_replica_one == 5 && i_wait_replica_two == 9
    assert completed.snapshot().version.observes(&Version{entries: [VersionEntry{replica_id: 2, timestamp: 9}]})
}

fn test_inlay_to_lsp_rejects_invalid_anchors_and_drops_code_tooltip() {
    snapshot := i_snapshot('abc'.to_owned())
    if _ := project_to_lsp_hint(InlayHint{position: Anchor{buffer_id: 99}}, &snapshot) { assert false } else { assert err.msg() == 'invalid inlay hint position anchor' }
    hint := InlayHint{position: snapshot.anchor_before(Point{}), tooltip: Tooltip{is_markup: true, content: Markup{kind: .code, value: 'code'.to_owned()}}, resolve_state: ResolveState{kind: .resolving, data: JsonData{encoded: '{}'.to_owned()}}}
    restored_hint := project_to_lsp_hint(hint, &snapshot) or { panic(err) }
    assert restored_hint.tooltip == none && restored_hint.data == none
}
