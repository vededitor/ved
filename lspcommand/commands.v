// SPDX-License-Identifier: GPL-3.0-or-later
module lspcommand

pub enum ProviderKind { missing disabled enabled options registration }
pub enum FullTokenCapability { missing disabled enabled delta }
pub struct Provider implements IClone {
pub mut:
	kind ProviderKind
	resolve_provider ?bool
	prepare_provider ?bool
	action_kinds ?[]string
	first_trigger_character string
	more_trigger_characters []string
	full_tokens FullTokenCapability
	delta ?bool
}
@[heap]
pub struct Capabilities implements IClone {
pub mut:
	providers map[CommandKind]Provider
	dynamic_code_action_kinds ?[]string
	execute_commands []string
}
pub fn (provider &Provider) supported() bool { return provider.kind !in [.missing, .disabled] }
pub fn (capabilities &Capabilities) provider(kind CommandKind) Provider {
	key := match kind {
		.prepare_rename { CommandKind.rename }
		.edit_prediction_definitions { CommandKind.definitions }
		.edit_prediction_type_definitions { CommandKind.type_definitions }
		.semantic_tokens_delta { CommandKind.semantic_tokens_full }
		else { kind }
	}
	if provider := capabilities.providers[key] { return provider.clone() }
	return Provider{}
}
pub enum QueryKind { first_capable }
// The closed command tag replaces Rust's associated request/response types.
// Every tag retains its command-specific dispatch and wire contract below.
pub struct Command implements IClone {
pub mut:
	kind CommandKind
	position Point
	anchor Anchor
	range AnchorRange
	item OptionalCallHierarchyItem
	new_name string
	push_to_history bool
	server_id ?u64
	context CompletionContext
	kinds ?[]string
	trigger string
	options FormattingOptions
	previous_result_id ?string
	// One static diagnostic_provider does not describe the multiple providers
	// a server may register later; retain the individual registration ID.
	registration_id ?string
	identifier ?string
}
pub struct LspRequest implements IClone {
pub mut:
	kind CommandKind
	method string
	uri string
	position ?Point
	range ?PointRange
	item ?LspCallHierarchyItem
	new_name ?string
	include_declaration bool
	completion_context ?CompletionContext
	diagnostics []Diagnostic
	only ?[]string
	trigger ?string
	formatting_options ?FormattingOptions
	identifier ?string
	previous_result_id ?string
}
pub struct ProtoRequest implements IClone {
pub mut:
	kind CommandKind
	project_id u64
	buffer_id u64
	position ?Anchor
	start ?Anchor
	end ?Anchor
	version Version
	item ?ProtoCallHierarchyItem
	new_name string
	server_id ?u64
	trigger string
	trigger_character ?string
	registration_id ?string
}

pub fn (command &Command) status() ?string { if command.kind == .references { return 'Finding references...'.to_owned() }; return none }
pub fn (command &Command) language_server_to_query() QueryKind { return .first_capable }
// Both static and dynamic capabilities participate in request support.
pub fn (command &Command) check_capabilities(capabilities &Capabilities) bool {
	// Follow-up call requests use server-issued items, which prove support.
	if command.kind in [.incoming_calls, .outgoing_calls] { return true }
	provider := capabilities.provider(command.kind)
	match command.kind {
		.signature_help, .completions, .code_lens, .document_diagnostics, .document_links { return provider.kind != .missing }
		.semantic_tokens_full { return provider.kind != .missing && provider.full_tokens in [.enabled, .delta] }
		// full: true supplies no delta support; full: {delta: true} does.
		.semantic_tokens_delta { return provider.kind != .missing && provider.full_tokens == .delta && (provider.delta or { false }) }
		.on_type_formatting { return supports_on_type_formatting(&command.trigger, capabilities) }
		.code_actions {
			if !provider.supported() { return false }
			// Filter only when both the request and the server name specific kinds.
			if requested := command.kinds {
				supported := supported_code_action_kinds(capabilities)
                if supported.is_some() {
					for requested_kind in requested { if supported.matches(&requested_kind) { return true } }
					return false
				}
			}
			return true
		}
		else { return provider.supported() }
	}
}
// The view borrows the capabilities owner, matching Rust's borrowed kind slice.
// An explicit presence tag keeps the owner loan visible to the pinned checker.
pub struct SupportedActionKinds['a] {
    capabilities &'a Capabilities
    use_static bool
    present bool
}
pub fn supported_code_action_kinds['a](capabilities &'a Capabilities) SupportedActionKinds['a] {
    if provider := capabilities.providers[.code_actions] {
        if provider.kind == .options && provider.action_kinds != none { return SupportedActionKinds{capabilities: capabilities, use_static: true, present: true} }
    }
    return SupportedActionKinds{capabilities: capabilities, present: capabilities.dynamic_code_action_kinds != none}
}
pub fn (view &SupportedActionKinds) is_some() bool { return view.present }
pub fn (view &SupportedActionKinds) len() int {
    if !view.present { return 0 }
    if view.use_static { if provider := view.capabilities.providers[.code_actions] { if kinds := provider.action_kinds { return kinds.len } } }
    if kinds := view.capabilities.dynamic_code_action_kinds { return kinds.len }
    return 0
}
pub fn (view &SupportedActionKinds) matches(requested &string) bool {
    if !view.present { return false }
    if view.use_static {
        if provider := view.capabilities.providers[.code_actions] { if kinds := provider.action_kinds { for kind in kinds { if code_action_kind_matches(requested, &kind) { return true } }; return false } }
    }
    if kinds := view.capabilities.dynamic_code_action_kinds { for kind in kinds { if code_action_kind_matches(requested, &kind) { return true } } }
    return false
}
pub fn can_resolve_actions(capabilities &Capabilities) bool {
	provider := capabilities.provider(.code_actions)
	return provider.kind == .options && (provider.resolve_provider or { false })
}
pub fn can_resolve_completions(capabilities &Capabilities) bool { provider := capabilities.provider(.completions); return provider.kind != .missing && (provider.resolve_provider or { false }) }
pub fn can_resolve_lens(capabilities &Capabilities) bool { provider := capabilities.provider(.code_lens); return provider.kind != .missing && (provider.resolve_provider or { false }) }
pub fn can_resolve_inlays(capabilities &Capabilities) bool { provider := capabilities.provider(.inlay_hints); return provider.kind in [.options, .registration] && (provider.resolve_provider or { false }) }
pub fn inlay_check_capabilities(capabilities &Capabilities) bool { return capabilities.provider(.inlay_hints).supported() }
pub fn check_linked_editing_capabilities(capabilities &Capabilities) bool { return capabilities.provider(.linked_editing_ranges).supported() }
pub fn supports_on_type_formatting(trigger &string, capabilities &Capabilities) bool {
	provider := capabilities.provider(.on_type_formatting)
	if provider.kind == .missing { return false }
	if provider.first_trigger_character.contains(*trigger) { return true }
	for characters in provider.more_trigger_characters { if characters.contains(*trigger) { return true } }
	return false
}
pub fn (command &Command) response_without_request(capabilities []Capabilities) ?PrepareRenameResponse {
	if command.kind != .prepare_rename { return none }
	for item in capabilities {
		provider := item.provider(.rename)
		if provider.kind == .options && (provider.prepare_provider or { false }) { return none }
	}
	return PrepareRenameResponse{status: .only_unprepared_supported}
}

pub fn make_text_document_identifier(path &string) !string { return file_path_to_lsp_url(path)! }
pub fn make_lsp_text_document_position(path &string, position Point) !LspRequest { return LspRequest{uri: make_text_document_identifier(path)!, position: position} }
fn code_action_diagnostics(command &Command, snapshot &Snapshot, server_id u64) ![]Diagnostic {
    start := snapshot.anchor_offset(command.range.start)!
    end := snapshot.anchor_offset(command.range.end)!
    mut diagnostics := []Diagnostic{}
    for entry in snapshot.diagnostics {
        diagnostic_start := snapshot.offset_for_point(entry.diagnostic.range.start, .left)
        diagnostic_end := snapshot.offset_for_point(entry.diagnostic.range.end, .left)
        if diagnostic_end < start || diagnostic_start > end { continue }
        mut diagnostic := entry.diagnostic.clone()
        // LSP markup belongs to its producing server; other servers see text.
        if entry.server_id != server_id { diagnostic.message = Markup{value: diagnostic.message.value.clone()} }
        diagnostics << diagnostic
    }
    return diagnostics
}
pub fn (command &Command) to_lsp(path &string, buffer &BufferHandle, server &ServerHandle) !LspRequest {
    snapshot := buffer.snapshot()
    uri := make_text_document_identifier(path)!
    mut position := ?Point(none)
    mut range := ?PointRange(none)
    mut item := ?LspCallHierarchyItem(none)
    mut diagnostics := []Diagnostic{}
    match command.kind {
        .incoming_calls, .outgoing_calls { if !command.item.is_some() { return error('missing item') }; item = call_hierarchy_item_to_lsp(&command.item.values[0], path, snapshot)! }
        .completions, .linked_editing_ranges { position = snapshot.anchor_point(command.anchor)! }
        .code_actions { range = range_to_points(command.range, snapshot)!; diagnostics = code_action_diagnostics(command, snapshot, server.id())! }
        .inlay_hints { range = range_to_points(command.range, snapshot)! }
        .semantic_tokens_delta, .document_diagnostics, .document_symbols, .semantic_tokens_full, .code_lens, .document_color, .folding_ranges, .document_links {}
        else { position = command.position }
    }
    return LspRequest{
        kind: command.kind
        method: command.method()
        uri: uri
        position: position
        range: range
        item: item
        diagnostics: diagnostics
        only: if command.kind == .code_actions { command.kinds } else { none }
        new_name: if command.kind == .rename { command.new_name.clone() } else { none }
        include_declaration: command.kind == .references
        completion_context: if command.kind == .completions { command.context.clone() } else { none }
        trigger: if command.kind == .on_type_formatting { command.trigger.clone() } else { none }
        formatting_options: if command.kind == .on_type_formatting { command.options } else { none }
        previous_result_id: if command.kind in [.semantic_tokens_delta, .document_diagnostics] { command.previous_result_id } else { none }
        identifier: if command.kind == .document_diagnostics { command.identifier } else { none }
    }
}
pub fn (command &Command) to_proto(project_id u64, buffer &BufferHandle, host &Host) ProtoRequest {
	if command.kind == .semantic_tokens_delta { panic('Delta requests are never initialted on the remote client side') }
	snapshot := buffer.snapshot()
	mut message := ProtoRequest{kind: command.kind, project_id: project_id, buffer_id: buffer.id()}
	message.version = snapshot.version.clone()
	match command.kind {
		.incoming_calls, .outgoing_calls { if !command.item.is_some() { panic('missing item') }; message.item = call_hierarchy_item_to_proto(&command.item.values[0], buffer.id(), host) }
		.code_actions, .inlay_hints { message.start = command.range.start; message.end = command.range.end }
		.completions, .linked_editing_ranges { message.position = command.anchor }
		.signature_help { message.position = snapshot.anchor_after(command.position) }
		.document_symbols, .semantic_tokens_full, .code_lens, .document_diagnostics, .document_color, .folding_ranges, .document_links {}
		else { message.position = snapshot.anchor_before(command.position) }
	}
	if command.kind in [.rename, .completions, .semantic_tokens_full] { message.server_id = command.server_id }
	if command.kind == .rename { message.new_name = command.new_name.clone() }
	if command.kind == .completions && command.context.trigger_kind == .character { message.trigger_character = command.context.trigger_character }
	if command.kind == .on_type_formatting { message.trigger = command.trigger.clone() }
	return message
}
pub fn buffer_id_from_proto(message &ProtoRequest) !u64 { if message.buffer_id == 0 { return error('invalid buffer id') }; return message.buffer_id }
pub fn command_from_proto(message ProtoRequest, buffer &BufferHandle, host &Host) !Command {
    if message.kind == .semantic_tokens_delta { panic('Delta requests are never initialted on the remote client side') }
    if message.kind == .document_diagnostics { return error('proto::GetDocumentDiagnostics is not expected to be converted from proto directly, as it needs `previous_result_id` fetched first') }
    mut command := Command{kind: message.kind, server_id: message.server_id, new_name: message.new_name.clone(), trigger: message.trigger.clone()}
    if message.kind in [.document_color, .folding_ranges, .document_links] { return command }
    // Validation order matters: ordinary positions and ranges are checked before
    // awaiting the version; signature-help and item requests check afterward.
    mut position := ?Anchor(none)
    match message.kind {
        .code_actions, .inlay_hints { command.range = AnchorRange{start: required_anchor(message.start, 'invalid start')!, end: required_anchor(message.end, 'invalid end')!} }
        .linked_editing_ranges { if message.position == none { return error('invalid position') } }
        .incoming_calls, .outgoing_calls, .signature_help, .document_symbols, .semantic_tokens_full, .code_lens {}
        else { position = required_anchor(message.position, 'invalid position')! }
    }
    // The executor's owned handles retain the entities through each completed
    // await. A host callback supplies the snapshot produced by that await.
    ready := host.wait_version(buffer, &message.version) or {
        if message.kind == .signature_help { return error('waiting for version for buffer ${buffer.id()}: ${err}') }
        return err
    }
    snapshot := ready.snapshot()
    match message.kind {
        .incoming_calls, .outgoing_calls { item := message.item or { return error('missing item') }; command.item = some_call_hierarchy_item(call_hierarchy_item_fields_from_proto(item.clone(), ready.clone(), host)!) }
        .code_actions, .inlay_hints, .document_symbols, .semantic_tokens_full, .code_lens {}
        .signature_help { command.position = snapshot.anchor_point(required_anchor(message.position, 'invalid position')!)! }
        .linked_editing_ranges { anchor := required_anchor(message.position, 'invalid position')!; host.wait_anchors_only(&ready, [anchor])!; command.anchor = anchor }
        .completions { anchor := position or { return error('invalid position') }; host.wait_anchors_only(&ready, [anchor])!; command.anchor = anchor }
        else { anchor := position or { return error('invalid position') }; command.position = snapshot.anchor_point(anchor)! }
    }
    if message.kind == .completions { command.context = CompletionContext{trigger_kind: if message.trigger_character != none { CompletionTrigger.character } else { CompletionTrigger.invoked }, trigger_character: message.trigger_character} }
    if message.kind == .on_type_formatting { settings := host.formatting_settings(&ready)!; command.options = lsp_formatting_options(&settings) }
    if message.kind == .rename {
        // Only the store running servers judges an ID; other stores forward it
        // upstream so the authoritative store can validate it.
        if server_id := command.server_id { if host.is_local() && !host.server_capable(&ready, server_id, &command)! { command.server_id = none } }
    }
    return command
}
