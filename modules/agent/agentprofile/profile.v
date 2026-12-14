// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/agent_settings/src/agent_profile.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module agentprofile

pub const write_profile = 'write'
pub const ask_profile = 'ask'
pub const minimal_profile = 'minimal'

pub struct ProfileId implements IClone {
pub:
	value string
}

pub fn is_builtin(id &ProfileId) bool {
	return id.value in [write_profile, ask_profile, minimal_profile]
}

pub struct AgentProfile implements IClone {
	profile_id ProfileId
}

pub fn new(id ProfileId) AgentProfile {
	return AgentProfile{profile_id: id}
}

pub fn (profile &'a AgentProfile) id['a]() &'a ProfileId {
	return &profile.profile_id
}

pub struct ModelSelection implements IClone {
pub:
	provider string
	model string
	enable_thinking bool
	effort ?string
	speed ?string
}

pub struct ContextServerPreset implements IClone {
pub:
	tools map[string]bool
}

pub struct ContextServerPresetContent implements IClone {
pub:
	tools map[string]bool
}

// A profile for the Zed Agent that controls its behavior.
pub struct AgentProfileSettings implements IClone {
pub:
	// The name of the profile.
	name string
	tools map[string]bool
	enable_all_context_servers bool
	context_servers map[string]ContextServerPreset
	// Default language model to apply when this profile becomes active.
	default_model ?ModelSelection
}

pub struct ProfileContent implements IClone {
pub:
	name string
	tools map[string]bool
	enable_all_context_servers ?bool
	context_servers map[string]ContextServerPresetContent
	default_model ?ModelSelection
}

pub struct SettingsContent implements IClone {
pub mut:
	// These flags retain the distinction between absent settings sections and
	// present empty sections, without borrowing optional nested map storage.
	agent_present bool
	profiles_present bool
	profiles map[string]ProfileContent
}

pub struct AvailableProfile implements IClone {
pub:
	id ProfileId
	name string
}

pub struct SettingsEntry implements IClone {
pub:
	id ProfileId
	settings AgentProfileSettings
}

// The adapter provides the existing settings store, convert_case's Kebab
// conversion, and the asynchronous update_settings_file scheduling boundary.
// schedule_save takes ownership of both captures until its callback completes.
pub interface ProfileHost {
	profiles() []SettingsEntry
	kebab_case(name &string) string
mut:
	schedule_save(id ProfileId, settings AgentProfileSettings)
}

pub struct MissingProfileHost {}

pub fn (_ &MissingProfileHost) profiles() []SettingsEntry { return []SettingsEntry{} }
pub fn (_ &MissingProfileHost) kebab_case(_ &string) string {
	panic('convert_case Kebab adapter is not connected')
}
pub fn (mut _ MissingProfileHost) schedule_save(_ ProfileId, _ AgentProfileSettings) {
	panic('update_settings_file adapter is not connected')
}

// Saves a new profile to the settings. Scheduling failures are logged by the
// settings adapter, matching the source's detached log_err callback.
pub fn create(name string, base_profile_id ?ProfileId, mut host ProfileHost) ProfileId {
	id := ProfileId{value: host.kebab_case(&name)}
	mut tools := map[string]bool{}
	mut enable_all := false
	mut context_servers := map[string]ContextServerPreset{}
	mut default_model := ?ModelSelection(none)
	if base_id := base_profile_id {
		profiles := host.profiles()
		for profile in profiles {
			if profile.id.value != base_id.value { continue }
			// Copy toggles from the base profile so new profiles start with
			// familiar defaults.
			tools = profile.settings.tools.clone()
			enable_all = profile.settings.enable_all_context_servers
			context_servers = profile.settings.context_servers.clone()
			// Preserve the base profile's model preference when cloning.
			if model := profile.settings.default_model {
				default_model = model.clone()
			}
			break
		}
	}
	settings := AgentProfileSettings{
		name: name
		tools: tools
		enable_all_context_servers: enable_all
		context_servers: context_servers
		default_model: default_model
	}
	host.schedule_save(id.clone(), settings)
	return id
}

// Returns an insertion-ordered collection of profile IDs and names.
pub fn available_profiles(host &ProfileHost) []AvailableProfile {
	profiles := host.profiles()
	mut result := []AvailableProfile{cap: profiles.len}
	for profile in profiles {
		result << AvailableProfile{id: profile.id.clone(), name: profile.settings.name.clone()}
	}
	return result
}

pub fn (profile &AgentProfileSettings) is_tool_enabled(name &string) bool {
	return profile.tools[*name]
}

// Built-ins are unmodified only when the merged content still equals the
// shipped content. A custom ID never counts as an unmodified default.
pub fn is_unmodified_default(id &ProfileId, merged &SettingsContent, defaults &SettingsContent) bool {
	if !is_builtin(id) || !merged.agent_present || !merged.profiles_present
		|| !defaults.agent_present || !defaults.profiles_present { return false }
	if id.value !in merged.profiles || id.value !in defaults.profiles { return false }
	return merged.profiles[id.value] == defaults.profiles[id.value]
}

pub fn (profile &AgentProfileSettings) is_context_server_tool_enabled(server &string, name &string) bool {
	if preset := profile.context_servers[*server] {
		if enabled := preset.tools[*name] { return enabled }
	}
	return profile.enable_all_context_servers
}

pub fn (profile &AgentProfileSettings) save_to_settings(id ProfileId, mut content SettingsContent) ! {
	content.agent_present = true
	content.profiles_present = true
	if id.value in content.profiles {
		return error("profile with ID '${id.value}' already exists")
	}
	mut servers := map[string]ContextServerPresetContent{}
	for key, preset in profile.context_servers {
		servers[key.clone()] = ContextServerPresetContent{tools: preset.tools.clone()}
	}
	mut model := ?ModelSelection(none)
	if selected := profile.default_model { model = selected.clone() }
	content.profiles[id.value] = ProfileContent{
		name: profile.name.clone()
		tools: profile.tools.clone()
		enable_all_context_servers: profile.enable_all_context_servers
		context_servers: servers
		default_model: model
	}
}

pub fn settings_from_content(content ProfileContent) AgentProfileSettings {
	mut servers := map[string]ContextServerPreset{}
	for key, preset in content.context_servers {
		servers[key.clone()] = preset_from_content(preset.clone())
	}
	return AgentProfileSettings{
		name: content.name
		tools: content.tools
		enable_all_context_servers: content.enable_all_context_servers or { false }
		context_servers: servers
		default_model: content.default_model
	}
}

pub fn preset_from_content(content ContextServerPresetContent) ContextServerPreset {
	return ContextServerPreset{tools: content.tools}
}
