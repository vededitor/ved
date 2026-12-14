// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

fn (project &Project) guarded_lsp(op NativeOp, arguments NativeRequest) !NativeReply {
	guard := project.retain_remotely_created_models()!
	_ = &guard
	// guard is dropped on both success and error after the native future settles.
	return project.call(.lsp, op, arguments)
}

pub fn (project &Project) definitions(buffer &Buffer, position Point) ![]LocationLink {
	reply := project.guarded_lsp(.definitions, NativeRequest{ buffer: buffer.clone(), point: position })!
	return reply.links.clone()
}

pub fn (project &Project) declarations(buffer &Buffer, position Point) ![]LocationLink {
	reply := project.guarded_lsp(.declarations, NativeRequest{ buffer: buffer.clone(), point: position })!
	return reply.links.clone()
}

pub fn (project &Project) type_definitions(buffer &Buffer, position Point) ![]LocationLink {
	reply := project.guarded_lsp(.type_definitions, NativeRequest{ buffer: buffer.clone(), point: position })!
	return reply.links.clone()
}

pub fn (project &Project) implementations(buffer &Buffer, position Point) ![]LocationLink {
	reply := project.guarded_lsp(.implementations, NativeRequest{ buffer: buffer.clone(), point: position })!
	return reply.links.clone()
}

pub fn (project &Project) references(buffer &Buffer, position Point) ![]Location {
	reply := project.guarded_lsp(.references, NativeRequest{ buffer: buffer.clone(), point: position })!
	return reply.locations.clone()
}

pub fn (project &Project) prepare_call_hierarchy(buffer &Buffer, position Point) !NativeReply {
	return project.guarded_lsp(.prepare_call_hierarchy, NativeRequest{ buffer: buffer.clone(), point: position })
}

pub fn (project &Project) incoming_calls(item string) !NativeReply {
	return project.guarded_lsp(.incoming_calls, NativeRequest{ payload: item })
}

pub fn (project &Project) outgoing_calls(item string) !NativeReply {
	return project.guarded_lsp(.outgoing_calls, NativeRequest{ payload: item })
}

pub fn (project &Project) request_lsp(buffer Buffer, server Number, command string, arguments NativeRequest) !NativeReply {
	mut request := arguments
	request.buffer = buffer
	request.optional_id = server
	request.text3 = command
	return project.guarded_lsp(.request_lsp, request)
}

pub fn (project &Project) document_highlights(buffer &Buffer, position Point) ![]DocumentHighlight {
	reply := project.request_lsp(buffer.clone(), Number{}, 'GetDocumentHighlights', NativeRequest{ point: position })!
	return reply.highlights.clone()
}

pub fn (project &Project) document_symbols(buffer &Buffer) ![]DocumentSymbol {
	reply := project.request_lsp(buffer.clone(), Number{}, 'GetDocumentSymbols', NativeRequest{})!
	return reply.document_symbols.clone()
}

pub fn (project &Project) open_buffer_for_symbol(symbol &Symbol) !Buffer {
	reply := project.call(.lsp, .open_buffer_for_symbol, NativeRequest{ symbols: [symbol.clone()] })!
	return require_buffer(&reply)
}

pub fn (project &Project) open_local_buffer_via_lsp(uri string, language_server_id u64) !Buffer {
	reply := project.call(.lsp, .open_local_buffer_via_lsp, NativeRequest{ text: uri, id: language_server_id })!
	return require_buffer(&reply)
}

pub fn (project &Project) open_server_settings() !Buffer {
	guard := project.retain_remotely_created_models()!
	_ = &guard
	if !project.is_via_remote_server() { return error('not an ssh project') }
	reply := project.call(.remote, .open_server_settings, NativeRequest{ id: remote_server_project_id })!
	if reply.id == 0 { return error('invalid buffer id') }
	waiting := project.call(.buffer, .wait_for_remote_buffer, NativeRequest{ id: reply.id })!
	return require_buffer(&waiting)
}

pub fn (project &Project) prepare_rename(buffer Buffer, position Point) !PrepareRenameResponse {
	reply := project.request_lsp(buffer, Number{}, 'PrepareRename', NativeRequest{ point: position })!
	return reply.rename
}

pub fn (project &Project) perform_rename(buffer Buffer, position Point, new_name string, server_id Number) !Transaction {
	mut server := server_id
	if server.present && project.is_local() {
		capable := project.call(.lsp, .language_server_capable_of_lsp_request, NativeRequest{ buffer: buffer.clone(), point: position, text: new_name.clone(), optional_id: server, text3: 'PerformRename', flag: true })!
		if !capable.flag { server = Number{} }
	}
	reply := project.request_lsp(buffer, server, 'PerformRename', NativeRequest{ point: position, text: new_name, flag: true })!
	return reply.transaction.clone()
}

pub fn (project &Project) active_debug_session() ![]ActiveStackFrame {
	position := project.call(.breakpoint, .active_position, NativeRequest{})!
	if position.active_frame.len == 0 { return []ActiveStackFrame{} }
	frame := &position.active_frame[0]
	session := project.call(.dap, .session_by_id, NativeRequest{ id: frame.session_id })!
	if !session.present { return []ActiveStackFrame{} }
	return [ActiveStackFrame{ ...frame, session_name: session.text.clone() }]
}

// project.rs adapted L4740:C137
// The frame's source has already been resolved to a buffer. Its reported path
// end project.rs adapted L4740:C137
// project.rs adapted L4741:C138
// may differ from the local path, for example when debugging a relocated build.
// end project.rs adapted L4741:C138
pub fn (project &Project) debugger_hover(buffer &Buffer, snapshot &DebugSnapshot, position DebugPoint) ![]DebuggerHover {
	active := project.active_debug_session()!
	if active.len == 0 || buffer.id != active[0].buffer_id { return []DebuggerHover{} }
	// Match resolved buffer identity rather than the adapter's possibly relocated
	// source path, as the active frame has already resolved its source to a buffer.
	expression := hovered_debug_expression(snapshot, position) or { return []DebuggerHover{} }
	frame := &active[0]
	reply := project.call(.dap, .evaluate_hover_expression, NativeRequest{ id: frame.session_id, id2: frame.stack_frame_id, text: expression.expression.clone() })!
	if reply.evaluate.len == 0 { return []DebuggerHover{} }
	return [DebuggerHover{ range: expression.range, data: DebuggerHoverData{ session_id: frame.session_id, session_name: frame.session_name.clone(), root: DebuggerHoverVariable.from_evaluate_response(expression.expression.clone(), &reply.evaluate[0]) } }]
}

pub fn (project &Project) load_debugger_hover_children(session_id u64, variables_reference u64) ![]DebuggerHoverVariable {
	session := project.call(.dap, .session_by_id, NativeRequest{ id: session_id })!
	if !session.present { return error('debug session is no longer available') }
	reply := project.call(.dap, .load_hover_children, NativeRequest{ id: session_id, id2: variables_reference })!
	mut children := []DebuggerHoverVariable{}
	for variable in reply.variables {
		children << DebuggerHoverVariable.from_dap_variable(variable.clone())
	}
	return children
}

pub fn (project &Project) inline_values(session Native, active ActiveStackFrame, buffer Buffer, range DebugAnchorRange, snapshot &DebugSnapshot) ![]InlayHint {
	captures := snapshot.debug_variables_query(DebugByteRange{ start: 0, end: range.end.offset })
	row := snapshot.offset_to_point(range.end.offset).row
	locations := provide_inline_values(&captures, snapshot, row)
	reply := project.call(.dap, .resolve_inline_value_locations, NativeRequest{ handles: [session], id: active.stack_frame_id, buffer: buffer, inline_values: locations })!
	return reply.inlays.clone()
}

pub fn (project &Project) any_language_server_supports_inlay_hints(buffer &Buffer) !bool {
	if !buffer.language.present { return false }
	adapters := project.call(.language_registry, .lsp_adapters, NativeRequest{ text: buffer.language.value.clone() })!
	statuses := project.language_server_statuses()!
	for status in statuses {
		if status.name !in adapters.texts { continue }
		capabilities := project.call(.lsp, .server_capabilities, NativeRequest{ id: status.id })!
		for caps in capabilities.capabilities { if caps.inlay_hints { return true } }
	}
	return false
}

pub fn (project &Project) any_language_server_supports_semantic_tokens(buffer &Buffer) !bool {
	if !buffer.language.present { return false }
	adapters := project.call(.language_registry, .lsp_adapters, NativeRequest{ text: buffer.language.value.clone() })!
	statuses := project.language_server_statuses()!
	for status in statuses {
		if status.name !in adapters.texts { continue }
		capabilities := project.call(.lsp, .server_capabilities, NativeRequest{ id: status.id })!
		for caps in capabilities.capabilities { if caps.semantic_tokens { return true } }
	}
	return false
}

pub fn (project &Project) language_server_id_for_name(buffer &Buffer, name &string) !Number {
	if !buffer.language.present { return Number{} }
	adapters := project.call(.language_registry, .lsp_adapters, NativeRequest{ text: buffer.language.value.clone() })!
	if *name !in adapters.texts { return Number{} }
	opened := project.call(.lsp, .language_server_ids_for_opened_buffer, NativeRequest{ id: buffer.id })!
	for status in project.language_server_statuses()! {
		if status.name in adapters.texts && status.name == *name && (!opened.present || status.id in opened.ids) {
			return some_number(status.id)
		}
	}
	return Number{}
}

pub fn (project &Project) available_toolchains(path ProjectPath, language_name string) ![]Toolchain {
	if Service.toolchain.str() !in project.services { return []Toolchain{} }
	reply := project.call(.toolchain, .list_toolchains, NativeRequest{ path: path, text: language_name }) or { return []Toolchain{} }
	return reply.tools.clone()
}

pub fn Project.toolchain_metadata(host &Host, language_name string) !Text {
	language := host.request(NativeRequest{ service: .language_registry, op: .language_for_name, text: language_name }) or { return Text{} }
	if !language.present { return Text{} }
	metadata := host.request(NativeRequest{ service: .language_registry, op: .toolchain_lister_metadata, id: language.id })!
	return Text{metadata.present, metadata.payload.clone()}
}

pub fn (project &Project) add_toolchain(toolchain Toolchain, scope ToolchainScope) ! {
	if Service.toolchain.str() in project.services {
		project.call(.toolchain, .add_toolchain, NativeRequest{ toolchain: toolchain, scope: scope })!
	}
}

pub fn (project &Project) remove_toolchain(toolchain Toolchain, scope ToolchainScope) ! {
	if Service.toolchain.str() in project.services {
		project.call(.toolchain, .remove_toolchain, NativeRequest{ toolchain: toolchain, scope: scope })!
	}
}

pub fn (project &Project) user_toolchains() !NativeReply {
	if Service.toolchain.str() !in project.services { return NativeReply{} }
	return project.call(.toolchain, .user_toolchains, NativeRequest{})
}

pub fn (project &Project) resolve_toolchain(path string, language_name string) !Toolchain {
	if Service.toolchain.str() !in project.services {
		return error('This project does not support toolchains')
	}
	reply := project.call(.toolchain, .resolve_toolchain, NativeRequest{ text: path, text2: language_name })!
	if reply.tools.len == 0 { return error('toolchain resolver returned no toolchain') }
	return reply.tools[0].clone()
}

pub fn (project &Project) activate_toolchain(path ProjectPath, toolchain Toolchain) !bool {
	if Service.toolchain.str() !in project.services { return false }
	reply := project.call(.toolchain, .activate_toolchain, NativeRequest{ path: path, toolchain: toolchain })!
	return reply.present
}

pub fn (project &Project) active_toolchain(path ProjectPath, language_name string) ![]Toolchain {
	if Service.toolchain.str() !in project.services { return []Toolchain{} }
	reply := project.call(.toolchain, .active_toolchain, NativeRequest{ path: path, text: language_name })!
	return reply.tools.clone()
}

pub fn (project &Project) search_impl(query SearchQuery) !NativeReply {
	mut mode := 'local'
	mut project_id := u64(0)
	mut service := Service.client
	if query.opened_only {
		mode = 'opened_only'
	} else if project.is_via_remote_server() {
		mode = 'remote'
		service = .remote
	} else {
		remote := project.remote_id()
		if remote.present && !project.is_local() {
			mode = 'remote'
			project_id = remote.value
		}
	}
	limit := project.call(.search, .max_search_result_files, NativeRequest{})!
	mut models := []Models{}
	if mode == 'remote' { models << project.retained_models.clone() }
	return project.call(.search, .into_search_handle, NativeRequest{ query: query, text: mode, id: project_id, number: limit.number + 1, handles: project.dependencies([
		.buffer,
		.worktree,
		.filesystem,
		service,
	]), models: models })
}

pub fn (project &Project) search(query SearchQuery) ![]SearchResult {
	handle := project.search_impl(query)!
	results := project.call(.search, .search_results, NativeRequest{ id: handle.id })!
	return results.search_results.clone()
}
