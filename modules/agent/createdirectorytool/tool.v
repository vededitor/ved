// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/agent/src/tools/create_directory_tool.rs.
module createdirectorytool

import sync.arc
import encoding.utf8
import modules.foundation.pathcore
import modules.foundation.utilmarkdown

pub const name = 'create_directory'

pub enum ToolKind {
	edit
}

pub enum DecisionKind {
	allow
	confirm
	deny
}

pub enum SensitiveKind {
	settings
	global_skill
}

pub struct PermissionDecision {
pub:
	kind   DecisionKind
	reason string
}

pub struct CreateDirectoryToolInput implements IClone {
pub:
	path   string
	reason ?string
}

pub struct NativeLease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct Project implements Drop {
	lease arc.Arc[NativeLease]
}

pub fn project(id u64, release fn (u64)) Project {
	return Project{arc.new(NativeLease{id, release})}
}

pub fn (project &Project) id() u64 { return project.lease.get().id }

pub fn (project &Project) clone() Project { return Project{project.lease.clone()} }

pub fn (mut project Project) drop() { project.lease.drop() }

pub struct EventStream implements Drop {
	lease arc.Arc[NativeLease]
}

pub fn event_stream(id u64, release fn (u64)) EventStream {
	return EventStream{arc.new(NativeLease{id, release})}
}

pub fn (events &EventStream) id() u64 { return events.lease.get().id }

pub fn (mut events EventStream) drop() { events.lease.drop() }

pub struct FileSystem {
pub:
	id u64
}

pub struct GlobalSkillFiles {
pub:
	id u64
}

pub struct ResolvedPath {
pub:
	found bool
	path  string
}

pub struct ProjectPath {
pub:
	worktree_id u64
	path        string
}

pub struct PermissionContext {
pub:
	tool_name string
	paths     []string
}

pub struct CreateDirectoryOperation {
pub:
	path string
}

pub struct OperationRace {
pub:
	cancelled     bool
	error_message string
}

pub struct GrantedWritePath {
pub:
	raw       string
	canonical string
}

pub struct SandboxRequest {
pub:
	write_paths []GrantedWritePath
}

// This unique preparation owns the pinned identity and native preparation state.
// Release must preserve a directory whose finalize already committed it.
pub struct PreparedDirectory implements Drop {
	id_value  u64
	raw       string
	canonical string
	release   fn (u64) @[required]
mut:
	active bool = true
}

pub fn prepared_directory(id u64, raw string, canonical string, release fn (u64)) PreparedDirectory {
	return PreparedDirectory{ id_value: id, raw: raw, canonical: canonical, release: release }
}

pub fn (prepared &PreparedDirectory) id() u64 { return prepared.id_value }

pub fn (prepared &PreparedDirectory) canonical_path() string { return prepared.canonical.clone() }

pub fn (prepared &PreparedDirectory) untrusted_raw_path() string { return prepared.raw.clone() }

pub fn (mut prepared PreparedDirectory) drop() {
	if prepared.active {
		prepared.active = false
		prepared.release(prepared.id_value)
	}
	unsafe {
		prepared.raw.free()
		prepared.canonical.free()
	}
}

pub interface InputSource {
mut:
	recv() !CreateDirectoryToolInput
}

pub struct ReadyInput implements Drop {
mut:
	values  []CreateDirectoryToolInput
	failure string
}

pub fn ready_input(input CreateDirectoryToolInput) ReadyInput {
	return ReadyInput{ values: [input] }
}

pub fn failed_input(message string) ReadyInput { return ReadyInput{ failure: message } }

pub fn (mut input ReadyInput) recv() !CreateDirectoryToolInput {
	if input.failure.len > 0 { return error(input.failure.clone()) }
	if input.values.len == 0 { return error('input channel is closed') }
	return input.values.pop()
}

pub fn (mut input ReadyInput) drop() {
	unsafe {
		input.values.free()
		input.failure.free()
	}
}

// Async service boundaries complete the requested await. Race methods cancel
// and release the losing future before returning the selected outcome.
pub interface Runtime {
mut:
	filesystem(project &Project) FileSystem
	global_skill_files(project &Project) GlobalSkillFiles
	resolve_creatable(skills &GlobalSkillFiles, path &string) ResolvedPath
	find_project_path(project &Project, path &string) ?ProjectPath
	decide_permission_for_path(tool &string, path &string) PermissionDecision
	canonicalize_worktree_roots(project &Project, fs &FileSystem) []string
	detect_symlink_escape(project &Project, path &string, roots &[]string) ?string
	sensitive_settings_kind(path &string, roots &[]string, fs &FileSystem) ?SensitiveKind
	global_skill_settings_kind(directory &ResolvedPath) ?SensitiveKind
	authorize_symlink_access(tool &string, path &string, target &string, events &EventStream) !
	authorize_with_sensitive_settings(kind ?SensitiveKind, context &PermissionContext, title &string, events &EventStream) !
	apply_global_race(skills &GlobalSkillFiles, operation CreateDirectoryOperation, events &EventStream) OperationRace
	create_entry_race(project &Project, path ProjectPath, directory bool, events &EventStream) OperationRace
	sandboxing_enabled_for_project(project &Project) bool
	first_worktree_root(project &Project) ?string
	prepare_directory(absolute &string) !PreparedDirectory
	authorize_sandbox(request &SandboxRequest, reason &string, events &EventStream) !
	finalize_directory(prepared &PreparedDirectory) !
	discard_directory(prepared &PreparedDirectory)
}

pub struct CreateDirectoryTool implements Drop {
	project Project
}

pub fn new(project Project) CreateDirectoryTool { return CreateDirectoryTool{project} }

pub fn (mut tool CreateDirectoryTool) drop() { tool.project.drop() }

pub fn kind() ToolKind { return .edit }

fn inline_code(text &string) string {
	code := utilmarkdown.new_inline_code(text)
	return code.str()
}

pub fn (tool &CreateDirectoryTool) initial_title(input ?CreateDirectoryToolInput) string {
	if value := input { return 'Create directory ${inline_code(&value.path)}' }
	return 'Create directory'.to_owned()
}

pub struct RunTask implements Owned, Drop {
mut:
	project Project
	inputs  []InputSource
	events  EventStream
}

pub fn (mut task RunTask) drop() {
	task.project.drop()
	task.events.drop()
	unsafe { task.inputs.free() }
}

pub fn run(tool arc.Arc[CreateDirectoryTool], input InputSource, events EventStream) RunTask {
	mut retained := tool
	captured_project := retained.get().project.clone()
	retained.drop()
	return RunTask{ project: captured_project, inputs: [input], events: events }
}

pub fn execute(work RunTask, mut runtime Runtime) !string {
	mut task := work
	defer { task.drop() }
	mut channel := task.inputs.pop()
	input := channel.recv() or {
		drop_owned(channel)
		return error(err.msg())
	}
	drop_owned(channel)
	fs := runtime.filesystem(&task.project)
	skills := runtime.global_skill_files(&task.project)
	global_directory := runtime.resolve_creatable(&skills, &input.path)
	in_project := runtime.find_project_path(&task.project, &input.path) != none
	if !global_directory.found && !in_project {
		return create_out_of_project_directory(&task.project, &input, &task.events, mut runtime)
	}
	decision := runtime.decide_permission_for_path(&name, &input.path)
	if decision.kind == .deny { return error(decision.reason.clone()) }
	destination := input.path.clone()
	roots := runtime.canonicalize_worktree_roots(&task.project, &fs)
	escape := runtime.detect_symlink_escape(&task.project, &input.path, &roots)
	local_sensitive := runtime.sensitive_settings_kind(&input.path, &roots, &fs)
	// Rust Option::or eagerly evaluates the global-skill classification too.
	global_sensitive := runtime.global_skill_settings_kind(&global_directory)
	mut sensitive := global_sensitive
	if value := local_sensitive { sensitive = value }
	confirm := decision.kind == .confirm || (decision.kind == .allow && sensitive != none)
	if canonical_target := escape {
		runtime.authorize_symlink_access(&name, &input.path, &canonical_target, &task.events)!
	} else if confirm {
		title := 'Create directory ${inline_code(&input.path)}'
		context := PermissionContext{name.clone(), [input.path.clone()]}
		runtime.authorize_with_sensitive_settings(sensitive, &context, &title, &task.events)!
	}
	if global_directory.found {
		race := runtime.apply_global_race(&skills, CreateDirectoryOperation{input.path.clone()}, &task.events)
		if race.cancelled { return error('Create directory cancelled by user') }
		if race.error_message.len > 0 {
			return error('Creating directory ${destination}: ${race.error_message}')
		}
		return 'Created directory ${destination}'
	}
	path := runtime.find_project_path(&task.project, &input.path) or { return error('Path to create was outside the project') }
	race := runtime.create_entry_race(&task.project, path, true, &task.events)
	if race.cancelled { return error('Create directory cancelled by user') }
	if race.error_message.len > 0 {
		return error('Creating directory ${destination}: ${race.error_message}')
	}
	return 'Created directory ${destination}'
}

fn trim_reason(text &string) string {
	chars := text.runes()
	mut first := 0
	mut last := chars.len
	for first < last && utf8.is_space(chars[first]) { first++ }
	for last > first && utf8.is_space(chars[last - 1]) { last-- }
	return chars[first..last].string()
}

pub fn platform_supported() bool {
	$if linux || macos || windows {
		return true
	} $else {
		return false
	}
}

pub fn create_out_of_project_directory(project &Project, input &CreateDirectoryToolInput, events &EventStream, mut runtime Runtime) !string {
	if !runtime.sandboxing_enabled_for_project(project) || !platform_supported() {
		return error('Path to create was outside the project')
	}
	reason_value := input.reason or { '' }
	reason := trim_reason(&reason_value)
	if reason.len == 0 {
		return error('Creating a directory outside the project grants sandboxed terminal commands write access to it, so a `reason` is required: briefly justify why the directory is needed, then try again.')
	}
	absolute := resolve_absolute_path(project, &input.path, mut runtime) or { return error("Couldn't resolve `${input.path}` to an absolute path.") }
	mut prepared := runtime.prepare_directory(&absolute) or { return error('Creating directory ${input.path}: ${err.msg()}') }
	defer { prepared.drop() }
	canonical := prepared.canonical_path()
	request := SandboxRequest{ write_paths: [GrantedWritePath{prepared.untrusted_raw_path(), canonical.clone()}] }
	runtime.authorize_sandbox(&request, &reason, events) or {
		runtime.discard_directory(&prepared)
		return error('Create directory cancelled: ${err.msg()}')
	}
	runtime.finalize_directory(&prepared) or { return error('Creating directory ${canonical}: ${err.msg()}') }
	return 'Created directory ${canonical}'
}

// Unlike display normalization, this rejects parents above the lexical root.
fn normalized_path(path &string) ?string {
	style := pathcore.local()
	mut iter := style.components(path)
	mut depth := 0
	mut first := true
	for {
		component := iter.next() or { break }
		match component.kind {
			.normal { depth++ }
			.parent_dir {
				if depth == 0 { return none }
				depth--
			}
			.prefix {
				if !first { return none }
			}
			else {}
		}
		first = false
	}
	return style.normalize_lexically(path)
}

pub fn resolve_absolute_path(project &Project, raw &string, mut runtime Runtime) ?string {
	style := pathcore.local()
	if style.is_absolute(raw) { return normalized_path(raw) }
	base := runtime.first_worktree_root(project)?
	absolute := style.join(&base, raw)
	return normalized_path(&absolute)
}
