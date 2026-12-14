module etwtracing

pub enum ResourceKind {
	profile_collection
	profile
	control_manager
	unknown
	parsing_error_info
	control_error_info
	error_info
	socket
	listener
	read_half
	write_half
	dialog
}

pub enum ObjectType {
	profile
	collector
	provider
	unknown
}

pub enum InfoString {
	element_type
	element_id
	description
}

pub enum ClassId {
	profile_collection
	profile
	control_manager
}

pub enum SessionState {
	recording
	choosing_output_path
	stopping
}

pub enum Action {
	/// Starts recording an ETW (Event Tracing for Windows) trace.
	record
	/// Starts recording an ETW (Event Tracing for Windows) trace with heap tracing.
	record_with_heap
	/// Saves an in-progress ETW trace to disk.
	save
	/// Cancels an in-progress ETW trace without saving.
	cancel
}

pub enum StatusKind {
	started
	stopped
	cancelled
	error
}

pub enum CommandKind {
	save
	cancel
}

pub enum MessageDomain {
	status
	command
}

pub struct HResult implements Owned {
pub:
	code    i32
	display string
}

pub struct ComResult[T] implements Owned {
pub:
	value   ?T
	failure ?HResult
}

pub struct Unit {}

pub struct ComCall implements Owned {
pub:
	failure ?HResult
}

pub struct FormattedError implements Owned {
pub:
	message     string
	description string
	detail      string
}

pub struct SplitIds implements Copy {
pub:
	reader u64
	writer u64
}

pub struct StatusMessage implements Owned {
pub:
	kind        StatusKind
	output_path string
	message     string
}

pub struct Command implements Owned {
pub:
	kind        CommandKind
	output_path string
}

pub struct WireMessage implements Owned {
pub:
	domain      MessageDomain
	status      StatusKind
	command     CommandKind
	output_path string
	message     string
}

pub fn status_message(status &StatusMessage) WireMessage {
	return WireMessage{ domain: .status, status: status.kind, output_path: status.output_path.clone(), message: status.message.clone() }
}

pub fn command_message(command &Command) WireMessage {
	return WireMessage{ domain: .command, command: command.kind, output_path: command.output_path.clone() }
}

fn decoded_status(message WireMessage) StatusMessage {
	assert message.domain == .status
	return StatusMessage{ kind: message.status, output_path: message.output_path, message: message.message }
}

fn decoded_command(message WireMessage) Command {
	assert message.domain == .command
	return Command{ kind: message.command, output_path: message.output_path }
}
