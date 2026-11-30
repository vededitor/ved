// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

__global l_releases [5]int
__global l_language_count_before_wait u64
__global l_retained_language_seen bool
fn l_release(id u64) { l_releases[int(id)]++ }
fn l_reset() { l_releases = [5]int{} }
fn l_buffer() BufferHandle {
    language := new_language(LanguageResource{name: 'V'.to_owned(), native_id: 4, release: l_release})
    return new_buffer(Snapshot{id: 40, text: 'owned text'.to_owned(), language: some_language(language)}, 1, l_release) or { panic(err) }
}
fn l_server() ServerHandle { return new_server(ServerData{id: 7, adapter_name: 'fixture'.to_owned(), native_id: 2, release: l_release, capabilities: Capabilities{providers: {CommandKind.hover: Provider{kind: .enabled}}}}) or { panic(err) } }
fn l_host() Host { return new_host(HostAdapters{id: 3, release: l_release}) }
fn l_consume_buffer(buffer BufferHandle) { assert buffer.snapshot().text == 'owned text' }
fn l_consume_hover(hover Hover) { assert hover.language.is_some() && hover.language.name() == 'V' }
fn l_consume_link(link LocationLink) { assert link.target.buffer.snapshot().text == 'owned text' }
fn l_consume_location(location Location) { assert location.buffer.snapshot().text == 'owned text' }

fn l_observe_execution(execution &Execution) { view := execution.buffer_view(); assert view.snapshot.text == 'owned text' }

fn l_execution_survivor() BufferHandle {
    buffer := l_buffer()
    survivor := buffer.clone()
    execution := new_execution(Command{kind: .document_highlights}, buffer, l_server(), l_host())
    l_observe_execution(&execution)
    response := execution.finish(LspResponse{highlights: [LspHighlight{range: PointRange{start: Point{}, end: Point{column: 5}}}]}) or { panic(err) }
    assert response.highlights.len == 1 && response.highlights[0].range.end.offset == 5
    assert l_releases[1] == 0 && l_releases[4] == 0
    return survivor
}
fn test_execution_owner_releases_server_host_and_keeps_buffer_clone_alive() {
    l_reset()
    survivor := l_execution_survivor()
    assert l_releases[2] == 1 && l_releases[3] == 1, '${l_releases}'
    assert l_releases[1] == 0 && l_releases[4] == 0
    l_consume_buffer(survivor)
    assert l_releases[1] == 1, '${l_releases}'
    assert l_releases[4] == 1, '${l_releases}'
}

fn l_hover_survivor() Hover {
    buffer := l_buffer()
    hover := hover_from_lsp(LspHover{marked_strings: [LspMarkedString{text: 'help'.to_owned()}]}, &buffer)
    return hover
}
fn test_hover_retains_language_owner_after_buffer_is_released() {
    l_reset()
    hover := l_hover_survivor()
    assert l_releases[1] == 1 && l_releases[4] == 0
    l_consume_hover(hover)
    assert l_releases[4] == 1
}

fn l_link_survivor() LocationLink {
    buffer := l_buffer()
    return LocationLink{origin: some_location(Location{buffer: buffer.clone()}), target: Location{buffer: buffer.clone()}}
}
fn l_origin_survivor() Location {
    link := l_link_survivor()
    return link.origin.to_owned() or { panic('missing origin') }
}
fn test_location_origin_and_target_clones_release_one_native_buffer() {
    l_reset()
    link := l_link_survivor()
    assert l_releases[1] == 0 && l_releases[4] == 0
    assert link.target.buffer.owner.strong_count() == 2
    l_consume_link(link)
    assert l_releases[1] == 1, '${l_releases}'
    assert l_releases[4] == 1, '${l_releases}'
    l_reset()
    origin := l_origin_survivor()
    assert l_releases[1] == 0 && l_releases[4] == 0
    assert origin.buffer.owner.strong_count() == 1
    l_consume_location(origin)
    assert l_releases[1] == 1 && l_releases[4] == 1
}

fn l_failed_execution() {
    execution := new_execution(Command{kind: .definitions}, l_buffer(), l_server(), l_host())
    if _ := execution.finish(LspResponse{}) { assert false } else { assert err.msg().contains('no language server found for buffer') }
}
fn test_failed_continuation_releases_every_native_owner() {
    l_reset()
    l_failed_execution()
    assert l_releases[1] == 1 && l_releases[2] == 1 && l_releases[3] == 1 && l_releases[4] == 1, '${l_releases}'
}

fn l_remote_response_completion() {
    execution := new_proto_execution(Command{kind: .semantic_tokens_full}, l_buffer(), l_host())
    response := execution.finish(ProtoResponse{token_data: [u32(0), 0, 3, 1, 0]}) or { panic(err) }
    assert response.tokens.kind == .full && response.tokens.data.len == 5
}
fn l_remote_request_completion() {
    execution := new_request_execution(ProtoRequest{kind: .document_color}, l_buffer(), l_host())
    command := execution.finish() or { panic(err) }
    assert command.kind == .document_color
}
fn test_remote_request_and_response_continuations_release_native_owners() {
    l_reset()
    l_remote_response_completion()
    assert l_releases[1] == 1 && l_releases[3] == 1 && l_releases[4] == 1, '${l_releases}'
    l_remote_request_completion()
    assert l_releases[1] == 2 && l_releases[3] == 2 && l_releases[4] == 2
}

fn l_observe_defaults(defaults SharedCompletionDefaults) { assert defaults.owner.strong_count() == 2; assert (defaults.get().data or { panic('missing data') }).encoded == '{"shared":true}' }
fn test_completion_defaults_clone_uses_real_reference_counting() {
    defaults := shared_completion_defaults(CompletionDefaults{data: JsonData{encoded: '{"shared":true}'.to_owned()}})
    assert defaults.owner.strong_count() == 1
    l_observe_defaults(defaults.clone())
    assert defaults.owner.strong_count() == 1
}

fn test_missing_other_module_adapters_report_errors() {
    host := new_host(HostAdapters{})
    uri := 'file:///missing'
    if _ := host.open_buffer(&uri, 7) { assert false } else { assert err.msg() == 'missing adapter: open_local_buffer_via_lsp' }
    if _ := host.remote_buffer(40) { assert false } else { assert err.msg() == 'missing adapter: wait_for_remote_buffer' }
    if _ := host.server_for_id(7) { assert false } else { assert err.msg() == 'missing adapter: language_server_for_id' }
}

fn test_rejected_native_resources_release_transferred_leases() {
    l_reset()
    if _ := new_buffer(Snapshot{}, 1, l_release) { assert false } else { assert err.msg() == 'invalid buffer id' }
    if _ := new_server(ServerData{native_id: 2, release: l_release, adapter_name: 'invalid'.to_owned(), capabilities: Capabilities{execute_commands: ['owned'.to_owned()]}}) { assert false } else { assert err.msg() == 'invalid language server id' }
    assert l_releases[1] == 1 && l_releases[2] == 1
}

fn l_language_count(snapshot &Snapshot) u64 {
    if snapshot.language.is_some() { return snapshot.language.handles[0].owner.strong_count() }
    return 0
}
fn l_language_changing_wait(_ u64, buffer &BufferHandle, anchors []Anchor) !BufferHandle {
    l_retained_language_seen = l_language_count(buffer.snapshot()) > l_language_count_before_wait
    assert anchors.len == 2
    changed_language := new_language(LanguageResource{name: 'changed language'.to_owned()})
    return new_buffer(Snapshot{id: buffer.id(), generation: 99, text: buffer.snapshot().text.clone(), language: some_language(changed_language)}, 0, no_release)
}
fn test_hover_captures_language_owner_before_anchor_wait() {
    l_reset()
    l_retained_language_seen = false
    buffer := l_buffer()
    l_language_count_before_wait = l_language_count(buffer.snapshot())
    host := new_host(HostAdapters{wait_anchors: l_language_changing_wait})
    response := Command{kind: .hover}.response_from_proto(ProtoResponse{hover_contents: [ProtoHoverBlock{text: 'help'.to_owned()}], start: Anchor{buffer_id: 40, generation: 99}, end: Anchor{buffer_id: 40, generation: 99, offset: 5}}, &host, &buffer) or { panic(err) }
    assert l_retained_language_seen
    if hover := response.hover {
        assert hover.language.is_some() && hover.language.name() == 'V'
    } else { assert false }
}

struct LSerializedCallRequests {
    lsp LspRequest
    proto ProtoRequest
}
fn l_call_symbol_identity(kind int) int { return kind }
fn l_assert_call_request_contents(requests &LSerializedCallRequests, kind CommandKind) {
    assert requests.lsp.kind == kind && requests.proto.kind == kind
    lsp_item := requests.lsp.item or { panic('missing LSP call item') }
    proto_item := requests.proto.item or { panic('missing protobuf call item') }
    assert lsp_item.name == 'owned caller' && proto_item.name == 'owned caller'
    assert lsp_item.detail or { '' } == 'owned detail'
    assert proto_item.detail or { '' } == 'owned detail'
    assert (lsp_item.data or { panic('missing LSP data') }).encoded == '{"call":7}'
    assert (proto_item.data or { panic('missing protobuf data') }).bytestr() == '{"call":7}'
}
fn l_assert_call_item_clones(command &Command) {
    original_count := command.item.values[0].buffer.owner.strong_count()
    cloned_command := command.clone()
    assert cloned_command.item.is_some()
    assert cloned_command.item.values[0].buffer.owner.strong_count() == original_count + 1
    copied_item := cloned_command.item.copy_value() or { panic('missing copied call item') }
    assert copied_item.buffer.id() == 40 && copied_item.name == 'owned caller'
    assert copied_item.buffer.owner.strong_count() == original_count + 2
}
fn l_serialized_call_requests(kind CommandKind) LSerializedCallRequests {
    buffer := l_buffer()
    range := AnchorRange{start: Anchor{buffer_id: 40}, end: Anchor{buffer_id: 40, offset: 5}}
    command := Command{kind: kind, item: some_call_hierarchy_item(CallHierarchyItem{buffer: buffer.clone(), server_id: 7, name: 'owned caller'.to_owned(), kind: 2, detail: 'owned detail'.to_owned(), data: JsonData{encoded: '{"call":7}'.to_owned()}, range: range, selection_range: range})}
    l_assert_call_item_clones(&command)
    assert buffer.owner.strong_count() == 2
    server := l_server()
    host := new_host(HostAdapters{id: 3, release: l_release, symbol_from_lsp: l_call_symbol_identity, symbol_to_proto: l_call_symbol_identity, symbol_from_proto: l_call_symbol_identity, symbol_to_lsp: l_call_symbol_identity})
    path := '/workspace/caller.v'
    first := LSerializedCallRequests{lsp: command.to_lsp(&path, &buffer, &server) or { panic(err) }, proto: command.to_proto(11, &buffer, &host)}
    second := LSerializedCallRequests{lsp: command.to_lsp(&path, &buffer, &server) or { panic(err) }, proto: command.to_proto(11, &buffer, &host)}
    l_assert_call_request_contents(&first, kind)
    l_assert_call_request_contents(&second, kind)
    decoded_command := command_from_proto(second.proto.clone(), &buffer, &host) or { panic(err) }
    assert decoded_command.kind == kind && decoded_command.item.is_some()
    decoded_request := decoded_command.to_lsp(&path, &buffer, &server) or { panic(err) }
    assert (decoded_request.item or { panic('missing decoded call item') }).name == 'owned caller'
    assert command.kind == kind && buffer.snapshot().text == 'owned text'
    assert l_releases[1] == 0 && l_releases[4] == 0
    return second
}
fn test_call_hierarchy_serialization_preserves_borrowed_item_and_final_release() {
    for kind in [CommandKind.incoming_calls, .outgoing_calls] {
        l_reset()
        requests := l_serialized_call_requests(kind)
        assert l_releases[1] == 1 && l_releases[2] == 1 && l_releases[3] == 1 && l_releases[4] == 1, '${kind}: ${l_releases}'
        l_assert_call_request_contents(&requests, kind)
    }
}
