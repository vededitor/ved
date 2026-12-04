// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed contributors. V translation of crates/theme/src/default_colors.rs.
module defaultcolors

// Typed compatibility boundary for the unported theme and GPUI color modules.
// Color vectors own their storage. Accessors borrow the owner; HSLA scalars copy.
pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Rgba {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub struct SystemColors {
pub:
	transparent                 Hsla
	mac_os_traffic_light_red    Hsla
	mac_os_traffic_light_yellow Hsla
	mac_os_traffic_light_green  Hsla
}

pub struct ColorScale {
	colors []Hsla
}

pub struct ColorScaleSet implements Drop {
	name_value        string
	light_value       ColorScale
	light_alpha_value ColorScale
	dark_value        ColorScale
	dark_alpha_value  ColorScale
}

// Rust's static strings have process lifetime. Literal entries retain that
// lifetime; passing this aggregate transfers it into the conversion function.
pub struct StaticColorScaleSet {
pub:
	scale       string
	light       [12]string
	light_alpha [12]string
	dark        [12]string
	dark_alpha  [12]string
}

pub struct ColorScales {
pub:
	gray    ColorScaleSet
	mauve   ColorScaleSet
	slate   ColorScaleSet
	sage    ColorScaleSet
	olive   ColorScaleSet
	sand    ColorScaleSet
	gold    ColorScaleSet
	bronze  ColorScaleSet
	brown   ColorScaleSet
	yellow  ColorScaleSet
	amber   ColorScaleSet
	orange  ColorScaleSet
	tomato  ColorScaleSet
	red     ColorScaleSet
	ruby    ColorScaleSet
	crimson ColorScaleSet
	pink    ColorScaleSet
	plum    ColorScaleSet
	purple  ColorScaleSet
	violet  ColorScaleSet
	iris    ColorScaleSet
	indigo  ColorScaleSet
	blue    ColorScaleSet
	cyan    ColorScaleSet
	teal    ColorScaleSet
	jade    ColorScaleSet
	green   ColorScaleSet
	grass   ColorScaleSet
	lime    ColorScaleSet
	mint    ColorScaleSet
	sky     ColorScaleSet
	black   ColorScaleSet
	white   ColorScaleSet
}

pub struct ThemeColors {
pub:
	border                                       Hsla
	border_variant                               Hsla
	border_focused                               Hsla
	border_selected                              Hsla
	border_transparent                           Hsla
	border_disabled                              Hsla
	elevated_surface_background                  Hsla
	surface_background                           Hsla
	background                                   Hsla
	element_background                           Hsla
	element_hover                                Hsla
	element_active                               Hsla
	element_selected                             Hsla
	element_disabled                             Hsla
	element_selection_background                 Hsla
	drop_target_background                       Hsla
	drop_target_border                           Hsla
	ghost_element_background                     Hsla
	ghost_element_hover                          Hsla
	ghost_element_active                         Hsla
	ghost_element_selected                       Hsla
	ghost_element_disabled                       Hsla
	text                                         Hsla
	text_muted                                   Hsla
	text_placeholder                             Hsla
	text_disabled                                Hsla
	text_accent                                  Hsla
	icon                                         Hsla
	icon_muted                                   Hsla
	icon_disabled                                Hsla
	icon_placeholder                             Hsla
	icon_accent                                  Hsla
	debugger_accent                              Hsla
	status_bar_background                        Hsla
	title_bar_background                         Hsla
	title_bar_inactive_background                Hsla
	toolbar_background                           Hsla
	tab_bar_background                           Hsla
	tab_inactive_background                      Hsla
	tab_active_background                        Hsla
	search_match_background                      Hsla
	search_active_match_background               Hsla
	panel_background                             Hsla
	panel_focused_border                         Hsla
	panel_indent_guide                           Hsla
	panel_indent_guide_hover                     Hsla
	panel_indent_guide_active                    Hsla
	panel_overlay_background                     Hsla
	panel_overlay_hover                          Hsla
	pane_focused_border                          Hsla
	pane_group_border                            Hsla
	scrollbar_thumb_background                   Hsla
	scrollbar_thumb_hover_background             Hsla
	scrollbar_thumb_active_background            Hsla
	scrollbar_thumb_border                       Hsla
	scrollbar_track_background                   Hsla
	scrollbar_track_border                       Hsla
	minimap_thumb_background                     Hsla
	minimap_thumb_hover_background               Hsla
	minimap_thumb_active_background              Hsla
	minimap_thumb_border                         Hsla
	editor_foreground                            Hsla
	editor_code_lens_foreground                  ?Hsla
	editor_background                            Hsla
	editor_gutter_background                     Hsla
	editor_subheader_background                  Hsla
	editor_active_line_background                Hsla
	editor_highlighted_line_background           Hsla
	editor_debugger_active_line_background       Hsla
	editor_line_number                           Hsla
	editor_hover_line_number                     Hsla
	editor_active_line_number                    Hsla
	editor_invisible                             Hsla
	editor_wrap_guide                            Hsla
	editor_active_wrap_guide                     Hsla
	editor_indent_guide                          Hsla
	editor_indent_guide_active                   Hsla
	editor_document_highlight_read_background    Hsla
	editor_document_highlight_write_background   Hsla
	editor_document_highlight_bracket_background Hsla
	editor_diff_hunk_added_background            Hsla
	editor_diff_hunk_added_hollow_background     Hsla
	editor_diff_hunk_added_hollow_border         Hsla
	editor_diff_hunk_deleted_background          Hsla
	editor_diff_hunk_deleted_hollow_background   Hsla
	editor_diff_hunk_deleted_hollow_border       Hsla
	terminal_background                          Hsla
	terminal_foreground                          Hsla
	terminal_bright_foreground                   Hsla
	terminal_dim_foreground                      Hsla
	terminal_ansi_background                     Hsla
	terminal_ansi_bright_black                   Hsla
	terminal_ansi_bright_red                     Hsla
	terminal_ansi_bright_green                   Hsla
	terminal_ansi_bright_yellow                  Hsla
	terminal_ansi_bright_blue                    Hsla
	terminal_ansi_bright_magenta                 Hsla
	terminal_ansi_bright_cyan                    Hsla
	terminal_ansi_bright_white                   Hsla
	terminal_ansi_black                          Hsla
	terminal_ansi_red                            Hsla
	terminal_ansi_green                          Hsla
	terminal_ansi_yellow                         Hsla
	terminal_ansi_blue                           Hsla
	terminal_ansi_magenta                        Hsla
	terminal_ansi_cyan                           Hsla
	terminal_ansi_white                          Hsla
	terminal_ansi_dim_black                      Hsla
	terminal_ansi_dim_red                        Hsla
	terminal_ansi_dim_green                      Hsla
	terminal_ansi_dim_yellow                     Hsla
	terminal_ansi_dim_blue                       Hsla
	terminal_ansi_dim_magenta                    Hsla
	terminal_ansi_dim_cyan                       Hsla
	terminal_ansi_dim_white                      Hsla
	link_text_hover                              Hsla
	version_control_added                        Hsla
	version_control_deleted                      Hsla
	version_control_modified                     Hsla
	version_control_renamed                      Hsla
	version_control_conflict                     Hsla
	version_control_ignored                      Hsla
	version_control_word_added                   Hsla
	version_control_word_deleted                 Hsla
	version_control_conflict_marker_ours         Hsla
	version_control_conflict_marker_theirs       Hsla
	vim_normal_background                        Hsla
	vim_insert_background                        Hsla
	vim_replace_background                       Hsla
	vim_visual_background                        Hsla
	vim_visual_line_background                   Hsla
	vim_visual_block_background                  Hsla
	vim_yank_background                          Hsla
	vim_helix_jump_label_foreground              Hsla
	vim_helix_normal_background                  Hsla
	vim_helix_select_background                  Hsla
	vim_normal_foreground                        Hsla
	vim_insert_foreground                        Hsla
	vim_replace_foreground                       Hsla
	vim_visual_foreground                        Hsla
	vim_visual_line_foreground                   Hsla
	vim_visual_block_foreground                  Hsla
	vim_helix_normal_foreground                  Hsla
	vim_helix_select_foreground                  Hsla
}
