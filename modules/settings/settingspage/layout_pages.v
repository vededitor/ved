module settingspage

// Source: zed/crates/settings_ui/src/page_data.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Data declarations retain source order, labels, descriptions, paths, scopes and metadata.

// Translated from page_data.rs:4174.
fn layout_status_bar_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Status Bar'),
		setting(SettingItem{
			title:       'Project Panel Button'
			description: 'Show the project panel button in the status bar.'
			field:       SettingField{
				json_path:   'project_panel.button'
				path:        'project_panel.button'
				source_line: 4180
			}
			files:       user
			source_line: 4177
		}),
		setting(SettingItem{
			title:       'Active Language Button'
			description: 'Show the active language button in the status bar.'
			field:       SettingField{
				json_path:   'status_bar.active_language_button'
				path:        'status_bar.active_language_button'
				source_line: 4199
			}
			files:       user
			source_line: 4196
		}),
		setting(SettingItem{
			title:       'Active Encoding Button'
			description: 'Control when to show the active encoding in the status bar.'
			field:       SettingField{
				json_path:   'status_bar.active_encoding_button'
				path:        'status_bar.active_encoding_button'
				source_line: 4222
			}
			files:       user
			source_line: 4219
		}),
		setting(SettingItem{
			title:       'Cursor Position Button'
			description: 'Show the cursor position button in the status bar.'
			field:       SettingField{
				json_path:   'status_bar.cursor_position_button'
				path:        'status_bar.cursor_position_button'
				source_line: 4245
			}
			files:       user
			source_line: 4242
		}),
		setting(SettingItem{
			title:       'Line Endings Button'
			description: 'Show the active line endings button in the status bar.'
			field:       SettingField{
				json_path:   'status_bar.line_endings_button'
				path:        'status_bar.line_endings_button'
				source_line: 4268
			}
			files:       user
			source_line: 4265
		}),
		setting(SettingItem{
			title:       'Pending Keystrokes Indicator'
			description: 'Show an indicator while a multi-stroke key binding is pending. If the input has a timeout, a countdown is shown and hovering pauses it. Its binding preview popover is disabled when the which-key menu is enabled.'
			field:       SettingField{
				json_path:   'status_bar.pending_keystrokes_indicator'
				path:        'status_bar.pending_keystrokes_indicator'
				source_line: 4291
			}
			files:       user
			source_line: 4288
		}),
		setting(SettingItem{
			title:       'Terminal Button'
			description: 'Show the terminal button in the status bar.'
			field:       SettingField{
				json_path:   'terminal.button'
				path:        'terminal.button'
				source_line: 4314
			}
			files:       user
			source_line: 4311
		}),
		setting(SettingItem{
			title:       'Diagnostics Button'
			description: 'Show the project diagnostics button in the status bar.'
			field:       SettingField{
				json_path:   'diagnostics.button'
				path:        'diagnostics.button'
				source_line: 4328
			}
			files:       user
			source_line: 4325
		}),
		setting(SettingItem{
			title:       'Edit Prediction Button'
			description: 'Show the edit prediction button in the status bar.'
			field:       SettingField{
				json_path:   'edit_predictions.button'
				path:        'project.all_languages.edit_predictions.button'
				source_line: 4342
			}
			files:       user
			source_line: 4339
		}),
		setting(SettingItem{
			title:       'Project Search Button'
			description: 'Show the project search button in the status bar.'
			field:       SettingField{
				json_path:   'search.button'
				path:        'editor.search.button'
				source_line: 4369
			}
			files:       user
			source_line: 4366
		}),
		setting(SettingItem{
			title:       'Debugger Button'
			description: 'Show the debugger button in the status bar.'
			field:       SettingField{
				json_path:   'debugger.button'
				path:        'debugger.button'
				source_line: 4389
			}
			files:       user
			source_line: 4386
		}),
		setting(SettingItem{
			title:       'Active File Name'
			description: 'Show the name of the active file in the status bar.'
			field:       SettingField{
				json_path:   'status_bar.show_active_file'
				path:        'status_bar.show_active_file'
				source_line: 4403
			}
			files:       user
			source_line: 4400
		}),
	]
}

// Translated from page_data.rs:4426.
fn layout_title_bar_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Title Bar'),
		setting(SettingItem{
			title:       'Show Title Bar'
			description: 'When to show the title bar and its window controls.'
			field:       SettingField{
				json_path:   'title_bar.show'
				path:        'title_bar.show'
				source_line: 4432
			}
			files:       user
			source_line: 4429
		}),
		setting(SettingItem{
			title:       'Show Branch Status Icon'
			description: 'Show git status indicators on the branch icon in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_branch_status_icon'
				path:        'title_bar.show_branch_status_icon'
				source_line: 4446
			}
			files:       user
			source_line: 4443
		}),
		setting(SettingItem{
			title:       'Show Branch Name'
			description: 'Show the branch name button in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_branch_name'
				path:        'title_bar.show_branch_name'
				source_line: 4469
			}
			files:       user
			source_line: 4466
		}),
		setting(SettingItem{
			title:       'Show Worktree Name'
			description: 'Show the worktree name button in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_worktree_name'
				path:        'title_bar.show_worktree_name'
				source_line: 4492
			}
			files:       user
			source_line: 4489
		}),
		setting(SettingItem{
			title:       'Show Project Items'
			description: 'Show the project host and name in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_project_items'
				path:        'title_bar.show_project_items'
				source_line: 4515
			}
			files:       user
			source_line: 4512
		}),
		setting(SettingItem{
			title:       'Show Onboarding Banner'
			description: 'Show banners announcing new features in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_onboarding_banner'
				path:        'title_bar.show_onboarding_banner'
				source_line: 4538
			}
			files:       user
			source_line: 4535
		}),
		setting(SettingItem{
			title:       'Show Sign In'
			description: 'Show the sign in button in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_sign_in'
				path:        'title_bar.show_sign_in'
				source_line: 4561
			}
			files:       user
			source_line: 4558
		}),
		setting(SettingItem{
			title:       'Show User Menu'
			description: 'Show the user menu button in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_user_menu'
				path:        'title_bar.show_user_menu'
				source_line: 4580
			}
			files:       user
			source_line: 4577
		}),
		setting(SettingItem{
			title:       'Show User Picture'
			description: 'Show user picture in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_user_picture'
				path:        'title_bar.show_user_picture'
				source_line: 4599
			}
			files:       user
			source_line: 4596
		}),
		setting(SettingItem{
			title:       'Show Menus'
			description: 'Show the menus in the titlebar.'
			field:       SettingField{
				json_path:   'title_bar.show_menus'
				path:        'title_bar.show_menus'
				source_line: 4622
			}
			files:       user
			source_line: 4619
		}),
		dynamic(DynamicItem{
			source_line:       4638
			discriminant:      SettingItem{
				title:       'Button Layout'
				description: '(Linux only) choose how window control buttons are laid out in the titlebar.'
				field:       SettingField{
					json_path:   'title_bar.button_layout\$'
					path:        'title_bar.button_layout'
					source_line: 4644
					pick_fn:     layout_pick_button_variant
					write_fn:    layout_write_button_variant
				}
				files:       user
				source_line: 4639
			}
			pick_discriminant: layout_pick_button_discriminant
			fields:            [
				[]SettingItem{},
				[]SettingItem{},
				[
					SettingItem{
						title:       'Custom Button Layout'
						description: 'GNOME-style layout string such as "close:minimize,maximize".'
						field:       SettingField{
							json_path:   'title_bar.button_layout'
							path:        'title_bar.button_layout'
							source_line: 4725
							pick_fn:     layout_pick_custom_buttons
							write_fn:    layout_write_custom_buttons
						}
						metadata:    SettingsFieldMetadata{ placeholder: 'close:minimize,maximize' }
						files:       user
						source_line: 4720
					},
				],
			]
		}),
		setting(SettingItem{
			title:       'Open Menus on Hover'
			description: 'Automatically open menus in the titlebar on hover.'
			field:       SettingField{
				json_path:   'title_bar.open_menus_on_hover'
				path:        'title_bar.open_menus_on_hover'
				source_line: 4759
			}
			files:       user
			source_line: 4756
		}),
	]
}

// Translated from page_data.rs:4778.
fn layout_tab_bar_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Tab Bar'),
		setting(SettingItem{
			title:       'Show Tab Bar'
			description: 'Show the tab bar in the editor.'
			field:       SettingField{
				json_path:   'tab_bar.show'
				path:        'tab_bar.show'
				source_line: 4784
			}
			files:       user
			source_line: 4781
		}),
		setting(SettingItem{
			title:       'Show Git Status In Tabs'
			description: 'Show the Git file status on a tab item.'
			field:       SettingField{
				json_path:   'tabs.git_status'
				path:        'tabs.git_status'
				source_line: 4798
			}
			files:       user
			source_line: 4795
		}),
		setting(SettingItem{
			title:       'Show File Icons In Tabs'
			description: 'Show the file icon for a tab.'
			field:       SettingField{
				json_path:   'tabs.file_icons'
				path:        'tabs.file_icons'
				source_line: 4812
			}
			files:       user
			source_line: 4809
		}),
		setting(SettingItem{
			title:       'Tab Close Position'
			description: 'Position of the close button in a tab.'
			field:       SettingField{
				json_path:   'tabs.close_position'
				path:        'tabs.close_position'
				source_line: 4826
			}
			files:       user
			source_line: 4823
		}),
		setting(SettingItem{
			title:       'Maximum Tabs'
			description: 'Maximum open tabs in a pane. Will not close an unsaved tab.'
			field:       SettingField{
				json_path:     'max_tabs'
				path:          'workspace.max_tabs'
				source_line:   4846
				unimplemented: true
			}
			files:       user
			source_line: 4839
		}),
		setting(SettingItem{
			title:       'Show Navigation History Buttons'
			description: 'Show the navigation history buttons in the tab bar.'
			field:       SettingField{
				json_path:   'tab_bar.show_nav_history_buttons'
				path:        'tab_bar.show_nav_history_buttons'
				source_line: 4861
			}
			files:       user
			source_line: 4858
		}),
		setting(SettingItem{
			title:       'Show Tab Bar Buttons'
			description: 'Show the tab bar buttons (New, Split Pane, Zoom).'
			field:       SettingField{
				json_path:   'tab_bar.show_tab_bar_buttons'
				path:        'tab_bar.show_tab_bar_buttons'
				source_line: 4884
			}
			files:       user
			source_line: 4881
		}),
		setting(SettingItem{
			title:       'Pinned Tabs Layout'
			description: 'Show pinned tabs in a separate row above unpinned tabs.'
			field:       SettingField{
				json_path:   'tab_bar.show_pinned_tabs_in_separate_row'
				path:        'tab_bar.show_pinned_tabs_in_separate_row'
				source_line: 4907
			}
			files:       user
			source_line: 4904
		}),
	]
}

// Translated from page_data.rs:4930.
fn layout_tab_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Tab Settings'),
		setting(SettingItem{
			title:       'Activate On Close'
			description: 'What to do after closing the current tab.'
			field:       SettingField{
				json_path:   'tabs.activate_on_close'
				path:        'tabs.activate_on_close'
				source_line: 4936
			}
			files:       user
			source_line: 4933
		}),
		setting(SettingItem{
			title:       'Tab Show Diagnostics'
			description: 'Which files containing diagnostic errors/warnings to mark in the tabs.'
			field:       SettingField{
				json_path:   'tabs.show_diagnostics'
				path:        'tabs.show_diagnostics'
				source_line: 4955
			}
			files:       user
			source_line: 4952
		}),
		setting(SettingItem{
			title:       'Show Close Button'
			description: "Controls the appearance behavior of the tab's close button."
			field:       SettingField{
				json_path:   'tabs.show_close_button'
				path:        'tabs.show_close_button'
				source_line: 4974
			}
			files:       user
			source_line: 4971
		}),
	]
}

// Translated from page_data.rs:4993.
fn layout_preview_tabs_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Preview Tabs'),
		setting(SettingItem{
			title:       'Preview Tabs Enabled'
			description: 'Show opened editors as preview tabs.'
			field:       SettingField{
				json_path:   'preview_tabs.enabled'
				path:        'preview_tabs.enabled'
				source_line: 4999
			}
			files:       user
			source_line: 4996
		}),
		setting(SettingItem{
			title:       'Enable Preview From Project Panel'
			description: 'Whether to open tabs in preview mode when opened from the project panel with a single click or the Open action.'
			field:       SettingField{
				json_path:   'preview_tabs.enable_preview_from_project_panel'
				path:        'preview_tabs.enable_preview_from_project_panel'
				source_line: 5018
			}
			files:       user
			source_line: 5015
		}),
		setting(SettingItem{
			title:       'Enable Preview From File Finder'
			description: 'Whether to open tabs in preview mode when selected from the file finder.'
			field:       SettingField{
				json_path:   'preview_tabs.enable_preview_from_file_finder'
				path:        'preview_tabs.enable_preview_from_file_finder'
				source_line: 5041
			}
			files:       user
			source_line: 5038
		}),
		setting(SettingItem{
			title:       'Enable Preview From Multibuffer'
			description: 'Whether to open tabs in preview mode when opened from a multibuffer.'
			field:       SettingField{
				json_path:   'preview_tabs.enable_preview_from_multibuffer'
				path:        'preview_tabs.enable_preview_from_multibuffer'
				source_line: 5064
			}
			files:       user
			source_line: 5061
		}),
		setting(SettingItem{
			title:       'Enable Preview Multibuffer From Code Navigation'
			description: 'Whether to open tabs in preview mode when code navigation is used to open a multibuffer.'
			field:       SettingField{
				json_path:   'preview_tabs.enable_preview_multibuffer_from_code_navigation'
				path:        'preview_tabs.enable_preview_multibuffer_from_code_navigation'
				source_line: 5087
			}
			files:       user
			source_line: 5084
		}),
		setting(SettingItem{
			title:       'Enable Preview File From Code Navigation'
			description: 'Whether to open tabs in preview mode when code navigation is used to open a single file.'
			field:       SettingField{
				json_path:   'preview_tabs.enable_preview_file_from_code_navigation'
				path:        'preview_tabs.enable_preview_file_from_code_navigation'
				source_line: 5110
			}
			files:       user
			source_line: 5107
		}),
		setting(SettingItem{
			title:       'Enable Keep Preview On Code Navigation'
			description: 'Whether to keep tabs in preview mode when code navigation is used to navigate away from them. If `enable_preview_file_from_code_navigation` or `enable_preview_multibuffer_from_code_navigation` is also true, the new tab may replace the existing one.'
			field:       SettingField{
				json_path:   'preview_tabs.enable_keep_preview_on_code_navigation'
				path:        'preview_tabs.enable_keep_preview_on_code_navigation'
				source_line: 5133
			}
			files:       user
			source_line: 5130
		}),
	]
}

// Translated from page_data.rs:5156.
fn layout_layout_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Layout'),
		setting(SettingItem{
			title:       'Bottom Dock Layout'
			description: 'Layout mode for the bottom dock.'
			field:       SettingField{
				json_path:   'bottom_dock_layout'
				path:        'workspace.bottom_dock_layout'
				source_line: 5162
			}
			files:       user
			source_line: 5159
		}),
		setting(SettingItem{
			title:       'Centered Layout Left Padding'
			description: 'Left padding for centered layout.'
			field:       SettingField{
				json_path:   'centered_layout.left_padding'
				path:        'workspace.centered_layout.left_padding'
				source_line: 5177
			}
			files:       user
			source_line: 5173
		}),
		setting(SettingItem{
			title:       'Centered Layout Right Padding'
			description: 'Right padding for centered layout.'
			field:       SettingField{
				json_path:   'centered_layout.right_padding'
				path:        'workspace.centered_layout.right_padding'
				source_line: 5202
			}
			files:       user
			source_line: 5198
		}),
		setting(SettingItem{
			title:       'Focus Follows Mouse'
			description: 'Whether to change focus to a pane when the mouse hovers over it.'
			field:       SettingField{
				json_path:   'focus_follows_mouse.enabled'
				path:        'workspace.focus_follows_mouse.enabled'
				source_line: 5226
			}
			files:       user
			source_line: 5223
		}),
		setting(SettingItem{
			title:       'Focus Follows Mouse Debounce ms'
			description: 'Amount of time to wait before changing focus.'
			field:       SettingField{
				json_path:   'focus_follows_mouse.debounce_ms'
				path:        'workspace.focus_follows_mouse.debounce_ms'
				source_line: 5250
			}
			files:       user
			source_line: 5247
		}),
	]
}

// Translated from page_data.rs:5274.
fn layout_window_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Window'),
		setting(SettingItem{
			title:       'Title Format'
			description: 'Window title template. Available variables are `\${projectName}`, `\${fileName}`, `\${filePath}`, `\${relativePath}`, `\${fileStem}`, `\${remoteName}`, `\${remoteHost}`, `\${appName}`, `\${branch}`, and `\${separator}`. `\${separator}` is omitted when adjacent variables are empty, but literal text is preserved. The collaboration indicator, when present, is appended after the rendered template. If the template renders to nothing, the default template is used instead.'
			field:       SettingField{
				json_path:   'window_title_format'
				path:        'workspace.window_title_format'
				source_line: 5280
				write_fn:    layout_write_title_format
			}
			metadata:    SettingsFieldMetadata{ placeholder: '\${projectName}\${separator}\${fileName}' }
			files:       user
			source_line: 5277
		}),
		setting(SettingItem{
			title:       'Title Separator'
			description: 'String substituted for `\${separator}` in the window title format. Include any surrounding whitespace in the value.'
			field:       SettingField{
				json_path:   'window_title_separator'
				path:        'workspace.window_title_separator'
				source_line: 5300
			}
			metadata:    SettingsFieldMetadata{ placeholder: ' — ' }
			files:       user
			source_line: 5297
		}),
		setting(SettingItem{
			title:       'Use System Window Tabs'
			description: '(macOS only) whether to allow Windows to tab together.'
			field:       SettingField{
				json_path:   'use_system_window_tabs'
				path:        'workspace.use_system_window_tabs'
				source_line: 5320
			}
			files:       user
			source_line: 5317
		}),
		setting(SettingItem{
			title:       'Fullscreen Mode'
			description: '(macOS only) which fullscreen mode the toggle fullscreen action enters.'
			field:       SettingField{
				json_path:   'fullscreen_mode'
				path:        'workspace.fullscreen_mode'
				source_line: 5336
			}
			files:       user
			source_line: 5333
		}),
		setting(SettingItem{
			title:       'Window Decorations'
			description: '(Linux only) whether Zed or your compositor should draw window decorations.'
			field:       SettingField{
				json_path:   'window_decorations'
				path:        'workspace.window_decorations'
				source_line: 5350
			}
			files:       user
			source_line: 5347
		}),
	]
}

// Translated from page_data.rs:5364.
fn layout_pane_modifiers_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Pane Modifiers'),
		setting(SettingItem{
			title:       'Inactive Opacity'
			description: 'Opacity of inactive panels (0.0 - 1.0).'
			field:       SettingField{
				json_path:   'active_pane_modifiers.inactive_opacity'
				path:        'workspace.active_pane_modifiers.inactive_opacity'
				source_line: 5370
			}
			files:       user
			source_line: 5367
		}),
		setting(SettingItem{
			title:       'Border Size'
			description: 'Size of the border surrounding the active pane.'
			field:       SettingField{
				json_path:   'active_pane_modifiers.border_size'
				path:        'workspace.active_pane_modifiers.border_size'
				source_line: 5395
			}
			files:       user
			source_line: 5392
		}),
		setting(SettingItem{
			title:       'Zoomed Padding'
			description: 'Show padding for zoomed panes.'
			field:       SettingField{
				json_path:   'zoomed_padding'
				path:        'workspace.zoomed_padding'
				source_line: 5420
			}
			files:       user
			source_line: 5417
		}),
		setting(SettingItem{
			title:       'Close Panel on Toggle'
			description: "Whether invoking a panel's ToggleFocus action while it's already focused closes the panel, instead of just moving focus back to the editor."
			field:       SettingField{
				json_path:   'close_panel_on_toggle'
				path:        'workspace.close_panel_on_toggle'
				source_line: 5434
			}
			files:       user
			source_line: 5431
		}),
	]
}

// Translated from page_data.rs:5450.
fn layout_pane_split_direction_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Pane Split Direction'),
		setting(SettingItem{
			title:       'Vertical Split Direction'
			description: 'Direction to split vertically.'
			field:       SettingField{
				json_path:   'pane_split_direction_vertical'
				path:        'workspace.pane_split_direction_vertical'
				source_line: 5456
			}
			files:       user
			source_line: 5453
		}),
		setting(SettingItem{
			title:       'Horizontal Split Direction'
			description: 'Direction to split horizontally.'
			field:       SettingField{
				json_path:   'pane_split_direction_horizontal'
				path:        'workspace.pane_split_direction_horizontal'
				source_line: 5475
			}
			files:       user
			source_line: 5472
		}),
	]
}

// Translated from page_data.rs:4173.
pub fn window_and_layout_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << layout_status_bar_section(cx)
	items << layout_title_bar_section(cx)
	items << layout_tab_bar_section(cx)
	items << layout_tab_settings_section(cx)
	items << layout_preview_tabs_section(cx)
	items << layout_layout_section(cx)
	items << layout_window_section(cx)
	items << layout_pane_modifiers_section(cx)
	items << layout_pane_split_direction_section(cx)
	return SettingsPage{
		title: 'Window & Layout'
		items: items
	}
}
