// SPDX-License-Identifier: GPL-3.0-or-later
module themesettings

import modules.theme.themeschema

// Complete typed adapters for the translated schema; all color fields are kept.
pub struct StatusColors implements Copy {
pub mut:
	conflict               themeschema.Hsla
	conflict_background    themeschema.Hsla
	conflict_border        themeschema.Hsla
	created                themeschema.Hsla
	created_background     themeschema.Hsla
	created_border         themeschema.Hsla
	deleted                themeschema.Hsla
	deleted_background     themeschema.Hsla
	deleted_border         themeschema.Hsla
	error                  themeschema.Hsla
	error_background       themeschema.Hsla
	error_border           themeschema.Hsla
	hidden                 themeschema.Hsla
	hidden_background      themeschema.Hsla
	hidden_border          themeschema.Hsla
	hint                   themeschema.Hsla
	hint_background        themeschema.Hsla
	hint_border            themeschema.Hsla
	ignored                themeschema.Hsla
	ignored_background     themeschema.Hsla
	ignored_border         themeschema.Hsla
	info                   themeschema.Hsla
	info_background        themeschema.Hsla
	info_border            themeschema.Hsla
	modified               themeschema.Hsla
	modified_background    themeschema.Hsla
	modified_border        themeschema.Hsla
	predictive             themeschema.Hsla
	predictive_background  themeschema.Hsla
	predictive_border      themeschema.Hsla
	renamed                themeschema.Hsla
	renamed_background     themeschema.Hsla
	renamed_border         themeschema.Hsla
	success                themeschema.Hsla
	success_background     themeschema.Hsla
	success_border         themeschema.Hsla
	unreachable            themeschema.Hsla
	unreachable_background themeschema.Hsla
	unreachable_border     themeschema.Hsla
	warning                themeschema.Hsla
	warning_background     themeschema.Hsla
	warning_border         themeschema.Hsla
}

pub fn (mut colors StatusColors) refine(overrides &themeschema.StatusColorsRefinement) {
	if value := overrides.conflict { colors.conflict = value }
	if value := overrides.conflict_background { colors.conflict_background = value }
	if value := overrides.conflict_border { colors.conflict_border = value }
	if value := overrides.created { colors.created = value }
	if value := overrides.created_background { colors.created_background = value }
	if value := overrides.created_border { colors.created_border = value }
	if value := overrides.deleted { colors.deleted = value }
	if value := overrides.deleted_background { colors.deleted_background = value }
	if value := overrides.deleted_border { colors.deleted_border = value }
	if value := overrides.error { colors.error = value }
	if value := overrides.error_background { colors.error_background = value }
	if value := overrides.error_border { colors.error_border = value }
	if value := overrides.hidden { colors.hidden = value }
	if value := overrides.hidden_background { colors.hidden_background = value }
	if value := overrides.hidden_border { colors.hidden_border = value }
	if value := overrides.hint { colors.hint = value }
	if value := overrides.hint_background { colors.hint_background = value }
	if value := overrides.hint_border { colors.hint_border = value }
	if value := overrides.ignored { colors.ignored = value }
	if value := overrides.ignored_background { colors.ignored_background = value }
	if value := overrides.ignored_border { colors.ignored_border = value }
	if value := overrides.info { colors.info = value }
	if value := overrides.info_background { colors.info_background = value }
	if value := overrides.info_border { colors.info_border = value }
	if value := overrides.modified { colors.modified = value }
	if value := overrides.modified_background { colors.modified_background = value }
	if value := overrides.modified_border { colors.modified_border = value }
	if value := overrides.predictive { colors.predictive = value }
	if value := overrides.predictive_background { colors.predictive_background = value }
	if value := overrides.predictive_border { colors.predictive_border = value }
	if value := overrides.renamed { colors.renamed = value }
	if value := overrides.renamed_background { colors.renamed_background = value }
	if value := overrides.renamed_border { colors.renamed_border = value }
	if value := overrides.success { colors.success = value }
	if value := overrides.success_background { colors.success_background = value }
	if value := overrides.success_border { colors.success_border = value }
	if value := overrides.unreachable { colors.unreachable = value }
	if value := overrides.unreachable_background { colors.unreachable_background = value }
	if value := overrides.unreachable_border { colors.unreachable_border = value }
	if value := overrides.warning { colors.warning = value }
	if value := overrides.warning_background { colors.warning_background = value }
	if value := overrides.warning_border { colors.warning_border = value }
}

pub struct ThemeColors implements Copy {
pub mut:
	border                                       themeschema.Hsla
	border_variant                               themeschema.Hsla
	border_focused                               themeschema.Hsla
	border_selected                              themeschema.Hsla
	border_transparent                           themeschema.Hsla
	border_disabled                              themeschema.Hsla
	elevated_surface_background                  themeschema.Hsla
	surface_background                           themeschema.Hsla
	background                                   themeschema.Hsla
	element_background                           themeschema.Hsla
	element_hover                                themeschema.Hsla
	element_active                               themeschema.Hsla
	element_selected                             themeschema.Hsla
	element_disabled                             themeschema.Hsla
	element_selection_background                 themeschema.Hsla
	drop_target_background                       themeschema.Hsla
	drop_target_border                           themeschema.Hsla
	ghost_element_background                     themeschema.Hsla
	ghost_element_hover                          themeschema.Hsla
	ghost_element_active                         themeschema.Hsla
	ghost_element_selected                       themeschema.Hsla
	ghost_element_disabled                       themeschema.Hsla
	text                                         themeschema.Hsla
	text_muted                                   themeschema.Hsla
	text_placeholder                             themeschema.Hsla
	text_disabled                                themeschema.Hsla
	text_accent                                  themeschema.Hsla
	icon                                         themeschema.Hsla
	icon_muted                                   themeschema.Hsla
	icon_disabled                                themeschema.Hsla
	icon_placeholder                             themeschema.Hsla
	icon_accent                                  themeschema.Hsla
	debugger_accent                              themeschema.Hsla
	status_bar_background                        themeschema.Hsla
	title_bar_background                         themeschema.Hsla
	title_bar_inactive_background                themeschema.Hsla
	toolbar_background                           themeschema.Hsla
	tab_bar_background                           themeschema.Hsla
	tab_inactive_background                      themeschema.Hsla
	tab_active_background                        themeschema.Hsla
	search_match_background                      themeschema.Hsla
	search_active_match_background               themeschema.Hsla
	panel_background                             themeschema.Hsla
	panel_focused_border                         themeschema.Hsla
	panel_indent_guide                           themeschema.Hsla
	panel_indent_guide_hover                     themeschema.Hsla
	panel_indent_guide_active                    themeschema.Hsla
	panel_overlay_background                     themeschema.Hsla
	panel_overlay_hover                          themeschema.Hsla
	pane_focused_border                          themeschema.Hsla
	pane_group_border                            themeschema.Hsla
	scrollbar_thumb_background                   themeschema.Hsla
	scrollbar_thumb_hover_background             themeschema.Hsla
	scrollbar_thumb_active_background            themeschema.Hsla
	scrollbar_thumb_border                       themeschema.Hsla
	scrollbar_track_background                   themeschema.Hsla
	scrollbar_track_border                       themeschema.Hsla
	minimap_thumb_background                     themeschema.Hsla
	minimap_thumb_hover_background               themeschema.Hsla
	minimap_thumb_active_background              themeschema.Hsla
	minimap_thumb_border                         themeschema.Hsla
	editor_foreground                            themeschema.Hsla
	editor_code_lens_foreground                  themeschema.Hsla
	editor_background                            themeschema.Hsla
	editor_gutter_background                     themeschema.Hsla
	editor_subheader_background                  themeschema.Hsla
	editor_active_line_background                themeschema.Hsla
	editor_highlighted_line_background           themeschema.Hsla
	editor_debugger_active_line_background       themeschema.Hsla
	editor_line_number                           themeschema.Hsla
	editor_hover_line_number                     themeschema.Hsla
	editor_active_line_number                    themeschema.Hsla
	editor_invisible                             themeschema.Hsla
	editor_wrap_guide                            themeschema.Hsla
	editor_active_wrap_guide                     themeschema.Hsla
	editor_indent_guide                          themeschema.Hsla
	editor_indent_guide_active                   themeschema.Hsla
	editor_document_highlight_read_background    themeschema.Hsla
	editor_document_highlight_write_background   themeschema.Hsla
	editor_document_highlight_bracket_background themeschema.Hsla
	editor_diff_hunk_added_background            themeschema.Hsla
	editor_diff_hunk_added_hollow_background     themeschema.Hsla
	editor_diff_hunk_added_hollow_border         themeschema.Hsla
	editor_diff_hunk_deleted_background          themeschema.Hsla
	editor_diff_hunk_deleted_hollow_background   themeschema.Hsla
	editor_diff_hunk_deleted_hollow_border       themeschema.Hsla
	terminal_background                          themeschema.Hsla
	terminal_ansi_background                     themeschema.Hsla
	terminal_foreground                          themeschema.Hsla
	terminal_bright_foreground                   themeschema.Hsla
	terminal_dim_foreground                      themeschema.Hsla
	terminal_ansi_black                          themeschema.Hsla
	terminal_ansi_bright_black                   themeschema.Hsla
	terminal_ansi_dim_black                      themeschema.Hsla
	terminal_ansi_red                            themeschema.Hsla
	terminal_ansi_bright_red                     themeschema.Hsla
	terminal_ansi_dim_red                        themeschema.Hsla
	terminal_ansi_green                          themeschema.Hsla
	terminal_ansi_bright_green                   themeschema.Hsla
	terminal_ansi_dim_green                      themeschema.Hsla
	terminal_ansi_yellow                         themeschema.Hsla
	terminal_ansi_bright_yellow                  themeschema.Hsla
	terminal_ansi_dim_yellow                     themeschema.Hsla
	terminal_ansi_blue                           themeschema.Hsla
	terminal_ansi_bright_blue                    themeschema.Hsla
	terminal_ansi_dim_blue                       themeschema.Hsla
	terminal_ansi_magenta                        themeschema.Hsla
	terminal_ansi_bright_magenta                 themeschema.Hsla
	terminal_ansi_dim_magenta                    themeschema.Hsla
	terminal_ansi_cyan                           themeschema.Hsla
	terminal_ansi_bright_cyan                    themeschema.Hsla
	terminal_ansi_dim_cyan                       themeschema.Hsla
	terminal_ansi_white                          themeschema.Hsla
	terminal_ansi_bright_white                   themeschema.Hsla
	terminal_ansi_dim_white                      themeschema.Hsla
	link_text_hover                              themeschema.Hsla
	version_control_added                        themeschema.Hsla
	version_control_deleted                      themeschema.Hsla
	version_control_modified                     themeschema.Hsla
	version_control_renamed                      themeschema.Hsla
	version_control_conflict                     themeschema.Hsla
	version_control_ignored                      themeschema.Hsla
	version_control_word_added                   themeschema.Hsla
	version_control_word_deleted                 themeschema.Hsla
	version_control_conflict_marker_ours         themeschema.Hsla
	version_control_conflict_marker_theirs       themeschema.Hsla
	vim_normal_background                        themeschema.Hsla
	vim_insert_background                        themeschema.Hsla
	vim_replace_background                       themeschema.Hsla
	vim_visual_background                        themeschema.Hsla
	vim_visual_line_background                   themeschema.Hsla
	vim_visual_block_background                  themeschema.Hsla
	vim_yank_background                          themeschema.Hsla
	vim_helix_jump_label_foreground              themeschema.Hsla
	vim_helix_normal_background                  themeschema.Hsla
	vim_helix_select_background                  themeschema.Hsla
	vim_normal_foreground                        themeschema.Hsla
	vim_insert_foreground                        themeschema.Hsla
	vim_replace_foreground                       themeschema.Hsla
	vim_visual_foreground                        themeschema.Hsla
	vim_visual_line_foreground                   themeschema.Hsla
	vim_visual_block_foreground                  themeschema.Hsla
	vim_helix_normal_foreground                  themeschema.Hsla
	vim_helix_select_foreground                  themeschema.Hsla
}

pub fn (mut colors ThemeColors) refine(overrides &themeschema.ThemeColorsRefinement) {
	if value := overrides.border { colors.border = value }
	if value := overrides.border_variant { colors.border_variant = value }
	if value := overrides.border_focused { colors.border_focused = value }
	if value := overrides.border_selected { colors.border_selected = value }
	if value := overrides.border_transparent { colors.border_transparent = value }
	if value := overrides.border_disabled { colors.border_disabled = value }
	if value := overrides.elevated_surface_background { colors.elevated_surface_background = value }
	if value := overrides.surface_background { colors.surface_background = value }
	if value := overrides.background { colors.background = value }
	if value := overrides.element_background { colors.element_background = value }
	if value := overrides.element_hover { colors.element_hover = value }
	if value := overrides.element_active { colors.element_active = value }
	if value := overrides.element_selected { colors.element_selected = value }
	if value := overrides.element_disabled { colors.element_disabled = value }
	if value := overrides.element_selection_background {
		colors.element_selection_background = value
	}
	if value := overrides.drop_target_background { colors.drop_target_background = value }
	if value := overrides.drop_target_border { colors.drop_target_border = value }
	if value := overrides.ghost_element_background { colors.ghost_element_background = value }
	if value := overrides.ghost_element_hover { colors.ghost_element_hover = value }
	if value := overrides.ghost_element_active { colors.ghost_element_active = value }
	if value := overrides.ghost_element_selected { colors.ghost_element_selected = value }
	if value := overrides.ghost_element_disabled { colors.ghost_element_disabled = value }
	if value := overrides.text { colors.text = value }
	if value := overrides.text_muted { colors.text_muted = value }
	if value := overrides.text_placeholder { colors.text_placeholder = value }
	if value := overrides.text_disabled { colors.text_disabled = value }
	if value := overrides.text_accent { colors.text_accent = value }
	if value := overrides.icon { colors.icon = value }
	if value := overrides.icon_muted { colors.icon_muted = value }
	if value := overrides.icon_disabled { colors.icon_disabled = value }
	if value := overrides.icon_placeholder { colors.icon_placeholder = value }
	if value := overrides.icon_accent { colors.icon_accent = value }
	if value := overrides.debugger_accent { colors.debugger_accent = value }
	if value := overrides.status_bar_background { colors.status_bar_background = value }
	if value := overrides.title_bar_background { colors.title_bar_background = value }
	if value := overrides.title_bar_inactive_background {
		colors.title_bar_inactive_background = value
	}
	if value := overrides.toolbar_background { colors.toolbar_background = value }
	if value := overrides.tab_bar_background { colors.tab_bar_background = value }
	if value := overrides.tab_inactive_background { colors.tab_inactive_background = value }
	if value := overrides.tab_active_background { colors.tab_active_background = value }
	if value := overrides.search_match_background { colors.search_match_background = value }
	if value := overrides.search_active_match_background {
		colors.search_active_match_background = value
	}
	if value := overrides.panel_background { colors.panel_background = value }
	if value := overrides.panel_focused_border { colors.panel_focused_border = value }
	if value := overrides.panel_indent_guide { colors.panel_indent_guide = value }
	if value := overrides.panel_indent_guide_hover { colors.panel_indent_guide_hover = value }
	if value := overrides.panel_indent_guide_active { colors.panel_indent_guide_active = value }
	if value := overrides.panel_overlay_background { colors.panel_overlay_background = value }
	if value := overrides.panel_overlay_hover { colors.panel_overlay_hover = value }
	if value := overrides.pane_focused_border { colors.pane_focused_border = value }
	if value := overrides.pane_group_border { colors.pane_group_border = value }
	if value := overrides.scrollbar_thumb_background { colors.scrollbar_thumb_background = value }
	if value := overrides.scrollbar_thumb_hover_background {
		colors.scrollbar_thumb_hover_background = value
	}
	if value := overrides.scrollbar_thumb_active_background {
		colors.scrollbar_thumb_active_background = value
	}
	if value := overrides.scrollbar_thumb_border { colors.scrollbar_thumb_border = value }
	if value := overrides.scrollbar_track_background { colors.scrollbar_track_background = value }
	if value := overrides.scrollbar_track_border { colors.scrollbar_track_border = value }
	if value := overrides.minimap_thumb_background { colors.minimap_thumb_background = value }
	if value := overrides.minimap_thumb_hover_background {
		colors.minimap_thumb_hover_background = value
	}
	if value := overrides.minimap_thumb_active_background {
		colors.minimap_thumb_active_background = value
	}
	if value := overrides.minimap_thumb_border { colors.minimap_thumb_border = value }
	if value := overrides.editor_foreground { colors.editor_foreground = value }
	if value := overrides.editor_code_lens_foreground { colors.editor_code_lens_foreground = value }
	if value := overrides.editor_background { colors.editor_background = value }
	if value := overrides.editor_gutter_background { colors.editor_gutter_background = value }
	if value := overrides.editor_subheader_background { colors.editor_subheader_background = value }
	if value := overrides.editor_active_line_background {
		colors.editor_active_line_background = value
	}
	if value := overrides.editor_highlighted_line_background {
		colors.editor_highlighted_line_background = value
	}
	if value := overrides.editor_debugger_active_line_background {
		colors.editor_debugger_active_line_background = value
	}
	if value := overrides.editor_line_number { colors.editor_line_number = value }
	if value := overrides.editor_hover_line_number { colors.editor_hover_line_number = value }
	if value := overrides.editor_active_line_number { colors.editor_active_line_number = value }
	if value := overrides.editor_invisible { colors.editor_invisible = value }
	if value := overrides.editor_wrap_guide { colors.editor_wrap_guide = value }
	if value := overrides.editor_active_wrap_guide { colors.editor_active_wrap_guide = value }
	if value := overrides.editor_indent_guide { colors.editor_indent_guide = value }
	if value := overrides.editor_indent_guide_active { colors.editor_indent_guide_active = value }
	if value := overrides.editor_document_highlight_read_background {
		colors.editor_document_highlight_read_background = value
	}
	if value := overrides.editor_document_highlight_write_background {
		colors.editor_document_highlight_write_background = value
	}
	if value := overrides.editor_document_highlight_bracket_background {
		colors.editor_document_highlight_bracket_background = value
	}
	if value := overrides.editor_diff_hunk_added_background {
		colors.editor_diff_hunk_added_background = value
	}
	if value := overrides.editor_diff_hunk_added_hollow_background {
		colors.editor_diff_hunk_added_hollow_background = value
	}
	if value := overrides.editor_diff_hunk_added_hollow_border {
		colors.editor_diff_hunk_added_hollow_border = value
	}
	if value := overrides.editor_diff_hunk_deleted_background {
		colors.editor_diff_hunk_deleted_background = value
	}
	if value := overrides.editor_diff_hunk_deleted_hollow_background {
		colors.editor_diff_hunk_deleted_hollow_background = value
	}
	if value := overrides.editor_diff_hunk_deleted_hollow_border {
		colors.editor_diff_hunk_deleted_hollow_border = value
	}
	if value := overrides.terminal_background { colors.terminal_background = value }
	if value := overrides.terminal_ansi_background { colors.terminal_ansi_background = value }
	if value := overrides.terminal_foreground { colors.terminal_foreground = value }
	if value := overrides.terminal_bright_foreground { colors.terminal_bright_foreground = value }
	if value := overrides.terminal_dim_foreground { colors.terminal_dim_foreground = value }
	if value := overrides.terminal_ansi_black { colors.terminal_ansi_black = value }
	if value := overrides.terminal_ansi_bright_black { colors.terminal_ansi_bright_black = value }
	if value := overrides.terminal_ansi_dim_black { colors.terminal_ansi_dim_black = value }
	if value := overrides.terminal_ansi_red { colors.terminal_ansi_red = value }
	if value := overrides.terminal_ansi_bright_red { colors.terminal_ansi_bright_red = value }
	if value := overrides.terminal_ansi_dim_red { colors.terminal_ansi_dim_red = value }
	if value := overrides.terminal_ansi_green { colors.terminal_ansi_green = value }
	if value := overrides.terminal_ansi_bright_green { colors.terminal_ansi_bright_green = value }
	if value := overrides.terminal_ansi_dim_green { colors.terminal_ansi_dim_green = value }
	if value := overrides.terminal_ansi_yellow { colors.terminal_ansi_yellow = value }
	if value := overrides.terminal_ansi_bright_yellow { colors.terminal_ansi_bright_yellow = value }
	if value := overrides.terminal_ansi_dim_yellow { colors.terminal_ansi_dim_yellow = value }
	if value := overrides.terminal_ansi_blue { colors.terminal_ansi_blue = value }
	if value := overrides.terminal_ansi_bright_blue { colors.terminal_ansi_bright_blue = value }
	if value := overrides.terminal_ansi_dim_blue { colors.terminal_ansi_dim_blue = value }
	if value := overrides.terminal_ansi_magenta { colors.terminal_ansi_magenta = value }
	if value := overrides.terminal_ansi_bright_magenta {
		colors.terminal_ansi_bright_magenta = value
	}
	if value := overrides.terminal_ansi_dim_magenta { colors.terminal_ansi_dim_magenta = value }
	if value := overrides.terminal_ansi_cyan { colors.terminal_ansi_cyan = value }
	if value := overrides.terminal_ansi_bright_cyan { colors.terminal_ansi_bright_cyan = value }
	if value := overrides.terminal_ansi_dim_cyan { colors.terminal_ansi_dim_cyan = value }
	if value := overrides.terminal_ansi_white { colors.terminal_ansi_white = value }
	if value := overrides.terminal_ansi_bright_white { colors.terminal_ansi_bright_white = value }
	if value := overrides.terminal_ansi_dim_white { colors.terminal_ansi_dim_white = value }
	if value := overrides.link_text_hover { colors.link_text_hover = value }
	if value := overrides.version_control_added { colors.version_control_added = value }
	if value := overrides.version_control_deleted { colors.version_control_deleted = value }
	if value := overrides.version_control_modified { colors.version_control_modified = value }
	if value := overrides.version_control_renamed { colors.version_control_renamed = value }
	if value := overrides.version_control_conflict { colors.version_control_conflict = value }
	if value := overrides.version_control_ignored { colors.version_control_ignored = value }
	if value := overrides.version_control_word_added { colors.version_control_word_added = value }
	if value := overrides.version_control_word_deleted {
		colors.version_control_word_deleted = value
	}
	if value := overrides.version_control_conflict_marker_ours {
		colors.version_control_conflict_marker_ours = value
	}
	if value := overrides.version_control_conflict_marker_theirs {
		colors.version_control_conflict_marker_theirs = value
	}
	if value := overrides.vim_normal_background { colors.vim_normal_background = value }
	if value := overrides.vim_insert_background { colors.vim_insert_background = value }
	if value := overrides.vim_replace_background { colors.vim_replace_background = value }
	if value := overrides.vim_visual_background { colors.vim_visual_background = value }
	if value := overrides.vim_visual_line_background { colors.vim_visual_line_background = value }
	if value := overrides.vim_visual_block_background { colors.vim_visual_block_background = value }
	if value := overrides.vim_yank_background { colors.vim_yank_background = value }
	if value := overrides.vim_helix_jump_label_foreground {
		colors.vim_helix_jump_label_foreground = value
	}
	if value := overrides.vim_helix_normal_background { colors.vim_helix_normal_background = value }
	if value := overrides.vim_helix_select_background { colors.vim_helix_select_background = value }
	if value := overrides.vim_normal_foreground { colors.vim_normal_foreground = value }
	if value := overrides.vim_insert_foreground { colors.vim_insert_foreground = value }
	if value := overrides.vim_replace_foreground { colors.vim_replace_foreground = value }
	if value := overrides.vim_visual_foreground { colors.vim_visual_foreground = value }
	if value := overrides.vim_visual_line_foreground { colors.vim_visual_line_foreground = value }
	if value := overrides.vim_visual_block_foreground { colors.vim_visual_block_foreground = value }
	if value := overrides.vim_helix_normal_foreground { colors.vim_helix_normal_foreground = value }
	if value := overrides.vim_helix_select_foreground { colors.vim_helix_select_foreground = value }
}
