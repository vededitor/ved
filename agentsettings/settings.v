module agentsettings

import strconv

pub fn agent_panel_layout() PanelLayout {
	return PanelLayout{
		agent_dock:               .left
		project_panel_dock:       .right
		outline_panel_dock:       .right
		collaboration_panel_dock: .right
		git_panel_dock:           .right
	}
}

pub fn editor_panel_layout() PanelLayout {
	return PanelLayout{
		agent_dock:               .right
		project_panel_dock:       .left
		outline_panel_dock:       .left
		collaboration_panel_dock: .left
		git_panel_dock:           .left
	}
}

pub fn (layout &PanelLayout) is_agent_layout() bool { return *layout == agent_panel_layout() }

pub fn (layout &PanelLayout) is_editor_layout() bool { return *layout == editor_panel_layout() }

pub fn read_panel_layout(content &SettingsContent) PanelLayout { return content.panels }

pub fn (layout &PanelLayout) write_to(mut content SettingsContent) { content.panels = *layout }

pub fn (layout &PanelLayout) write_diff_to(current &PanelLayout, mut content SettingsContent) {
	if layout.agent_dock != current.agent_dock { content.panels.agent_dock = layout.agent_dock }
	if layout.project_panel_dock != current.project_panel_dock {
		content.panels.project_panel_dock = layout.project_panel_dock
	}
	if layout.outline_panel_dock != current.outline_panel_dock {
		content.panels.outline_panel_dock = layout.outline_panel_dock
	}
	if layout.collaboration_panel_dock != current.collaboration_panel_dock {
		content.panels.collaboration_panel_dock = layout.collaboration_panel_dock
	}
	if layout.git_panel_dock != current.git_panel_dock {
		content.panels.git_panel_dock = layout.git_panel_dock
	}
}

pub fn (layout &PanelLayout) backfill_to(user &PanelLayout, mut content SettingsContent) {
	if user.agent_dock == none { content.panels.agent_dock = layout.agent_dock }
	if user.project_panel_dock == none {
		content.panels.project_panel_dock = layout.project_panel_dock
	}
	if user.outline_panel_dock == none {
		content.panels.outline_panel_dock = layout.outline_panel_dock
	}
	if user.collaboration_panel_dock == none {
		content.panels.collaboration_panel_dock = layout.collaboration_panel_dock
	}
	if user.git_panel_dock == none { content.panels.git_panel_dock = layout.git_panel_dock }
}

pub fn agent_window_layout() WindowLayout { return WindowLayout{ kind: .agent } }

pub fn editor_window_layout() WindowLayout { return WindowLayout{ kind: .editor } }

pub fn (threshold AutoCompactThreshold) str() string {
	return match threshold.kind {
		.percentage { '${threshold.percentage * 100:g}%' }
		.tokens_used { '${threshold.tokens}' }
		.tokens_remaining { '-${threshold.tokens}' }
	}
}

pub fn parse_auto_compact_threshold(raw &string) !AutoCompactThreshold {
	trimmed := raw.trim_space()
	if trimmed.ends_with('%') {
		value := strconv.atof64(trimmed[..trimmed.len - 1].trim_space()) or {
			return error('invalid auto_compact threshold percentage "${*raw}"')
		}
		if !(value > 0 && value <= 100) {
			return error('auto_compact threshold percentage must be between 0% and 100%, got "${*raw}"')
		}
		return AutoCompactThreshold{ kind: .percentage, percentage: value / 100 }
	}
	negative := trimmed.starts_with('-')
	digits := if negative || trimmed.starts_with('+') { trimmed[1..] } else { trimmed.clone() }
	if digits.len == 0 { return error('invalid auto_compact threshold integer') }
	for digit in digits.bytes() {
		if !digit.is_digit() { return error('invalid auto_compact threshold integer') }
	}
	tokens := strconv.parse_uint(digits, 10, 64) or { return error('invalid auto_compact threshold integer') }
	limit := if negative { u64(9223372036854775808) } else { u64(9223372036854775807) }
	if tokens > limit { return error('auto_compact threshold integer is out of range') }
	if tokens == 0 { return error('auto_compact threshold of 0 is not valid') }
	return AutoCompactThreshold{ kind: if negative { .tokens_remaining } else { .tokens_used }, tokens: tokens }
}

pub fn (settings &AgentSettings) is_enabled(disable_ai bool) bool {
	return settings.enabled && !disable_ai
}

pub fn (settings &AgentSettings) temperature_for_model(model &LanguageModel) ?f32 {
	for ix := settings.model_parameters.len - 1; ix >= 0; ix-- {
		parameter := &settings.model_parameters[ix]
		if provider := parameter.provider {
			if provider != model.provider { continue }
		}
		if name := parameter.model {
			if name != model.id { continue }
		}
		if temperature := parameter.temperature { return temperature }
		return none
	}
	return none
}

pub fn (settings &AgentSettings) sidebar_side() DockSide {
	return settings.threads_sidebar.position
}

pub fn (settings &AgentSettings) set_message_editor_max_lines() int {
	return settings.message_editor_min_lines * 2
}

pub fn (settings &AgentSettings) favorite_model_ids() []string {
	mut result := []string{}
	for selection in settings.favorite_models {
		id := '${selection.provider}/${selection.model}'
		if id !in result { result << id }
	}
	return result
}

pub fn language_model_to_selection(model &LanguageModel, override_selection ?LanguageModelSelection) LanguageModelSelection {
	mut thinking := model.supports_thinking
	mut effort := model.default_effort_level
	mut speed := ?string(none)
	if current := override_selection {
		thinking = current.enable_thinking && model.supports_thinking
		if value := current.effort {
			if value in model.supported_effort_levels { effort = value.clone() }
		}
		if value := current.speed {
			if value in model.supported_speeds { speed = value.clone() }
		}
	}
	return LanguageModelSelection{ provider: model.provider.clone(), model: model.id.clone(), enable_thinking: thinking, effort: effort, speed: speed }
}

pub fn get_layout(store &SettingsStore) WindowLayout {
	user_layout := if user := store.raw_user { read_panel_layout(&user) } else { PanelLayout{} }
	merged := read_panel_layout(&store.merged)
	return WindowLayout{ kind: if merged.is_agent_layout() {
		.agent
	} else if merged.is_editor_layout() {
		.editor
	} else {
		.custom
	}, saved: user_layout }
}

pub fn backfill_editor_layout(store &SettingsStore, host SettingsHost) !Completion {
	mut user := if value := store.raw_user { value.clone() } else { SettingsContent{} }
	user_layout := read_panel_layout(&user)
	layout := editor_panel_layout()
	layout.backfill_to(&user_layout, mut user)
	return host.write(&user)!
}

pub fn set_layout(layout WindowLayout, store &SettingsStore, host SettingsHost) !Completion {
	mut user := if value := store.raw_user { value.clone() } else { SettingsContent{} }
	merged := read_panel_layout(&store.merged)
	if saved := layout.saved {
		saved.write_to(mut user)
	} else if layout.kind == .agent {
		agent_panel_layout().write_diff_to(&merged, mut user)
	} else if layout.kind == .editor {
		editor_panel_layout().write_diff_to(&merged, mut user)
	} else {
		return error('custom window layout requires a saved panel layout')
	}
	return host.write(&user)!
}

pub fn (id &'a AgentProfileId) as_str['a]() &'a string { return id.value.get() }

pub fn (id &AgentProfileId) str() string { return id.value.get().clone() }

pub fn default_profile_id() AgentProfileId { return profile_id('write'.to_owned()) }

pub fn default_sandbox_permissions() SandboxPermissions { return SandboxPermissions{} }

pub fn from_settings(content &SettingsContent) !AgentSettings {
	agent := content.agent or { return error('agent settings are absent from the merged settings schema') }
	mut result := agent.settings.clone()
	result.threads_sidebar.default_width = f32_min(f32_max(result.threads_sidebar.default_width, threads_list_min_width), threads_list_max_width)
	result.max_content_width = if agent.limit_content_width {
		?f32(agent.max_content_width)
	} else {
		none
	}
	result.inline_assistant_use_streaming_tools = agent.inline_assistant_use_streaming_tools or { true }
	threshold := parse_auto_compact_threshold(&agent.auto_compact_threshold) or { AutoCompactThreshold{} }
	result.auto_compact = AutoCompactSettings{ enabled: result.auto_compact.enabled, threshold: threshold }
	if terminal_command_is_blank(&result) { result.terminal_init_command = none }
	result.tool_permissions = compile_tool_permissions(agent.tool_permissions)
	result.sandbox_permissions = compile_sandbox_permissions(agent.sandbox_permissions)
	return result
}

fn f32_min(a f32, b f32) f32 { return if a < b { a } else { b } }

fn f32_max(a f32, b f32) f32 { return if a > b { a } else { b } }

fn terminal_command_is_blank(settings &AgentSettings) bool {
	if command := settings.terminal_init_command { return command.trim_space().len == 0 }
	return false
}
