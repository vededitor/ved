// vtest vflags: -ownership
module diagnosticstool

struct MockProject {
mut:
	path_found bool = true
	open_error string
	pull_error string
	workspace_success bool = true
	groups []DiagnosticGroup
	summaries []DiagnosticSummary
	calls []string
	warnings []string
}

fn (project &MockProject) find_project_path(_id u64, path &string) ?string {
	if !project.path_found { return none }
	return path.clone()
}
fn (project &MockProject) snapshot(_id u64, _buffer &BufferHandle) ![]DiagnosticGroup { return project.groups.clone() }
fn (project &MockProject) diagnostic_summaries(_id u64) []DiagnosticSummary { return project.summaries.clone() }
fn (mut project MockProject) open_buffer(_id u64, path &string) chan TaskResult[BufferHandle] {
	project.calls << 'open:${*path}'
	if project.open_error != '' { return failed[BufferHandle](project.open_error.clone()) }
	return ready(BufferHandle{ path: path.clone() })
}
fn (mut project MockProject) pull_diagnostics_for_buffer(_id u64, _buffer &BufferHandle) chan TaskResult[bool] {
	project.calls << 'pull-file'
	if project.pull_error != '' { return failed[bool](project.pull_error.clone()) }
	return ready(true)
}
fn (mut project MockProject) pull_workspace_diagnostics_once(_id u64) chan TaskResult[bool] {
	project.calls << 'pull-workspace'
	return ready(project.workspace_success)
}
fn (mut project MockProject) warn(message &string) { project.warnings << message.clone() }

fn test_title_uses_markdown_inline_code_and_empty_or_bad_input_falls_back() {
	tool := new(ProjectHandle{ id: 7 })
	assert tool.initial_title(DiagnosticsToolInput{ path: 'root/a.v' }) == 'Check diagnostics for `root/a.v`'
	assert tool.initial_title(DiagnosticsToolInput{ path: '`file`' }) == 'Check diagnostics for `` `file` ``'
	assert tool.initial_title(DiagnosticsToolInput{ path: '' }) == 'Check project diagnostics'
	assert tool.initial_title(none) == 'Check project diagnostics'
	assert kind() == .read && name == 'diagnostics'
}

fn test_file_output_uses_primary_entries_one_based_lines_and_filters_severity() {
	tool := new(ProjectHandle{ id: 7 })
	stream := new_event_stream()
	mut project := MockProject{ groups: [
		DiagnosticGroup{ entries: [Diagnostic{ severity: .hint, message: 'secondary' }, Diagnostic{ severity: .error, start_row: 2, message: 'bad call' }], primary_index: 1 },
		DiagnosticGroup{ entries: [Diagnostic{ severity: .warning, start_row: 0, message: 'unused name' }] },
		DiagnosticGroup{ entries: [Diagnostic{ severity: .information, message: 'ignored' }] },
	] }
	output := tool.run(DiagnosticsToolInput{ path: 'root/main.v' }, &stream, mut project)!
	assert output == 'Diagnostics successfully refreshed.\n\nerror at line 3: bad call\nwarning at line 1: unused name\n'
	assert project.calls == ['open:root/main.v', 'pull-file', 'open:root/main.v']
	assert project.warnings.len == 0
}

fn test_pull_failure_returns_cached_diagnostics_without_retrying() {
	tool := new(ProjectHandle{})
	stream := new_event_stream()
	mut project := MockProject{ pull_error: 'unsupported pull' }
	output := tool.run(DiagnosticsToolInput{ path: 'root/main.v' }, &stream, mut project)!
	assert output == 'Failed to refresh diagnostics. Diagnostics may be stale.\n\nFile doesn\'t have errors or warnings!'
	assert project.calls.len == 3
	assert project.warnings == ['Failed to pull diagnostics, using cached: unsupported pull']
	// A native pull failure with cancellation-like text remains a pull failure.
	mut named_error := MockProject{ pull_error: 'Diagnostics cancelled by user' }
	assert !pull_diagnostics(0, 'root/main.v', &stream, mut named_error)!
}

fn test_project_summary_skips_empty_and_missing_worktrees() {
	tool := new(ProjectHandle{})
	stream := new_event_stream()
	mut project := MockProject{ workspace_success: false, summaries: [
		DiagnosticSummary{ absolute_path: '/project/main.v', error_count: 2, warning_count: 1 },
		DiagnosticSummary{ absolute_path: '/project/empty.v' },
		DiagnosticSummary{ absolute_path: '/missing/file.v', error_count: 9, worktree_found: false },
	] }
	output := tool.run(DiagnosticsToolInput{}, &stream, mut project)!
	assert output == 'Failed to refresh diagnostics. Diagnostics may be stale.\n\n/project/main.v: 2 error(s), 1 warning(s)\n'
	assert project.calls == ['pull-workspace']
	assert project.warnings == ['Failed to pull workspace diagnostics, using cached']
	mut empty := MockProject{}
	assert tool.run(DiagnosticsToolInput{ path: '' }, &stream, mut empty)! == 'Diagnostics successfully refreshed.\n\nNo errors or warnings found in the project.'
}

fn test_cancellation_interrupts_pending_future_and_errors_preserve_context() {
	stream := new_event_stream()
	stream.cancel()
	pending := chan TaskResult[int]{}
	mut canceled := false
	with_cancellation(pending, &stream) or { canceled = true; assert err.msg() == 'Diagnostics cancelled by user'; return }
	assert canceled
}

fn test_path_open_and_tool_input_failures_propagate() {
	tool := new(ProjectHandle{})
	stream := new_event_stream()
	mut missing := MockProject{ path_found: false }
	mut rejected := false
	tool.run(DiagnosticsToolInput{ path: 'missing/a.v' }, &stream, mut missing) or { rejected = true; assert err.msg() == 'Could not find path missing/a.v in project' }
	assert rejected && missing.calls.len == 0
	mut unopened := MockProject{ open_error: 'permission denied' }
	mut failed_open := false
	tool.run(DiagnosticsToolInput{ path: 'root/a.v' }, &stream, mut unopened) or { failed_open = true; assert err.msg() == 'permission denied' }
	assert failed_open && unopened.calls.len == 1
	mut untouched := MockProject{}
	mut failed_input := false
	tool.run_from_input(failed[DiagnosticsToolInput]('invalid JSON'), &stream, mut untouched) or { failed_input = true; assert err.msg() == 'invalid JSON' }
	assert failed_input && untouched.calls.len == 0
}
