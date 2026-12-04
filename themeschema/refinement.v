// SPDX-License-Identifier: GPL-3.0-or-later
module themeschema

pub fn status_colors_refinement(colors &StatusColorsContent) StatusColorsRefinement {
	return StatusColorsRefinement{
		conflict: if text := colors.conflict { parsed_color(&text) } else { none }
		conflict_background: if text := colors.conflict_background { parsed_color(&text) } else { none }
		conflict_border: if text := colors.conflict_border { parsed_color(&text) } else { none }
		created: if text := colors.created { parsed_color(&text) } else { none }
		created_background: if text := colors.created_background { parsed_color(&text) } else { none }
		created_border: if text := colors.created_border { parsed_color(&text) } else { none }
		deleted: if text := colors.deleted { parsed_color(&text) } else { none }
		deleted_background: if text := colors.deleted_background { parsed_color(&text) } else { none }
		deleted_border: if text := colors.deleted_border { parsed_color(&text) } else { none }
		error: if text := colors.error { parsed_color(&text) } else { none }
		error_background: if text := colors.error_background { parsed_color(&text) } else { none }
		error_border: if text := colors.error_border { parsed_color(&text) } else { none }
		hidden: if text := colors.hidden { parsed_color(&text) } else { none }
		hidden_background: if text := colors.hidden_background { parsed_color(&text) } else { none }
		hidden_border: if text := colors.hidden_border { parsed_color(&text) } else { none }
		hint: if text := colors.hint { parsed_color(&text) } else { none }
		hint_background: if text := colors.hint_background { parsed_color(&text) } else { none }
		hint_border: if text := colors.hint_border { parsed_color(&text) } else { none }
		ignored: if text := colors.ignored { parsed_color(&text) } else { none }
		ignored_background: if text := colors.ignored_background { parsed_color(&text) } else { none }
		ignored_border: if text := colors.ignored_border { parsed_color(&text) } else { none }
		info: if text := colors.info { parsed_color(&text) } else { none }
		info_background: if text := colors.info_background { parsed_color(&text) } else { none }
		info_border: if text := colors.info_border { parsed_color(&text) } else { none }
		modified: if text := colors.modified { parsed_color(&text) } else { none }
		modified_background: if text := colors.modified_background { parsed_color(&text) } else { none }
		modified_border: if text := colors.modified_border { parsed_color(&text) } else { none }
		predictive: if text := colors.predictive { parsed_color(&text) } else { none }
		predictive_background: if text := colors.predictive_background { parsed_color(&text) } else { none }
		predictive_border: if text := colors.predictive_border { parsed_color(&text) } else { none }
		renamed: if text := colors.renamed { parsed_color(&text) } else { none }
		renamed_background: if text := colors.renamed_background { parsed_color(&text) } else { none }
		renamed_border: if text := colors.renamed_border { parsed_color(&text) } else { none }
		success: if text := colors.success { parsed_color(&text) } else { none }
		success_background: if text := colors.success_background { parsed_color(&text) } else { none }
		success_border: if text := colors.success_border { parsed_color(&text) } else { none }
		unreachable: if text := colors.unreachable { parsed_color(&text) } else { none }
		unreachable_background: if text := colors.unreachable_background { parsed_color(&text) } else { none }
		unreachable_border: if text := colors.unreachable_border { parsed_color(&text) } else { none }
		warning: if text := colors.warning { parsed_color(&text) } else { none }
		warning_background: if text := colors.warning_background { parsed_color(&text) } else { none }
		warning_border: if text := colors.warning_border { parsed_color(&text) } else { none }
	}
}

pub fn theme_colors_refinement(this &ThemeColorsContent, status_colors &StatusColorsRefinement, is_light bool) ThemeColorsRefinement {
	border := if text := this.border { parsed_color(&text) } else { none }
	editor_document_highlight_read_background := if text := this.editor_document_highlight_read_background { parsed_color(&text) } else { none }
	scrollbar_thumb_hover_background := if text := this.scrollbar_thumb_hover_background { parsed_color(&text) } else { none }
	scrollbar_thumb_border := if text := this.scrollbar_thumb_border { parsed_color(&text) } else { none }
	element_hover := if text := this.element_hover { parsed_color(&text) } else { none }
	panel_background := if text := this.panel_background { parsed_color(&text) } else { none }
	search_match_background := if text := this.search_match_background { parsed_color(&text) } else { none }
	// Invalid preferred values fall back here; conflict markers choose text before parsing below.
	scrollbar_thumb_background := first_color(if text := this.scrollbar_thumb_background { parsed_color(&text) } else { none }, if text := this.deprecated_scrollbar_thumb_background { parsed_color(&text) } else { none })
	scrollbar_thumb_active_background := first_color(if text := this.scrollbar_thumb_active_background { parsed_color(&text) } else { none }, scrollbar_thumb_background)
	search_active_match_background := first_color(if text := this.search_active_match_background { parsed_color(&text) } else { none }, search_match_background)
	version_control_added := first_color(if text := this.version_control_added { parsed_color(&text) } else { none }, status_colors.created)
	version_control_deleted := first_color(if text := this.version_control_deleted { parsed_color(&text) } else { none }, status_colors.deleted)
	hunk_fill := if is_light { f32(0.16) } else { f32(0.12) }
	hunk_hollow_bg := if is_light { f32(0.08) } else { f32(0.06) }
	hunk_hollow_border := if is_light { f32(0.48) } else { f32(0.36) }
	return ThemeColorsRefinement{
		border: border
		border_variant: if text := this.border_variant { parsed_color(&text) } else { none }
		border_focused: if text := this.border_focused { parsed_color(&text) } else { none }
		border_selected: if text := this.border_selected { parsed_color(&text) } else { none }
		border_transparent: if text := this.border_transparent { parsed_color(&text) } else { none }
		border_disabled: if text := this.border_disabled { parsed_color(&text) } else { none }
		elevated_surface_background: if text := this.elevated_surface_background { parsed_color(&text) } else { none }
		surface_background: if text := this.surface_background { parsed_color(&text) } else { none }
		background: if text := this.background { parsed_color(&text) } else { none }
		element_background: if text := this.element_background { parsed_color(&text) } else { none }
		element_hover: element_hover
		element_active: if text := this.element_active { parsed_color(&text) } else { none }
		element_selected: if text := this.element_selected { parsed_color(&text) } else { none }
		element_disabled: if text := this.element_disabled { parsed_color(&text) } else { none }
		element_selection_background: if text := this.element_selection_background { parsed_color(&text) } else { none }
		drop_target_background: if text := this.drop_target_background { parsed_color(&text) } else { none }
		drop_target_border: if text := this.drop_target_border { parsed_color(&text) } else { none }
		ghost_element_background: if text := this.ghost_element_background { parsed_color(&text) } else { none }
		ghost_element_hover: if text := this.ghost_element_hover { parsed_color(&text) } else { none }
		ghost_element_active: if text := this.ghost_element_active { parsed_color(&text) } else { none }
		ghost_element_selected: if text := this.ghost_element_selected { parsed_color(&text) } else { none }
		ghost_element_disabled: if text := this.ghost_element_disabled { parsed_color(&text) } else { none }
		text: if text := this.text { parsed_color(&text) } else { none }
		text_muted: if text := this.text_muted { parsed_color(&text) } else { none }
		text_placeholder: if text := this.text_placeholder { parsed_color(&text) } else { none }
		text_disabled: if text := this.text_disabled { parsed_color(&text) } else { none }
		text_accent: if text := this.text_accent { parsed_color(&text) } else { none }
		icon: if text := this.icon { parsed_color(&text) } else { none }
		icon_muted: if text := this.icon_muted { parsed_color(&text) } else { none }
		icon_disabled: if text := this.icon_disabled { parsed_color(&text) } else { none }
		icon_placeholder: if text := this.icon_placeholder { parsed_color(&text) } else { none }
		icon_accent: if text := this.icon_accent { parsed_color(&text) } else { none }
		debugger_accent: if text := this.debugger_accent { parsed_color(&text) } else { none }
		status_bar_background: if text := this.status_bar_background { parsed_color(&text) } else { none }
		title_bar_background: if text := this.title_bar_background { parsed_color(&text) } else { none }
		title_bar_inactive_background: if text := this.title_bar_inactive_background { parsed_color(&text) } else { none }
		toolbar_background: if text := this.toolbar_background { parsed_color(&text) } else { none }
		tab_bar_background: if text := this.tab_bar_background { parsed_color(&text) } else { none }
		tab_inactive_background: if text := this.tab_inactive_background { parsed_color(&text) } else { none }
		tab_active_background: if text := this.tab_active_background { parsed_color(&text) } else { none }
		search_match_background: search_match_background
		search_active_match_background: search_active_match_background
		panel_background: panel_background
		panel_focused_border: if text := this.panel_focused_border { parsed_color(&text) } else { none }
		panel_indent_guide: if text := this.panel_indent_guide { parsed_color(&text) } else { none }
		panel_indent_guide_hover: if text := this.panel_indent_guide_hover { parsed_color(&text) } else { none }
		panel_indent_guide_active: if text := this.panel_indent_guide_active { parsed_color(&text) } else { none }
		panel_overlay_background: first_color(if text := this.panel_overlay_background { parsed_color(&text) } else { none }, ensure_opaque_option(panel_background))
		panel_overlay_hover: first_color(if text := this.panel_overlay_hover { parsed_color(&text) } else { none }, overlay_hover(panel_background, element_hover))
		pane_focused_border: if text := this.pane_focused_border { parsed_color(&text) } else { none }
		pane_group_border: first_color(if text := this.pane_group_border { parsed_color(&text) } else { none }, border)
		scrollbar_thumb_background: scrollbar_thumb_background
		scrollbar_thumb_hover_background: scrollbar_thumb_hover_background
		scrollbar_thumb_active_background: scrollbar_thumb_active_background
		scrollbar_thumb_border: scrollbar_thumb_border
		scrollbar_track_background: if text := this.scrollbar_track_background { parsed_color(&text) } else { none }
		scrollbar_track_border: if text := this.scrollbar_track_border { parsed_color(&text) } else { none }
		minimap_thumb_background: first_color(if text := this.minimap_thumb_background { parsed_color(&text) } else { none }, ensure_non_opaque_option(scrollbar_thumb_background))
		minimap_thumb_hover_background: first_color(if text := this.minimap_thumb_hover_background { parsed_color(&text) } else { none }, ensure_non_opaque_option(scrollbar_thumb_hover_background))
		minimap_thumb_active_background: first_color(if text := this.minimap_thumb_active_background { parsed_color(&text) } else { none }, ensure_non_opaque_option(scrollbar_thumb_active_background))
		minimap_thumb_border: first_color(if text := this.minimap_thumb_border { parsed_color(&text) } else { none }, scrollbar_thumb_border)
		editor_foreground: if text := this.editor_foreground { parsed_color(&text) } else { none }
		editor_code_lens_foreground: if text := this.editor_code_lens_foreground { parsed_color(&text) } else { none }
		editor_background: if text := this.editor_background { parsed_color(&text) } else { none }
		editor_gutter_background: if text := this.editor_gutter_background { parsed_color(&text) } else { none }
		editor_subheader_background: if text := this.editor_subheader_background { parsed_color(&text) } else { none }
		editor_active_line_background: if text := this.editor_active_line_background { parsed_color(&text) } else { none }
		editor_highlighted_line_background: if text := this.editor_highlighted_line_background { parsed_color(&text) } else { none }
		editor_debugger_active_line_background: if text := this.editor_debugger_active_line_background { parsed_color(&text) } else { none }
		editor_line_number: if text := this.editor_line_number { parsed_color(&text) } else { none }
		editor_hover_line_number: if text := this.editor_hover_line_number { parsed_color(&text) } else { none }
		editor_active_line_number: if text := this.editor_active_line_number { parsed_color(&text) } else { none }
		editor_invisible: if text := this.editor_invisible { parsed_color(&text) } else { none }
		editor_wrap_guide: if text := this.editor_wrap_guide { parsed_color(&text) } else { none }
		editor_active_wrap_guide: if text := this.editor_active_wrap_guide { parsed_color(&text) } else { none }
		editor_indent_guide: if text := this.editor_indent_guide { parsed_color(&text) } else { none }
		editor_indent_guide_active: if text := this.editor_indent_guide_active { parsed_color(&text) } else { none }
		editor_document_highlight_read_background: editor_document_highlight_read_background
		editor_document_highlight_write_background: if text := this.editor_document_highlight_write_background { parsed_color(&text) } else { none }
		editor_document_highlight_bracket_background: first_color(if text := this.editor_document_highlight_bracket_background { parsed_color(&text) } else { none }, editor_document_highlight_read_background)
		editor_diff_hunk_added_background: first_color(if text := this.editor_diff_hunk_added_background { parsed_color(&text) } else { none }, opacity_option(version_control_added, hunk_fill))
		editor_diff_hunk_added_hollow_background: first_color(if text := this.editor_diff_hunk_added_hollow_background { parsed_color(&text) } else { none }, opacity_option(version_control_added, hunk_hollow_bg))
		editor_diff_hunk_added_hollow_border: first_color(if text := this.editor_diff_hunk_added_hollow_border { parsed_color(&text) } else { none }, opacity_option(version_control_added, hunk_hollow_border))
		editor_diff_hunk_deleted_background: first_color(if text := this.editor_diff_hunk_deleted_background { parsed_color(&text) } else { none }, opacity_option(version_control_deleted, hunk_fill))
		editor_diff_hunk_deleted_hollow_background: first_color(if text := this.editor_diff_hunk_deleted_hollow_background { parsed_color(&text) } else { none }, opacity_option(version_control_deleted, hunk_hollow_bg))
		editor_diff_hunk_deleted_hollow_border: first_color(if text := this.editor_diff_hunk_deleted_hollow_border { parsed_color(&text) } else { none }, opacity_option(version_control_deleted, hunk_hollow_border))
		terminal_background: if text := this.terminal_background { parsed_color(&text) } else { none }
		terminal_ansi_background: if text := this.terminal_ansi_background { parsed_color(&text) } else { none }
		terminal_foreground: if text := this.terminal_foreground { parsed_color(&text) } else { none }
		terminal_bright_foreground: if text := this.terminal_bright_foreground { parsed_color(&text) } else { none }
		terminal_dim_foreground: if text := this.terminal_dim_foreground { parsed_color(&text) } else { none }
		terminal_ansi_black: if text := this.terminal_ansi_black { parsed_color(&text) } else { none }
		terminal_ansi_bright_black: if text := this.terminal_ansi_bright_black { parsed_color(&text) } else { none }
		terminal_ansi_dim_black: if text := this.terminal_ansi_dim_black { parsed_color(&text) } else { none }
		terminal_ansi_red: if text := this.terminal_ansi_red { parsed_color(&text) } else { none }
		terminal_ansi_bright_red: if text := this.terminal_ansi_bright_red { parsed_color(&text) } else { none }
		terminal_ansi_dim_red: if text := this.terminal_ansi_dim_red { parsed_color(&text) } else { none }
		terminal_ansi_green: if text := this.terminal_ansi_green { parsed_color(&text) } else { none }
		terminal_ansi_bright_green: if text := this.terminal_ansi_bright_green { parsed_color(&text) } else { none }
		terminal_ansi_dim_green: if text := this.terminal_ansi_dim_green { parsed_color(&text) } else { none }
		terminal_ansi_yellow: if text := this.terminal_ansi_yellow { parsed_color(&text) } else { none }
		terminal_ansi_bright_yellow: if text := this.terminal_ansi_bright_yellow { parsed_color(&text) } else { none }
		terminal_ansi_dim_yellow: if text := this.terminal_ansi_dim_yellow { parsed_color(&text) } else { none }
		terminal_ansi_blue: if text := this.terminal_ansi_blue { parsed_color(&text) } else { none }
		terminal_ansi_bright_blue: if text := this.terminal_ansi_bright_blue { parsed_color(&text) } else { none }
		terminal_ansi_dim_blue: if text := this.terminal_ansi_dim_blue { parsed_color(&text) } else { none }
		terminal_ansi_magenta: if text := this.terminal_ansi_magenta { parsed_color(&text) } else { none }
		terminal_ansi_bright_magenta: if text := this.terminal_ansi_bright_magenta { parsed_color(&text) } else { none }
		terminal_ansi_dim_magenta: if text := this.terminal_ansi_dim_magenta { parsed_color(&text) } else { none }
		terminal_ansi_cyan: if text := this.terminal_ansi_cyan { parsed_color(&text) } else { none }
		terminal_ansi_bright_cyan: if text := this.terminal_ansi_bright_cyan { parsed_color(&text) } else { none }
		terminal_ansi_dim_cyan: if text := this.terminal_ansi_dim_cyan { parsed_color(&text) } else { none }
		terminal_ansi_white: if text := this.terminal_ansi_white { parsed_color(&text) } else { none }
		terminal_ansi_bright_white: if text := this.terminal_ansi_bright_white { parsed_color(&text) } else { none }
		terminal_ansi_dim_white: if text := this.terminal_ansi_dim_white { parsed_color(&text) } else { none }
		link_text_hover: if text := this.link_text_hover { parsed_color(&text) } else { none }
		version_control_added: version_control_added
		version_control_deleted: version_control_deleted
		version_control_modified: first_color(if text := this.version_control_modified { parsed_color(&text) } else { none }, status_colors.modified)
		version_control_renamed: first_color(if text := this.version_control_renamed { parsed_color(&text) } else { none }, status_colors.modified)
		version_control_conflict: first_color(if text := this.version_control_conflict { parsed_color(&text) } else { none }, status_colors.ignored)
		version_control_ignored: first_color(if text := this.version_control_ignored { parsed_color(&text) } else { none }, status_colors.ignored)
		version_control_word_added: if text := this.version_control_word_added { parsed_color(&text) } else { none }
		version_control_word_deleted: if text := this.version_control_word_deleted { parsed_color(&text) } else { none }
		version_control_conflict_marker_ours: if text := this.version_control_conflict_marker_ours { parsed_color(&text) } else { if text := this.version_control_conflict_ours_background { parsed_color(&text) } else { none } }
		version_control_conflict_marker_theirs: if text := this.version_control_conflict_marker_theirs { parsed_color(&text) } else { if text := this.version_control_conflict_theirs_background { parsed_color(&text) } else { none } }
		vim_normal_background: if text := this.vim_normal_background { parsed_color(&text) } else { none }
		vim_insert_background: if text := this.vim_insert_background { parsed_color(&text) } else { none }
		vim_replace_background: if text := this.vim_replace_background { parsed_color(&text) } else { none }
		vim_visual_background: if text := this.vim_visual_background { parsed_color(&text) } else { none }
		vim_visual_line_background: if text := this.vim_visual_line_background { parsed_color(&text) } else { none }
		vim_visual_block_background: if text := this.vim_visual_block_background { parsed_color(&text) } else { none }
		vim_yank_background: first_color(if text := this.vim_yank_background { parsed_color(&text) } else { none }, editor_document_highlight_read_background)
		vim_helix_jump_label_foreground: first_color(if text := this.vim_helix_jump_label_foreground { parsed_color(&text) } else { none }, status_colors.error)
		vim_helix_normal_background: if text := this.vim_helix_normal_background { parsed_color(&text) } else { none }
		vim_helix_select_background: if text := this.vim_helix_select_background { parsed_color(&text) } else { none }
		vim_normal_foreground: if text := this.vim_normal_foreground { parsed_color(&text) } else { none }
		vim_insert_foreground: if text := this.vim_insert_foreground { parsed_color(&text) } else { none }
		vim_replace_foreground: if text := this.vim_replace_foreground { parsed_color(&text) } else { none }
		vim_visual_foreground: if text := this.vim_visual_foreground { parsed_color(&text) } else { none }
		vim_visual_line_foreground: if text := this.vim_visual_line_foreground { parsed_color(&text) } else { none }
		vim_visual_block_foreground: if text := this.vim_visual_block_foreground { parsed_color(&text) } else { none }
		vim_helix_normal_foreground: if text := this.vim_helix_normal_foreground { parsed_color(&text) } else { none }
		vim_helix_select_foreground: if text := this.vim_helix_select_foreground { parsed_color(&text) } else { none }
	}
}
