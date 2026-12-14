// SPDX-License-Identifier: GPL-3.0-or-later
module themesettings

import json2
import modules.settings.themecontent
import modules.theme.themeschema

// JSON aliases and strict/fallible field validation reuse the existing settings
// schema translation. This adapter retains strings directly for borrowed reads.
fn raw_fields(text &string) !map[string]string {
	mut fields := map[string]string{}
	for member in json_members(text, json_root_span(text)!)! {
		fields[member.name.clone()] = (*text)[member.value.start..member.value.end].clone()
	}
	return fields
}

fn optional_string(fields &map[string]string, key string) ?string {
	if raw := (*fields)[key] {
		if raw == 'null' { return none }
		return json2.decode[string](raw, strict: true) or { none }
	}
	return none
}

pub fn theme_style_content_from_json(text &string) !ThemeStyleContent {
	// The existing decoder checks all field types, repeated known properties and
	// the special fallible highlight fields before these borrowed conversions.
	_ = themecontent.theme_style_content_from_json(text)!
	fields := raw_fields(text)!
	mut players := []PlayerColorContent{}
	if raw := fields['players'] {
		for span in json_array_spans(&raw, json_root_span(&raw)!)! {
			value := raw[span.start..span.end].clone()
			player := raw_fields(&value)!
			players << PlayerColorContent{ cursor: optional_string(&player, 'cursor'), background: optional_string(&player, 'background'), selection: optional_string(&player, 'selection') }
		}
	}
	mut accents := []AccentContent{}
	if raw := fields['accents'] {
		for span in json_array_spans(&raw, json_root_span(&raw)!)! {
			value := raw[span.start..span.end].clone()
			accents << AccentContent{
				value: if value == 'null' {
					none
				} else {
					json2.decode[string](value, strict: true)!
				}
			}
		}
	}
	mut syntax := map[string]themeschema.HighlightStyleContent{}
	if raw := fields['syntax'] {
		for member in json_members(&raw, json_root_span(&raw)!)! {
			value := raw[member.value.start..member.value.end].clone()
			highlight := raw_fields(&value)!
			syntax[member.name.clone()] = themeschema.HighlightStyleContent{
				color:            optional_string(&highlight, 'color')
				background_color: optional_string(&highlight, 'background_color')
				font_style:       if font_raw := highlight['font_style'] {
					decode_font_style(&font_raw)
				} else {
					none
				}
				font_weight:      if weight_raw := highlight['font_weight'] {
					decode_font_weight(&weight_raw)
				} else {
					none
				}
			}
		}
	}
	return ThemeStyleContent{
		window_background_appearance: if raw := fields['background.appearance'] {
			themecontent.window_background_content_from_json(&raw) or { none }
		} else {
			none
		}
		accents:                      accents
		players:                      players
		syntax:                       syntax
		colors:                       decode_theme_colors(&fields)
		status:                       decode_status_colors(&fields)
	}
}

fn decode_font_style(text &string) ?themeschema.FontStyle {
	value := themecontent.font_style_content_from_json(text) or { return none }
	return match value {
		.normal { themeschema.FontStyle.normal }
		.italic { .italic }
		.oblique { .oblique }
	}
}

fn decode_font_weight(text &string) ?f32 {
	value := themecontent.font_weight_from_json(text) or { return none }
	return value.value
}

fn decode_theme_colors(fields &map[string]string) themeschema.ThemeColorsContent {
	return themeschema.ThemeColorsContent{
		border:                                       optional_string(fields, 'border')
		border_variant:                               optional_string(fields, 'border.variant')
		border_focused:                               optional_string(fields, 'border.focused')
		border_selected:                              optional_string(fields, 'border.selected')
		border_transparent:                           optional_string(fields, 'border.transparent')
		border_disabled:                              optional_string(fields, 'border.disabled')
		elevated_surface_background:                  optional_string(fields, 'elevated_surface.background')
		surface_background:                           optional_string(fields, 'surface.background')
		background:                                   optional_string(fields, 'background')
		element_background:                           optional_string(fields, 'element.background')
		element_hover:                                optional_string(fields, 'element.hover')
		element_active:                               optional_string(fields, 'element.active')
		element_selected:                             optional_string(fields, 'element.selected')
		element_disabled:                             optional_string(fields, 'element.disabled')
		element_selection_background:                 optional_string(fields, 'element.selection_background')
		drop_target_background:                       optional_string(fields, 'drop_target.background')
		drop_target_border:                           optional_string(fields, 'drop_target.border')
		ghost_element_background:                     optional_string(fields, 'ghost_element.background')
		ghost_element_hover:                          optional_string(fields, 'ghost_element.hover')
		ghost_element_active:                         optional_string(fields, 'ghost_element.active')
		ghost_element_selected:                       optional_string(fields, 'ghost_element.selected')
		ghost_element_disabled:                       optional_string(fields, 'ghost_element.disabled')
		text:                                         optional_string(fields, 'text')
		text_muted:                                   optional_string(fields, 'text.muted')
		text_placeholder:                             optional_string(fields, 'text.placeholder')
		text_disabled:                                optional_string(fields, 'text.disabled')
		text_accent:                                  optional_string(fields, 'text.accent')
		icon:                                         optional_string(fields, 'icon')
		icon_muted:                                   optional_string(fields, 'icon.muted')
		icon_disabled:                                optional_string(fields, 'icon.disabled')
		icon_placeholder:                             optional_string(fields, 'icon.placeholder')
		icon_accent:                                  optional_string(fields, 'icon.accent')
		debugger_accent:                              optional_string(fields, 'debugger.accent')
		status_bar_background:                        optional_string(fields, 'status_bar.background')
		title_bar_background:                         optional_string(fields, 'title_bar.background')
		title_bar_inactive_background:                optional_string(fields, 'title_bar.inactive_background')
		toolbar_background:                           optional_string(fields, 'toolbar.background')
		tab_bar_background:                           optional_string(fields, 'tab_bar.background')
		tab_inactive_background:                      optional_string(fields, 'tab.inactive_background')
		tab_active_background:                        optional_string(fields, 'tab.active_background')
		search_match_background:                      optional_string(fields, 'search.match_background')
		search_active_match_background:               optional_string(fields, 'search.active_match_background')
		panel_background:                             optional_string(fields, 'panel.background')
		panel_focused_border:                         optional_string(fields, 'panel.focused_border')
		panel_indent_guide:                           optional_string(fields, 'panel.indent_guide')
		panel_indent_guide_hover:                     optional_string(fields, 'panel.indent_guide_hover')
		panel_indent_guide_active:                    optional_string(fields, 'panel.indent_guide_active')
		panel_overlay_background:                     optional_string(fields, 'panel.overlay_background')
		panel_overlay_hover:                          optional_string(fields, 'panel.overlay_hover')
		pane_focused_border:                          optional_string(fields, 'pane.focused_border')
		pane_group_border:                            optional_string(fields, 'pane_group.border')
		deprecated_scrollbar_thumb_background:        optional_string(fields, 'scrollbar_thumb.background')
		scrollbar_thumb_background:                   optional_string(fields, 'scrollbar.thumb.background')
		scrollbar_thumb_hover_background:             optional_string(fields, 'scrollbar.thumb.hover_background')
		scrollbar_thumb_active_background:            optional_string(fields, 'scrollbar.thumb.active_background')
		scrollbar_thumb_border:                       optional_string(fields, 'scrollbar.thumb.border')
		scrollbar_track_background:                   optional_string(fields, 'scrollbar.track.background')
		scrollbar_track_border:                       optional_string(fields, 'scrollbar.track.border')
		minimap_thumb_background:                     optional_string(fields, 'minimap.thumb.background')
		minimap_thumb_hover_background:               optional_string(fields, 'minimap.thumb.hover_background')
		minimap_thumb_active_background:              optional_string(fields, 'minimap.thumb.active_background')
		minimap_thumb_border:                         optional_string(fields, 'minimap.thumb.border')
		editor_foreground:                            optional_string(fields, 'editor.foreground')
		editor_code_lens_foreground:                  optional_string(fields, 'editor.code_lens.foreground')
		editor_background:                            optional_string(fields, 'editor.background')
		editor_gutter_background:                     optional_string(fields, 'editor.gutter.background')
		editor_subheader_background:                  optional_string(fields, 'editor.subheader.background')
		editor_active_line_background:                optional_string(fields, 'editor.active_line.background')
		editor_highlighted_line_background:           optional_string(fields, 'editor.highlighted_line.background')
		editor_debugger_active_line_background:       optional_string(fields, 'editor.debugger_active_line.background')
		editor_line_number:                           optional_string(fields, 'editor.line_number')
		editor_active_line_number:                    optional_string(fields, 'editor.active_line_number')
		editor_hover_line_number:                     optional_string(fields, 'editor.hover_line_number')
		editor_invisible:                             optional_string(fields, 'editor.invisible')
		editor_wrap_guide:                            optional_string(fields, 'editor.wrap_guide')
		editor_active_wrap_guide:                     optional_string(fields, 'editor.active_wrap_guide')
		editor_indent_guide:                          optional_string(fields, 'editor.indent_guide')
		editor_indent_guide_active:                   optional_string(fields, 'editor.indent_guide_active')
		editor_document_highlight_read_background:    optional_string(fields, 'editor.document_highlight.read_background')
		editor_document_highlight_write_background:   optional_string(fields, 'editor.document_highlight.write_background')
		editor_document_highlight_bracket_background: optional_string(fields, 'editor.document_highlight.bracket_background')
		editor_diff_hunk_added_background:            optional_string(fields, 'editor.diff_hunk.added.background')
		editor_diff_hunk_added_hollow_background:     optional_string(fields, 'editor.diff_hunk.added.hollow_background')
		editor_diff_hunk_added_hollow_border:         optional_string(fields, 'editor.diff_hunk.added.hollow_border')
		editor_diff_hunk_deleted_background:          optional_string(fields, 'editor.diff_hunk.deleted.background')
		editor_diff_hunk_deleted_hollow_background:   optional_string(fields, 'editor.diff_hunk.deleted.hollow_background')
		editor_diff_hunk_deleted_hollow_border:       optional_string(fields, 'editor.diff_hunk.deleted.hollow_border')
		terminal_background:                          optional_string(fields, 'terminal.background')
		terminal_foreground:                          optional_string(fields, 'terminal.foreground')
		terminal_ansi_background:                     optional_string(fields, 'terminal.ansi.background')
		terminal_bright_foreground:                   optional_string(fields, 'terminal.bright_foreground')
		terminal_dim_foreground:                      optional_string(fields, 'terminal.dim_foreground')
		terminal_ansi_black:                          optional_string(fields, 'terminal.ansi.black')
		terminal_ansi_bright_black:                   optional_string(fields, 'terminal.ansi.bright_black')
		terminal_ansi_dim_black:                      optional_string(fields, 'terminal.ansi.dim_black')
		terminal_ansi_red:                            optional_string(fields, 'terminal.ansi.red')
		terminal_ansi_bright_red:                     optional_string(fields, 'terminal.ansi.bright_red')
		terminal_ansi_dim_red:                        optional_string(fields, 'terminal.ansi.dim_red')
		terminal_ansi_green:                          optional_string(fields, 'terminal.ansi.green')
		terminal_ansi_bright_green:                   optional_string(fields, 'terminal.ansi.bright_green')
		terminal_ansi_dim_green:                      optional_string(fields, 'terminal.ansi.dim_green')
		terminal_ansi_yellow:                         optional_string(fields, 'terminal.ansi.yellow')
		terminal_ansi_bright_yellow:                  optional_string(fields, 'terminal.ansi.bright_yellow')
		terminal_ansi_dim_yellow:                     optional_string(fields, 'terminal.ansi.dim_yellow')
		terminal_ansi_blue:                           optional_string(fields, 'terminal.ansi.blue')
		terminal_ansi_bright_blue:                    optional_string(fields, 'terminal.ansi.bright_blue')
		terminal_ansi_dim_blue:                       optional_string(fields, 'terminal.ansi.dim_blue')
		terminal_ansi_magenta:                        optional_string(fields, 'terminal.ansi.magenta')
		terminal_ansi_bright_magenta:                 optional_string(fields, 'terminal.ansi.bright_magenta')
		terminal_ansi_dim_magenta:                    optional_string(fields, 'terminal.ansi.dim_magenta')
		terminal_ansi_cyan:                           optional_string(fields, 'terminal.ansi.cyan')
		terminal_ansi_bright_cyan:                    optional_string(fields, 'terminal.ansi.bright_cyan')
		terminal_ansi_dim_cyan:                       optional_string(fields, 'terminal.ansi.dim_cyan')
		terminal_ansi_white:                          optional_string(fields, 'terminal.ansi.white')
		terminal_ansi_bright_white:                   optional_string(fields, 'terminal.ansi.bright_white')
		terminal_ansi_dim_white:                      optional_string(fields, 'terminal.ansi.dim_white')
		link_text_hover:                              optional_string(fields, 'link_text.hover')
		version_control_added:                        optional_string(fields, 'version_control.added')
		version_control_deleted:                      optional_string(fields, 'version_control.deleted')
		version_control_modified:                     optional_string(fields, 'version_control.modified')
		version_control_renamed:                      optional_string(fields, 'version_control.renamed')
		version_control_conflict:                     optional_string(fields, 'version_control.conflict')
		version_control_ignored:                      optional_string(fields, 'version_control.ignored')
		version_control_word_added:                   optional_string(fields, 'version_control.word_added')
		version_control_word_deleted:                 optional_string(fields, 'version_control.word_deleted')
		version_control_conflict_marker_ours:         optional_string(fields, 'version_control.conflict_marker.ours')
		version_control_conflict_marker_theirs:       optional_string(fields, 'version_control.conflict_marker.theirs')
		version_control_conflict_ours_background:     optional_string(fields, 'version_control_conflict_ours_background')
		version_control_conflict_theirs_background:   optional_string(fields, 'version_control_conflict_theirs_background')
		vim_normal_background:                        optional_string(fields, 'vim.normal.background')
		vim_insert_background:                        optional_string(fields, 'vim.insert.background')
		vim_replace_background:                       optional_string(fields, 'vim.replace.background')
		vim_visual_background:                        optional_string(fields, 'vim.visual.background')
		vim_visual_line_background:                   optional_string(fields, 'vim.visual_line.background')
		vim_visual_block_background:                  optional_string(fields, 'vim.visual_block.background')
		vim_yank_background:                          optional_string(fields, 'vim.yank.background')
		vim_helix_jump_label_foreground:              optional_string(fields, 'vim.helix_jump_label.foreground')
		vim_helix_normal_background:                  optional_string(fields, 'vim.helix_normal.background')
		vim_helix_select_background:                  optional_string(fields, 'vim.helix_select.background')
		vim_normal_foreground:                        optional_string(fields, 'vim.normal.foreground')
		vim_insert_foreground:                        optional_string(fields, 'vim.insert.foreground')
		vim_replace_foreground:                       optional_string(fields, 'vim.replace.foreground')
		vim_visual_foreground:                        optional_string(fields, 'vim.visual.foreground')
		vim_visual_line_foreground:                   optional_string(fields, 'vim.visual_line.foreground')
		vim_visual_block_foreground:                  optional_string(fields, 'vim.visual_block.foreground')
		vim_helix_normal_foreground:                  optional_string(fields, 'vim.helix_normal.foreground')
		vim_helix_select_foreground:                  optional_string(fields, 'vim.helix_select.foreground')
	}
}

fn decode_status_colors(fields &map[string]string) themeschema.StatusColorsContent {
	return themeschema.StatusColorsContent{
		conflict:               optional_string(fields, 'conflict')
		conflict_background:    optional_string(fields, 'conflict.background')
		conflict_border:        optional_string(fields, 'conflict.border')
		created:                optional_string(fields, 'created')
		created_background:     optional_string(fields, 'created.background')
		created_border:         optional_string(fields, 'created.border')
		deleted:                optional_string(fields, 'deleted')
		deleted_background:     optional_string(fields, 'deleted.background')
		deleted_border:         optional_string(fields, 'deleted.border')
		error:                  optional_string(fields, 'error')
		error_background:       optional_string(fields, 'error.background')
		error_border:           optional_string(fields, 'error.border')
		hidden:                 optional_string(fields, 'hidden')
		hidden_background:      optional_string(fields, 'hidden.background')
		hidden_border:          optional_string(fields, 'hidden.border')
		hint:                   optional_string(fields, 'hint')
		hint_background:        optional_string(fields, 'hint.background')
		hint_border:            optional_string(fields, 'hint.border')
		ignored:                optional_string(fields, 'ignored')
		ignored_background:     optional_string(fields, 'ignored.background')
		ignored_border:         optional_string(fields, 'ignored.border')
		info:                   optional_string(fields, 'info')
		info_background:        optional_string(fields, 'info.background')
		info_border:            optional_string(fields, 'info.border')
		modified:               optional_string(fields, 'modified')
		modified_background:    optional_string(fields, 'modified.background')
		modified_border:        optional_string(fields, 'modified.border')
		predictive:             optional_string(fields, 'predictive')
		predictive_background:  optional_string(fields, 'predictive.background')
		predictive_border:      optional_string(fields, 'predictive.border')
		renamed:                optional_string(fields, 'renamed')
		renamed_background:     optional_string(fields, 'renamed.background')
		renamed_border:         optional_string(fields, 'renamed.border')
		success:                optional_string(fields, 'success')
		success_background:     optional_string(fields, 'success.background')
		success_border:         optional_string(fields, 'success.border')
		unreachable:            optional_string(fields, 'unreachable')
		unreachable_background: optional_string(fields, 'unreachable.background')
		unreachable_border:     optional_string(fields, 'unreachable.border')
		warning:                optional_string(fields, 'warning')
		warning_background:     optional_string(fields, 'warning.background')
		warning_border:         optional_string(fields, 'warning.border')
	}
}
