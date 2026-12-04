// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub enum ErrorKind {
	message
	legacy_protocol
	v1_protocol
	v2_protocol
	auth_required
	submission_disconnected
	other_context
}

// Values of the imported SDK's error-code enum are supplied by its adapter.
// Keeping the canonical display text here avoids guessing a protocol constant.
pub struct ProtocolErrorCodes implements Owned {
pub:
	auth_required         int
	auth_required_display string
}

pub struct ErrorFrame implements Owned {
pub:
	kind        ErrorKind
	code        int
	message     string
	data        []JsonValue
	description []string
}

pub struct AgentError implements Owned {
pub:
	frames []ErrorFrame
	codes  ProtocolErrorCodes
}

pub fn message_error(message string) AgentError {
	return AgentError{ frames: [ErrorFrame{ kind: .message, message: message }] }
}

pub fn (err &AgentError) contains(kind ErrorKind) bool {
	for i in 0 .. err.frames.len { if err.frames[i].kind == kind { return true } }
	return false
}

pub struct ProtocolErrorInfo['a] {
pub:
	code               int
	message            &'a string
	data               ?&'a JsonValue
	auth_required_code int
}

pub fn protocol_error_from_error['a](err &'a AgentError) ?ProtocolErrorInfo['a] {
	// Anyhow downcasting searches its context chain. SDK type precedence is
	// legacy, v1, then v2, independently of the position in that chain.
	for kind in [ErrorKind.legacy_protocol, .v1_protocol, .v2_protocol] {
		for i in 0 .. err.frames.len {
			if err.frames[i].kind == kind {
				mut data := ?&JsonValue(none)
				if err.frames[i].data.len > 0 { data = &err.frames[i].data[0] }
				return ProtocolErrorInfo{
					code:               err.frames[i].code
					message:            &err.frames[i].message
					data:               data
					auth_required_code: err.codes.auth_required
				}
			}
		}
	}
	return none
}

pub fn (info &ProtocolErrorInfo) is_auth_required() bool {
	return info.code == info.auth_required_code
}

pub struct AuthRequired implements Owned {
pub:
	description []string
}

pub fn new_auth_required() AuthRequired { return AuthRequired{} }

pub fn with_auth_description(value AuthRequired, description string) AuthRequired {
	drop_owned(value)
	return AuthRequired{ description: [description] }
}

pub fn auth_required_from_error(err &AgentError) ?AuthRequired {
	for i in 0 .. err.frames.len {
		if err.frames[i].kind == .auth_required {
			return AuthRequired{ description: err.frames[i].description.clone() }
		}
	}
	info := protocol_error_from_error(err) or { return none }
	if !info.is_auth_required() { return none }
	if *info.message != err.codes.auth_required_display {
		return AuthRequired{ description: [info.message.clone()] }
	}
	return AuthRequired{}
}

pub fn (value &AuthRequired) str() string { return 'Authentication required'.clone() }
