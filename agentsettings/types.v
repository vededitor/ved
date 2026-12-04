// SPDX-License-Identifier: GPL-3.0-or-later
// Zed agent_settings.rs, revision 1ee5d079e0c70319134f3579db345be210b808bb.
module agentsettings

import sync.arc

pub const threads_list_min_width = f32(200)
pub const threads_list_max_width = f32(800)
pub const hardcoded_security_denial_message = 'Blocked by built-in security rule. This operation is considered too harmful to be allowed, and cannot be overridden by settings.'

pub enum DockPosition {
	left
	right
	bottom
}

pub enum DockSide {
	left
	right
}

pub enum WindowLayoutKind {
	editor
	agent
	custom
}

pub enum ToolPermissionMode {
	allow
	deny
	confirm
}

pub enum ThresholdKind {
	percentage
	tokens_used
	tokens_remaining
}

pub struct PanelLayout {
pub mut:
	agent_dock               ?DockPosition
	project_panel_dock       ?DockSide
	outline_panel_dock       ?DockSide
	collaboration_panel_dock ?DockPosition
	git_panel_dock           ?DockPosition
}

pub struct WindowLayout {
pub:
	kind  WindowLayoutKind
	saved ?PanelLayout
}

pub struct AutoCompactThreshold {
pub:
	kind       ThresholdKind
	percentage f64 = 0.9
	tokens     u64
}

pub struct AutoCompactSettings {
pub:
	enabled   bool
	threshold AutoCompactThreshold
}

pub struct ThreadsSidebarSettings {
pub mut:
	auto_open     bool
	position      DockSide
	default_width f32
}

// Typed representations of settings/language_model sibling types. Their strings
// and arrays are owned; references passed to resolution methods are borrows.
pub struct LanguageModelSelection implements IClone {
pub:
	provider        string
	model           string
	enable_thinking bool
	effort          ?string
	speed           ?string
}

pub struct LanguageModel implements IClone {
pub:
	provider                string
	id                      string
	supports_thinking       bool
	supported_effort_levels []string
	default_effort_level    ?string
	supported_speeds        []string
}

pub struct LanguageModelParameters implements IClone {
pub:
	provider    ?string
	model       ?string
	temperature ?f32
}

pub struct AgentProfileSettings implements IClone {
pub:
	name                       string
	tools                      map[string]bool
	enable_all_context_servers bool
	context_servers            map[string]ContextServerPreset
	default_model              ?LanguageModelSelection
}

pub struct AgentProfileId implements IClone {
pub:
	value arc.Arc[string]
}

pub fn profile_id(value string) AgentProfileId { return AgentProfileId{ value: arc.new(value) } }

pub struct GrantedWritePath implements IClone {
pub:
	requested string
	resolved  ?string
}

pub fn (path &GrantedWritePath) canonical_or_requested() string {
	if resolved := path.resolved { return resolved.clone() }
	return path.requested.clone()
}

pub struct SandboxPermissions implements IClone {
pub:
	allow_all_hosts         bool
	network_hosts           []string
	allow_fs_write_all      bool
	allow_unsandboxed       bool
	write_paths             []GrantedWritePath
	warn_confusable_unicode bool = true
}

pub struct SandboxPermissionsContent implements IClone {
pub:
	allow_all_hosts         ?bool
	network_hosts           ?[]string
	allow_fs_write_all      ?bool
	allow_unsandboxed       ?bool
	write_paths             ?[]GrantedWritePath
	warn_confusable_unicode ?bool
}

pub struct InvalidRegexPattern implements IClone {
pub:
	pattern   string
	rule_type string
	error     string
}

pub struct CompiledRegex implements IClone {
pub:
	pattern        string
	case_sensitive bool
	regex          arc.Arc[RegexCode]
}

pub struct ToolRules implements IClone {
pub:
	default_mode     ?ToolPermissionMode
	always_allow     []CompiledRegex
	always_deny      []CompiledRegex
	always_confirm   []CompiledRegex
	invalid_patterns []InvalidRegexPattern
}

pub struct ToolPermissions implements IClone {
pub:
	default_mode ToolPermissionMode = .confirm
	tools        map[string]ToolRules
}

pub struct ToolRegexRule implements IClone {
pub:
	pattern        string
	case_sensitive ?bool
}

pub struct ToolRulesContent implements IClone {
pub:
	default_mode   ?ToolPermissionMode
	always_allow   []ToolRegexRule
	always_deny    []ToolRegexRule
	always_confirm []ToolRegexRule
}

pub struct ToolPermissionsContent implements IClone {
pub:
	default_mode ?ToolPermissionMode
	tools        map[string]ToolRulesContent
}

pub struct HardcodedSecurityRules implements IClone {
pub:
	terminal_deny []CompiledRegex
}

// The external settings store supplies the merged schema. These extra source
// fields are kept separate from the resulting AgentSettings to preserve the
// threshold parse, optional defaults and normalization performed by this file.
pub struct AgentContent implements IClone {
pub:
	settings                             AgentSettings
	limit_content_width                  bool
	max_content_width                    f32
	inline_assistant_use_streaming_tools ?bool
	auto_compact_threshold               string = '90%'
	tool_permissions                     ?ToolPermissionsContent
	sandbox_permissions                  ?SandboxPermissionsContent
}

pub struct SettingsContent implements IClone {
pub mut:
	panels PanelLayout
	agent  ?AgentContent
}

pub struct SettingsStore implements IClone {
pub:
	merged   SettingsContent
	raw_user ?SettingsContent
}

pub struct Completion implements Owned {
pub:
	task_id   u64
	completed bool
}

pub struct SettingsWriter implements Owned {
pub:
	state string
	write fn (&string, &SettingsContent) !Completion = missing_settings_writer
}

pub struct SettingsHost implements IClone {
pub:
	writer arc.Arc[SettingsWriter]
}

pub fn settings_host(state string, write fn (&string, &SettingsContent) !Completion) SettingsHost {
	return SettingsHost{ writer: arc.new(SettingsWriter{ state: state, write: write }) }
}

pub fn placeholder_settings_host() SettingsHost {
	return settings_host('', missing_settings_writer)
}

fn missing_settings_writer(_ &string, _ &SettingsContent) !Completion {
	return error('agentsettings: settings file writer and completion receiver are not connected')
}

fn (host &SettingsHost) write(content &SettingsContent) !Completion {
	writer := host.writer.get()
	return writer.write(&writer.state, content)!
}

pub struct ContextServerPreset implements IClone {
pub:
	tools map[string]bool
}
