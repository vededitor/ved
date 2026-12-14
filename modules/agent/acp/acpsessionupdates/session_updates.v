// SPDX-License-Identifier: Apache-2.0
// Translation of crates/agent_servers/src/acp/session_updates.rs.
module acpsessionupdates

import modules.agent.terminalupdates

pub const max_pending_session_updates = 1024
pub const max_pending_session_update_bytes = uint(16 * 1024 * 1024)

pub struct PendingSessionUpdates {
mut:
	generation u64
	creations map[string]PendingCreation
	updates []PendingUpdate
	encoded_bytes uint
pub mut:
	warnings []string
}

struct PendingCreation {
	generation u64
mut:
	overflowed bool
}

struct PendingUpdate {
	generation u64
	encoded_bytes uint
	notification InboundSessionNotification
}

pub fn (mut pending PendingSessionUpdates) begin(request_id RequestId) {
	can_increment := pending.generation < ~u64(0)
	if can_increment { pending.generation++ }
	pending.creations[request_id.key()] = PendingCreation{
		generation: pending.generation
		overflowed: !can_increment
	}
}

pub fn (mut pending PendingSessionUpdates) stage(notification InboundSessionNotification, encoded_bytes uint) ?InboundSessionNotification {
	mut any_live := false
	for _, creation in pending.creations {
		if !creation.overflowed { any_live = true; break }
	}
	if !any_live { return notification }
	remaining := if pending.encoded_bytes >= max_pending_session_update_bytes { uint(0) } else { max_pending_session_update_bytes - pending.encoded_bytes }
	if pending.updates.len >= max_pending_session_updates || encoded_bytes > remaining {
		for key, creation in pending.creations {
			pending.creations[key] = PendingCreation{ generation: creation.generation, overflowed: true }
		}
		pending.updates.clear()
		pending.encoded_bytes = 0
		pending.warnings << 'ACP pre-response session update staging exceeded its limits'
		return none
	}
	pending.encoded_bytes += encoded_bytes
	pending.updates << PendingUpdate{ generation: pending.generation, encoded_bytes: encoded_bytes, notification: notification }
	return none
}

pub fn (mut pending PendingSessionUpdates) take(request_id &RequestId, session_id &string) ![]InboundSessionNotification {
	key := request_id.key()
	creation := pending.creations[key] or { return error('Session creation is no longer pending') }
	pending.creations.delete(key)
	if creation.overflowed {
		pending.prune()
		return error('ACP pre-response session update staging exceeded its limits')
	}
	mut notifications := []InboundSessionNotification{}
	// Session IDs correlate concurrent creations. The wire carries no request ID
	// on these notifications, so provisional ID reuse by the agent remains ambiguous.
	// The new session's subagents, and theirs, are announced before their own traffic,
	// so walking in order also collects that traffic, in the order it arrived.
	mut sessions := [session_id.clone()]
	count := pending.updates.len
	for _ in 0 .. count {
		update := pending.updates.pop_left()
		if update.generation >= creation.generation && update.notification.session_id in sessions {
			if update.notification.update.kind == .subagent && update.notification.update.payload.session_id !in sessions {
				sessions << update.notification.update.payload.session_id.clone()
			}
			notifications << update.notification
		} else {
			pending.updates << update
		}
	}
	pending.prune()
	return notifications
}

pub fn (mut pending PendingSessionUpdates) finish(request_id &RequestId) {
	pending.creations.delete(request_id.key())
	pending.prune()
}

pub fn (mut pending PendingSessionUpdates) discard_session(session_id &string) {
	count := pending.updates.len
	for _ in 0 .. count {
		update := pending.updates.pop_left()
		if update.notification.session_id != *session_id { pending.updates << update }
	}
	pending.prune()
}

pub fn (mut pending PendingSessionUpdates) clear() {
	pending.creations.clear()
	pending.updates.clear()
	pending.encoded_bytes = 0
}

fn (mut pending PendingSessionUpdates) prune() {
	mut oldest := ~u64(0)
	mut has_oldest := false
	for _, creation in pending.creations {
		if !creation.overflowed && (!has_oldest || creation.generation < oldest) {
			oldest = creation.generation
			has_oldest = true
		}
	}
	mut encoded_bytes := uint(0)
	count := pending.updates.len
	for _ in 0 .. count {
		update := pending.updates.pop_left()
		if has_oldest && update.generation >= oldest {
			encoded_bytes += update.encoded_bytes
			pending.updates << update
		}
	}
	pending.encoded_bytes = encoded_bytes
}

pub struct InboundSessionNotification {
pub:
	session_id string
	update InboundSessionUpdate
	meta terminalupdates.OptionalMetadata
}

pub enum InboundKind {
	replay_complete
	user_message
	agent_message
	agent_thought
	session_message
	session_message_chunk
	user_message_chunk
	agent_message_chunk
	agent_thought_chunk
	tool_call_update
	tool_call_content_chunk
	plan_items
	plan_markdown
	plan_removed
	terminal
	session_info
	available_commands
	config_options
	usage
	state
	notice
	compaction
	compaction_summary
	/// Creates or patches a subagent session, so the connection applies it rather than
	/// the parent thread.
	subagent
}

pub struct InboundSessionUpdate {
pub:
	kind InboundKind
	payload SdkPayload
	update_meta terminalupdates.OptionalMetadata
	terminal terminalupdates.DecodedTerminalUpdate
}

pub fn from_terminal(notification terminalupdates.DecodedTerminalNotification) InboundSessionNotification {
	return InboundSessionNotification{
		session_id: notification.session_id
		update: InboundSessionUpdate{ kind: .terminal, terminal: notification.update }
		meta: notification.meta
	}
}

// Unsupported SDK variants are returned intact, just as TryFrom's error payload.
pub fn try_from(notification UpdateSessionNotification) Conversion {
	if notification.kind == .unsupported || (notification.kind == .plan_update && notification.plan_kind == .unsupported) {
		return Conversion{ rejected: notification }
	}
	mut kind := InboundKind.replay_complete
	mut payload := SdkPayload{}
	match notification.kind {
		.plan_update {
			match notification.plan_kind {
				.items { kind = .plan_items; payload = notification.payload }
				.markdown { kind = .plan_markdown; payload = notification.payload }
				.other {
					// Zed can't render an unknown plan type, but it still replaces the plan with
					// that ID.
					kind = .plan_items
					payload = SdkPayload{ plan_id: notification.payload.plan_id, json: '{"items":[]}' }
				}
				.unsupported { return Conversion{ rejected: notification } }
			}
		}
		else {
			kind = match notification.kind {
				.replay_complete { InboundKind.replay_complete }
				.user_message { .user_message }
				.agent_message { .agent_message }
				.agent_thought { .agent_thought }
				.session_message { .session_message }
				.session_message_chunk { .session_message_chunk }
				.user_message_chunk { .user_message_chunk }
				.agent_message_chunk { .agent_message_chunk }
				.agent_thought_chunk { .agent_thought_chunk }
				.tool_call_update { .tool_call_update }
				.tool_call_content_chunk { .tool_call_content_chunk }
				.plan_removed { .plan_removed }
				.session_info { .session_info }
				.available_commands { .available_commands }
				.config_options { .config_options }
				.usage { .usage }
				.state { .state }
				.notice { .notice }
				.compaction { .compaction }
				.compaction_summary { .compaction_summary }
				.subagent { .subagent }
				else { .replay_complete }
			}
			payload = notification.payload
		}
	}
	return Conversion{ notification: InboundSessionNotification{
		session_id: notification.session_id
		meta: notification.meta
		update: InboundSessionUpdate{ kind: kind, payload: payload, update_meta: notification.update_meta }
	} }
}

pub fn apply(notification InboundSessionNotification, mut session ThreadHost) ! {
	if notification.session_id != session.session_id() {
		return error('Session notification belongs to a different ACP session')
	}
	// Delivery metadata must not patch retained payload fields.
	match notification.update.kind {
		.replay_complete { return }
		.subagent { return error('Subagent updates must be applied by the ACP connection') }
		.terminal {
			session.apply_terminal(terminalupdates.DecodedTerminalNotification{
				session_id: notification.session_id
				meta: notification.meta
				update: notification.update.terminal
			})!
		}
		else {
			operation := match notification.update.kind {
				.user_message { ThreadOperation.upsert_user_message }
				.agent_message { .upsert_assistant_message }
				.agent_thought { .upsert_thought }
				.session_message { .upsert_session_message }
				.session_message_chunk { .append_session_message_chunk }
				.user_message_chunk { .append_user_message_chunk }
				.agent_message_chunk { .append_assistant_message_chunk }
				.agent_thought_chunk { .append_thought_message_chunk }
				.tool_call_update { .upsert_wire_tool_call }
				.tool_call_content_chunk { .append_tool_call_content_chunk }
				.plan_items { .upsert_plan_items }
				.plan_markdown { .upsert_plan_markdown }
				.plan_removed { .remove_plan }
				.session_info { .update_session_info }
				.available_commands { .update_available_commands }
				.config_options { .emit_config_options_updated }
				.usage { .update_usage }
				.state { .update_session_state }
				.notice { .push_notice }
				.compaction { .upsert_context_compaction_update }
				.compaction_summary { .append_context_compaction_summary }
				else { return error('unreachable session update') }
			}
			session.dispatch(operation, notification.update.payload, notification.update.update_meta)!
		}
	}
}
