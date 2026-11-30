// SPDX-License-Identifier: GPL-3.0-or-later
module hoverpopover

pub struct Color {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}

pub struct Font implements IClone {
pub:
	family    string
	features  []string
	fallbacks []string
	weight    int = 400
}

pub struct Theme implements IClone {
pub:
	ui_font                     Font
	buffer_font                 Font
	editor_foreground           Color
	background                  Color
	editor_background           Color
	border                      Color
	muted                       Color
	selection_background        Color
	elevated_surface_background Color
	error_background            Color
	error_border                Color
	warning_background          Color
	warning_border              Color
	info_background             Color
	info_border                 Color
	hint_background             Color
	hint_border                 Color
	ignored_background          Color
	ignored_border              Color
	syntax_id                   u64
	transparent                 bool
	debugger_min_width          f32 = 320
}

pub struct MarkdownStyle implements Owned, IClone {
pub:
	base_font                         Font
	base_color                        Color
	code_font                         Font
	code_margin_y_rem                 f32 = 1
	code_weight                       ?int
	inline_font                       Font
	inline_weight                     ?int
	inline_background                 Color
	rule_color                        Color
	quote_border                      Color
	quote_color                       Color
	link_color                        Color
	link_underline_thickness          f32 = 1
	link_underline_wavy               bool
	syntax_id                         u64
	selection_background              Color
	heading_weight                    int  = 700
	heading_text_base                 bool = true
	heading_margin_top_rem            f32
	heading_margin_bottom_rem         f32
	table_columns_min_size            bool = true
	height_is_multiple_of_line_height bool
}

pub fn hover_markdown_style(theme &Theme) MarkdownStyle {
	return MarkdownStyle{
		base_font:              theme.ui_font.clone()
		base_color:             theme.editor_foreground
		code_font:              theme.buffer_font.clone()
		code_weight:            theme.buffer_font.weight
		inline_font:            theme.buffer_font.clone()
		inline_weight:          theme.buffer_font.weight
		inline_background:      theme.background
		rule_color:             theme.border
		quote_border:           theme.muted
		quote_color:            theme.muted
		link_color:             theme.editor_foreground
		syntax_id:              theme.syntax_id
		selection_background:   theme.selection_background
		heading_margin_top_rem: 1
	}
}

pub fn diagnostics_markdown_style(theme &Theme) MarkdownStyle {
	return MarkdownStyle{
		base_font:                         theme.ui_font.clone()
		base_color:                        theme.editor_foreground
		code_font:                         theme.buffer_font.clone()
		inline_font:                       theme.buffer_font.clone()
		inline_background:                 Color{ ...theme.editor_background, a: theme.editor_background.a * 0.5 }
		rule_color:                        theme.border
		quote_border:                      theme.muted
		quote_color:                       theme.muted
		link_color:                        theme.editor_foreground
		syntax_id:                         theme.syntax_id
		selection_background:              theme.selection_background
		height_is_multiple_of_line_height: true
	}
}

fn diagnostic_colors(theme &Theme, severity Severity) (Color, Color) {
	return match severity {
		.error { theme.error_background, theme.error_border }
		.warning { theme.warning_background, theme.warning_border }
		.information { theme.info_background, theme.info_border }
		.hint { theme.hint_background, theme.hint_border }
		.other { theme.ignored_background, theme.ignored_border }
	}
}
