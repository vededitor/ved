module vscodethemeconverter

pub struct StatusColorsContent {
pub:
	conflict           ?string
	created            ?string
	deleted            ?string
	error              ?string
	error_background   ?string
	error_border       ?string
	hidden             ?string
	hint               ?string
	hint_border        ?string
	ignored            ?string
	info               ?string
	info_background    ?string
	info_border        ?string
	modified           ?string
	warning            ?string
	warning_background ?string
	warning_border     ?string
}

pub struct ThemeColorsContent {
pub:
	border                                       ?string
	border_variant                               ?string
	border_focused                               ?string
	border_selected                              ?string
	border_transparent                           ?string
	border_disabled                              ?string
	elevated_surface_background                  ?string
	surface_background                           ?string
	background                                   ?string
	element_background                           ?string
	element_hover                                ?string
	element_selected                             ?string
	drop_target_background                       ?string
	ghost_element_hover                          ?string
	ghost_element_selected                       ?string
	text                                         ?string
	text_muted                                   ?string
	status_bar_background                        ?string
	title_bar_background                         ?string
	toolbar_background                           ?string
	tab_bar_background                           ?string
	tab_inactive_background                      ?string
	tab_active_background                        ?string
	search_match_background                      ?string
	panel_background                             ?string
	pane_group_border                            ?string
	scrollbar_thumb_background                   ?string
	scrollbar_thumb_hover_background             ?string
	scrollbar_thumb_active_background            ?string
	scrollbar_thumb_border                       ?string
	scrollbar_track_background                   ?string
	scrollbar_track_border                       ?string
	minimap_thumb_background                     ?string
	minimap_thumb_hover_background               ?string
	minimap_thumb_active_background              ?string
	editor_foreground                            ?string
	editor_background                            ?string
	editor_gutter_background                     ?string
	editor_active_line_background                ?string
	editor_line_number                           ?string
	editor_active_line_number                    ?string
	editor_wrap_guide                            ?string
	editor_active_wrap_guide                     ?string
	editor_document_highlight_bracket_background ?string
	terminal_background                          ?string
	terminal_ansi_black                          ?string
	terminal_ansi_bright_black                   ?string
	terminal_ansi_red                            ?string
	terminal_ansi_bright_red                     ?string
	terminal_ansi_green                          ?string
	terminal_ansi_bright_green                   ?string
	terminal_ansi_yellow                         ?string
	terminal_ansi_bright_yellow                  ?string
	terminal_ansi_blue                           ?string
	terminal_ansi_bright_blue                    ?string
	terminal_ansi_magenta                        ?string
	terminal_ansi_bright_magenta                 ?string
	terminal_ansi_cyan                           ?string
	terminal_ansi_bright_cyan                    ?string
	terminal_ansi_white                          ?string
	terminal_ansi_bright_white                   ?string
	link_text_hover                              ?string
	vim_yank_background                          ?string
}

// renamed: None,
// success: None,
pub fn (converter &VsCodeThemeConverter) convert_status_colors() !StatusColorsContent {
	return StatusColorsContent{
		conflict:           input_color(&converter.theme, 'git_decoration.conflicting_resource_foreground')
		created:            input_color(&converter.theme, 'editor_gutter.added_background')
		deleted:            input_color(&converter.theme, 'editor_gutter.deleted_background')
		error:              input_color(&converter.theme, 'editor_error.foreground')
		error_background:   input_color(&converter.theme, 'editor_error.background')
		error_border:       input_color(&converter.theme, 'editor_error.border')
		hidden:             input_color(&converter.theme, 'tab.inactive_foreground')
		hint:               input_color(&converter.theme, 'editor_inlay_hint.foreground') or { '#969696ff' }
		hint_border:        input_color(&converter.theme, 'editor_hint.border')
		ignored:            input_color(&converter.theme, 'git_decoration.ignored_resource_foreground')
		info:               input_color(&converter.theme, 'editor_info.foreground')
		info_background:    input_color(&converter.theme, 'editor_info.background')
		info_border:        input_color(&converter.theme, 'editor_info.border')
		modified:           input_color(&converter.theme, 'editor_gutter.modified_background')
		warning:            input_color(&converter.theme, 'editor_warning.foreground')
		warning_background: input_color(&converter.theme, 'editor_warning.background')
		warning_border:     input_color(&converter.theme, 'editor_warning.border')
	}
}

pub fn (converter &VsCodeThemeConverter) convert_theme_colors() !ThemeColorsContent {
	return ThemeColorsContent{
		border:                                       input_color(&converter.theme, 'panel.border')
		border_variant:                               input_color(&converter.theme, 'panel.border')
		border_focused:                               input_color(&converter.theme, 'focus_border')
		border_selected:                              input_color(&converter.theme, 'panel.border')
		border_transparent:                           input_color(&converter.theme, 'panel.border')
		border_disabled:                              input_color(&converter.theme, 'panel.border')
		elevated_surface_background:                  input_color(&converter.theme, 'dropdown.background')
		surface_background:                           input_color(&converter.theme, 'panel.background')
		background:                                   input_color(&converter.theme, 'editor.background')
		element_background:                           input_color(&converter.theme, 'button.background')
		element_hover:                                input_color(&converter.theme, 'list.hover_background')
		element_selected:                             input_color(&converter.theme, 'list.active_selection_background')
		drop_target_background:                       input_color(&converter.theme, 'list.drop_background')
		ghost_element_hover:                          input_color(&converter.theme, 'list.hover_background')
		ghost_element_selected:                       input_color(&converter.theme, 'list.active_selection_background')
		text:                                         base_or_default_foreground(&converter.theme, 'foreground')
		text_muted:                                   input_color(&converter.theme, 'tab.inactive_foreground')
		status_bar_background:                        input_color(&converter.theme, 'status_bar.background')
		title_bar_background:                         input_color(&converter.theme, 'title_bar.active_background')
		toolbar_background:                           first_color(&converter.theme, [
			'breadcrumb.background',
			'editor.background',
		])
		tab_bar_background:                           input_color(&converter.theme, 'editor_group_header.tabs_background')
		tab_inactive_background:                      input_color(&converter.theme, 'tab.inactive_background')
		tab_active_background:                        first_color(&converter.theme, [
			'tab.active_background',
			'tab.inactive_background',
		])
		search_match_background:                      input_color(&converter.theme, 'editor.find_match_background')
		panel_background:                             input_color(&converter.theme, 'panel.background')
		pane_group_border:                            input_color(&converter.theme, 'editor_group.border')
		scrollbar_thumb_background:                   input_color(&converter.theme, 'scrollbar_slider.background')
		scrollbar_thumb_hover_background:             input_color(&converter.theme, 'scrollbar_slider.hover_background')
		scrollbar_thumb_active_background:            input_color(&converter.theme, 'scrollbar_slider.active_background')
		scrollbar_thumb_border:                       input_color(&converter.theme, 'scrollbar_slider.background')
		scrollbar_track_background:                   input_color(&converter.theme, 'editor.background')
		scrollbar_track_border:                       input_color(&converter.theme, 'editor_overview_ruler.border')
		minimap_thumb_background:                     input_color(&converter.theme, 'minimap_slider.background')
		minimap_thumb_hover_background:               input_color(&converter.theme, 'minimap_slider.hover_background')
		minimap_thumb_active_background:              input_color(&converter.theme, 'minimap_slider.active_background')
		editor_foreground:                            base_or_default_foreground(&converter.theme, 'editor.foreground')
		editor_background:                            input_color(&converter.theme, 'editor.background')
		editor_gutter_background:                     input_color(&converter.theme, 'editor.background')
		editor_active_line_background:                input_color(&converter.theme, 'editor.line_highlight_background')
		editor_line_number:                           input_color(&converter.theme, 'editor_line_number.foreground')
		editor_active_line_number:                    input_color(&converter.theme, 'editor.foreground')
		editor_wrap_guide:                            input_color(&converter.theme, 'panel.border')
		editor_active_wrap_guide:                     input_color(&converter.theme, 'panel.border')
		editor_document_highlight_bracket_background: input_color(&converter.theme, 'editor_bracket_match.background')
		terminal_background:                          input_color(&converter.theme, 'terminal.background')
		terminal_ansi_black:                          input_color(&converter.theme, 'terminal.ansi_black')
		terminal_ansi_bright_black:                   input_color(&converter.theme, 'terminal.ansi_bright_black')
		terminal_ansi_red:                            input_color(&converter.theme, 'terminal.ansi_red')
		terminal_ansi_bright_red:                     input_color(&converter.theme, 'terminal.ansi_bright_red')
		terminal_ansi_green:                          input_color(&converter.theme, 'terminal.ansi_green')
		terminal_ansi_bright_green:                   input_color(&converter.theme, 'terminal.ansi_bright_green')
		terminal_ansi_yellow:                         input_color(&converter.theme, 'terminal.ansi_yellow')
		terminal_ansi_bright_yellow:                  input_color(&converter.theme, 'terminal.ansi_bright_yellow')
		terminal_ansi_blue:                           input_color(&converter.theme, 'terminal.ansi_blue')
		terminal_ansi_bright_blue:                    input_color(&converter.theme, 'terminal.ansi_bright_blue')
		terminal_ansi_magenta:                        input_color(&converter.theme, 'terminal.ansi_magenta')
		terminal_ansi_bright_magenta:                 input_color(&converter.theme, 'terminal.ansi_bright_magenta')
		terminal_ansi_cyan:                           input_color(&converter.theme, 'terminal.ansi_cyan')
		terminal_ansi_bright_cyan:                    input_color(&converter.theme, 'terminal.ansi_bright_cyan')
		terminal_ansi_white:                          input_color(&converter.theme, 'terminal.ansi_white')
		terminal_ansi_bright_white:                   input_color(&converter.theme, 'terminal.ansi_bright_white')
		link_text_hover:                              input_color(&converter.theme, 'text_link.active_foreground')
		vim_yank_background:                          input_color(&converter.theme, 'editor.range_highlight_background')
	}
}
