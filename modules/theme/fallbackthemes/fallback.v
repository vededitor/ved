// SPDX-License-Identifier: GPL-3.0-or-later
module fallbackthemes
import modules.theme.defaultcolors
import sync.arc

/// The default theme family for Zed.
///
/// This is used to construct the default theme fallback values, as well as to
/// have a theme available at compile time for tests.
pub fn zed_default_themes() ThemeFamily {
	return ThemeFamily{
		id: 'zed-default'.to_owned()
		name: 'Zed Default'.to_owned()
		author: ''.to_owned()
		themes: [zed_default_dark()]
		scales: defaultcolors.default_color_scales()
	}
}

// If a theme customizes a foreground version of a status color, but does not
// customize the background color, then use a partly-transparent version of the
// foreground color for the background color.
/// Applies default status color backgrounds from their foreground counterparts.
pub fn apply_status_color_defaults(mut status StatusColorsRefinement) {
	if status.deleted_background == none {
		if foreground := status.deleted { status.deleted_background = foreground.opacity(0.25) }
	}
	if status.created_background == none {
		if foreground := status.created { status.created_background = foreground.opacity(0.25) }
	}
	if status.modified_background == none {
		if foreground := status.modified { status.modified_background = foreground.opacity(0.25) }
	}
	if status.conflict_background == none {
		if foreground := status.conflict { status.conflict_background = foreground.opacity(0.25) }
	}
	if status.error_background == none {
		if foreground := status.error { status.error_background = foreground.opacity(0.25) }
	}
	if status.hidden_background == none {
		if foreground := status.hidden { status.hidden_background = foreground.opacity(0.25) }
	}
}

/// Applies default theme color values derived from player colors.
pub fn apply_theme_color_defaults(mut theme_colors ThemeColorsRefinement, player_colors &PlayerColors) {
	if theme_colors.element_selection_background == none {
		selection := player_colors.local().selection
		theme_colors.element_selection_background = if selection.a == 1.0 {
			selection.alpha(0.25)
		} else { selection }
	}
}

pub fn zed_default_dark() Theme {
    bg := hsla(215.0 / 360.0, 12.0 / 100.0, 15.0 / 100.0, 1.0)
    editor := hsla(220.0 / 360.0, 12.0 / 100.0, 18.0 / 100.0, 1.0)
    elevated_surface := hsla(225.0 / 360.0, 12.0 / 100.0, 17.0 / 100.0, 1.0)
    hover := hsla(225.0 / 360.0, 11.8 / 100.0, 26.7 / 100.0, 1.0)

    blue := hsla(207.8 / 360.0, 81.0 / 100.0, 66.0 / 100.0, 1.0)
    gray := hsla(218.8 / 360.0, 10.0 / 100.0, 40.0 / 100.0, 1.0)
    green := hsla(95.0 / 360.0, 38.0 / 100.0, 62.0 / 100.0, 1.0)
    orange := hsla(29.0 / 360.0, 54.0 / 100.0, 61.0 / 100.0, 1.0)
    purple := hsla(286.0 / 360.0, 51.0 / 100.0, 64.0 / 100.0, 1.0)
    red := hsla(355.0 / 360.0, 65.0 / 100.0, 65.0 / 100.0, 1.0)
    teal := hsla(187.0 / 360.0, 47.0 / 100.0, 55.0 / 100.0, 1.0)
    yellow := hsla(39.0 / 360.0, 67.0 / 100.0, 69.0 / 100.0, 1.0)

    added_color := defaultcolors.Hsla {
        h: 134.0 / 360.0,
        s: 0.55,
        l: 0.40,
        a: 1.0,
    }
    word_added_color := defaultcolors.Hsla {
        h: 134.0 / 360.0,
        s: 0.55,
        l: 0.40,
        a: 0.35,
    }
    modified_color := defaultcolors.Hsla {
        h: 48.0 / 360.0,
        s: 0.76,
        l: 0.47,
        a: 1.0,
    }
    removed_color := defaultcolors.Hsla {
        h: 350.0 / 360.0,
        s: 0.88,
        l: 0.25,
        a: 1.0,
    }
    word_deleted_color := defaultcolors.Hsla {
        h: 350.0 / 360.0,
        s: 0.88,
        l: 0.25,
        a: 0.80,
    }

    player := dark_player_colors()

return Theme{
id: 'one_dark'.to_owned()
name: 'One Dark'.to_owned()
appearance: .dark
styles: ThemeStyles{
window_background_appearance: .opaque
system: defaultcolors.default_system_colors()
accents: arc.new([blue, orange, purple, teal, red, green, yellow])
colors: defaultcolors.ThemeColors{
                border: hsla(225.0 / 360.0, 13.0 / 100.0, 12.0 / 100.0, 1.0),
                border_variant: hsla(228.0 / 360.0, 8.0 / 100.0, 25.0 / 100.0, 1.0),
                border_focused: hsla(223.0 / 360.0, 78.0 / 100.0, 65.0 / 100.0, 1.0),
                border_selected: hsla(222.6 / 360.0, 77.5 / 100.0, 65.1 / 100.0, 1.0),
                border_transparent: defaultcolors.default_system_colors().transparent,
                border_disabled: hsla(222.0 / 360.0, 11.6 / 100.0, 33.7 / 100.0, 1.0),
                elevated_surface_background: elevated_surface,
                surface_background: bg,
                background: bg,
                element_background: hsla(223.0 / 360.0, 13.0 / 100.0, 21.0 / 100.0, 1.0),
                element_hover: hover,
                element_active: hsla(220.0 / 360.0, 11.8 / 100.0, 20.0 / 100.0, 1.0),
                element_selected: hsla(224.0 / 360.0, 11.3 / 100.0, 26.1 / 100.0, 1.0),
                element_disabled: defaultcolors.default_system_colors().transparent,
                element_selection_background: player.local().selection.alpha(0.25),
                drop_target_background: hsla(220.0 / 360.0, 8.3 / 100.0, 21.4 / 100.0, 1.0),
                drop_target_border: hsla(221.0 / 360.0, 11.0 / 100.0, 86.0 / 100.0, 1.0),
                ghost_element_background: defaultcolors.default_system_colors().transparent,
                ghost_element_hover: hover,
                ghost_element_active: hsla(220.0 / 360.0, 11.8 / 100.0, 20.0 / 100.0, 1.0),
                ghost_element_selected: hsla(224.0 / 360.0, 11.3 / 100.0, 26.1 / 100.0, 1.0),
                ghost_element_disabled: defaultcolors.default_system_colors().transparent,
                text: hsla(221.0 / 360.0, 11.0 / 100.0, 86.0 / 100.0, 1.0),
                text_muted: hsla(218.0 / 360.0, 7.0 / 100.0, 46.0 / 100.0, 1.0),
                text_placeholder: hsla(220.0 / 360.0, 6.6 / 100.0, 44.5 / 100.0, 1.0),
                text_disabled: hsla(220.0 / 360.0, 6.6 / 100.0, 44.5 / 100.0, 1.0),
                text_accent: hsla(222.6 / 360.0, 77.5 / 100.0, 65.1 / 100.0, 1.0),
                icon: hsla(222.9 / 360.0, 9.9 / 100.0, 86.1 / 100.0, 1.0),
                icon_muted: hsla(220.0 / 360.0, 12.1 / 100.0, 66.1 / 100.0, 1.0),
                icon_disabled: hsla(220.0 / 360.0, 6.4 / 100.0, 45.7 / 100.0, 1.0),
                icon_placeholder: hsla(220.0 / 360.0, 6.4 / 100.0, 45.7 / 100.0, 1.0),
                icon_accent: blue,
                debugger_accent: red,
                status_bar_background: bg,
                title_bar_background: bg,
                title_bar_inactive_background: bg,
                toolbar_background: editor,
                tab_bar_background: bg,
                tab_inactive_background: bg,
                tab_active_background: editor,
                search_match_background: bg,
                search_active_match_background: bg,

                editor_background: editor,
                editor_gutter_background: editor,
                editor_subheader_background: bg,
                editor_active_line_background: hsla(222.9 / 360.0, 13.5 / 100.0, 20.4 / 100.0, 1.0),
                editor_highlighted_line_background: hsla(207.8 / 360.0, 81.0 / 100.0, 66.0 / 100.0, 0.1),
                editor_debugger_active_line_background: hsla(
                    207.8 / 360.0,
                    81.0 / 100.0,
                    66.0 / 100.0,
                    0.2,
                ),
                editor_line_number: hsla(222.0 / 360.0, 11.5 / 100.0, 34.1 / 100.0, 1.0),
                editor_active_line_number: hsla(216.0 / 360.0, 5.9 / 100.0, 49.6 / 100.0, 1.0),
                editor_hover_line_number: hsla(216.0 / 360.0, 5.9 / 100.0, 56.7 / 100.0, 1.0),
                editor_invisible: hsla(222.0 / 360.0, 11.5 / 100.0, 34.1 / 100.0, 1.0),
                editor_wrap_guide: hsla(228.0 / 360.0, 8.0 / 100.0, 25.0 / 100.0, 1.0),
                editor_active_wrap_guide: hsla(228.0 / 360.0, 8.0 / 100.0, 25.0 / 100.0, 1.0),
                editor_indent_guide: hsla(228.0 / 360.0, 8.0 / 100.0, 25.0 / 100.0, 1.0),
                editor_indent_guide_active: hsla(225.0 / 360.0, 13.0 / 100.0, 12.0 / 100.0, 1.0),
                editor_document_highlight_read_background: hsla(
                    207.8 / 360.0,
                    81.0 / 100.0,
                    66.0 / 100.0,
                    0.2,
                ),
                editor_document_highlight_write_background: pure_red(),
                editor_document_highlight_bracket_background: pure_green(),
                editor_diff_hunk_added_background: added_color.opacity(0.12),
                editor_diff_hunk_added_hollow_background: added_color.opacity(0.06),
                editor_diff_hunk_added_hollow_border: added_color.opacity(0.36),
                editor_diff_hunk_deleted_background: removed_color.opacity(0.12),
                editor_diff_hunk_deleted_hollow_background: removed_color.opacity(0.06),
                editor_diff_hunk_deleted_hollow_border: removed_color.opacity(0.36),

                terminal_background: bg,
                // todo("Use one colors for terminal")
                terminal_ansi_background: palette_step(.black, false, 12),
                terminal_foreground: palette_step(.white, false, 12),
                terminal_bright_foreground: palette_step(.white, false, 11),
                terminal_dim_foreground: palette_step(.white, false, 10),
                terminal_ansi_black: palette_step(.black, false, 12),
                terminal_ansi_red: palette_step(.red, false, 11),
                terminal_ansi_green: palette_step(.green, false, 11),
                terminal_ansi_yellow: palette_step(.yellow, false, 11),
                terminal_ansi_blue: palette_step(.blue, false, 11),
                terminal_ansi_magenta: palette_step(.violet, false, 11),
                terminal_ansi_cyan: palette_step(.cyan, false, 11),
                terminal_ansi_white: palette_step(.neutral, false, 12),
                terminal_ansi_bright_black: palette_step(.black, false, 11),
                terminal_ansi_bright_red: palette_step(.red, false, 10),
                terminal_ansi_bright_green: palette_step(.green, false, 10),
                terminal_ansi_bright_yellow: palette_step(.yellow, false, 10),
                terminal_ansi_bright_blue: palette_step(.blue, false, 10),
                terminal_ansi_bright_magenta: palette_step(.violet, false, 10),
                terminal_ansi_bright_cyan: palette_step(.cyan, false, 10),
                terminal_ansi_bright_white: palette_step(.neutral, false, 11),
                terminal_ansi_dim_black: palette_step(.black, false, 10),
                terminal_ansi_dim_red: palette_step(.red, false, 9),
                terminal_ansi_dim_green: palette_step(.green, false, 9),
                terminal_ansi_dim_yellow: palette_step(.yellow, false, 9),
                terminal_ansi_dim_blue: palette_step(.blue, false, 9),
                terminal_ansi_dim_magenta: palette_step(.violet, false, 9),
                terminal_ansi_dim_cyan: palette_step(.cyan, false, 9),
                terminal_ansi_dim_white: palette_step(.neutral, false, 10),
                panel_background: bg,
                panel_focused_border: blue,
                panel_indent_guide: hsla(228.0 / 360.0, 8.0 / 100.0, 25.0 / 100.0, 1.0),
                panel_indent_guide_hover: hsla(225.0 / 360.0, 13.0 / 100.0, 12.0 / 100.0, 1.0),
                panel_indent_guide_active: hsla(225.0 / 360.0, 13.0 / 100.0, 12.0 / 100.0, 1.0),
                panel_overlay_background: bg,
                panel_overlay_hover: hover,
                pane_focused_border: blue,
                pane_group_border: hsla(225.0 / 360.0, 13.0 / 100.0, 12.0 / 100.0, 1.0),
                scrollbar_thumb_background: defaultcolors.transparent_black(),
                scrollbar_thumb_hover_background: hover,
                scrollbar_thumb_active_background: hsla(
                    225.0 / 360.0,
                    11.8 / 100.0,
                    26.7 / 100.0,
                    1.0,
                ),
                scrollbar_thumb_border: hsla(228.0 / 360.0, 8.0 / 100.0, 25.0 / 100.0, 1.0),
                scrollbar_track_background: defaultcolors.transparent_black(),
                scrollbar_track_border: hsla(228.0 / 360.0, 8.0 / 100.0, 25.0 / 100.0, 1.0),
                minimap_thumb_background: hsla(225.0 / 360.0, 11.8 / 100.0, 26.7 / 100.0, 0.7),
                minimap_thumb_hover_background: hsla(225.0 / 360.0, 11.8 / 100.0, 26.7 / 100.0, 0.7),
                minimap_thumb_active_background: hsla(225.0 / 360.0, 11.8 / 100.0, 26.7 / 100.0, 0.7),
                minimap_thumb_border: hsla(228.0 / 360.0, 8.0 / 100.0, 25.0 / 100.0, 1.0),
                editor_foreground: hsla(218.0 / 360.0, 14.0 / 100.0, 71.0 / 100.0, 1.0),
                editor_code_lens_foreground: none,
                link_text_hover: blue,
                version_control_added: added_color,
                version_control_deleted: removed_color,
                version_control_modified: modified_color,
                version_control_renamed: modified_color,
                version_control_conflict: palette_step(.orange, true, 12),
                version_control_ignored: palette_step(.gray, true, 12),
                version_control_word_added: word_added_color,
                version_control_word_deleted: word_deleted_color,
                version_control_conflict_marker_ours: palette_step(.green, true, 12).alpha(0.5),
                version_control_conflict_marker_theirs: palette_step(.blue, true, 12).alpha(0.5),

                vim_normal_background: defaultcolors.default_system_colors().transparent,
                vim_insert_background: defaultcolors.default_system_colors().transparent,
                vim_replace_background: defaultcolors.default_system_colors().transparent,
                vim_visual_background: defaultcolors.default_system_colors().transparent,
                vim_visual_line_background: defaultcolors.default_system_colors().transparent,
                vim_visual_block_background: defaultcolors.default_system_colors().transparent,
                vim_yank_background: hsla(207.8 / 360.0, 81.0 / 100.0, 66.0 / 100.0, 0.2),
                vim_helix_jump_label_foreground: red,
                vim_helix_normal_background: defaultcolors.default_system_colors().transparent,
                vim_helix_select_background: defaultcolors.default_system_colors().transparent,
                vim_normal_foreground: defaultcolors.default_system_colors().transparent,
                vim_insert_foreground: defaultcolors.default_system_colors().transparent,
                vim_replace_foreground: defaultcolors.default_system_colors().transparent,
                vim_visual_foreground: defaultcolors.default_system_colors().transparent,
                vim_visual_line_foreground: defaultcolors.default_system_colors().transparent,
                vim_visual_block_foreground: defaultcolors.default_system_colors().transparent,
                vim_helix_normal_foreground: defaultcolors.default_system_colors().transparent,
                vim_helix_select_foreground: defaultcolors.default_system_colors().transparent,
            
}
status: StatusColors{
                conflict: yellow,
                conflict_background: yellow,
                conflict_border: yellow,
                created: green,
                created_background: green,
                created_border: green,
                deleted: red,
                deleted_background: red,
                deleted_border: red,
                error: red,
                error_background: red,
                error_border: red,
                hidden: gray,
                hidden_background: gray,
                hidden_border: gray,
                hint: blue,
                hint_background: blue,
                hint_border: blue,
                ignored: gray,
                ignored_background: gray,
                ignored_border: gray,
                info: blue,
                info_background: blue,
                info_border: blue,
                modified: yellow,
                modified_background: yellow,
                modified_border: yellow,
                predictive: gray,
                predictive_background: gray,
                predictive_border: gray,
                renamed: blue,
                renamed_background: blue,
                renamed_border: blue,
                success: green,
                success_background: green,
                success_border: green,
                unreachable: gray,
                unreachable_background: gray,
                unreachable_border: gray,
                warning: yellow,
                warning_background: yellow,
                warning_border: yellow,
            
}
player: player
syntax: arc.new(SyntaxTheme{highlights: [
SyntaxEntry{name: 'attribute', style: HighlightStyle{color: purple}},
SyntaxEntry{name: 'boolean', style: HighlightStyle{color: orange}},
SyntaxEntry{name: 'comment', style: HighlightStyle{color: gray}},
SyntaxEntry{name: 'comment.doc', style: HighlightStyle{color: gray}},
SyntaxEntry{name: 'constant', style: HighlightStyle{color: yellow}},
SyntaxEntry{name: 'constructor', style: HighlightStyle{color: blue}},
SyntaxEntry{name: 'embedded', style: HighlightStyle{}},
SyntaxEntry{name: 'emphasis', style: HighlightStyle{font_style: .italic}},
SyntaxEntry{name: 'emphasis.strong', style: HighlightStyle{font_weight: 700}},
SyntaxEntry{name: 'enum', style: HighlightStyle{color: teal}},
SyntaxEntry{name: 'function', style: HighlightStyle{color: blue}},
SyntaxEntry{name: 'function.method', style: HighlightStyle{color: blue}},
SyntaxEntry{name: 'function.definition', style: HighlightStyle{color: blue}},
SyntaxEntry{name: 'hint', style: HighlightStyle{color: blue}},
SyntaxEntry{name: 'keyword', style: HighlightStyle{color: purple}},
SyntaxEntry{name: 'label', style: HighlightStyle{}},
SyntaxEntry{name: 'link_text', style: HighlightStyle{color: blue}},
SyntaxEntry{name: 'link_uri', style: HighlightStyle{color: teal, font_style: .italic}},
SyntaxEntry{name: 'number', style: HighlightStyle{color: orange}},
SyntaxEntry{name: 'operator', style: HighlightStyle{}},
SyntaxEntry{name: 'predictive', style: HighlightStyle{}},
SyntaxEntry{name: 'preproc', style: HighlightStyle{color: purple}},
SyntaxEntry{name: 'primary', style: HighlightStyle{}},
SyntaxEntry{name: 'property', style: HighlightStyle{color: red}},
SyntaxEntry{name: 'punctuation', style: HighlightStyle{}},
SyntaxEntry{name: 'punctuation.bracket', style: HighlightStyle{}},
SyntaxEntry{name: 'punctuation.delimiter', style: HighlightStyle{}},
SyntaxEntry{name: 'punctuation.list_marker', style: HighlightStyle{}},
SyntaxEntry{name: 'punctuation.special', style: HighlightStyle{}},
SyntaxEntry{name: 'string', style: HighlightStyle{color: green}},
SyntaxEntry{name: 'string.escape', style: HighlightStyle{}},
SyntaxEntry{name: 'string.regex', style: HighlightStyle{color: red}},
SyntaxEntry{name: 'string.special', style: HighlightStyle{}},
SyntaxEntry{name: 'string.special.symbol', style: HighlightStyle{}},
SyntaxEntry{name: 'tag', style: HighlightStyle{}},
SyntaxEntry{name: 'text.literal', style: HighlightStyle{}},
SyntaxEntry{name: 'title', style: HighlightStyle{}},
SyntaxEntry{name: 'type', style: HighlightStyle{color: teal}},
SyntaxEntry{name: 'variable', style: HighlightStyle{}},
SyntaxEntry{name: 'variable.special', style: HighlightStyle{color: red}},
SyntaxEntry{name: 'variant', style: HighlightStyle{}},
SyntaxEntry{name: 'diff.plus', style: HighlightStyle{color: green}},
SyntaxEntry{name: 'diff.minus', style: HighlightStyle{color: red}}
]})
}
}
}
