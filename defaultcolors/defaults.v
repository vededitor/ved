// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed contributors. V translation of crates/theme/src/default_colors.rs.
module defaultcolors

pub const added_color = Hsla{
	h: 134.0 / 360.0
	s: 0.55
	l: 0.40
	a: 1.0
}

pub const word_added_color = Hsla{
	h: 134.0 / 360.0
	s: 0.55
	l: 0.40
	a: 0.35
}

pub const modified_color = Hsla{
	h: 48.0 / 360.0
	s: 0.76
	l: 0.47
	a: 1.0
}

pub const removed_color = Hsla{
	h: 350.0 / 360.0
	s: 0.88
	l: 0.25
	a: 1.0
}

pub const word_deleted_color = Hsla{
	h: 350.0 / 360.0
	s: 0.88
	l: 0.25
	a: 0.80
}

// The default colors for the theme.
//
// Themes that do not specify all colors are refined off of these defaults.
// Returns the default colors for light themes.
//
// Themes that do not specify all colors are refined off of these defaults.
pub fn light() ThemeColors {
	system := default_system_colors()
	scales := default_color_scales()
	return ThemeColors{
		border:                                       neutral().light().step_6()
		border_variant:                               neutral().light().step_5()
		border_focused:                               scales.blue.light().step_5()
		border_selected:                              scales.blue.light().step_5()
		border_transparent:                           system.transparent
		border_disabled:                              neutral().light().step_3()
		elevated_surface_background:                  neutral().light().step_2()
		surface_background:                           neutral().light().step_2()
		background:                                   neutral().light().step_1()
		element_background:                           neutral().light().step_3()
		element_hover:                                neutral().light_alpha().step_4()
		element_active:                               neutral().light_alpha().step_5()
		element_selected:                             neutral().light_alpha().step_5()
		element_disabled:                             neutral().light_alpha().step_3()
		element_selection_background:                 scales.blue.light().step_3().alpha(0.25)
		drop_target_background:                       scales.blue.light_alpha().step_2()
		drop_target_border:                           neutral().light().step_12()
		ghost_element_background:                     system.transparent
		ghost_element_hover:                          neutral().light_alpha().step_3()
		ghost_element_active:                         neutral().light_alpha().step_4()
		ghost_element_selected:                       neutral().light_alpha().step_5()
		ghost_element_disabled:                       neutral().light_alpha().step_3()
		text:                                         neutral().light().step_12()
		text_muted:                                   neutral().light().step_10()
		text_placeholder:                             neutral().light().step_10()
		text_disabled:                                neutral().light().step_9()
		text_accent:                                  scales.blue.light().step_11()
		icon:                                         neutral().light().step_11()
		icon_muted:                                   neutral().light().step_10()
		icon_disabled:                                neutral().light().step_9()
		icon_placeholder:                             neutral().light().step_10()
		icon_accent:                                  scales.blue.light().step_11()
		debugger_accent:                              scales.red.light().step_10()
		status_bar_background:                        neutral().light().step_2()
		title_bar_background:                         neutral().light().step_2()
		title_bar_inactive_background:                neutral().light().step_3()
		toolbar_background:                           neutral().light().step_1()
		tab_bar_background:                           neutral().light().step_2()
		tab_inactive_background:                      neutral().light().step_2()
		tab_active_background:                        neutral().light().step_1()
		search_match_background:                      neutral().light().step_5()
		search_active_match_background:               neutral().light().step_7()
		panel_background:                             neutral().light().step_2()
		panel_focused_border:                         scales.blue.light().step_10()
		panel_indent_guide:                           neutral().light_alpha().step_5()
		panel_indent_guide_hover:                     neutral().light_alpha().step_6()
		panel_indent_guide_active:                    neutral().light_alpha().step_6()
		panel_overlay_background:                     neutral().light().step_2()
		panel_overlay_hover:                          neutral().light().step_4()
		pane_focused_border:                          scales.blue.light().step_5()
		pane_group_border:                            neutral().light().step_6()
		scrollbar_thumb_background:                   neutral().light_alpha().step_3()
		scrollbar_thumb_hover_background:             neutral().light_alpha().step_4()
		scrollbar_thumb_active_background:            neutral().light_alpha().step_5()
		scrollbar_thumb_border:                       transparent_black()
		scrollbar_track_background:                   transparent_black()
		scrollbar_track_border:                       neutral().light().step_5()
		minimap_thumb_background:                     neutral().light_alpha().step_3().alpha(0.7)
		minimap_thumb_hover_background:               neutral().light_alpha().step_4().alpha(0.7)
		minimap_thumb_active_background:              neutral().light_alpha().step_5().alpha(0.7)
		minimap_thumb_border:                         transparent_black()
		editor_foreground:                            neutral().light().step_12()
		editor_code_lens_foreground:                  none
		editor_background:                            neutral().light().step_1()
		editor_gutter_background:                     neutral().light().step_1()
		editor_subheader_background:                  neutral().light().step_2()
		editor_active_line_background:                neutral().light_alpha().step_3()
		editor_highlighted_line_background:           neutral().light_alpha().step_3()
		editor_debugger_active_line_background:       scales.yellow.dark_alpha().step_3()
		editor_line_number:                           neutral().light().step_10()
		editor_hover_line_number:                     neutral().light().step_12()
		editor_active_line_number:                    neutral().light().step_11()
		editor_invisible:                             neutral().light().step_10()
		editor_wrap_guide:                            neutral().light_alpha().step_7()
		editor_active_wrap_guide:                     neutral().light_alpha().step_8()
		editor_indent_guide:                          neutral().light_alpha().step_5()
		editor_indent_guide_active:                   neutral().light_alpha().step_6()
		editor_document_highlight_read_background:    neutral().light_alpha().step_3()
		editor_document_highlight_write_background:   neutral().light_alpha().step_4()
		editor_document_highlight_bracket_background: scales.green.light_alpha().step_5()
		editor_diff_hunk_added_background:            added_color.opacity(0.16)
		editor_diff_hunk_added_hollow_background:     added_color.opacity(0.08)
		editor_diff_hunk_added_hollow_border:         added_color.opacity(0.48)
		editor_diff_hunk_deleted_background:          removed_color.opacity(0.16)
		editor_diff_hunk_deleted_hollow_background:   removed_color.opacity(0.08)
		editor_diff_hunk_deleted_hollow_border:       removed_color.opacity(0.48)
		terminal_background:                          neutral().light().step_1()
		terminal_foreground:                          scales.black.light().step_12()
		terminal_bright_foreground:                   scales.black.light().step_11()
		terminal_dim_foreground:                      scales.black.light().step_10()
		terminal_ansi_background:                     neutral().light().step_1()
		terminal_ansi_bright_black:                   scales.black.light().step_11()
		terminal_ansi_bright_red:                     scales.red.light().step_10()
		terminal_ansi_bright_green:                   scales.green.light().step_10()
		terminal_ansi_bright_yellow:                  scales.yellow.light().step_10()
		terminal_ansi_bright_blue:                    scales.blue.light().step_10()
		terminal_ansi_bright_magenta:                 scales.violet.light().step_10()
		terminal_ansi_bright_cyan:                    scales.cyan.light().step_10()
		terminal_ansi_bright_white:                   neutral().light().step_11()
		terminal_ansi_black:                          scales.black.light().step_12()
		terminal_ansi_red:                            scales.red.light().step_11()
		terminal_ansi_green:                          scales.green.light().step_11()
		terminal_ansi_yellow:                         scales.yellow.light().step_11()
		terminal_ansi_blue:                           scales.blue.light().step_11()
		terminal_ansi_magenta:                        scales.violet.light().step_11()
		terminal_ansi_cyan:                           scales.cyan.light().step_11()
		terminal_ansi_white:                          neutral().light().step_12()
		terminal_ansi_dim_black:                      scales.black.light().step_11()
		terminal_ansi_dim_red:                        scales.red.light().step_10()
		terminal_ansi_dim_green:                      scales.green.light().step_10()
		terminal_ansi_dim_yellow:                     scales.yellow.light().step_10()
		terminal_ansi_dim_blue:                       scales.blue.light().step_10()
		terminal_ansi_dim_magenta:                    scales.violet.light().step_10()
		terminal_ansi_dim_cyan:                       scales.cyan.light().step_10()
		terminal_ansi_dim_white:                      neutral().light().step_11()
		link_text_hover:                              scales.orange.light().step_10()
		version_control_added:                        added_color
		version_control_deleted:                      removed_color
		version_control_modified:                     modified_color
		version_control_renamed:                      modified_color
		version_control_conflict:                     scales.orange.light().step_12()
		version_control_ignored:                      scales.gray.light().step_12()
		version_control_word_added:                   word_added_color
		version_control_word_deleted:                 word_deleted_color
		version_control_conflict_marker_ours:         scales.green.light().step_10().alpha(0.5)
		version_control_conflict_marker_theirs:       scales.blue.light().step_10().alpha(0.5)
		vim_normal_background:                        system.transparent
		vim_insert_background:                        system.transparent
		vim_replace_background:                       system.transparent
		vim_visual_background:                        system.transparent
		vim_visual_line_background:                   system.transparent
		vim_visual_block_background:                  system.transparent
		vim_yank_background:                          neutral().light_alpha().step_3()
		vim_helix_jump_label_foreground:              scales.red.light().step_9()
		vim_helix_normal_background:                  system.transparent
		vim_helix_select_background:                  system.transparent
		vim_normal_foreground:                        system.transparent
		vim_insert_foreground:                        system.transparent
		vim_replace_foreground:                       system.transparent
		vim_visual_foreground:                        system.transparent
		vim_visual_line_foreground:                   system.transparent
		vim_visual_block_foreground:                  system.transparent
		vim_helix_normal_foreground:                  system.transparent
		vim_helix_select_foreground:                  system.transparent
	}
}

// Returns the default colors for dark themes.
//
// Themes that do not specify all colors are refined off of these defaults.
pub fn dark() ThemeColors {
	system := default_system_colors()
	scales := default_color_scales()
	return ThemeColors{
		border:                                       neutral().dark().step_6()
		border_variant:                               neutral().dark().step_5()
		border_focused:                               scales.blue.dark().step_5()
		border_selected:                              scales.blue.dark().step_5()
		border_transparent:                           system.transparent
		border_disabled:                              neutral().dark().step_3()
		elevated_surface_background:                  neutral().dark().step_2()
		surface_background:                           neutral().dark().step_2()
		background:                                   neutral().dark().step_1()
		element_background:                           neutral().dark().step_3()
		element_hover:                                neutral().dark_alpha().step_4()
		element_active:                               neutral().dark_alpha().step_5()
		element_selected:                             neutral().dark_alpha().step_5()
		element_disabled:                             neutral().dark_alpha().step_3()
		element_selection_background:                 scales.blue.dark().step_3().alpha(0.25)
		drop_target_background:                       scales.blue.dark_alpha().step_2()
		drop_target_border:                           neutral().dark().step_12()
		ghost_element_background:                     system.transparent
		ghost_element_hover:                          neutral().dark_alpha().step_4()
		ghost_element_active:                         neutral().dark_alpha().step_5()
		ghost_element_selected:                       neutral().dark_alpha().step_5()
		ghost_element_disabled:                       neutral().dark_alpha().step_3()
		text:                                         neutral().dark().step_12()
		text_muted:                                   neutral().dark().step_11()
		text_placeholder:                             neutral().dark().step_10()
		text_disabled:                                neutral().dark().step_9()
		text_accent:                                  scales.blue.dark().step_11()
		icon:                                         neutral().dark().step_11()
		icon_muted:                                   neutral().dark().step_10()
		icon_disabled:                                neutral().dark().step_9()
		icon_placeholder:                             neutral().dark().step_10()
		icon_accent:                                  scales.blue.dark().step_11()
		debugger_accent:                              scales.red.light().step_10()
		status_bar_background:                        neutral().dark().step_2()
		title_bar_background:                         neutral().dark().step_2()
		title_bar_inactive_background:                neutral().dark().step_3()
		toolbar_background:                           neutral().dark().step_1()
		tab_bar_background:                           neutral().dark().step_2()
		tab_inactive_background:                      neutral().dark().step_2()
		tab_active_background:                        neutral().dark().step_1()
		search_match_background:                      neutral().dark().step_5()
		search_active_match_background:               neutral().dark().step_3()
		panel_background:                             neutral().dark().step_2()
		panel_focused_border:                         scales.blue.dark().step_8()
		panel_indent_guide:                           neutral().dark_alpha().step_4()
		panel_indent_guide_hover:                     neutral().dark_alpha().step_6()
		panel_indent_guide_active:                    neutral().dark_alpha().step_6()
		panel_overlay_background:                     neutral().dark().step_2()
		panel_overlay_hover:                          neutral().dark().step_4()
		pane_focused_border:                          scales.blue.dark().step_5()
		pane_group_border:                            neutral().dark().step_6()
		scrollbar_thumb_background:                   neutral().dark_alpha().step_3()
		scrollbar_thumb_hover_background:             neutral().dark_alpha().step_4()
		scrollbar_thumb_active_background:            neutral().dark_alpha().step_5()
		scrollbar_thumb_border:                       transparent_black()
		scrollbar_track_background:                   transparent_black()
		scrollbar_track_border:                       neutral().dark().step_5()
		minimap_thumb_background:                     neutral().dark_alpha().step_3().alpha(0.7)
		minimap_thumb_hover_background:               neutral().dark_alpha().step_4().alpha(0.7)
		minimap_thumb_active_background:              neutral().dark_alpha().step_5().alpha(0.7)
		minimap_thumb_border:                         transparent_black()
		editor_foreground:                            neutral().dark().step_12()
		editor_code_lens_foreground:                  none
		editor_background:                            neutral().dark().step_1()
		editor_gutter_background:                     neutral().dark().step_1()
		editor_subheader_background:                  neutral().dark().step_3()
		editor_active_line_background:                neutral().dark_alpha().step_3()
		editor_highlighted_line_background:           scales.yellow.dark_alpha().step_4()
		editor_debugger_active_line_background:       scales.yellow.dark_alpha().step_3()
		editor_line_number:                           neutral().dark_alpha().step_10()
		editor_hover_line_number:                     neutral().dark_alpha().step_12()
		editor_active_line_number:                    neutral().dark_alpha().step_11()
		editor_invisible:                             neutral().dark_alpha().step_4()
		editor_wrap_guide:                            neutral().dark_alpha().step_4()
		editor_active_wrap_guide:                     neutral().dark_alpha().step_4()
		editor_indent_guide:                          neutral().dark_alpha().step_4()
		editor_indent_guide_active:                   neutral().dark_alpha().step_6()
		editor_document_highlight_read_background:    neutral().dark_alpha().step_4()
		editor_document_highlight_write_background:   neutral().dark_alpha().step_4()
		editor_document_highlight_bracket_background: scales.green.dark_alpha().step_6()
		editor_diff_hunk_added_background:            added_color.opacity(0.12)
		editor_diff_hunk_added_hollow_background:     added_color.opacity(0.06)
		editor_diff_hunk_added_hollow_border:         added_color.opacity(0.36)
		editor_diff_hunk_deleted_background:          removed_color.opacity(0.12)
		editor_diff_hunk_deleted_hollow_background:   removed_color.opacity(0.06)
		editor_diff_hunk_deleted_hollow_border:       removed_color.opacity(0.36)
		terminal_background:                          neutral().dark().step_1()
		terminal_ansi_background:                     neutral().dark().step_1()
		terminal_foreground:                          scales.white.dark().step_12()
		terminal_bright_foreground:                   scales.white.dark().step_11()
		terminal_dim_foreground:                      scales.white.dark().step_10()
		terminal_ansi_black:                          scales.black.dark().step_12()
		terminal_ansi_bright_black:                   scales.black.dark().step_11()
		terminal_ansi_dim_black:                      scales.black.dark().step_10()
		terminal_ansi_red:                            scales.red.dark().step_11()
		terminal_ansi_bright_red:                     scales.red.dark().step_10()
		terminal_ansi_dim_red:                        scales.red.dark().step_9()
		terminal_ansi_green:                          scales.green.dark().step_11()
		terminal_ansi_bright_green:                   scales.green.dark().step_10()
		terminal_ansi_dim_green:                      scales.green.dark().step_9()
		terminal_ansi_yellow:                         scales.yellow.dark().step_11()
		terminal_ansi_bright_yellow:                  scales.yellow.dark().step_10()
		terminal_ansi_dim_yellow:                     scales.yellow.dark().step_9()
		terminal_ansi_blue:                           scales.blue.dark().step_11()
		terminal_ansi_bright_blue:                    scales.blue.dark().step_10()
		terminal_ansi_dim_blue:                       scales.blue.dark().step_9()
		terminal_ansi_magenta:                        scales.violet.dark().step_11()
		terminal_ansi_bright_magenta:                 scales.violet.dark().step_10()
		terminal_ansi_dim_magenta:                    scales.violet.dark().step_9()
		terminal_ansi_cyan:                           scales.cyan.dark().step_11()
		terminal_ansi_bright_cyan:                    scales.cyan.dark().step_10()
		terminal_ansi_dim_cyan:                       scales.cyan.dark().step_9()
		terminal_ansi_white:                          neutral().dark().step_12()
		terminal_ansi_bright_white:                   neutral().dark().step_11()
		terminal_ansi_dim_white:                      neutral().dark().step_10()
		link_text_hover:                              scales.orange.dark().step_10()
		version_control_added:                        added_color
		version_control_deleted:                      removed_color
		version_control_modified:                     modified_color
		version_control_renamed:                      modified_color
		version_control_conflict:                     scales.orange.dark().step_12()
		version_control_ignored:                      scales.gray.dark().step_12()
		version_control_word_added:                   word_added_color
		version_control_word_deleted:                 word_deleted_color
		version_control_conflict_marker_ours:         scales.green.dark().step_10().alpha(0.5)
		version_control_conflict_marker_theirs:       scales.blue.dark().step_10().alpha(0.5)
		vim_normal_background:                        system.transparent
		vim_insert_background:                        system.transparent
		vim_replace_background:                       system.transparent
		vim_visual_background:                        system.transparent
		vim_visual_line_background:                   system.transparent
		vim_visual_block_background:                  system.transparent
		vim_yank_background:                          neutral().dark_alpha().step_4()
		vim_helix_jump_label_foreground:              scales.red.dark().step_9()
		vim_helix_normal_background:                  system.transparent
		vim_helix_select_background:                  system.transparent
		vim_normal_foreground:                        system.transparent
		vim_insert_foreground:                        system.transparent
		vim_replace_foreground:                       system.transparent
		vim_visual_foreground:                        system.transparent
		vim_visual_line_foreground:                   system.transparent
		vim_visual_block_foreground:                  system.transparent
		vim_helix_normal_foreground:                  system.transparent
		vim_helix_select_foreground:                  system.transparent
	}
}
