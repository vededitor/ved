module settingspage

// Source: zed/crates/settings_ui/src/page_data.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Data declarations retain source order, labels, descriptions, paths, scopes and metadata.

// Translated from page_data.rs:5511.
fn panels_project_panel_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Project Panel'),
		setting(SettingItem{
			title:       'Project Panel Dock'
			description: 'Where to dock the project panel.'
			field:       SettingField{
				json_path:   'project_panel.dock'
				path:        'project_panel.dock'
				source_line: 5517
			}
			files:       user
			source_line: 5514
		}),
		setting(SettingItem{
			title:       'Project Panel Default Width'
			description: 'Default width of the project panel in pixels.'
			field:       SettingField{
				json_path:   'project_panel.default_width'
				path:        'project_panel.default_width'
				source_line: 5531
			}
			files:       user
			source_line: 5528
		}),
		dynamic(DynamicItem{
			source_line:       5551
			discriminant:      SettingItem{
				title:       'Project Panel Title Tooltips Delay'
				description: 'Delay in milliseconds before tooltips appear for project panel titles.'
				field:       SettingField{
					json_path:   'project_panel.title_tooltip_delay\$'
					path:        'project_panel.title_tooltip_delay'
					source_line: 5555
					pick_fn:     panels_pick_tooltip_variant
					write_fn:    panels_write_tooltip_variant
				}
				files:       user
				source_line: 5552
			}
			pick_discriminant: panels_pick_tooltip_discriminant
			fields:            [
				[]SettingItem{},
				[
					SettingItem{
						title:       'Custom Delay'
						description: 'Delay in milliseconds of the project panel title tooltips.'
						field:       SettingField{
							json_path:   'project_panel.title_tooltip_delay'
							path:        'project_panel.title_tooltip_delay'
							source_line: 5615
							pick_fn:     panels_pick_tooltip_delay
							write_fn:    panels_write_tooltip_delay
						}
						files:       user
						source_line: 5611
					},
				],
				[]SettingItem{},
			]
		}),
		setting(SettingItem{
			title:       'Hide .gitignore'
			description: 'Whether to hide the gitignore entries in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.hide_gitignore'
				path:        'project_panel.hide_gitignore'
				source_line: 5653
			}
			files:       user
			source_line: 5650
		}),
		setting(SettingItem{
			title:       'Entry Spacing'
			description: 'Spacing between worktree entries in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.entry_spacing'
				path:        'project_panel.entry_spacing'
				source_line: 5676
			}
			files:       user
			source_line: 5673
		}),
		setting(SettingItem{
			title:       'File Icons'
			description: 'Show file icons in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.file_icons'
				path:        'project_panel.file_icons'
				source_line: 5699
			}
			files:       user
			source_line: 5696
		}),
		setting(SettingItem{
			title:       'Folder Indicator'
			description: 'What to show for directories in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.folder_indicator'
				path:        'project_panel.folder_indicator'
				source_line: 5718
			}
			files:       user
			source_line: 5715
		}),
		setting(SettingItem{
			title:       'Git Status'
			description: 'Show the Git status in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.git_status'
				path:        'project_panel.git_status'
				source_line: 5741
			}
			files:       user
			source_line: 5738
		}),
		setting(SettingItem{
			title:       'Indent Size'
			description: 'Amount of indentation for nested items.'
			field:       SettingField{
				json_path:   'project_panel.indent_size'
				path:        'project_panel.indent_size'
				source_line: 5760
			}
			files:       user
			source_line: 5757
		}),
		setting(SettingItem{
			title:       'Auto Reveal Entries'
			description: 'Whether to reveal entries in the project panel automatically when a corresponding project entry becomes active.'
			field:       SettingField{
				json_path:   'project_panel.auto_reveal_entries'
				path:        'project_panel.auto_reveal_entries'
				source_line: 5783
			}
			files:       user
			source_line: 5780
		}),
		setting(SettingItem{
			title:       'Starts Open'
			description: 'Whether the project panel should open on startup.'
			field:       SettingField{
				json_path:   'project_panel.starts_open'
				path:        'project_panel.starts_open'
				source_line: 5806
			}
			files:       user
			source_line: 5803
		}),
		setting(SettingItem{
			title:       'Auto Fold Directories'
			description: 'Whether to fold directories automatically and show compact folders when a directory has only one subdirectory inside.'
			field:       SettingField{
				json_path:   'project_panel.auto_fold_dirs'
				path:        'project_panel.auto_fold_dirs'
				source_line: 5829
			}
			files:       user
			source_line: 5826
		}),
		setting(SettingItem{
			title:       'Bold Folder Labels'
			description: 'Whether to show folder names with bold text in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.bold_folder_labels'
				path:        'project_panel.bold_folder_labels'
				source_line: 5852
			}
			files:       user
			source_line: 5849
		}),
		setting(SettingItem{
			title:       'Show Scrollbar'
			description: 'Show the scrollbar in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.scrollbar.show'
				path:        'project_panel.scrollbar.show'
				source_line: 5875
				pick_fn:     panels_pick_project_scrollbar
			}
			files:       user
			source_line: 5872
		}),
		setting(SettingItem{
			title:       'Horizontal Scroll'
			description: 'Whether to allow horizontal scrolling in the project panel. When disabled, the view is always locked to the leftmost position and long file names are clipped.'
			field:       SettingField{
				json_path:   'project_panel.scrollbar.horizontal_scroll'
				path:        'project_panel.scrollbar.horizontal_scroll'
				source_line: 5904
			}
			files:       user
			source_line: 5901
		}),
		setting(SettingItem{
			title:       'Show Diagnostics'
			description: 'Which files containing diagnostic errors/warnings to mark in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.show_diagnostics'
				path:        'project_panel.show_diagnostics'
				source_line: 5931
			}
			files:       user
			source_line: 5928
		}),
		setting(SettingItem{
			title:       'Diagnostic Badges'
			description: 'Show error and warning count badges next to file names in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.diagnostic_badges'
				path:        'project_panel.diagnostic_badges'
				source_line: 5954
			}
			files:       user
			source_line: 5951
		}),
		setting(SettingItem{
			title:       'Git Status Indicator'
			description: 'Show a git status indicator next to file names in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.git_status_indicator'
				path:        'project_panel.git_status_indicator'
				source_line: 5977
			}
			files:       user
			source_line: 5974
		}),
		setting(SettingItem{
			title:       'Sticky Scroll'
			description: 'Whether to stick parent directories at top of the project panel.'
			field:       SettingField{
				json_path:   'project_panel.sticky_scroll'
				path:        'project_panel.sticky_scroll'
				source_line: 6000
			}
			files:       user
			source_line: 5997
		}),
		setting(SettingItem{
			title:       'Show Indent Guides'
			description: 'Show indent guides in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.indent_guides.show'
				path:        'project_panel.indent_guides.show'
				source_line: 6024
			}
			files:       user
			source_line: 6020
		}),
		setting(SettingItem{
			title:       'Drag and Drop'
			description: 'Whether to enable drag-and-drop operations in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.drag_and_drop'
				path:        'project_panel.drag_and_drop'
				source_line: 6050
			}
			files:       user
			source_line: 6047
		}),
		setting(SettingItem{
			title:       'Hide Root'
			description: 'Whether to hide the root entry when only one folder is open in the window.'
			field:       SettingField{
				json_path:   'project_panel.hide_root'
				path:        'project_panel.hide_root'
				source_line: 6073
			}
			files:       user
			source_line: 6070
		}),
		setting(SettingItem{
			title:       'Hide Hidden'
			description: 'Whether to hide the hidden entries in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.hide_hidden'
				path:        'project_panel.hide_hidden'
				source_line: 6092
			}
			files:       user
			source_line: 6089
		}),
		setting(SettingItem{
			title:       'Sort Mode'
			description: 'Sort order for entries in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.sort_mode'
				path:        'project_panel.sort_mode'
				source_line: 6115
			}
			files:       user
			source_line: 6112
		}),
		setting(SettingItem{
			title:       'Sort Order'
			description: 'Whether to sort file and folder names case-sensitively in the project panel.'
			field:       SettingField{
				json_path:   'project_panel.sort_order'
				path:        'project_panel.sort_order'
				source_line: 6134
			}
			files:       user
			source_line: 6131
		}),
		setting(SettingItem{
			title:       'Auto Open Files On Create'
			description: 'Whether to automatically open newly created files in the editor.'
			field:       SettingField{
				json_path:   'project_panel.auto_open.on_create'
				path:        'project_panel.auto_open.on_create'
				source_line: 6153
			}
			files:       user
			source_line: 6150
		}),
		setting(SettingItem{
			title:       'Auto Open Files On Paste'
			description: 'Whether to automatically open files after pasting or duplicating them.'
			field:       SettingField{
				json_path:   'project_panel.auto_open.on_paste'
				path:        'project_panel.auto_open.on_paste'
				source_line: 6180
			}
			files:       user
			source_line: 6177
		}),
		setting(SettingItem{
			title:       'Auto Open Files On Drop'
			description: 'Whether to automatically open files dropped from external sources.'
			field:       SettingField{
				json_path:   'project_panel.auto_open.on_drop'
				path:        'project_panel.auto_open.on_drop'
				source_line: 6207
			}
			files:       user
			source_line: 6204
		}),
		setting(SettingItem{
			title:       'Hidden Files'
			description: 'Globs to match files that will be considered "hidden" and can be hidden from the project panel.'
			field:       SettingField{
				json_path:     'hidden_files'
				path:          'project.worktree.hidden_files'
				source_line:   6235
				unimplemented: true
			}
			files:       user
			source_line: 6231
		}),
	]
}

// Translated from page_data.rs:6253.
fn panels_terminal_panel_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Terminal Panel'),
		setting(SettingItem{
			title:       'Terminal Dock'
			description: 'Where to dock the terminal panel.'
			field:       SettingField{
				json_path:   'terminal.dock'
				path:        'terminal.dock'
				source_line: 6259
			}
			files:       user
			source_line: 6256
		}),
		setting(SettingItem{
			title:       'Starts Open'
			description: 'Whether the terminal panel should open on startup.'
			field:       SettingField{
				json_path:   'terminal.starts_open'
				path:        'terminal.starts_open'
				source_line: 6273
			}
			files:       user
			source_line: 6270
		}),
		setting(SettingItem{
			title:       'Terminal Panel Flexible Sizing'
			description: 'Whether the terminal panel should use flexible (proportional) sizing when docked to the left or right.'
			field:       SettingField{
				json_path:   'terminal.flexible'
				path:        'terminal.flexible'
				source_line: 6292
			}
			files:       user
			source_line: 6289
		}),
		setting(SettingItem{
			title:       'Show Count Badge'
			description: 'Show a badge on the terminal panel icon with the count of open terminals.'
			field:       SettingField{
				json_path:   'terminal.show_count_badge'
				path:        'terminal.show_count_badge'
				source_line: 6306
			}
			files:       user
			source_line: 6303
		}),
	]
}

// Translated from page_data.rs:6329.
fn panels_outline_panel_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Outline Panel'),
		setting(SettingItem{
			title:       'Outline Panel Button'
			description: 'Show the outline panel button in the status bar.'
			field:       SettingField{
				json_path:   'outline_panel.button'
				path:        'outline_panel.button'
				source_line: 6335
			}
			files:       user
			source_line: 6332
		}),
		setting(SettingItem{
			title:       'Outline Panel Dock'
			description: 'Where to dock the outline panel.'
			field:       SettingField{
				json_path:   'outline_panel.dock'
				path:        'outline_panel.dock'
				source_line: 6354
			}
			files:       user
			source_line: 6351
		}),
		setting(SettingItem{
			title:       'Outline Panel Default Width'
			description: 'Default width of the outline panel in pixels.'
			field:       SettingField{
				json_path:   'outline_panel.default_width'
				path:        'outline_panel.default_width'
				source_line: 6368
			}
			files:       user
			source_line: 6365
		}),
		setting(SettingItem{
			title:       'File Icons'
			description: 'Show file icons in the outline panel.'
			field:       SettingField{
				json_path:   'outline_panel.file_icons'
				path:        'outline_panel.file_icons'
				source_line: 6391
			}
			files:       user
			source_line: 6388
		}),
		setting(SettingItem{
			title:       'Folder Indicator'
			description: 'What to show for directories in the outline panel.'
			field:       SettingField{
				json_path:   'outline_panel.folder_indicator'
				path:        'outline_panel.folder_indicator'
				source_line: 6410
			}
			files:       user
			source_line: 6407
		}),
		setting(SettingItem{
			title:       'Git Status'
			description: 'Show the Git status in the outline panel.'
			field:       SettingField{
				json_path:   'outline_panel.git_status'
				path:        'outline_panel.git_status'
				source_line: 6433
			}
			files:       user
			source_line: 6430
		}),
		setting(SettingItem{
			title:       'Indent Size'
			description: 'Amount of indentation for nested items.'
			field:       SettingField{
				json_path:   'outline_panel.indent_size'
				path:        'outline_panel.indent_size'
				source_line: 6452
			}
			files:       user
			source_line: 6449
		}),
		setting(SettingItem{
			title:       'Auto Reveal Entries'
			description: 'Whether to reveal when a corresponding outline entry becomes active.'
			field:       SettingField{
				json_path:   'outline_panel.auto_reveal_entries'
				path:        'outline_panel.auto_reveal_entries'
				source_line: 6475
			}
			files:       user
			source_line: 6472
		}),
		setting(SettingItem{
			title:       'Auto Fold Directories'
			description: 'Whether to fold directories automatically when a directory contains only one subdirectory.'
			field:       SettingField{
				json_path:   'outline_panel.auto_fold_dirs'
				path:        'outline_panel.auto_fold_dirs'
				source_line: 6498
			}
			files:       user
			source_line: 6495
		}),
		setting(SettingItem{
			title:       'Show Indent Guides'
			description: 'When to show indent guides in the outline panel.'
			field:       SettingField{
				json_path:   'outline_panel.indent_guides.show'
				path:        'outline_panel.indent_guides.show'
				source_line: 6522
			}
			files:       user
			source_line: 6518
		}),
		setting(SettingItem{
			title:       'Hide Symbols in Multi-Buffers'
			description: 'Whether to hide symbols, excerpts and search matches in the outline panel when a multi-buffer view is active.'
			field:       SettingField{
				json_path:   'outline_panel.multi_buffer_hide_symbols'
				path:        'outline_panel.multi_buffer_hide_symbols'
				source_line: 6548
			}
			files:       user
			source_line: 6545
		}),
	]
}

// Translated from page_data.rs:6571.
fn panels_git_panel_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Git Panel'),
		setting(SettingItem{
			title:       'Date Style'
			description: 'Show relative or absolute dates in commit history.'
			field:       SettingField{
				json_path:   'git_panel.date_style'
				path:        'git_panel.date_style'
				source_line: 6577
			}
			files:       user
			source_line: 6574
		}),
		setting(SettingItem{
			title:       'Git Panel Button'
			description: 'Show the Git panel button in the status bar.'
			field:       SettingField{
				json_path:   'git_panel.button'
				path:        'git_panel.button'
				source_line: 6591
			}
			files:       user
			source_line: 6588
		}),
		setting(SettingItem{
			title:       'Git Panel Dock'
			description: 'Where to dock the Git panel.'
			field:       SettingField{
				json_path:   'git_panel.dock'
				path:        'git_panel.dock'
				source_line: 6605
			}
			files:       user
			source_line: 6602
		}),
		setting(SettingItem{
			title:       'Starts Open'
			description: 'Whether the git panel should open on startup.'
			field:       SettingField{
				json_path:   'git_panel.starts_open'
				path:        'git_panel.starts_open'
				source_line: 6619
			}
			files:       user
			source_line: 6616
		}),
		setting(SettingItem{
			title:       'Git Panel Default Width'
			description: 'Default width of the Git panel in pixels.'
			field:       SettingField{
				json_path:   'git_panel.default_width'
				path:        'git_panel.default_width'
				source_line: 6638
			}
			files:       user
			source_line: 6635
		}),
		setting(SettingItem{
			title:       'Git Panel Status Style'
			description: 'How entry statuses are displayed.'
			field:       SettingField{
				json_path:   'git_panel.status_style'
				path:        'git_panel.status_style'
				source_line: 6657
			}
			files:       user
			source_line: 6654
		}),
		setting(SettingItem{
			title:       'Fallback Branch Name'
			description: 'Default branch name will be when init.defaultbranch is not set in Git.'
			field:       SettingField{
				json_path:   'git_panel.fallback_branch_name'
				path:        'git_panel.fallback_branch_name'
				source_line: 6676
			}
			files:       user
			source_line: 6673
		}),
		setting(SettingItem{
			title:       'Sort By'
			description: 'How to sort entries in the git panel.'
			field:       SettingField{
				json_path:   'git_panel.sort_by'
				path:        'git_panel.sort_by'
				source_line: 6699
			}
			files:       user
			source_line: 6696
		}),
		setting(SettingItem{
			title:       'Group By'
			description: 'How to group entries in the git panel.'
			field:       SettingField{
				json_path:   'git_panel.group_by'
				path:        'git_panel.group_by'
				source_line: 6713
			}
			files:       user
			source_line: 6710
		}),
		setting(SettingItem{
			title:       'Collapse Untracked Diff'
			description: 'Whether to collapse untracked files in the diff panel.'
			field:       SettingField{
				json_path:   'git_panel.collapse_untracked_diff'
				path:        'git_panel.collapse_untracked_diff'
				source_line: 6727
			}
			files:       user
			source_line: 6724
		}),
		setting(SettingItem{
			title:       'Tree View'
			description: 'Enable to show entries in tree view list, disable to show in flat view list.'
			field:       SettingField{
				json_path:   'git_panel.tree_view'
				path:        'git_panel.tree_view'
				source_line: 6750
			}
			files:       user
			source_line: 6747
		}),
		setting(SettingItem{
			title:       'File Icons'
			description: 'Show file icons next to the Git status icon.'
			field:       SettingField{
				json_path:   'git_panel.file_icons'
				path:        'git_panel.file_icons'
				source_line: 6766
			}
			files:       user
			source_line: 6763
		}),
		setting(SettingItem{
			title:       'Folder Indicator'
			description: 'What to show for directories in the git panel.'
			field:       SettingField{
				json_path:   'git_panel.folder_indicator'
				path:        'git_panel.folder_indicator'
				source_line: 6785
			}
			files:       user
			source_line: 6782
		}),
		setting(SettingItem{
			title:       'Diff Stats'
			description: 'Whether to show the addition/deletion change count next to each file in the Git panel.'
			field:       SettingField{
				json_path:   'git_panel.diff_stats'
				path:        'git_panel.diff_stats'
				source_line: 6808
			}
			files:       user
			source_line: 6805
		}),
		setting(SettingItem{
			title:       'Primary Click Behavior'
			description: 'Default action when clicking a changed file in the Git panel.'
			field:       SettingField{
				json_path:   'git_panel.entry_primary_click_action'
				path:        'git_panel.entry_primary_click_action'
				source_line: 6827
			}
			files:       user
			source_line: 6824
		}),
		setting(SettingItem{
			title:       'Commit Editor'
			description: 'Whether the commit message editor is shown in the Git panel by default.'
			field:       SettingField{
				json_path:   'git_panel.commit_editor'
				path:        'git_panel.commit_editor'
				source_line: 6850
			}
			files:       user
			source_line: 6847
		}),
		setting(SettingItem{
			title:       'Show Count Badge'
			description: 'Whether to show a badge on the git panel icon with the count of uncommitted changes.'
			field:       SettingField{
				json_path:   'git_panel.show_count_badge'
				path:        'git_panel.show_count_badge'
				source_line: 6869
			}
			files:       user
			source_line: 6866
		}),
		setting(SettingItem{
			title:       'Commit Title Max Length'
			description: 'Maximum length of the commit message title before a warning is shown. Set to 0 to disable.'
			field:       SettingField{
				json_path:   'git_panel.commit_title_max_length'
				path:        'git_panel.commit_title_max_length'
				source_line: 6892
			}
			files:       user
			source_line: 6889
		}),
		setting(SettingItem{
			title:       'Scroll Bar'
			description: 'How and when the scrollbar should be displayed.'
			field:       SettingField{
				json_path:   'git_panel.scrollbar.show'
				path:        'git_panel.scrollbar.show'
				source_line: 6915
				pick_fn:     panels_pick_git_scrollbar
			}
			files:       user
			source_line: 6912
		}),
	]
}

// Translated from page_data.rs:6944.
fn panels_debugger_panel_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Debugger Panel'),
		setting(SettingItem{
			title:       'Debugger Panel Dock'
			description: 'The dock position of the debug panel.'
			field:       SettingField{
				json_path:   'debugger.dock'
				path:        'debugger.dock'
				source_line: 6950
			}
			files:       user
			source_line: 6947
		}),
		setting(SettingItem{
			title:       'Debugger Panel Default Width'
			description: 'Default width in pixels when the debug panel is docked to the left or right.'
			field:       SettingField{
				json_path:   'debugger.default_width'
				path:        'debugger.default_width'
				source_line: 6964
			}
			files:       user
			source_line: 6961
		}),
		setting(SettingItem{
			title:       'Debugger Panel Default Height'
			description: 'Default height in pixels when the debug panel is docked to the bottom.'
			field:       SettingField{
				json_path:   'debugger.default_height'
				path:        'debugger.default_height'
				source_line: 6983
			}
			files:       user
			source_line: 6980
		}),
	]
}

// Translated from page_data.rs:7002.
fn panels_collaboration_panel_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Collaboration Panel'),
		setting(SettingItem{
			title:       'Collaboration Panel Button'
			description: 'Show the collaboration panel button in the status bar.'
			field:       SettingField{
				json_path:   'collaboration_panel.button'
				path:        'collaboration_panel.button'
				source_line: 7008
			}
			files:       user
			source_line: 7005
		}),
		setting(SettingItem{
			title:       'Collaboration Panel Dock'
			description: 'Where to dock the collaboration panel.'
			field:       SettingField{
				json_path:   'collaboration_panel.dock'
				path:        'collaboration_panel.dock'
				source_line: 7031
			}
			files:       user
			source_line: 7028
		}),
		setting(SettingItem{
			title:       'Collaboration Panel Default Width'
			description: 'Default width of the collaboration panel in pixels.'
			field:       SettingField{
				json_path:   'collaboration_panel.dock'
				path:        'collaboration_panel.default_width'
				source_line: 7050
			}
			files:       user
			source_line: 7047
		}),
	]
}

// Translated from page_data.rs:7073.
fn panels_agent_panel_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Agent Panel'),
		setting(SettingItem{
			title:       'Agent Panel Button'
			description: 'Whether to show the agent panel button in the status bar.'
			field:       SettingField{
				json_path:   'agent.button'
				path:        'agent.button'
				source_line: 7079
			}
			files:       user
			source_line: 7076
		}),
		setting(SettingItem{
			title:       'Agent Panel Dock'
			description: 'Where to dock the agent panel.'
			field:       SettingField{
				json_path:   'agent.dock'
				path:        'agent.dock'
				source_line: 7093
			}
			files:       user
			source_line: 7090
		}),
		setting(SettingItem{
			title:       'Agent Panel Flexible Sizing'
			description: 'Whether the agent panel should use flexible (proportional) sizing when docked to the left or right. When enabled, the default width does not control the panel width, and resetting the panel restores the default proportion.'
			field:       SettingField{
				json_path:   'agent.flexible'
				path:        'agent.flexible'
				source_line: 7107
			}
			files:       user
			source_line: 7104
		}),
		setting(SettingItem{
			title:       'Agent Panel Default Width'
			description: 'Default fixed width when the agent panel is docked to the left or right and flexible sizing is disabled.'
			field:       SettingField{
				json_path:   'agent.default_width'
				path:        'agent.default_width'
				source_line: 7121
			}
			files:       user
			source_line: 7118
		}),
		setting(SettingItem{
			title:       'Agent Panel Default Height'
			description: 'Default height when the agent panel is docked to the bottom.'
			field:       SettingField{
				json_path:   'agent.default_height'
				path:        'agent.default_height'
				source_line: 7137
			}
			files:       user
			source_line: 7134
		}),
		dynamic(DynamicItem{
			source_line:       7153
			discriminant:      SettingItem{
				title:       'Limit Content Width'
				description: 'Whether to constrain the agent panel content to a maximum width, centering it when the panel is wider, for optimal readability.'
				field:       SettingField{
					json_path:   'agent.limit_content_width'
					path:        'agent.limit_content_width'
					source_line: 7158
				}
				files:       user
				source_line: 7154
			}
			pick_discriminant: panels_pick_limit_width_discriminant
			fields:            [
				[]SettingItem{},
				[
					SettingItem{
						title:       'Max Content Width'
						description: 'Maximum content width in pixels. Content will be centered when the panel is wider than this value.'
						field:       SettingField{
							json_path:   'agent.max_content_width'
							path:        'agent.max_content_width'
							source_line: 7191
						}
						files:       user
						source_line: 7187
					},
				],
			]
		}),
	]
}

// Translated from page_data.rs:5510.
pub fn panels_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << panels_project_panel_section(cx)
	items << panels_terminal_panel_section(cx)
	items << panels_outline_panel_section(cx)
	items << panels_git_panel_section(cx)
	items << panels_debugger_panel_section(cx)
	items << panels_collaboration_panel_section(cx)
	items << panels_agent_panel_section(cx)
	return SettingsPage{
		title: 'Panels'
		items: items
	}
}
