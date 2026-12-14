// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed's crates/agent/src/tools/move_path_tool.rs.
module movepathtool

import sync.arc
import modules.foundation.utilmarkdown

pub const name = 'move_path'

pub enum ToolKind {
	move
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

pub struct MovePathToolInput implements IClone {
pub:
	source_path      string
	destination_path string
}

pub struct Project {
pub:
	id u64
}

pub struct FileSystem {
pub:
	id u64
}

pub struct GlobalSkillFiles {
pub:
	id u64
}

pub struct EventStream implements Owned {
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

pub struct Entry {
pub:
	id u64
}

pub struct SymlinkEscape {
pub:
	path             string
	canonical_target string
}

pub struct PermissionContext {
pub:
	tool_name string
	paths     []string
}

pub struct FileOperation {
pub:
	source      string
	destination string
}

pub struct OperationRace {
pub:
	cancelled     bool
	error_message string
}

// A deferred task owns its input channel and event-stream identity. Native
// implementations retain their own channel/cancellation resources in these values.
pub interface InputSource {
mut:
	recv() !MovePathToolInput
}

pub struct ReadyInput {
mut:
	values        []MovePathToolInput
	error_message string
}

pub fn ready_input(input MovePathToolInput) ReadyInput { return ReadyInput{ values: [input] } }

pub fn failed_input(message string) ReadyInput { return ReadyInput{ error_message: message } }

pub fn (mut input ReadyInput) recv() !MovePathToolInput {
	if input.error_message.len > 0 { return error(input.error_message.clone()) }
	if input.values.len == 0 { return error('input channel is closed') }
	return input.values.pop()
}

// All sibling operations are typed. Each *_race operation waits for completion
// or user cancellation and releases its losing future before returning.
pub interface Runtime {
mut:
	decide_permission_for_paths(tool &string, paths &[]string) PermissionDecision
	filesystem(project &Project) FileSystem
	canonicalize_worktree_roots(project &Project, fs &FileSystem) []string
	global_skill_files(project &Project) GlobalSkillFiles
	is_skills_dir(skills &GlobalSkillFiles, path &string) bool
	resolve_descendant(skills &GlobalSkillFiles, path &string) ResolvedPath
	resolve_creatable_descendant(skills &GlobalSkillFiles, path &string) ResolvedPath
	collect_symlink_escapes(project &Project, source &string, destination &string, roots &[]string) []SymlinkEscape
	sensitive_settings_kind(path &string, roots &[]string, fs &FileSystem) ?SensitiveKind
	global_skill_settings_kind(path &ResolvedPath) ?SensitiveKind
	authorize_symlink_escapes(tool &string, escapes &[]SymlinkEscape, events &EventStream) !
	authorize_with_sensitive_settings(kind ?SensitiveKind, context &PermissionContext, title &string, events &EventStream) !
	find_project_path(project &Project, path &string) ?ProjectPath
	entry_for_path(project &Project, path &ProjectPath) ?Entry
	absolute_path(project &Project, path &ProjectPath) ?string
	apply_global_race(skills &GlobalSkillFiles, operation FileOperation, events &EventStream) OperationRace
	rename_entry_race(project &Project, entry_id u64, destination ProjectPath, events &EventStream) OperationRace
}

pub struct MovePathTool implements Drop {
mut:
	project arc.Arc[Project] @[required]
}

fn (mut tool MovePathTool) drop() { tool.project.drop() }

pub fn new(project arc.Arc[Project]) MovePathTool { return MovePathTool{ project: project } }

pub fn kind() ToolKind { return .move }

fn inline_code(text &string) string {
	code := utilmarkdown.new_inline_code(text)
	return code.str()
}

pub fn (tool &MovePathTool) initial_title(input ?MovePathToolInput) string {
	if value := input {
		source := inline_code(&value.source_path)
		destination := inline_code(&value.destination_path)
		from_path := title_path(&value.source_path)
		to_path := title_path(&value.destination_path)
		if to_path.has_filename && from_path.has_parent == to_path.has_parent && from_path.parent == to_path.parent {
			filename := inline_code(&to_path.filename)
			return 'Rename ${source} to ${filename}'
		}
		return 'Move ${source} to ${destination}'
	}
	return 'Move path'.to_owned()
}

pub struct RunTask implements Owned, Drop {
mut:
	project arc.Arc[Project] @[required]
	inputs  []InputSource
	events  EventStream
}

fn (mut task RunTask) drop() {
	task.project.drop()
	task.inputs = []InputSource{}
}

pub fn run(tool arc.Arc[MovePathTool], input InputSource, events EventStream) RunTask {
	mut owner := tool
	project := owner.get().project.clone()
	owner.drop()
	return RunTask{ project: project, inputs: [input], events: events }
}

pub fn execute(work RunTask, mut runtime Runtime) !string {
	mut task := work
	mut source_channel := task.inputs.pop()
	input := source_channel.recv() or {
		drop_owned(source_channel)
		return err
	}
	drop_owned(source_channel)
	paths := [input.source_path.clone(), input.destination_path.clone()]
	decision := runtime.decide_permission_for_paths(&name, &paths)
	if decision.kind == .deny { return error(decision.reason.clone()) }
	fs := runtime.filesystem(task.project.get())
	roots := runtime.canonicalize_worktree_roots(task.project.get(), &fs)
	skills := runtime.global_skill_files(task.project.get())
	if runtime.is_skills_dir(&skills, &input.source_path) || runtime.is_skills_dir(&skills, &input.destination_path) {
		return error('Cannot move the global agent skills directory itself. Move a skill directory or file beneath it instead.')
	}
	global_source := runtime.resolve_descendant(&skills, &input.source_path)
	global_destination := runtime.resolve_creatable_descendant(&skills, &input.destination_path)
	escapes := runtime.collect_symlink_escapes(task.project.get(), &input.source_path, &input.destination_path, &roots)
	// Option::or is eager in the Rust source: evaluate both paths and then the
	// global skill classification, even if the first path already is sensitive.
	source_kind := runtime.sensitive_settings_kind(&input.source_path, &roots, &fs)
	destination_kind := runtime.sensitive_settings_kind(&input.destination_path, &roots, &fs)
	global_kind := if global_source.found {
		runtime.global_skill_settings_kind(&global_source)
	} else {
		runtime.global_skill_settings_kind(&global_destination)
	}
	mut selected_kind := global_kind
	if value := destination_kind { selected_kind = value }
	if value := source_kind { selected_kind = value }
	needs_confirmation := decision.kind == .confirm || (decision.kind == .allow && selected_kind != none)
	if escapes.len > 0 {
		// Symlink escape authorization replaces (rather than supplements)
		// the normal tool-permission prompt. The symlink prompt already
		// requires explicit user approval with the canonical target shown,
		// which is strictly more security-relevant than a generic confirm.
		runtime.authorize_symlink_escapes(&name, &escapes, &task.events)!
	} else if needs_confirmation {
		context := PermissionContext{name.clone(), paths.clone()}
		source := inline_code(&input.source_path)
		destination := inline_code(&input.destination_path)
		title := 'Move ${source} to ${destination}'
		runtime.authorize_with_sensitive_settings(selected_kind, &context, &title, &task.events)!
	}
	if global_source.found || global_destination.found {
		// A global skill path is resolved again where the operation is
		// applied, so it's passed as the agent wrote it.
		source := if global_source.found {
			input.source_path.clone()
		} else {
			path := runtime.find_project_path(task.project.get(), &input.source_path) or {
				return error('Source path ${input.source_path} was not found in the project.')
			}
			runtime.entry_for_path(task.project.get(), &path) or {
				return error('Source path ${input.source_path} was not found in the project.')
			}
			runtime.absolute_path(task.project.get(), &path) or {
				return error('Source path ${input.source_path} could not be resolved.')
			}
		}
		destination := if global_destination.found {
			input.destination_path.clone()
		} else {
			path := runtime.find_project_path(task.project.get(), &input.destination_path) or {
				return error('Destination path ${input.destination_path} was outside the project.')
			}
			runtime.absolute_path(task.project.get(), &path) or {
				return error('Destination path ${input.destination_path} could not be resolved.')
			}
		}
		race := runtime.apply_global_race(&skills, FileOperation{source, destination}, &task.events)
		if race.cancelled { return error('Move cancelled by user') }
		if race.error_message.len > 0 {
			return error('Moving ${input.source_path} to ${input.destination_path}: ${race.error_message}')
		}
		return 'Moved ${input.source_path} to ${input.destination_path}'
	}
	source := runtime.find_project_path(task.project.get(), &input.source_path) or {
		return error('Source path ${input.source_path} was not found in the project.')
	}
	entry := runtime.entry_for_path(task.project.get(), &source) or {
		return error('Source path ${input.source_path} was not found in the project.')
	}
	destination := runtime.find_project_path(task.project.get(), &input.destination_path) or {
		return error('Destination path ${input.destination_path} was outside the project.')
	}
	race := runtime.rename_entry_race(task.project.get(), entry.id, destination, &task.events)
	if race.cancelled { return error('Move cancelled by user') }
	if race.error_message.len > 0 {
		return error('Moving ${input.source_path} to ${input.destination_path}: ${race.error_message}')
	}
	return 'Moved ${input.source_path} to ${input.destination_path}'
}

// Unconnected dependencies fail closed before any file operation is attempted.
pub struct UnavailableRuntime {}

pub fn (mut runtime UnavailableRuntime) decide_permission_for_paths(tool &string, paths &[]string) PermissionDecision {
	return PermissionDecision{.deny, 'project runtime unavailable'}
}

pub fn (mut runtime UnavailableRuntime) filesystem(project &Project) FileSystem {
	return FileSystem{}
}

pub fn (mut runtime UnavailableRuntime) canonicalize_worktree_roots(project &Project, fs &FileSystem) []string {
	return []string{}
}

pub fn (mut runtime UnavailableRuntime) global_skill_files(project &Project) GlobalSkillFiles {
	return GlobalSkillFiles{}
}

pub fn (mut runtime UnavailableRuntime) is_skills_dir(skills &GlobalSkillFiles, path &string) bool {
	return false
}

pub fn (mut runtime UnavailableRuntime) resolve_descendant(skills &GlobalSkillFiles, path &string) ResolvedPath {
	return ResolvedPath{}
}

pub fn (mut runtime UnavailableRuntime) resolve_creatable_descendant(skills &GlobalSkillFiles, path &string) ResolvedPath {
	return ResolvedPath{}
}

pub fn (mut runtime UnavailableRuntime) collect_symlink_escapes(project &Project, source &string, destination &string, roots &[]string) []SymlinkEscape {
	return []SymlinkEscape{}
}

pub fn (mut runtime UnavailableRuntime) sensitive_settings_kind(path &string, roots &[]string, fs &FileSystem) ?SensitiveKind {
	return none
}

pub fn (mut runtime UnavailableRuntime) global_skill_settings_kind(path &ResolvedPath) ?SensitiveKind {
	return none
}

pub fn (mut runtime UnavailableRuntime) authorize_symlink_escapes(tool &string, escapes &[]SymlinkEscape, events &EventStream) ! {
	return error('permission runtime unavailable')
}

pub fn (mut runtime UnavailableRuntime) authorize_with_sensitive_settings(kind ?SensitiveKind, context &PermissionContext, title &string, events &EventStream) ! {
	return error('permission runtime unavailable')
}

pub fn (mut runtime UnavailableRuntime) find_project_path(project &Project, path &string) ?ProjectPath {
	return none
}

pub fn (mut runtime UnavailableRuntime) entry_for_path(project &Project, path &ProjectPath) ?Entry {
	return none
}

pub fn (mut runtime UnavailableRuntime) absolute_path(project &Project, path &ProjectPath) ?string {
	return none
}

pub fn (mut runtime UnavailableRuntime) apply_global_race(skills &GlobalSkillFiles, operation FileOperation, events &EventStream) OperationRace {
	return OperationRace{ error_message: 'global skill file runtime unavailable' }
}

pub fn (mut runtime UnavailableRuntime) rename_entry_race(project &Project, entry_id u64, destination ProjectPath, events &EventStream) OperationRace {
	return OperationRace{ error_message: 'project file runtime unavailable' }
}

// std::path::Path's native Unix component normalization for title-only display.
struct TitlePath {
	parent       string
	has_parent   bool
	filename     string
	has_filename bool
}

fn title_path(path &string) TitlePath {
	mut parts := []string{}
	// Rust preserves an initial CurDir component in a relative path.
	if path.starts_with('./') || *path == '.' { parts << '.'.to_owned() }
	for part in path.split('/') {
		if part.len == 0 || part == '.' { continue }
		parts << part.clone()
	}
	if parts.len == 0 {
		return TitlePath{ has_parent: !path.starts_with('/') && path.len > 0 }
	}
	last := parts[parts.len - 1].clone()
	mut parent := if path.starts_with('/') { '/'.to_owned() } else { ''.to_owned() }
	for i in 0 .. parts.len - 1 {
		if i > 0 { parent += '/' }
		parent += parts[i]
	}
	return TitlePath{ parent: parent, has_parent: true, filename: last.clone(), has_filename: last != '..' && last != '.' }
}
