// vtest vflags: -ownership
module movepathtool

import sync.arc

struct TestRuntime {
	decision               DecisionKind
	escapes                bool
	deny_authorization     bool
	missing_source         bool
	outside_destination    bool
	unresolved_source      bool
	unresolved_destination bool
	cancelled              bool
	operation_error        string
mut:
	trace                 []string
	operation_source      string
	operation_destination string
	permission_paths      []string
}

fn (mut runtime TestRuntime) decide_permission_for_paths(tool &string, paths &[]string) PermissionDecision {
	runtime.trace << 'decision'
	runtime.permission_paths = paths.clone()
	return PermissionDecision{runtime.decision, 'denied by policy'}
}

fn (mut runtime TestRuntime) filesystem(project &Project) FileSystem {
	runtime.trace << 'fs'
	return FileSystem{project.id}
}

fn (mut runtime TestRuntime) canonicalize_worktree_roots(project &Project, fs &FileSystem) []string {
	runtime.trace << 'roots'
	return ['/project'.to_owned()]
}

fn (mut runtime TestRuntime) global_skill_files(project &Project) GlobalSkillFiles {
	runtime.trace << 'skills'
	return GlobalSkillFiles{project.id}
}

fn (mut runtime TestRuntime) is_skills_dir(skills &GlobalSkillFiles, path &string) bool {
	runtime.trace << 'is_skills_dir'
	return *path == '~/.agents/skills'
}

fn (mut runtime TestRuntime) resolve_descendant(skills &GlobalSkillFiles, path &string) ResolvedPath {
	runtime.trace << 'global_source'
	return ResolvedPath{path.starts_with('~/.agents/skills/'), '/canonical/source'.to_owned()}
}

fn (mut runtime TestRuntime) resolve_creatable_descendant(skills &GlobalSkillFiles, path &string) ResolvedPath {
	runtime.trace << 'global_destination'
	return ResolvedPath{path.starts_with('~/.agents/skills/'), '/canonical/destination'.to_owned()}
}

fn (mut runtime TestRuntime) collect_symlink_escapes(project &Project, source &string, destination &string, roots &[]string) []SymlinkEscape {
	runtime.trace << 'escapes'
	return if runtime.escapes {
		[SymlinkEscape{source.clone(), '/outside'.to_owned()}]
	} else {
		[]SymlinkEscape{}
	}
}

fn (mut runtime TestRuntime) sensitive_settings_kind(path &string, roots &[]string, fs &FileSystem) ?SensitiveKind {
	runtime.trace << 'sensitive'
	return if path.contains('settings') { ?SensitiveKind(.settings) } else { none }
}

fn (mut runtime TestRuntime) global_skill_settings_kind(path &ResolvedPath) ?SensitiveKind {
	runtime.trace << 'global_kind'
	return if path.found { ?SensitiveKind(.global_skill) } else { none }
}

fn (mut runtime TestRuntime) authorize_symlink_escapes(tool &string, escapes &[]SymlinkEscape, events &EventStream) ! {
	runtime.trace << 'authorize_symlink'
	if runtime.deny_authorization { return error('authorization rejected') }
}

fn (mut runtime TestRuntime) authorize_with_sensitive_settings(kind ?SensitiveKind, context &PermissionContext, title &string, events &EventStream) ! {
	runtime.trace << 'authorize_sensitive'
	assert context.paths == runtime.permission_paths
	if runtime.deny_authorization { return error('authorization rejected') }
}

fn (mut runtime TestRuntime) find_project_path(project &Project, path &string) ?ProjectPath {
	runtime.trace << 'find:${*path}'
	if runtime.missing_source && *path == 'src' { return none }
	if runtime.outside_destination && *path == 'dest' { return none }
	return ProjectPath{project.id, path.clone()}
}

fn (mut runtime TestRuntime) entry_for_path(project &Project, path &ProjectPath) ?Entry {
	runtime.trace << 'entry'
	if runtime.missing_source { return none }
	return Entry{7}
}

fn (mut runtime TestRuntime) absolute_path(project &Project, path &ProjectPath) ?string {
	runtime.trace << 'absolute:${path.path}'
	if runtime.unresolved_source && path.path == 'src' { return none }
	if runtime.unresolved_destination && path.path == 'dest' { return none }
	return '/project/${path.path}'
}

fn (mut runtime TestRuntime) apply_global_race(skills &GlobalSkillFiles, operation FileOperation, events &EventStream) OperationRace {
	runtime.trace << 'global_operation'
	runtime.operation_source = operation.source.clone()
	runtime.operation_destination = operation.destination.clone()
	return OperationRace{runtime.cancelled, runtime.operation_error.clone()}
}

fn (mut runtime TestRuntime) rename_entry_race(project &Project, entry_id u64, destination ProjectPath, events &EventStream) OperationRace {
	runtime.trace << 'project_operation'
	assert entry_id == 7
	runtime.operation_destination = destination.path.clone()
	return OperationRace{runtime.cancelled, runtime.operation_error.clone()}
}

fn request(source string, destination string, mut runtime TestRuntime) !string {
	tool := arc.new(new(arc.new(Project{ id: 1 })))
	work := run(tool, ready_input(MovePathToolInput{source, destination}), EventStream{ id: 2 })
	return execute(work, mut runtime)
}

fn test_title_and_kind() {
	tool := new(arc.new(Project{ id: 1 }))
	assert kind() == .move
	assert tool.initial_title(MovePathToolInput{'a/file', 'b/file'}) == 'Move `a/file` to `b/file`'
	assert tool.initial_title(none) == 'Move path'
	assert tool.initial_title(MovePathToolInput{'a`x', 'dest'}) == 'Rename ``a`x`` to `dest`'
}

fn test_normal_project_copy_and_permission_order() {
	mut runtime := TestRuntime{}
	assert request('src'.to_owned(), 'dest'.to_owned(), mut runtime) or { panic(err) } == 'Moved src to dest'
	assert runtime.permission_paths == ['src', 'dest']
	assert runtime.trace[0..3] == ['decision', 'fs', 'roots']
	assert runtime.trace.filter(it == 'sensitive').len == 2
	assert runtime.trace.last() == 'project_operation'
	assert runtime.operation_destination == 'dest'
}

fn test_denial_precedes_filesystem_access() {
	mut runtime := TestRuntime{ decision: .deny }
	request('src'.to_owned(), 'dest'.to_owned(), mut runtime) or {
		assert err.msg() == 'denied by policy'
		assert runtime.trace == ['decision']
		return
	}
	assert false
}

fn test_symlink_authorization_replaces_normal_and_sensitive_prompt() {
	mut runtime := TestRuntime{ decision: .confirm, escapes: true }
	request('settings'.to_owned(), 'dest'.to_owned(), mut runtime) or { panic(err) }
	assert 'authorize_symlink' in runtime.trace
	assert 'authorize_sensitive' !in runtime.trace
}

fn test_sensitive_allow_prompts_and_rejection_stops_operation() {
	mut runtime := TestRuntime{ deny_authorization: true }
	request('settings'.to_owned(), 'dest'.to_owned(), mut runtime) or {
		assert err.msg() == 'authorization rejected'
		assert runtime.trace.last() == 'authorize_sensitive'
		return
	}
	assert false
}

fn test_global_destination_preserves_original_and_resolves_project_source() {
	mut runtime := TestRuntime{}
	request('src'.to_owned(), '~/.agents/skills/s/file'.to_owned(), mut runtime) or { panic(err) }
	assert runtime.operation_source == '/project/src'
	assert runtime.operation_destination == '~/.agents/skills/s/file'
	assert 'authorize_sensitive' in runtime.trace
	assert runtime.trace.last() == 'global_operation'
}

fn test_global_source_preserves_original_and_resolves_project_destination() {
	mut runtime := TestRuntime{}
	request('~/.agents/skills/s/file'.to_owned(), 'dest'.to_owned(), mut runtime) or { panic(err) }
	assert runtime.operation_source == '~/.agents/skills/s/file'
	assert runtime.operation_destination == '/project/dest'
}

fn test_missing_and_outside_paths_report_source_specific_errors() {
	mut missing := TestRuntime{ missing_source: true }
	request('src'.to_owned(), 'dest'.to_owned(), mut missing) or {
		assert err.msg() == 'Source path src was not found in the project.'
	}
	mut outside := TestRuntime{ outside_destination: true }
	request('src'.to_owned(), 'dest'.to_owned(), mut outside) or {
		assert err.msg() == 'Destination path dest was outside the project.'
		return
	}
	assert false
}

fn test_cancel_and_operation_failure_keep_context() {
	mut cancelled := TestRuntime{ cancelled: true }
	request('src'.to_owned(), 'dest'.to_owned(), mut cancelled) or { assert err.msg() == 'Move cancelled by user' }
	mut failed := TestRuntime{ operation_error: 'disk error'.to_owned() }
	request('src'.to_owned(), 'dest'.to_owned(), mut failed) or {
		assert err.msg() == 'Moving src to dest: disk error'
		return
	}
	assert false
}

fn test_deferred_capture_retains_project_and_releases_on_input_error() {
	project := arc.new(Project{ id: 9 })
	weak := project.downgrade()
	tool := arc.new(new(project))
	work := run(tool, failed_input('bad input'.to_owned()), EventStream{})
	if mut alive := weak.upgrade() {
		alive.drop()
	} else {
		assert false
	}
	mut runtime := TestRuntime{}
	execute(work, mut runtime) or {
		assert err.msg() == 'bad input'
		assert weak.upgrade() == none
		assert runtime.trace.len == 0
		return
	}
	assert false
}

fn test_move_rejects_global_skills_root_before_resolving_paths() {
	mut runtime := TestRuntime{}
	request('~/.agents/skills'.to_owned(), 'dest'.to_owned(), mut runtime) or {
		assert err.msg().starts_with('Cannot move the global agent skills directory itself.')
		assert 'global_source' !in runtime.trace
		return
	}
	assert false
}

fn test_same_parent_title_uses_only_destination_filename() {
	tool := new(arc.new(Project{}))
	assert tool.initial_title(MovePathToolInput{'a/old', 'a/new'}) == 'Rename `a/old` to `new`'
	assert tool.initial_title(MovePathToolInput{'a/old', 'b/new'}) == 'Move `a/old` to `b/new`'
	assert tool.initial_title(MovePathToolInput{'./a', 'b'}) == 'Move `./a` to `b`'
	assert tool.initial_title(MovePathToolInput{'./a', './b'}) == 'Rename `./a` to `b`'
}

fn captured_request() (RunTask, arc.Weak[Project]) {
	project := arc.new(Project{ id: 3 })
	weak := project.downgrade()
	work := run(arc.new(new(project)), ready_input(MovePathToolInput{'src'.to_owned(), 'dest'.to_owned()}), EventStream{})
	return work, weak
}

fn test_project_owner_expires_on_success_error_and_cancellation() {
	for scenario in 0 .. 3 {
		work, weak := captured_request()
		mut runtime := TestRuntime{
			cancelled:       scenario == 1
			operation_error: if scenario == 2 {
				'failed'.to_owned()
			} else {
				''.to_owned()
			}
		}
		result := execute(work, mut runtime) or { err.msg() }
		assert result.len > 0
		assert weak.upgrade() == none
	}
}

fn abandoned_work() arc.Weak[Project] {
	work, weak := captured_request()
	assert work.inputs.len == 1
	return weak
}

fn test_abandoning_deferred_work_releases_project() {
	weak := abandoned_work()
	assert weak.upgrade() == none
}
