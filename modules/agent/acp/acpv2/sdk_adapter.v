// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1

// These tags identify the concrete v2 schema types used in this Rust file.
// RpcOutgoing.method is an internal dispatch label. The native SDK selects its
// wire method name and serializes the supplied fields; v1 transport conversion
// must never be applied to these requests.
pub enum SdkSchema {
	initialize_request
	login_auth_request
	logout_auth_request
	auth_status_request
	new_session_request
	resume_session_request
	close_session_request
	prompt_request
	set_session_config_option_request
	list_sessions_request
	delete_session_request
	cancel_tool_call_request
	cancel_terminal_request
	cancel_session_notification
	request_cancellation
	incoming_response
	extension_request
}

pub struct SdkOutgoing implements IClone {
pub:
	schema  SdkSchema
	message acpv1.RpcOutgoing
}

pub fn sdk_schema(method string) SdkSchema {
	return match method {
		'initialize' { .initialize_request }
		'auth/login' { .login_auth_request }
		'auth/logout' { .logout_auth_request }
		'auth/status' { .auth_status_request }
		'session/new' { .new_session_request }
		'session/resume' { .resume_session_request }
		'session/close' { .close_session_request }
		'session/prompt' { .prompt_request }
		'session/set_config_option' { .set_session_config_option_request }
		'session/list' { .list_sessions_request }
		'session/delete' { .delete_session_request }
		'session/cancel_tool_call' { .cancel_tool_call_request }
		'session/cancel_terminal' { .cancel_terminal_request }
		'session/cancel' { .cancel_session_notification }
		else { .extension_request }
	}
}

pub fn (mut c AcpV2Connection) take_sdk_outgoing() []SdkOutgoing {
	mut result := []SdkOutgoing{}
	for message in c.rpc.take_outgoing() {
		schema := if message.kind == .cancel {
			SdkSchema.request_cancellation
		} else if message.kind in [.response, .error_response] {
			SdkSchema.incoming_response
		} else {
			sdk_schema(message.method.clone())
		}
		result << SdkOutgoing{ schema: schema, message: message.clone() }
	}
	return result
}
