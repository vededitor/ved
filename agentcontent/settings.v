// SPDX-License-Identifier: GPL-3.0-or-later
module agentcontent

pub fn (mut settings AgentSettingsContent) set_dock(dock DockPosition) {
	settings.dock = dock
}

pub fn (mut settings AgentSettingsContent) set_threads_sidebar_position(position ?SidebarDockPosition) {
	settings.sidebar_side = none
	settings.ensure_sidebar()
	settings.threads_sidebar.values[0].position = position
}

pub fn (mut settings AgentSettingsContent) set_threads_sidebar_default_width(width ?PixelSetting) {
	settings.threads_sidebar_default_width = none
	settings.ensure_sidebar()
	settings.threads_sidebar.values[0].default_width = width
}

pub fn (mut settings AgentSettingsContent) set_threads_sidebar_auto_open(auto_open ?bool) {
	settings.threads_sidebar_auto_open = none
	settings.ensure_sidebar()
	settings.threads_sidebar.values[0].auto_open = auto_open
}

fn (mut settings AgentSettingsContent) ensure_sidebar() {
	if !settings.threads_sidebar.is_some() {
		settings.threads_sidebar.set(ThreadsSidebarSettingsContent{})
	}
}

pub fn (mut settings AgentSettingsContent) set_flexible_size(flexible bool) {
	settings.flexible = flexible
}

pub fn (mut settings AgentSettingsContent) set_model(model LanguageModelSelection) {
	settings.default_model.set(model)
}

pub fn (mut settings AgentSettingsContent) set_inline_assistant_model(provider string, model string) {
	settings.inline_assistant_model.set(LanguageModelSelection{ provider: provider_from_string(provider), model: model })
}

pub fn (mut settings AgentSettingsContent) set_commit_message_model(provider string, model string) {
	settings.commit_message_model.set(LanguageModelSelection{ provider: provider_from_string(provider), model: model })
}

pub fn (mut settings AgentSettingsContent) set_profile(profile_id SharedString) {
	settings.default_profile.set(profile_id)
}

pub fn (mut settings AgentSettingsContent) add_favorite_model(model LanguageModelSelection) {
	// Note: this is intentional to not compare using `PartialEq`here.
	// Full equality would treat entries that differ just in thinking/effort/speed
	// as distinct and silently produce duplicates.
	for entry in &settings.favorite_models {
		if entry.provider.value == model.provider.value && entry.model == model.model { return }
	}
	settings.favorite_models << model
}

pub fn (mut settings AgentSettingsContent) remove_favorite_model(model &LanguageModelSelection) {
	mut i := 0
	for i < settings.favorite_models.len {
		if settings.favorite_models[i].provider.value == model.provider.value && settings.favorite_models[i].model == model.model {
			settings.favorite_models.delete(i)
		} else {
			i++
		}
	}
}

pub fn (mut settings AgentSettingsContent) update_favorite_model(provider &string, model &string, update ModelUpdate) {
	mut once := update
	defer { once.drop() }
	for i in 0 .. settings.favorite_models.len {
		if settings.favorite_models[i].provider.value == *provider && settings.favorite_models[i].model == *model {
			once.apply(&once.state, mut settings.favorite_models[i])
			return
		}
	}
}

pub fn (mut settings AgentSettingsContent) update_default_model(provider &string, model &string, update ModelUpdate) {
	mut once := update
	defer { once.drop() }
	if settings.default_model.is_some() && settings.default_model.values[0].provider.value == *provider && settings.default_model.values[0].model == *model {
		once.apply(&once.state, mut settings.default_model.values[0])
	}
}

fn (mut settings AgentSettingsContent) ensure_tool(tool_name &string) int {
	if !settings.tool_permissions.is_some() {
		settings.tool_permissions.set(ToolPermissionsContent{})
	}
	index := settings.tool_permissions.values[0].tools.index_of(tool_name)
	if index >= 0 { return index }
	settings.tool_permissions.values[0].tools.insert(shared_string(tool_name.clone()), ToolRulesContent{})
	return settings.tool_permissions.values[0].tools.entries.len - 1
}

pub fn (mut settings AgentSettingsContent) set_tool_default_permission(tool_id &string, mode ToolPermissionMode) {
	index := settings.ensure_tool(tool_id)
	settings.tool_permissions.values[0].tools.entries[index].value.default_mode = mode
}

pub fn (mut settings AgentSettingsContent) add_tool_allow_pattern(tool_name &string, pattern string) {
	index := settings.ensure_tool(tool_name)
	mut rules := &settings.tool_permissions.values[0].tools.entries[index].value
	if !rules.always_allow.is_some() { rules.always_allow.set(ExtendingVec[ToolRegexRule]{}) }
	for rule in &rules.always_allow.values[0].values { if rule.pattern == pattern { return } }
	rules.always_allow.values[0].values << ToolRegexRule{ pattern: pattern }
}

pub fn (mut settings AgentSettingsContent) add_tool_deny_pattern(tool_name &string, pattern string) {
	index := settings.ensure_tool(tool_name)
	mut rules := &settings.tool_permissions.values[0].tools.entries[index].value
	if !rules.always_deny.is_some() { rules.always_deny.set(ExtendingVec[ToolRegexRule]{}) }
	for rule in &rules.always_deny.values[0].values { if rule.pattern == pattern { return } }
	rules.always_deny.values[0].values << ToolRegexRule{ pattern: pattern }
}

fn (mut settings AgentSettingsContent) ensure_sandbox() {
	if !settings.sandbox_permissions.is_some() {
		settings.sandbox_permissions.set(SandboxPermissionsContent{})
	}
}

pub fn (mut settings AgentSettingsContent) allow_sandbox_all_hosts() {
	settings.ensure_sandbox()
	settings.sandbox_permissions.values[0].allow_all_hosts = true
}

const empty_network_hosts = []string{}

/// The persisted sandbox network host patterns, as written (callers own
/// parsing/validation).
pub fn (settings &'a AgentSettingsContent) sandbox_network_hosts['a]() &'a []string {
	if settings.sandbox_permissions.is_some() && settings.sandbox_permissions.values[0].network_hosts.is_some() {
		return &settings.sandbox_permissions.values[0].network_hosts.values[0].values
	}
	return &empty_network_hosts
}

/// Replace the persisted sandbox network host patterns. Callers compute
/// the new list (typically the old list plus newly granted hosts, pruned
/// of entries subsumed by wildcards) rather than appending blindly.
pub fn (mut settings AgentSettingsContent) set_sandbox_network_hosts(hosts []string) {
	settings.ensure_sandbox()
	settings.sandbox_permissions.values[0].network_hosts.set(ExtendingVec[string]{ values: hosts })
}

pub fn (mut settings AgentSettingsContent) allow_sandbox_fs_write_all() {
	settings.ensure_sandbox()
	settings.sandbox_permissions.values[0].allow_fs_write_all = true
}

pub fn (mut settings AgentSettingsContent) allow_sandbox_unsandboxed() {
	settings.ensure_sandbox()
	settings.sandbox_permissions.values[0].allow_unsandboxed = true
}

pub fn (mut settings AgentSettingsContent) add_sandbox_write_path(granted GrantedWritePathContent, paths &PathHost) {
	settings.ensure_sandbox()
	mut permissions := &settings.sandbox_permissions.values[0]
	if !permissions.write_paths.is_some() {
		permissions.write_paths.set(ExtendingVec[GrantedWritePathContent]{})
	}
	// Mirror `util::paths::insert_subtree`, keeping the grant set minimal,
	// but compare by each entry's canonical (resolved) grant path.
	canonical := granted.canonical_or_requested().clone()
	for existing in &permissions.write_paths.values[0].values {
		if paths.starts_with(&canonical, existing.canonical_or_requested()) { return }
	}
	mut i := 0
	for i < permissions.write_paths.values[0].values.len {
		if paths.starts_with(permissions.write_paths.values[0].values[i].canonical_or_requested(), &canonical) {
			permissions.write_paths.values[0].values.delete(i)
		} else {
			i++
		}
	}
	permissions.write_paths.values[0].values << granted
}
