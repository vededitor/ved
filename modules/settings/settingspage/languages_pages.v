module settingspage

// Source: zed/crates/settings_ui/src/page_data.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Data declarations retain source order, labels, descriptions, paths, scopes and metadata.

// Translated from page_data.rs:3418.
fn languages_file_types_section(_ &PageContext) []SettingsPageItem {
	return [
		section('File Types'),
		setting(SettingItem{
			title:       'File Type Associations'
			description: 'A mapping from languages to files and file extensions that should be treated as that language.'
			field:       SettingField{
				json_path:     'file_type_associations'
				path:          'project.all_languages.file_types'
				source_line:   3425
				unimplemented: true
			}
			files:       user | project
			source_line: 3421
		}),
	]
}

// Translated from page_data.rs:3443.
fn languages_diagnostics_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Diagnostics'),
		setting(SettingItem{
			title:       'Max Severity'
			description: 'Which level to use to filter out diagnostics displayed in the editor.'
			field:       SettingField{
				json_path:   'diagnostics_max_severity'
				path:        'editor.diagnostics_max_severity'
				source_line: 3449
			}
			files:       user
			source_line: 3446
		}),
		setting(SettingItem{
			title:       'Include Warnings'
			description: 'Whether to show warnings or not by default.'
			field:       SettingField{
				json_path:   'diagnostics.include_warnings'
				path:        'diagnostics.include_warnings'
				source_line: 3465
			}
			files:       user
			source_line: 3462
		}),
	]
}

// Translated from page_data.rs:3488.
fn languages_inline_diagnostics_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Inline Diagnostics'),
		setting(SettingItem{
			title:       'Enabled'
			description: 'Whether to show diagnostics inline or not.'
			field:       SettingField{
				json_path:   'diagnostics.inline.enabled'
				path:        'diagnostics.inline.enabled'
				source_line: 3494
			}
			files:       user
			source_line: 3491
		}),
		setting(SettingItem{
			title:       'Update Debounce'
			description: 'The delay in milliseconds to show inline diagnostics after the last diagnostic update.'
			field:       SettingField{
				json_path:   'diagnostics.inline.update_debounce_ms'
				path:        'diagnostics.inline.update_debounce_ms'
				source_line: 3521
			}
			files:       user
			source_line: 3518
		}),
		setting(SettingItem{
			title:       'Padding'
			description: 'The amount of padding between the end of the source line and the start of the inline diagnostic.'
			field:       SettingField{
				json_path:   'diagnostics.inline.padding'
				path:        'diagnostics.inline.padding'
				source_line: 3548
			}
			files:       user
			source_line: 3545
		}),
		setting(SettingItem{
			title:       'Minimum Column'
			description: 'The minimum column at which to display inline diagnostics.'
			field:       SettingField{
				json_path:   'diagnostics.inline.min_column'
				path:        'diagnostics.inline.min_column'
				source_line: 3575
			}
			files:       user
			source_line: 3572
		}),
	]
}

// Translated from page_data.rs:3602.
fn languages_lsp_pull_diagnostics_section(_ &PageContext) []SettingsPageItem {
	return [
		section('LSP Pull Diagnostics'),
		setting(SettingItem{
			title:       'Enabled'
			description: 'Whether to pull for language server-powered diagnostics or not.'
			field:       SettingField{
				json_path:   'diagnostics.lsp_pull_diagnostics.enabled'
				path:        'diagnostics.lsp_pull_diagnostics.enabled'
				source_line: 3608
			}
			files:       user
			source_line: 3605
		}),
		setting(SettingItem{
			title:       'Debounce'
			description: 'Minimum time to wait before pulling diagnostics from the language server(s).'
			field:       SettingField{
				json_path:   'diagnostics.lsp_pull_diagnostics.debounce_ms'
				path:        'diagnostics.lsp_pull_diagnostics.debounce_ms'
				source_line: 3636
			}
			files:       user
			source_line: 3633
		}),
	]
}

// Translated from page_data.rs:3663.
fn languages_lsp_highlights_section(_ &PageContext) []SettingsPageItem {
	return [
		section('LSP Highlights'),
		setting(SettingItem{
			title:       'Debounce'
			description: 'The debounce delay before querying highlights from the language.'
			field:       SettingField{
				json_path:   'lsp_highlight_debounce'
				path:        'editor.lsp_highlight_debounce'
				source_line: 3669
			}
			files:       user
			source_line: 3666
		}),
	]
}

// Translated from page_data.rs:3417.
pub fn languages_and_tools_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << non_editor_language_settings_data(cx)
	items << languages_file_types_section(cx)
	items << languages_diagnostics_section(cx)
	items << languages_inline_diagnostics_section(cx)
	items << languages_lsp_pull_diagnostics_section(cx)
	items << languages_lsp_highlights_section(cx)
	items << languages_languages_list_section(cx)
	return SettingsPage{
		title: 'Languages & Tools'
		items: items
	}
}
