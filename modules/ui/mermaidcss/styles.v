// SPDX-License-Identifier: GPL-3.0-or-later
module mermaidcss

import math

/// Morally equivalent to `format!(".section-{i}")`, but without allocating
const mindmap_section_selectors = ['.section-0', '.section-1', '.section-2', '.section-3', '.section-4', '.section-5', '.section-6', '.section-7', '.section-8', '.section-9', '.section-10']!
const accent_fill_opacity = f32(0.15)

pub fn adjust_lightness(mut color Hsla, dark_mode bool) {
	color.l = if dark_mode { f32(math.max(color.l * 0.7, 0)) } else { f32(math.min(color.l * 1.3, 1)) }
}
pub fn blend_over_background(foreground Hsla, background Hsla, opacity f32) Hsla {
	fg := hsla_to_rgba(foreground)
	bg := hsla_to_rgba(background)
	return rgba_to_hsla(Rgba{fg.r * opacity + bg.r * (1 - opacity), fg.g * opacity + bg.g * (1 - opacity), fg.b * opacity + bg.b * (1 - opacity), 1})
}
fn emit_mindmap(selector &string, color &string, fill &string, text &string) string {
	section_index := selector.trim_string_left('.section-root.section-').trim_string_left('.section-')
	return '${*selector} rect, ${*selector} path, ${*selector} circle, ${*selector} polygon { fill: ${*fill} !important; stroke: ${*color} !important; }\n${*selector} text, ${*selector} span, text${*selector}, tspan${*selector} { fill: ${*text} !important; color: ${*text} !important; }\n${*selector} foreignObject div, ${*selector} foreignObject span, ${*selector} foreignObject p { color: ${*text} !important; }\n.section-edge${section_index} { stroke: ${*color} !important; }\n'
}
pub fn mindmap_section_css(theme &MermaidTheme) string {
	mut color_values := []string{cap: 8}
	mut fill_values := []string{cap: 8}
	for color in theme.git_branch_colors {
		color_values << css_color(color)
		fill_values << css_color(blend_over_background(color, theme.background, accent_fill_opacity))
	}
	colors := color_values
	fills := fill_values
	root_selector := '.section-root.section--1'
	negative_selector := '.section--1'
	text := css_color(theme.text_color)
	mut css := emit_mindmap(&root_selector, &colors[0], &fills[0], &text)
	css += emit_mindmap(&negative_selector, &colors[1], &fills[1], &text)
	for i, selector in mindmap_section_selectors {
		ci := 2 + i % 6
		css += emit_mindmap(&selector, &colors[ci], &fills[ci], &text)
	}
	return css
}
pub fn git_branch_css(theme &MermaidTheme) string {
	text := css_color(theme.text_color)
	mut css := ''
	for i in 0 .. 8 {
		color := css_color(theme.git_branch_colors[i])
		fill := css_color(blend_over_background(theme.git_branch_colors[i], theme.background, accent_fill_opacity))
		css += '.commit${i} { stroke: ${color}; fill: ${color}; }\n.arrow${i} { stroke: ${color}; }\n.label${i} { fill: ${fill}; stroke: ${color}; }\n.branch-label${i} { fill: ${text}; }\n'
	}
	return css
}
pub fn accent_css(theme &MermaidTheme) string {
	text := css_color(theme.text_color)
	mut css := ''
	for i, accent in theme.accent_colors {
		stroke := css_color(accent.foreground)
		fill := css_color(blend_over_background(accent.background, theme.background, accent_fill_opacity))
		class := '.zed-accent-${i}'
		css += '${class} rect, ${class} path, ${class} circle, ${class} polygon, ${class} ellipse, rect${class}, path${class}, circle${class}, polygon${class}, ellipse${class} { fill: ${fill} !important; stroke: ${stroke} !important; }\n${class} text, ${class} tspan, text${class}, tspan${class} { fill: ${text} !important; }\n'
	}
	return css
}
pub fn chart_color_css(theme &MermaidTheme) string {
	// Each block is around 230 bytes, add some headroom
	mut css := ''
	for i in 0 .. 8 {
		color := css_color(theme.git_branch_colors[i])
		class := '.zed-chart-${i}'
		css += 'path.pieCircle${class} { fill: ${color} !important; }\n.plot rect${class}, .legend rect${class} { fill: ${color} !important; stroke: ${color} !important; }\n.plot path${class} { stroke: ${color} !important; }\n'
	}
	return css
}
pub fn timeline_css(theme &MermaidTheme) string {
	text := css_color(theme.text_color)
	mut css := ''
	for i in 0 .. 8 {
		color := css_color(theme.git_branch_colors[i])
		fill := css_color(blend_over_background(theme.git_branch_colors[i], theme.background, accent_fill_opacity))
		css += 'rect.task-type-${i}, rect.section-type-${i} { fill: ${fill} !important; stroke: ${color} !important; }\n'
	}
	for i in 0 .. 4 {
		color := css_color(theme.git_branch_colors[i % 8])
		fill := css_color(blend_over_background(theme.git_branch_colors[i % 8], theme.background, accent_fill_opacity))
		css += '.section${i} { fill: ${fill} !important; }\n.task${i} { fill: ${fill} !important; stroke: ${color} !important; }\n.taskText${i} { fill: ${text} !important; }\n.taskTextOutside${i} { fill: ${text} !important; }\n'
	}
	return css
}
