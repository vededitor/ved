// SPDX-License-Identifier: Apache-2.0
// Typed boundaries to agent_client_protocol and acp_thread.
module terminalupdates

pub enum Presence {
	undefined
	null
	value
}

pub struct PatchValue[T] implements IClone {
pub:
	presence Presence
	value    T
}

// SDK metadata stays opaque JSON; its exact shape belongs to the SDK. Keeping
// separate owners prevents envelope, terminal, snapshot and chunk scopes mixing.
pub struct Metadata implements IClone {
pub:
	json string
}

pub struct OptionalMetadata implements IClone {
pub:
	present bool
	value   Metadata
}

pub struct ExitStatus implements IClone {
pub:
	exit_code ?int
	signal    ?string
}

pub struct Capabilities implements IClone {
pub:
	json string
}

pub struct EncodedOutput implements IClone {
pub:
	data string
	meta OptionalMetadata
}

pub struct DisplayTerminalOutput implements IClone {
pub:
	data []u8
	meta OptionalMetadata
}

pub struct DisplayTerminalPatch implements IClone {
pub:
	command      PatchValue[string]
	cwd          PatchValue[string]
	output       PatchValue[DisplayTerminalOutput]
	exit_status  PatchValue[ExitStatus]
	capabilities PatchValue[Capabilities]
	meta         PatchValue[Metadata]
}

pub struct TerminalUpdate implements IClone {
pub:
	terminal_id  string
	command      PatchValue[string]
	cwd          PatchValue[string]
	output       PatchValue[EncodedOutput]
	exit_status  PatchValue[ExitStatus]
	capabilities PatchValue[Capabilities]
	meta         PatchValue[Metadata]
}

pub struct TerminalOutputChunk implements IClone {
pub:
	terminal_id string
	data        string
	meta        OptionalMetadata
}

pub enum UpdateKind {
	terminal_update
	terminal_output_chunk
	other
}

pub struct UpdateSessionNotification implements IClone {
pub:
	session_id string
	meta       OptionalMetadata
	kind       UpdateKind
	patch      TerminalUpdate
	chunk      TerminalOutputChunk
}

pub struct UntypedMessage {
pub:
	method      string
	params_json string
}

pub interface NotificationParser {
	parse_message(message &UntypedMessage) !UpdateSessionNotification
}

pub struct MissingNotificationParser {}

pub fn (parser &MissingNotificationParser) parse_message(message &UntypedMessage) !UpdateSessionNotification {
	return error('agent_client_protocol v2 SDK parser is not connected')
}

pub struct ProtocolError {
pub:
	error_code int    = -32602
	data       string = 'Malformed ACP v2 terminal notification'
}

pub fn (err &ProtocolError) msg() string {
	return err.data.clone()
}

pub fn (err &ProtocolError) code() int {
	return err.error_code
}

pub struct Context {
pub mut:
	notifications int
}

pub interface AcpThread {
	session_id() string
mut:
	upsert_display_terminal(terminal_id string, patch DisplayTerminalPatch, mut cx Context) !
	append_display_terminal_output(terminal_id string, data &[]u8, mut cx Context) !
}

pub struct WarningLog {
pub mut:
	messages []string
}

pub fn (mut log WarningLog) warn(message string) {
	log.messages << message
}
