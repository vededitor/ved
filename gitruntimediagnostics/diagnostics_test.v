// SPDX-License-Identifier: GPL-3.0-or-later
module gitruntimediagnostics

import json2
import sync.arc

struct Trace { mut: warnings []string commands []string refreshes []RefreshOptions }
struct TraceCell { mut: trace shared Trace }
struct TestRuntime {
	trace arc.Arc[TraceCell]
	data []Process
	files map[string]string
	programs []string
	fail_pid bool
	fail_command bool
}
fn (host &TestRuntime) current_pid() !u32 { if host.fail_pid { return error('no pid') }; return 10 }
fn (host &TestRuntime) processes(options RefreshOptions) ![]Process {
	cell := host.trace.get()
	lock cell.trace { cell.trace.refreshes << options }
	return host.data.clone()
}
fn (host &TestRuntime) read_file(path &string) !string {
	if content := host.files[*path] { return content.clone() }
	return error('not readable')
}
fn (host &TestRuntime) exists(path &string) bool { return *path in host.programs }
fn (host &TestRuntime) run(program &string, arguments &[]string) !CommandOutput {
	cell := host.trace.get()
	lock cell.trace { cell.trace.commands << '${*program} ${arguments.join(' ')}' }
	return CommandOutput{success: !host.fail_command, status: '1', stdout: 'captured', stderr: 'failure'}
}
fn (host &TestRuntime) warn(message &string) { cell := host.trace.get(); lock cell.trace { cell.trace.warnings << message.clone() } }
fn sample_processes() []Process {
	return [Process{pid: 10, parent: 1, name: 'zed'}, Process{pid: 11, parent: 10, name: 'git', command: ['git', 'TOKEN=secret'], status: 'Sleep', run_time_seconds: 2}, Process{pid: 12, parent: 10, name: 'node'}, Process{pid: 13, parent: 11, name: 'git-remote-https'}, Process{pid: 20, parent: 1, name: 'unrelated'}]
}
fn test_redaction_and_garbled_argv() {
	for input in ['A=1', '_FOO=bar', 'PATH=/bin', 'TOKEN=abc=def', 'PASSWORD='] {
		assert redact_env_var_entry(input.clone()) == input.all_before('=') + '=<redacted>'
	}
	for input in ['--foo=bar', '-x=y', '/path=value', 'foo=bar', '=value', '1X=y', 'ÉX=x'] { assert redact_env_var_entry(input.clone()) == input }
	assert sanitize_cmd([]string{}) == none
	assert sanitize_cmd(['FOO=1', 'BAR=2']) == none
	values := sanitize_cmd(['git', 'A=1']) or { panic('missing argv') }
	assert values == ['git', 'A=<redacted>']
}
fn test_transitive_descendants_and_process_json() {
	data := sample_processes()
	assert descendants_of(&data, 10) == [u32(11), 12, 13]
	trace := arc.new(TraceCell{})
	host := Runtime(TestRuntime{trace: trace.clone(), data: data.clone()})
	result := collect_process_tree(&host) or { panic(err) }
	encoded := json2.encode(result)
	assert encoded.contains('"descendant_count":3')
	assert encoded.contains('TOKEN=<redacted>')
	assert !encoded.contains('secret')
	assert !encoded.contains('unrelated')
	cell := trace.get()
	rlock cell.trace { assert cell.trace.refreshes.len == 1; assert cell.trace.refreshes[0].command; assert cell.trace.refreshes[0].executable }
}
fn test_linux_partial_failures_and_state_parsing() {
	trace := arc.new(TraceCell{})
	host := Runtime(TestRuntime{trace: trace.clone(), data: [Process{pid: 11, parent: 10, name: 'git'}], files: {'/proc/11/wchan': ' futex_wait\n', '/proc/11/status': 'Name:\tgit\nState:\tS (sleeping)\n'}})
	result := collect_linux_proc_info(&host) or { panic(err) }
	encoded := json2.encode(result)
	assert encoded.contains('"wchan":"futex_wait"')
	assert encoded.contains('"state":"S (sleeping)"')
	failing := Runtime(TestRuntime{trace: trace.clone(), data: [Process{pid: 11, parent: 10, name: 'git'}]})
	missing := collect_linux_proc_info(&failing) or { panic(err) }
	assert json2.encode(missing).contains('"wchan":null')
	cell := trace.get()
	rlock cell.trace { assert cell.trace.warnings.len == 2 }
}
fn test_gather_omits_failure_and_macos_uses_git_only() {
	trace := arc.new(TraceCell{})
	failing := Runtime(TestRuntime{trace: trace.clone(), fail_pid: true})
	result := gather(&failing, .linux)
	assert json2.encode(result) == '{}'
	host := Runtime(TestRuntime{trace: trace.clone(), data: sample_processes(), programs: ['/usr/bin/sample', '/usr/sbin/lsof']})
	mac := collect_macos_git_child_diagnostics(&host) or { panic(err) }
	assert json2.encode(mac).contains('"sample":"captured"')
	cell := trace.get()
	rlock cell.trace {
		assert cell.trace.warnings.len == 2
		assert cell.trace.commands == ['/usr/bin/sample 11 2 -mayDie', '/usr/sbin/lsof -p 11', '/usr/bin/sample 13 2 -mayDie', '/usr/sbin/lsof -p 13']
	}
}
fn test_macos_omits_unavailable_tools_and_failed_outputs() {
	trace := arc.new(TraceCell{})
	missing := Runtime(TestRuntime{trace: trace.clone(), data: sample_processes()})
	result := collect_macos_git_child_diagnostics(&missing) or { panic(err) }
	assert result is json2.Null
	failing := Runtime(TestRuntime{trace: trace.clone(), data: sample_processes(), programs: ['/usr/bin/lsof'], fail_command: true})
	output := collect_macos_git_child_diagnostics(&failing) or { panic(err) }
	encoded := json2.encode(output)
	assert !encoded.contains('"lsof"')
	assert encoded.contains('"pid":11')
	cell := trace.get()
	rlock cell.trace { assert cell.trace.warnings.len == 2; assert cell.trace.commands == ['/usr/bin/lsof -p 11', '/usr/bin/lsof -p 13'] }
}
fn test_utf8_boundary_and_independent_owned_outputs() {
	assert truncate('aé中z'.to_owned(), 3) == 'aé\n…(truncated)'
	assert truncate('aé中z'.to_owned(), 4) == 'aé\n…(truncated)'
	assert truncate('é'.to_owned(), 0) == '\n…(truncated)'
	assert truncate('é'.to_owned(), 2) == 'é'
	mut source := Process{command: ['git'.to_owned(), 'TOKEN=value'.to_owned()]}
	result := sanitize_cmd(source.command.clone()) or { panic('missing argv') }
	source = Process{command: ['changed']}
	assert result == ['git', 'TOKEN=<redacted>']
}
