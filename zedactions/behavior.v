// SPDX-License-Identifier: GPL-3.0-or-later
module zedactions

import json2
import strconv
import sync.arc

pub const agent_skills_settings_path = 'agent.skills'
pub const agent_sandbox_settings_path = 'agent.sandbox_permissions'

// Linker registration is supplied by action_builders/register_actions. As in
// Rust, the initialization hook itself deliberately has no work to perform.
pub fn init_actions() {}

pub fn find() BufferSearchDeploy {
	return BufferSearchDeploy{ focus: true, replace_enabled: false, selection_search_enabled: false }
}

pub fn replace() BufferSearchDeploy {
	return BufferSearchDeploy{ focus: true, replace_enabled: true, selection_search_enabled: false }
}

pub enum ExtensionCategoryFilter {
	themes
	icon_themes
	languages
	grammars
	language_servers
	context_servers
	snippets
	debug_adapters
}

pub fn (value ExtensionCategoryFilter) to_json() string { return json2.encode(value.str()) }

pub fn extension_category_filter_from_json(source &string) !ExtensionCategoryFilter {
	name := unit_variant(source)!
	return match name {
		'themes' { .themes }
		'icon_themes' { .icon_themes }
		'languages' { .languages }
		'grammars' { .grammars }
		'language_servers' { .language_servers }
		'context_servers' { .context_servers }
		'snippets' { .snippets }
		'debug_adapters' { .debug_adapters }
		else { return error('unknown ExtensionCategoryFilter variant') }
	}
}

pub enum RevealTarget {
	dock
	center
}

pub fn (value RevealTarget) to_json() string { return json2.encode(value.str()) }

pub fn reveal_target_from_json(source &string) !RevealTarget {
	name := unit_variant(source)!
	return match name {
		'center' { .center }
		'dock' { .dock }
		else { return error('unknown RevealTarget variant') }
	}
}

pub enum SettingsTargetKind {
	user
	project
}

pub struct OpenSettingsAtTarget implements Owned, IClone {
pub:
	kind        SettingsTargetKind
	worktree_id u64
}

pub fn user_settings_target() OpenSettingsAtTarget { return OpenSettingsAtTarget{} }

pub fn project_settings_target(worktree_id u64) OpenSettingsAtTarget {
	return OpenSettingsAtTarget{ kind: .project, worktree_id: worktree_id }
}

pub fn (value &OpenSettingsAtTarget) == (other &OpenSettingsAtTarget) bool {
	return value.kind == other.kind && (value.kind == .user || value.worktree_id == other.worktree_id)
}

pub fn (value &OpenSettingsAtTarget) to_json() string {
	if value.kind == .user { return '"user"' }
	return '{"project":{"worktree_id":${value.worktree_id}}}'
}

pub fn open_settings_at_target_from_json(source &string) !OpenSettingsAtTarget {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `"` {
		if unit_variant(source)! == 'user' { return user_settings_target() }
		return error('unknown OpenSettingsAtTarget variant')
	}
	members := json_members(source, root)!
	if members.len != 1 { return error('expected one OpenSettingsAtTarget variant') }
	member := &members[0]
	raw := &(*source)[member.value.start..member.value.end]
	if member.name == 'user' && *raw == 'null' { return user_settings_target() }
	if member.name != 'project' { return error('unknown OpenSettingsAtTarget variant') }
	keys := ['worktree_id']
	project_text := json_struct_text(raw, &keys, 1)!
	fields := json_members(&project_text, json_root_span(&project_text)!)!
	reject_known_duplicates(&fields, &keys)!
	for field in &fields {
		if field.name == 'worktree_id' {
			return project_settings_target(u64_json(&project_text[field.value.start..field.value.end])!)
		}
	}
	return error('missing field worktree_id')
}

pub enum BranchTargetKind {
	current_branch
	existing_branch
	remote_branch
}

pub struct NewWorktreeBranchTarget implements Owned, IClone {
pub:
	kind        BranchTargetKind
	name        string
	remote_name string
	branch_name string
}

pub fn (value &NewWorktreeBranchTarget) == (other &NewWorktreeBranchTarget) bool {
	if value.kind != other.kind { return false }
	return match value.kind {
		.current_branch { true }
		.existing_branch { value.name == other.name }
		.remote_branch {
			value.remote_name == other.remote_name && value.branch_name == other.branch_name
		}
	}
}

pub fn (value &NewWorktreeBranchTarget) to_json() string {
	return match value.kind {
		.current_branch { '{"kind":"current_branch"}' }
		.existing_branch { '{"kind":"existing_branch","name":' + json2.encode(value.name) + '}' }
		.remote_branch {
			'{"kind":"remote_branch","remote_name":' + json2.encode(value.remote_name) + ',"branch_name":' + json2.encode(value.branch_name) + '}'
		}
	}
}

pub fn new_worktree_branch_target_from_json(source &string) !NewWorktreeBranchTarget {
	json_validate(source)!
	normalized := branch_target_object(source)!
	fields := json_members(&normalized, json_root_span(&normalized)!)!
	tag_keys := ['kind']
	reject_known_duplicates(&fields, &tag_keys)!
	mut tag := ''
	for field in &fields {
		if field.name == 'kind' {
			tag = json2.decode[string](normalized[field.value.start..field.value.end], strict: true)!
		}
	}
	if tag == 'current_branch' { return NewWorktreeBranchTarget{} }
	if tag == 'existing_branch' {
		keys := ['kind', 'name']
		reject_known_duplicates(&fields, &keys)!
		for field in &fields {
			if field.name == 'name' {
				return NewWorktreeBranchTarget{
					kind: .existing_branch
					name: json2.decode[string](normalized[field.value.start..field.value.end],
						strict: true
					)!
				}
			}
		}
		return error('missing field name')
	}
	if tag == 'remote_branch' {
		keys := ['kind', 'remote_name', 'branch_name']
		reject_known_duplicates(&fields, &keys)!
		mut remote := ?string(none)
		mut branch := ?string(none)
		for field in &fields {
			raw := &normalized[field.value.start..field.value.end]
			if field.name == 'remote_name' { remote = json2.decode[string](*raw, strict: true)! }
			if field.name == 'branch_name' { branch = json2.decode[string](*raw, strict: true)! }
		}
		return NewWorktreeBranchTarget{ kind: .remote_branch, remote_name: remote or { return error('missing field remote_name') }, branch_name: branch or { return error('missing field branch_name') } }
	}
	return error('unknown or missing branch target kind')
}

// Serde's internally tagged visitor also accepts a sequence: the tag is its
// first element and the selected variant consumes the remaining positions.
fn branch_target_object(source &string) !string {
	root := json_root_span(source)!
	if (*source)[root.start] == `{` { return (*source)[root.start..root.end].clone() }
	values := json_array_spans(source, root)!
	if values.len == 0 { return error('missing branch target kind') }
	first := values[0]
	tag := json2.decode[string]((*source)[first.start..first.end], strict: true)!
	keys := match tag {
		'current_branch' { ['kind'] }
		'existing_branch' { ['kind', 'name'] }
		'remote_branch' { ['kind', 'remote_name', 'branch_name'] }
		else { return error('unknown branch target kind') }
	}
	return json_struct_text(source, &keys, keys.len)
}

pub enum SpawnKind {
	via_modal
	by_name
	by_tag
}

pub struct Spawn implements Owned, IClone {
pub:
	kind          SpawnKind
	task_name     string
	task_tag      string
	reveal_target ?RevealTarget
}

pub fn modal() Spawn { return Spawn{ kind: .via_modal, reveal_target: none } }

pub fn (value &Spawn) == (other &Spawn) bool {
	if value.kind != other.kind || value.reveal_target != other.reveal_target { return false }
	return match value.kind {
		.via_modal { true }
		.by_name { value.task_name == other.task_name }
		.by_tag { value.task_tag == other.task_tag }
	}
}

pub fn spawn_by_name(name string, reveal_target ?RevealTarget) Spawn {
	return Spawn{ kind: .by_name, task_name: name, reveal_target: reveal_target }
}

pub fn spawn_by_tag(tag string, reveal_target ?RevealTarget) Spawn {
	return Spawn{ kind: .by_tag, task_tag: tag, reveal_target: reveal_target }
}

pub fn (value &Spawn) to_json() string {
	mut fields := []string{}
	if value.kind == .by_name { fields << '"task_name":' + json2.encode(value.task_name) }
	if value.kind == .by_tag { fields << '"task_tag":' + json2.encode(value.task_tag) }
	if target := value.reveal_target {
		fields << '"reveal_target":' + target.to_json()
	} else {
		fields << '"reveal_target":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn spawn_from_json(source &string) !Spawn {
	json_validate(source)!
	// Serde tries untagged variants in source order. Invalid name/tag fields
	// can fall through to ViaModal, whose unknown fields are intentionally ignored.
	if value := decode_spawn_variant(source, .by_name) { return value }
	if value := decode_spawn_variant(source, .by_tag) { return value }
	return decode_spawn_variant(source, .via_modal)
}

fn decode_spawn_variant(source &string, kind SpawnKind) !Spawn {
	fields := json_members(source, json_root_span(source)!)!
	name_key := if kind == .by_name { 'task_name' } else { 'task_tag' }
	keys := if kind == .via_modal { ['reveal_target'] } else { [name_key, 'reveal_target'] }
	reject_known_duplicates(&fields, &keys)!
	mut name := ?string(none)
	mut reveal := ?RevealTarget(none)
	for field in &fields {
		raw := &(*source)[field.value.start..field.value.end]
		if kind != .via_modal && field.name == name_key {
			name = json2.decode[string](*raw, strict: true)!
		}
		if field.name == 'reveal_target' && *raw != 'null' {
			reveal = reveal_target_from_json(raw)!
		}
	}
	if kind == .via_modal { return Spawn{ reveal_target: reveal } }
	text := name or { return error('missing task name or tag') }
	return if kind == .by_name { spawn_by_name(text, reveal) } else { spawn_by_tag(text, reveal) }
}

// Arc<str> and GPUI SharedString preserve shared immutable ownership.
pub struct SharedText implements Owned, IClone, Drop {
mut:
	core arc.Arc[string] = arc.new('')
}

pub fn shared_text(text string) SharedText { return SharedText{ core: arc.new(text) } }

pub fn (value &SharedText) clone() SharedText { return SharedText{ core: value.core.clone() } }

pub fn (value &'a SharedText) as_str['a]() &'a string { return value.core.get() }

pub fn (value &SharedText) str() string { return value.core.get().clone() }

pub fn (value &SharedText) to_json() string { return json2.encode(*value.core.get()) }

pub fn (value &SharedText) strong_count() u64 { return value.core.strong_count() }

pub fn (value &SharedText) == (other &SharedText) bool {
	return *value.core.get() == *other.core.get()
}

@[markused]
pub fn (mut value SharedText) drop() { value.core.drop() }

fn shared_text_from_json(source &string) !SharedText {
	return shared_text(json2.decode[string](*source, strict: true)!)
}

pub struct BuildOptions implements Copy {
pub:
	debug_assertions bool
	target_windows   bool
}

fn bool_json(source &string) !bool {
	return match *source {
		'true' { true }
		'false' { false }
		else { return error('expected boolean') }
	}
}

fn u64_json(source &string) !u64 {
	if source.len == 0 { return error('expected unsigned integer') }
	for byte in source.bytes() {
		if byte < `0` || byte > `9` { return error('expected unsigned integer') }
	}
	return strconv.parse_uint(*source, 10, 64)!
}

fn strings_from_json(source &string) ![]string {
	mut result := []string{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		result << json2.decode[string]((*source)[span.start..span.end], strict: true)!
	}
	return result
}

fn conflicts_from_json(source &string) ![]AgentConflictContent {
	mut result := []AgentConflictContent{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		result << agent_conflict_content_from_json(&(*source)[span.start..span.end])!
	}
	return result
}

fn conflicts_to_json(values &[]AgentConflictContent) string {
	mut fields := []string{}
	for value in values { fields << value.to_json() }
	return '[' + fields.join(',') + ']'
}
