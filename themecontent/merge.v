module themecontent

pub fn (mut value ThemeSettingsContent) merge_from(other &ThemeSettingsContent) {
	if incoming := other.ui_font_size {
		value.ui_font_size = incoming
	}
	if incoming := other.ui_font_family {
		value.ui_font_family = incoming.clone()
	}
	if incoming := other.ui_font_fallbacks {
		value.ui_font_fallbacks = incoming.clone()
	}
	if incoming := other.ui_font_features {
		if current := value.ui_font_features {
			mut merged := current.clone()
			merged.merge_from(&incoming)
			value.ui_font_features = merged
		} else {
			value.ui_font_features = incoming.clone()
		}
	}
	if incoming := other.ui_font_weight {
		value.ui_font_weight = incoming
	}
	if incoming := other.buffer_font_family {
		value.buffer_font_family = incoming.clone()
	}
	if incoming := other.buffer_font_fallbacks {
		value.buffer_font_fallbacks = incoming.clone()
	}
	if incoming := other.buffer_font_size {
		value.buffer_font_size = incoming
	}
	if incoming := other.buffer_font_weight {
		value.buffer_font_weight = incoming
	}
	if incoming := other.buffer_line_height {
		value.buffer_line_height = incoming
	}
	if incoming := other.buffer_font_features {
		if current := value.buffer_font_features {
			mut merged := current.clone()
			merged.merge_from(&incoming)
			value.buffer_font_features = merged
		} else {
			value.buffer_font_features = incoming.clone()
		}
	}
	if incoming := other.agent_ui_font_family {
		value.agent_ui_font_family = incoming.clone()
	}
	if incoming := other.agent_ui_font_size {
		value.agent_ui_font_size = incoming
	}
	if incoming := other.agent_buffer_font_family {
		value.agent_buffer_font_family = incoming.clone()
	}
	if incoming := other.agent_buffer_font_size {
		value.agent_buffer_font_size = incoming
	}
	if incoming := other.git_commit_buffer_font_size {
		value.git_commit_buffer_font_size = incoming
	}
	if incoming := other.mermaid_font_family {
		value.mermaid_font_family = incoming.clone()
	}
	if incoming := other.theme {
		value.theme = incoming.clone()
	}
	if incoming := other.icon_theme {
		value.icon_theme = incoming.clone()
	}
	if incoming := other.ui_density {
		value.ui_density = incoming
	}
	if incoming := other.unnecessary_code_fade {
		value.unnecessary_code_fade = incoming
	}
	if incoming := other.experimental_theme_overrides {
		if current := value.experimental_theme_overrides {
			mut merged := current.clone()
			merged.merge_from(&incoming)
			value.experimental_theme_overrides = merged
		} else {
			value.experimental_theme_overrides = incoming.clone()
		}
	}
	for key, incoming in &other.theme_overrides {
		if current := value.theme_overrides[key] {
			mut merged := current.clone()
			merged.merge_from(incoming)
			value.theme_overrides[key.clone()] = merged
		} else {
			value.theme_overrides[key.clone()] = incoming.clone()
		}
	}
}

pub fn (mut value ThemeStyleContent) merge_from(other &ThemeStyleContent) {
	if incoming := other.window_background_appearance {
		value.window_background_appearance = incoming
	}
	value.accents = other.accents.clone()
	value.colors.merge_from(&other.colors)
	value.status.merge_from(&other.status)
	value.players = other.players.clone()
	value.syntax.merge_from(&other.syntax)
}

pub fn (mut value PlayerColorContent) merge_from(other &PlayerColorContent) {
	if incoming := other.cursor {
		value.cursor = incoming.clone()
	}
	if incoming := other.background {
		value.background = incoming.clone()
	}
	if incoming := other.selection {
		value.selection = incoming.clone()
	}
}

pub fn (mut value ThemeColorsContent) merge_from(other &ThemeColorsContent) {
	if incoming := other.border {
		value.border = incoming.clone()
	}
	if incoming := other.border_variant {
		value.border_variant = incoming.clone()
	}
	if incoming := other.border_focused {
		value.border_focused = incoming.clone()
	}
	if incoming := other.border_selected {
		value.border_selected = incoming.clone()
	}
	if incoming := other.border_transparent {
		value.border_transparent = incoming.clone()
	}
	if incoming := other.border_disabled {
		value.border_disabled = incoming.clone()
	}
	if incoming := other.elevated_surface_background {
		value.elevated_surface_background = incoming.clone()
	}
	if incoming := other.surface_background {
		value.surface_background = incoming.clone()
	}
	if incoming := other.background {
		value.background = incoming.clone()
	}
	if incoming := other.element_background {
		value.element_background = incoming.clone()
	}
	if incoming := other.element_hover {
		value.element_hover = incoming.clone()
	}
	if incoming := other.element_active {
		value.element_active = incoming.clone()
	}
	if incoming := other.element_selected {
		value.element_selected = incoming.clone()
	}
	if incoming := other.element_disabled {
		value.element_disabled = incoming.clone()
	}
	if incoming := other.element_selection_background {
		value.element_selection_background = incoming.clone()
	}
	if incoming := other.drop_target_background {
		value.drop_target_background = incoming.clone()
	}
	if incoming := other.drop_target_border {
		value.drop_target_border = incoming.clone()
	}
	if incoming := other.ghost_element_background {
		value.ghost_element_background = incoming.clone()
	}
	if incoming := other.ghost_element_hover {
		value.ghost_element_hover = incoming.clone()
	}
	if incoming := other.ghost_element_active {
		value.ghost_element_active = incoming.clone()
	}
	if incoming := other.ghost_element_selected {
		value.ghost_element_selected = incoming.clone()
	}
	if incoming := other.ghost_element_disabled {
		value.ghost_element_disabled = incoming.clone()
	}
	if incoming := other.text {
		value.text = incoming.clone()
	}
	if incoming := other.text_muted {
		value.text_muted = incoming.clone()
	}
	if incoming := other.text_placeholder {
		value.text_placeholder = incoming.clone()
	}
	if incoming := other.text_disabled {
		value.text_disabled = incoming.clone()
	}
	if incoming := other.text_accent {
		value.text_accent = incoming.clone()
	}
	if incoming := other.icon {
		value.icon = incoming.clone()
	}
	if incoming := other.icon_muted {
		value.icon_muted = incoming.clone()
	}
	if incoming := other.icon_disabled {
		value.icon_disabled = incoming.clone()
	}
	if incoming := other.icon_placeholder {
		value.icon_placeholder = incoming.clone()
	}
	if incoming := other.icon_accent {
		value.icon_accent = incoming.clone()
	}
	if incoming := other.debugger_accent {
		value.debugger_accent = incoming.clone()
	}
	if incoming := other.status_bar_background {
		value.status_bar_background = incoming.clone()
	}
	if incoming := other.title_bar_background {
		value.title_bar_background = incoming.clone()
	}
	if incoming := other.title_bar_inactive_background {
		value.title_bar_inactive_background = incoming.clone()
	}
	if incoming := other.toolbar_background {
		value.toolbar_background = incoming.clone()
	}
	if incoming := other.tab_bar_background {
		value.tab_bar_background = incoming.clone()
	}
	if incoming := other.tab_inactive_background {
		value.tab_inactive_background = incoming.clone()
	}
	if incoming := other.tab_active_background {
		value.tab_active_background = incoming.clone()
	}
	if incoming := other.search_match_background {
		value.search_match_background = incoming.clone()
	}
	if incoming := other.search_active_match_background {
		value.search_active_match_background = incoming.clone()
	}
	if incoming := other.panel_background {
		value.panel_background = incoming.clone()
	}
	if incoming := other.panel_focused_border {
		value.panel_focused_border = incoming.clone()
	}
	if incoming := other.panel_indent_guide {
		value.panel_indent_guide = incoming.clone()
	}
	if incoming := other.panel_indent_guide_hover {
		value.panel_indent_guide_hover = incoming.clone()
	}
	if incoming := other.panel_indent_guide_active {
		value.panel_indent_guide_active = incoming.clone()
	}
	if incoming := other.panel_overlay_background {
		value.panel_overlay_background = incoming.clone()
	}
	if incoming := other.panel_overlay_hover {
		value.panel_overlay_hover = incoming.clone()
	}
	if incoming := other.pane_focused_border {
		value.pane_focused_border = incoming.clone()
	}
	if incoming := other.pane_group_border {
		value.pane_group_border = incoming.clone()
	}
	if incoming := other.deprecated_scrollbar_thumb_background {
		value.deprecated_scrollbar_thumb_background = incoming.clone()
	}
	if incoming := other.scrollbar_thumb_background {
		value.scrollbar_thumb_background = incoming.clone()
	}
	if incoming := other.scrollbar_thumb_hover_background {
		value.scrollbar_thumb_hover_background = incoming.clone()
	}
	if incoming := other.scrollbar_thumb_active_background {
		value.scrollbar_thumb_active_background = incoming.clone()
	}
	if incoming := other.scrollbar_thumb_border {
		value.scrollbar_thumb_border = incoming.clone()
	}
	if incoming := other.scrollbar_track_background {
		value.scrollbar_track_background = incoming.clone()
	}
	if incoming := other.scrollbar_track_border {
		value.scrollbar_track_border = incoming.clone()
	}
	if incoming := other.minimap_thumb_background {
		value.minimap_thumb_background = incoming.clone()
	}
	if incoming := other.minimap_thumb_hover_background {
		value.minimap_thumb_hover_background = incoming.clone()
	}
	if incoming := other.minimap_thumb_active_background {
		value.minimap_thumb_active_background = incoming.clone()
	}
	if incoming := other.minimap_thumb_border {
		value.minimap_thumb_border = incoming.clone()
	}
	if incoming := other.editor_foreground {
		value.editor_foreground = incoming.clone()
	}
	if incoming := other.editor_code_lens_foreground {
		value.editor_code_lens_foreground = incoming.clone()
	}
	if incoming := other.editor_background {
		value.editor_background = incoming.clone()
	}
	if incoming := other.editor_gutter_background {
		value.editor_gutter_background = incoming.clone()
	}
	if incoming := other.editor_subheader_background {
		value.editor_subheader_background = incoming.clone()
	}
	if incoming := other.editor_active_line_background {
		value.editor_active_line_background = incoming.clone()
	}
	if incoming := other.editor_highlighted_line_background {
		value.editor_highlighted_line_background = incoming.clone()
	}
	if incoming := other.editor_debugger_active_line_background {
		value.editor_debugger_active_line_background = incoming.clone()
	}
	if incoming := other.editor_line_number {
		value.editor_line_number = incoming.clone()
	}
	if incoming := other.editor_active_line_number {
		value.editor_active_line_number = incoming.clone()
	}
	if incoming := other.editor_hover_line_number {
		value.editor_hover_line_number = incoming.clone()
	}
	if incoming := other.editor_invisible {
		value.editor_invisible = incoming.clone()
	}
	if incoming := other.editor_wrap_guide {
		value.editor_wrap_guide = incoming.clone()
	}
	if incoming := other.editor_active_wrap_guide {
		value.editor_active_wrap_guide = incoming.clone()
	}
	if incoming := other.editor_indent_guide {
		value.editor_indent_guide = incoming.clone()
	}
	if incoming := other.editor_indent_guide_active {
		value.editor_indent_guide_active = incoming.clone()
	}
	if incoming := other.editor_document_highlight_read_background {
		value.editor_document_highlight_read_background = incoming.clone()
	}
	if incoming := other.editor_document_highlight_write_background {
		value.editor_document_highlight_write_background = incoming.clone()
	}
	if incoming := other.editor_document_highlight_bracket_background {
		value.editor_document_highlight_bracket_background = incoming.clone()
	}
	if incoming := other.editor_diff_hunk_added_background {
		value.editor_diff_hunk_added_background = incoming.clone()
	}
	if incoming := other.editor_diff_hunk_added_hollow_background {
		value.editor_diff_hunk_added_hollow_background = incoming.clone()
	}
	if incoming := other.editor_diff_hunk_added_hollow_border {
		value.editor_diff_hunk_added_hollow_border = incoming.clone()
	}
	if incoming := other.editor_diff_hunk_deleted_background {
		value.editor_diff_hunk_deleted_background = incoming.clone()
	}
	if incoming := other.editor_diff_hunk_deleted_hollow_background {
		value.editor_diff_hunk_deleted_hollow_background = incoming.clone()
	}
	if incoming := other.editor_diff_hunk_deleted_hollow_border {
		value.editor_diff_hunk_deleted_hollow_border = incoming.clone()
	}
	if incoming := other.terminal_background {
		value.terminal_background = incoming.clone()
	}
	if incoming := other.terminal_foreground {
		value.terminal_foreground = incoming.clone()
	}
	if incoming := other.terminal_ansi_background {
		value.terminal_ansi_background = incoming.clone()
	}
	if incoming := other.terminal_bright_foreground {
		value.terminal_bright_foreground = incoming.clone()
	}
	if incoming := other.terminal_dim_foreground {
		value.terminal_dim_foreground = incoming.clone()
	}
	if incoming := other.terminal_ansi_black {
		value.terminal_ansi_black = incoming.clone()
	}
	if incoming := other.terminal_ansi_bright_black {
		value.terminal_ansi_bright_black = incoming.clone()
	}
	if incoming := other.terminal_ansi_dim_black {
		value.terminal_ansi_dim_black = incoming.clone()
	}
	if incoming := other.terminal_ansi_red {
		value.terminal_ansi_red = incoming.clone()
	}
	if incoming := other.terminal_ansi_bright_red {
		value.terminal_ansi_bright_red = incoming.clone()
	}
	if incoming := other.terminal_ansi_dim_red {
		value.terminal_ansi_dim_red = incoming.clone()
	}
	if incoming := other.terminal_ansi_green {
		value.terminal_ansi_green = incoming.clone()
	}
	if incoming := other.terminal_ansi_bright_green {
		value.terminal_ansi_bright_green = incoming.clone()
	}
	if incoming := other.terminal_ansi_dim_green {
		value.terminal_ansi_dim_green = incoming.clone()
	}
	if incoming := other.terminal_ansi_yellow {
		value.terminal_ansi_yellow = incoming.clone()
	}
	if incoming := other.terminal_ansi_bright_yellow {
		value.terminal_ansi_bright_yellow = incoming.clone()
	}
	if incoming := other.terminal_ansi_dim_yellow {
		value.terminal_ansi_dim_yellow = incoming.clone()
	}
	if incoming := other.terminal_ansi_blue {
		value.terminal_ansi_blue = incoming.clone()
	}
	if incoming := other.terminal_ansi_bright_blue {
		value.terminal_ansi_bright_blue = incoming.clone()
	}
	if incoming := other.terminal_ansi_dim_blue {
		value.terminal_ansi_dim_blue = incoming.clone()
	}
	if incoming := other.terminal_ansi_magenta {
		value.terminal_ansi_magenta = incoming.clone()
	}
	if incoming := other.terminal_ansi_bright_magenta {
		value.terminal_ansi_bright_magenta = incoming.clone()
	}
	if incoming := other.terminal_ansi_dim_magenta {
		value.terminal_ansi_dim_magenta = incoming.clone()
	}
	if incoming := other.terminal_ansi_cyan {
		value.terminal_ansi_cyan = incoming.clone()
	}
	if incoming := other.terminal_ansi_bright_cyan {
		value.terminal_ansi_bright_cyan = incoming.clone()
	}
	if incoming := other.terminal_ansi_dim_cyan {
		value.terminal_ansi_dim_cyan = incoming.clone()
	}
	if incoming := other.terminal_ansi_white {
		value.terminal_ansi_white = incoming.clone()
	}
	if incoming := other.terminal_ansi_bright_white {
		value.terminal_ansi_bright_white = incoming.clone()
	}
	if incoming := other.terminal_ansi_dim_white {
		value.terminal_ansi_dim_white = incoming.clone()
	}
	if incoming := other.link_text_hover {
		value.link_text_hover = incoming.clone()
	}
	if incoming := other.version_control_added {
		value.version_control_added = incoming.clone()
	}
	if incoming := other.version_control_deleted {
		value.version_control_deleted = incoming.clone()
	}
	if incoming := other.version_control_modified {
		value.version_control_modified = incoming.clone()
	}
	if incoming := other.version_control_renamed {
		value.version_control_renamed = incoming.clone()
	}
	if incoming := other.version_control_conflict {
		value.version_control_conflict = incoming.clone()
	}
	if incoming := other.version_control_ignored {
		value.version_control_ignored = incoming.clone()
	}
	if incoming := other.version_control_word_added {
		value.version_control_word_added = incoming.clone()
	}
	if incoming := other.version_control_word_deleted {
		value.version_control_word_deleted = incoming.clone()
	}
	if incoming := other.version_control_conflict_marker_ours {
		value.version_control_conflict_marker_ours = incoming.clone()
	}
	if incoming := other.version_control_conflict_marker_theirs {
		value.version_control_conflict_marker_theirs = incoming.clone()
	}
	if incoming := other.version_control_conflict_ours_background {
		value.version_control_conflict_ours_background = incoming.clone()
	}
	if incoming := other.version_control_conflict_theirs_background {
		value.version_control_conflict_theirs_background = incoming.clone()
	}
	if incoming := other.vim_normal_background {
		value.vim_normal_background = incoming.clone()
	}
	if incoming := other.vim_insert_background {
		value.vim_insert_background = incoming.clone()
	}
	if incoming := other.vim_replace_background {
		value.vim_replace_background = incoming.clone()
	}
	if incoming := other.vim_visual_background {
		value.vim_visual_background = incoming.clone()
	}
	if incoming := other.vim_visual_line_background {
		value.vim_visual_line_background = incoming.clone()
	}
	if incoming := other.vim_visual_block_background {
		value.vim_visual_block_background = incoming.clone()
	}
	if incoming := other.vim_yank_background {
		value.vim_yank_background = incoming.clone()
	}
	if incoming := other.vim_helix_jump_label_foreground {
		value.vim_helix_jump_label_foreground = incoming.clone()
	}
	if incoming := other.vim_helix_normal_background {
		value.vim_helix_normal_background = incoming.clone()
	}
	if incoming := other.vim_helix_select_background {
		value.vim_helix_select_background = incoming.clone()
	}
	if incoming := other.vim_normal_foreground {
		value.vim_normal_foreground = incoming.clone()
	}
	if incoming := other.vim_insert_foreground {
		value.vim_insert_foreground = incoming.clone()
	}
	if incoming := other.vim_replace_foreground {
		value.vim_replace_foreground = incoming.clone()
	}
	if incoming := other.vim_visual_foreground {
		value.vim_visual_foreground = incoming.clone()
	}
	if incoming := other.vim_visual_line_foreground {
		value.vim_visual_line_foreground = incoming.clone()
	}
	if incoming := other.vim_visual_block_foreground {
		value.vim_visual_block_foreground = incoming.clone()
	}
	if incoming := other.vim_helix_normal_foreground {
		value.vim_helix_normal_foreground = incoming.clone()
	}
	if incoming := other.vim_helix_select_foreground {
		value.vim_helix_select_foreground = incoming.clone()
	}
}

pub fn (mut value HighlightStyleContent) merge_from(other &HighlightStyleContent) {
	if incoming := other.color {
		value.color = incoming.clone()
	}
	if incoming := other.background_color {
		value.background_color = incoming.clone()
	}
	if incoming := other.font_style {
		value.font_style = incoming
	}
	if incoming := other.font_weight {
		value.font_weight = incoming
	}
}

pub fn (mut value StatusColorsContent) merge_from(other &StatusColorsContent) {
	if incoming := other.conflict {
		value.conflict = incoming.clone()
	}
	if incoming := other.conflict_background {
		value.conflict_background = incoming.clone()
	}
	if incoming := other.conflict_border {
		value.conflict_border = incoming.clone()
	}
	if incoming := other.created {
		value.created = incoming.clone()
	}
	if incoming := other.created_background {
		value.created_background = incoming.clone()
	}
	if incoming := other.created_border {
		value.created_border = incoming.clone()
	}
	if incoming := other.deleted {
		value.deleted = incoming.clone()
	}
	if incoming := other.deleted_background {
		value.deleted_background = incoming.clone()
	}
	if incoming := other.deleted_border {
		value.deleted_border = incoming.clone()
	}
	if incoming := other.error {
		value.error = incoming.clone()
	}
	if incoming := other.error_background {
		value.error_background = incoming.clone()
	}
	if incoming := other.error_border {
		value.error_border = incoming.clone()
	}
	if incoming := other.hidden {
		value.hidden = incoming.clone()
	}
	if incoming := other.hidden_background {
		value.hidden_background = incoming.clone()
	}
	if incoming := other.hidden_border {
		value.hidden_border = incoming.clone()
	}
	if incoming := other.hint {
		value.hint = incoming.clone()
	}
	if incoming := other.hint_background {
		value.hint_background = incoming.clone()
	}
	if incoming := other.hint_border {
		value.hint_border = incoming.clone()
	}
	if incoming := other.ignored {
		value.ignored = incoming.clone()
	}
	if incoming := other.ignored_background {
		value.ignored_background = incoming.clone()
	}
	if incoming := other.ignored_border {
		value.ignored_border = incoming.clone()
	}
	if incoming := other.info {
		value.info = incoming.clone()
	}
	if incoming := other.info_background {
		value.info_background = incoming.clone()
	}
	if incoming := other.info_border {
		value.info_border = incoming.clone()
	}
	if incoming := other.modified {
		value.modified = incoming.clone()
	}
	if incoming := other.modified_background {
		value.modified_background = incoming.clone()
	}
	if incoming := other.modified_border {
		value.modified_border = incoming.clone()
	}
	if incoming := other.predictive {
		value.predictive = incoming.clone()
	}
	if incoming := other.predictive_background {
		value.predictive_background = incoming.clone()
	}
	if incoming := other.predictive_border {
		value.predictive_border = incoming.clone()
	}
	if incoming := other.renamed {
		value.renamed = incoming.clone()
	}
	if incoming := other.renamed_background {
		value.renamed_background = incoming.clone()
	}
	if incoming := other.renamed_border {
		value.renamed_border = incoming.clone()
	}
	if incoming := other.success {
		value.success = incoming.clone()
	}
	if incoming := other.success_background {
		value.success_background = incoming.clone()
	}
	if incoming := other.success_border {
		value.success_border = incoming.clone()
	}
	if incoming := other.unreachable {
		value.unreachable = incoming.clone()
	}
	if incoming := other.unreachable_background {
		value.unreachable_background = incoming.clone()
	}
	if incoming := other.unreachable_border {
		value.unreachable_border = incoming.clone()
	}
	if incoming := other.warning {
		value.warning = incoming.clone()
	}
	if incoming := other.warning_background {
		value.warning_background = incoming.clone()
	}
	if incoming := other.warning_border {
		value.warning_border = incoming.clone()
	}
}
