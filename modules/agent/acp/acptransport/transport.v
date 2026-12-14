module acptransport

import sync.arc

pub struct NativeOwner implements Drop {
pub:
	id u64
	@[required]
	release fn (u64)
mut:
	live bool = true
}
fn (mut owner NativeOwner) drop() {
	if owner.live { owner.live = false; owner.release(owner.id) }
}
pub struct Handle { pub: owner arc.Arc[NativeOwner] }
pub fn new_handle(id u64, release fn (u64)) Handle { return Handle{owner: arc.new(NativeOwner{id: id, release: release})} }
pub fn (handle &Handle) clone() Handle { return Handle{owner: handle.owner.clone()} }
pub fn (handle &Handle) id() u64 { return handle.owner.get().id }
pub struct Host {
pub:
	owner Handle
	@[required]
	warn fn (&Handle, &string)
	@[required]
	debug fn (&Handle, &string)
	@[required]
	trace fn (&Handle, &string)
}
pub fn (host &Host) clone() Host { return Host{owner: host.owner.clone(), warn: host.warn, debug: host.debug, trace: host.trace} }
pub enum Direction { incoming outgoing stderr }
pub struct DebugLog {
pub:
	owner Handle
	@[required]
	record fn (&Handle, Direction, &string)
}
pub fn (log &DebugLog) clone() DebugLog { return DebugLog{owner: log.owner.clone(), record: log.record} }
pub fn (log &DebugLog) record_line(direction Direction, line &string) { log.record(&log.owner, direction, line) }
pub enum PollKind { pending ready failed }
pub struct ExitStatus { pub: code int }
pub struct StatusPoll {
pub:
	kind PollKind
	status ExitStatus
	error string
}
pub struct Waiter {
pub:
	owner Handle
	@[required]
	poll fn (&Handle) StatusPoll
}
pub struct Child {
pub:
	owner Handle
	pid u32
	@[required]
	kill fn (&Handle) !
	@[required]
	status fn (&Handle) Waiter
}
pub struct InstallationLease { pub: owner Handle }
pub struct OwnedChild implements Drop {
mut:
	children []Child
	host Host
}
pub fn own_child(child Child, host Host) OwnedChild { return OwnedChild{children: [child], host: host} }
fn (mut child OwnedChild) drop() {
	for index in 0 .. child.children.len {
		child.children[index].kill(&child.children[index].owner) or {
			message := err.msg()
			child.host.warn(&child.host.owner, &message)
		}
	}
	unsafe { child.children.free() }
	child.host.owner.owner.drop()
}
pub struct ProcessStatus implements Drop {
mut:
	waiters []Waiter
	leases []InstallationLease
	finished bool
}
// The zero-or-one lease array is the owning representation of Option<Lease>.
pub fn (mut child OwnedChild) exit_status(installation_lease []InstallationLease) ProcessStatus {
	assert installation_lease.len <= 1 && child.children.len == 1
	return ProcessStatus{waiters: [child.children[0].status(&child.children[0].owner)], leases: installation_lease}
}
pub fn (mut future ProcessStatus) poll() StatusPoll {
	assert !future.finished
	result := future.waiters[0].poll(&future.waiters[0].owner)
	if result.kind == .pending { return result }
	// Threads can keep a connection alive long after its agent has exited,
	// so the lease is released here rather than with the connection.
	future.leases.clear()
	future.waiters.clear()
	future.finished = true
	if result.kind == .failed { return StatusPoll{kind: .failed, error: 'failed to wait for agent server exit: ${result.error}'} }
	return result
}
fn (mut future ProcessStatus) drop() {
	unsafe { future.waiters.free(); future.leases.free() }
}

pub enum ReadKind { pending line eof failed }
pub struct ReadPoll {
pub:
	kind ReadKind
	text string
}
pub struct Reader {
pub:
	owner Handle
	// A line includes its delimiter; each call resumes one pending read_line.
	@[required]
	read_line fn (&Handle) ReadPoll
}
pub struct WritePoll {
pub:
	kind PollKind
	written u64
	error string
}
pub struct Writer {
pub:
	owner Handle
	// Offset selects the remaining bytes; pending transfers no additional bytes.
	@[required]
	poll_write fn (&Handle, &[]u8, u64) WritePoll
}
pub struct Incoming {
mut:
	readers []Reader
	logs []DebugLog
	host Host
}
pub fn (mut incoming Incoming) next() ReadPoll {
	result := incoming.readers[0].read_line(&incoming.readers[0].owner)
	match result.kind {
		.line {
			mut end := result.text.len
			if end > 0 && result.text[end - 1] == `\n` {
				end--
				if end > 0 && result.text[end - 1] == `\r` { end-- }
			}
			line := result.text[..end]
			incoming.logs[0].record_line(.incoming, &line)
			return ReadPoll{kind: .line, text: line}
		}
		.failed {
			message := 'ACP transport read error: ${result.text}'
			incoming.host.warn(&incoming.host.owner, &message)
			return result
		}
		else { return result }
	}
}
struct Bytes { data []u8 }
enum SendStage { idle prefix body ready failed }
pub struct Outgoing implements Drop {
mut:
	writers []Writer
	logs []DebugLog
	command_input []Bytes
	lines []string
	buffers []Bytes
	offset u64
	stage SendStage
}
pub fn (mut outgoing Outgoing) start_send(line string) ! { start_send(mut outgoing, line)! }
fn start_send(mut outgoing Outgoing, line string) ! {
	if outgoing.stage == .failed { return error('ACP outgoing sink has failed') }
	if outgoing.stage == .prefix || outgoing.stage == .body { return error('ACP outgoing sink already has a pending write') }
	outgoing.lines << line
	outgoing.offset = 0
	if outgoing.command_input.len > 0 {
		outgoing.buffers << outgoing.command_input.pop()
		outgoing.stage = .prefix
	} else { start_line(mut outgoing) }
}
fn start_line(mut outgoing Outgoing) {
	line := outgoing.lines.pop()
	outgoing.logs[0].record_line(.outgoing, &line)
	mut bytes := line.bytes()
	bytes << `\n`
	outgoing.buffers << Bytes{data: bytes}
	outgoing.offset = 0
	outgoing.stage = .body
}
pub fn (mut outgoing Outgoing) poll_send() WritePoll {
	if outgoing.stage == .failed { return WritePoll{kind: .failed, error: 'ACP outgoing sink has failed'} }
	if outgoing.stage == .idle || outgoing.stage == .ready { return WritePoll{kind: .ready} }
	for {
		length := u64(outgoing.buffers[0].data.len)
		if outgoing.offset < length {
			progress := outgoing.writers[0].poll_write(&outgoing.writers[0].owner, &outgoing.buffers[0].data, outgoing.offset)
			if progress.kind == .pending { return progress }
			if progress.kind == .failed {
				fail_outgoing(mut outgoing)
				return progress
			}
			if progress.written == 0 {
				fail_outgoing(mut outgoing)
				return WritePoll{kind: .failed, error: 'failed to write whole buffer'}
			}
			assert progress.written <= length - outgoing.offset
			outgoing.offset += progress.written
			if outgoing.offset < length { continue }
		}
		outgoing.buffers.clear()
		outgoing.offset = 0
		if outgoing.stage == .prefix { start_line(mut outgoing); continue }
		outgoing.stage = .ready
		return WritePoll{kind: .ready}
	}
}
fn fail_outgoing(mut outgoing Outgoing) {
	outgoing.stage = .failed
	outgoing.writers.clear()
	outgoing.logs.clear()
	outgoing.command_input.clear()
	outgoing.lines.clear()
	outgoing.buffers.clear()
}
fn (mut outgoing Outgoing) drop() {
	unsafe { outgoing.writers.free(); outgoing.logs.free(); outgoing.command_input.free(); outgoing.lines.free(); outgoing.buffers.free() }
}
pub struct StderrTask implements Drop {
mut:
	readers []Reader
	logs []DebugLog
	host Host
	finished bool
}
pub fn (mut task StderrTask) poll() PollKind {
	if task.finished { return .ready }
	for {
		result := task.readers[0].read_line(&task.readers[0].owner)
		match result.kind {
			.pending { return .pending }
			.line {
				if result.text.len == 0 { complete_stderr(mut task); return .ready }
				mut end := result.text.len
				for end > 0 && (result.text[end - 1] == `\n` || result.text[end - 1] == `\r`) { end-- }
				trimmed := result.text[..end]
				message := 'agent stderr: ${trimmed}'
				task.host.warn(&task.host.owner, &message)
				task.logs[0].record_line(.stderr, &trimmed)
			}
			.eof, .failed { complete_stderr(mut task); return .ready }
		}
	}
}
fn complete_stderr(mut task StderrTask) {
	task.finished = true
	task.readers.clear()
	task.logs.clear()
}
fn (mut task StderrTask) drop() {
	unsafe { task.readers.free(); task.logs.free() }
	task.host.owner.owner.drop()
}

pub struct AgentServerCommand {
pub:
	path string
	arguments []string
	environment map[string]string
}
pub struct RemoteCommand {
pub:
	program string
	arguments []string
	environment map[string]string
	working_directory []string
}
pub struct RemoteLaunch {
pub:
	program string
	arguments []string
	environment map[string]string
	command_input []u8
}
pub struct AsyncApp { pub: id u64 }
pub struct Project {
pub:
	owner Handle
	@[required]
	ordered_paths fn (&Handle, &AsyncApp) []string
	@[required]
	build_remote_command fn (&Handle, RemoteCommand, &AsyncApp) ![]RemoteLaunch
	@[required]
	is_local fn (&Handle, &AsyncApp) bool
}
pub struct CommandSpec {
pub:
	program string
	arguments []string
	environment map[string]string
	working_directory []string
	windows bool
	system_shell bool = true
	non_interactive bool = true
	literal_args bool = true
	stdin_piped bool = true
	stdout_piped bool = true
	stderr_piped bool = true
}
pub struct SpawnedChild {
pub mut:
	children []Child
	stdout []Reader
	stdin []Writer
	stderr []Reader
}
pub struct Backend {
pub:
	host Host
	windows bool
	@[required]
	spawn fn (CommandSpec) !SpawnedChild
	@[required]
	new_debug_log fn () DebugLog
}
pub struct StdioProcess {
pub mut:
	children []Child
	incoming []Incoming
	outgoing []Outgoing
	// The connection owns when this starts and when it is cancelled.
	stderr []StderrTask
	debug_logs []DebugLog
}

pub fn spawn_stdio(project &Project, command AgentServerCommand, cx &AsyncApp, backend &Backend) !StdioProcess {
	paths := project.ordered_paths(&project.owner, cx)
	mut root_dir := []string{}
	if paths.len > 0 { root_dir << paths[0].clone() }
	mut remote := project.build_remote_command(&project.owner, RemoteCommand{program: command.path.clone(), arguments: command.arguments.clone(), environment: command.environment.clone(), working_directory: root_dir.clone()}, cx)!
	assert remote.len <= 1
	mut path := command.path.clone()
	mut command_args := command.arguments.clone()
	mut environment := command.environment.clone()
	mut command_input := []Bytes{}
	if remote.len > 0 {
		launch := remote.pop()
		path = launch.program.clone()
		command_args = launch.arguments.clone()
		environment = launch.environment.clone()
		command_input << Bytes{data: launch.command_input.clone()}
	}
	mut cwd := []string{}
	if project.is_local(&project.owner, cx) { cwd = root_dir.clone() }
	mut spawned := backend.spawn(CommandSpec{program: path.clone(), arguments: command_args.clone(), environment: environment, working_directory: cwd, windows: backend.windows})!
	assert spawned.children.len == 1
	if spawned.stdout.len == 0 { return error('Failed to take stdout') }
	stdout := spawned.stdout.pop()
	if spawned.stdin.len == 0 { return error('Failed to take stdin') }
	stdin := spawned.stdin.pop()
	if spawned.stderr.len == 0 { return error('Failed to take stderr') }
	stderr := spawned.stderr.pop()
	message := 'Spawning external agent server: ${path}, ${command_args}'
	backend.host.debug(&backend.host.owner, &message)
	trace := 'Spawned (pid: ${spawned.children[0].pid})'
	backend.host.trace(&backend.host.owner, &trace)
	debug_log := backend.new_debug_log()
	return StdioProcess{
		children: [spawned.children.pop()]
		incoming: [Incoming{readers: [stdout], logs: [debug_log.clone()], host: backend.host.clone()}]
		outgoing: [Outgoing{writers: [stdin], logs: [debug_log.clone()], command_input: command_input}]
		stderr: [StderrTask{readers: [stderr], logs: [debug_log.clone()], host: backend.host.clone()}]
		debug_logs: [debug_log]
	}
}
