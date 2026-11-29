// SPDX-License-Identifier: GPL-3.0-or-later
// AcpThread message/compaction production logic, acp_thread.rs:5353-6321.
module acpthread

pub fn (mut self AcpThread) upsert_user_message(update AcpUserMessage, mut cx App) ! {
	self.update_keyed_message(.user, update.message_id, update.content, MetadataUpdate{ version: .v2, patch: update.meta }, mut cx)!
}

pub fn (mut self AcpThread) upsert_assistant_message(update AcpAgentMessage, mut cx App) ! {
	self.update_keyed_message(.assistant, update.message_id, update.content, MetadataUpdate{ version: .v2, patch: update.meta }, mut cx)!
}

pub fn (mut self AcpThread) upsert_thought(update AcpAgentThought, mut cx App) ! {
	self.update_keyed_message(.thought, update.message_id, update.content, MetadataUpdate{ version: .v2, patch: update.meta }, mut cx)!
}

pub fn (mut self AcpThread) upsert_session_message(update AcpSessionMessage, mut cx App) ! {
	self.upsert_session_message_inner(update, .v2, mut cx)!
}

fn (mut self AcpThread) upsert_session_message_inner(update AcpSessionMessage, version ProtocolVersion, mut cx App) ! {
	previous_entry_count := self.entries.len
	location := self.keyed_message_location(.session, update.message_id, mut cx)!
	i := location.entry_index
	if i < 0 || i >= self.entries.len || self.entries[i].kind != .session_message {
		return error('session message disappeared during update')
	}
	// Omitted keeps the stored value, null clears it, and a value replaces it.
	self.entries[i].session.sender_session_id = apply_optional_string_patch(update.sender_session_id, self.entries[i].session.sender_session_id)
	self.entries[i].session.recipient_session_id = apply_optional_string_patch(update.recipient_session_id, self.entries[i].session.recipient_session_id)
	self.entries[i].session.sender_message_id = apply_optional_string_patch(update.sender_message_id, self.entries[i].session.sender_message_id)
	self.entries[i].session.recipient_message_id = apply_optional_string_patch(update.recipient_message_id, self.entries[i].session.recipient_message_id)
	self.replace_message_content(location, .session, update.content, MetadataUpdate{ version: version, patch: update.meta }, previous_entry_count, mut cx)!
}

// The index of this transcript's view of message, a session message whose other
// view is in the transcript of message_session_id. The views are linked by
// message's reference to the view here or, when it has none, by a view here that
// refers back to it. Views whose references name other messages are unlinked,
// and a referenced view that has not arrived yet is not found.
pub fn (self &AcpThread) linked_session_message(message &SessionMessage, message_session_id string) ?int {
	if message.identity.kind != .keyed { return none }
	message_id := message.identity.id or { return none }
	own_session_id := self.session_info.session_id.clone()
	side := message.side(message_session_id.clone())
	if side.kind == .unknown { return none }
	message_is_outgoing := side.kind == .outgoing
	mut reference := ?string(none)
	if message_is_outgoing {
		reference = message.recipient_message_id
	} else {
		reference = message.sender_message_id
	}
	if participant := side.participant {
		if participant != own_session_id { return none }
	}
	if ref_id := reference {
		for index, entry in self.entries {
			if entry.kind != .session_message || entry.session.identity.kind != .keyed { continue }
			view_id := entry.session.identity.id or { continue }
			if view_id != ref_id { continue }
			linked_view := other_session_message_view(&entry.session, own_session_id.clone(), message_is_outgoing) or { return none }
			if known := linked_view.participant {
				if known != message_session_id { return none }
			}
			if back := linked_view.reference {
				if back != message_id { return none }
			}
			return index
		}
		return none
	}
	// The view's reference is a message ID in message_session_id's transcript,
	// so it only identifies message when that participant is known.
	for index, entry in self.entries {
		if entry.kind != .session_message { continue }
		linked_view := other_session_message_view(&entry.session, own_session_id.clone(), message_is_outgoing) or { continue }
		if known := linked_view.participant {
			if back := linked_view.reference {
				if known == message_session_id && back == message_id { return index }
			}
		}
	}
	return none
}

// A view of the same message here is on the other side. Returns that view's
// participant in message_session_id's place, when known, and its reference back.
// A named payload preserves both nested options without the pinned compiler's
// optional-tuple C generation wrapping an already optional string a second time.
struct OtherSessionMessageView implements IClone {
	participant ?string
	reference   ?string
}

fn other_session_message_view(view &SessionMessage, own_session_id string, message_is_outgoing bool) ?OtherSessionMessageView {
	side := view.side(own_session_id)
	if side.kind == .incoming && message_is_outgoing {
		return OtherSessionMessageView{ participant: side.participant, reference: view.sender_message_id }
	}
	if side.kind == .outgoing && !message_is_outgoing {
		return OtherSessionMessageView{ participant: side.participant, reference: view.recipient_message_id }
	}
	if side.kind == .unknown && message_is_outgoing {
		return OtherSessionMessageView{ reference: view.sender_message_id }
	}
	if side.kind == .unknown {
		return OtherSessionMessageView{ reference: view.recipient_message_id }
	}
	return none
}

pub fn (mut self AcpThread) append_session_message_chunk(chunk AcpSessionMessageChunk, mut cx App) ! {
	// A chunk carries only content: its metadata does not patch the message's.
	previous_entry_count := self.entries.len
	location := self.keyed_message_location(.session, chunk.message_id, mut cx)!
	self.append_message_content(location, .session, chunk.content, previous_entry_count, mut cx)!
}

fn (mut self AcpThread) update_keyed_message(kind MessageKind, id string, content Patch[[]AcpContentBlock], meta MetadataUpdate, mut cx App) ! {
	previous_entry_count := self.entries.len
	location := self.keyed_message_location(kind, id, mut cx)!
	self.replace_message_content(location, kind, content, meta, previous_entry_count, mut cx)!
}

fn (mut self AcpThread) replace_message_content(location MessageLocation, kind MessageKind, content Patch[[]AcpContentBlock], meta MetadataUpdate, previous_entry_count int, mut cx App) ! {
	if content.state != .undefined {
		if buffer := self.streaming_text_buffer {
			if location.is_streaming_target(&buffer.target) {
				// Pending text belongs to the superseded snapshot, even when the
				// replacement reuses its Markdown entity.
				cancel_owned_task(buffer.reveal_task.id, mut cx)
				self.streaming_text_buffer = none
			}
		}
	}
	location.fields_mut(mut self.entries) or { return error('message disappeared during update') }
	i := location.entry_index
	j := location.chunk_index
	if content.state != .undefined {
		replacement := if content.state == .null { []AcpContentBlock{} } else { content.value }
		match kind {
			.user {
				self.entries[i].user.content.replace_prompt(replacement, &self.project.languages, self.project.path_style, mut cx)
			}
			.session {
				self.entries[i].session.content.replace(replacement, &self.project.languages, self.project.path_style, mut cx)
			}
			.assistant, .thought {
				self.entries[i].assistant.chunks[j].block.replace(replacement, &self.project.languages, self.project.path_style, mut cx)
			}
		}
	}
	match kind {
		.user { meta.apply(mut self.entries[i].user.meta) }
		.session { meta.apply(mut self.entries[i].session.meta) }
		.assistant, .thought { meta.apply(mut self.entries[i].assistant.chunks[j].meta) }
	}
	self.emit_message_update(location, previous_entry_count, mut cx)
}

pub fn (mut self AcpThread) append_message_chunk(kind MessageKind, chunk AcpContentChunk, mut cx App) ! {
	// Chunk-envelope metadata does not patch the message's metadata.
	previous_entry_count := self.entries.len
	location := self.keyed_message_location(kind, chunk.message_id, mut cx)!
	self.append_message_content(location, kind, chunk.content, previous_entry_count, mut cx)!
}

fn (mut self AcpThread) append_message_content(location MessageLocation, kind MessageKind, content AcpContentBlock, previous_entry_count int, mut cx App) ! {
	location.fields_mut(mut self.entries) or { return error('message disappeared during append') }
	i := location.entry_index
	j := location.chunk_index
	if content.kind == .text && location.kind in [.assistant, .thought] {
		if markdown := self.entries[i].assistant.chunks[j].block.trailing_text() {
			text_len := content.text.text.len
			source_index := self.entries[i].assistant.chunks[j].block.append_deferred_text(content.text)
			self.buffer_streaming_text(StreamingTextTarget{ entry_index: i, chunk_index: j, markdown: markdown }, source_index, text_len, mut cx)
			self.emit_message_update(location, previous_entry_count, mut cx)
			return
		}
	}
	if buffer := self.streaming_text_buffer {
		if location.is_streaming_target(&buffer.target) { self.flush_streaming_text(mut cx) }
	}
	match kind {
		.user {
			self.entries[i].user.content.append_prompt(content, &self.project.languages, self.project.path_style, mut cx)
		}
		.session {
			self.entries[i].session.content.append(content, &self.project.languages, self.project.path_style, mut cx)
		}
		.assistant, .thought {
			self.entries[i].assistant.chunks[j].block.append(content, &self.project.languages, self.project.path_style, mut cx)
		}
	}
	self.emit_message_update(location, previous_entry_count, mut cx)
}

fn (mut self AcpThread) keyed_message_location(kind MessageKind, id string, mut cx App) !MessageLocation {
	// Scan the authoritative records so rewind and refusal need no secondary
	// index maintenance. Most chunks target the last record.
	identity := MessageIdentity{ kind: .keyed, id: id }
	for i := self.entries.len - 1; i >= 0; i-- {
		entry := self.entries[i].clone()
		if entry.kind == .user_message && kind == .user && entry.user.identity == identity {
			return MessageLocation{ kind: .user, entry_index: i }
		}
		if entry.kind == .session_message && kind == .session && entry.session.identity == identity {
			return MessageLocation{ kind: .session, entry_index: i }
		}
		if entry.kind == .assistant_message {
			for j := entry.assistant.chunks.len - 1; j >= 0; j-- {
				chunk := &entry.assistant.chunks[j]
				if chunk.kind() == kind && chunk.identity == identity {
					return MessageLocation{ kind: kind, entry_index: i, chunk_index: j }
				}
			}
		}
	}
	self.flush_streaming_text(mut cx)
	i := self.entries.len
	match kind {
		.user {
			self.entries << AgentThreadEntry{ kind: .user_message, user: UserMessage{ identity: identity } }
			return MessageLocation{ kind: .user, entry_index: i }
		}
		.session {
			self.entries << AgentThreadEntry{ kind: .session_message, session: SessionMessage{ identity: identity } }
			return MessageLocation{ kind: .session, entry_index: i }
		}
		.assistant, .thought {
			chunk := AssistantMessageChunk{ message_kind: kind, identity: identity }
			if i > 0 && self.entries[i - 1].kind == .assistant_message && !self.entries[i - 1].assistant.indented && !self.entries[i - 1].assistant.is_subagent_output {
				j := self.entries[i - 1].assistant.chunks.len
				self.entries[i - 1].assistant.chunks << chunk
				return MessageLocation{ kind: kind, entry_index: i - 1, chunk_index: j }
			}
			self.entries << AgentThreadEntry{ kind: .assistant_message, assistant: AssistantMessage{ chunks: [chunk] } }
			return MessageLocation{ kind: kind, entry_index: i }
		}
	}
}

fn (mut self AcpThread) emit_message_update(location MessageLocation, previous_entry_count int, mut cx App) {
	if self.submissions.transport == .receipt && location.entry_index >= 0 && location.entry_index < self.entries.len {
		if self.entries[location.entry_index].kind == .user_message && self.entries[location.entry_index].user.identity.kind == .keyed {
			if id := self.entries[location.entry_index].user.identity.id {
				self.observe_submission_echo(id.clone(), mut cx)
			}
		}
	}
	if self.entries.len > previous_entry_count {
		cx.emit(AcpThreadEvent{ kind: .new_entry })
	} else {
		cx.emit(AcpThreadEvent{ kind: .entry_updated, index: location.entry_index })
	}
}

pub fn (mut self AcpThread) push_user_content_block(client_id ?string, chunk AcpContentBlock, mut cx App) {
	self.push_user_content_block_with_indent(client_id, chunk, false, mut cx)
}

pub fn (mut self AcpThread) push_user_content_block_with_indent(client_id ?string, chunk AcpContentBlock, indented bool, mut cx App) {
	optimistic := client_id != none
	self.push_user_content_block_with_protocol_id(client_id, optimistic, none, chunk, indented, mut cx)
}

fn (mut self AcpThread) push_user_content_block_from_agent(id ?string, chunk AcpContentBlock, mut cx App) {
	self.push_user_content_block_with_protocol_id(none, false, id, chunk, false, mut cx)
}

fn (mut self AcpThread) push_user_content_block_with_protocol_id(incoming_client_id ?string, is_optimistic bool, protocol_id ?string, chunk AcpContentBlock, indented bool, mut cx App) {
	entries_len := self.entries.len
	self.flush_streaming_text(mut cx)
	mut merge := false
	if entries_len > 0 {
		i := entries_len - 1
		message := self.entries[i].user.clone()
		merge = self.entries[i].kind == .user_message && message.identity.kind == .legacy && message.indented == indented
			&& can_merge_message_chunks(message.identity.id, if id := protocol_id {
				?string(id.clone())
			} else {
				?string(none)
			})
			&& !(message.is_optimistic && !is_optimistic && message.identity.id == none && protocol_id != none)
	}
	if merge {
		i := entries_len - 1
		if id := incoming_client_id { self.entries[i].user.client_id = id.clone() }
		self.entries[i].user.is_optimistic = self.entries[i].user.is_optimistic || is_optimistic
		if self.entries[i].user.identity.id == none {
			self.entries[i].user.identity.id = protocol_id
		}
		self.entries[i].user.content.append_prompt(chunk, &self.project.languages, self.project.path_style, mut cx)
		cx.emit(AcpThreadEvent{ kind: .entry_updated, index: i })
	} else {
		mut content := MessageContent{}
		content.append_prompt(chunk, &self.project.languages, self.project.path_style, mut cx)
		self.push_entry(AgentThreadEntry{ kind: .user_message, user: UserMessage{ identity: MessageIdentity{ kind: .legacy, id: protocol_id }, client_id: incoming_client_id, is_optimistic: is_optimistic, content: content, indented: indented } }, mut cx)
	}
}

pub fn (mut self AcpThread) push_assistant_content_block(chunk AcpContentBlock, is_thought bool, mut cx App) {
	self.push_assistant_content_block_with_indent(chunk, is_thought, false, mut cx)
}

pub fn (mut self AcpThread) push_assistant_content_block_with_indent(chunk AcpContentBlock, is_thought bool, indented bool, mut cx App) {
	self.push_assistant_content_block_with_message_id(none, chunk, is_thought, indented, mut cx)
}

fn (mut self AcpThread) push_assistant_content_block_with_message_id(message_id ?string, chunk AcpContentBlock, is_thought bool, indented bool, mut cx App) {
	// For text chunks going to an existing Markdown block, buffer for smooth
	// streaming instead of appending all at once which may feel more choppy.
	if chunk.kind == .text {
		if target := self.streaming_content_target(if id := message_id {
			?string(id.clone())
		} else {
			?string(none)
		}, is_thought, indented) {
			text_len := chunk.text.text.len
			source_index := self.entries[target.entry_index].assistant.chunks[target.chunk_index].block.append_deferred_text(chunk.text)
			cx.emit(AcpThreadEvent{ kind: .entry_updated, index: target.entry_index })
			self.buffer_streaming_text(target, source_index, text_len, mut cx)
			return
		}
	}
	entries_len := self.entries.len
	self.flush_streaming_text(mut cx)
	kind := if is_thought { MessageKind.thought } else { MessageKind.assistant }
	if entries_len > 0 && self.entries[entries_len - 1].kind == .assistant_message && self.entries[entries_len - 1].assistant.indented == indented {
		i := entries_len - 1
		cx.emit(AcpThreadEvent{ kind: .entry_updated, index: i })
		j := self.entries[i].assistant.chunks.len - 1
		mut merge := false
		if j >= 0 {
			last := self.entries[i].assistant.chunks[j].clone()
			merge = last.kind() == kind && last.identity.kind == .legacy && can_merge_message_chunks(last.identity.id, if id := message_id {
				?string(id.clone())
			} else {
				?string(none)
			})
		}
		if merge {
			if self.entries[i].assistant.chunks[j].identity.id == none {
				self.entries[i].assistant.chunks[j].identity.id = message_id
			}
			self.entries[i].assistant.chunks[j].block.append(chunk, &self.project.languages, self.project.path_style, mut cx)
		} else {
			block := MessageContent.new(chunk, &self.project.languages, self.project.path_style, mut cx)
			self.entries[i].assistant.chunks << AssistantMessageChunk{ message_kind: kind, identity: MessageIdentity{ kind: .legacy, id: message_id }, block: block }
		}
	} else {
		block := MessageContent.new(chunk, &self.project.languages, self.project.path_style, mut cx)
		new_chunk := AssistantMessageChunk{ message_kind: kind, identity: MessageIdentity{ kind: .legacy, id: message_id }, block: block }
		self.push_entry(AgentThreadEntry{ kind: .assistant_message, assistant: AssistantMessage{ chunks: [new_chunk], indented: indented } }, mut cx)
	}
}

fn (mut self AcpThread) push_entry(entry AgentThreadEntry, mut cx App) {
	self.flush_streaming_text(mut cx)
	self.entries << entry
	cx.emit(AcpThreadEvent{ kind: .new_entry })
}

fn (mut self AcpThread) truncate_entries(index int, mut cx App) {
	mut removed_requests := []PermissionRequestId{}
	for i := index; i < self.entries.len; i++ {
		if i >= 0 && self.entries[i].kind == .tool_call {
			if id := self.entries[i].tool_call.authorization_id() { removed_requests << id }
		}
	}
	self.entries.trim(if index < 0 { 0 } else { index })
	for id in removed_requests {
		self.resolve_permission_request(id, RequestPermissionOutcome{ kind: .cancelled }, mut cx)
	}
	// Unanchored prompts cannot remain valid across a transcript rollback.
	self.cancel_generic_permission_requests(mut cx)
}

pub fn (mut self AcpThread) push_context_compaction(compaction ContextCompaction, mut cx App) {
	for i := self.entries.len - 1; i >= 0; i-- {
		if self.entries[i].kind == .context_compaction && self.entries[i].compaction.id == compaction.id {
			self.entries[i] = AgentThreadEntry{ kind: .context_compaction, compaction: compaction }
			cx.emit(AcpThreadEvent{ kind: .entry_updated, index: i })
			return
		}
	}
	self.push_entry(AgentThreadEntry{ kind: .context_compaction, compaction: compaction }, mut cx)
}

pub fn (mut self AcpThread) upsert_context_compaction_update(update AcpCompactionUpdate, mut cx App) {
	metadata := MetadataUpdate{ version: .v2, patch: Patch[Metadata]{ state: update.meta.state, value: update.meta.value.clone() } }
	self.upsert_context_compaction_update_inner(update, metadata, mut cx)
}

fn (mut self AcpThread) upsert_context_compaction_update_inner(update AcpCompactionUpdate, metadata MetadataUpdate, mut cx App) {
	id := update.compaction_id.clone()
	for i := self.entries.len - 1; i >= 0; i-- {
		if self.entries[i].kind == .context_compaction && self.entries[i].compaction.id == id {
			self.entries[i].compaction.apply_update(update, metadata, &self.project.languages, mut cx)
			cx.emit(AcpThreadEvent{ kind: .entry_updated, index: i })
			return
		}
	}
	mut compaction := ContextCompaction{ id: id }
	compaction.apply_update(update, metadata, &self.project.languages, mut cx)
	self.push_entry(AgentThreadEntry{ kind: .context_compaction, compaction: compaction }, mut cx)
}

pub fn (mut self AcpThread) append_context_compaction_summary(chunk AcpCompactionSummaryChunk, mut cx App) {
	for i := self.entries.len - 1; i >= 0; i-- {
		if self.entries[i].kind == .context_compaction && self.entries[i].compaction.id == chunk.compaction_id {
			// Chunk metadata is delivery-scoped, not a patch to the compaction record.
			self.entries[i].compaction.append_summary(chunk.content, &self.project.languages, mut cx)
			cx.emit(AcpThreadEvent{ kind: .entry_updated, index: i })
			return
		}
	}
	mut compaction := ContextCompaction{ id: chunk.compaction_id }
	compaction.append_summary(chunk.content, &self.project.languages, mut cx)
	self.push_entry(AgentThreadEntry{ kind: .context_compaction, compaction: compaction }, mut cx)
}

pub fn (mut self AcpThread) update_context_compaction(update ContextCompactionUpdate, mut cx App) {
	for i := self.entries.len - 1; i >= 0; i-- {
		if self.entries[i].kind == .context_compaction && self.entries[i].compaction.id == update.id {
			if update.summary_delta.len != 0 {
				self.entries[i].compaction.append_summary(acp_text(update.summary_delta), &self.project.languages, mut cx)
			}
			if status := update.status { self.entries[i].compaction.status = status }
			cx.emit(AcpThreadEvent{ kind: .entry_updated, index: i })
			return
		}
	}
}
