// SPDX-License-Identifier: GPL-3.0-or-later
module projectenvironment
import sync.arc

struct Trace { mut: setting DirenvSettings = .shell_hook metadata []string captures []string commands []CommandRequest remote []RemoteRequest scheduled int emitted int closed int logs []string }
struct TraceCell { mut: data shared Trace }
struct TestRuntime { values map[string]string metadata_error bool capture_error bool is_file bool no_parent bool direnv bool output string command_failed bool deferred bool mut: trace arc.Arc[TraceCell] }
fn (host &TestRuntime) load_direnv_setting() DirenvSettings { cell := host.trace.get(); rlock cell.data { return cell.data.setting } }
fn (host &TestRuntime) metadata_is_directory(path &string) !bool { cell := host.trace.get(); lock cell.data { cell.data.metadata << path.clone() }; if host.metadata_error { return error('missing path') }; return !host.is_file }
fn (host &TestRuntime) parent_path(path &string) ?string { if host.no_parent || *path == '/' { return none }; return path.all_before_last('/') }
fn (host &TestRuntime) shell_command(shell &Shell) !ShellCommand { return ShellCommand{program: if shell.kind == .system { '/bin/sh' } else { shell.program.clone() }, arguments: shell.arguments.clone()} }
fn (host &TestRuntime) capture_shell(program &string, arguments &[]string, path &string) !map[string]string { cell := host.trace.get(); lock cell.data { cell.data.captures << path.clone() }; if host.capture_error { return error('capture failed') }; return host.values.clone() }
fn (host &TestRuntime) which(program &string) ?string { assert *program == 'direnv'; return if host.direnv { ?string('/bin/direnv') } else { ?string(none) } }
fn (host &TestRuntime) run_command(request CommandRequest) !CommandOutput { cell := host.trace.get(); lock cell.data { cell.data.commands << request }; return CommandOutput{success: !host.command_failed, status: '1', stdout: host.output.clone(), stderr: 'failure'} }
fn (host &TestRuntime) remote_environment(request RemoteRequest) !map[string]string { cell := host.trace.get(); lock cell.data { cell.data.remote << request }; return {'REMOTE': 'yes'} }
fn (host &TestRuntime) schedule(task EnvironmentTask) ! { mut owned := task; defer { owned.drop() }; cell := host.trace.get(); lock cell.data { cell.data.scheduled++ }; if !host.deferred { result := owned.run(); assert result.values.len >= 0 } }
fn (host &TestRuntime) home_directory() !string { return '/home/test' }
fn (host &TestRuntime) emit(event ProjectEnvironmentEvent) { assert event.kind == .errors_updated; cell := host.trace.get(); lock cell.data { cell.data.emitted++ } }
fn (host &TestRuntime) log(level LogLevel, message &string) { cell := host.trace.get(); lock cell.data { cell.data.logs << message.clone() } }
fn (mut host TestRuntime) close() { cell := host.trace.get(); lock cell.data { cell.data.closed++ }; host.trace.drop() }

fn test_cli_origin_and_test_support_shortcuts() {
	trace := arc.new(TraceCell{}); runtime := new_runtime(TestRuntime{trace: trace.clone()}); store := new_worktree_store([]Worktree{})
	mut environment := new({'A': 'B'}, store.downgrade(), none, false, runtime.clone(), BuildOptions{}); defer { environment.drop() }
	inherited := environment.inherited_cli_environment() or { panic('CLI') }; assert zed_environment_origin_marker !in inherited
	buffer := Buffer{}; task := environment.buffer_environment(&buffer, &store); result := task.run()
	assert result.has_value && result.values['A'] == 'B' && result.values[zed_environment_origin_marker] == 'cli'
	mut testing := new(none, store.downgrade(), none, false, runtime.clone(), BuildOptions{test_support: true}); defer { testing.drop() }
	empty_task := testing.local_directory_environment(&Shell{}, '/ignored'); assert empty_task.run().has_value && empty_task.run().values.len == 0
	cell := trace.get(); rlock cell.data { assert cell.data.scheduled == 0 && cell.data.metadata.len == 0 }
}
fn test_local_tasks_share_identity_execute_once_and_clone_results() {
	trace := arc.new(TraceCell{}); runtime := new_runtime(TestRuntime{trace: trace.clone(), values: {'PATH': '/bin'}}); store := new_worktree_store([]Worktree{})
	mut environment := new(none, store.downgrade(), none, false, runtime.clone(), BuildOptions{}); defer { environment.drop() }
	one := environment.local_directory_environment(&Shell{}, '/one'); two := environment.local_directory_environment(&Shell{}, '/one')
	assert arc.ptr_eq(&one.owner, &two.owner)
	mut result := one.run().values.clone(); result['PATH'] = 'changed'
	assert two.run().values['PATH'] == '/bin' && two.run().values[zed_environment_origin_marker] == 'worktree-shell'
	other := environment.local_directory_environment(&Shell{kind: .program, program: 'bash'}, '/one'); assert !arc.ptr_eq(&one.owner, &other.owner)
	cell := trace.get(); rlock cell.data { assert cell.data.scheduled == 2 && cell.data.captures == ['/one', '/one'] }
}
fn test_direct_direnv_merging_original_capture_path_and_parent_cwd() {
	trace := arc.new(TraceCell{data: Trace{setting: .direct}})
	runtime := new_runtime(TestRuntime{trace: trace.clone(), values: {'REMOVE': 'old', 'KEEP': 'kept', 'TERM': 'color'}, is_file: true, direnv: true, output: '{"REMOVE":null,"ADD":"new"}'}); store := new_worktree_store([]Worktree{})
	mut environment := new(none, store.downgrade(), none, false, runtime.clone(), BuildOptions{}); defer { environment.drop() }
	task := environment.local_directory_environment(&Shell{}, '/project/file'); result := task.run()
	assert result.has_value && 'REMOVE' !in result.values && result.values['ADD'] == 'new' && result.values['KEEP'] == 'kept' && result.values['TERM'] == 'color'
	cell := trace.get(); rlock cell.data { assert cell.data.captures == ['/project/file']; assert cell.data.commands.len == 1; command := &cell.data.commands[0]; assert command.program == '/bin/direnv' && command.arguments == ['export', 'json']; assert command.directory == '/project' && command.environment['TERM'] == 'dumb' }
}
fn test_windows_and_disabled_direnv_paths() {
	trace := arc.new(TraceCell{data: Trace{setting: .direct}}); runtime := new_runtime(TestRuntime{trace: trace.clone(), values: {'Path': 'windows', 'PATH': 'old'}, direnv: true}); store := new_worktree_store([]Worktree{})
	mut environment := new(none, store.downgrade(), none, false, runtime.clone(), BuildOptions{windows: true}); defer { environment.drop() }
	task := environment.local_directory_environment(&Shell{}, '/windows'); result := task.run(); assert result.values['PATH'] == 'windows' && 'Path' !in result.values
	cell := trace.get(); lock cell.data { assert cell.data.commands.len == 0; cell.data.setting = .disabled }
	disabled := environment.local_directory_environment(&Shell{}, '/disabled'); assert disabled.run().has_value && disabled.run().values == {zed_environment_origin_marker: 'worktree-shell'}
	rlock cell.data { assert cell.data.metadata == ['/windows'] }
}
fn test_error_queue_and_nonfatal_direnv_failure() {
	trace := arc.new(TraceCell{}); runtime := new_runtime(TestRuntime{trace: trace.clone(), metadata_error: true}); store := new_worktree_store([]Worktree{})
	mut environment := new(none, store.downgrade(), none, false, runtime.clone(), BuildOptions{}); defer { environment.drop() }
	task := environment.local_directory_environment(&Shell{}, '/missing'); assert !task.run().has_value
	assert environment.peek_environment_error() or { '' } == 'Failed to open /missing'
	assert environment.peek_environment_error() or { '' } == 'Failed to open /missing'
	assert environment.pop_environment_error() or { '' } == 'Failed to open /missing'
	assert environment.pop_environment_error() == none
	cell := trace.get(); lock cell.data { cell.data.setting = .direct }
	failed_runtime := new_runtime(TestRuntime{trace: trace.clone(), values: {'PATH': '/base'}, direnv: true, command_failed: true})
	mut fallback := new(none, store.downgrade(), none, false, failed_runtime.clone(), BuildOptions{}); defer { fallback.drop() }
	fallback_task := fallback.local_directory_environment(&Shell{}, '/project'); assert fallback_task.run().has_value && fallback_task.run().values['PATH'] == '/base'
	assert fallback.pop_environment_error() or { '' } == 'Failed to load direnv environment'
	rlock cell.data { assert cell.data.emitted == 2 }
}
fn test_default_paths_live_store_updates_and_directory_read_behavior() {
	trace := arc.new(TraceCell{}); runtime := new_runtime(TestRuntime{trace: trace.clone()}); store := new_worktree_store([Worktree{id: 1, absolute_path: '/hidden', visible: false}, Worktree{id: 2, absolute_path: '/first/file', single_file: true}, Worktree{id: 3, absolute_path: '/visible'}])
	mut environment := new(none, store.downgrade(), none, false, runtime.clone(), BuildOptions{}); defer { environment.drop() }
	first := environment.default_environment(); assert first.run().has_value
	store.replace_worktrees([Worktree{id: 4, absolute_path: '/later/file', single_file: true}]); file_parent := environment.default_environment(); assert file_parent.run().has_value
	store.replace_worktrees([]Worktree{})
	second := environment.default_environment(); assert second.run().has_value; outside := environment.directory_environment('/outside'); assert outside.run().has_value
	cell := trace.get(); rlock cell.data { assert cell.data.captures == ['/visible', '/later', '/home/test', '/outside'] }
	buffer := Buffer{worktree_id: 999}; missing := environment.buffer_environment(&buffer, &store); assert !missing.run().has_value
}
fn test_remote_rpc_cache_and_entity_lifetime_independent_of_transport() {
	trace := arc.new(TraceCell{}); runtime := new_runtime(TestRuntime{trace: trace.clone(), values: {'LOCAL': 'yes'}}); store := new_worktree_store([]Worktree{})
	mut client := new_remote_client(runtime.clone(), 'remote-shell'); weak := client.downgrade()
	mut environment := new(none, store.downgrade(), weak.clone(), true, runtime.clone(), BuildOptions{}); defer { environment.drop() }
	one := environment.directory_environment('/remote'); two := environment.directory_environment('/remote'); assert arc.ptr_eq(&one.owner, &two.owner); assert one.run().values == {'REMOTE': 'yes'}
	client.drop(); expired := weak.owner.upgrade() == none; assert expired
	local := environment.directory_environment('/fallback'); assert local.run().values['LOCAL'] == 'yes'
	cell := trace.get(); rlock cell.data { assert cell.data.remote.len == 1; assert cell.data.remote[0].project_id == 0; assert cell.data.remote[0].shell.program == 'remote-shell'; assert cell.data.remote[0].directory == '/remote' }
}
fn completed_task_after_scope(trace arc.Arc[TraceCell], deferred bool) (EnvironmentTask, arc.Weak[RuntimeState]) {
	mut runtime := new_runtime(TestRuntime{trace: trace, values: {'VALUE': 'retained'}, deferred: deferred, metadata_error: deferred}); defer { runtime.drop() }; weak := runtime.downgrade()
	mut store := new_worktree_store([]Worktree{}); defer { store.drop() }
	mut environment := new(none, store.downgrade(), none, false, runtime.clone(), BuildOptions{}); defer { environment.drop() }
	return environment.local_directory_environment(&Shell{}, '/project'), weak
}
fn test_completed_shared_result_releases_captured_runtime() {
	trace := arc.new(TraceCell{}); task, weak := completed_task_after_scope(trace.clone(), false); expired := weak.upgrade() == none; assert expired
	assert task.run().values['VALUE'] == 'retained'; cell := trace.get(); rlock cell.data { assert cell.data.closed == 1 }
}

fn test_pending_task_cancellation_and_disconnected_error_receiver() {
 trace := arc.new(TraceCell{})
 task, weak := completed_task_after_scope(trace.clone(), true)
 mut retained := weak.upgrade() or { panic('pending runtime released early') }
 retained.drop()
 result := task.run()
 assert !result.has_value
 expired := weak.upgrade() == none; assert expired
 mut canceled, canceled_weak := completed_task_after_scope(trace.clone(), true)
 canceled.drop()
 canceled_expired := canceled_weak.upgrade() == none; assert canceled_expired
 cell := trace.get(); rlock cell.data { assert cell.data.closed == 2 && cell.data.emitted == 0 }
}
