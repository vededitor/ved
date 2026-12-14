// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/components/label/label_like.rs.
module uilabellike

// GPUI's opaque elements are represented by owned, renderable text payloads.
// A native renderer consumes the resulting LabelView; no application context is
// retained by a builder or by the rendered value.
pub enum SizeKind { default_ large small xsmall custom }
/// Sets the size of a label; custom sizes are measured in rems.
pub struct LabelSize implements Copy {
pub:
	kind SizeKind
	rems f32
}
/// Text labels inherit the UI line height; UI labels have line height one.
pub enum LineHeightStyle { text_label ui_label }
pub enum Color { default_ accent error warning muted }
pub struct Rgba implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}
pub struct Theme {
pub:
	text Rgba
	accent Rgba
	error Rgba
	warning Rgba
	muted Rgba
	element_background Rgba
	ui_font_weight f32 = 400
	buffer_font_weight f32 = 400
	buffer_font_family string = 'monospace'
	ui_sizes [4]f32 = [f32(0.875), 1.0, 0.75, 0.625]!
	line_height f32 = 1.5
}
pub fn (theme &Theme) resolve(color Color) Rgba {
	return match color {
		.default_ { theme.text }
		.accent { theme.accent }
		.error { theme.error }
		.warning { theme.warning }
		.muted { theme.muted }
	}
}
pub enum Overflow { visible ellipsis_end ellipsis_start ellipsis_middle }
pub struct StyleRefinement implements IClone {
pub mut:
	font_family string
	background ?Rgba
	corner_radius f32
	padding_x f32
	margins [4]f32
	line_clamp ?int
	overflow Overflow
}
/// A label-like element for fully custom labels. Prefer standard labels where
/// possible so that application typography remains consistent.
pub struct LabelLike implements Owned {
mut:
	base StyleRefinement
	label_size LabelSize
	label_weight ?f32
	height_style LineHeightStyle
	label_color Color
	strike bool
	italics bool
	children []string
	label_alpha ?f32
	underlined bool
	one_line bool
	truncate_end bool
	truncate_beginning bool
	truncate_center bool
}
pub fn new() LabelLike { return LabelLike{} }
pub fn default_label() LabelLike { return new() }

// Style methods. The returned reference is a mutable borrow of this label.
pub fn (mut label LabelLike) style() &StyleRefinement { return &label.base }
// Adapter for the generated GPUI margin-style methods, in top/right/bottom/left order.
pub fn (label LabelLike) margin(top f32, right f32, bottom f32, left f32) LabelLike {
	mut owned := label
	owned.base.margins = [top, right, bottom, left]!
	return owned
}
/// Truncates overflowing text with an ellipsis at the beginning.
pub fn (label LabelLike) truncate_start() LabelLike {
	mut owned := label
	owned.truncate_beginning = true
	return owned
}
/// Preserves both ends of text, with an ellipsis in its middle.
pub fn (label LabelLike) truncate_middle() LabelLike {
	mut owned := label
	owned.truncate_center = true
	return owned
}
/// Wraps text and places an ellipsis at the end of the last visible line.
pub fn (label LabelLike) line_clamp(lines int) LabelLike {
	mut owned := label
	// A line clamp alone cuts text; the overflow style enables the ellipsis.
	owned.base.line_clamp = lines
	owned.base.overflow = .ellipsis_end
	return owned
}
pub fn (label LabelLike) size(value LabelSize) LabelLike {
	mut owned := label
	owned.label_size = value
	return owned
}
pub fn (label LabelLike) weight(value f32) LabelLike {
	mut owned := label
	owned.label_weight = value
	return owned
}
pub fn (label LabelLike) line_height_style(value LineHeightStyle) LabelLike {
	mut owned := label
	owned.height_style = value
	return owned
}
pub fn (label LabelLike) color(value Color) LabelLike {
	mut owned := label
	owned.label_color = value
	return owned
}
pub fn (label LabelLike) strikethrough() LabelLike {
	mut owned := label
	owned.strike = true
	return owned
}
pub fn (label LabelLike) italic() LabelLike {
	mut owned := label
	owned.italics = true
	return owned
}
pub fn (label LabelLike) underline() LabelLike {
	mut owned := label
	owned.underlined = true
	return owned
}
pub fn (label LabelLike) alpha(value f32) LabelLike {
	mut owned := label
	owned.label_alpha = value
	return owned
}
pub fn (label LabelLike) truncate() LabelLike {
	mut owned := label
	owned.truncate_end = true
	return owned
}
pub fn (label LabelLike) single_line() LabelLike {
	mut owned := label
	owned.one_line = true
	return owned
}
pub fn (label LabelLike) buffer_font(theme &Theme) LabelLike {
	mut owned := label
	owned.label_weight = theme.buffer_font_weight
	owned.base.font_family = theme.buffer_font_family.clone()
	return owned
}
pub fn (label LabelLike) inline_code(theme &Theme) LabelLike {
	mut owned := label
	owned.base.font_family = theme.buffer_font_family.clone()
	owned.base.background = theme.element_background
	owned.base.corner_radius = 0.125
	owned.base.padding_x = 0.125
	return owned
}
pub fn (mut label LabelLike) extend(elements []string) { label.children << elements }
pub fn (label LabelLike) child(text string) LabelLike {
	mut owned := label
	owned.children << text
	return owned
}
pub struct Underline implements Copy {
pub:
	thickness f32 = 1
	color Rgba
	wavy bool
}
pub struct LabelView implements Owned {
pub:
	style StyleRefinement
	children []string
	font_size f32
	font_weight f32
	line_height f32
	color Rgba
	italic bool
	strikethrough bool
	underline ?Underline
	whitespace_nowrap bool
	min_width_zero bool
	overflow_x_hidden bool
}
pub fn (label LabelLike) render(theme &Theme) LabelView {
	mut owned := label
	initial := theme.resolve(owned.label_color)
	alpha := if value := owned.label_alpha {
		// GPUI fade_out clamps the fade factor, then scales the existing alpha.
		// Preserve the source's f32 subtraction order and NaN propagation.
		fade := f32(1) - value
		clamped := if fade < 0 { f32(0) } else if fade > 1 { f32(1) } else { fade }
		initial.a * (f32(1) - clamped)
	} else { initial.a }
	color := Rgba{r: initial.r, g: initial.g, b: initial.b, a: alpha}
	size := match owned.label_size.kind {
		.default_ { theme.ui_sizes[0] }
		.large { theme.ui_sizes[1] }
		.small { theme.ui_sizes[2] }
		.xsmall { theme.ui_sizes[3] }
		.custom { owned.label_size.rems }
	}
	mut underline_value := ?Underline(none)
	if owned.underlined {
		muted := theme.muted
		underline_value = Underline{color: Rgba{r: muted.r, g: muted.g, b: muted.b, a: muted.a * f32(0.4)}}
	}
	truncated := owned.truncate_end || owned.truncate_beginning || owned.truncate_center
	// Match the source's ordered style application: middle wins over start/end.
	if owned.truncate_end { owned.base.overflow = .ellipsis_end }
	if owned.truncate_beginning { owned.base.overflow = .ellipsis_start }
	if owned.truncate_center { owned.base.overflow = .ellipsis_middle }
	weight := owned.label_weight or { theme.ui_font_weight }
	line_height := if owned.height_style == .ui_label { f32(1) } else { theme.line_height }
	return LabelView{
		style: owned.base
		children: owned.children
		font_size: size
		font_weight: weight
		line_height: line_height
		color: color
		italic: owned.italics
		strikethrough: owned.strike
		underline: underline_value
		whitespace_nowrap: owned.one_line || truncated
		min_width_zero: truncated
		overflow_x_hidden: truncated
	}
}
pub fn scope() string { return 'Typography' }
pub fn name() string { return 'LabelLike' }
pub fn description() string {
	return 'A flexible, customizable label-like component that serves as a base for other label types.'
}
pub struct Example implements Owned {
pub:
	group string
	name string
	label LabelView
}
pub fn preview(theme &Theme) []Example {
	mut result := []Example{}
	for index, title in ['Default', 'Large', 'Small', 'XSmall'] {
		kind := [SizeKind.default_, .large, .small, .xsmall][index]
		text := if kind == .xsmall { 'Extra small size' } else { '${title} size' }
		result << Example{group: 'Sizes', name: title.clone(), label: new().size(LabelSize{kind: kind}).child(text).render(theme)}
	}
	result << Example{group: 'Styles', name: 'Bold', label: new().weight(700).child('Bold text').render(theme)}
	result << Example{group: 'Styles', name: 'Italic', label: new().italic().child('Italic text').render(theme)}
	result << Example{group: 'Styles', name: 'Underline', label: new().underline().child('Underlined text').render(theme)}
	result << Example{group: 'Styles', name: 'Strikethrough', label: new().strikethrough().child('Strikethrough text').render(theme)}
	result << Example{group: 'Styles', name: 'Inline Code', label: new().inline_code(theme).child('const value = 42;').render(theme)}
	result << Example{group: 'Colors', name: 'Default', label: new().child('Default color').render(theme)}
	result << Example{group: 'Colors', name: 'Accent', label: new().color(.accent).child('Accent color').render(theme)}
	result << Example{group: 'Colors', name: 'Error', label: new().color(.error).child('Error color').render(theme)}
	result << Example{group: 'Colors', name: 'Alpha', label: new().alpha(0.5).child('50% opacity').render(theme)}
	result << Example{group: 'Line Height', name: 'Default', label: new().child('Default line height\nMulti-line text').render(theme)}
	result << Example{group: 'Line Height', name: 'UI Label', label: new().line_height_style(.ui_label).child('UI label line height\nMulti-line text').render(theme)}
	result << Example{group: 'Special Cases', name: 'Single Line', label: new().single_line().child('This is a very long text that should be displayed in a single line').render(theme)}
	result << Example{group: 'Special Cases', name: 'Truncate', label: new().truncate().child('This is a very long text that should be truncated with an ellipsis').render(theme)}
	return result
}
