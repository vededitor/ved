// SPDX-License-Identifier: GPL-3.0-or-later
module gitrepository

import sync.arc
import encoding.utf8

pub enum Executor { background main }
pub enum StreamMode { inherit null_stream pipe }

// Command owns every argument, environment value and input byte. Adapters must
// run this exact command with argv semantics, never concatenate a shell command.
pub struct Command implements IClone {
pub mut:
	program string
	directory string
	args []string
	env map[string]string
	remove_env []string
	input []u8
	stdin StreamMode
	stdout StreamMode = .pipe
	stderr StreamMode = .pipe
	kill_on_drop bool
	executor Executor
}

pub struct Output implements IClone {
pub:
	status int
	stdout []u8
	stderr []u8
}

pub struct Metadata implements Copy {
pub:
	exists bool
	is_file bool
	is_symlink bool
	mode u32
	created OptionalTime
}

pub enum DiffTreeKind { merge_base merge_base_with_worktree since }
pub struct DiffTreeType implements IClone {
pub:
	kind DiffTreeKind
	base string
	head string
}
pub enum TreeDiffKind { added modified deleted }
pub struct TreeDiffEntry implements Copy {
pub:
	kind TreeDiffKind
	old Oid
}
pub struct TreeDiff implements IClone {
pub mut:
	entries map[string]TreeDiffEntry
}
pub enum FileStatusKind { untracked tracked other }
pub enum StatusCode { unchanged added deleted modified }
pub struct FileStatus implements Copy {
pub:
	kind FileStatusKind
	index_status StatusCode
	worktree_status StatusCode
}
pub struct GitStatus implements IClone {
pub:
	entries map[string]FileStatus
}
pub struct GitStash implements IClone {
pub:
	entries []StashEntry
}
pub struct StashEntry implements IClone {
pub:
	name string
	sha string
	timestamp i64
	message string
}
pub struct GitDiffStat implements IClone {
pub:
	entries []DiffStatEntry
}
pub struct DiffStatEntry implements IClone {
pub:
	path string
	added int
	removed int
	binary bool
}
pub enum ObjectKind { blob gitlink }
pub struct CommitDiffObject implements Copy {
pub:
	present bool
	kind ObjectKind
	oid Oid
}
pub struct RawChange implements IClone {
pub:
	path string
	old_object CommitDiffObject
	new_object CommitDiffObject
}
pub struct Blame implements IClone {
pub:
	lines []string
}
pub enum LineEnding { lf crlf }
pub struct BlameRequest implements IClone {
pub:
	path string
	content string
	line_ending LineEnding
	at_revision bool
	revision Oid
}
struct DelegateCore implements Drop {
 host Host
 id u64
}

pub struct AskPassDelegate implements Drop {
 core arc.Arc[DelegateCore]
}

pub struct AskPassChoice implements Drop {
 value ?AskPassDelegate
}

pub fn new_askpass_delegate(host Host, id u64) AskPassDelegate {
 return AskPassDelegate{core: arc.new(DelegateCore{host: host, id: id})}
}
pub fn with_askpass(delegate AskPassDelegate) AskPassChoice { return AskPassChoice{value: delegate} }
pub fn no_askpass() AskPassChoice { return AskPassChoice{} }
@[markused]
pub fn (mut choice AskPassChoice) drop() {
 if mut delegate := choice.value { delegate.drop() }
}
pub fn (delegate &AskPassDelegate) id() u64 { return delegate.core.get().id }
pub fn (delegate &AskPassDelegate) clone() AskPassDelegate { return AskPassDelegate{core: delegate.core.clone()} }
@[markused]
pub fn (mut delegate AskPassDelegate) drop() { delegate.core.drop() }
@[markused]
fn (mut delegate DelegateCore) drop() {
 core := delegate.host.core.get()
 core.api.release_delegate(core.id, delegate.id)
 delegate.host.drop()
}
pub struct AskPassInfo implements IClone {
pub:
	id u64
	script_path string
	gpg_wrapper Text
	socket_path string
}
pub enum AskPassEventKind { pending cancelled timed_out }
pub enum ProcessPollKind { pending complete }
pub struct ProcessPoll implements IClone {
pub:
	kind ProcessPollKind
	output Output
}
pub struct QueueEndpoints implements Copy {
pub:
	sender u64
	receiver u64
}
pub struct CommitDataRequest implements Owned {
pub:
	sha Oid
	response_id u64
}
pub struct CommitResponse implements IClone {
pub:
	data CommitData
	failure Text
}
pub struct MaybeRequest {
pub:
	present bool
	request CommitDataRequest
}

// Only APIs defined in other Rust modules or the OS are adapter boundaries.
// A ! method blocks until the corresponding Rust await resolves. The executor
// argument preserves background scheduling versus credential/UI main-thread work.
pub struct NativeApi {
pub:
	execute fn (u64, &Command) !Output = missing_execute
	spawn_process fn (u64, &Command) !u64 = missing_spawn
	write_process fn (u64, u64, &[]u8) ! = missing_write
	flush_process fn (u64, u64) ! = missing_action
	close_stdin fn (u64, u64) = ignore_resource
	read_line fn (u64, u64) !string = missing_line
	read_exact fn (u64, u64, int) ![]u8 = missing_exact
	wait_process fn (u64, u64) !Output = missing_output
	poll_process fn (u64, u64) !ProcessPoll = missing_poll
	kill_process fn (u64, u64) ! = missing_action
	close_process fn (u64, u64) = ignore_resource
	metadata fn (u64, &string, bool) !Metadata = missing_metadata
	read_file fn (u64, &string) !Bytes = missing_file
	read_link fn (u64, &string) !string = missing_path_text
	copy_file fn (u64, &string, &string) ! = missing_copy
	remove_file fn (u64, &string) ! = missing_path_action
	create_dir_all fn (u64, &string) ! = missing_path_action
	new_uuid fn (u64) !string = missing_uuid
	home_directory fn (u64) !string = missing_uuid
	auxiliary_git fn (u64) Text = no_text
	environment fn (u64, &string) Text = no_environment
	decode_binary_header fn (u64, &[]u8) bool = missing_header
	parse_status fn (u64, &string) !GitStatus = missing_status
	parse_tree_diff fn (u64, &string) !TreeDiff = missing_tree_diff
	parse_raw_diff fn (u64, &string) ![]RawChange = missing_raw_diff
	parse_stash fn (u64, &string) !GitStash = missing_stash
	parse_numstat fn (u64, &string) GitDiffStat = missing_numstat
	blame fn (u64, &GitBinary, &BlameRequest) !Blame = missing_blame
	start_askpass fn (u64, &AskPassDelegate) !AskPassInfo = missing_askpass
	poll_askpass fn (u64, u64) !AskPassEventKind = missing_askpass_poll
	close_askpass fn (u64, u64) = ignore_resource
	release_delegate fn (u64, u64) = ignore_resource
	wait_activity fn (u64, u64, u64) ! = missing_wait
	new_commit_queue fn (u64, int) !QueueEndpoints = missing_queue
	new_reply fn (u64) !u64 = missing_reply
	send_request fn (u64, u64, CommitDataRequest) ! = missing_send_request
	receive_request fn (u64, u64, bool) !MaybeRequest = missing_receive_request
	send_reply fn (u64, u64, CommitResponse) ! = missing_send_reply
	receive_reply fn (u64, u64) !CommitResponse = missing_receive_reply
	close_channel fn (u64, u64) = ignore_resource
	spawn_reader fn (u64, GitBinary, u64, fn (GitBinary, u64) !) !u64 = missing_reader
	cancel_task fn (u64, u64) = ignore_resource
	send_graph fn (u64, u64, []GraphCommit) ! = missing_graph
	send_oid fn (u64, u64, Oid) ! = missing_oid
	log fn (u64, &string) = ignore_log
	release fn (u64) = ignore_release
}

struct HostCore implements Drop {
	id u64
	api NativeApi
}

pub struct Host implements Drop {
	core arc.Arc[HostCore]
}

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? { $compile_error('gitrepository requires V -ownership') }
	return Host{core: arc.new(HostCore{id: id, api: api})}
}
pub fn (host &Host) clone() Host { return Host{core: host.core.clone()} }
@[markused]
pub fn (mut host Host) drop() { host.core.drop() }
@[markused]
fn (mut core HostCore) drop() { core.api.release(core.id) }
pub fn host_count(host &Host) u64 { return host.core.strong_count() }

pub struct Process implements Drop {
	host Host
	id u64
mut:
	closed bool
	stdin_closed bool
	kill_on_drop bool
}

@[markused]
pub fn (mut process Process) drop() {
	if !process.closed {
		core := process.host.core.get()
		if !process.stdin_closed { core.api.close_stdin(core.id, process.id) }
		if process.kill_on_drop { core.api.kill_process(core.id, process.id) or {} }
		core.api.close_process(core.id, process.id)
		process.closed = true
	}
	process.host.drop()
}

fn spawn_process(host &Host, command &Command) !Process {
	core := host.core.get()
	id := core.api.spawn_process(core.id, command)!
	return Process{host: host.clone(), id: id, kill_on_drop: command.kill_on_drop}
}

fn (process &Process) write(bytes &[]u8) ! {
	core := process.host.core.get()
	core.api.write_process(core.id, process.id, bytes)!
}

fn (process &Process) write_line(value &string) ! {
	bytes := value.bytes()
	process.write(&bytes)!
	newline := [u8(10)]
	process.write(&newline)!
}

fn (process &Process) flush() ! {
	core := process.host.core.get()
	core.api.flush_process(core.id, process.id)!
}

fn (mut process Process) close_input() {
	if process.stdin_closed { return }
	core := process.host.core.get()
	core.api.close_stdin(core.id, process.id)
	process.stdin_closed = true
}

fn (process &Process) read_line() !string {
	core := process.host.core.get()
	return core.api.read_line(core.id, process.id)
}

fn (process &Process) read_exact(count int) ![]u8 {
	core := process.host.core.get()
	bytes := core.api.read_exact(core.id, process.id, count)!
	if bytes.len != count { return error('unexpected end of git process output') }
	return bytes
}

fn (process &Process) wait() !Output {
	core := process.host.core.get()
	return core.api.wait_process(core.id, process.id)
}

fn (process &Process) kill() ! {
	core := process.host.core.get()
	core.api.kill_process(core.id, process.id)!
}

fn (host &Host) execute(command &Command) !Output {
	core := host.core.get()
	return core.api.execute(core.id, command)
}

fn (host &Host) metadata(path &string, follow bool) !Metadata {
	core := host.core.get()
	return core.api.metadata(core.id, path, follow)
}

fn (host &Host) read_file(path &string) !Bytes {
	core := host.core.get()
	return core.api.read_file(core.id, path)
}

fn (host &Host) read_text(path &string) !Text {
	bytes := host.read_file(path)!
	if !bytes.present { return Text{} }
	return some_text(strict_utf8(&bytes.value)!)
}

fn (host &Host) log(message string) {
	core := host.core.get()
	core.api.log(core.id, &message)
}

fn strict_utf8(bytes &[]u8) !string {
	value := bytes.bytestr()
	if !utf8.validate_str(value) { return error('invalid UTF-8 in git output') }
	return value
}

fn lossy_utf8(bytes &[]u8) string {
	// Decode invalid sequences as U+FFFD, matching String::from_utf8_lossy.
	mut output := []u8{}
	mut i := 0
	for i < bytes.len {
		b := bytes[i]
		if b < 128 { output << b; i++; continue }
		count := if b >= 0xc2 && b <= 0xdf { 2 } else if b >= 0xe0 && b <= 0xef { 3 } else if b >= 0xf0 && b <= 0xf4 { 4 } else { 0 }
		mut good := count != 0
		mut consumed := 1
		if good {
			for j in 1 .. count {
				if i + j >= bytes.len { good = false; break }
				c := bytes[i + j]
				if c < 0x80 || c > 0xbf || (j == 1 && ((b == 0xe0 && c < 0xa0) || (b == 0xed && c >= 0xa0) || (b == 0xf0 && c < 0x90) || (b == 0xf4 && c >= 0x90))) { good = false; break }
				consumed++
			}
		}
		if good { for j in 0 .. count { output << bytes[i + j] }; i += count }
		else { output << [u8(0xef), 0xbf, 0xbd]; i += consumed }
	}
	return output.bytestr()
}

pub struct GitBinaryCommandError {
pub:
	stdout string
	stderr string
	status int
}
pub fn (failure &GitBinaryCommandError) msg() string { return 'Git command failed:\n${failure.stdout}${failure.stderr}\n' }
pub fn (failure &GitBinaryCommandError) code() int { return failure.status }

fn checked_output(output &Output) ! {
	if output.status != 0 { return GitBinaryCommandError{stdout: lossy_utf8(&output.stdout), stderr: lossy_utf8(&output.stderr), status: output.status} }
}

fn ensure_output(output &Output, label string) ! {
	if output.status != 0 { return error('${label}:\n${lossy_utf8(&output.stderr)}') }
}

fn missing_execute(_ u64, _ &Command) !Output { return error('missing util::command::Command.output adapter') }
fn missing_spawn(_ u64, _ &Command) !u64 { return error('missing util::command::Command.spawn adapter') }
fn missing_write(_ u64, _ u64, _ &[]u8) ! { return error('missing AsyncWrite adapter') }
fn missing_action(_ u64, _ u64) ! { return error('missing child process I/O adapter') }
fn missing_line(_ u64, _ u64) !string { return error('missing AsyncBufRead.read_line adapter') }
fn missing_exact(_ u64, _ u64, _ int) ![]u8 { return error('missing AsyncRead.read_exact adapter') }
fn missing_output(_ u64, _ u64) !Output { return error('missing Child.output adapter') }
fn missing_poll(_ u64, _ u64) !ProcessPoll { return error('missing Child output future poll adapter') }
fn missing_metadata(_ u64, _ &string, _ bool) !Metadata { return error('missing filesystem metadata adapter') }
fn missing_file(_ u64, _ &string) !Bytes { return error('missing filesystem read adapter') }
fn missing_path_text(_ u64, _ &string) !string { return error('missing filesystem read_link adapter') }
fn missing_copy(_ u64, _ &string, _ &string) ! { return error('missing filesystem copy adapter') }
fn missing_path_action(_ u64, _ &string) ! { return error('missing filesystem mutation adapter') }
fn missing_uuid(_ u64) !string { return error('missing OS UUID/home-directory adapter') }
fn missing_header(_ u64, _ &[]u8) bool { panic('missing file_content::decode_byte_header adapter') }
fn missing_status(_ u64, _ &string) !GitStatus { return error('missing status::GitStatus parser adapter') }
fn missing_tree_diff(_ u64, _ &string) !TreeDiff { return error('missing status::TreeDiff parser adapter') }
fn missing_raw_diff(_ u64, _ &string) ![]RawChange { return error('missing commit::parse_git_diff_raw adapter') }
fn missing_stash(_ u64, _ &string) !GitStash { return error('missing stash::GitStash parser adapter') }
fn missing_numstat(_ u64, _ &string) GitDiffStat { panic('missing status::parse_numstat adapter') }
fn missing_blame(_ u64, _ &GitBinary, _ &BlameRequest) !Blame { return error('missing blame::Blame adapter') }
fn missing_askpass(_ u64, _ &AskPassDelegate) !AskPassInfo { return error('missing askpass::AskPassSession constructor') }
fn missing_askpass_poll(_ u64, _ u64) !AskPassEventKind { return error('missing askpass future poll adapter') }
fn missing_wait(_ u64, _ u64, _ u64) ! { return error('missing executor wakeup adapter') }
fn missing_queue(_ u64, _ int) !QueueEndpoints { return error('missing bounded async channel adapter') }
fn missing_reply(_ u64) !u64 { return error('missing oneshot channel adapter') }
fn missing_send_request(_ u64, _ u64, _ CommitDataRequest) ! { return error('missing request sender adapter') }
fn missing_receive_request(_ u64, _ u64, _ bool) !MaybeRequest { return error('missing request receiver adapter') }
fn missing_send_reply(_ u64, _ u64, _ CommitResponse) ! { return error('missing oneshot sender adapter') }
fn missing_receive_reply(_ u64, _ u64) !CommitResponse { return error('missing oneshot receiver adapter') }
fn missing_reader(_ u64, _ GitBinary, _ u64, _ fn (GitBinary, u64) !) !u64 { return error('missing BackgroundExecutor.spawn adapter') }
fn missing_graph(_ u64, _ u64, _ []GraphCommit) ! { return error('missing graph channel sender adapter') }
fn missing_oid(_ u64, _ u64, _ Oid) ! { return error('missing Oid channel sender adapter') }
fn no_text(_ u64) Text { return Text{} }
fn no_environment(_ u64, _ &string) Text { return Text{} }
fn ignore_resource(_ u64, _ u64) {}
fn ignore_release(_ u64) {}
fn ignore_log(_ u64, _ &string) {}

pub fn hosts_share_allocation(a &Host, b &Host) bool { return arc.ptr_eq(&a.core, &b.core) }
