module acptransport

import sync.arc

struct Recorded { log u64; direction Direction; line string }
__global (
	fixture_next_id = u64(100)
	fixture_created = []u64{}
	fixture_released = []u64{}
	fixture_killed = []u64{}
	fixture_records = []Recorded{}
	fixture_messages = []string{}
	fixture_writes = []string{}
	fixture_statuses = []StatusPoll{}
	fixture_stdout = []ReadPoll{}
	fixture_stderr = []ReadPoll{}
	fixture_remote = false
	fixture_remote_failure = false
	fixture_spawn_failure = false
	fixture_missing_pipe = 0
	fixture_write_pending = false
	fixture_write_failure = false
	fixture_kill_failure = false
)
fn fixture_release(id u64) { fixture_released << id }
fn fixture_handle() Handle {
	fixture_next_id++
	fixture_created << fixture_next_id
	return new_handle(fixture_next_id, fixture_release)
}
fn fixture_log(_ &Handle, message &string) { fixture_messages << message.clone() }
fn fixture_host() Host { return Host{owner: fixture_handle(), warn: fixture_log, debug: fixture_log, trace: fixture_log} }
fn fixture_record(owner &Handle, direction Direction, line &string) { fixture_records << Recorded{log: owner.id(), direction: direction, line: line.clone()} }
fn fixture_debug_log() DebugLog { return DebugLog{owner: fixture_handle(), record: fixture_record} }
fn fixture_kill(owner &Handle) ! {
	fixture_killed << owner.id()
	if fixture_kill_failure { return error('kill failed') }
}
fn fixture_wait(_ &Handle) StatusPoll {
	if fixture_statuses.len == 0 { return StatusPoll{kind: .pending} }
	return fixture_statuses.pop_left()
}
fn fixture_status(_ &Handle) Waiter { return Waiter{owner: fixture_handle(), poll: fixture_wait} }
fn fixture_child() Child { return Child{owner: fixture_handle(), pid: 42, kill: fixture_kill, status: fixture_status} }
fn fixture_read_stdout(_ &Handle) ReadPoll {
	if fixture_stdout.len == 0 { return ReadPoll{kind: .eof} }
	return fixture_stdout.pop_left()
}
fn fixture_read_stderr(_ &Handle) ReadPoll {
	if fixture_stderr.len == 0 { return ReadPoll{kind: .eof} }
	return fixture_stderr.pop_left()
}
fn fixture_write(_ &Handle, data &[]u8, offset u64) WritePoll {
	if fixture_write_pending { fixture_write_pending = false; return WritePoll{kind: .pending} }
	if fixture_write_failure { return WritePoll{kind: .failed, error: 'broken pipe'} }
	length := if data.len - int(offset) > 2 { 2 } else { data.len - int(offset) }
	fixture_writes << data[int(offset)..int(offset) + length].bytestr()
	return WritePoll{kind: .ready, written: u64(length)}
}
fn fixture_paths(_ &Handle, _ &AsyncApp) []string { return ['/project', '/ignored'] }
fn fixture_remote_command(_ &Handle, command RemoteCommand, _ &AsyncApp) ![]RemoteLaunch {
	assert command.program == '/agent'
	assert command.arguments == ['--literal', 'x y']
	assert command.environment == {'VALUE': 'literal $ spaces'}
	assert command.working_directory == ['/project']
	if fixture_remote_failure { return error('remote construction failed') }
	if !fixture_remote { return []RemoteLaunch{} }
	return [RemoteLaunch{program: 'ssh', arguments: ['remote'], environment: {'JUMP': 'host'}, command_input: 'init\n'.bytes()}]
}
fn fixture_is_local(_ &Handle, _ &AsyncApp) bool { return !fixture_remote }
fn fixture_project() Project { return Project{owner: fixture_handle(), ordered_paths: fixture_paths, build_remote_command: fixture_remote_command, is_local: fixture_is_local} }
fn fixture_spawn(spec CommandSpec) !SpawnedChild {
	assert spec.system_shell && spec.non_interactive && spec.literal_args
	assert spec.stdin_piped && spec.stdout_piped && spec.stderr_piped
	if fixture_remote {
		assert spec.program == 'ssh' && spec.arguments == ['remote'] && spec.environment == {'JUMP': 'host'}
		assert spec.working_directory.len == 0
	} else {
		assert spec.program == '/agent' && spec.arguments == ['--literal', 'x y']
		assert spec.environment == {'VALUE': 'literal $ spaces'} && spec.working_directory == ['/project']
	}
	if fixture_spawn_failure { return error('spawn failed') }
	mut output := SpawnedChild{children: [fixture_child()]}
	if fixture_missing_pipe != 1 { output.stdout << Reader{owner: fixture_handle(), read_line: fixture_read_stdout} }
	if fixture_missing_pipe != 2 { output.stdin << Writer{owner: fixture_handle(), poll_write: fixture_write} }
	if fixture_missing_pipe != 3 { output.stderr << Reader{owner: fixture_handle(), read_line: fixture_read_stderr} }
	return output
}
fn fixture_backend() Backend { return Backend{host: fixture_host(), spawn: fixture_spawn, new_debug_log: fixture_debug_log} }
fn fixture_command() AgentServerCommand { return AgentServerCommand{path: '/agent', arguments: ['--literal', 'x y'], environment: {'VALUE': 'literal $ spaces'}} }
fn fixture_reset() {
	fixture_records.clear(); fixture_messages.clear(); fixture_writes.clear()
	fixture_stdout.clear(); fixture_stderr.clear(); fixture_statuses.clear()
	fixture_remote = false; fixture_remote_failure = false; fixture_spawn_failure = false
	fixture_missing_pipe = 0; fixture_write_pending = false; fixture_write_failure = false; fixture_kill_failure = false
}

fn process_scope(remote bool) []arc.Weak[NativeOwner] {
	fixture_remote = remote
	project := fixture_project()
	backend := fixture_backend()
	cx := AsyncApp{}
	mut process := spawn_stdio(&project, fixture_command(), &cx, &backend) or { panic(err) }
	weak := [project.owner.owner.downgrade(), backend.host.owner.owner.downgrade(), process.children[0].owner.owner.downgrade(), process.incoming[0].readers[0].owner.owner.downgrade(), process.outgoing[0].writers[0].owner.owner.downgrade(), process.stderr[0].readers[0].owner.owner.downgrade(), process.debug_logs[0].owner.owner.downgrade()]
	fixture_stdout << ReadPoll{kind: .pending}
	fixture_stdout << ReadPoll{kind: .line, text: 'reply\r\n'}
	fixture_stdout << ReadPoll{kind: .line, text: 'last\r'}
	fixture_stdout << ReadPoll{kind: .failed, text: 'read failed'}
	assert process.incoming[0].next().kind == .pending
	assert process.incoming[0].next().text == 'reply'
	assert process.incoming[0].next().text == 'last\r'
	assert process.incoming[0].next().kind == .failed
	assert process.incoming[0].next().kind == .eof
	fixture_write_pending = true
	process.outgoing[0].start_send('first'.to_owned()) or { panic(err) }
	assert process.outgoing[0].poll_send().kind == .pending
	assert process.outgoing[0].poll_send().kind == .ready
	process.outgoing[0].start_send('second'.to_owned()) or { panic(err) }
	assert process.outgoing[0].poll_send().kind == .ready
	expected := if remote { 'init\nfirst\nsecond\n' } else { 'first\nsecond\n' }
	assert fixture_writes.join('') == expected
	fixture_stderr << ReadPoll{kind: .line, text: 'warning\r\n\r\n'}
	fixture_stderr << ReadPoll{kind: .pending}
	fixture_stderr << ReadPoll{kind: .failed, text: 'ignored stderr error'}
	assert process.stderr[0].poll() == .pending
	assert process.stderr[0].poll() == .ready
	assert process.stderr[0].poll() == .ready
	assert fixture_records.len == 5
	assert fixture_records[0].direction == .incoming && fixture_records[0].line == 'reply'
	assert fixture_records[2].direction == .outgoing && fixture_records[2].line == 'first'
	assert fixture_records[4].direction == .stderr && fixture_records[4].line == 'warning'
	assert fixture_messages.any(it == 'ACP transport read error: read failed')
	assert fixture_messages.any(it == 'agent stderr: warning')
	return weak
}
fn test_local_remote_io_and_final_resource_release() {
	for remote in [false, true] {
		fixture_reset()
		before := fixture_created.len
		weak := process_scope(remote)
		for index in 0 .. weak.len { assert weak[index].upgrade() == none }
		for index in before .. fixture_created.len { assert fixture_released.filter(it == fixture_created[index]).len == 1 }
	}
}
fn status_scope(failure bool) []arc.Weak[NativeOwner] {
	child := fixture_child()
	child_id := child.owner.id()
	child_weak := child.owner.owner.downgrade()
	lease := InstallationLease{owner: fixture_handle()}
	lease_id := lease.owner.id()
	lease_weak := lease.owner.owner.downgrade()
	mut owned := own_child(child, fixture_host())
	mut status := owned.exit_status([lease])
	waiter_weak := status.waiters[0].owner.owner.downgrade()
	assert status.poll().kind == .pending
	assert lease_id !in fixture_released
	fixture_statuses << if failure { StatusPoll{kind: .failed, error: 'no process'} } else { StatusPoll{kind: .ready, status: ExitStatus{code: 7}} }
	result := status.poll()
	if failure { assert result.error == 'failed to wait for agent server exit: no process' }
	else { assert result.status.code == 7 }
	assert lease_weak.upgrade() == none && waiter_weak.upgrade() == none
	assert lease_id in fixture_released && child_id !in fixture_released
	return [child_weak, lease_weak, waiter_weak]
}
fn test_exit_releases_lease_before_child_owner_and_drop_kills_once() {
	fixture_reset()
	for failure in [false, true] {
		before := fixture_created.len
		fixture_kill_failure = failure
		weak := status_scope(failure)
		for index in 0 .. weak.len { assert weak[index].upgrade() == none }
		for index in before .. fixture_created.len { assert fixture_released.filter(it == fixture_created[index]).len == 1 }
	}
	assert fixture_messages.any(it == 'kill failed')
}
fn failure_scope() []arc.Weak[NativeOwner] {
	fixture_remote = true
	project := fixture_project()
	backend := fixture_backend()
	cx := AsyncApp{}
	mut process := spawn_stdio(&project, fixture_command(), &cx, &backend) or { panic(err) }
	weak_writer := process.outgoing[0].writers[0].owner.owner.downgrade()
	weak_log := process.debug_logs[0].owner.owner.downgrade()
	fixture_write_failure = true
	process.outgoing[0].start_send('never recorded'.to_owned()) or { panic(err) }
	result := process.outgoing[0].poll_send()
	assert result.kind == .failed && result.error == 'broken pipe'
	assert fixture_records.len == 0
	assert weak_writer.upgrade() == none
	return [weak_writer, weak_log]
}
fn test_outgoing_failure_and_spawn_errors_release_partial_state() {
	fixture_reset()
	weak := failure_scope()
	for index in 0 .. weak.len { assert weak[index].upgrade() == none }
	fixture_reset()
	project := fixture_project()
	backend := fixture_backend()
	cx := AsyncApp{}
	for missing in 1 .. 4 {
		fixture_missing_pipe = missing
		before := fixture_created.len
		if _ := spawn_stdio(&project, fixture_command(), &cx, &backend) { assert false }
		else { assert err.msg() == ['Failed to take stdout', 'Failed to take stdin', 'Failed to take stderr'][missing - 1] }
		for index in before .. fixture_created.len { assert fixture_released.filter(it == fixture_created[index]).len == 1 }
	}
	fixture_missing_pipe = 0
	fixture_remote_failure = true
	if _ := spawn_stdio(&project, fixture_command(), &cx, &backend) { assert false }
	else { assert err.msg() == 'remote construction failed' }
	fixture_remote_failure = false
	fixture_spawn_failure = true
	if _ := spawn_stdio(&project, fixture_command(), &cx, &backend) { assert false }
	else { assert err.msg() == 'spawn failed' }
}
