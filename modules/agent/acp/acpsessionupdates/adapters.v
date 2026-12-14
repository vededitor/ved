// SPDX-License-Identifier: Apache-2.0
module acpsessionupdates

import modules.agent.terminalupdates

pub enum RequestKind { integer text }

pub struct RequestId {
pub:
	kind RequestKind
	integer i64
	text string
}

fn (id &RequestId) key() string {
	return if id.kind == .integer { 'i:${id.integer}' } else { 's:${id.text}' }
}

// An SDK value owns its complete serialized payload. Fields inspected by this
// source are additionally decoded by the SDK boundary. No fields are discarded.
pub struct SdkPayload {
pub:
	json string
	plan_id string
	session_id string
}

pub enum WireKind {
	replay_complete user_message agent_message agent_thought session_message
	session_message_chunk user_message_chunk agent_message_chunk agent_thought_chunk
	tool_call_update tool_call_content_chunk plan_update plan_removed session_info
	available_commands config_options usage state notice compaction compaction_summary
	subagent unsupported
}

pub enum PlanKind { items markdown other unsupported }

pub struct UpdateSessionNotification {
pub:
	session_id string
	kind WireKind
	plan_kind PlanKind
	payload SdkPayload
	meta terminalupdates.OptionalMetadata
	update_meta terminalupdates.OptionalMetadata
}

pub struct Conversion {
pub:
	notification ?InboundSessionNotification
	rejected ?UpdateSessionNotification
}

pub enum ThreadOperation {
	upsert_user_message upsert_assistant_message upsert_thought upsert_session_message
	append_session_message_chunk append_user_message_chunk append_assistant_message_chunk
	append_thought_message_chunk upsert_wire_tool_call append_tool_call_content_chunk
	upsert_plan_items upsert_plan_markdown remove_plan update_session_info
	update_available_commands emit_config_options_updated update_usage update_session_state
	push_notice upsert_context_compaction_update append_context_compaction_summary
}

// GPUI context and AcpThread methods are the missing sibling boundary. Dispatch
// receives a distinct operation and consumes the exact SDK payload and plan
// metadata. Delivery metadata is supplied only to the terminal application path.
pub interface ThreadHost {
	session_id() string
mut:
	dispatch(operation ThreadOperation, payload SdkPayload, plan_meta terminalupdates.OptionalMetadata) !
	apply_terminal(notification terminalupdates.DecodedTerminalNotification) !
}

pub struct MissingThreadHost {
pub:
	id string
}

pub fn (host &MissingThreadHost) session_id() string { return host.id.clone() }

pub fn (mut host MissingThreadHost) dispatch(operation ThreadOperation, payload SdkPayload, plan_meta terminalupdates.OptionalMetadata) ! {
	return error('AcpThread/GPUI session update host is not connected: ${operation}')
}

pub fn (mut host MissingThreadHost) apply_terminal(notification terminalupdates.DecodedTerminalNotification) ! {
	return error('AcpThread terminal update host is not connected')
}
