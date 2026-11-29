// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Metadata and lens wiring translated from the pinned page_data.rs source.

// page_data.rs:106 — instrumentation.performance_profiler.enabled
fn developer_page_field_106() SettingItem {
	return SettingItem{
		source_line: 106
		title:       'Performance Profiler'
		description: 'Collect timing data for foreground and background executor tasks so they can be inspected via `zed: open performance profiler`. May lead to increased memory usage.'
		field:       SettingField{
			source_line: 106
			json_path:   'instrumentation.performance_profiler.enabled'
			path:        'instrumentation.performance_profiler.enabled'
		}
		files:       user
	}
}

// page_data.rs:142 — accessible_mode
fn general_general_settings_section_field_142() SettingItem {
	return SettingItem{
		source_line: 142
		title:       'Accessible Mode'
		description: "Optimize Zed's interface for assistive technology such as screen readers. When enabled, otherwise-collapsed controls stay expanded and keyboard-reachable."
		field:       SettingField{
			source_line: 142
			json_path:   'accessible_mode'
			path:        'workspace.accessible_mode'
		}
		files:       user
	}
}

// page_data.rs:156 — when_closing_with_no_tabs
fn general_general_settings_section_field_156() SettingItem {
	return SettingItem{
		source_line: 156
		title:       'When Closing With No Tabs'
		description: "What to do when using the 'close active item' action with no tabs."
		field:       SettingField{
			source_line: 156
			json_path:   'when_closing_with_no_tabs'
			path:        'workspace.when_closing_with_no_tabs'
		}
		files:       user
	}
}

// page_data.rs:175 — on_new_window
fn general_general_settings_section_field_175() SettingItem {
	return SettingItem{
		source_line: 175
		title:       'On New Window'
		description: "What to show when opening a new window; Readme opens a project's README when no items are open, leaving the pane empty if none is found."
		field:       SettingField{
			source_line: 175
			json_path:   'on_new_window'
			path:        'workspace.on_new_window'
		}
		files:       user
	}
}

// page_data.rs:189 — on_last_window_closed
fn general_general_settings_section_field_189() SettingItem {
	return SettingItem{
		source_line: 189
		title:       'On Last Window Closed'
		description: 'What to do when the last window is closed.'
		field:       SettingField{
			source_line: 189
			json_path:   'on_last_window_closed'
			path:        'workspace.on_last_window_closed'
		}
		files:       user
	}
}

// page_data.rs:205 — use_system_path_prompts
fn general_general_settings_section_field_205() SettingItem {
	return SettingItem{
		source_line: 205
		title:       'Use System Path Prompts'
		description: "Use native OS dialogs for 'Open' and 'Save As'."
		field:       SettingField{
			source_line: 205
			json_path:   'use_system_path_prompts'
			path:        'workspace.use_system_path_prompts'
		}
		files:       user
	}
}

// page_data.rs:221 — use_system_prompts
fn general_general_settings_section_field_221() SettingItem {
	return SettingItem{
		source_line: 221
		title:       'Use System Prompts'
		description: 'Use native OS dialogs for confirmations.'
		field:       SettingField{
			source_line: 221
			json_path:   'use_system_prompts'
			path:        'workspace.use_system_prompts'
		}
		files:       user
	}
}

// page_data.rs:235 — redact_private_values
fn general_general_settings_section_field_235() SettingItem {
	return SettingItem{
		source_line: 235
		title:       'Redact Private Values'
		description: 'Hide the values of variables in private files.'
		field:       SettingField{
			source_line: 235
			json_path:   'redact_private_values'
			path:        'editor.redact_private_values'
		}
		files:       user
	}
}

// page_data.rs:249 — private_files
fn general_general_settings_section_field_249() SettingItem {
	return SettingItem{
		source_line: 249
		title:       'Private Files'
		description: 'Globs to match against file paths to determine if a file is private.'
		field:       SettingField{
			source_line:   249
			json_path:     'private_files'
			path:          'project.worktree.private_files'
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:268 — cli_default_open_behavior
fn general_general_settings_section_field_268() SettingItem {
	return SettingItem{
		source_line: 268
		title:       'CLI Default Open Behavior'
		description: 'How `zed <path>` opens directories when no flag is specified.'
		field:       SettingField{
			source_line: 268
			json_path:   'cli_default_open_behavior'
			path:        'workspace.cli_default_open_behavior'
		}
		metadata:    SettingsFieldMetadata{ should_do_titlecase: false }
		files:       user
	}
}

// page_data.rs:290 — reveal_if_open
fn general_general_settings_section_field_290() SettingItem {
	return SettingItem{
		source_line: 290
		title:       'Reveal If Open'
		description: 'when enabled, zed will prefer already-open buffers.'
		field:       SettingField{
			source_line: 290
			json_path:   'reveal_if_open'
			path:        'workspace.reveal_if_open'
		}
		files:       user
	}
}

// page_data.rs:304 — default_open_behavior
fn general_general_settings_section_field_304() SettingItem {
	return SettingItem{
		source_line: 304
		title:       'Default Open Behavior'
		description: 'How projects open from the UI by default.'
		field:       SettingField{
			source_line: 304
			json_path:   'default_open_behavior'
			path:        'workspace.default_open_behavior'
		}
		metadata:    SettingsFieldMetadata{ should_do_titlecase: false }
		files:       user
	}
}

// page_data.rs:328 — session.trust_all_projects
fn general_security_section_field_328() SettingItem {
	return SettingItem{
		source_line: 328
		title:       'Trust All Projects By Default'
		description: 'When opening Zed, avoid Restricted Mode by auto-trusting all projects, enabling use of all features without having to give permission to each new project.'
		field:       SettingField{
			source_line: 328
			json_path:   'session.trust_all_projects'
			path:        'session.trust_all_worktrees'
		}
		files:       user
	}
}

// page_data.rs:356 — session.restore_unsaved_buffers
fn general_workspace_restoration_section_field_356() SettingItem {
	return SettingItem{
		source_line: 356
		title:       'Restore Unsaved Buffers'
		description: 'Whether or not to restore unsaved buffers on restart.'
		field:       SettingField{
			source_line: 356
			json_path:   'session.restore_unsaved_buffers'
			path:        'session.restore_unsaved_buffers'
		}
		files:       user
	}
}

// page_data.rs:378 — restore_on_startup
fn general_workspace_restoration_section_field_378() SettingItem {
	return SettingItem{
		source_line: 378
		title:       'Restore On Startup'
		description: 'What to restore from the previous session when opening Zed.'
		field:       SettingField{
			source_line: 378
			json_path:   'restore_on_startup'
			path:        'workspace.restore_on_startup'
		}
		files:       user
	}
}

// page_data.rs:398 — preview_channel_settings
fn general_scoped_settings_section_field_398() SettingItem {
	return SettingItem{
		source_line: 398
		title:       'Preview Channel'
		description: 'Which settings should be activated only in Preview build of Zed.'
		field:       SettingField{
			source_line:   398
			json_path:     'preview_channel_settings'
			pick_fn:       general_entire_settings_pick
			write_fn:      general_scoped_settings_write
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:413 — settings_profiles
fn general_scoped_settings_section_field_413() SettingItem {
	return SettingItem{
		source_line: 413
		title:       'Settings Profiles'
		description: 'Any number of settings profiles that are temporarily applied on top of your existing user settings.'
		field:       SettingField{
			source_line:   413
			json_path:     'settings_profiles'
			pick_fn:       general_entire_settings_pick
			write_fn:      general_scoped_settings_write
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:434 — telemetry.diagnostics
fn general_privacy_section_field_434() SettingItem {
	return SettingItem{
		source_line: 434
		title:       'Telemetry Diagnostics'
		description: 'Send debug information like crash reports.'
		field:       SettingField{
			source_line: 434
			json_path:   'telemetry.diagnostics'
			path:        'telemetry.diagnostics'
		}
		files:       user
	}
}

// page_data.rs:456 — telemetry.metrics
fn general_privacy_section_field_456() SettingItem {
	return SettingItem{
		source_line: 456
		title:       'Telemetry Metrics'
		description: "Send anonymized usage data like what languages you're using Zed with."
		field:       SettingField{
			source_line: 456
			json_path:   'telemetry.metrics'
			path:        'telemetry.metrics'
		}
		files:       user
	}
}

// page_data.rs:475 — telemetry.anthropic_retention
fn general_privacy_section_field_475() SettingItem {
	return SettingItem{
		source_line: 475
		title:       'Anthropic Data Retention'
		description: 'Allow sending requests to Anthropic models that cannot be offered with Zero Data Retention.'
		field:       SettingField{
			source_line: 475
			json_path:   'telemetry.anthropic_retention'
			path:        'telemetry.anthropic_retention'
		}
		files:       user
	}
}

// page_data.rs:503 — auto_update
fn general_auto_update_section_field_503() SettingItem {
	return SettingItem{
		source_line: 503
		title:       'Auto Update'
		description: 'Whether or not to automatically check for updates.'
		field:       SettingField{
			source_line: 503
			json_path:   'auto_update'
			path:        'auto_update'
		}
		files:       user
	}
}

// page_data.rs:523 — suggest_extensions
fn general_extensions_section_field_523() SettingItem {
	return SettingItem{
		source_line: 523
		title:       'Suggest Extensions'
		description: 'Whether to suggest installing extensions based on the files you open.'
		field:       SettingField{
			source_line:   523
			json_path:     'suggest_extensions'
			path:          'extension.suggest_extensions'
			write_fn:      general_suggest_extensions_write
			default_value: sv_bool(true)
		}
		files:       user
	}
}

// page_data.rs:1720 — base_keymap
fn keymap_base_keymap_section_field_1720() SettingItem {
	return SettingItem{
		source_line: 1720
		title:       'Base Keymap'
		description: 'The name of a base set of key bindings to use.'
		field:       SettingField{
			source_line: 1720
			json_path:   'base_keymap'
			path:        'base_keymap'
		}
		metadata:    SettingsFieldMetadata{ should_do_titlecase: false }
		files:       user
	}
}

// page_data.rs:1743 — vim_mode
fn keymap_modal_editing_section_field_1743() SettingItem {
	return SettingItem{
		source_line: 1743
		title:       'Vim Mode'
		description: 'Enable Vim mode and key bindings.'
		field:       SettingField{
			source_line: 1743
			json_path:   'vim_mode'
			path:        'vim_mode'
			write_fn:    write_vim_mode
		}
		files:       user
	}
}

// page_data.rs:1755 — helix_mode
fn keymap_modal_editing_section_field_1755() SettingItem {
	return SettingItem{
		source_line: 1755
		title:       'Helix Mode'
		description: 'Enable Helix mode and key bindings.'
		field:       SettingField{
			source_line: 1755
			json_path:   'helix_mode'
			path:        'helix_mode'
			write_fn:    write_helix_mode
		}
		files:       user
	}
}

// page_data.rs:139
fn general_general_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('General Settings'),
		setting(general_general_settings_section_field_142()),
		setting(general_general_settings_section_field_156()),
		setting(general_general_settings_section_field_175()),
		setting(general_general_settings_section_field_189()),
		setting(general_general_settings_section_field_205()),
		setting(general_general_settings_section_field_221()),
		setting(general_general_settings_section_field_235()),
		setting(general_general_settings_section_field_249()),
		setting(general_general_settings_section_field_268()),
		setting(general_general_settings_section_field_290()),
		setting(general_general_settings_section_field_304()),
	]
}

// page_data.rs:325
fn general_security_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Security'),
		setting(general_security_section_field_328()),
	]
}

// page_data.rs:353
fn general_workspace_restoration_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Workspace Restoration'),
		setting(general_workspace_restoration_section_field_356()),
		setting(general_workspace_restoration_section_field_378()),
	]
}

// page_data.rs:395
fn general_scoped_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Scoped Settings'),
		setting(general_scoped_settings_section_field_398()),
		setting(general_scoped_settings_section_field_413()),
	]
}

// page_data.rs:431
fn general_privacy_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Privacy'),
		setting(general_privacy_section_field_434()),
		setting(general_privacy_section_field_456()),
		setting(general_privacy_section_field_475()),
	]
}

// page_data.rs:500
fn general_auto_update_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Auto Update'),
		setting(general_auto_update_section_field_503()),
	]
}

// page_data.rs:520
fn general_extensions_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Extensions'),
		setting(general_extensions_section_field_523()),
	]
}

// page_data.rs:1692
fn keymap_keybindings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Keybindings'),
		action(ActionLink{ source_line: 1695, title: 'Edit Keybindings', description: 'Customize keybindings in the keymap editor.', button_text: 'Open Keymap', files: user, handler: general_open_keymap }),
	]
}

// page_data.rs:1717
fn keymap_base_keymap_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Base Keymap'),
		setting(keymap_base_keymap_section_field_1720()),
	]
}

// page_data.rs:1740
fn keymap_modal_editing_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Modal Editing'),
		setting(keymap_modal_editing_section_field_1743()),
		setting(keymap_modal_editing_section_field_1755()),
	]
}
