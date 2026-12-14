// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/onboarding/src/theme_preview.rs.
module onboardingthemepreview

import math
import sync.arc

pub const skeleton_height_default = f32(2)
pub const sidebar_skeleton_item_count = 8
pub const sidebar_width_default = f32(0.25)
pub const root_radius = f32(8)
pub const root_border = f32(2)
pub const root_padding = f32(2)
pub const child_border = f32(1)
// The pinned ui::utils::inner_corner_radius helper computes
// max(parent_radius - parent_border - parent_padding + self_border, 0).
pub const child_radius = f32(5)

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}
fn (color Hsla) alpha(value f32) Hsla { return Hsla{h: color.h, s: color.s, l: color.l, a: value} }
// Rebuild a scalar color at the Arc borrowing boundary. This makes the copied
// projection independent of the Arc owner to the current ownership checker.
fn (color &Hsla) copied() Hsla { return Hsla{h: color.h, s: color.s, l: color.l, a: color.a} }
pub struct ThemeColors implements Copy {
pub:
	text Hsla
	panel_background Hsla
	editor_background Hsla
	background Hsla
	border Hsla
}
pub struct Theme implements Owned {
pub:
	name string
	colors ThemeColors
	syntax map[string]Hsla
}
pub struct Bordered {}
pub struct Borderless {}
pub struct SideBySide implements Owned {
pub:
	theme arc.Arc[Theme]
}
pub type ThemePreviewStyle = Bordered | Borderless | SideBySide
/// Shows a theme as an abstract illustration of a thumbnail-sized editor.
pub struct ThemePreviewTile implements Owned {
mut:
	theme arc.Arc[Theme]
	seed f32
	preview_style ThemePreviewStyle = Bordered{}
}
pub fn new(theme arc.Arc[Theme], seed f32) ThemePreviewTile {
	return ThemePreviewTile{theme: theme, seed: seed}
}
pub fn (tile ThemePreviewTile) style(style ThemePreviewStyle) ThemePreviewTile {
	mut owned := tile
	owned.preview_style = style
	return owned
}
pub enum Unit { pixels relative rems }
pub struct Length implements Copy {
pub:
	value f32
	unit Unit
}
pub enum Direction { none horizontal vertical }
// Typed GPUI adapter tree: it owns all descendants and contains copied style
// values, so the Arc<Theme> is free to leave scope after rendering.
pub struct Node implements Owned {
pub:
	width ?Length
	height ?Length
	full_width bool
	full_height bool
	direction Direction
	padding_pixels f32
	padding_rems f32
	gap_rems f32
	margin_left_relative f32
	background ?Hsla
	radius f32
	rounded_full bool
	border f32
	border_color ?Hsla
	overflow_hidden bool
	relative_position bool
	absolute_position bool
	left_relative f32
	children []Node
}
pub fn item_skeleton(width Length, height Length, background Hsla) Node {
	return Node{width: width, height: height, rounded_full: true, background: background}
}
pub fn render_sidebar_skeleton_items(seed f32, colors &ThemeColors, skeleton_height Length) []Node {
	mut items := []Node{cap: sidebar_skeleton_item_count}
	for index in 0 .. sidebar_skeleton_item_count {
		value := math.sinf(seed * 1000 + f32(index) * 10) * f32(0.5) + f32(0.5)
		width := f32(0.5) + value * f32(0.45)
		items << item_skeleton(Length{value: width, unit: .relative}, skeleton_height, colors.text.alpha(0.45))
	}
	return items
}
pub fn render_pseudo_code_skeleton(seed f32, theme arc.Arc[Theme], skeleton_height Length) Node {
	data := theme.get()
	mut colors := []Hsla{cap: 7}
	for token in ['keyword', 'function', 'string', 'variable', 'type', 'punctuation', 'comment'] {
		colors << data.syntax[token] or { data.colors.text }
	}
	mut lines := []Node{cap: 10}
	for line_index in 0 .. 10 {
		block_count := int(math.round((math.sinf(seed * 30 + f32(line_index) * 12) * f32(0.5) + f32(0.5)) * 3)) + 2
		step := line_index % 6
		indent := if step < 3 { f32(step) * f32(0.1) } else { f32(5 - step) * f32(0.1) }
		mut blocks := []Node{cap: block_count}
		for block_index in 0 .. block_count {
			value := math.sinf(seed * 100 + f32(line_index) * 20 + f32(block_index) * 5) * f32(0.5) + f32(0.5)
			width := f32(0.05) + value * f32(0.2)
			color_index := int(math.abs(math.sinf(seed * 10 + f32(line_index) * 7 + f32(block_index) * 3) * f32(3.5))) % colors.len
			blocks << item_skeleton(Length{value: width, unit: .relative}, skeleton_height, colors[color_index])
		}
		lines << Node{direction: .horizontal, gap_rems: 0.125, margin_left_relative: indent, children: blocks}
	}
	return Node{direction: .vertical, full_width: true, full_height: true, padding_rems: 0.25, gap_rems: 0.375, children: lines}
}
pub fn render_sidebar(seed f32, colors &ThemeColors, width Length, skeleton_height Length) Node {
	return Node{direction: .vertical, full_height: true, width: width, padding_rems: 0.5, gap_rems: 0.25, background: colors.panel_background, children: render_sidebar_skeleton_items(seed, colors, skeleton_height)}
}
pub fn render_pane(seed f32, theme arc.Arc[Theme], skeleton_height Length) Node {
	background := theme.get().colors.editor_background.copied()
	return Node{padding_rems: 0.5, full_width: true, full_height: true, overflow_hidden: true, background: background, children: [render_pseudo_code_skeleton(seed, theme, skeleton_height)]}
}
pub fn render_editor(seed f32, theme arc.Arc[Theme], sidebar_width Length, skeleton_height Length) Node {
	colors := theme.get().colors
	sidebar := render_sidebar(seed, &colors, sidebar_width, skeleton_height)
	pane := render_pane(seed, theme, skeleton_height)
	return Node{direction: .horizontal, full_width: true, full_height: true, background: colors.background.alpha(1), children: [sidebar, pane]}
}
pub fn render_borderless(seed f32, theme arc.Arc[Theme]) Node {
	return render_editor(seed, theme, Length{value: sidebar_width_default, unit: .relative}, Length{value: skeleton_height_default})
}
pub fn render_border(seed f32, theme arc.Arc[Theme]) Node {
	border_color := theme.get().colors.border.copied()
	editor := render_editor(seed, theme.clone(), Length{value: sidebar_width_default, unit: .relative}, Length{value: skeleton_height_default})
	child := Node{full_width: true, full_height: true, radius: child_radius, border: child_border, border_color: border_color, children: [editor]}
	return Node{full_width: true, full_height: true, padding_pixels: root_padding, radius: root_radius, children: [child]}
}
pub fn render_side_by_side(seed f32, theme arc.Arc[Theme], other_theme arc.Arc[Theme], border_color Hsla) Node {
	width := Length{value: 0.2, unit: .relative}
	height := Length{value: skeleton_height_default}
	first := Node{full_width: true, full_height: true, children: [render_editor(seed, theme, width, height)]}
	background := other_theme.get().colors.editor_background.copied()
	second := Node{full_width: true, full_height: true, absolute_position: true, left_relative: 0.5, background: background, children: [render_editor(seed, other_theme, width, height)]}
	child := Node{direction: .horizontal, full_width: true, full_height: true, relative_position: true, radius: child_radius, border: child_border, border_color: border_color, overflow_hidden: true, children: [first, second]}
	return Node{full_width: true, full_height: true, padding_pixels: root_padding, radius: root_radius, children: [child]}
}
pub fn (tile ThemePreviewTile) render(active_theme_border Hsla) Node {
	owned := tile
	match owned.preview_style {
		Bordered { return render_border(owned.seed, owned.theme) }
		Borderless { return render_borderless(owned.seed, owned.theme) }
		SideBySide { return render_side_by_side(owned.seed, owned.theme, owned.preview_style.theme, active_theme_border) }
	}
}
pub fn scope() string { return 'Onboarding' }
pub fn name() string { return 'Theme Preview Tile' }
pub fn sort_name() string { return name() }
pub fn description() string { return 'Shows a preview of a theme as an abstract illustration of a thumbnail-sized editor.' }
pub struct Example implements Owned {
pub:
	group string
	name string
	width f32
	height f32
	tile Node
}
pub fn preview(registry &map[string]arc.Arc[Theme], active_theme_border Hsla) []Example {
	mut examples := []Example{}
	if 'One Dark' in registry {
		theme := (*registry)['One Dark'].clone()
		examples << Example{group: 'Default', name: 'Default', width: 240, height: 180, tile: new(theme, 0.42).render(active_theme_border)}
	}
	for theme_name in ['One Dark', 'One Light', 'Gruvbox Dark', 'Gruvbox Light'] {
		if theme_name in registry {
			theme := (*registry)[theme_name].clone()
			examples << Example{group: 'Default Themes', name: theme_name.clone(), width: 200, height: 140, tile: new(theme, 0.42).render(active_theme_border)}
		}
	}
	return examples
}
