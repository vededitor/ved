// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Generated declarative data; see scripts/emit_settings_services.py.
// Nontrivial field callbacks are translated explicitly in the *_behavior.v files.

// page_data.rs:8224 — git_integration_section
fn version_control_git_integration_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Git Integration'),
		setting(services_setting_8227()),
		dynamic(DynamicItem{
			source_line:       8241
			discriminant:      services_setting_8242()
			pick_discriminant: version_control_git_integration_discriminant
			fields:            [
				[]SettingItem{},
				[services_setting_8282(), services_setting_8309()],
			]
		}),
		dynamic(DynamicItem{
			source_line:       8339
			discriminant:      services_setting_8340()
			pick_discriminant: version_control_auto_fetch_discriminant
			fields:            [
				[]SettingItem{},
				[services_setting_8380()],
			]
		}),
	]
}

// page_data.rs:8412 — git_gutter_section
fn version_control_git_gutter_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Git Gutter'),
		setting(services_setting_8415()),
		setting(services_setting_8430()),
	]
}

// page_data.rs:8449 — inline_git_blame_section
fn version_control_inline_git_blame_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Inline Git Blame'),
		setting(services_setting_8452()),
		dynamic(DynamicItem{
			source_line:       8479
			discriminant:      services_setting_8480()
			pick_discriminant: version_control_inline_blame_discriminant
			fields:            [
				[]SettingItem{},
				[services_setting_8520()],
			]
		}),
		setting(services_setting_8549()),
		setting(services_setting_8576()),
		setting(services_setting_8603()),
		setting(services_setting_8630()),
	]
}

// page_data.rs:8660 — git_blame_view_section
fn version_control_git_blame_view_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Git Blame View'),
		setting(services_setting_8663()),
		setting(services_setting_8682()),
	]
}

// page_data.rs:8712 — branch_picker_section
fn version_control_branch_picker_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Branch Picker'),
		setting(services_setting_8715()),
		setting(services_setting_8742()),
	]
}

// page_data.rs:8772 — stash_picker_section
fn version_control_stash_picker_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Stash Picker'),
		setting(services_setting_8775()),
	]
}

// page_data.rs:8805 — git_graph_section
fn version_control_git_graph_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Git Graph'),
		setting(services_setting_8808()),
	]
}

// page_data.rs:8825 — git_hunks_section
fn version_control_git_hunks_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Git Hunks'),
		setting(services_setting_8828()),
		setting(services_setting_8842()),
		setting(services_setting_8856()),
		setting(services_setting_8870()),
	]
}

// page_data.rs:8896 — commit_view_section
fn version_control_commit_view_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Git Commit View'),
		setting(services_setting_8899()),
		setting(services_setting_8926()),
		setting(services_setting_8953()),
	]
}

// page_data.rs:8223 — version_control_page
pub fn version_control_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << version_control_git_integration_section(cx)
	items << version_control_git_gutter_section(cx)
	items << version_control_inline_git_blame_section(cx)
	items << version_control_git_blame_view_section(cx)
	items << version_control_branch_picker_section(cx)
	items << version_control_stash_picker_section(cx)
	items << version_control_commit_view_section(cx)
	items << version_control_git_graph_section(cx)
	items << version_control_git_hunks_section(cx)
	return SettingsPage{
		title: 'Version Control'
		items: items
	}
}

// page_data.rs:8227
fn services_setting_8227() SettingItem {
	return SettingItem{
		source_line: 8227
		title:       'Date Format'
		description: 'Format absolute dates using locale, iso (YYYY-MM-DD HH:MM), or a strftime format such as %Y-%m-%d %H:%M.'
		field:       SettingField{
			source_line: 8227
			json_path:   'git.date_format'
			path:        'git.date_format'
		}
		files:       user
	}
}

// page_data.rs:8242
fn services_setting_8242() SettingItem {
	return SettingItem{
		source_line: 8242
		title:       'Disable Git Integration'
		description: 'Disable all Git integration features in Zed.'
		field:       SettingField{
			source_line: 8242
			json_path:   'git.disable_git'
			path:        'git.enabled.disable_git'
			value_type:  'bool'
		}
		files:       user
	}
}

// page_data.rs:8282
fn services_setting_8282() SettingItem {
	return SettingItem{
		source_line: 8282
		title:       'Enable Git Status'
		description: 'Show Git status information in the editor.'
		field:       SettingField{
			source_line: 8282
			json_path:   'git.enable_status'
			path:        'git.enabled.enable_status'
			value_type:  'bool'
		}
		files:       user
	}
}

// page_data.rs:8309
fn services_setting_8309() SettingItem {
	return SettingItem{
		source_line: 8309
		title:       'Enable Git Diff'
		description: 'Show Git diff information in the editor.'
		field:       SettingField{
			source_line: 8309
			json_path:   'git.enable_diff'
			path:        'git.enabled.enable_diff'
			value_type:  'bool'
		}
		files:       user
	}
}

// page_data.rs:8340
fn services_setting_8340() SettingItem {
	return SettingItem{
		source_line: 8340
		title:       'Auto Fetch'
		description: "Automatically fetch the default branch's remote and the current branch's upstream remote."
		field:       SettingField{
			source_line: 8340
			json_path:   'git.auto_fetch.enabled'
			path:        'git.auto_fetch.enabled'
			value_type:  'bool'
		}
		files:       user
	}
}

// page_data.rs:8380
fn services_setting_8380() SettingItem {
	return SettingItem{
		source_line: 8380
		title:       'Auto Fetch Interval'
		description: 'How long to wait between automatic fetches, in seconds. (min: 15)'
		field:       SettingField{
			source_line: 8380
			json_path:   'git.auto_fetch.interval_secs'
			path:        'git.auto_fetch.interval_secs'
			value_type:  'u64'
		}
		files:       user
	}
}

// page_data.rs:8415
fn services_setting_8415() SettingItem {
	return SettingItem{
		source_line: 8415
		title:       'Visibility'
		description: "Control whether Git status is shown in the editor's gutter."
		field:       SettingField{
			source_line: 8415
			json_path:   'git.git_gutter'
			path:        'git.git_gutter'
		}
		files:       user
	}
}

// page_data.rs:8430
fn services_setting_8430() SettingItem {
	return SettingItem{
		source_line: 8430
		title:       'Debounce'
		description: 'Debounce threshold in milliseconds after which changes are reflected in the Git gutter.'
		field:       SettingField{
			source_line: 8430
			json_path:   'git.gutter_debounce'
			path:        'git.gutter_debounce'
		}
		files:       user
	}
}

// page_data.rs:8452
fn services_setting_8452() SettingItem {
	return SettingItem{
		source_line: 8452
		title:       'Date Style'
		description: 'Show relative or absolute dates inline and in the status bar.'
		field:       SettingField{
			source_line: 8452
			json_path:   'git.inline_blame.date_style'
			path:        'git.inline_blame.date_style'
		}
		files:       user
	}
}

// page_data.rs:8480
fn services_setting_8480() SettingItem {
	return SettingItem{
		source_line: 8480
		title:       'Enabled'
		description: 'Whether or not to show Git blame data for the currently focused line.'
		field:       SettingField{
			source_line: 8480
			json_path:   'git.inline_blame.enabled'
			path:        'git.inline_blame.enabled'
		}
		files:       user
	}
}

// page_data.rs:8520
fn services_setting_8520() SettingItem {
	return SettingItem{
		source_line: 8520
		title:       'Location'
		description: 'Where to render Git blame when it is enabled.'
		field:       SettingField{
			source_line: 8520
			json_path:   'git.inline_blame.location'
			path:        'git.inline_blame.location'
		}
		files:       user
	}
}

// page_data.rs:8549
fn services_setting_8549() SettingItem {
	return SettingItem{
		source_line: 8549
		title:       'Delay'
		description: 'The delay after which the inline blame information is shown.'
		field:       SettingField{
			source_line: 8549
			json_path:   'git.inline_blame.delay_ms'
			path:        'git.inline_blame.delay_ms'
		}
		files:       user
	}
}

// page_data.rs:8576
fn services_setting_8576() SettingItem {
	return SettingItem{
		source_line: 8576
		title:       'Padding'
		description: 'Padding between the end of the source line and the start of the inline blame in columns.'
		field:       SettingField{
			source_line: 8576
			json_path:   'git.inline_blame.padding'
			path:        'git.inline_blame.padding'
		}
		files:       user
	}
}

// page_data.rs:8603
fn services_setting_8603() SettingItem {
	return SettingItem{
		source_line: 8603
		title:       'Minimum Column'
		description: 'The minimum column number at which to show the inline blame information.'
		field:       SettingField{
			source_line: 8603
			json_path:   'git.inline_blame.min_column'
			path:        'git.inline_blame.min_column'
		}
		files:       user
	}
}

// page_data.rs:8630
fn services_setting_8630() SettingItem {
	return SettingItem{
		source_line: 8630
		title:       'Show Commit Summary'
		description: 'Show commit summary as part of the inline blame.'
		field:       SettingField{
			source_line: 8630
			json_path:   'git.inline_blame.show_commit_summary'
			path:        'git.inline_blame.show_commit_summary'
		}
		files:       user
	}
}

// page_data.rs:8663
fn services_setting_8663() SettingItem {
	return SettingItem{
		source_line: 8663
		title:       'Date Style'
		description: 'Show relative or absolute dates in the blame gutter.'
		field:       SettingField{
			source_line: 8663
			json_path:   'git.blame.date_style'
			path:        'git.blame.date_style'
		}
		files:       user
	}
}

// page_data.rs:8682
fn services_setting_8682() SettingItem {
	return SettingItem{
		source_line: 8682
		title:       'Show Avatar'
		description: 'Show the avatar of the author of the commit.'
		field:       SettingField{
			source_line: 8682
			json_path:   'git.blame.show_avatar'
			path:        'git.blame.show_avatar'
		}
		files:       user
	}
}

// page_data.rs:8715
fn services_setting_8715() SettingItem {
	return SettingItem{
		source_line: 8715
		title:       'Date Style'
		description: 'Show relative or absolute dates in the branch picker.'
		field:       SettingField{
			source_line: 8715
			json_path:   'git.branch_picker.date_style'
			path:        'git.branch_picker.date_style'
		}
		files:       user
	}
}

// page_data.rs:8742
fn services_setting_8742() SettingItem {
	return SettingItem{
		source_line: 8742
		title:       'Show Author Name'
		description: 'Show author name as part of the commit information in branch picker.'
		field:       SettingField{
			source_line: 8742
			json_path:   'git.branch_picker.show_author_name'
			path:        'git.branch_picker.show_author_name'
		}
		files:       user
	}
}

// page_data.rs:8775
fn services_setting_8775() SettingItem {
	return SettingItem{
		source_line: 8775
		title:       'Date Style'
		description: 'Show relative or absolute dates in the stash picker.'
		field:       SettingField{
			source_line: 8775
			json_path:   'git.stash_picker.date_style'
			path:        'git.stash_picker.date_style'
		}
		files:       user
	}
}

// page_data.rs:8808
fn services_setting_8808() SettingItem {
	return SettingItem{
		source_line: 8808
		title:       'Date Style'
		description: 'Show relative or absolute dates in graph rows.'
		field:       SettingField{
			source_line: 8808
			json_path:   'git_graph.date_style'
			path:        'git_graph.date_style'
		}
		files:       user
	}
}

// page_data.rs:8828
fn services_setting_8828() SettingItem {
	return SettingItem{
		source_line: 8828
		title:       'Hunk Style'
		description: 'How Git hunks are displayed visually in the editor.'
		field:       SettingField{
			source_line: 8828
			json_path:   'git.hunk_style'
			path:        'git.hunk_style'
		}
		files:       user
	}
}

// page_data.rs:8842
fn services_setting_8842() SettingItem {
	return SettingItem{
		source_line: 8842
		title:       'Diff Base'
		description: 'Whether git features show changes relative to HEAD (uncommitted changes) or to the default branch (all changes on the current branch).'
		field:       SettingField{
			source_line: 8842
			json_path:   'git.diff_base'
			path:        'git.diff_base'
		}
		files:       user
	}
}

// page_data.rs:8856
fn services_setting_8856() SettingItem {
	return SettingItem{
		source_line: 8856
		title:       'Path Style'
		description: 'Should the name or path be displayed first in the git view.'
		field:       SettingField{
			source_line: 8856
			json_path:   'git.path_style'
			path:        'git.path_style'
		}
		files:       user
	}
}

// page_data.rs:8870
fn services_setting_8870() SettingItem {
	return SettingItem{
		source_line: 8870
		title:       'Show Stage/Restore Buttons'
		description: 'Whether to show the stage and restore buttons on diff hunks.'
		field:       SettingField{
			source_line: 8870
			json_path:   'git.show_stage_restore_buttons'
			path:        'git.show_stage_restore_buttons'
		}
		files:       user
	}
}

// page_data.rs:8899
fn services_setting_8899() SettingItem {
	return SettingItem{
		source_line: 8899
		title:       'Expand Description by Default'
		description: 'Whether newly opened commit views show the full commit description.'
		field:       SettingField{
			source_line: 8899
			json_path:   'git.commit_view.expand_description'
			path:        'git.commit_view.expand_description'
		}
		files:       user
	}
}

// page_data.rs:8926
fn services_setting_8926() SettingItem {
	return SettingItem{
		source_line: 8926
		title:       'Expand Files by Default'
		description: 'Whether newly opened commit views expand every changed file.'
		field:       SettingField{
			source_line: 8926
			json_path:   'git.commit_view.expand_files'
			path:        'git.commit_view.expand_files'
		}
		files:       user
	}
}

// page_data.rs:8953
fn services_setting_8953() SettingItem {
	return SettingItem{
		source_line: 8953
		title:       'Show Full File by Default'
		description: 'Whether newly opened file diffs show the full file instead of changes only.'
		field:       SettingField{
			source_line: 8953
			json_path:   'git.file_diff.show_full_file'
			path:        'git.file_diff.show_full_file'
		}
		files:       user
	}
}
