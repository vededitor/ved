// SPDX-License-Identifier: GPL-3.0-or-later
// Production translation of acp_thread.rs:1183-2200 and 3195-3556.
// Rust Entity/Arc handles become borrowed heap handles; value data is explicitly
// cloned where the source retained ownership. Build with V -ownership.
module acpthread

import strings

// Rust:1183-1211 ToolCall.
pub struct ToolCall implements IClone {
pub mut:
	id                 string
	label              &Markdown = &Markdown{}
	origin             ToolCallOrigin
	title              ?string
	name               ?string
	reported_kind      ?AcpToolKind
	reported_status    ?AcpToolStatus
	meta               ?Metadata
	structured_content []ToolCallContent
	local_status       ?ToolCallStatus
	authorization      ?PermissionRequestId
	locations          []ToolCallLocation
	resolved_locations []?AgentLocation
	raw_input          ?JsonValue
	raw_input_markdown ?&Markdown
	raw_output         ?JsonValue
	raw_output_content ?ToolCallContent
	// Whether the agent accepts `tool_call/cancel` for this tool call.
	advertises_cancel                      bool
	tool_name                              ?string
	subagent_session_info                  ?SubagentSessionInfo
	sandbox_authorization_details          ?SandboxAuthorizationDetails
	sandbox_fallback_authorization_details ?SandboxFallbackAuthorizationDetails
	// Why this terminal command ran without the OS sandbox even though
	// sandboxing was active (see sandbox_not_applied_meta_key). None when
	// the command was sandboxed normally (or sandboxing was off).
	sandbox_not_applied ?SandboxNotAppliedReason
}

pub type PermissionRequestId = string

pub enum PermissionRequestDataKind {
	legacy_tool
	generic
}

pub struct PermissionRequest implements IClone {
pub mut:
	id           PermissionRequestId
	data_kind    PermissionRequestDataKind
	tool_call_id string
	options      PermissionOptions
	kind         AuthorizationKind
	request      AcpRequestPermissionRequest
	respond_tx   &PermissionResponseSender = &PermissionResponseSender{}
}

// Rust:1238 PermissionRequest::legacy_tool_call_id.
pub fn (request &PermissionRequest) legacy_tool_call_id() ?string {
	if request.data_kind == .legacy_tool { return request.tool_call_id.clone() }
	return none
}

// Rust:1245 PermissionRequest::legacy_options.
pub fn (request &PermissionRequest) legacy_options() ?PermissionOptions {
	if request.data_kind == .legacy_tool { return request.options.clone() }
	return none
}

// Rust:1252 PermissionRequest::legacy_kind.
pub fn (request &PermissionRequest) legacy_kind() ?AuthorizationKind {
	if request.data_kind == .legacy_tool { return request.kind }
	return none
}

// Rust:1259 PermissionRequest::generic_request.
pub fn (request &PermissionRequest) generic_request() ?AcpRequestPermissionRequest {
	if request.data_kind == .generic { return request.request.clone() }
	return none
}

pub enum ToolCallOrigin {
	acp_v1
	acp_v2
	native
}

// Rust:1275 ToolCallOrigin::plain_label.
pub fn (origin ToolCallOrigin) plain_label(title ?string, kind AcpToolKind) bool {
	return origin == .acp_v2 || title == none || kind == .execute
}

pub struct ToolCallPatch implements IClone {
pub mut:
	title        Patch[string]
	name         Patch[string]
	kind         Patch[AcpToolKind]
	status       Patch[AcpToolStatus]
	content      Patch[ToolContentPatch]
	locations    Patch[[]ToolCallLocation]
	raw_input    Patch[JsonValue]
	raw_output   Patch[JsonValue]
	capabilities Patch[AcpToolCallCapabilities]
	meta         ToolMetadataPatch
}

pub struct ToolContentPatch implements IClone {
pub mut:
	version ProtocolVersion
	content []AcpToolCallContent
}

pub struct ToolTerminalResolver implements IClone {
pub mut:
	terminals           map[string]&Terminal
	client_managed_only bool
}

// Rust:1305 ToolTerminalResolver::registered.
pub fn registered_tool_terminals(terminals &map[string]&Terminal) ToolTerminalResolver {
	mut handles := map[string]&Terminal{}
	for id, terminal in terminals { handles[id.clone()] = terminal }
	return ToolTerminalResolver{ terminals: handles }
}

// Rust:1312 ToolTerminalResolver::resolve.
pub fn (resolver &ToolTerminalResolver) resolve(id string, cx &App) !&Terminal {
	terminal := resolver.terminals[id] or { return error('Terminal with id `${id}` not found') }
	if resolver.client_managed_only {
		// Process ownership survives completion and does not depend on
		// whether the renderer still has an active PTY.
		if !terminal.is_process_backed() {
			return error('Client-managed tool content cannot reference an agent-owned display terminal')
		}
	}
	return terminal
}

// Rust:1331 ToolContentPatch::prepare.
pub fn (patch &ToolContentPatch) prepare(origin ToolCallOrigin, terminals &ToolTerminalResolver, cx &App) ![]PreparedToolCallContent {
	if patch.version == .v1 { return prepare_tool_content_v1(&patch.content, terminals, cx) }
	return prepare_tool_content_v2(&patch.content, origin, terminals, cx)
}

pub struct ToolMetadataPatch implements IClone {
pub mut:
	version  ProtocolVersion
	legacy   ?Metadata
	protocol Patch[Metadata]
}

// Rust:1351 legacy_tool_field: a missing legacy field means unchanged, not null.
pub fn legacy_tool_field[T](value ?T) Patch[T] {
	if item := value { return Patch[T]{ state: .value, value: item } }
	return Patch[T]{}
}

// Rust:1355 tool_kind_from_v1.
pub fn tool_kind_from_v1(kind AcpToolKind) ?AcpToolKind {
	if kind == .unknown { return none }
	return kind
}

// Rust:1371 tool_status_from_v1.
pub fn tool_status_from_v1(status AcpToolStatus) ?AcpToolStatus {
	return match status {
		.pending, .in_progress, .completed, .failed { status }
		else { none }
	}
}

// Rust:1382 ToolCallPatch::legacy.
pub fn legacy_tool_call_patch(fields &AcpToolCallUpdateFields, meta ?Metadata) ToolCallPatch {
	mut patch := ToolCallPatch{ meta: ToolMetadataPatch{ version: .v1, legacy: meta } }
	if value := fields.title { patch.title = Patch[string]{ state: .value, value: value.clone() } }
	if value := fields.name { patch.name = Patch[string]{ state: .value, value: value.clone() } }
	if value := fields.kind {
		if converted := tool_kind_from_v1(value) {
			patch.kind = Patch[AcpToolKind]{ state: .value, value: converted }
		}
	}
	if value := fields.status {
		if converted := tool_status_from_v1(value) {
			patch.status = Patch[AcpToolStatus]{ state: .value, value: converted }
		}
	}
	if value := fields.content {
		patch.content = Patch[ToolContentPatch]{ state: .value, value: ToolContentPatch{ version: .v1, content: value.clone() } }
	}
	if value := fields.locations {
		patch.locations = Patch[[]ToolCallLocation]{ state: .value, value: value.clone() }
	}
	if value := fields.raw_input {
		patch.raw_input = Patch[JsonValue]{ state: .value, value: json_value_clone(&value) }
	}
	if value := fields.raw_output {
		patch.raw_output = Patch[JsonValue]{ state: .value, value: json_value_clone(&value) }
	}
	return patch
}

// Rust:1401 ToolCallPatch::protocol.
pub fn protocol_tool_call_patch(update &AcpToolCallUpdate) ToolCallPatch {
	return ToolCallPatch{
		title:        Patch[string]{ state: update.title.state, value: update.title.value.clone() }
		name:         Patch[string]{ state: update.name.state, value: update.name.value.clone() }
		kind:         update.kind
		status:       update.status
		content:      Patch[ToolContentPatch]{ state: update.content.state, value: ToolContentPatch{ version: .v2, content: update.content.value.clone() } }
		locations:    Patch[[]ToolCallLocation]{ state: update.locations.state, value: update.locations.value.clone() }
		raw_input:    Patch[JsonValue]{ state: update.raw_input.state, value: json_value_clone(&update.raw_input.value) }
		raw_output:   Patch[JsonValue]{ state: update.raw_output.state, value: json_value_clone(&update.raw_output.value) }
		capabilities: Patch[AcpToolCallCapabilities]{ state: update.capabilities.state, value: update.capabilities.value.clone() }
		meta:         ToolMetadataPatch{ version: .v2, protocol: Patch[Metadata]{ state: update.meta.state, value: update.meta.value.clone() } }
	}
}

// Rust:1420 ToolCall::from_acp.
pub fn tool_call_from_acp(source &AcpToolCallV1, status ?ToolCallStatus, registry &LanguageRegistry, terminals &map[string]&Terminal, mut cx App) !ToolCall {
	patch := legacy_tool_call_patch(&source.fields, metadata_clone(source.meta))
	resolver := registered_tool_terminals(terminals)
	mut call := tool_call_from_patch(source.tool_call_id.clone(), &patch, .acp_v1, registry, &resolver, mut cx)!
	if state := status { call.set_legacy_status(state) }
	return call
}

// Rust:1442 ToolCall::from_patch.
pub fn tool_call_from_patch(id string, patch &ToolCallPatch, origin ToolCallOrigin, registry &LanguageRegistry, terminals &ToolTerminalResolver, mut cx App) !ToolCall {
	mut content := []ToolCallContent{}
	if patch.content.state == .value {
		prepared := patch.content.value.prepare(origin, terminals, &cx)!
		for item in prepared { content << tool_content_from_prepared(&item, registry, mut cx) }
	}
	mut title := ?string(none)
	if patch.title.state == .value { title = patch.title.value.clone() }
	mut name := ?string(none)
	if patch.name.state == .value { name = patch.name.value.clone() }
	mut kind := ?AcpToolKind(none)
	if patch.kind.state == .value { kind = patch.kind.value }
	mut raw_input := ?JsonValue(none)
	mut raw_input_markdown := ?&Markdown(none)
	if patch.raw_input.state == .value {
		raw_input = json_value_clone(&patch.raw_input.value)
		raw_input_markdown = markdown_for_raw_output(&patch.raw_input.value, registry, mut cx)
	}
	mut meta := ?Metadata(none)
	if patch.meta.version == .v1 {
		meta = metadata_clone(patch.meta.legacy)
	} else {
		update := MetadataUpdate{ version: .v2, patch: Patch[Metadata]{ state: patch.meta.protocol.state, value: patch.meta.protocol.value.clone() } }
		update.apply(mut meta)
	}
	mut tool_name := ?string(none)
	if patch.name.state == .value { tool_name = patch.name.value.clone() }
	mut stored_meta := ?Metadata(none)
	mut subagent_info := ?SubagentSessionInfo(none)
	mut authorization_details := ?SandboxAuthorizationDetails(none)
	mut fallback_details := ?SandboxFallbackAuthorizationDetails(none)
	mut not_applied := ?SandboxNotAppliedReason(none)
	if data := meta {
		stored_meta = data.clone()
		if tool_name == none { tool_name = tool_name_from_meta(data.clone()) }
		subagent_info = subagent_session_info_from_meta(data.clone())
		authorization_details = sandbox_authorization_details_from_meta(data.clone())
		fallback_details = sandbox_fallback_authorization_details_from_meta(data.clone())
		not_applied = sandbox_not_applied_from_meta(data.clone())
	}
	mut effective := ?string(none)
	if patch.title.state == .value && patch.title.value.trim_space() != '' {
		effective = patch.title.value.clone()
	}
	mut label_tool_name := ?string(none)
	mut retained_tool_name := ?string(none)
	if data := tool_name {
		label_tool_name = data.clone()
		retained_tool_name = data.clone()
	}
	label := new_tool_label(origin, effective, label_tool_name, kind or { AcpToolKind.other }, registry, mut cx)
	mut result := ToolCall{
		id:                                     id
		label:                                  label
		origin:                                 origin
		title:                                  title
		name:                                   name
		reported_kind:                          kind
		meta:                                   stored_meta
		structured_content:                     content
		raw_input:                              raw_input
		raw_input_markdown:                     raw_input_markdown
		advertises_cancel:                      patch.capabilities.state == .value && patch.capabilities.value.cancel != none
		tool_name:                              retained_tool_name
		subagent_session_info:                  subagent_info
		sandbox_authorization_details:          authorization_details
		sandbox_fallback_authorization_details: fallback_details
		sandbox_not_applied:                    not_applied
	}
	if patch.status.state == .value { result.reported_status = patch.status.value }
	if patch.locations.state == .value { result.locations = patch.locations.value.clone() }
	if patch.raw_output.state == .value {
		result.raw_output = json_value_clone(&patch.raw_output.value)
	}
	result.update_raw_output_content(registry, mut cx)
	return result
}

// Rust:1522 ToolCall::kind.
pub fn (call &ToolCall) kind() AcpToolKind { return call.reported_kind or { AcpToolKind.other } }

// Rust:1528 ToolCall::status.
pub fn (call &ToolCall) status() ToolCallStatus {
	if call.authorization != none { return .waiting_for_confirmation }
	return call.underlying_status()
}

// Rust:1536 ToolCall::authorization_id.
pub fn (call &ToolCall) authorization_id() ?PermissionRequestId {
	if id := call.authorization { return PermissionRequestId(string(id).clone()) }
	return none
}

// Whether Zed may stop this tool call with `tool_call/cancel`: the agent advertises it
// and the tool call hasn't finished.
// Rust:1542 ToolCall::can_cancel.
pub fn (call &ToolCall) can_cancel() bool {
	return call.advertises_cancel && call.underlying_status() in [.pending, .in_progress, .paused]
}

// Rust:1550 ToolCall::underlying_status.
pub fn (call &ToolCall) underlying_status() ToolCallStatus {
	if status := call.local_status { return status }
	return tool_call_status_from_reported(call.reported_status) or { ToolCallStatus.pending }
}

// Rust:1556 ToolCall::permission_status.
pub fn (call &ToolCall) permission_status() ?AcpToolStatus {
	if status := call.local_status { return status.as_acp_status() }
	if status := tool_call_status_from_reported(call.reported_status) {
		return status.as_acp_status()
	}
	return none
}

// Rust:1562 ToolCall::set_legacy_status.
pub fn (mut call ToolCall) set_legacy_status(status ToolCallStatus) {
	if reported := tool_call_status_from_reported(call.reported_status) {
		if reported == status {
			call.local_status = none
			return
		}
	}
	call.local_status = status
}

// Rust:1568 ToolCall::set_local_status.
pub fn (mut call ToolCall) set_local_status(status ToolCallStatus) {
	// An explicit decision survives a later clear of reported information,
	// even if the two statuses happen to agree right now.
	call.local_status = status
}

// Rust:1574 ToolCall::effective_title.
pub fn (call &ToolCall) effective_title() ?string { return nonempty_optional_string(call.title) }

// Rust:1578 ToolCall::label_text.
pub fn tool_label_text(origin ToolCallOrigin, title ?string, tool_name ?string, kind AcpToolKind) string {
	if value := title {
		if origin == .acp_v2 || kind == .execute { return value.clone() }
		if kind == .edit { return escape_tool_markdown(value) }
		if newline := value.index('\n') { return value[..newline] + '…' }
		return value.clone()
	}
	if name := tool_name {
		if name.trim_space() != '' { return name.clone() }
	}
	return 'Tool call'
}

// Rust:1602 ToolCall::new_label.
pub fn new_tool_label(origin ToolCallOrigin, title ?string, tool_name ?string, kind AcpToolKind, registry &LanguageRegistry, mut cx App) &Markdown {
	is_plain := origin == .acp_v2 || title == none || kind == .execute
	text := tool_label_text(origin, title, tool_name, kind)
	mut result := new_markdown(text)
	result.plain_text = is_plain
	return result
}

// Rust:1620 ToolCall::apply_patch.
pub fn (mut call ToolCall) apply_patch(patch &ToolCallPatch, registry &LanguageRegistry, terminals &ToolTerminalResolver, mut cx App) ! {
	legacy_terminal_labels := patch.meta.version == .v1
	if patch.capabilities.state != .undefined {
		call.advertises_cancel = patch.capabilities.state == .value && patch.capabilities.value.cancel != none
	}
	output_changed := patch.content.state != .undefined || patch.raw_output.state != .undefined
	// Completion remains authoritative even when output cannot be displayed;
	// otherwise a finished tool could leave its permission request waiting.
	call.apply_reported_status(patch.status)
	// Prepare all content before changing presentation fields or shared
	// display entities; cloning their handles would not isolate mutations.
	mut prepared := []PreparedToolCallContent{}
	if patch.content.state == .value {
		prepared = patch.content.value.prepare(call.origin, terminals, &cx)!
	}
	was_plain_text := call.origin.plain_label(call.effective_title(), call.kind())
	mut label_changed := patch.title.state != .undefined || patch.kind.state != .undefined
	if patch.kind.state != .undefined {
		call.reported_kind = if patch.kind.state == .value {
			?AcpToolKind(patch.kind.value)
		} else {
			none
		}
	}
	name_changed := patch.name.state != .undefined
	if name_changed {
		call.name = if patch.name.state == .value {
			?string(patch.name.value.clone())
		} else {
			none
		}
	}
	old_tool_name := optional_string_clone(call.tool_name)
	if patch.meta.version == .v1 {
		if name_changed {
			call.tool_name = optional_string_clone(call.name)
		} else if call.tool_name == none {
			call.tool_name = tool_name_from_meta(patch.meta.legacy)
		}
		// Legacy extension hints are sticky; omitted or malformed hints
		// have never cleared values received in an earlier v1 update.
		if value := subagent_session_info_from_meta(patch.meta.legacy) {
			call.subagent_session_info = value
		}
		if value := sandbox_authorization_details_from_meta(patch.meta.legacy) {
			call.sandbox_authorization_details = value
		}
		if value := sandbox_fallback_authorization_details_from_meta(patch.meta.legacy) {
			call.sandbox_fallback_authorization_details = value
		}
		if value := sandbox_not_applied_from_meta(patch.meta.legacy) {
			call.sandbox_not_applied = value
		}
		if patch.meta.legacy != none { call.meta = metadata_clone(patch.meta.legacy) }
	} else {
		cleared := patch.meta.protocol.state == .null
		update := MetadataUpdate{ version: .v2, patch: Patch[Metadata]{ state: patch.meta.protocol.state, value: patch.meta.protocol.value.clone() } }
		changed := update.apply(mut call.meta)
		meta_changed := changed || cleared
		if meta_changed {
			call.subagent_session_info = subagent_session_info_from_meta(call.meta)
			call.sandbox_authorization_details = sandbox_authorization_details_from_meta(call.meta)
			call.sandbox_fallback_authorization_details = sandbox_fallback_authorization_details_from_meta(call.meta)
			call.sandbox_not_applied = sandbox_not_applied_from_meta(call.meta)
		}
		if name_changed || meta_changed {
			call.tool_name = optional_string_clone(call.name)
			if call.tool_name == none { call.tool_name = tool_name_from_meta(call.meta) }
		}
	}
	label_changed = label_changed || call.tool_name != old_tool_name
	if patch.title.state != .undefined {
		call.title = if patch.title.state == .value {
			?string(patch.title.value.clone())
		} else {
			none
		}
		if call.kind() == .execute {
			if title := call.effective_title() {
				// A missing tool title must not overwrite an actual terminal command.
				mut terminals_to_update := call.terminals()
				for mut terminal in terminals_to_update {
					if legacy_terminal_labels || terminal.is_process_backed() {
						terminal.update_command_label(title.clone(), mut cx)
					}
				}
			}
		}
	}
	if label_changed {
		is_plain_text := call.origin.plain_label(call.effective_title(), call.kind())
		if was_plain_text != is_plain_text {
			call.label = new_tool_label(call.origin, call.effective_title(), optional_string_clone(call.tool_name), call.kind(), registry, mut cx)
		} else {
			text := tool_label_text(call.origin, call.effective_title(), optional_string_clone(call.tool_name), call.kind())
			if call.label.source() != text { call.label.reset(text, mut cx) }
		}
	}
	if patch.content.state != .undefined {
		new_content_len := prepared.len
		for index, item in prepared {
			if index < call.structured_content.len {
				call.structured_content[index].update_from_prepared(&item, registry, mut cx)
			} else {
				call.structured_content << tool_content_from_prepared(&item, registry, mut cx)
			}
		}
		call.structured_content.trim(new_content_len)
	}
	if patch.locations.state != .undefined {
		locations := if patch.locations.state == .value {
			patch.locations.value.clone()
		} else {
			[]ToolCallLocation{}
		}
		if call.locations != locations {
			call.locations = locations
			call.resolved_locations.clear()
		}
	}
	if patch.raw_input.state != .undefined {
		mut raw_input := ?JsonValue(none)
		if patch.raw_input.state == .value { raw_input = json_value_clone(&patch.raw_input.value) }
		if !optional_json_equal(call.raw_input, raw_input) {
			mut text := ?string(none)
			if input := raw_input { text = raw_output_text(&input) }
			if value := text {
				if mut markdown := call.raw_input_markdown {
					update_markdown_in_place(mut markdown, value, mut cx)
				} else {
					call.raw_input_markdown = new_deferred_markdown(value, registry, mut cx)
				}
			} else {
				call.raw_input_markdown = none
			}
			call.raw_input = raw_input
		}
	}
	if patch.raw_output.state != .undefined {
		call.raw_output = if patch.raw_output.state == .value {
			?JsonValue(json_value_clone(&patch.raw_output.value))
		} else {
			none
		}
	}
	if output_changed { call.update_raw_output_content(registry, mut cx) }
}

// Rust:1803 ToolCall::append_content.
pub fn (mut call ToolCall) append_content(content &PreparedToolCallContent, registry &LanguageRegistry, mut cx App) {
	last := call.structured_content.len - 1
	if last >= 0 && call.structured_content[last].kind == .text && content.kind == .text {
		text := join_tool_call_text(&content.fragments)
		call.structured_content[last].markdown_handle.append(text, mut cx)
		call.structured_content[last].fragments << content.fragments.clone()
	} else {
		call.structured_content << tool_content_from_prepared(content, registry, mut cx)
	}
	call.update_raw_output_content(registry, mut cx)
}

// Rust:1831 ToolCall::update_raw_output_content.
pub fn (mut call ToolCall) update_raw_output_content(registry &LanguageRegistry, mut cx App) {
	if call.structured_content.len > 0 {
		call.raw_output_content = none
		return
	}
	raw := call.raw_output or {
		call.raw_output_content = none
		return
	}
	text := raw_output_text(&raw) or {
		call.raw_output_content = none
		return
	}
	if old := call.raw_output_content {
		if mut markdown := old.markdown() {
			update_markdown_in_place(mut markdown, text, mut cx)
			return
		}
	}
	markdown := new_deferred_markdown(text, registry, mut cx)
	call.raw_output_content = ToolCallContent{ kind: .content_block, block: content_block_from_markdown(markdown) }
}

// Rust:1860 ToolCall::content. The returned owned slice shares entity handles.
pub fn (call &ToolCall) content() []ToolCallContent {
	if call.structured_content.len > 0 { return call.structured_content.clone() }
	if fallback := call.raw_output_content { return [fallback.clone()] }
	return []ToolCallContent{}
}

// Rust:1871 ToolCall::apply_reported_status.
pub fn (mut call ToolCall) apply_reported_status(status Patch[AcpToolStatus]) {
	match status.state {
		.undefined {}
		.null {
			// Clearing reported information does not resolve a local request
			// or undo a user's local decision.
			call.reported_status = none
		}
		.value {
			if status.value in [.completed, .failed, .cancelled] { call.authorization = none }
			call.reported_status = status.value
			call.local_status = none
		}
	}
}

// Rust:1894 ToolCall::diffs.
pub fn (call &ToolCall) diffs() []&Diff {
	mut result := []&Diff{}
	for content in call.structured_content {
		if content.kind in [.diff, .legacy_diff] { result << content.diff }
	}
	return result
}

// Rust:1905 ToolCall::terminals.
pub fn (call &ToolCall) terminals() []&Terminal {
	mut result := []&Terminal{}
	for content in call.structured_content {
		if content.kind == .terminal { result << content.terminal }
	}
	return result
}

// Rust:1914 ToolCall::is_subagent.
pub fn (call &ToolCall) is_subagent() bool {
	return (call.tool_name or { '' }) == 'spawn_agent' || call.subagent_session_info != none
}

// Rust:1919 ToolCall::to_markdown.
pub fn (call &ToolCall) to_markdown(cx &App) string {
	mut label := call.label.source()
	if call.origin == .acp_v2 || call.effective_title() == none {
		label = escape_tool_markdown(label)
	}
	mut markdown := '**Tool Call: ${label}**\nStatus: ${call.status()}\n\n'
	for content in call.content() { markdown += content.to_markdown(cx) + '\n\n' }
	return markdown
}

// Rust:1934 ToolCall::resolve_location. The external project adapter resolves
// synchronously; callers keep the same error-to-None and per-location ordering.
pub fn resolve_tool_location(location &ToolCallLocation, mut project Project, mut cx App) ?ResolvedLocation {
	mut buffer := Buffer{}
	if path := project.project_path_for_absolute_path(location.path) {
		buffer = project.open_buffer(path) or {
			cx.log_error(err.msg())
			return none
		}
	} else if project.path_style.is_absolute(location.path) {
		buffer = project.open_local_buffer(location.path.clone()) or {
			cx.log_error(err.msg())
			return none
		}
	} else {
		return none
	}
	snapshot := buffer.snapshot()
	mut position := Point{}
	if line := location.line {
		row := if line > 0 { line - 1 } else { u32(0) }
		column := snapshot.indent_size_for_line(row)
		position = snapshot.anchor_before(snapshot.clip_point(Point{ row: row, column: column }))
	}
	return ResolvedLocation{ buffer: buffer, position: position }
}

// Rust:1966 ToolCall::resolve_locations.
pub fn (call &ToolCall) resolve_locations(mut project Project, mut cx App) []?ResolvedLocation {
	mut result := []?ResolvedLocation{}
	for location in call.locations {
		result << resolve_tool_location(&location, mut project, mut cx)
	}
	return result
}

// Separate so we can hold a strong reference to the buffer
// for saving on the thread.
// Rust:1987 ResolvedLocation.
pub struct ResolvedLocation implements IClone {
pub mut:
	buffer   Buffer
	position Anchor
}

// Rust:1992 From<&ResolvedLocation> for AgentLocation.
pub fn (location &ResolvedLocation) agent_location() AgentLocation {
	return AgentLocation{ buffer_id: location.buffer.id.clone(), position: location.position }
}

pub struct SelectedPermissionParams implements IClone {
pub mut:
	// The single Rust variant is Terminal { patterns }.
	patterns []string
}

pub struct SelectedPermissionOutcome implements IClone {
pub mut:
	option_id   string
	option_kind PermissionOptionKind
	params      ?SelectedPermissionParams
}

// Rust:2014 SelectedPermissionOutcome::new.
pub fn new_selected_permission(option_id string, option_kind PermissionOptionKind) SelectedPermissionOutcome {
	return SelectedPermissionOutcome{ option_id: option_id, option_kind: option_kind }
}

// Rust:2025 SelectedPermissionOutcome::params. Consumes the Rust-style builder.
pub fn (outcome SelectedPermissionOutcome) with_params(params ?SelectedPermissionParams) SelectedPermissionOutcome {
	mut result := outcome
	result.params = params
	return result
}

pub enum RequestPermissionOutcomeKind {
	cancelled
	interrupted_by_follow_up
	selected
}

pub struct RequestPermissionOutcome implements IClone {
pub mut:
	kind     RequestPermissionOutcomeKind
	selected SelectedPermissionOutcome
}

// What a WaitingForConfirmation prompt represents semantically.
pub enum AuthorizationKind {
	// The user is granting or denying permission for the tool call to
	// proceed. The selected PermissionOptionKind determines whether the
	// tool call transitions to InProgress (allow) or Rejected (reject).
	// This is the default for tool authorization prompts.
	permission_grant
	// The user is choosing between actions for the tool to take next
	// (for example, "Save" vs "Discard" before editing a dirty buffer).
	// The tool call always transitions to InProgress regardless of the
	// selected PermissionOptionKind; the caller interprets the chosen
	// option_id to decide what to do.
	action_choice
}

pub enum ToolCallStatus {
	// The tool call hasn't started running yet, but we start showing it to
	// the user.
	pending
	// The tool call is waiting for confirmation from the user.
	waiting_for_confirmation
	// The tool call is currently running.
	in_progress
	// The tool call has started but is not running now, until something resumes it.
	paused
	// The tool call completed successfully.
	completed
	// The tool call failed.
	failed
	// The user rejected the tool call.
	rejected
	// The user canceled generation so the tool call was canceled.
	canceled
}

// Rust:2075 From<acp_v1::ToolCallStatus> for ToolCallStatus.
pub fn tool_call_status_from_v1(status AcpToolStatus) ToolCallStatus {
	return tool_call_status_from_reported(tool_status_from_v1(status)) or { ToolCallStatus.pending }
}

// Whether Zed can render a form property. Unknown property types and multi-select items
// can't be rendered.
// Rust:2083 is_renderable_elicitation_property.
pub fn is_renderable_elicitation_property(property &AcpElicitationPropertySchema) bool {
	return match property.kind {
		.text, .number, .integer, .boolean { true }
		.array { property.items in [.text, .titled] }
		else { false }
	}
}

// A form Zed can't render is rejected with -32602 rather than answered with decline or
// cancel, which would report a choice the user never made. Optional properties Zed can't
// render are left out of the form instead.
// Rust:2100 validate_form_schema.
pub fn validate_form_schema(schema &AcpElicitationSchema) ! {
	for name in schema.required {
		property := schema.properties[name] or { return error_with_code('required form property `${name}` is not defined', -32602) }
		if !is_renderable_elicitation_property(&property) {
			return error_with_code('required form property `${name}` has an unsupported type', -32602)
		}
	}
	for name, property in schema.properties {
		if property.kind == .text && property.enum_values != none && property.one_of != none {
			return error_with_code('form property `${name}` sets both `enum` and `oneOf`', -32602)
		}
	}
}

// Lets v1 handlers answer an unknown terminal with -32002, as the protocol's error page asks.
// The data mirrors the sessionId that the error page specifies for unknown sessions.
// Rust:2128 terminal_not_found.
pub fn terminal_not_found(terminal_id string) IError {
	return error_with_code('{"terminalId":${json_string_encode(terminal_id)}}', -32002)
}

// Rust:2135 ToolCallStatus::from_reported.
pub fn tool_call_status_from_reported(status ?AcpToolStatus) ?ToolCallStatus {
	value := status or { return none }
	return match value {
		.pending { ToolCallStatus.pending }
		.in_progress { ToolCallStatus.in_progress }
		.paused { ToolCallStatus.paused }
		.completed { ToolCallStatus.completed }
		.failed { ToolCallStatus.failed }
		.cancelled { ToolCallStatus.canceled }
		// The protocol says to treat an unrecognized status as still in progress.
		.unknown { ToolCallStatus.in_progress }
	}
}

// Rust:2148 ToolCallStatus::as_acp_status.
pub fn (status ToolCallStatus) as_acp_status() ?AcpToolStatus {
	return match status {
		.pending { AcpToolStatus.pending }
		.in_progress { AcpToolStatus.in_progress }
		.paused { AcpToolStatus.paused }
		.completed { AcpToolStatus.completed }
		.failed { AcpToolStatus.failed }
		// A new authorization can retry a locally canceled tool; the
		// incoming request then supplies its continuation status.
		.canceled { none }
		.waiting_for_confirmation, .rejected { none }
	}
}

// Rust:2162 ToolCallStatus::status_after_permission_grant.
pub fn status_after_permission_grant(status AcpToolStatus) ToolCallStatus {
	result := tool_call_status_from_reported(status) or { ToolCallStatus.pending }
	return if result == .pending { .in_progress } else { result }
}

// Rust:2171 Display for ToolCallStatus.
pub fn (status ToolCallStatus) str() string {
	return match status {
		.pending { 'Pending' }
		.waiting_for_confirmation { 'Waiting for confirmation' }
		.in_progress { 'In Progress' }
		.paused { 'Paused' }
		.completed { 'Completed' }
		.failed { 'Failed' }
		.rejected { 'Rejected' }
		.canceled { 'Canceled' }
	}
}

// Rust:2189 elicitation_status_for_response.
pub fn elicitation_status_for_response(response &AcpCreateElicitationResponse) ElicitationStatus {
	return match response.action {
		.accept { ElicitationStatus.accepted }
		.decline { ElicitationStatus.declined }
		else { ElicitationStatus.canceled }
	}
}

// Typed copy helpers used where Rust cloned Option<String> or borrowed JSON.
fn optional_string_clone(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn nonempty_optional_string(value ?string) ?string {
	if text := value {
		if text.trim_space() != '' { return text.clone() }
	}
	return none
}

fn optional_json_equal(left ?JsonValue, right ?JsonValue) bool {
	if a := left {
		if b := right { return a == b }
		return false
	}
	return right == none
}

fn json_string_encode(value string) string {
	return JsonValue(value).json_str()
}

// util::markdown::MarkdownEscaped is external; escaping is implemented directly.
fn escape_tool_markdown(text string) string {
	mut result := strings.new_builder(text.len)
	for r in text.runes() {
		if r in [`\\`, `\x60`, `*`, `_`, `{`, `}`, `[`, `]`, `(`, `)`, `#`, `+`, `-`, `.`, `!`,
			`|`, `>`] {
			result.write_string('\\')
		}
		result.write_rune(r)
	}
	return result.str()
}

// util::markdown::MarkdownCodeBlock chooses a fence longer than embedded fences.
fn markdown_code_block(tag string, text string) string {
	mut longest := 0
	mut run := 0
	for b in text.bytes() {
		if b == `\x60` {
			run++
			if run > longest { longest = run }
		} else {
			run = 0
		}
	}
	fence := '`'.repeat(if longest >= 3 { longest + 1 } else { 3 })
	return '${fence}${tag}\n${text}\n${fence}'
}
