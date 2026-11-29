// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Metadata and lens wiring translated from the pinned page_data.rs source.

// page_data.rs:1787 — autosave$
fn editor_auto_save_section_field_1787() SettingItem {
	return SettingItem{
		source_line: 1787
		title:       'Auto Save Mode'
		description: 'When to auto save buffer changes.'
		field:       SettingField{
			source_line: 1787
			json_path:   'autosave\$'
			pick_fn:     editor_auto_save_mode_pick
			write_fn:    editor_auto_save_mode_write
		}
		files:       user
	}
}

// page_data.rs:1844 — autosave.after_delay.milliseconds
fn editor_auto_save_section_field_1844() SettingItem {
	return SettingItem{
		source_line: 1844
		title:       'Delay (milliseconds)'
		description: 'Save after inactivity period (in milliseconds).'
		field:       SettingField{
			source_line: 1844
			json_path:   'autosave.after_delay.milliseconds'
			pick_fn:     editor_auto_save_delay_pick
			write_fn:    editor_auto_save_delay_write
		}
		files:       user
	}
}

// page_data.rs:1887 — which_key.enabled
fn editor_which_key_section_field_1887() SettingItem {
	return SettingItem{
		source_line: 1887
		title:       'Show Which-key Menu'
		description: 'Display the which-key menu with matching bindings while a multi-stroke binding is pending. The pending keystrokes indicator remains visible, but its binding preview popover is disabled.'
		field:       SettingField{
			source_line: 1887
			json_path:   'which_key.enabled'
			path:        'which_key.enabled'
		}
		files:       user
	}
}

// page_data.rs:1906 — which_key.delay_ms
fn editor_which_key_section_field_1906() SettingItem {
	return SettingItem{
		source_line: 1906
		title:       'Menu Delay'
		description: 'Delay in milliseconds before the which-key menu appears.'
		field:       SettingField{
			source_line: 1906
			json_path:   'which_key.delay_ms'
			path:        'which_key.delay_ms'
		}
		files:       user
	}
}

// page_data.rs:1931 — double_click_in_multibuffer
fn editor_multibuffer_section_field_1931() SettingItem {
	return SettingItem{
		source_line: 1931
		title:       'Double Click In Multibuffer'
		description: 'What to do when multibuffer is double-clicked in some of its excerpts.'
		field:       SettingField{
			source_line: 1931
			json_path:   'double_click_in_multibuffer'
			path:        'editor.double_click_in_multibuffer'
		}
		files:       user
	}
}

// page_data.rs:1947 — expand_excerpt_lines
fn editor_multibuffer_section_field_1947() SettingItem {
	return SettingItem{
		source_line: 1947
		title:       'Expand Excerpt Lines'
		description: 'How many lines to expand the multibuffer excerpts by default.'
		field:       SettingField{
			source_line: 1947
			json_path:   'expand_excerpt_lines'
			path:        'editor.expand_excerpt_lines'
		}
		files:       user
	}
}

// page_data.rs:1961 — excerpt_context_lines
fn editor_multibuffer_section_field_1961() SettingItem {
	return SettingItem{
		source_line: 1961
		title:       'Excerpt Context Lines'
		description: 'How many lines of context to provide in multibuffer excerpts by default.'
		field:       SettingField{
			source_line: 1961
			json_path:   'excerpt_context_lines'
			path:        'editor.excerpt_context_lines'
		}
		files:       user
	}
}

// page_data.rs:1975 — outline_panel.expand_outlines_with_depth
fn editor_multibuffer_section_field_1975() SettingItem {
	return SettingItem{
		source_line: 1975
		title:       'Expand Outlines With Depth'
		description: 'Default depth to expand outline items in the current file.'
		field:       SettingField{
			source_line: 1975
			json_path:   'outline_panel.expand_outlines_with_depth'
			path:        'outline_panel.expand_outlines_with_depth'
		}
		files:       user
	}
}

// page_data.rs:1999 — diff_view_style
fn editor_multibuffer_section_field_1999() SettingItem {
	return SettingItem{
		source_line: 1999
		title:       'Diff View Style'
		description: 'How to display diffs in the editor.'
		field:       SettingField{
			source_line: 1999
			json_path:   'diff_view_style'
			path:        'editor.diff_view_style'
		}
		files:       user
	}
}

// page_data.rs:2013 — minimum_split_diff_width
fn editor_multibuffer_section_field_2013() SettingItem {
	return SettingItem{
		source_line: 2013
		title:       'Minimum Split Diff Width'
		description: 'The minimum width (in columns) at which the split diff view is used. When the editor is narrower, the diff view automatically switches to unified mode. Set to 0 to disable.'
		field:       SettingField{
			source_line: 2013
			json_path:   'minimum_split_diff_width'
			path:        'editor.minimum_split_diff_width'
		}
		files:       user
	}
}

// page_data.rs:2035 — scroll_beyond_last_line
fn editor_scrolling_section_field_2035() SettingItem {
	return SettingItem{
		source_line: 2035
		title:       'Scroll Beyond Last Line'
		description: 'Whether the editor will scroll beyond the last line.'
		field:       SettingField{
			source_line: 2035
			json_path:   'scroll_beyond_last_line'
			path:        'editor.scroll_beyond_last_line'
		}
		files:       user
	}
}

// page_data.rs:2051 — vertical_scroll_margin
fn editor_scrolling_section_field_2051() SettingItem {
	return SettingItem{
		source_line: 2051
		title:       'Vertical Scroll Margin'
		description: 'The number of lines to keep above/below the cursor when auto-scrolling.'
		field:       SettingField{
			source_line: 2051
			json_path:   'vertical_scroll_margin'
			path:        'editor.vertical_scroll_margin'
		}
		files:       user
	}
}

// page_data.rs:2067 — horizontal_scroll_margin
fn editor_scrolling_section_field_2067() SettingItem {
	return SettingItem{
		source_line: 2067
		title:       'Horizontal Scroll Margin'
		description: 'The number of characters to keep on either side when scrolling with the mouse.'
		field:       SettingField{
			source_line: 2067
			json_path:   'horizontal_scroll_margin'
			path:        'editor.horizontal_scroll_margin'
		}
		files:       user
	}
}

// page_data.rs:2083 — scroll_sensitivity
fn editor_scrolling_section_field_2083() SettingItem {
	return SettingItem{
		source_line: 2083
		title:       'Scroll Sensitivity'
		description: 'Scroll sensitivity multiplier for both horizontal and vertical scrolling.'
		field:       SettingField{
			source_line: 2083
			json_path:   'scroll_sensitivity'
			path:        'editor.scroll_sensitivity'
		}
		files:       user
	}
}

// page_data.rs:2097 — mouse_wheel_zoom
fn editor_scrolling_section_field_2097() SettingItem {
	return SettingItem{
		source_line: 2097
		title:       'Mouse Wheel Zoom'
		description: 'Whether to zoom the editor font size with the mouse wheel while holding the primary modifier key.'
		field:       SettingField{
			source_line: 2097
			json_path:   'mouse_wheel_zoom'
			path:        'editor.mouse_wheel_zoom'
		}
		files:       user
	}
}

// page_data.rs:2111 — fast_scroll_sensitivity
fn editor_scrolling_section_field_2111() SettingItem {
	return SettingItem{
		source_line: 2111
		title:       'Fast Scroll Sensitivity'
		description: 'Fast scroll sensitivity multiplier for both horizontal and vertical scrolling.'
		field:       SettingField{
			source_line: 2111
			json_path:   'fast_scroll_sensitivity'
			path:        'editor.fast_scroll_sensitivity'
		}
		files:       user
	}
}

// page_data.rs:2127 — autoscroll_on_clicks
fn editor_scrolling_section_field_2127() SettingItem {
	return SettingItem{
		source_line: 2127
		title:       'Autoscroll On Clicks'
		description: 'Whether to scroll when clicking near the edge of the visible text area.'
		field:       SettingField{
			source_line: 2127
			json_path:   'autoscroll_on_clicks'
			path:        'editor.autoscroll_on_clicks'
		}
		files:       user
	}
}

// page_data.rs:2141 — sticky_scroll.enabled
fn editor_scrolling_section_field_2141() SettingItem {
	return SettingItem{
		source_line: 2141
		title:       'Sticky Scroll'
		description: 'Whether to stick scopes to the top of the editor'
		field:       SettingField{
			source_line: 2141
			json_path:   'sticky_scroll.enabled'
			path:        'editor.sticky_scroll.enabled'
		}
		files:       user
	}
}

// page_data.rs:2171 — auto_signature_help
fn editor_signature_help_section_field_2171() SettingItem {
	return SettingItem{
		source_line: 2171
		title:       'Auto Signature Help'
		description: 'Automatically show a signature help pop-up.'
		field:       SettingField{
			source_line: 2171
			json_path:   'auto_signature_help'
			path:        'editor.auto_signature_help'
		}
		files:       user
	}
}

// page_data.rs:2185 — show_signature_help_after_edits
fn editor_signature_help_section_field_2185() SettingItem {
	return SettingItem{
		source_line: 2185
		title:       'Show Signature Help After Edits'
		description: 'Show the signature help pop-up after completions or bracket pairs are inserted.'
		field:       SettingField{
			source_line: 2185
			json_path:   'show_signature_help_after_edits'
			path:        'editor.show_signature_help_after_edits'
		}
		files:       user
	}
}

// page_data.rs:2204 — snippet_sort_order
fn editor_signature_help_section_field_2204() SettingItem {
	return SettingItem{
		source_line: 2204
		title:       'Snippet Sort Order'
		description: 'Determines how snippets are sorted relative to other completion items.'
		field:       SettingField{
			source_line: 2204
			json_path:   'snippet_sort_order'
			path:        'editor.snippet_sort_order'
		}
		files:       user
	}
}

// page_data.rs:2224 — hover_popover_enabled
fn editor_hover_popover_section_field_2224() SettingItem {
	return SettingItem{
		source_line: 2224
		title:       'Enabled'
		description: 'Show the informational hover box when moving the mouse over symbols in the editor.'
		field:       SettingField{
			source_line: 2224
			json_path:   'hover_popover_enabled'
			path:        'editor.hover_popover_enabled'
		}
		files:       user
	}
}

// page_data.rs:2239 — hover_popover_delay
fn editor_hover_popover_section_field_2239() SettingItem {
	return SettingItem{
		source_line: 2239
		title:       'Delay'
		description: 'Time to wait in milliseconds before showing the informational hover box.'
		field:       SettingField{
			source_line: 2239
			json_path:   'hover_popover_delay'
			path:        'editor.hover_popover_delay'
		}
		files:       user
	}
}

// page_data.rs:2253 — hover_popover_sticky
fn editor_hover_popover_section_field_2253() SettingItem {
	return SettingItem{
		source_line: 2253
		title:       'Sticky'
		description: 'Whether the hover popover sticks when the mouse moves toward it, allowing interaction with its contents.'
		field:       SettingField{
			source_line: 2253
			json_path:   'hover_popover_sticky'
			path:        'editor.hover_popover_sticky'
		}
		files:       user
	}
}

// page_data.rs:2268 — hover_popover_hiding_delay
fn editor_hover_popover_section_field_2268() SettingItem {
	return SettingItem{
		source_line: 2268
		title:       'Hiding Delay'
		description: 'Time to wait in milliseconds before hiding the hover popover after the mouse moves away.'
		field:       SettingField{
			source_line: 2268
			json_path:   'hover_popover_hiding_delay'
			path:        'editor.hover_popover_hiding_delay'
		}
		files:       user
	}
}

// page_data.rs:2290 — drag_and_drop_selection.enabled
fn editor_drag_and_drop_selection_section_field_2290() SettingItem {
	return SettingItem{
		source_line: 2290
		title:       'Enabled'
		description: 'Enable drag and drop selection.'
		field:       SettingField{
			source_line: 2290
			json_path:   'drag_and_drop_selection.enabled'
			path:        'editor.drag_and_drop_selection.enabled'
		}
		files:       user
	}
}

// page_data.rs:2314 — drag_and_drop_selection.delay
fn editor_drag_and_drop_selection_section_field_2314() SettingItem {
	return SettingItem{
		source_line: 2314
		title:       'Delay'
		description: 'Delay in milliseconds before drag and drop selection starts.'
		field:       SettingField{
			source_line: 2314
			json_path:   'drag_and_drop_selection.delay'
			path:        'editor.drag_and_drop_selection.delay'
		}
		files:       user
	}
}

// page_data.rs:2344 — gutter.line_numbers
fn editor_gutter_section_field_2344() SettingItem {
	return SettingItem{
		source_line: 2344
		title:       'Show Line Numbers'
		description: 'Show line numbers in the gutter.'
		field:       SettingField{
			source_line: 2344
			json_path:   'gutter.line_numbers'
			path:        'editor.gutter.line_numbers'
		}
		files:       user
	}
}

// page_data.rs:2368 — relative_line_numbers
fn editor_gutter_section_field_2368() SettingItem {
	return SettingItem{
		source_line: 2368
		title:       'Relative Line Numbers'
		description: 'Controls line number display in the editor\'s gutter. "disabled" shows absolute line numbers, "enabled" shows relative line numbers for each absolute line, and "wrapped" shows relative line numbers for every line, absolute or wrapped.'
		field:       SettingField{
			source_line: 2368
			json_path:   'relative_line_numbers'
			path:        'editor.relative_line_numbers'
		}
		files:       user
	}
}

// page_data.rs:2382 — gutter.runnables
fn editor_gutter_section_field_2382() SettingItem {
	return SettingItem{
		source_line: 2382
		title:       'Show Runnables'
		description: 'Show runnable buttons in the gutter.'
		field:       SettingField{
			source_line: 2382
			json_path:   'gutter.runnables'
			path:        'editor.gutter.runnables'
		}
		files:       user
	}
}

// page_data.rs:2406 — gutter.breakpoints
fn editor_gutter_section_field_2406() SettingItem {
	return SettingItem{
		source_line: 2406
		title:       'Show Breakpoints'
		description: 'Show breakpoints in the gutter.'
		field:       SettingField{
			source_line: 2406
			json_path:   'gutter.breakpoints'
			path:        'editor.gutter.breakpoints'
		}
		files:       user
	}
}

// page_data.rs:2430 — gutter.bookmarks
fn editor_gutter_section_field_2430() SettingItem {
	return SettingItem{
		source_line: 2430
		title:       'Show Bookmarks'
		description: 'Show bookmarks in the gutter.'
		field:       SettingField{
			source_line: 2430
			json_path:   'gutter.bookmarks'
			path:        'editor.gutter.bookmarks'
		}
		files:       user
	}
}

// page_data.rs:2454 — gutter.folds
fn editor_gutter_section_field_2454() SettingItem {
	return SettingItem{
		source_line: 2454
		title:       'Show Folds'
		description: 'Show code folding controls in the gutter.'
		field:       SettingField{
			source_line: 2454
			json_path:   'gutter.folds'
			path:        'editor.gutter.folds'
		}
		files:       user
	}
}

// page_data.rs:2474 — gutter.min_line_number_digits
fn editor_gutter_section_field_2474() SettingItem {
	return SettingItem{
		source_line: 2474
		title:       'Min Line Number Digits'
		description: 'Minimum number of characters to reserve space for in the gutter.'
		field:       SettingField{
			source_line: 2474
			json_path:   'gutter.min_line_number_digits'
			path:        'editor.gutter.min_line_number_digits'
		}
		files:       user
	}
}

// page_data.rs:2499 — gutter.git_gutter_width$
fn editor_gutter_section_field_2499() SettingItem {
	return SettingItem{
		source_line: 2499
		title:       'Git Gutter Width'
		description: 'Width of the git diff indicators in the gutter. Default scales with the buffer font size.'
		field:       SettingField{
			source_line: 2499
			json_path:   'gutter.git_gutter_width\$'
			pick_fn:     editor_git_gutter_width_mode_pick
			write_fn:    editor_git_gutter_width_mode_write
		}
		files:       user
	}
}

// page_data.rs:2553 — gutter.git_gutter_width
fn editor_gutter_section_field_2553() SettingItem {
	return SettingItem{
		source_line: 2553
		title:       'Custom Width'
		description: 'Width in pixels of the git diff indicators.'
		field:       SettingField{
			source_line: 2553
			json_path:   'gutter.git_gutter_width'
			pick_fn:     editor_git_gutter_custom_width_pick
			write_fn:    editor_git_gutter_custom_width_write
		}
		files:       user
	}
}

// page_data.rs:2589 — inline_code_actions
fn editor_gutter_section_field_2589() SettingItem {
	return SettingItem{
		source_line: 2589
		title:       'Inline Code Actions'
		description: 'Show code action button at start of buffer line.'
		field:       SettingField{
			source_line: 2589
			json_path:   'inline_code_actions'
			path:        'editor.inline_code_actions'
		}
		files:       user
	}
}

// page_data.rs:2609 — scrollbar
fn editor_scrollbar_section_field_2609() SettingItem {
	return SettingItem{
		source_line: 2609
		title:       'Show'
		description: 'When to show the scrollbar in the editor.'
		field:       SettingField{
			source_line: 2609
			json_path:   'scrollbar'
			path:        'editor.scrollbar.show'
		}
		files:       user
	}
}

// page_data.rs:2629 — scrollbar.cursors
fn editor_scrollbar_section_field_2629() SettingItem {
	return SettingItem{
		source_line: 2629
		title:       'Cursors'
		description: 'Show cursor positions in the scrollbar.'
		field:       SettingField{
			source_line: 2629
			json_path:   'scrollbar.cursors'
			path:        'editor.scrollbar.cursors'
		}
		files:       user
	}
}

// page_data.rs:2649 — scrollbar.git_diff
fn editor_scrollbar_section_field_2649() SettingItem {
	return SettingItem{
		source_line: 2649
		title:       'Git Diff'
		description: 'Show Git diff indicators in the scrollbar.'
		field:       SettingField{
			source_line: 2649
			json_path:   'scrollbar.git_diff'
			path:        'editor.scrollbar.git_diff'
		}
		files:       user
	}
}

// page_data.rs:2674 — scrollbar.search_results
fn editor_scrollbar_section_field_2674() SettingItem {
	return SettingItem{
		source_line: 2674
		title:       'Search Results'
		description: 'Show buffer search result indicators in the scrollbar.'
		field:       SettingField{
			source_line: 2674
			json_path:   'scrollbar.search_results'
			path:        'editor.scrollbar.search_results'
		}
		files:       user
	}
}

// page_data.rs:2699 — scrollbar.selected_text
fn editor_scrollbar_section_field_2699() SettingItem {
	return SettingItem{
		source_line: 2699
		title:       'Selected Text'
		description: 'Show selected text occurrences in the scrollbar.'
		field:       SettingField{
			source_line: 2699
			json_path:   'scrollbar.selected_text'
			path:        'editor.scrollbar.selected_text'
		}
		files:       user
	}
}

// page_data.rs:2724 — scrollbar.selected_symbol
fn editor_scrollbar_section_field_2724() SettingItem {
	return SettingItem{
		source_line: 2724
		title:       'Selected Symbol'
		description: 'Show selected symbol occurrences in the scrollbar.'
		field:       SettingField{
			source_line: 2724
			json_path:   'scrollbar.selected_symbol'
			path:        'editor.scrollbar.selected_symbol'
		}
		files:       user
	}
}

// page_data.rs:2749 — scrollbar.diagnostics
fn editor_scrollbar_section_field_2749() SettingItem {
	return SettingItem{
		source_line: 2749
		title:       'Diagnostics'
		description: 'Which diagnostic indicators to show in the scrollbar.'
		field:       SettingField{
			source_line: 2749
			json_path:   'scrollbar.diagnostics'
			path:        'editor.scrollbar.diagnostics'
		}
		files:       user
	}
}

// page_data.rs:2774 — scrollbar.axes.horizontal
fn editor_scrollbar_section_field_2774() SettingItem {
	return SettingItem{
		source_line: 2774
		title:       'Horizontal Scrollbar'
		description: 'When false, forcefully disables the horizontal scrollbar.'
		field:       SettingField{
			source_line: 2774
			json_path:   'scrollbar.axes.horizontal'
			path:        'editor.scrollbar.axes.horizontal'
		}
		files:       user
	}
}

// page_data.rs:2803 — scrollbar.axes.vertical
fn editor_scrollbar_section_field_2803() SettingItem {
	return SettingItem{
		source_line: 2803
		title:       'Vertical Scrollbar'
		description: 'When false, forcefully disables the vertical scrollbar.'
		field:       SettingField{
			source_line: 2803
			json_path:   'scrollbar.axes.vertical'
			path:        'editor.scrollbar.axes.vertical'
		}
		files:       user
	}
}

// page_data.rs:2838 — minimap.show
fn editor_minimap_section_field_2838() SettingItem {
	return SettingItem{
		source_line: 2838
		title:       'Show'
		description: 'When to show the minimap in the editor.'
		field:       SettingField{
			source_line: 2838
			json_path:   'minimap.show'
			path:        'editor.minimap.show'
		}
		files:       user
	}
}

// page_data.rs:2854 — minimap.display_in
fn editor_minimap_section_field_2854() SettingItem {
	return SettingItem{
		source_line: 2854
		title:       'Display In'
		description: 'Where to show the minimap in the editor.'
		field:       SettingField{
			source_line: 2854
			json_path:   'minimap.display_in'
			path:        'editor.minimap.display_in'
		}
		files:       user
	}
}

// page_data.rs:2879 — minimap.thumb
fn editor_minimap_section_field_2879() SettingItem {
	return SettingItem{
		source_line: 2879
		title:       'Thumb'
		description: 'When to show the minimap thumb.'
		field:       SettingField{
			source_line: 2879
			json_path:   'minimap.thumb'
			path:        'editor.minimap.thumb'
		}
		files:       user
	}
}

// page_data.rs:2899 — minimap.thumb_border
fn editor_minimap_section_field_2899() SettingItem {
	return SettingItem{
		source_line: 2899
		title:       'Thumb Border'
		description: "Border style for the minimap's scrollbar thumb."
		field:       SettingField{
			source_line: 2899
			json_path:   'minimap.thumb_border'
			path:        'editor.minimap.thumb_border'
		}
		files:       user
	}
}

// page_data.rs:2924 — minimap.current_line_highlight
fn editor_minimap_section_field_2924() SettingItem {
	return SettingItem{
		source_line: 2924
		title:       'Current Line Highlight'
		description: 'How to highlight the current line in the minimap.'
		field:       SettingField{
			source_line:    2924
			json_path:      'minimap.current_line_highlight'
			path:           'editor.minimap.current_line_highlight'
			fallback_paths: ['editor.current_line_highlight']
		}
		files:       user
	}
}

// page_data.rs:2949 — minimap.max_width_columns
fn editor_minimap_section_field_2949() SettingItem {
	return SettingItem{
		source_line: 2949
		title:       'Max Width Columns'
		description: 'Maximum number of columns to display in the minimap.'
		field:       SettingField{
			source_line: 2949
			json_path:   'minimap.max_width_columns'
			path:        'editor.minimap.max_width_columns'
		}
		files:       user
	}
}

// page_data.rs:2980 — toolbar.breadcrumbs
fn editor_toolbar_section_field_2980() SettingItem {
	return SettingItem{
		source_line: 2980
		title:       'Breadcrumbs'
		description: 'Show breadcrumbs.'
		field:       SettingField{
			source_line: 2980
			json_path:   'toolbar.breadcrumbs'
			path:        'editor.toolbar.breadcrumbs'
		}
		files:       user
	}
}

// page_data.rs:3005 — toolbar.quick_actions
fn editor_toolbar_section_field_3005() SettingItem {
	return SettingItem{
		source_line: 3005
		title:       'Quick Actions'
		description: 'Show quick action buttons (e.g., search, selection, editor controls, etc.).'
		field:       SettingField{
			source_line: 3005
			json_path:   'toolbar.quick_actions'
			path:        'editor.toolbar.quick_actions'
		}
		files:       user
	}
}

// page_data.rs:3030 — toolbar.selections_menu
fn editor_toolbar_section_field_3030() SettingItem {
	return SettingItem{
		source_line: 3030
		title:       'Selections Menu'
		description: 'Show the selections menu in the editor toolbar.'
		field:       SettingField{
			source_line: 3030
			json_path:   'toolbar.selections_menu'
			path:        'editor.toolbar.selections_menu'
		}
		files:       user
	}
}

// page_data.rs:3055 — toolbar.agent_review
fn editor_toolbar_section_field_3055() SettingItem {
	return SettingItem{
		source_line: 3055
		title:       'Agent Review'
		description: 'Show agent review buttons in the editor toolbar.'
		field:       SettingField{
			source_line: 3055
			json_path:   'toolbar.agent_review'
			path:        'editor.toolbar.agent_review'
		}
		files:       user
	}
}

// page_data.rs:3080 — toolbar.code_actions
fn editor_toolbar_section_field_3080() SettingItem {
	return SettingItem{
		source_line: 3080
		title:       'Code Actions'
		description: 'Show code action buttons in the editor toolbar.'
		field:       SettingField{
			source_line: 3080
			json_path:   'toolbar.code_actions'
			path:        'editor.toolbar.code_actions'
		}
		files:       user
	}
}

// page_data.rs:3111 — vim.default_mode
fn editor_vim_settings_section_field_3111() SettingItem {
	return SettingItem{
		source_line: 3111
		title:       'Default Mode'
		description: 'The default mode when Vim starts.'
		field:       SettingField{
			source_line: 3111
			json_path:   'vim.default_mode'
			path:        'vim.default_mode'
		}
		files:       user
	}
}

// page_data.rs:3125 — vim.toggle_relative_line_numbers
fn editor_vim_settings_section_field_3125() SettingItem {
	return SettingItem{
		source_line: 3125
		title:       'Toggle Relative Line Numbers'
		description: 'Toggle relative line numbers in Vim mode.'
		field:       SettingField{
			source_line: 3125
			json_path:   'vim.toggle_relative_line_numbers'
			path:        'vim.toggle_relative_line_numbers'
		}
		files:       user
	}
}

// page_data.rs:3148 — vim.use_system_clipboard
fn editor_vim_settings_section_field_3148() SettingItem {
	return SettingItem{
		source_line: 3148
		title:       'Use System Clipboard'
		description: 'Controls when to use system clipboard in Vim mode.'
		field:       SettingField{
			source_line: 3148
			json_path:   'vim.use_system_clipboard'
			path:        'vim.use_system_clipboard'
		}
		files:       user
	}
}

// page_data.rs:3167 — vim.use_smartcase_find
fn editor_vim_settings_section_field_3167() SettingItem {
	return SettingItem{
		source_line: 3167
		title:       'Use Smartcase Find'
		description: 'Enable smartcase searching in Vim mode.'
		field:       SettingField{
			source_line: 3167
			json_path:   'vim.use_smartcase_find'
			path:        'vim.use_smartcase_find'
		}
		files:       user
	}
}

// page_data.rs:3186 — vim.gdefault
fn editor_vim_settings_section_field_3186() SettingItem {
	return SettingItem{
		source_line: 3186
		title:       'Global Substitution Default'
		description: "When enabled, the :substitute command replaces all matches in a line by default. The 'g' flag then toggles this behavior."
		field:       SettingField{
			source_line: 3186
			json_path:   'vim.gdefault'
			path:        'vim.gdefault'
		}
		files:       user
	}
}

// page_data.rs:3200 — vim.highlight_on_yank_duration
fn editor_vim_settings_section_field_3200() SettingItem {
	return SettingItem{
		source_line: 3200
		title:       'Highlight on Yank Duration'
		description: 'Duration in milliseconds to highlight yanked text in Vim mode.'
		field:       SettingField{
			source_line: 3200
			json_path:   'vim.highlight_on_yank_duration'
			path:        'vim.highlight_on_yank_duration'
		}
		files:       user
	}
}

// page_data.rs:3223 — vim.use_regex_search
fn editor_vim_settings_section_field_3223() SettingItem {
	return SettingItem{
		source_line: 3223
		title:       'Regex Search'
		description: 'Use regex search by default in Vim search.'
		field:       SettingField{
			source_line: 3223
			json_path:   'vim.use_regex_search'
			path:        'vim.use_regex_search'
		}
		files:       user
	}
}

// page_data.rs:3242 — vim.show_edit_predictions_in_normal_mode
fn editor_vim_settings_section_field_3242() SettingItem {
	return SettingItem{
		source_line: 3242
		title:       'Show Edit Predictions in Normal Mode'
		description: 'Whether edit predictions are shown in normal mode. By default, edit predictions are only shown in insert and replace modes.'
		field:       SettingField{
			source_line: 3242
			json_path:   'vim.show_edit_predictions_in_normal_mode'
			path:        'vim.show_edit_predictions_in_normal_mode'
		}
		files:       user
	}
}

// page_data.rs:3265 — vim.cursor_shape.normal
fn editor_vim_settings_section_field_3265() SettingItem {
	return SettingItem{
		source_line: 3265
		title:       'Cursor Shape - Normal Mode'
		description: 'Cursor shape for normal mode.'
		field:       SettingField{
			source_line: 3265
			json_path:   'vim.cursor_shape.normal'
			path:        'vim.cursor_shape.normal'
		}
		files:       user
	}
}

// page_data.rs:3292 — vim.cursor_shape.insert
fn editor_vim_settings_section_field_3292() SettingItem {
	return SettingItem{
		source_line: 3292
		title:       'Cursor Shape - Insert Mode'
		description: "Cursor shape for insert mode. Inherit uses the editor's cursor shape."
		field:       SettingField{
			source_line: 3292
			json_path:   'vim.cursor_shape.insert'
			path:        'vim.cursor_shape.insert'
		}
		files:       user
	}
}

// page_data.rs:3319 — vim.cursor_shape.replace
fn editor_vim_settings_section_field_3319() SettingItem {
	return SettingItem{
		source_line: 3319
		title:       'Cursor Shape - Replace Mode'
		description: 'Cursor shape for replace mode.'
		field:       SettingField{
			source_line: 3319
			json_path:   'vim.cursor_shape.replace'
			path:        'vim.cursor_shape.replace'
		}
		files:       user
	}
}

// page_data.rs:3346 — vim.cursor_shape.visual
fn editor_vim_settings_section_field_3346() SettingItem {
	return SettingItem{
		source_line: 3346
		title:       'Cursor Shape - Visual Mode'
		description: 'Cursor shape for visual mode.'
		field:       SettingField{
			source_line: 3346
			json_path:   'vim.cursor_shape.visual'
			path:        'vim.cursor_shape.visual'
		}
		files:       user
	}
}

// page_data.rs:3373 — vim.custom_digraphs
fn editor_vim_settings_section_field_3373() SettingItem {
	return SettingItem{
		source_line: 3373
		title:       'Custom Digraphs'
		description: 'Custom digraph mappings for Vim mode.'
		field:       SettingField{
			source_line:   3373
			json_path:     'vim.custom_digraphs'
			path:          'vim.custom_digraphs'
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:1786
fn editor_auto_save_dynamic() DynamicItem {
	return DynamicItem{
		source_line:       1786
		discriminant:      editor_auto_save_section_field_1787()
		pick_discriminant: editor_auto_save_discriminant
		fields:            [
			[]SettingItem{},
			[editor_auto_save_section_field_1844()],
			[]SettingItem{},
			[]SettingItem{},
		]
	}
}

// page_data.rs:2498
fn editor_git_gutter_width_dynamic() DynamicItem {
	return DynamicItem{
		source_line:       2498
		discriminant:      editor_gutter_section_field_2499()
		pick_discriminant: editor_git_gutter_width_discriminant
		fields:            [
			[]SettingItem{},
			[editor_gutter_section_field_2553()],
		]
	}
}

// page_data.rs:1783
fn editor_auto_save_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Auto Save'),
		dynamic(editor_auto_save_dynamic()),
	]
}

// page_data.rs:1884
fn editor_which_key_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Which-key Menu'),
		setting(editor_which_key_section_field_1887()),
		setting(editor_which_key_section_field_1906()),
	]
}

// page_data.rs:1928
fn editor_multibuffer_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Multibuffer'),
		setting(editor_multibuffer_section_field_1931()),
		setting(editor_multibuffer_section_field_1947()),
		setting(editor_multibuffer_section_field_1961()),
		setting(editor_multibuffer_section_field_1975()),
		setting(editor_multibuffer_section_field_1999()),
		setting(editor_multibuffer_section_field_2013()),
	]
}

// page_data.rs:2032
fn editor_scrolling_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Scrolling'),
		setting(editor_scrolling_section_field_2035()),
		setting(editor_scrolling_section_field_2051()),
		setting(editor_scrolling_section_field_2067()),
		setting(editor_scrolling_section_field_2083()),
		setting(editor_scrolling_section_field_2097()),
		setting(editor_scrolling_section_field_2111()),
		setting(editor_scrolling_section_field_2127()),
		setting(editor_scrolling_section_field_2141()),
	]
}

// page_data.rs:2168
fn editor_signature_help_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Signature Help'),
		setting(editor_signature_help_section_field_2171()),
		setting(editor_signature_help_section_field_2185()),
		setting(editor_signature_help_section_field_2204()),
	]
}

// page_data.rs:2221
fn editor_hover_popover_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Hover Popover'),
		setting(editor_hover_popover_section_field_2224()),
		setting(editor_hover_popover_section_field_2239()),
		setting(editor_hover_popover_section_field_2253()),
		setting(editor_hover_popover_section_field_2268()),
	]
}

// page_data.rs:2287
fn editor_drag_and_drop_selection_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Drag And Drop Selection'),
		setting(editor_drag_and_drop_selection_section_field_2290()),
		setting(editor_drag_and_drop_selection_section_field_2314()),
	]
}

// page_data.rs:2341
fn editor_gutter_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Gutter'),
		setting(editor_gutter_section_field_2344()),
		setting(editor_gutter_section_field_2368()),
		setting(editor_gutter_section_field_2382()),
		setting(editor_gutter_section_field_2406()),
		setting(editor_gutter_section_field_2430()),
		setting(editor_gutter_section_field_2454()),
		setting(editor_gutter_section_field_2474()),
		dynamic(editor_git_gutter_width_dynamic()),
		setting(editor_gutter_section_field_2589()),
	]
}

// page_data.rs:2606
fn editor_scrollbar_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Scrollbar'),
		setting(editor_scrollbar_section_field_2609()),
		setting(editor_scrollbar_section_field_2629()),
		setting(editor_scrollbar_section_field_2649()),
		setting(editor_scrollbar_section_field_2674()),
		setting(editor_scrollbar_section_field_2699()),
		setting(editor_scrollbar_section_field_2724()),
		setting(editor_scrollbar_section_field_2749()),
		setting(editor_scrollbar_section_field_2774()),
		setting(editor_scrollbar_section_field_2803()),
	]
}

// page_data.rs:2835
fn editor_minimap_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Minimap'),
		setting(editor_minimap_section_field_2838()),
		setting(editor_minimap_section_field_2854()),
		setting(editor_minimap_section_field_2879()),
		setting(editor_minimap_section_field_2899()),
		setting(editor_minimap_section_field_2924()),
		setting(editor_minimap_section_field_2949()),
	]
}

// page_data.rs:2977
fn editor_toolbar_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Toolbar'),
		setting(editor_toolbar_section_field_2980()),
		setting(editor_toolbar_section_field_3005()),
		setting(editor_toolbar_section_field_3030()),
		setting(editor_toolbar_section_field_3055()),
		setting(editor_toolbar_section_field_3080()),
	]
}

// page_data.rs:3108
fn editor_vim_settings_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Vim'),
		setting(editor_vim_settings_section_field_3111()),
		setting(editor_vim_settings_section_field_3125()),
		setting(editor_vim_settings_section_field_3148()),
		setting(editor_vim_settings_section_field_3167()),
		setting(editor_vim_settings_section_field_3186()),
		setting(editor_vim_settings_section_field_3200()),
		setting(editor_vim_settings_section_field_3223()),
		setting(editor_vim_settings_section_field_3242()),
		setting(editor_vim_settings_section_field_3265()),
		setting(editor_vim_settings_section_field_3292()),
		setting(editor_vim_settings_section_field_3319()),
		setting(editor_vim_settings_section_field_3346()),
		setting(editor_vim_settings_section_field_3373()),
	]
}
