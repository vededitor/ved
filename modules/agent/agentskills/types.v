// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent_skills/agent_skills.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb.
module agentskills

import sync.arc

pub const agents_dir_name = '.agents'
pub const skills_dir_name = 'skills'
pub const skill_io_concurrency = 16
pub const max_skill_file_size = 100 * 1024
pub const max_skill_descriptions_size = 50 * 1024
pub const skill_file_name = 'SKILL.md'
pub const max_skill_name_len = 64
pub const max_skill_description_len = 1024
pub const skill_share_link_prefix = 'zed://skill'

pub fn global_skills_dir_display() string {
	$if windows {
		return '%USERPROFILE%\\.agents\\skills'
	}
	return '~/.agents/skills'
}

pub struct SkillScopeId implements Copy {
pub:
	value u64
}

pub struct SkillLoadWarning implements Copy {
pub:
	actual_len u64
	max_len    u64
}

pub enum SourceKind {
	built_in
	global
	project_local
}

// The project root name has the same shared allocation as Rust Arc<str>.
// IClone clones the Arc handle, while all strings on Skill are independent owners.
pub struct SkillSource implements IClone {
pub:
	kind         SourceKind
	static_label string
	empty_prefix string
	worktree_id  SkillScopeId
	root_name    arc.Arc[string]
}

pub fn builtin_source() SkillSource {
	return SkillSource{ kind: .built_in, static_label: 'built-in', root_name: arc.new('') }
}

pub fn global_source() SkillSource {
	return SkillSource{ kind: .global, static_label: 'global', root_name: arc.new('') }
}

pub fn project_source(id SkillScopeId, name string) SkillSource {
	return SkillSource{ kind: .project_local, worktree_id: id, root_name: arc.new(name) }
}

pub fn (source &SkillSource) precedence() u8 {
	return match source.kind {
		.built_in { u8(0) }
		.global { u8(1) }
		.project_local { u8(2) }
	}
}

pub fn (source &'a SkillSource) display_label['a]() &'a string {
	match source.kind {
		.built_in { return &source.static_label }
		.global { return &source.static_label }
		.project_local { return source.root_name.get() }
	}
}

pub fn (source &'a SkillSource) scope_prefix['a]() &'a string {
	if source.kind == .project_local { return source.root_name.get() }
	return &source.empty_prefix
}

pub fn (source &SkillSource) matches_scope(scope &string) bool {
	if source.kind == .project_local {
		return scope.len > 0 && *source.root_name.get() == *scope
	}
	return scope.len == 0
}

pub struct Skill implements IClone {
pub:
	name                     string
	description              string
	source                   SkillSource
	directory_path           string
	skill_file_path          string
	load_warnings            []SkillLoadWarning
	disable_model_invocation bool
	// Built-in text is copied into its owner; it never borrows a transient parser.
	embedded_body ?string
}

pub struct SkillMetadata implements IClone {
pub:
	name                     string
	description              string
	disable_model_invocation bool
}

pub struct SkillSummary implements IClone {
pub:
	name        string
	description string
	location    string
}

pub fn skill_summary(skill &Skill) SkillSummary {
	return SkillSummary{
		name:        skill.name.clone()
		description: skill.description.clone()
		location:    skill.skill_file_path.clone()
	}
}

pub struct SkillLoadError implements IClone {
pub:
	path    string
	message string
}

pub fn (e &SkillLoadError) str() string {
	return '${e.path}: ${e.message}'
}

pub fn (e &SkillLoadError) msg() string {
	return e.str()
}

pub fn (e &SkillLoadError) code() int {
	return 0
}

// Typed protocol placeholders: serialization belongs to the untranslated proto
// crate. These payloads preserve every source field and unknown warning handling.
pub struct ProtoWarning implements Copy {
pub:
	known_variant bool
	actual_len    u64
	max_len       u64
}

pub struct ProtoSkill implements IClone {
pub:
	name                     string
	description              string
	directory_path           string
	skill_file_path          string
	load_warnings            []ProtoWarning
	disable_model_invocation bool
}

pub struct ProtoSkillError implements IClone {
pub:
	path    string
	message string
}

pub fn (warning &SkillLoadWarning) message() string {
	return 'Skill description is ${warning.actual_len} characters, exceeding the ${warning.max_len}-character limit. The skill was loaded, but long descriptions may consume more model-context tokens.'
}

pub fn (warning &SkillLoadWarning) to_proto() ProtoWarning {
	return ProtoWarning{ known_variant: true, actual_len: u64(warning.actual_len), max_len: u64(warning.max_len) }
}

pub fn warning_from_proto(warning ProtoWarning) ?SkillLoadWarning {
	if !warning.known_variant { return none }
	return SkillLoadWarning{ actual_len: u64(warning.actual_len), max_len: u64(warning.max_len) }
}

pub fn (skill &Skill) to_proto() ProtoSkill {
	assert skill.source.kind == .global, 'only global skills are sent over the wire'
	mut warnings := []ProtoWarning{cap: skill.load_warnings.len}
	for warning in skill.load_warnings { warnings << warning.to_proto() }
	return ProtoSkill{
		name:                     skill.name.clone()
		description:              skill.description.clone()
		directory_path:           skill.directory_path.clone()
		skill_file_path:          skill.skill_file_path.clone()
		load_warnings:            warnings
		disable_model_invocation: skill.disable_model_invocation
	}
}

pub fn skill_from_proto(skill ProtoSkill) Skill {
	mut warnings := []SkillLoadWarning{}
	for warning in skill.load_warnings {
		if value := warning_from_proto(warning) { warnings << value }
	}
	return Skill{
		name:                     skill.name
		description:              skill.description
		source:                   global_source()
		directory_path:           skill.directory_path
		skill_file_path:          skill.skill_file_path
		load_warnings:            warnings
		disable_model_invocation: skill.disable_model_invocation
	}
}

pub fn (e &SkillLoadError) to_proto() ProtoSkillError {
	return ProtoSkillError{ path: e.path.clone(), message: e.message.clone() }
}

pub fn skill_error_from_proto(e ProtoSkillError) SkillLoadError {
	return SkillLoadError{ path: e.path, message: e.message }
}

pub struct ProjectSkillGroup implements IClone {
pub:
	worktree_id        SkillScopeId
	worktree_root_name arc.Arc[string]
	skills             []Skill
}

pub struct SkillIndex {
pub mut:
	global_skills        []Skill
	remote_global_skills map[u64][]Skill
	project_skills       []ProjectSkillGroup
}

// App and Global registration are an external GPUI boundary. The closure's
// captured owner is shared and released when the last hook is dropped.
pub struct AppHandle implements Copy {
pub:
	id u64
}

pub struct HookResource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut resource HookResource) drop() {
	if resource.id != 0 { resource.release(resource.id) }
}

pub struct SkillsUpdatedHook implements IClone {
pub:
	context   arc.Arc[HookResource]
	on_change fn (&HookResource, mut AppHandle) = missing_update_hook
}

fn missing_update_hook(_ &HookResource, mut _ AppHandle) {
	panic('agentskills: connect the GPUI SkillsUpdatedHook callback')
}

pub fn (hook &SkillsUpdatedHook) call(mut app AppHandle) {
	hook.on_change(hook.context.get(), mut app)
}
