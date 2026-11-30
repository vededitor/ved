// SPDX-License-Identifier: GPL-3.0-or-later
module migrator

// Preserve the source order, including deliberately nonchronological dates.
pub fn keymap_migrations() MigrationPlan {
	return MigrationPlan{
		values: [
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_01_29', member_name: 'KEYMAP_PATTERNS', query_name: 'KEYMAP_QUERY_2025_01_29' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_01_30', member_name: 'KEYMAP_PATTERNS', query_name: 'KEYMAP_QUERY_2025_01_30' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_03_03', member_name: 'KEYMAP_PATTERNS', query_name: 'KEYMAP_QUERY_2025_03_03' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_03_06', member_name: 'KEYMAP_PATTERNS', query_name: 'KEYMAP_QUERY_2025_03_06' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_04_15', member_name: 'KEYMAP_PATTERNS', query_name: 'KEYMAP_QUERY_2025_04_15' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_12_08', member_name: 'KEYMAP_PATTERNS', query_name: 'KEYMAP_QUERY_2025_12_08' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2026_03_23', member_name: 'KEYMAP_PATTERNS', query_name: 'KEYMAP_QUERY_2026_03_23' },
		]
	}
}

pub fn settings_migrations() MigrationPlan {
	return MigrationPlan{
		values: [
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_01_02', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_01_02' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_01_29', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_01_29' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_01_30', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_01_30' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_03_29', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_03_29' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_04_15', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_04_15' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_04_21', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_04_21' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_04_23', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_04_23' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_05_05', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_05_05' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_05_08', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_05_08' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_06_25', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_06_25' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_06_27', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_06_27' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_07_08', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_07_08' },
			MigrationType{ kind: .json, module_name: 'm_2025_10_01', member_name: 'flatten_code_actions_formatters', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2025_10_02', member_name: 'remove_formatters_on_save', query_name: '' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_10_03', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_10_03' },
			MigrationType{ kind: .json, module_name: 'm_2025_10_16', member_name: 'restore_code_actions_on_format', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2025_10_17', member_name: 'make_file_finder_include_ignored_an_enum', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2025_10_21', member_name: 'make_relative_line_numbers_an_enum', query_name: '' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_11_12', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_11_12' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_12_01', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_12_01' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_11_20', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_11_20' },
			MigrationType{ kind: .json, module_name: 'm_2025_11_25', member_name: 'remove_context_server_source', query_name: '' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2025_12_15', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2025_12_15' },
			MigrationType{ kind: .json, module_name: 'm_2025_01_27', member_name: 'make_auto_indent_an_enum', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_02_02', member_name: 'move_edit_prediction_provider_to_edit_predictions', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_02_03', member_name: 'migrate_experimental_sweep_mercury', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_02_04', member_name: 'migrate_tool_permission_defaults', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_02_25', member_name: 'migrate_builtin_agent_servers_to_registry', query_name: '' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2026_03_16', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2026_03_16' },
			MigrationType{ kind: .json, module_name: 'm_2026_03_30', member_name: 'make_play_sound_when_agent_done_an_enum', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_04_01', member_name: 'restructure_profiles_with_settings_key', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_04_10', member_name: 'rename_web_search_to_search_web', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_04_17', member_name: 'promote_show_branch_icon_true_to_show_branch_status_icon', query_name: '' },
			MigrationType{ kind: .tree_sitter, module_name: 'm_2026_05_04', member_name: 'SETTINGS_PATTERNS', query_name: 'SETTINGS_QUERY_2026_05_04' },
			MigrationType{ kind: .json, module_name: 'm_2026_08_17', member_name: 'make_git_gutter_width_an_enum', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_08_26', member_name: 'rename_folder_icons_to_folder_indicator', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_08_30', member_name: 'nest_markdown_preview_settings', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_09_16', member_name: 'nest_agent_threads_sidebar_settings', query_name: '' },
			MigrationType{ kind: .json, module_name: 'm_2026_09_29', member_name: 'move_copilot_enterprise_uri', query_name: '' },
		]
	}
}

// The define_query! expansion joins pattern query text without a separator.
pub fn query_definitions() QueryDefinitions {
	return QueryDefinitions{
		values: [
			QueryDefinition{ name: 'KEYMAP_QUERY_2025_01_29', module_name: 'm_2025_01_29', member_name: 'KEYMAP_PATTERNS' },
			QueryDefinition{ name: 'KEYMAP_QUERY_2025_01_30', module_name: 'm_2025_01_30', member_name: 'KEYMAP_PATTERNS' },
			QueryDefinition{ name: 'KEYMAP_QUERY_2025_03_03', module_name: 'm_2025_03_03', member_name: 'KEYMAP_PATTERNS' },
			QueryDefinition{ name: 'KEYMAP_QUERY_2025_03_06', module_name: 'm_2025_03_06', member_name: 'KEYMAP_PATTERNS' },
			QueryDefinition{ name: 'KEYMAP_QUERY_2025_04_15', module_name: 'm_2025_04_15', member_name: 'KEYMAP_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_01_02', module_name: 'm_2025_01_02', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_01_29', module_name: 'm_2025_01_29', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_01_30', module_name: 'm_2025_01_30', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_03_29', module_name: 'm_2025_03_29', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_04_15', module_name: 'm_2025_04_15', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_04_21', module_name: 'm_2025_04_21', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_04_23', module_name: 'm_2025_04_23', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_05_05', module_name: 'm_2025_05_05', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_05_08', module_name: 'm_2025_05_08', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_06_25', module_name: 'm_2025_06_25', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_06_27', module_name: 'm_2025_06_27', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_07_08', module_name: 'm_2025_07_08', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_10_03', module_name: 'm_2025_10_03', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_11_12', module_name: 'm_2025_11_12', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_12_01', module_name: 'm_2025_12_01', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_11_20', module_name: 'm_2025_11_20', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'KEYMAP_QUERY_2025_12_08', module_name: 'm_2025_12_08', member_name: 'KEYMAP_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2025_12_15', module_name: 'm_2025_12_15', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2026_03_16', module_name: 'm_2026_03_16', member_name: 'SETTINGS_PATTERNS' },
			QueryDefinition{ name: 'KEYMAP_QUERY_2026_03_23', module_name: 'm_2026_03_23', member_name: 'KEYMAP_PATTERNS' },
			QueryDefinition{ name: 'SETTINGS_QUERY_2026_05_04', module_name: 'm_2026_05_04', member_name: 'SETTINGS_PATTERNS' },
		]
	}
}
