// SPDX-License-Identifier: GPL-3.0-or-later
module terminaltool

import json2

struct Trace implements Owned, IClone {
	op                Op
	request           SandboxRequest
	wrap              SandboxWrap
	has_wrap          bool
	command           string
	reason            string
	retries           u64
	output_byte_limit ?u64
	note              SandboxNote
}

struct Fixture {
mut:
	next                  u64
	created               [512]int
	released              [512]int
	service               u64
	trace                 []Trace
	pending               []Call
	pending_op            Op
	use_pending           bool
	did_pending           bool
	polls                 int
	sandboxing            bool
	local                 bool
	floor                 SandboxRequest
	unsandboxed_floor     bool
	effective_count       int
	force_effective_hosts bool
	probe_failures        int
	probe_count           int
	fallback              FallbackDecision
	winner                ExitWinner
	output                ProcessOutput
	cancelled             bool
	stopped               bool
	stop_query_error      bool
	await_error           bool
	authorize_denied      bool
	grant_denied          bool
	dir_missing           bool
	canonical_failed      bool
	warnings              []string
	killed                bool
	input                 Input
	sandboxed_input       SandboxedInput
}

__global fixture Fixture

fn begin_case() {
	for id in 1 .. int(fixture.next) + 1 {
		assert fixture.created[id] == fixture.released[id], 'leaked native ${id}'
	}
	fixture.next = 0
	fixture.created = [512]int{}
	fixture.released = [512]int{}
	fixture.service = 0
	fixture.trace.clear()
	fixture.pending.clear()
	fixture.pending_op = .receive_input
	fixture.use_pending = false
	fixture.did_pending = false
	fixture.polls = 0
	fixture.sandboxing = true
	fixture.local = true
	fixture.floor = SandboxRequest{}
	fixture.unsandboxed_floor = false
	fixture.effective_count = 0
	fixture.force_effective_hosts = false
	fixture.probe_failures = 0
	fixture.probe_count = 0
	fixture.fallback = .deny
	fixture.winner = .exited
	fixture.output = ProcessOutput{ output: 'hello\n', exit_code: u32(0) }
	fixture.cancelled = false
	fixture.stopped = false
	fixture.stop_query_error = false
	fixture.await_error = false
	fixture.authorize_denied = false
	fixture.grant_denied = false
	fixture.dir_missing = false
	fixture.canonical_failed = false
	fixture.warnings.clear()
	fixture.killed = false
	fixture.input = Input{}
	fixture.sandboxed_input = SandboxedInput{}
}

fn track(kind NativeKind) Native {
	fixture.next++
	fixture.created[fixture.next]++
	if kind == .service { fixture.service = fixture.next }
	return new_native(fixture.next, kind, release_tracked)
}

fn release_tracked(id u64) {
	assert fixture.created[id] == 1
	assert fixture.released[id] == 0, 'double native release ${id}'
	if id != fixture.service {
		assert fixture.released[fixture.service] == 0, 'native callback service released too early'
	}
	fixture.released[id]++
}

fn assert_released() {
	for id in 1 .. int(fixture.next) + 1 {
		assert fixture.created[id] == fixture.released[id], 'leaked native ${id}'
	}
	assert fixture.pending.len == 0
}

fn mock_host(platform Platform) Host {
	service := track(.service)
	return Host{ owners: [service.clone()], context_id: service.id, platform: platform, request: mock_request, poll: mock_poll, parse_host: mock_parse_host, is_dir: mock_is_dir, canonicalize: mock_canonicalize, warn: mock_warn, debug_string: mock_debug }
}

fn mock_debug(_ u64, text &string) string { return json2.encode(*text) }

fn mock_parse_host(_ u64, text &string) !HostPattern {
	// A fixture for the explicitly exercised sibling HostPattern contract only.
	if *text in ['github.com', '*.npmjs.org', 'saved.example'] {
		return HostPattern{ canonical: text.clone(), wildcard: text.starts_with('*.') }
	}
	return error('fixture rejected host')
}

fn mock_is_dir(_ u64, _ &string) !bool { return !fixture.dir_missing }

fn mock_canonicalize(_ u64, text &string) !string {
	if fixture.canonical_failed { return error('cannot resolve') }
	return '/canonical${*text}'
}

fn mock_warn(_ u64, text &string) { fixture.warnings << text.clone() }

fn mock_request(id u64, request &Call) !Reply {
	assert id == fixture.service && fixture.released[id] == 0
	fixture.trace << Trace{ op: request.op, request: request.request.clone(), wrap: request.wrap.clone(), has_wrap: request.has_wrap, command: request.command.clone(), reason: request.reason.clone(), retries: request.retries, output_byte_limit: request.output_byte_limit, note: request.note.clone() }
	if fixture.use_pending && !fixture.did_pending && request.op == fixture.pending_op {
		fixture.did_pending = true
		fixture.pending = [request.clone()]
		return Reply{ state: .pending, handles: [track(.receiver)] }
	}
	return mock_complete(request)
}

fn mock_poll(id u64, receiver &Native) !Reply {
	assert id == fixture.service && receiver.kind == .receiver && fixture.released[receiver.id] == 0
	if fixture.polls > 0 {
		fixture.polls--
		return Reply{ state: .pending }
	}
	assert fixture.pending.len == 1
	request := fixture.pending[0].clone()
	fixture.pending.clear()
	return mock_complete(&request)
}

fn mock_complete(request &Call) !Reply {
	match request.op {
		.receive_input {
			return Reply{ input: fixture.input.clone(), sandboxed_input: fixture.sandboxed_input.clone() }
		}
		.project_snapshot {
			return Reply{ project: ProjectSnapshot{ worktrees: [Worktree{ root_name: 'project', abs_path: '/work/project', has_root_dir: true, root_dir: '/work/project' }], path_style: .unix, local: fixture.local, sandboxing_enabled: fixture.sandboxing } }
		}
		.authorize_command {
			assert request.tool_name == 'terminal'
			if fixture.authorize_denied { return Reply{ state: .failed, error: 'denied command' } }
		}
		.persistent_permissions { return Reply{ handles: [track(.permissions)] } }
		.effective_sandbox_request {
			fixture.effective_count++
			if fixture.effective_count == 1 {
				return Reply{ request: fixture.floor.clone(), unsandboxed_for_thread: fixture.unsandboxed_floor }
			}
			if fixture.force_effective_hosts {
				return Reply{ request: SandboxRequest{ network: NetworkRequest{ kind: .hosts, hosts: [HostPattern{ canonical: 'saved.example' }] } } }
			}
			return Reply{ request: request.request.clone() }
		}
		.authorize_sandbox {
			if fixture.grant_denied { return Reply{ state: .failed, error: 'denied grant' } }
		}
		.sandbox_paths {
			return Reply{ writable_paths: ['/work/project'], protected_paths: ['/work/project/.git'] }
		}
		.probe_sandbox {
			fixture.probe_count++
			if fixture.probe_count <= fixture.probe_failures {
				return Reply{ state: .failed, error_payload: '{"fixture_error":${fixture.probe_count}}', error: 'sandbox unavailable ${fixture.probe_count}', pretty_error: 'ProbeError(${fixture.probe_count})', docs_section: 'sandbox-linux' }
			}
		}
		.authorize_fallback { return Reply{ decision: fixture.fallback } }
		.create_terminal { return Reply{ handles: [track(.terminal)] } }
		.terminal_id { return Reply{ text: 'terminal-1' } }
		.update_fields {
			assert request.terminal_id == 'terminal-1'
		}
		.wait_for_exit { return Reply{ handles: [track(.wait_handle)] } }
		.select_exit { return Reply{ winner: fixture.winner } }
		.kill { fixture.killed = true }
		.await_exit {
			assert fixture.killed
			if fixture.await_error { return error('missing wait completion adapter') }
		}
		.was_cancelled_by_user { return Reply{ flag: fixture.cancelled } }
		.was_stopped_by_user {
			return if fixture.stop_query_error {
				Reply{ state: .failed, error: 'query failed' }
			} else {
				Reply{ flag: fixture.stopped }
			}
		}
		.current_output { return Reply{ output: fixture.output.clone() } }
	}
	return Reply{}
}

fn execute(input TerminalRequest, platform Platform) RunResult {
	host := mock_host(platform)
	tool := new_terminal_tool(track(.project), track(.environment), host) or { panic(err) }
	mut task := run_terminal_tool(tool, input, track(.event_stream)) or { panic(err) }
	for _ in 0 .. 10 {
		result := poll_run(mut task)
		if result.ready { return result }
	}
	panic('fixture failed to finish')
}

fn ordinary_request() TerminalRequest {
	return input_to_request(Input{ command: 'printf hello', cd: '.' })
}

fn sandbox_request(sandbox SandboxInput) TerminalRequest {
	return TerminalRequest{ command: 'printf hello', cd: '.', has_sandbox: true, sandbox: sandbox.clone() }
}

fn has_op(op Op) bool { return fixture.trace.any(it.op == op) }

fn trace_for(op Op) Trace {
	for trace in fixture.trace { if trace.op == op { return trace.clone() } }
	panic('missing trace ${op}')
}

fn test_output_selection_and_status_precedence() {
	println('test_output_selection_and_status_precedence')
	text := 'a\r\nb\nc\r'
	assert rust_lines(&text) == ['a', 'b', 'c\r']
	assert select_terminal_output_lines(&text, OutputSelection{}) == text
	assert select_terminal_output_lines(&text, OutputSelection{ head_lines: u64(2), tail_lines: u64(2) }) == 'a\nb\n\nb\nc\r'
	assert select_terminal_output_lines(&text, OutputSelection{ head_lines: u64(0), tail_lines: u64(0) }) == '\n\n'
	command := 'cmd'
	assert process_content(ProcessOutput{ output: '\u0085\u2003\n', exit_code: u32(0) }, &command, false, false, OutputSelection{}) == 'Command executed successfully.'
	assert process_content(ProcessOutput{ output: 'abc', truncated: true, exit_code: u32(0) }, &command, false, false, OutputSelection{}) == 'Command output too long. The first 11 bytes:\n\n```\nabc\n```'
	stopped := process_content(ProcessOutput{}, &command, true, true, OutputSelection{})
	assert stopped.starts_with('The user stopped this command.') && !stopped.contains('timed out')
	assert process_content(ProcessOutput{ exit_code: u32(23) }, &command, false, false, OutputSelection{}) == 'Command "cmd" failed with exit code 23.'
	assert process_content(ProcessOutput{}, &command, false, false, OutputSelection{}) == 'Command terminated unexpectedly. No output was captured.'
}

fn test_worktree_paths_and_strict_write_grants() {
	println('test_worktree_paths_and_strict_write_grants')
	roots := [
		Worktree{ root_name: 'project', abs_path: '/work/project', has_root_dir: true, root_dir: '/work/project' },
		Worktree{ root_name: 'single.txt', abs_path: '/work/single.txt' },
	]
	for cd in ['project/src/../lib', '/work/project/./lib'] {
		assert resolve_cd_in_worktrees(&cd, .unix, &roots).value == '/work/project/lib'
	}
	for cd in ['project/../../etc', '/work/project2', 'single.txt'] {
		assert !resolve_cd_in_worktrees(&cd, .unix, &roots).present
	}
	windows := [Worktree{ root_name: 'project', has_root_dir: true, root_dir: 'C:\\work\\project' }]
	win_cd := 'C:/work/project/src/../lib'
	assert resolve_cd_in_worktrees(&win_cd, .windows, &windows).value == 'C:\\work\\project\\lib'
	paths := ['src/../lib', '/tmp/./build', '/../../bad']
	base := Text{ present: true, value: '/work/project' }
	assert join_write_paths(&paths, &base, .linux) == ['/work/project/lib', '/tmp/build']
	assert join_write_paths(&paths, &Text{}, .linux) == ['/tmp/build']
}

fn test_normal_and_pending_terminal_lifecycle() {
	println('test_normal_and_pending_terminal_lifecycle')
	begin_case()
	fixture.use_pending = true
	fixture.pending_op = .create_terminal
	fixture.polls = 1
	result := execute(ordinary_request(), .linux)
	assert result.ready && result.ok && result.output == '```\nhello\n```'
	assert !fixture.killed && !has_op(.probe_sandbox)
	assert (trace_for(.create_terminal).output_byte_limit or { u64(0) }) == command_output_limit
	assert fixture.trace.filter(it.op == .create_terminal).len == 1
	assert_released()
}

fn test_timeout_cancellation_and_terminal_stop() {
	println('test_timeout_cancellation_and_terminal_stop')
	begin_case()
	fixture.winner = .timeout
	request := TerminalRequest{ command: 'slow', cd: '.', timeout_ms: u64(5), selection: OutputSelection{ head_lines: u64(0) } }
	result := execute(request, .linux)
	assert result.ok && result.output == 'Command "slow" timed out. No output was captured.'
	assert fixture.killed && has_op(.await_exit)
	assert trace_for(.create_terminal).output_byte_limit == none
	assert_released()
	begin_case()
	fixture.winner = .cancelled
	cancelled := execute(ordinary_request(), .linux)
	assert cancelled.ok && cancelled.output.starts_with('The user stopped this command.')
	assert fixture.killed && !has_op(.was_cancelled_by_user)
	assert_released()
	begin_case()
	fixture.stopped = true
	stopped := execute(ordinary_request(), .linux)
	assert stopped.ok && stopped.output.starts_with('The user stopped this command.')
	assert !fixture.killed
	assert_released()
	begin_case()
	fixture.winner = .cancelled
	fixture.await_error = true
	missing_wait := execute(ordinary_request(), .linux)
	assert !missing_wait.ok && missing_wait.output == 'missing wait completion adapter'
	assert !has_op(.current_output)
	assert_released()
}

fn test_authorization_and_scope_floor_rejections() {
	println('test_authorization_and_scope_floor_rejections')
	begin_case()
	fixture.authorize_denied = true
	denied := execute(ordinary_request(), .linux)
	assert !denied.ok && denied.output == 'denied command' && !has_op(.persistent_permissions)
	assert_released()
	begin_case()
	fixture.unsandboxed_floor = true
	ineffective := execute(sandbox_request(SandboxInput{ allow_hosts: ['github.com'], fs_write_paths: ['src'] }), .linux)
	assert !ineffective.ok && ineffective.output.contains('`allow_hosts`, `fs_write_paths`') && !has_op(.create_terminal)
	assert_released()
	begin_case()
	fixture.floor = SandboxRequest{ allow_fs_write_all: true }
	narrowed := execute(sandbox_request(SandboxInput{ fs_write_paths: ['src'] }), .linux)
	assert !narrowed.ok && narrowed.output.contains('cannot narrow that')
	assert_released()
	begin_case()
	fixture.floor = SandboxRequest{ network: NetworkRequest{ kind: .any_host } }
	network := execute(sandbox_request(SandboxInput{ allow_hosts: ['github.com'] }), .linux)
	assert !network.ok && network.output.contains('`allow_hosts` cannot narrow that')
	assert_released()
}

fn test_sandbox_validation_and_canonical_grants() {
	println('test_sandbox_validation_and_canonical_grants')
	begin_case()
	invalid := execute(sandbox_request(SandboxInput{ allow_hosts: ['127.0.0.1'] }), .linux)
	assert !invalid.ok && invalid.output.contains('invalid pattern') && !has_op(.authorize_sandbox)
	assert_released()
	begin_case()
	missing_reason := execute(sandbox_request(SandboxInput{ allow_hosts: ['github.com'] }), .linux)
	assert !missing_reason.ok && missing_reason.output.contains('a `reason` is required')
	assert_released()
	begin_case()
	fixture.dir_missing = true
	missing_dir := execute(sandbox_request(SandboxInput{ fs_write_paths: ['src'] }), .linux)
	assert !missing_dir.ok && missing_dir.output.contains('directories that already exist') && !has_op(.authorize_sandbox)
	assert_released()
	begin_case()
	granted := execute(sandbox_request(SandboxInput{ fs_write_paths: ['src/../build'], allow_hosts: ['github.com'], reason: Text{ present: true, value: '  download build inputs  ' } }), .linux)
	assert granted.ok
	grant := trace_for(.authorize_sandbox)
	assert grant.reason == 'download build inputs'
	assert grant.request.write_paths[0].requested == '/work/project/build'
	assert grant.request.write_paths[0].resolved == '/canonical/work/project/build'
	assert trace_for(.create_terminal).wrap.network.kind == .restricted
	assert_released()
	begin_case()
	fixture.canonical_failed = true
	dropped := execute(sandbox_request(SandboxInput{ fs_write_paths: ['build'] }), .linux)
	assert dropped.ok && !has_op(.authorize_sandbox) && fixture.warnings.len == 1
	assert trace_for(.create_terminal).wrap.extra_write_paths.len == 0
	assert_released()
}

fn test_remote_specific_hosts_and_saved_grants() {
	println('test_remote_specific_hosts_and_saved_grants')
	begin_case()
	fixture.local = false
	remote := execute(sandbox_request(SandboxInput{ allow_hosts: ['github.com'] }), .linux)
	assert !remote.ok && remote.output.starts_with('This platform or project cannot restrict')
	assert_released()
	begin_case()
	fixture.local = false
	fixture.force_effective_hosts = true
	saved := execute(sandbox_request(SandboxInput{}), .linux)
	assert !saved.ok && saved.output.contains('saved host-specific network grant')
	assert_released()
}

fn test_escalation_denial_and_unsandboxed_notes() {
	println('test_escalation_denial_and_unsandboxed_notes')
	begin_case()
	fixture.grant_denied = true
	denied := execute(sandbox_request(SandboxInput{ unsandboxed: true, reason: Text{ present: true, value: 'write metadata' } }), .linux)
	assert denied.ok && denied.output == 'Command cancelled: user denied permission to run outside the sandbox (denied grant).'
	assert !has_op(.create_terminal)
	assert_released()
	begin_case()
	fixture.unsandboxed_floor = true
	standing := execute(sandbox_request(SandboxInput{}), .linux)
	assert standing.ok && standing.output.contains('WITHOUT an OS sandbox')
	assert !has_op(.probe_sandbox) && trace_for(.update_fields).note.kind == .disabled_for_thread
	assert_released()
}

fn test_probe_retry_fallback_and_fail_closed_platform() {
	println('test_probe_retry_fallback_and_fail_closed_platform')
	begin_case()
	fixture.probe_failures = 2
	fixture.fallback = .retry
	retried := execute(sandbox_request(SandboxInput{}), .linux)
	assert retried.ok && fixture.probe_count == 3
	assert fixture.trace.filter(it.op == .authorize_fallback).map(it.retries) == [
		u64(0),
		1,
	]
	assert_released()
	begin_case()
	fixture.probe_failures = 1
	fixture.fallback = .run_unsandboxed
	fallback := execute(sandbox_request(SandboxInput{}), .windows)
	assert fallback.ok && fallback.output.contains('created (sandbox unavailable 1).')
	assert !trace_for(.create_terminal).has_wrap && trace_for(.update_fields).note.kind == .creation_failed
	assert trace_for(.update_fields).note.error_payload == '{"fixture_error":1}'
	assert_released()
	begin_case()
	fixture.probe_failures = 1
	denied := execute(sandbox_request(SandboxInput{}), .linux)
	assert denied.ok && denied.output.contains('user declined') && !has_op(.create_terminal)
	assert_released()
	begin_case()
	fixture.probe_failures = 1
	mac := execute(sandbox_request(SandboxInput{}), .macos)
	assert !mac.ok && mac.output == 'Cannot create a sandbox for this command: sandbox unavailable 1'
	assert !has_op(.authorize_fallback) && !has_op(.create_terminal)
	assert_released()
}

fn test_wire_defaults_aliases_sequences_and_bounds() {
	println('test_wire_defaults_aliases_sequences_and_bounds')
	text := '{"command":"echo","cd":".","allow_fs_write":false,"reason":""}'
	input := sandboxed_input_deserialize(&text) or { panic(err) }
	assert input.allow_fs_write_all != none && !option_true(input.allow_fs_write_all) && input.reason.present && input.reason.value == ''
	assert input.timeout_ms == none && input.allow_hosts.len == 0
	encoded := sandboxed_input_serialize(&input) or { panic(err) }
	assert encoded.contains('"allow_fs_write_all":false') && !encoded.contains('"allow_fs_write":')
	sequence := '["cmd",".",null,0,18446744073709551615]'
	seq := input_deserialize(&sequence) or { panic(err) }
	assert (seq.head_lines or { u64(99) }) == u64(0) && (seq.tail_lines or { u64(0) }) == u64(18446744073709551615)
	for bad in ['{"command":"x","cd":".","timeout_ms":-0}', '{"command":"x","cd":".","head_lines":1.0}',
		'{"command":"x","cd":".","tail_lines":18446744073709551616}',
		'{"command":"x","command":"y","cd":"."}'] {
		if _ := input_deserialize(&bad) {
			assert false, 'invalid wire input accepted'
		}
	}
	duplicate_alias := '{"command":"x","cd":".","allow_fs_write":true,"allow_fs_write_all":false}'
	if _ := sandboxed_input_deserialize(&duplicate_alias) {
		assert false
	}
	assert sandboxed_input_schema(.linux).fields.len == 11
	assert sandboxed_input_schema(.linux).fields[7].description.contains('every path here must be a directory that already exists')
}
