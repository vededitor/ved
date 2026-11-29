// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

pub fn markdown_style_default() MarkdownStyle { return MarkdownStyle{} }

pub fn markdown_style_themed(font MarkdownFont, theme ThemeSnapshot) MarkdownStyle {
	return markdown_style_themed_with_overrides(font, theme.colors, theme.syntax, theme)
}

pub fn markdown_style_themed_with_overrides(font MarkdownFont, colors ThemeColors, syntax map[int]TextStyleRefinement, theme ThemeSnapshot) MarkdownStyle {
	settings := theme.settings.clone()
	is_preview := font == .preview
	buffer_font_size := match font {
		.agent { settings.agent_buffer_font_size }
		.editor { settings.buffer_font_size }
		.preview { settings.preview_font_size }
	}
	ui_font_size := if font == .agent { settings.agent_ui_font_size } else { settings.ui_font_size }
	body_family := match font {
		.agent { settings.agent_ui_font_family.clone() }
		.editor { settings.ui_font.family.clone() }
		.preview { settings.preview_font_family.clone() }
	}
	code_family := match font {
		.agent { settings.agent_buffer_font_family.clone() }
		.editor { settings.buffer_font.family.clone() }
		.preview { settings.preview_code_font_family.clone() }
	}
	mut text := theme.window_text_style.clone()
	text.refine(TextStyleRefinement{
		font_family:    body_family
		font_fallbacks: clone_font_fallbacks(settings.ui_font)
		font_features:  settings.ui_font.features.clone()
		font_size:      if is_preview {
			Length{ value: 1, unit: .rem }
		} else {
			Length{ value: ui_font_size }
		}
		line_height:    Length{ value: buffer_font_size * 1.75 }
		color:          colors.text
	})
	code_text := TextStyleRefinement{ font_family: code_family.clone(), font_fallbacks: clone_font_fallbacks(settings.buffer_font), font_features: settings.buffer_font.features.clone(), font_size: Length{ value: buffer_font_size }, font_weight: settings.buffer_font.weight, line_height: Length{ value: settings.buffer_line_height, unit: .relative } }
	mut style := MarkdownStyle{
		base_text_style:              text
		syntax:                       syntax.clone()
		selection_background_color:   colors.element_selection_background
		rule_color:                   colors.border
		block_quote_border_color:     colors.border
		block_quote_kind_colors:      BlockQuoteKindColors{ note: theme.status.info, tip: theme.status.success, important: theme.status.info, warning: theme.status.warning, caution: theme.status.error }
		code_block_overflow_x_scroll: true
		code_block:                   StyleRefinement{
			text:       code_text
			properties: {
				'padding':       '8px'
				'margin-top':    '8px'
				'margin-left':   '0px'
				'margin-right':  '0px'
				'margin-bottom': '12px'
				'border-style':  'solid'
				'border-width':  '1px'
				'border-color':  color_string(colors.border_variant)
				'background':    color_string(colors.editor_background)
			}
		}
		inline_code:                  TextStyleRefinement{ font_family: code_family, font_fallbacks: clone_font_fallbacks(settings.buffer_font), font_features: settings.buffer_font.features.clone(), font_size: Length{ value: buffer_font_size }, font_weight: settings.buffer_font.weight, background_color: colors.editor_foreground.opacity(0.08) }
		link:                         TextStyleRefinement{ background_color: colors.editor_foreground.opacity(0.025), color: colors.text_accent, underline: Underline{ color: colors.text_accent.opacity(0.5), thickness: 1 } }
		soft_break_as_hard_break:     font == .agent
	}
	if font == .agent {
		style.heading_level_styles = HeadingLevelStyles{ h1: TextStyleRefinement{ font_size: Length{ value: 1.15, unit: .rem } }, h2: TextStyleRefinement{ font_size: Length{ value: 1.1, unit: .rem } }, h3: TextStyleRefinement{ font_size: Length{ value: 1.05, unit: .rem } }, h4: TextStyleRefinement{ font_size: Length{ value: 1, unit: .rem } }, h5: TextStyleRefinement{ font_size: Length{ value: 0.95, unit: .rem } }, h6: TextStyleRefinement{ font_size: Length{ value: 0.875, unit: .rem } } }
	}
	if is_preview { style.with_preview_overrides(colors, settings.preview_heading_font_weight) }
	return style
}

fn color_string(c Color) string { return '${c.h},${c.s},${c.l},${c.a}' }

pub fn (mut s MarkdownStyle) with_preview_overrides(colors ThemeColors, weight int) {
	body := Length{ value: 1, unit: .rem }
	s.base_text_style.font_size = body
	s.container_style.text.font_size = body
	s.base_text_style.color = colors.text
	s.base_text_style.line_height = Length{ value: 1.5, unit: .relative }
	s.paragraph_spacing = 16
	s.paragraph_line_height = Length{ value: 1.5, unit: .relative }
	s.list_spacing = 12
	s.table_cell_padding = Point{10, 4}
	s.inline_code.color = colors.text
	s.inline_code.font_size = Length{ value: 0.875, unit: .rem }
	s.link.background_color = none
	s.block_quote.color = colors.text_muted
	s.code_block.set('padding', '12px')
	s.code_block.set('margin-top', '16px')
	s.code_block.set('margin-bottom', '16px')
	s.code_block.set('corner-radius', '6px')
	s.heading.text.color = colors.text
	s.heading.set('margin-top', '24px')
	s.heading.set('margin-bottom', '12px')
	s.heading_level_styles = HeadingLevelStyles{ h1: preview_heading(1.75, weight), h2: preview_heading(1.4, weight), h3: preview_heading(1.2, weight), h4: preview_heading(1, weight), h5: preview_heading(0.875, weight), h6: preview_heading_muted(0.85, weight, colors.text_muted) }
	s.heading_border_color = colors.border_variant
	// Preserve image corners as GitHub and browsers do (including shields.io badges).
	s.rounded_images = false
}

fn preview_heading(size f64, weight int) TextStyleRefinement {
	return TextStyleRefinement{ font_size: Length{ value: size, unit: .rem }, font_weight: weight, line_height: Length{ value: 1.25, unit: .relative } }
}

fn preview_heading_muted(size f64, weight int, color Color) TextStyleRefinement {
	mut s := preview_heading(size, weight)
	s.color = color
	return s
}

pub fn (mut s MarkdownStyle) with_buffer_font(settings ThemeSettings) {
	s.base_text_style.font_family = settings.buffer_font.family.clone()
	s.base_text_style.font_fallbacks = clone_font_fallbacks(settings.buffer_font)
	s.base_text_style.font_features = settings.buffer_font.features.clone()
	s.base_text_style.font_weight = settings.buffer_font.weight
}

pub fn (mut s MarkdownStyle) with_agent_buffer_font(settings ThemeSettings) {
	s.base_text_style.font_family = settings.agent_buffer_font_family.clone()
	s.base_text_style.font_fallbacks = clone_font_fallbacks(settings.buffer_font)
	s.base_text_style.font_features = settings.buffer_font.features.clone()
	s.base_text_style.font_weight = settings.buffer_font.weight
}

pub fn (mut s MarkdownStyle) with_muted_text(colors ThemeColors) {
	s.base_text_style.color = colors.text_muted
}

pub fn heading_level_style(level int, styles ?HeadingLevelStyles) ?TextStyleRefinement {
	s := styles or { return none }
	return match level {
		1 { s.h1 }
		2 { s.h2 }
		3 { s.h3 }
		4 { s.h4 }
		5 { s.h5 }
		6 { s.h6 }
		else { none }
	}
}

pub fn apply_heading_style(heading Node, level int, styles ?HeadingLevelStyles, border ?Color) Node {
	mut h := heading.clone()
	h.style.set('text-size', match level {
		1 { '3xl' }
		2 { '2xl' }
		3 { 'xl' }
		4 { 'lg' }
		5 { 'base' }
		else { 'sm' }
	})
	if level != 1 { h.style.set('margin-top', '1.5rem') }
	if color := border {
		if level == 1 || level == 2 {
			h.style.set('padding-bottom', if level == 1 { '0.5rem' } else { '0.25rem' })
			h.style.set('border-bottom', '1px')
			h.style.set('border-color', color_string(color))
		}
	}
	if s := heading_level_style(level, styles) { h.style.text = s.clone() }
	return h
}

fn clone_font_fallbacks(font &FontSettings) ?[]string {
	if fallbacks := font.fallbacks { return fallbacks.clone() }
	return none
}
