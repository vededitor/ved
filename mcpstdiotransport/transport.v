// Zed crates/context_server/src/transport/stdio_transport.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module mcpstdiotransport

pub struct Binary {
pub:
	executable string
	args []string
	env map[string]string
	stdin_prefix ?[]u8
}
pub struct PipeSet {
pub:
	process u64
	stdin u64
	stdout u64
	stderr u64
}
pub struct ChannelPair {
pub:
	sender u64
	receiver u64
}
pub struct LineRead {
pub:
	line ?string
}
pub struct WorkingDirectory {
pub:
	path ?string
}
pub interface ReadLine {
mut:
	read_line() !LineRead
}
pub interface WritePipe {
mut:
	write_all(bytes &[]u8) !
	flush() !
}
pub interface Sender {
mut:
	send(message string) !
}
pub interface Receiver {
mut:
	next() ?string
}
// Native child, unbounded channel, and V UI executor adapter. Workers
// take ownership of their pipe and channel endpoints. Handles are IDs,
// not borrowed references to the stack.
pub interface TransportHost {
mut:
	spawn_literal_piped(binary &Binary, working_directory &WorkingDirectory) !PipeSet
	channel() ChannelPair
	start_output(pipe u64, prefix ?[]u8, receiver u64)
	start_input(pipe u64, sender u64)
	start_err(pipe u64, sender u64)
	send(sender u64, message string) !
	clone_receiver(receiver u64) u64
}
pub type KillProcess = fn (u64)

pub struct StdioTransport implements Drop {
pub:
	stdout_sender u64
	stdin_receiver u64
	stderr_receiver u64
mut:
	server u64
	kill_process KillProcess = noop_kill
}
fn noop_kill(_ u64) {}
pub fn new(binary Binary, working_directory &WorkingDirectory, mut host TransportHost, kill_process KillProcess) !StdioTransport {
	pipes := host.spawn_literal_piped(&binary, working_directory)!
	input := host.channel()
	output := host.channel()
	stderr := host.channel()
	mut prefix := ?[]u8(none)
	if p := binary.stdin_prefix { prefix = p.clone() }
	host.start_output(pipes.stdin, prefix, output.receiver)
	host.start_input(pipes.stdout, input.sender)
	host.start_err(pipes.stderr, stderr.sender)
	return StdioTransport{stdout_sender: output.sender, stdin_receiver: input.receiver, stderr_receiver: stderr.receiver, server: pipes.process, kill_process: kill_process}
}
pub fn handle_input(mut reader ReadLine, mut inbound Sender) {
	for {
		maybe_line := reader.read_line() or { break }
		line := maybe_line.line or { break }
		if line.len == 0 { break }
		inbound.send(line) or { break }
	}
}
pub fn handle_output(mut writer WritePipe, prefix ?[]u8, mut outbound Receiver) ! {
	if bytes := prefix {
		writer.write_all(&bytes)!
		writer.flush()!
	}
	newline := [u8(10)]
	for {
		message := outbound.next() or { break }
		// Host may trace outgoing messages according to its logging policy.
		bytes := message.bytes()
		writer.write_all(&bytes)!
		writer.write_all(&newline)!
		writer.flush()!
	}
}
pub fn handle_err(mut reader ReadLine, mut stderr Sender) {
	handle_input(mut reader, mut stderr)
}
pub fn (transport &StdioTransport) send(message string, mut host TransportHost) ! {
	host.send(transport.stdout_sender, message)!
}
pub fn (transport &StdioTransport) receive(mut host TransportHost) u64 {
	return host.clone_receiver(transport.stdin_receiver)
}
pub fn (transport &StdioTransport) receive_err(mut host TransportHost) u64 {
	return host.clone_receiver(transport.stderr_receiver)
}
pub fn (mut transport StdioTransport) drop() {
	if transport.server != 0 {
		transport.kill_process(transport.server)
		transport.server = 0
	}
}
