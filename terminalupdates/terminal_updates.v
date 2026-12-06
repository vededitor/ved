// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/agent_servers/src/acp/terminal_updates.rs.
module terminalupdates

pub enum DecodedKind {
	patch
	output
}

pub struct DecodedTerminalUpdate implements IClone {
pub:
	kind        DecodedKind
	terminal_id string
	patch       DisplayTerminalPatch
	data        []u8
	meta        OptionalMetadata
}

pub struct DecodedTerminalNotification implements IClone {
pub:
	session_id string
	meta       OptionalMetadata
	update     DecodedTerminalUpdate
}

// V has no !?T return syntax. This owns the optional payload and retains the
// distinction between an unrelated session update and a failed terminal decode.
pub struct DecodeOutcome {
pub:
	present      bool
	notification DecodedTerminalNotification
}

// Consume the optional result before handing its payload to a consuming API.
// The result consumes its wrapper and materializes an independent payload owner;
// no nested result storage is borrowed by the consuming display-session call.
pub fn into_notification(outcome DecodeOutcome) !DecodedTerminalNotification {
	if !outcome.present { return error('session update is not a terminal notification') }
	return outcome.notification.clone()
}

/// Applies a fully decoded update to its session. Envelope and chunk metadata
/// remain event-scoped and are not promoted to terminal or snapshot metadata.
pub fn apply(notification DecodedTerminalNotification, mut session AcpThread, mut cx Context) ! {
	if notification.session_id != session.session_id() {
		return error('Terminal notification belongs to a different ACP session')
	}
	match notification.update.kind {
		.patch {
			session.upsert_display_terminal(notification.update.terminal_id.clone(), notification.update.patch.clone(), mut cx)!
		}
		.output {
			session.append_display_terminal_output(notification.update.terminal_id.clone(), &notification.update.data, mut cx)!
		}
	}
}

pub fn parse_terminal_notification(message &UntypedMessage, parser &NotificationParser) !UpdateSessionNotification {
	// SDK deserialization errors include the complete params, which its warning logger would print.
	notification := parser.parse_message(message) or { return IError(ProtocolError{}) }
	// The SDK parses a malformed `output` snapshot as omitted, so the rest of the update still
	// applies, the same as a snapshot with invalid base64.
	return notification
}

pub fn decode_terminal_notification(notification UpdateSessionNotification, mut log WarningLog) !DecodeOutcome {
	mut update := DecodedTerminalUpdate{}
	match notification.kind {
		.terminal_update {
			mut output := PatchValue[DisplayTerminalOutput]{ presence: notification.patch.output.presence }
			if notification.patch.output.presence == .value {
				if data := decode_standard_base64(&notification.patch.output.value.data) {
					output = PatchValue[DisplayTerminalOutput]{
						presence: .value
						value:    DisplayTerminalOutput{ data: data, meta: notification.patch.output.value.meta.clone() }
					}
				} else {
					// Keep the bytes already shown and still apply the rest of the update.
					log.warn('Ignoring ACP v2 terminal output snapshot with invalid base64')
					output = PatchValue[DisplayTerminalOutput]{ presence: .undefined }
				}
			}
			update = DecodedTerminalUpdate{
				kind:        .patch
				terminal_id: notification.patch.terminal_id.clone()
				patch:       DisplayTerminalPatch{
					command:      notification.patch.command.clone()
					cwd:          notification.patch.cwd.clone()
					output:       output
					exit_status:  notification.patch.exit_status.clone()
					capabilities: notification.patch.capabilities.clone()
					meta:         notification.patch.meta.clone()
				}
			}
		}
		.terminal_output_chunk {
			data := decode_standard_base64(&notification.chunk.data) or {
				return error('invalid base64 in ACP v2 terminal output chunk: ${err.msg()}')
			}
			update = DecodedTerminalUpdate{ kind: .output, terminal_id: notification.chunk.terminal_id.clone(), data: data, meta: notification.chunk.meta.clone() }
		}
		.other { return DecodeOutcome{} }
	}
	return DecodeOutcome{
		present:      true
		notification: DecodedTerminalNotification{ session_id: notification.session_id.clone(), meta: notification.meta.clone(), update: update }
	}
}

// Rust base64 STANDARD requires the standard alphabet, canonical trailing bits,
// and exact padding. V's permissive base64 helper does not provide that contract.
fn base64_digit(value u8) !u8 {
	return match value {
		`A`...`Z` { value - `A` }
		`a`...`z` { value - `a` + 26 }
		`0`...`9` { value - `0` + 52 }
		`+` { u8(62) }
		`/` { u8(63) }
		else { return error('invalid base64 alphabet') }
	}
}

pub fn decode_standard_base64(text &string) ![]u8 {
	if text.len % 4 != 0 {
		return error('invalid base64 length or padding')
	}
	mut bytes := []u8{cap: text.len / 4 * 3}
	for index := 0; index < text.len; index += 4 {
		a := base64_digit((*text)[index])!
		b := base64_digit((*text)[index + 1])!
		last := index + 4 == text.len
		if (*text)[index + 2] == `=` {
			if !last || (*text)[index + 3] != `=` || b & 15 != 0 {
				return error('invalid base64 padding or trailing bits')
			}
			bytes << (a << 2) | (b >> 4)
			continue
		}
		c := base64_digit((*text)[index + 2])!
		bytes << (a << 2) | (b >> 4)
		bytes << (b << 4) | (c >> 2)
		if (*text)[index + 3] == `=` {
			if !last || c & 3 != 0 {
				return error('invalid base64 padding or trailing bits')
			}
			continue
		}
		d := base64_digit((*text)[index + 3])!
		bytes << (c << 6) | d
	}
	return bytes
}
