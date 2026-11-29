// SPDX-License-Identifier: GPL-3.0-or-later
// AcpThread production methods from acp_thread.rs:6422-7351.
module acpthread

import rand

// Rust:6422 AcpThread::update_tool_call.
pub fn (mut self AcpThread) update_tool_call(update &ToolCallUpdate, mut cx App) ! {
	match update.kind {
		.v1 {
			id := update.v1.tool_call_id.clone()
			lookup := self.tool_call_index_for_update(id.clone(), mut cx)!
			index := lookup.index or { return }
			if index >= self.entries.len || self.entries[index].kind != .tool_call {
				return error('Tool call entry disappeared while updating')
			}
			patch := legacy_tool_call_patch(&update.v1.fields, metadata_clone(update.v1.meta))
			location_updated := patch.locations.state != .undefined
			authorization_id := self.entries[index].tool_call.authorization_id()
			resolver := registered_tool_terminals(&self.terminals)
			mut apply_error := ''
			self.entries[index].tool_call.apply_patch(&patch, &self.project.languages, &resolver, mut cx) or { apply_error = err.msg() }
			if old_id := authorization_id {
				if !permission_request_matches(self.entries[index].tool_call.authorization_id(), &old_id) {
					self.resolve_permission_request(old_id, RequestPermissionOutcome{ kind: .cancelled }, mut cx)
				}
			}
			if apply_error != '' {
				cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
				return error(apply_error)
			}
			if location_updated { self.resolve_locations(id, mut cx) }
			cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
		}
		.v2 { self.upsert_local_tool_call(&update.v2, mut cx)! }
		.update_diff {
			self.update_tool_call_content(update.diff.id.clone(), ToolCallContent{ kind: .diff, diff: update.diff.diff }, mut cx)!
		}
		.update_terminal {
			self.update_tool_call_content(update.terminal.id.clone(), ToolCallContent{ kind: .terminal, terminal: update.terminal.terminal }, mut cx)!
		}
	}
}

// Rust:6476 AcpThread::tool_call_index_for_update.
pub struct ToolCallIndexLookup {
pub:
	index ?int
}

fn (mut self AcpThread) tool_call_index_for_update(id string, mut cx App) !ToolCallIndexLookup {
	if index := self.index_for_tool_call(id.clone()) { return ToolCallIndexLookup{ index: index } }
	source := AcpToolCallV1{
		tool_call_id: id
		fields:       AcpToolCallUpdateFields{
			title:   'Tool call not found'
			kind:    AcpToolKind.fetch
			status:  AcpToolStatus.failed
			content: [AcpToolCallContent{ kind: .content, content: AcpContent{ content: acp_text('Tool call not found') } }]
		}
	}
	failed := tool_call_from_acp(&source, ToolCallStatus.failed, &self.project.languages, &self.terminals, mut cx)!
	self.push_entry(AgentThreadEntry{ kind: .tool_call, tool_call: failed }, mut cx)
	return ToolCallIndexLookup{}
}

// Rust:6499 AcpThread::update_tool_call_content.
fn (mut self AcpThread) update_tool_call_content(id string, content ToolCallContent, mut cx App) ! {
	lookup := self.tool_call_index_for_update(id, mut cx)!
	index := lookup.index or { return }
	if index >= self.entries.len || self.entries[index].kind != .tool_call {
		return error('Tool call entry disappeared while updating content')
	}
	self.entries[index].tool_call.structured_content = [content]
	self.entries[index].tool_call.update_raw_output_content(&self.project.languages, mut cx)
	cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
}

// Updates a tool call if id matches an existing entry, otherwise inserts a new one.
// Rust:6520 AcpThread::upsert_tool_call.
pub fn (mut self AcpThread) upsert_tool_call(tool_call &AcpToolCallV1, mut cx App) ! {
	mut status := ?ToolCallStatus(none)
	if reported := tool_call.fields.status {
		status = tool_call_status_from_reported(tool_status_from_v1(reported))
	}
	if value := status { self.report_tool_call_completed(value, mut cx) }
	update := AcpToolCallUpdateV1{ tool_call_id: tool_call.tool_call_id.clone(), fields: tool_call.fields.clone(), meta: metadata_clone(tool_call.meta) }
	self.upsert_tool_call_inner(&update, status, mut cx)!
}

// Rust:6532 AcpThread::report_tool_call_completed.
fn (self &AcpThread) report_tool_call_completed(status ToolCallStatus, mut cx App) {
	if status !in [.completed, .failed] { return }
	cx.telemetry << TelemetryEvent{
		name:               'Agent Tool Call Completed'
		agent_telemetry_id: self.connection.telemetry_id.clone()
		session_id:         self.session_info.session_id.clone()
		parent_session_id:  optional_string_clone(self.parent_session_id)
		status:             if status == .completed { 'completed' } else { 'failed' }
	}
}

// Rust:6552 AcpThread::upsert_tool_call_inner.
fn (mut self AcpThread) upsert_tool_call_inner(update &AcpToolCallUpdateV1, status ?ToolCallStatus, mut cx App) ! {
	id := update.tool_call_id.clone()
	// The external ACP TryFrom conversion requires all fields of a newly-created v1 tool.
	if self.index_for_tool_call(id.clone()) == none && update.fields.title == none {
		return error_with_code('title is required for a tool call', -32602)
	}
	patch := legacy_tool_call_patch(&update.fields, metadata_clone(update.meta))
	self.upsert_legacy_behavior_tool_call(id, &patch, status, mut cx)!
}

// Rust:6573 AcpThread::upsert_legacy_behavior_tool_call.
fn (mut self AcpThread) upsert_legacy_behavior_tool_call(id string, patch &ToolCallPatch, status ?ToolCallStatus, mut cx App) ! {
	resolver := registered_tool_terminals(&self.terminals)
	if ix := self.index_for_tool_call(id.clone()) {
		authorization_id := self.entries[ix].tool_call.authorization_id()
		mut apply_error := ''
		self.entries[ix].tool_call.apply_patch(patch, &self.project.languages, &resolver, mut cx) or { apply_error = err.msg() }
		if apply_error == '' {
			if value := status { self.entries[ix].tool_call.set_legacy_status(value) }
		}
		if old_id := authorization_id {
			if !permission_request_matches(self.entries[ix].tool_call.authorization_id(), &old_id) {
				self.resolve_permission_request(old_id, RequestPermissionOutcome{ kind: .cancelled }, mut cx)
			}
		}
		cx.emit(AcpThreadEvent{ kind: .entry_updated, index: ix })
		if apply_error != '' { return error(apply_error) }
	} else {
		if patch.title.state != .value { return error('title is required for a tool call') }
		mut call := tool_call_from_patch(id.clone(), patch, .acp_v1, &self.project.languages, &resolver, mut cx)!
		if value := status { call.set_legacy_status(value) }
		self.push_entry(AgentThreadEntry{ kind: .tool_call, tool_call: call }, mut cx)
	}
	self.resolve_locations(id, mut cx)
}

// Wire updates may create agent-reported display terminals.
// Rust:6632 AcpThread::upsert_wire_tool_call.
pub fn (mut self AcpThread) upsert_wire_tool_call(update &AcpToolCallUpdate, mut cx App) ! {
	if update.content.state == .value {
		for content in update.content.value { self.ensure_tool_content_terminal(&content, mut cx) }
	}
	patch := protocol_tool_call_patch(update)
	self.upsert_tool_call_patch(update.tool_call_id.clone(), &patch, .acp_v2, mut cx)!
}

// In-process updates may reference registered client-managed terminals, but
// must not create or take ownership of agent-reported display terminals.
// Rust:6649 AcpThread::upsert_local_tool_call.
pub fn (mut self AcpThread) upsert_local_tool_call(update &AcpToolCallUpdate, mut cx App) ! {
	patch := protocol_tool_call_patch(update)
	self.upsert_tool_call_patch(update.tool_call_id.clone(), &patch, .native, mut cx)!
}

// Rust:6659 AcpThread::upsert_tool_call_patch.
fn (mut self AcpThread) upsert_tool_call_patch(id string, patch &ToolCallPatch, origin ToolCallOrigin, mut cx App) ! {
	locations_changed := patch.locations.state != .undefined
	if patch.status.state == .value {
		if status := tool_call_status_from_reported(patch.status.value) {
			self.report_tool_call_completed(status, mut cx)
		}
	}
	resolver := ToolTerminalResolver{ terminals: self.terminals.clone(), client_managed_only: origin == .native }
	if index := self.index_for_tool_call(id.clone()) {
		authorization_id := self.entries[index].tool_call.authorization_id()
		mut apply_error := ''
		self.entries[index].tool_call.apply_patch(patch, &self.project.languages, &resolver, mut cx) or { apply_error = err.msg() }
		if old_id := authorization_id {
			if !permission_request_matches(self.entries[index].tool_call.authorization_id(), &old_id) {
				self.resolve_permission_request(old_id, RequestPermissionOutcome{ kind: .cancelled }, mut cx)
			}
		}
		cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
		if apply_error != '' { return error(apply_error) }
	} else {
		call := tool_call_from_patch(id.clone(), patch, origin, &self.project.languages, &resolver, mut cx)!
		self.push_entry(AgentThreadEntry{ kind: .tool_call, tool_call: call }, mut cx)
	}
	if locations_changed { self.resolve_locations(id, mut cx) }
}

// Rust:6697 AcpThread::append_tool_call_content_chunk.
pub fn (mut self AcpThread) append_tool_call_content_chunk(chunk &AcpToolCallContentChunk, mut cx App) ! {
	// Delivery metadata is not retained as history or promoted into aggregate
	// tool/content metadata, matching the message-chunk boundary.
	self.ensure_tool_content_terminal(&chunk.content, mut cx)
	resolver := registered_tool_terminals(&self.terminals)
	content := prepared_tool_content_from_v2(&chunk.content, .acp_v2, &resolver, &cx)!
	id := chunk.tool_call_id.clone()
	if index := self.index_for_tool_call(id.clone()) {
		self.entries[index].tool_call.append_content(&content, &self.project.languages, mut cx)
		cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
	} else {
		patch := protocol_tool_call_patch(&AcpToolCallUpdate{ tool_call_id: id.clone() })
		mut call := tool_call_from_patch(id, &patch, .acp_v2, &self.project.languages, &resolver, mut cx)!
		call.append_content(&content, &self.project.languages, mut cx)
		self.push_entry(AgentThreadEntry{ kind: .tool_call, tool_call: call }, mut cx)
	}
}

// Rust:6737 AcpThread::ensure_tool_content_terminal.
fn (mut self AcpThread) ensure_tool_content_terminal(content &AcpToolCallContent, mut cx App) {
	if content.kind == .terminal {
		self.ensure_display_terminal(content.terminal_id.clone(), mut cx)
	}
}

// Rust:6747 AcpThread::index_for_tool_call.
pub fn (self &AcpThread) index_for_tool_call(id string) ?int {
	for i := self.entries.len - 1; i >= 0; i-- {
		if self.entries[i].kind == .tool_call && self.entries[i].tool_call.id == id { return i }
	}
	return none
}

// The tool call we are looking for is typically the last one, or very close to the end.
// At the moment, it doesn't seem like a hashmap would be a good fit for this use case.
// Rust:6763 AcpThread::tool_call_mut.
pub fn (mut self AcpThread) tool_call_mut(id string) ?(int, &ToolCall) {
	index := self.index_for_tool_call(id) or { return none }
	return index, &self.entries[index].tool_call
}

// Rust:6781 AcpThread::tool_call.
pub fn (self &AcpThread) tool_call(id string) ?(int, &ToolCall) {
	index := self.index_for_tool_call(id) or { return none }
	return index, &self.entries[index].tool_call
}

// The latest tool call that ran the subagent session_id. A resumed subagent has one
// per run, and the latest says how the subagent's current work went.
// Rust:6799 AcpThread::tool_call_for_subagent.
pub fn (self &AcpThread) tool_call_for_subagent(session_id string) ?&ToolCall {
	for i := self.entries.len - 1; i >= 0; i-- {
		if self.entries[i].kind == .tool_call {
			if info := self.entries[i].tool_call.subagent_session_info {
				if info.session_id == session_id { return &self.entries[i].tool_call }
			}
		}
	}
	return none
}

pub struct ToolLocationResolution implements IClone {
pub mut:
	tool_call_id       string
	expected_locations []ToolCallLocation
	resolved_locations []?ResolvedLocation
}

// Rust:6814 AcpThread::resolve_locations. Project opening uses the external adapter;
// completion is a separate method so asynchronous hosts can retain the stale-result guard.
pub fn (mut self AcpThread) resolve_locations(id string, mut cx App) {
	index := self.index_for_tool_call(id.clone()) or { return }
	expected_locations := self.entries[index].tool_call.locations.clone()
	resolved := self.entries[index].tool_call.resolve_locations(mut self.project, mut cx)
	resolution := ToolLocationResolution{ tool_call_id: id, expected_locations: expected_locations, resolved_locations: resolved }
	self.complete_location_resolution(&resolution, mut cx)
}

pub fn (mut self AcpThread) complete_location_resolution(resolution &ToolLocationResolution, mut cx App) {
	index := self.index_for_tool_call(resolution.tool_call_id.clone()) or { return }
	if self.entries[index].tool_call.locations != resolution.expected_locations { return }
	for resolved in resolution.resolved_locations {
		if location := resolved {
			self.shared_buffers[location.buffer.id.clone()] = location.buffer.snapshot()
		}
	}
	if resolution.resolved_locations.len > 0 {
		if location := resolution.resolved_locations.last() {
			mut should_ignore := false
			if current := self.project.agent_location {
				if current.buffer_id == location.buffer.id {
					old_position := current.position
					new_position := location.position
					// Ignore this so that when we get updates from the edit tool
					// the position doesn't reset to the start of line.
					should_ignore = old_position.row == new_position.row && old_position.column > new_position.column
				}
			}
			if !should_ignore && self.parent_session_id == none {
				self.project.agent_location = location.agent_location()
			}
		}
	}
	mut resolved_locations := []?AgentLocation{}
	for resolved in resolution.resolved_locations {
		if location := resolved {
			resolved_locations << ?AgentLocation(location.agent_location())
		} else {
			resolved_locations << ?AgentLocation(none)
		}
	}
	if self.entries[index].tool_call.resolved_locations != resolved_locations {
		self.entries[index].tool_call.resolved_locations = resolved_locations
		cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
	}
}

// Rust:6879 AcpThread::permission_request.
pub fn (self &AcpThread) permission_request(id PermissionRequestId) ?PermissionRequest {
	if request := self.permission_requests[string(id)] { return request.clone() }
	return none
}

// Rust:6883 AcpThread::permission_request_for_tool.
pub fn (self &AcpThread) permission_request_for_tool(tool_call_id string) ?PermissionRequest {
	index := self.index_for_tool_call(tool_call_id) or { return none }
	id := self.entries[index].tool_call.authorization_id() or { return none }
	return self.permission_request(id)
}

// Rust:6891 AcpThread::pending_permission_requests.
pub fn (self &AcpThread) pending_permission_requests() []PermissionRequest {
	mut requests := []PermissionRequest{}
	for id in self.permission_order {
		if request := self.permission_requests[id] { requests << request.clone() }
	}
	return requests
}

// Rust:6895 AcpThread::request_permission.
pub fn (mut self AcpThread) request_permission(request &AcpRequestPermissionRequest, mut cx App) !(PermissionRequestId, PermissionResponseTask) {
	if request.session_id != self.session_info.session_id {
		return error('Permission request belongs to a different session')
	}
	if request.options.options.len == 0 {
		return error('Permission request has no offered options')
	}
	mut ids := map[string]bool{}
	for option in request.options.options {
		if option.id in ids { return error('Permission request has duplicate option IDs') }
		ids[option.id.clone()] = true
	}
	// The protocol applies a tool call subject exactly like a tool_call_update, before
	// the prompt is shown, so the request can anchor to the tool call it describes.
	if subject := request.subject_tool_call { self.upsert_wire_tool_call(&subject, mut cx)! }
	slot := &PermissionResponseSender{}
	id := PermissionRequestId(rand.uuid_v4())
	self.permission_requests[string(id).clone()] = PermissionRequest{ id: PermissionRequestId(string(id).clone()), data_kind: .generic, request: request.clone(), respond_tx: slot }
	self.permission_order << string(id).clone()
	cx.emit(AcpThreadEvent{ kind: .tool_authorization_requested, id: string(id).clone() })
	task := cx.queue_task('permission response ${id}')
	return id, PermissionResponseTask{ slot: slot, task: task }
}

// Rust:6947 AcpThread::select_permission_option.
pub fn (mut self AcpThread) select_permission_option(id PermissionRequestId, option_id string, mut cx App) {
	request := self.permission_request(PermissionRequestId(string(id).clone())) or { return }
	generic := request.generic_request() or { return }
	if generic.options.option_for_id(option_id.clone()) == none {
		cx.log_error('Permission choice is not an offered option')
		return
	}
	mut removed := self.take_permission_request(id, mut cx) or { return }
	if removed.data_kind != .generic { return }
	removed.respond_tx.send_generic(AcpRequestPermissionOutcome{ option_id: option_id }) or {
		cx.log_error('Permission request closed before the outcome was delivered')
	}
}

// Rust:6984 AcpThread::request_tool_call_authorization.
pub fn (mut self AcpThread) request_tool_call_authorization(tool_call &AcpToolCallUpdateV1, options PermissionOptions, kind AuthorizationKind, mut cx App) !PermissionResponseTask {
	_, task := self.request_tool_call_authorization_with_id(tool_call, options, kind, mut cx)!
	return task
}

// Rust:6995 AcpThread::request_tool_call_authorization_with_id.
pub fn (mut self AcpThread) request_tool_call_authorization_with_id(tool_call &AcpToolCallUpdateV1, options PermissionOptions, kind AuthorizationKind, mut cx App) !(PermissionRequestId, PermissionResponseTask) {
	tool_call_id := tool_call.tool_call_id.clone()
	mut current := ?AcpToolStatus(none)
	if index := self.index_for_tool_call(tool_call_id.clone()) {
		current = self.entries[index].tool_call.permission_status()
	}
	if current == none {
		if value := tool_call.fields.status { current = tool_status_from_v1(value) }
	}
	current_status := tool_call_status_from_reported(current) or { ToolCallStatus.pending }
	self.upsert_tool_call_inner(tool_call, current_status, mut cx)!
	return self.install_tool_call_authorization(tool_call_id, options, kind, mut cx)
}

// Rust:7014 AcpThread::request_tool_call_update_authorization.
pub fn (mut self AcpThread) request_tool_call_update_authorization(tool_call &AcpToolCallUpdate, options PermissionOptions, kind AuthorizationKind, mut cx App) !PermissionResponseTask {
	_, task := self.request_tool_call_update_authorization_with_id(tool_call, options, kind, mut cx)!
	return task
}

// Rust:7025 AcpThread::request_tool_call_update_authorization_with_id.
pub fn (mut self AcpThread) request_tool_call_update_authorization_with_id(tool_call &AcpToolCallUpdate, options PermissionOptions, kind AuthorizationKind, mut cx App) !(PermissionRequestId, PermissionResponseTask) {
	tool_call_id := tool_call.tool_call_id.clone()
	mut current := ?AcpToolStatus(none)
	if index := self.index_for_tool_call(tool_call_id.clone()) {
		current = self.entries[index].tool_call.permission_status()
	}
	if current == none && tool_call.status.state == .value { current = tool_call.status.value }
	current_status := tool_call_status_from_reported(current) or { ToolCallStatus.pending }
	self.upsert_local_tool_call(tool_call, mut cx)!
	index := self.index_for_tool_call(tool_call_id.clone()) or { return error('tool call disappeared while requesting authorization') }
	self.entries[index].tool_call.set_local_status(current_status)
	return self.install_tool_call_authorization(tool_call_id, options, kind, mut cx)
}

// Rust:7047 AcpThread::install_tool_call_authorization.
fn (mut self AcpThread) install_tool_call_authorization(tool_call_id string, options PermissionOptions, kind AuthorizationKind, mut cx App) !(PermissionRequestId, PermissionResponseTask) {
	if index := self.index_for_tool_call(tool_call_id.clone()) {
		if previous := self.entries[index].tool_call.authorization_id() {
			self.resolve_permission_request(previous, RequestPermissionOutcome{ kind: .cancelled }, mut cx)
		}
	}
	id := PermissionRequestId(rand.uuid_v4())
	index := self.index_for_tool_call(tool_call_id.clone()) or { return error('tool call disappeared while requesting authorization') }
	// A new explicit request is installed after applying its descriptive
	// fields, preserving the legacy request's captured continuation status.
	self.entries[index].tool_call.authorization = PermissionRequestId(string(id).clone())
	slot := &PermissionResponseSender{}
	self.permission_requests[string(id).clone()] = PermissionRequest{
		id:           PermissionRequestId(string(id).clone())
		data_kind:    .legacy_tool
		tool_call_id: tool_call_id
		options:      options
		kind:         kind
		respond_tx:   slot
	}
	self.permission_order << string(id).clone()
	cx.emit(AcpThreadEvent{ kind: .tool_authorization_requested, id: string(id).clone() })
	task := cx.queue_task('tool authorization response ${id}')
	return id, PermissionResponseTask{ slot: slot, task: task }
}

// Rust:7090 AcpThread::cancel_tool_call_authorization.
pub fn (mut self AcpThread) cancel_tool_call_authorization(id string, mut cx App) {
	index := self.index_for_tool_call(id) or { return }
	request_id := self.entries[index].tool_call.authorization_id() or { return }
	self.cancel_permission_request(request_id, mut cx)
}

// Rust:7104 AcpThread::cancel_permission_request.
pub fn (mut self AcpThread) cancel_permission_request(id PermissionRequestId, mut cx App) {
	self.cancel_permission_request_with_outcome(id, RequestPermissionOutcome{ kind: .cancelled }, mut cx)
}

// Rust:7108 AcpThread::cancel_permission_request_with_outcome.
fn (mut self AcpThread) cancel_permission_request_with_outcome(id PermissionRequestId, outcome RequestPermissionOutcome, mut cx App) {
	request := self.permission_requests[string(id)] or { return }
	if tool_call_id := request.legacy_tool_call_id() {
		if index := self.index_for_tool_call(tool_call_id) {
			if permission_request_matches(self.entries[index].tool_call.authorization_id(), &id) {
				self.entries[index].tool_call.set_local_status(.canceled)
			}
		}
	}
	self.resolve_permission_request(id, outcome, mut cx)
}

// Rust:7126 AcpThread::authorize_tool_call.
pub fn (mut self AcpThread) authorize_tool_call(id string, outcome SelectedPermissionOutcome, mut cx App) {
	index := self.index_for_tool_call(id) or { return }
	request_id := self.entries[index].tool_call.authorization_id() or { return }
	self.authorize_permission_request(request_id, outcome, mut cx)
}

// Rust:7141 AcpThread::authorize_permission_request.
pub fn (mut self AcpThread) authorize_permission_request(id PermissionRequestId, supplied SelectedPermissionOutcome, mut cx App) {
	request := self.permission_requests[string(id)] or { return }
	if request.data_kind != .legacy_tool { return }
	mut outcome := supplied
	option := request.options.option_for_id(outcome.option_id.clone()) or {
		cx.log_error('Permission choice is not an offered option')
		return
	}
	outcome.option_kind = option.kind
	tool_call_id := request.tool_call_id.clone()
	kind := request.kind
	index := self.index_for_tool_call(tool_call_id) or { return }
	if !permission_request_matches(self.entries[index].tool_call.authorization_id(), &id) { return }
	mut new_status := ToolCallStatus.in_progress
	if kind == .permission_grant {
		current_status := self.entries[index].tool_call.permission_status() or { AcpToolStatus.pending }
		match outcome.option_kind {
			.reject_once, .reject_always { new_status = .rejected }
			.allow_once, .allow_always {
				new_status = status_after_permission_grant(current_status)
			}
			.unknown {
				cx.log_error('Cannot authorize a tool with an unknown permission option kind')
				return
			}
		}
	}
	self.entries[index].tool_call.set_local_status(new_status)
	self.resolve_permission_request(id, RequestPermissionOutcome{ kind: .selected, selected: outcome }, mut cx)
}

// Rust:7198 AcpThread::resolve_permission_request.
fn (mut self AcpThread) resolve_permission_request(id PermissionRequestId, outcome RequestPermissionOutcome, mut cx App) {
	mut request := self.take_permission_request(id, mut cx) or { return }
	if request.data_kind == .legacy_tool {
		request.respond_tx.send(outcome) or { cx.log_error('Permission request closed before the outcome was delivered') }
	} else {
		request.respond_tx.send_generic(AcpRequestPermissionOutcome{ cancelled: true }) or { cx.log_error('Permission request closed before the outcome was delivered') }
	}
}

// Rust:7222 AcpThread::take_permission_request.
fn (mut self AcpThread) take_permission_request(id PermissionRequestId, mut cx App) ?PermissionRequest {
	source := self.permission_requests[string(id)] or { return none }
	request := source.clone()
	self.permission_requests.delete(string(id).clone())
	self.permission_order = self.permission_order.filter(it != string(id))
	if tool_call_id := request.legacy_tool_call_id() {
		if index := self.index_for_tool_call(tool_call_id) {
			if permission_request_matches(self.entries[index].tool_call.authorization_id(), &id) {
				self.entries[index].tool_call.authorization = none
				cx.emit(AcpThreadEvent{ kind: .entry_updated, index: index })
			}
		}
	}
	cx.emit(AcpThreadEvent{ kind: .tool_authorization_received, id: string(id).clone() })
	return request
}

// Rust:7239 AcpThread::cancel_generic_permission_requests.
fn (mut self AcpThread) cancel_generic_permission_requests(mut cx App) {
	mut ids := []PermissionRequestId{}
	for _, request in self.permission_requests {
		if request.data_kind == .generic { ids << PermissionRequestId(string(request.id).clone()) }
	}
	for id in ids { self.cancel_permission_request(id, mut cx) }
}

// Rust:7251 AcpThread::request_elicitation.
pub fn (mut self AcpThread) request_elicitation(request ElicitationRequest, mut cx App) !ElicitationResponseTask {
	_, task := self.request_elicitation_with_id(request, mut cx)!
	return task
}

// Rust:7260 AcpThread::request_elicitation_with_id.
pub fn (mut self AcpThread) request_elicitation_with_id(request ElicitationRequest, mut cx App) !(string, ElicitationResponseTask) {
	validate_elicitation_request(&request.request)!
	id, response_rx := self.elicitations.insert_pending_elicitation(request)
	self.push_entry(AgentThreadEntry{ kind: .elicitation, elicitation_id: id.clone() }, mut cx)
	cx.emit(AcpThreadEvent{ kind: .elicitation_requested, id: id.clone() })
	task := elicitation_response_task(response_rx, &cx)
	return id, task
}

// Rust:7276 AcpThread::emit_elicitation_change.
fn emit_thread_elicitation_change(entry_index int, id string, change ElicitationChange, mut cx App) {
	cx.emit(AcpThreadEvent{ kind: .entry_updated, index: entry_index })
	if change == .responded { cx.emit(AcpThreadEvent{ kind: .elicitation_responded, id: id }) }
}

// Rust:7288 AcpThread::respond_to_elicitation.
pub fn (mut self AcpThread) respond_to_elicitation(id string, response AcpCreateElicitationResponse, mut cx App) {
	ix := self.elicitation_entry_ix(id.clone()) or { return }
	if !self.elicitations.respond_to_elicitation_by_id(id.clone(), response) { return }
	emit_thread_elicitation_change(ix, id, .responded, mut cx)
}

// Rust:7304 AcpThread::complete_url_elicitation.
pub fn (mut self AcpThread) complete_url_elicitation(elicitation_id string, mut cx App) {
	entry_id := self.elicitations.entry_id_for_url_elicitation(elicitation_id) or { return }
	ix := self.elicitation_entry_ix(entry_id.clone()) or { return }
	if !self.elicitations.complete_url_elicitation_by_id(entry_id) { return }
	cx.emit(AcpThreadEvent{ kind: .entry_updated, index: ix })
}

// Rust:7325 AcpThread::cancel_elicitation.
pub fn (mut self AcpThread) cancel_elicitation(id string, mut cx App) {
	ix := self.elicitation_entry_ix(id.clone()) or { return }
	change := self.elicitations.cancel_elicitation_by_id(id.clone()) or { return }
	emit_thread_elicitation_change(ix, id, change, mut cx)
}

// Rust:7336 AcpThread::elicitation_entry_ix.
fn (self &AcpThread) elicitation_entry_ix(id string) ?int {
	for i := self.entries.len - 1; i >= 0; i-- {
		if self.entries[i].kind == .elicitation && self.entries[i].elicitation_id == id { return i }
	}
	return none
}

// Rust:7347 AcpThread::elicitation.
pub fn (self &AcpThread) elicitation(id string) ?(int, &Elicitation) {
	index := self.elicitation_entry_ix(id.clone()) or { return none }
	_, entry := self.elicitations.elicitation(id) or { return none }
	return index, entry
}

// Compare a returned owned optional ID with a borrowed existing request ID.
fn permission_request_matches(value ?PermissionRequestId, id &PermissionRequestId) bool {
	actual := value or { return false }
	return string(actual) == string(*id)
}
