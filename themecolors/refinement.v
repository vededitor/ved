module themecolors

import x.json2

pub fn decode_refinement(text &string) !ThemeColorsRefinement {
	decoded := json2.decode[json2.Any](text.clone())!
	if decoded !is map[string]json2.Any { return error('theme color refinement must be an object') }
	mut result := ThemeColorsRefinement{}
	for name, value in decoded {
		match name {
			'border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.border = parse_color(&color_text)!
			}
			'border_variant' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.border_variant = parse_color(&color_text)!
			}
			'border_focused' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.border_focused = parse_color(&color_text)!
			}
			'border_selected' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.border_selected = parse_color(&color_text)!
			}
			'border_transparent' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.border_transparent = parse_color(&color_text)!
			}
			'border_disabled' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.border_disabled = parse_color(&color_text)!
			}
			'elevated_surface_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.elevated_surface_background = parse_color(&color_text)!
			}
			'surface_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.surface_background = parse_color(&color_text)!
			}
			'background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.background = parse_color(&color_text)!
			}
			'element_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.element_background = parse_color(&color_text)!
			}
			'element_hover' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.element_hover = parse_color(&color_text)!
			}
			'element_active' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.element_active = parse_color(&color_text)!
			}
			'element_selected' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.element_selected = parse_color(&color_text)!
			}
			'element_selection_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.element_selection_background = parse_color(&color_text)!
			}
			'element_disabled' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.element_disabled = parse_color(&color_text)!
			}
			'drop_target_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.drop_target_background = parse_color(&color_text)!
			}
			'drop_target_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.drop_target_border = parse_color(&color_text)!
			}
			'ghost_element_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.ghost_element_background = parse_color(&color_text)!
			}
			'ghost_element_hover' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.ghost_element_hover = parse_color(&color_text)!
			}
			'ghost_element_active' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.ghost_element_active = parse_color(&color_text)!
			}
			'ghost_element_selected' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.ghost_element_selected = parse_color(&color_text)!
			}
			'ghost_element_disabled' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.ghost_element_disabled = parse_color(&color_text)!
			}
			'text' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.text = parse_color(&color_text)!
			}
			'text_muted' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.text_muted = parse_color(&color_text)!
			}
			'text_placeholder' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.text_placeholder = parse_color(&color_text)!
			}
			'text_disabled' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.text_disabled = parse_color(&color_text)!
			}
			'text_accent' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.text_accent = parse_color(&color_text)!
			}
			'icon' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.icon = parse_color(&color_text)!
			}
			'icon_muted' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.icon_muted = parse_color(&color_text)!
			}
			'icon_disabled' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.icon_disabled = parse_color(&color_text)!
			}
			'icon_placeholder' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.icon_placeholder = parse_color(&color_text)!
			}
			'icon_accent' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.icon_accent = parse_color(&color_text)!
			}
			'debugger_accent' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.debugger_accent = parse_color(&color_text)!
			}
			'status_bar_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.status_bar_background = parse_color(&color_text)!
			}
			'title_bar_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.title_bar_background = parse_color(&color_text)!
			}
			'title_bar_inactive_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.title_bar_inactive_background = parse_color(&color_text)!
			}
			'toolbar_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.toolbar_background = parse_color(&color_text)!
			}
			'tab_bar_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.tab_bar_background = parse_color(&color_text)!
			}
			'tab_inactive_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.tab_inactive_background = parse_color(&color_text)!
			}
			'tab_active_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.tab_active_background = parse_color(&color_text)!
			}
			'search_match_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.search_match_background = parse_color(&color_text)!
			}
			'search_active_match_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.search_active_match_background = parse_color(&color_text)!
			}
			'panel_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.panel_background = parse_color(&color_text)!
			}
			'panel_focused_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.panel_focused_border = parse_color(&color_text)!
			}
			'panel_indent_guide' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.panel_indent_guide = parse_color(&color_text)!
			}
			'panel_indent_guide_hover' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.panel_indent_guide_hover = parse_color(&color_text)!
			}
			'panel_indent_guide_active' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.panel_indent_guide_active = parse_color(&color_text)!
			}
			'panel_overlay_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.panel_overlay_background = parse_color(&color_text)!
			}
			'panel_overlay_hover' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.panel_overlay_hover = parse_color(&color_text)!
			}
			'pane_focused_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.pane_focused_border = parse_color(&color_text)!
			}
			'pane_group_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.pane_group_border = parse_color(&color_text)!
			}
			'scrollbar_thumb_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.scrollbar_thumb_background = parse_color(&color_text)!
			}
			'scrollbar_thumb_hover_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.scrollbar_thumb_hover_background = parse_color(&color_text)!
			}
			'scrollbar_thumb_active_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.scrollbar_thumb_active_background = parse_color(&color_text)!
			}
			'scrollbar_thumb_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.scrollbar_thumb_border = parse_color(&color_text)!
			}
			'scrollbar_track_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.scrollbar_track_background = parse_color(&color_text)!
			}
			'scrollbar_track_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.scrollbar_track_border = parse_color(&color_text)!
			}
			'minimap_thumb_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.minimap_thumb_background = parse_color(&color_text)!
			}
			'minimap_thumb_hover_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.minimap_thumb_hover_background = parse_color(&color_text)!
			}
			'minimap_thumb_active_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.minimap_thumb_active_background = parse_color(&color_text)!
			}
			'minimap_thumb_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.minimap_thumb_border = parse_color(&color_text)!
			}
			'vim_normal_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_normal_background = parse_color(&color_text)!
			}
			'vim_insert_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_insert_background = parse_color(&color_text)!
			}
			'vim_replace_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_replace_background = parse_color(&color_text)!
			}
			'vim_visual_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_visual_background = parse_color(&color_text)!
			}
			'vim_visual_line_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_visual_line_background = parse_color(&color_text)!
			}
			'vim_visual_block_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_visual_block_background = parse_color(&color_text)!
			}
			'vim_yank_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_yank_background = parse_color(&color_text)!
			}
			'vim_helix_jump_label_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_helix_jump_label_foreground = parse_color(&color_text)!
			}
			'vim_helix_normal_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_helix_normal_background = parse_color(&color_text)!
			}
			'vim_helix_select_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_helix_select_background = parse_color(&color_text)!
			}
			'vim_normal_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_normal_foreground = parse_color(&color_text)!
			}
			'vim_insert_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_insert_foreground = parse_color(&color_text)!
			}
			'vim_replace_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_replace_foreground = parse_color(&color_text)!
			}
			'vim_visual_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_visual_foreground = parse_color(&color_text)!
			}
			'vim_visual_line_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_visual_line_foreground = parse_color(&color_text)!
			}
			'vim_visual_block_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_visual_block_foreground = parse_color(&color_text)!
			}
			'vim_helix_normal_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_helix_normal_foreground = parse_color(&color_text)!
			}
			'vim_helix_select_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.vim_helix_select_foreground = parse_color(&color_text)!
			}
			'editor_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_foreground = parse_color(&color_text)!
			}
			'editor_code_lens_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_code_lens_foreground = parse_color(&color_text)!
			}
			'editor_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_background = parse_color(&color_text)!
			}
			'editor_gutter_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_gutter_background = parse_color(&color_text)!
			}
			'editor_subheader_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_subheader_background = parse_color(&color_text)!
			}
			'editor_active_line_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_active_line_background = parse_color(&color_text)!
			}
			'editor_highlighted_line_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_highlighted_line_background = parse_color(&color_text)!
			}
			'editor_debugger_active_line_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_debugger_active_line_background = parse_color(&color_text)!
			}
			'editor_line_number' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_line_number = parse_color(&color_text)!
			}
			'editor_active_line_number' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_active_line_number = parse_color(&color_text)!
			}
			'editor_hover_line_number' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_hover_line_number = parse_color(&color_text)!
			}
			'editor_invisible' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_invisible = parse_color(&color_text)!
			}
			'editor_wrap_guide' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_wrap_guide = parse_color(&color_text)!
			}
			'editor_active_wrap_guide' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_active_wrap_guide = parse_color(&color_text)!
			}
			'editor_indent_guide' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_indent_guide = parse_color(&color_text)!
			}
			'editor_indent_guide_active' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_indent_guide_active = parse_color(&color_text)!
			}
			'editor_document_highlight_read_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_document_highlight_read_background = parse_color(&color_text)!
			}
			'editor_document_highlight_write_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_document_highlight_write_background = parse_color(&color_text)!
			}
			'editor_document_highlight_bracket_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_document_highlight_bracket_background = parse_color(&color_text)!
			}
			'editor_diff_hunk_added_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_diff_hunk_added_background = parse_color(&color_text)!
			}
			'editor_diff_hunk_added_hollow_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_diff_hunk_added_hollow_background = parse_color(&color_text)!
			}
			'editor_diff_hunk_added_hollow_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_diff_hunk_added_hollow_border = parse_color(&color_text)!
			}
			'editor_diff_hunk_deleted_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_diff_hunk_deleted_background = parse_color(&color_text)!
			}
			'editor_diff_hunk_deleted_hollow_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_diff_hunk_deleted_hollow_background = parse_color(&color_text)!
			}
			'editor_diff_hunk_deleted_hollow_border' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.editor_diff_hunk_deleted_hollow_border = parse_color(&color_text)!
			}
			'terminal_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_background = parse_color(&color_text)!
			}
			'terminal_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_foreground = parse_color(&color_text)!
			}
			'terminal_bright_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_bright_foreground = parse_color(&color_text)!
			}
			'terminal_dim_foreground' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_dim_foreground = parse_color(&color_text)!
			}
			'terminal_ansi_background' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_background = parse_color(&color_text)!
			}
			'terminal_ansi_black' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_black = parse_color(&color_text)!
			}
			'terminal_ansi_bright_black' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_bright_black = parse_color(&color_text)!
			}
			'terminal_ansi_dim_black' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_dim_black = parse_color(&color_text)!
			}
			'terminal_ansi_red' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_red = parse_color(&color_text)!
			}
			'terminal_ansi_bright_red' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_bright_red = parse_color(&color_text)!
			}
			'terminal_ansi_dim_red' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_dim_red = parse_color(&color_text)!
			}
			'terminal_ansi_green' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_green = parse_color(&color_text)!
			}
			'terminal_ansi_bright_green' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_bright_green = parse_color(&color_text)!
			}
			'terminal_ansi_dim_green' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_dim_green = parse_color(&color_text)!
			}
			'terminal_ansi_yellow' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_yellow = parse_color(&color_text)!
			}
			'terminal_ansi_bright_yellow' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_bright_yellow = parse_color(&color_text)!
			}
			'terminal_ansi_dim_yellow' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_dim_yellow = parse_color(&color_text)!
			}
			'terminal_ansi_blue' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_blue = parse_color(&color_text)!
			}
			'terminal_ansi_bright_blue' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_bright_blue = parse_color(&color_text)!
			}
			'terminal_ansi_dim_blue' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_dim_blue = parse_color(&color_text)!
			}
			'terminal_ansi_magenta' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_magenta = parse_color(&color_text)!
			}
			'terminal_ansi_bright_magenta' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_bright_magenta = parse_color(&color_text)!
			}
			'terminal_ansi_dim_magenta' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_dim_magenta = parse_color(&color_text)!
			}
			'terminal_ansi_cyan' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_cyan = parse_color(&color_text)!
			}
			'terminal_ansi_bright_cyan' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_bright_cyan = parse_color(&color_text)!
			}
			'terminal_ansi_dim_cyan' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_dim_cyan = parse_color(&color_text)!
			}
			'terminal_ansi_white' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_white = parse_color(&color_text)!
			}
			'terminal_ansi_bright_white' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_bright_white = parse_color(&color_text)!
			}
			'terminal_ansi_dim_white' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.terminal_ansi_dim_white = parse_color(&color_text)!
			}
			'link_text_hover' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.link_text_hover = parse_color(&color_text)!
			}
			'version_control_added' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_added = parse_color(&color_text)!
			}
			'version_control_deleted' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_deleted = parse_color(&color_text)!
			}
			'version_control_modified' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_modified = parse_color(&color_text)!
			}
			'version_control_renamed' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_renamed = parse_color(&color_text)!
			}
			'version_control_conflict' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_conflict = parse_color(&color_text)!
			}
			'version_control_ignored' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_ignored = parse_color(&color_text)!
			}
			'version_control_word_added' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_word_added = parse_color(&color_text)!
			}
			'version_control_word_deleted' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_word_deleted = parse_color(&color_text)!
			}
			'version_control_conflict_marker_ours' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_conflict_marker_ours = parse_color(&color_text)!
			}
			'version_control_conflict_marker_theirs' {
				if value is json2.Null { continue }
				if value !is string { return error('theme color must be a hexadecimal string') }
				color_text := value.clone()
				result.version_control_conflict_marker_theirs = parse_color(&color_text)!
			}
			else {}
		}
	}
	return result
}
