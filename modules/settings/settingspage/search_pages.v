module settingspage

// Source: zed/crates/settings_ui/src/page_data.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Data declarations retain source order, labels, descriptions, paths, scopes and metadata.

// Translated from page_data.rs:3735.
fn search_search_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Search'),
		setting(SettingItem{
			title:       'Whole Word'
			description: 'Search for whole words by default.'
			field:       SettingField{
				json_path:   'search.whole_word'
				path:        'editor.search.whole_word'
				source_line: 3741
			}
			files:       user
			source_line: 3738
		}),
		setting(SettingItem{
			title:       'Case Sensitive'
			description: 'Search case-sensitively by default.'
			field:       SettingField{
				json_path:   'search.case_sensitive'
				path:        'editor.search.case_sensitive'
				source_line: 3761
			}
			files:       user
			source_line: 3758
		}),
		setting(SettingItem{
			title:       'Use Smartcase Search'
			description: 'Whether to automatically enable case-sensitive search based on the search query.'
			field:       SettingField{
				json_path:   'use_smartcase_search'
				path:        'editor.use_smartcase_search'
				source_line: 3786
			}
			files:       user
			source_line: 3783
		}),
		setting(SettingItem{
			title:       'Include Ignored'
			description: 'Include ignored files in search results by default.'
			field:       SettingField{
				json_path:   'search.include_ignored'
				path:        'editor.search.include_ignored'
				source_line: 3800
			}
			files:       user
			source_line: 3797
		}),
		setting(SettingItem{
			title:       'Regex'
			description: 'Use regex search by default.'
			field:       SettingField{
				json_path:   'search.regex'
				path:        'editor.search.regex'
				source_line: 3825
			}
			files:       user
			source_line: 3822
		}),
		setting(SettingItem{
			title:       'Search Wrap'
			description: 'Whether the editor search results will loop.'
			field:       SettingField{
				json_path:   'search_wrap'
				path:        'editor.search_wrap'
				source_line: 3841
			}
			files:       user
			source_line: 3838
		}),
		setting(SettingItem{
			title:       'Center on Match'
			description: 'Whether to center the current match in the editor'
			field:       SettingField{
				json_path:   'editor.search.center_on_match'
				path:        'editor.search.center_on_match'
				source_line: 3855
			}
			files:       user
			source_line: 3852
		}),
		setting(SettingItem{
			title:       'Search on Type'
			description: 'Start searching as you type in project search, without pressing Enter.'
			field:       SettingField{
				json_path:   'editor.search.search_on_type'
				path:        'editor.search.search_on_type'
				source_line: 3879
			}
			files:       user
			source_line: 3876
		}),
		setting(SettingItem{
			title:       'Seed Search Query From Cursor'
			description: "When to populate a new search's query based on the text under the cursor."
			field:       SettingField{
				json_path:   'seed_search_query_from_cursor'
				path:        'editor.seed_search_query_from_cursor'
				source_line: 3903
			}
			files:       user
			source_line: 3900
		}),
	]
}

// Translated from page_data.rs:3922.
fn search_command_palette_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Command Palette'),
		setting(SettingItem{
			title:       'Use Command History'
			description: 'Whether to use command history ranking for sorting in the command palette.'
			field:       SettingField{
				json_path:   'command_palette.use_command_history'
				path:        'command_palette.use_command_history'
				source_line: 3928
			}
			files:       user
			source_line: 3925
		}),
	]
}

// Translated from page_data.rs:3951.
fn search_file_finder_section(_ &PageContext) []SettingsPageItem {
	return [
		section('File Finder'),
		setting(SettingItem{
			title:       'Include Ignored in Search'
			description: 'Use gitignored files when searching.'
			field:       SettingField{
				json_path:   'file_finder.include_ignored'
				path:        'file_finder.include_ignored'
				source_line: 3958
			}
			files:       user
			source_line: 3955
		}),
		setting(SettingItem{
			title:       'File Icons'
			description: 'Show file icons in the file finder.'
			field:       SettingField{
				json_path:   'file_finder.file_icons'
				path:        'file_finder.file_icons'
				source_line: 3981
			}
			files:       user
			source_line: 3978
		}),
		setting(SettingItem{
			title:       'Skip Focus For Active In Search'
			description: 'Whether the file finder should skip focus for the active file in search results.'
			field:       SettingField{
				json_path:   'file_finder.skip_focus_for_active_in_search'
				path:        'file_finder.skip_focus_for_active_in_search'
				source_line: 4000
			}
			files:       user
			source_line: 3997
		}),
		setting(SettingItem{
			title:       'Prefill Query From Selection'
			description: "Whether to pre-fill the file finder's query with the text selected in the focused item (e.g. an editor or a terminal)."
			field:       SettingField{
				json_path:   'file_finder.prefill_query_from_selection'
				path:        'file_finder.prefill_query_from_selection'
				source_line: 4023
			}
			files:       user
			source_line: 4020
		}),
	]
}

// Translated from page_data.rs:4046.
fn search_file_scan_section(_ &PageContext) []SettingsPageItem {
	return [
		section('File Scan'),
		setting(SettingItem{
			title:       'File Scan Exclusions'
			description: 'Files or globs of files that will be excluded by Zed entirely. They will be skipped during file scans, file searches, and not be displayed in the project file tree. Takes precedence over "File Scan Inclusions"'
			field:       SettingField{
				json_path:     'file_scan_exclusions'
				path:          'project.worktree.file_scan_exclusions'
				source_line:   4053
				unimplemented: true
			}
			files:       user
			source_line: 4049
		}),
		setting(SettingItem{
			title:       'File Scan Inclusions'
			description: 'Files or globs of files that will be included by Zed, even when ignored by git. This is useful for files that are not tracked by git, but are still important to your project. Note that globs that are overly broad can slow down Zed\'s file scanning. "File Scan Exclusions" takes precedence over these inclusions'
			field:       SettingField{
				json_path:     'file_scan_inclusions'
				path:          'project.worktree.file_scan_inclusions'
				source_line:   4076
				unimplemented: true
			}
			files:       user
			source_line: 4072
		}),
		setting(SettingItem{
			title:       'File Scan Depth'
			description: 'Maximum directory depth to eagerly index outside of git repositories; contents of directories at this depth or deeper are indexed on demand. Repositories rooted shallower than this depth are always indexed fully. In projects that are not rooted at a git repository, repositories directly inside a root folder activate their git features immediately; deeper ones activate on first use. 0 means no limit and activates all git repositories immediately'
			field:       SettingField{
				json_path:   'file_scan_depth'
				path:        'project.worktree.file_scan_depth'
				source_line: 4098
			}
			files:       user | project
			source_line: 4095
		}),
		setting(SettingItem{
			title:       'Scan Symbolic Links'
			description: 'When to scan content of linked directories'
			field:       SettingField{
				json_path:   'scan_symlinks'
				path:        'project.worktree.scan_symlinks'
				source_line: 4114
			}
			files:       user
			source_line: 4111
		}),
		setting(SettingItem{
			title:       'Restore File State'
			description: 'Restore previous file state when reopening.'
			field:       SettingField{
				json_path:   'restore_on_file_reopen'
				path:        'workspace.restore_on_file_reopen'
				source_line: 4130
			}
			files:       user
			source_line: 4127
		}),
		setting(SettingItem{
			title:       'Close on File Delete'
			description: 'Automatically close files that have been deleted.'
			field:       SettingField{
				json_path:   'close_on_file_delete'
				path:        'workspace.close_on_file_delete'
				source_line: 4146
			}
			files:       user
			source_line: 4143
		}),
	]
}

// Translated from page_data.rs:3734.
pub fn search_and_files_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << search_search_section(cx)
	items << search_command_palette_section(cx)
	items << search_file_finder_section(cx)
	items << search_file_scan_section(cx)
	return SettingsPage{
		title: 'Search & Files'
		items: items
	}
}
