// vtest vflags: -ownership
module createdirectorytool

import sync.arc

#include "@VMODROOT/modules/agent/createdirectorytool/test_native.h"

fn C.createdir_reset()
fn C.createdir_release(u64)
fn C.createdir_release_count(int) int

fn release(id u64) { C.createdir_release(id) }

struct MockRuntime {
mut:
	log              []string
	outside          bool
	global           bool
	lose_project     bool
	lookups          int
	decision         DecisionKind
	sensitive        ?SensitiveKind
	global_sensitive ?SensitiveKind
	escape           ?string
	reject           bool
	cancelled        bool
	operation_error  string
	sandbox          bool    = true
	base             ?string = '/base'
	prepare_error    string
	finalize_error   string
	canonical        string = '/canonical/new'
	raw              string = '/resolved/new'
	reason           string
}

fn (mut r MockRuntime) filesystem(p &Project) FileSystem {
	r.log << 'fs'
	assert p.id() == 1
	return FileSystem{1}
}

fn (mut r MockRuntime) global_skill_files(_ &Project) GlobalSkillFiles {
	r.log << 'skills'
	return GlobalSkillFiles{1}
}

fn (mut r MockRuntime) resolve_creatable(_ &GlobalSkillFiles, p &string) ResolvedPath {
	r.log << 'resolve_global'
	return ResolvedPath{r.global, p.clone()}
}

fn (mut r MockRuntime) find_project_path(_ &Project, p &string) ?ProjectPath {
	r.log << 'find'
	r.lookups++
	if r.outside || (r.lose_project && r.lookups > 1) { return none }
	return ProjectPath{1, p.clone()}
}

fn (mut r MockRuntime) decide_permission_for_path(n &string, _ &string) PermissionDecision {
	assert *n == name
	r.log << 'decide'
	return PermissionDecision{r.decision, 'denied by rule'}
}

fn (mut r MockRuntime) canonicalize_worktree_roots(_ &Project, _ &FileSystem) []string {
	r.log << 'roots'
	return ['/base']
}

fn (mut r MockRuntime) detect_symlink_escape(_ &Project, _ &string, _ &[]string) ?string {
	r.log << 'escape'
	return r.escape
}

fn (mut r MockRuntime) sensitive_settings_kind(_ &string, _ &[]string, _ &FileSystem) ?SensitiveKind {
	r.log << 'sensitive'
	return r.sensitive
}

fn (mut r MockRuntime) global_skill_settings_kind(_ &ResolvedPath) ?SensitiveKind {
	r.log << 'global_sensitive'
	return r.global_sensitive
}

fn (mut r MockRuntime) authorize_symlink_access(n &string, _ &string, target &string, e &EventStream) ! {
	assert *n == name && *target == '/target' && e.id() == 2
	r.log << 'authorize_symlink'
	if r.reject { return error('refused') }
}

fn (mut r MockRuntime) authorize_with_sensitive_settings(kind ?SensitiveKind, c &PermissionContext, title &string, _ &EventStream) ! {
	assert c.tool_name == name && c.paths.len == 1 && title.starts_with('Create directory ')
	if r.sensitive != none {
		assert kind == r.sensitive
	}
	r.log << 'authorize_normal'
	if r.reject { return error('refused') }
}

fn (mut r MockRuntime) apply_global_race(_ &GlobalSkillFiles, op CreateDirectoryOperation, _ &EventStream) OperationRace {
	assert op.path.len > 0
	r.log << 'global_create'
	return OperationRace{r.cancelled, r.operation_error.clone()}
}

fn (mut r MockRuntime) create_entry_race(_ &Project, path ProjectPath, directory bool, _ &EventStream) OperationRace {
	assert directory && path.worktree_id == 1
	r.log << 'project_create'
	return OperationRace{r.cancelled, r.operation_error.clone()}
}

fn (mut r MockRuntime) sandboxing_enabled_for_project(_ &Project) bool {
	r.log << 'sandbox_enabled'
	return r.sandbox
}

fn (mut r MockRuntime) first_worktree_root(_ &Project) ?string {
	r.log << 'first_root'
	return r.base
}

fn (mut r MockRuntime) prepare_directory(absolute &string) !PreparedDirectory {
	r.log << 'prepare:${*absolute}'
	if r.prepare_error.len > 0 { return error(r.prepare_error.clone()) }
	return prepared_directory(4, r.raw.clone(), r.canonical.clone(), release)
}

fn (mut r MockRuntime) authorize_sandbox(request &SandboxRequest, reason &string, events &EventStream) ! {
	assert request.write_paths.len == 1 && request.write_paths[0].canonical == r.canonical && request.write_paths[0].raw == r.raw && events.id() == 2
	r.reason = reason.clone()
	r.log << 'sandbox_approve'
	if r.reject { return error('declined') }
}

fn (mut r MockRuntime) finalize_directory(p &PreparedDirectory) ! {
	assert p.id() == 4
	r.log << 'finalize'
	if r.finalize_error.len > 0 { return error(r.finalize_error.clone()) }
}

fn (mut r MockRuntime) discard_directory(p &PreparedDirectory) {
	assert p.id() == 4
	r.log << 'discard'
}

struct TrackedInput implements Drop {
mut:
	values []CreateDirectoryToolInput
	fail   bool
}

fn (mut input TrackedInput) recv() !CreateDirectoryToolInput {
	if input.fail { return error('input failed') }
	return input.values.pop()
}

fn (mut input TrackedInput) drop() {
	C.createdir_release(3)
	unsafe { input.values.free() }
}

fn make_task(path string, reason ?string) RunTask {
	tool := arc.new(new(project(1, release)))
	return run(tool, TrackedInput{ values: [CreateDirectoryToolInput{path, reason}] }, event_stream(2, release))
}

fn assert_released() {
	assert C.createdir_release_count(1) == 1 && C.createdir_release_count(2) == 1 && C.createdir_release_count(3) == 1
}

fn test_project_creation_and_permission_order() {
	C.createdir_reset()
	mut r := MockRuntime{}
	assert execute(make_task('root/new', none), mut r) or { panic(err) } == 'Created directory root/new'
	assert r.log == ['fs', 'skills', 'resolve_global', 'find', 'decide', 'roots', 'escape', 'sensitive',
		'global_sensitive', 'find', 'project_create']
	assert_released()
}

fn test_sensitive_and_symlink_authorization_precedence() {
	C.createdir_reset()
	mut r := MockRuntime{ sensitive: .settings, global_sensitive: .global_skill, escape: '/target' }
	assert execute(make_task('root/new', none), mut r) or { panic(err) } == 'Created directory root/new'
	assert 'authorize_symlink' in r.log && 'authorize_normal' !in r.log && 'global_sensitive' in r.log
	assert_released()
	C.createdir_reset()
	mut normal := MockRuntime{ sensitive: .settings, global_sensitive: .global_skill }
	execute(make_task('root/new', none), mut normal) or { panic(err) }
	assert 'authorize_normal' in normal.log && 'authorize_symlink' !in normal.log
	assert_released()
}

fn test_denial_and_authorization_error_stop_creation() {
	C.createdir_reset()
	mut r := MockRuntime{ decision: .deny, escape: '/target' }
	if _ := execute(make_task('root/new', none), mut r) {
		assert false
	} else {
		assert err.msg() == 'denied by rule'
	}
	assert r.log == ['fs', 'skills', 'resolve_global', 'find', 'decide']
	assert_released()
	C.createdir_reset()
	mut confirmation := MockRuntime{ decision: .confirm, reject: true }
	if _ := execute(make_task('root/new', none), mut confirmation) {
		assert false
	} else {
		assert err.msg() == 'refused'
	}
	assert 'project_create' !in confirmation.log
	assert_released()
}

fn test_global_skill_and_project_cancellation_and_operation_errors() {
	for global in [false, true] {
		C.createdir_reset()
		mut r := MockRuntime{ global: global, outside: global, cancelled: true }
		if _ := execute(make_task('root/new', none), mut r) {
			assert false
		} else {
			assert err.msg() == 'Create directory cancelled by user'
		}
		assert ('global_create' in r.log) == global
		assert_released()
		C.createdir_reset()
		mut failure := MockRuntime{ global: global, outside: global, operation_error: 'disk error' }
		if _ := execute(make_task('root/new', none), mut failure) {
			assert false
		} else {
			assert err.msg() == 'Creating directory root/new: disk error'
		}
		assert_released()
	}
	C.createdir_reset()
	mut global := MockRuntime{ global: true, outside: true }
	assert execute(make_task('~/.agents/skills/new', none), mut global) or { panic(err) } == 'Created directory ~/.agents/skills/new'
	assert 'sandbox_enabled' !in global.log
	assert_released()
}

fn test_project_path_is_rechecked_after_authorization() {
	C.createdir_reset()
	mut r := MockRuntime{ lose_project: true, decision: .confirm }
	if _ := execute(make_task('root/new', none), mut r) {
		assert false
	} else {
		assert err.msg() == 'Path to create was outside the project'
	}
	assert 'authorize_normal' in r.log && 'project_create' !in r.log
	assert_released()
}

fn test_outside_grant_uses_canonical_target_and_bypasses_normal_prompt() {
	C.createdir_reset()
	mut r := MockRuntime{ outside: true, decision: .deny }
	assert execute(make_task('child/../new', ' \u00a0because needed\u2003 '), mut r) or { panic(err) } == 'Created directory /canonical/new'
	assert r.reason == 'because needed'
	assert r.log == ['fs', 'skills', 'resolve_global', 'find', 'sandbox_enabled', 'first_root',
		'prepare:/base/new', 'sandbox_approve', 'finalize']
	assert C.createdir_release_count(4) == 1
	assert_released()
}

fn test_outside_approval_denial_discards_and_finalize_error_releases() {
	C.createdir_reset()
	mut r := MockRuntime{ outside: true, reject: true }
	if _ := execute(make_task('/new', 'needed'), mut r) {
		assert false
	} else {
		assert err.msg() == 'Create directory cancelled: declined'
	}
	assert 'discard' in r.log && 'finalize' !in r.log
	assert C.createdir_release_count(4) == 1
	assert_released()
	C.createdir_reset()
	mut failed := MockRuntime{ outside: true, finalize_error: 'finalization failed' }
	if _ := execute(make_task('/new', 'needed'), mut failed) {
		assert false
	} else {
		assert err.msg() == 'Creating directory /canonical/new: finalization failed'
	}
	assert 'finalize' in failed.log && 'discard' !in failed.log
	assert C.createdir_release_count(4) == 1
	assert_released()
}

fn test_outside_invalid_requests_stop_before_preparation() {
	C.createdir_reset()
	mut disabled := MockRuntime{ outside: true, sandbox: false }
	if _ := execute(make_task('/new', 'needed'), mut disabled) {
		assert false
	} else {
		assert err.msg() == 'Path to create was outside the project'
	}
	assert disabled.log.last() == 'sandbox_enabled'
	assert_released()
	C.createdir_reset()
	mut missing_reason := MockRuntime{ outside: true }
	if _ := execute(make_task('/new', ' \u00a0\u2003'), mut missing_reason) {
		assert false
	} else {
		assert err.msg().contains('a `reason` is required')
	}
	assert 'sandbox_approve' !in missing_reason.log && C.createdir_release_count(4) == 0
	assert_released()
	C.createdir_reset()
	mut no_root := MockRuntime{ outside: true, base: none }
	if _ := execute(make_task('new', 'needed'), mut no_root) {
		assert false
	} else {
		assert err.msg() == "Couldn't resolve `new` to an absolute path."
	}
	assert no_root.log.last() == 'first_root' && C.createdir_release_count(4) == 0
	assert_released()
	C.createdir_reset()
	mut failure := MockRuntime{ outside: true, prepare_error: 'permission denied' }
	if _ := execute(make_task('/new', 'needed'), mut failure) {
		assert false
	} else {
		assert err.msg() == 'Creating directory /new: permission denied'
	}
	assert 'sandbox_approve' !in failure.log && C.createdir_release_count(4) == 0
	assert_released()
}

fn test_absolute_resolution_rejects_escape_and_uses_first_root() {
	mut p := project(1, release)
	mut r := MockRuntime{}
	absolute_path := '/a/./b/../c'
	relative_path := '../new'
	above_base := '../../new'
	above_root := '/../new'
	empty_path := ''
	assert resolve_absolute_path(&p, &absolute_path, mut r) or { panic('path') } == '/a/c'
	assert r.log.len == 0
	assert resolve_absolute_path(&p, &relative_path, mut r) or { panic('path') } == '/new'
	assert resolve_absolute_path(&p, &above_base, mut r) == none
	assert resolve_absolute_path(&p, &above_root, mut r) == none
	assert resolve_absolute_path(&p, &empty_path, mut r) or { panic('path') } == '/base'
	p.drop()
}

fn test_abandoned_and_failed_input_tasks_release_owned_captures() {
	C.createdir_reset()
	drop_owned(make_task('root/new', none))
	assert_released()
	C.createdir_reset()
	mut r := MockRuntime{}
	tool := arc.new(new(project(1, release)))
	work := run(tool, TrackedInput{ fail: true }, event_stream(2, release))
	if _ := execute(work, mut r) {
		assert false
	} else {
		assert err.msg() == 'input failed'
	}
	assert r.log.len == 0
	assert_released()
}

fn test_kind_title_and_ready_input() {
	mut tool := new(project(1, release))
	assert kind() == .edit
	assert tool.initial_title(none) == 'Create directory'
	assert tool.initial_title(CreateDirectoryToolInput{ path: 'a`b' }) == 'Create directory ``a`b``'
	mut input := ready_input(CreateDirectoryToolInput{ path: 'new', reason: 'why' })
	value := input.recv() or { panic(err) }
	assert value.path == 'new' && value.reason == ?string('why')
	if _ := input.recv() {
		assert false
	} else {
		assert err.msg() == 'input channel is closed'
	}
	mut failed := failed_input('closed')
	if _ := failed.recv() {
		assert false
	} else {
		assert err.msg() == 'closed'
	}
	tool.drop()
}
