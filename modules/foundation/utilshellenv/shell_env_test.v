// vtest vflags: -ownership
module utilshellenv

import modules.foundation.shellutil
import sync.arc

fn success_message() string { return 'captured despite failure' }
fn failure_message() string { return 'capture failed' }
fn never_message() string { panic('diagnostic closure must remain lazy') }
fn warning_check(value &string) { assert *value == 'captured despite failure' }
fn ignore_warning(_ &string) {}

fn test_noisy_environment_requires_json_string_values_and_ignores_trailing_noise() {
	output := 'startup {not json}\n{"bad": 123}\n{"PATH":"/usr/bin","brace":"}\\\"{","unicode":"é"}\nshutdown'.to_owned()
	values := parse_env_map_from_noisy_output(&output) or { panic(err) }
	assert values['PATH'] == '/usr/bin'
	assert values['brace'] == '}"{'
	assert values['unicode'] == 'é'
	assert output.starts_with('startup')
	for invalid in ['noise only', '{"BAD":true}', '{"BAD":null}', '{"BAD":["nested"]}', '{"BAD":123}'] {
		parse_env_map_from_noisy_output(&invalid) or { assert err.msg().contains('Failed to find JSON'); continue }
		assert false
	}
}

fn test_every_duplicate_member_is_validated_before_overwrite() {
	for invalid in [
		r'{"A":123,"A":"wrong"}',
		r'{"A":true,"A":"wrong"}',
		r'{"A":null,"A":"wrong"}',
		r'{"A":["bad"],"A":"wrong"}',
		r'{"A":"first","A":123}',
		r'{"A":"first",}',
		r'{"A":"first" "B":"second"}',
	] {
		output := '${invalid} {"PATH":"/real"} trailing noise'
		values := parse_env_map_from_noisy_output(&output)!
		assert values.len == 1 && values['PATH'] == '/real'
	}
	valid := r'{"A":"first","\u0041":"last"}'
	values := parse_env_map_from_noisy_output(&valid)!
	assert values.len == 1 && values['A'] == 'last'
	empty := '{ \t\r\n }'
	assert parse_env_map_from_noisy_output(&empty)!.len == 0
}

fn test_json_keys_and_values_require_valid_unicode_scalars() {
	for invalid in [
		r'{"A":"\ud800","A":"wrong"}',
		r'{"A":"\udfff"}',
		r'{"A":"\udc00\ud800"}',
		r'{"A":"\ud800\u0041"}',
		r'{"A":"\ud800x\udc00"}',
		r'{"\ud800":"bad"}',
		r'{"\udfff":"bad"}',
	] {
		output := '${invalid} {"PATH":"/real"}'
		values := parse_env_map_from_noisy_output(&output)!
		assert values.len == 1 && values['PATH'] == '/real'
	}
	valid := r'{"\uD83D\uDE00":"\ud83d\ude00","boundary":"\udbff\udfff","literal":"\\uD800"}'
	values := parse_env_map_from_noisy_output(&valid)!
	assert values['😀'] == '😀'
	assert values['boundary'].bytes() == [u8(0xf4), 0x8f, 0xbf, 0xbf]
	assert values['literal'] == r'\uD800'
}

fn test_parse_before_exit_status_and_lazy_diagnostics() {
	valid := 'noise {"A":"B"} noise'.to_owned()
	captured := parse_env_output(&valid, &ExitStatus{code: 1}, success_message, never_message, warning_check) or { panic(err) }
	assert captured['A'] == 'B'
	_ := parse_env_output(&valid, &ExitStatus{}, never_message, never_message, ignore_warning) or { panic(err) }
	invalid := 'not json'.to_owned()
	parse_env_output(&invalid, &ExitStatus{code: 2}, never_message, failure_message, ignore_warning) or {
		assert err.msg().contains('capture failed. Failed to deserialize')
		assert err.msg().ends_with('output: not json')
		return
	}
	assert false
}

fn test_lossy_utf8_retains_valid_unicode_and_replaces_invalid_sequences() {
	valid := 'abé🙀'.bytes()
	assert lossy_utf8(&valid) == 'abé🙀'
	invalid := [u8(0x61), 0xe2, 0x82, 0x62, 0xff, 0xc0, 0xaf]
	assert lossy_utf8(&invalid) == 'a�b���'
}

fn executable() !string { return '/path with space/zed'.to_owned() }
fn safe_executable(kind shellutil.ShellKind) !string { _ = kind; return "'/path with space/zed'".to_owned() }
fn runtime(windows bool) CaptureRuntime { return CaptureRuntime{is_windows: windows, shell: shellutil.ShellRuntime{}, current_exe: executable, get_shell_safe_zed_path: safe_executable, warning: ignore_warning} }

fn test_shell_commands_and_fd_selection() {
	args := ['--extra']
	directory := '-project'.to_owned()
	unix_runtime := runtime(false)
	for name in ['csh', 'tcsh', 'fish', 'nu', 'pwsh', 'xonsh', 'rc', 'bash'] {
		command, descriptor := build_unix_command(&name, &args, &directory, &unix_runtime) or { panic(err) }
		assert command.args[0] == '--extra'
		assert command.args.last().contains('cd ./-project;')
		assert command.new_session
		match name {
			'csh', 'tcsh' { assert command.arg0 or { '' } == '-'; assert '-l' !in command.args }
			'fish' { assert command.args.last().starts_with('emit fish_prompt;') }
			'nu' { assert '-e' in command.args; assert '-i' !in command.args; assert command.args.last().ends_with('; exit'); assert descriptor == 1 }
			'pwsh' { assert command.args.last().contains('&'); assert command.args.last().ends_with('> /dev/fd/0') }
			'xonsh' { assert descriptor == 2 && command.args.last().ends_with('o>e') }
			'rc' { assert descriptor == 0 && command.args.last().ends_with('>[1=0]') }
			else { assert descriptor == 0 }
		}
	}
	windows_runtime := runtime(true)
	cmd_name := 'cmd.exe'.to_owned()
	win_dir := 'C:\\project\\'.to_owned()
	command := build_windows_command(&cmd_name, &args, &win_dir, &windows_runtime) or { panic(err) }
	assert command.args == ['--extra', '/d', '/c', 'cd', 'C:\\project', '&&', '/path with space/zed', '--printenv']
	ps_name := 'pwsh.exe'.to_owned()
	ps := build_windows_command(&ps_name, &args, &directory, &windows_runtime) or { panic(err) }
	assert ps.args[1..4] == ['-NonInteractive', '-NoProfile', '-Command']
	assert ps.args.last().contains('Set-Location ./-project; & ')
}

struct TestProcessHost {
mut:
	commands []Command
	steps []string
}
fn (mut host TestProcessHost) pipe() !(Descriptor, Descriptor) { host.steps << 'pipe'; return Descriptor{id: 10}, Descriptor{id: 11} }
fn (mut host TestProcessHost) spawn(command &Command) !Process {
	host.steps << 'spawn'
	// Record command data without retaining the original native fd leases.
	mut snapshot := Command{program: command.program.clone(), args: command.args.clone(), new_session: command.new_session, stdin: command.stdin, stdout: command.stdout, stderr: command.stderr}
	for index in 0 .. command.fd_mappings.len {
		snapshot.fd_mappings << FdMapping{parent_fd: Descriptor{id: command.fd_mappings[index].parent_fd.id}, child_fd: command.fd_mappings[index].child_fd}
	}
	host.commands << snapshot
	return Process{id: 12}
}
fn (mut host TestProcessHost) read_to_end(reader &Descriptor) ![]u8 { assert reader.id == 10; host.steps << 'read'; return '{"A":"B"}'.bytes() }
fn (mut host TestProcessHost) output(process &Process) !ProcessOutput { assert process.id == 12; host.steps << 'output'; return ProcessOutput{status: ExitStatus{code: 1}, stdout: 'noise {"W":"V"} shutdown'.bytes(), stderr: 'startup failure'.bytes()} }

fn test_capture_owns_process_handles_and_read_before_wait_order() {
	mut host := TestProcessHost{}
	config := runtime(false)
	name := 'bash'.to_owned()
	args := []string{}
	directory := '/project'.to_owned()
	values := capture(&name, &args, &directory, &config, mut host) or { panic(err) }
	assert values['A'] == 'B'
	assert host.steps == ['pipe', 'spawn', 'read', 'output']
	assert host.commands[0].fd_mappings[0].parent_fd.id == 11
	assert host.commands[0].fd_mappings[0].child_fd == 0
	assert host.commands[0].stdin == .null_device
	assert host.commands[0].stdout == .piped && host.commands[0].stderr == .piped
	mut windows_host := TestProcessHost{}
	win_runtime := runtime(true)
	windows := capture(&name, &args, &directory, &win_runtime, mut windows_host) or { panic(err) }
	assert windows['W'] == 'V'
	assert windows_host.steps == ['spawn', 'output']
}

struct ReleasingProcessHost {
	process_releases arc.Atomic[int]
	reader_releases arc.Atomic[int]
	writer_releases arc.Atomic[int]
	fail_spawn bool
	fail_read bool
	fail_output bool
mut:
	output_calls int
}
fn (mut host ReleasingProcessHost) pipe() !(Descriptor, Descriptor) {
	reader_counter := host.reader_releases.clone()
	writer_counter := host.writer_releases.clone()
	return Descriptor{id: 10, close: fn [reader_counter] (id int) { assert id == 10; reader_counter.add(1) }}, Descriptor{id: 11, close: fn [writer_counter] (id int) { assert id == 11; writer_counter.add(1) }}
}
fn (mut host ReleasingProcessHost) spawn(command &Command) !Process {
	assert command.fd_mappings.len == 1
	if host.fail_spawn { return error('spawn failed') }
	counter := host.process_releases.clone()
	return Process{id: 12, release: fn [counter] (id u64) { assert id == 12; counter.add(1) }}
}
fn (mut host ReleasingProcessHost) read_to_end(reader &Descriptor) ![]u8 {
	assert reader.id == 10
	assert host.writer_releases.load() == 1
	if host.fail_read { return error('read failed') }
	return r'{"A":"B"}'.bytes()
}
fn (mut host ReleasingProcessHost) output(process &Process) !ProcessOutput {
	assert process.id == 12
	host.output_calls++
	if host.fail_output { return error('wait failed') }
	return ProcessOutput{}
}
fn test_process_and_pipes_release_after_success_and_early_errors() {
	for failure in 0 .. 4 {
		process_releases := arc.new_atomic(0)
		reader_releases := arc.new_atomic(0)
		writer_releases := arc.new_atomic(0)
		mut host := ReleasingProcessHost{
			process_releases: process_releases.clone()
			reader_releases: reader_releases.clone()
			writer_releases: writer_releases.clone()
			fail_spawn: failure == 3
			fail_read: failure == 1
			fail_output: failure == 2
		}
		if result := spawn_and_read_fd(Command{program: 'shell'}, 0, mut host) {
			assert failure == 0 && result.environment == r'{"A":"B"}'.bytes()
		} else {
			assert err.msg() == match failure { 1 { 'read failed' } 2 { 'wait failed' } else { 'spawn failed' } }
		}
		assert process_releases.load() == if failure == 3 { 0 } else { 1 }
		assert reader_releases.load() == 1
		assert writer_releases.load() == 1
		assert host.output_calls == if failure in [1, 3] { 0 } else { 1 }
	}
}
fn test_process_drop_is_idempotent() {
	counter := arc.new_atomic(0)
	{
		retained := counter.clone()
		mut process := Process{id: 42, release: fn [retained] (id u64) { assert id == 42; retained.add(1) }}
		process.drop()
		process.drop()
		assert counter.load() == 1
	}
	assert counter.load() == 1
}

fn fake_environment() map[string]string { return {'A': 'B'} }
fn check_printed(text &string) { values := parse_env_map_from_noisy_output(text) or { panic(err) }; assert values['A'] == 'B' }
fn failed_serialization(_ &map[string]string) !string { return error('encoder failed') }
fn check_error(text &string) { assert *text == 'Error serializing environment variables: encoder failed' }
fn check_exit(code int) { assert code == 1 }
fn test_print_environment_and_serialization_failure() {
	print_env_with_runtime(&PrintRuntime{environment: fake_environment, stdout: check_printed})
	print_env_with_runtime(&PrintRuntime{environment: fake_environment, serialize: failed_serialization, stderr: check_error, exit: check_exit})
}

fn test_descriptor_closes_once_even_after_explicit_cleanup() {
	counter := arc.new_atomic(0)
	{
		retained := counter.clone()
		mut descriptor := Descriptor{id: 0, close: fn [retained] (id int) {
			assert id == 0
			retained.add(1)
		}}
		descriptor.drop()
		descriptor.drop()
	}
	assert counter.load() == 1
}

fn test_directory_conversion_replaces_invalid_bytes_before_quoting() {
	directory := [u8(45), 97, 0xe2, 0x82, 98].bytestr()
	expected := './-a�b'
	args := []string{}
	bash := 'bash'
	unix := runtime(false)
	command, _ := build_unix_command(&bash, &args, &directory, &unix)!
	assert shell_directory(&directory) == expected
	assert command.args.last().contains(expected), command.args.last()
	cmd := 'cmd.exe'
	windows := runtime(true)
	win_command := build_windows_command(&cmd, &args, &directory, &windows)!
	assert win_command.args[3] == expected
}
