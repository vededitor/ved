// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Generated declarative data; see scripts/emit_settings_services.py.
// Nontrivial field callbacks are translated explicitly in the *_behavior.v files.

// page_data.rs:9105 — general_section
fn ai_general_section(_ &PageContext) []SettingsPageItem {
	return [
		section('General'),
		setting(services_setting_9108()),
		setting(services_setting_9122()),
		setting(services_setting_9147()),
		setting(services_setting_9172()),
		subpage(SubPageLink{
			source_line:    9197
			title:          'LLM Providers'
			page_type:      .other
			description:    'Configure natively-included model providers.'
			json_path:      'llm_providers'
			search_aliases: ['ai', 'amazon', 'anthropic', 'api key', 'azure', 'bedrock', 'chat',
				'claude', 'copilot', 'gemini', 'github', 'google', 'gpt', 'grok', 'llama', 'llm',
				'lm studio', 'mistral', 'ollama', 'openai', 'opencode', 'provider', 'vercel', 'xai']
			in_json:        false
			files:          user
			renderer:       'render_llm_providers_page'
		}),
		subpage(SubPageLink{
			source_line:    9232
			title:          'External Agents'
			page_type:      .other
			description:    'View, add, and remove agents connected through the Agent Client Protocol.'
			json_path:      'agent_servers'
			search_aliases: ['acp', 'agent client protocol', 'amp', 'claude agent', 'claude code',
				'codex', 'copilot cli', 'cursor', 'external agent', 'factory droid', 'github copilot',
				'grok build', 'junie', 'opencode']
			in_json:        false
			files:          user
			renderer:       'render_external_agents_page'
		}),
		subpage(SubPageLink{
			source_line:    9260
			title:          'MCP Servers'
			page_type:      .other
			description:    'View, add, configure, and remove Model Context Protocol servers.'
			json_path:      'context_servers'
			search_aliases: ['context server', 'mcp', 'model context protocol']
			in_json:        false
			files:          user
			renderer:       'render_mcp_servers_page'
		}),
	]
}

// page_data.rs:9275 — agent_configuration_section
fn ai_agent_configuration_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Agent Configuration'),
		subpage(SubPageLink{
			source_line:    9279
			title:          'Skills'
			page_type:      .other
			description:    'View and manage agent skills installed globally or in project worktrees.'
			json_path:      'agent.skills'
			search_aliases: ['agent skill', 'agent skills', 'custom instructions', 'skill', 'skills']
			in_json:        false
			files:          user | project
			renderer:       'render_skills_setup_page'
		}),
		subpage(SubPageLink{
			source_line:    9289
			title:          'Sandbox'
			page_type:      .other
			description:    'Review and change the elevated terminal sandbox permissions that are always allowed without prompting.'
			json_path:      'agent.sandbox_permissions'
			search_aliases: ['allow', 'domain', 'filesystem', 'network', 'sandbox', 'unsandboxed',
				'permissions']
			in_json:        true
			files:          user
			renderer:       'render_sandbox_settings_page'
		}),
		subpage(SubPageLink{
			source_line:    9310
			title:          'Tool Permissions'
			page_type:      .other
			description:    'Set up regex patterns to auto-allow, auto-deny, or always request confirmation, for specific tool inputs.'
			json_path:      'agent.tool_permissions'
			search_aliases: []string{}
			in_json:        true
			files:          user
			renderer:       'render_tool_permissions_setup_page'
		}),
		setting(services_setting_9323()),
		setting(services_setting_9342()),
		setting(services_setting_9365()),
		setting(services_setting_9388()),
		setting(services_setting_9411()),
		setting(services_setting_9430()),
		setting(services_setting_9453()),
		setting(services_setting_9472()),
		setting(services_setting_9495()),
		setting(services_setting_9525()),
		setting(services_setting_9548()),
		setting(services_setting_9571()),
		setting(services_setting_9594()),
		setting(services_setting_9617()),
		setting(services_setting_9636()),
		setting(services_setting_9655()),
		setting(services_setting_9681()),
		setting(services_setting_9708()),
	]
}

// page_data.rs:9743 — edit_prediction_display_sub_section
fn ai_edit_prediction_display_sub_section(_ &PageContext) []SettingsPageItem {
	return [
		setting(services_setting_9744()),
	]
}

// page_data.rs:9104 — ai_page
pub fn ai_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << ai_general_section(cx)
	items << ai_agent_configuration_section(cx)
	items << edit_prediction_language_settings_section(cx)
	items << ai_edit_prediction_display_sub_section(cx)
	return SettingsPage{
		title: 'AI'
		items: items
	}
}

// page_data.rs:9108
fn services_setting_9108() SettingItem {
	return SettingItem{
		source_line: 9108
		title:       'Disable AI'
		description: 'Whether to disable all AI features in Zed.'
		field:       SettingField{
			source_line: 9108
			json_path:   'disable_ai'
			path:        'project.disable_ai'
		}
		files:       user | project
	}
}

// page_data.rs:9122
fn services_setting_9122() SettingItem {
	return SettingItem{
		source_line: 9122
		title:       'Threads Sidebar Position'
		description: 'Which side of the window the Threads Sidebar appears on.'
		field:       SettingField{
			source_line: 9122
			json_path:   'agent.threads_sidebar.position'
			path:        'agent.threads_sidebar.position'
			write_fn:    ai_write_threads_sidebar_position
		}
		files:       user
	}
}

// page_data.rs:9147
fn services_setting_9147() SettingItem {
	return SettingItem{
		source_line: 9147
		title:       'Threads Sidebar Default Width'
		description: 'Default width of the Threads Sidebar. Changing this setting also updates a manually resized sidebar. Double-click the divider to reset to this width.'
		field:       SettingField{
			source_line: 9147
			json_path:   'agent.threads_sidebar.default_width'
			path:        'agent.threads_sidebar.default_width'
			write_fn:    ai_write_threads_sidebar_default_width
		}
		files:       user
	}
}

// page_data.rs:9172
fn services_setting_9172() SettingItem {
	return SettingItem{
		source_line: 9172
		title:       'Threads Sidebar Auto Open'
		description: 'Whether opening a folder in an existing window automatically opens the Threads Sidebar.'
		field:       SettingField{
			source_line: 9172
			json_path:   'agent.threads_sidebar.auto_open'
			path:        'agent.threads_sidebar.auto_open'
			write_fn:    ai_write_threads_sidebar_auto_open
		}
		files:       user
	}
}

// page_data.rs:9323
fn services_setting_9323() SettingItem {
	return SettingItem{
		source_line: 9323
		title:       'Single File Review'
		description: 'When enabled, agent edits will also be displayed in single-file buffers for review.'
		field:       SettingField{
			source_line: 9323
			json_path:   'agent.single_file_review'
			path:        'agent.single_file_review'
		}
		files:       user
	}
}

// page_data.rs:9342
fn services_setting_9342() SettingItem {
	return SettingItem{
		source_line: 9342
		title:       'Enable Feedback'
		description: 'Show voting thumbs up/down icon buttons for feedback on agent edits.'
		field:       SettingField{
			source_line:           9342
			json_path:             'agent.enable_feedback'
			path:                  'agent.enable_feedback'
			organization_override: ai_agent_feedback_organization_override
		}
		files:       user
	}
}

// page_data.rs:9365
fn services_setting_9365() SettingItem {
	return SettingItem{
		source_line: 9365
		title:       'Notify When Agent Waiting'
		description: 'Where to show notifications when the agent has completed its response or needs confirmation before running a tool action.'
		field:       SettingField{
			source_line: 9365
			json_path:   'agent.notify_when_agent_waiting'
			path:        'agent.notify_when_agent_waiting'
		}
		files:       user
	}
}

// page_data.rs:9388
fn services_setting_9388() SettingItem {
	return SettingItem{
		source_line: 9388
		title:       'Play Sound When Agent Done'
		description: 'When to play a sound when the agent has either completed its response, or needs user input.'
		field:       SettingField{
			source_line: 9388
			json_path:   'agent.play_sound_when_agent_done'
			path:        'agent.play_sound_when_agent_done'
		}
		files:       user
	}
}

// page_data.rs:9411
fn services_setting_9411() SettingItem {
	return SettingItem{
		source_line: 9411
		title:       'Prevent Idle Sleep'
		description: 'Whether to keep the system awake while agent threads are running.'
		field:       SettingField{
			source_line: 9411
			json_path:   'agent.prevent_idle_sleep'
			path:        'agent.prevent_idle_sleep'
		}
		files:       user
	}
}

// page_data.rs:9430
fn services_setting_9430() SettingItem {
	return SettingItem{
		source_line: 9430
		title:       'Max Idle Threads'
		description: 'Maximum number of idle agent threads with loadable sessions to keep loaded. When the limit is exceeded, the least recently updated threads are unloaded.'
		field:       SettingField{
			source_line: 9430
			json_path:   'agent.max_idle_retained_threads'
			path:        'agent.max_idle_retained_threads'
		}
		files:       user
	}
}

// page_data.rs:9453
fn services_setting_9453() SettingItem {
	return SettingItem{
		source_line: 9453
		title:       'Expand Edit Card'
		description: 'Whether to have edit cards in the agent panel expanded, showing a Preview of the diff.'
		field:       SettingField{
			source_line: 9453
			json_path:   'agent.expand_edit_card'
			path:        'agent.expand_edit_card'
		}
		files:       user
	}
}

// page_data.rs:9472
fn services_setting_9472() SettingItem {
	return SettingItem{
		source_line: 9472
		title:       'Expand Terminal Card'
		description: 'Whether to have terminal cards in the agent panel expanded, showing the whole command output.'
		field:       SettingField{
			source_line: 9472
			json_path:   'agent.expand_terminal_card'
			path:        'agent.expand_terminal_card'
		}
		files:       user
	}
}

// page_data.rs:9495
fn services_setting_9495() SettingItem {
	return SettingItem{
		source_line: 9495
		title:       'Terminal Thread Init Command'
		description: 'Command to automatically run when Zed creates a Terminal Thread shell in the agent panel. Runs in your configured shell.'
		field:       SettingField{
			source_line: 9495
			json_path:   'agent.terminal_init_command'
			path:        'agent.terminal_init_command'
		}
		metadata:    SettingsFieldMetadata{
			placeholder:                 'e.g. claude'
			display_confirm_button:      true
			display_clear_button:        true
			confirm_on_focus_out:        true
			treat_missing_text_as_empty: true
		}
		files:       user
	}
}

// page_data.rs:9525
fn services_setting_9525() SettingItem {
	return SettingItem{
		source_line: 9525
		title:       'Thinking Display'
		description: "How thinking blocks should be displayed by default. 'Auto' fully expands during streaming, then auto-collapses when done. 'Preview' auto-expands with a height constraint during streaming. 'Always Expanded' shows full content. 'Always Collapsed' keeps them collapsed."
		field:       SettingField{
			source_line: 9525
			json_path:   'agent.thinking_display'
			path:        'agent.thinking_display'
		}
		files:       user
	}
}

// page_data.rs:9548
fn services_setting_9548() SettingItem {
	return SettingItem{
		source_line: 9548
		title:       'Cancel Generation On Terminal Stop'
		description: "Whether clicking the stop button on a running terminal tool should also cancel the agent's generation. Note that this only applies to the stop button, not to ctrl+c inside the terminal."
		field:       SettingField{
			source_line: 9548
			json_path:   'agent.cancel_generation_on_terminal_stop'
			path:        'agent.cancel_generation_on_terminal_stop'
		}
		files:       user
	}
}

// page_data.rs:9571
fn services_setting_9571() SettingItem {
	return SettingItem{
		source_line: 9571
		title:       'Use Modifier To Send'
		description: 'Whether to always use cmd-enter (or ctrl-enter on Linux or Windows) to send messages.'
		field:       SettingField{
			source_line: 9571
			json_path:   'agent.use_modifier_to_send'
			path:        'agent.use_modifier_to_send'
		}
		files:       user
	}
}

// page_data.rs:9594
fn services_setting_9594() SettingItem {
	return SettingItem{
		source_line: 9594
		title:       'Message Editor Min Lines'
		description: 'Minimum number of lines to display in the agent message editor.'
		field:       SettingField{
			source_line: 9594
			json_path:   'agent.message_editor_min_lines'
			path:        'agent.message_editor_min_lines'
		}
		files:       user
	}
}

// page_data.rs:9617
fn services_setting_9617() SettingItem {
	return SettingItem{
		source_line: 9617
		title:       'Show Turn Stats'
		description: 'Whether to show turn statistics like elapsed time during generation and final turn duration.'
		field:       SettingField{
			source_line: 9617
			json_path:   'agent.show_turn_stats'
			path:        'agent.show_turn_stats'
		}
		files:       user
	}
}

// page_data.rs:9636
fn services_setting_9636() SettingItem {
	return SettingItem{
		source_line: 9636
		title:       'Show Merge Conflict Indicator'
		description: 'Whether to show the merge conflict indicator in the status bar that offers to resolve conflicts using the agent.'
		field:       SettingField{
			source_line: 9636
			json_path:   'agent.show_merge_conflict_indicator'
			path:        'agent.show_merge_conflict_indicator'
		}
		files:       user
	}
}

// page_data.rs:9655
fn services_setting_9655() SettingItem {
	return SettingItem{
		source_line: 9655
		title:       'Auto-Generate Thread Titles'
		description: 'Whether to automatically generate a title for Zed Agent threads using the summary model. When disabled, titles are only created when manually requested.'
		field:       SettingField{
			source_line: 9655
			json_path:   'agent.auto_generate_thread_titles'
			path:        'agent.auto_generate_thread_titles'
		}
		files:       user
	}
}

// page_data.rs:9681
fn services_setting_9681() SettingItem {
	return SettingItem{
		source_line: 9681
		title:       'Auto Compact'
		description: "Automatically compact the agent's context when it grows too large, summarizing earlier messages to free up room in the model's context window."
		field:       SettingField{
			source_line: 9681
			json_path:   'agent.auto_compact.enabled'
			path:        'agent.auto_compact.enabled'
		}
		files:       user
	}
}

// page_data.rs:9708
fn services_setting_9708() SettingItem {
	return SettingItem{
		source_line: 9708
		title:       'Auto Compact Threshold'
		description: 'When auto compaction runs. A percentage string like "90%" is measured against the context window. A positive integer is the number of used tokens to compact after. A negative integer is the number of tokens remaining in the context window before compacting.'
		field:       SettingField{
			source_line: 9708
			json_path:   'agent.auto_compact.threshold'
			path:        'agent.auto_compact.threshold'
		}
		metadata:    SettingsFieldMetadata{
			placeholder: '90%'
		}
		files:       user
	}
}

// page_data.rs:9744
fn services_setting_9744() SettingItem {
	return SettingItem{
		source_line: 9744
		title:       'Display Mode'
		description: 'When to show edit predictions previews in buffer. The eager mode displays them inline, while the subtle mode displays them only when holding a modifier key.'
		field:       SettingField{
			source_line: 9744
			json_path:   'edit_prediction.display_mode'
			path:        'project.all_languages.edit_predictions.mode'
		}
		files:       user
	}
}
