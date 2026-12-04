// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub struct AgentConnection implements Owned, IClone {
	handle SharedHandle
}

pub fn (value &AgentConnection) clone() AgentConnection {
	return AgentConnection{ handle: value.handle.clone() }
}

pub fn new_agent_connection[T](value T, hooks AgentHooks) AgentConnection {
	return AgentConnection{ handle: new_handle(value, hooks) }
}

pub struct AgentSessionTruncate implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentSessionTruncate) clone() AgentSessionTruncate {
	return AgentSessionTruncate{ handle: value.handle.clone() }
}

pub fn new_agent_session_truncate[T](value T, hooks AgentHooks) AgentSessionTruncate {
	return AgentSessionTruncate{ handle: new_handle(value, hooks) }
}

pub struct AgentSessionClientUserMessageIds implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentSessionClientUserMessageIds) clone() AgentSessionClientUserMessageIds {
	return AgentSessionClientUserMessageIds{ handle: value.handle.clone() }
}

pub fn new_agent_session_client_user_message_ids[T](value T, hooks AgentHooks) AgentSessionClientUserMessageIds {
	return AgentSessionClientUserMessageIds{ handle: new_handle(value, hooks) }
}

pub struct ReceiptSessionSubmissions implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &ReceiptSessionSubmissions) clone() ReceiptSessionSubmissions {
	return ReceiptSessionSubmissions{ handle: value.handle.clone() }
}

pub fn new_receipt_session_submissions[T](value T, hooks AgentHooks) ReceiptSessionSubmissions {
	return ReceiptSessionSubmissions{ handle: new_handle(value, hooks) }
}

pub struct AgentSessionRetry implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentSessionRetry) clone() AgentSessionRetry {
	return AgentSessionRetry{ handle: value.handle.clone() }
}

pub fn new_agent_session_retry[T](value T, hooks AgentHooks) AgentSessionRetry {
	return AgentSessionRetry{ handle: new_handle(value, hooks) }
}

pub struct AgentSessionSetTitle implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentSessionSetTitle) clone() AgentSessionSetTitle {
	return AgentSessionSetTitle{ handle: value.handle.clone() }
}

pub fn new_agent_session_set_title[T](value T, hooks AgentHooks) AgentSessionSetTitle {
	return AgentSessionSetTitle{ handle: new_handle(value, hooks) }
}

pub struct AgentTelemetry implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentTelemetry) clone() AgentTelemetry {
	return AgentTelemetry{ handle: value.handle.clone() }
}

pub fn new_agent_telemetry[T](value T, hooks AgentHooks) AgentTelemetry {
	return AgentTelemetry{ handle: new_handle(value, hooks) }
}

pub struct AgentSessionModes implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentSessionModes) clone() AgentSessionModes {
	return AgentSessionModes{ handle: value.handle.clone() }
}

pub fn new_agent_session_modes[T](value T, hooks AgentHooks) AgentSessionModes {
	return AgentSessionModes{ handle: new_handle(value, hooks) }
}

pub struct AgentSessionConfigOptions implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentSessionConfigOptions) clone() AgentSessionConfigOptions {
	return AgentSessionConfigOptions{ handle: value.handle.clone() }
}

pub fn new_agent_session_config_options[T](value T, hooks AgentHooks) AgentSessionConfigOptions {
	return AgentSessionConfigOptions{ handle: new_handle(value, hooks) }
}

pub struct AgentSessionList implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentSessionList) clone() AgentSessionList {
	return AgentSessionList{ handle: value.handle.clone() }
}

pub fn new_agent_session_list[T](value T, hooks AgentHooks) AgentSessionList {
	return AgentSessionList{ handle: new_handle(value, hooks) }
}

pub struct AgentModelSelector implements Owned, IClone, Drop {
	handle SharedHandle
}

pub fn (value &AgentModelSelector) clone() AgentModelSelector {
	return AgentModelSelector{ handle: value.handle.clone() }
}

pub fn new_agent_model_selector[T](value T, hooks AgentHooks) AgentModelSelector {
	return AgentModelSelector{ handle: new_handle(value, hooks) }
}

pub fn (connection &AgentConnection) shared_handle() SharedHandle {
	return connection.handle.clone()
}

pub fn (connection &AgentConnection) strong_count() u64 { return connection.handle.strong_count() }

pub fn (connection &AgentConnection) downgrade() WeakHandle { return connection.handle.downgrade() }

pub fn (connection AgentConnection) into_any() AnyAgent {
	return AnyAgent{ handle: connection.handle }
}

pub fn connection_downcast[T](connection AgentConnection) ?TypedAgent[T] {
	return downcast_any[T](connection.into_any())
}

pub fn (list AgentSessionList) into_any() AnyAgent { return AnyAgent{ handle: list.handle } }

pub fn session_list_downcast[T](list AgentSessionList) ?TypedAgent[T] {
	return downcast_any[T](list.into_any())
}

@[markused]
pub fn (mut capability AgentSessionTruncate) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability AgentSessionClientUserMessageIds) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability ReceiptSessionSubmissions) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability AgentSessionRetry) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability AgentSessionSetTitle) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability AgentTelemetry) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability AgentSessionModes) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability AgentSessionConfigOptions) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability AgentModelSelector) drop() { capability.handle.drop() }

@[markused]
pub fn (mut capability AgentSessionList) drop() { capability.handle.drop() }
