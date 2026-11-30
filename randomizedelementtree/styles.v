// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

pub const labels = ['Retained glyphs: abc Ω',
	'Retained glyphs: abc Ω, now with enough words that narrow parents wrap them',
	'Line one: abc Ω\nLine two wraps when narrow enough', 'Ω', '']

fn random_color(mut rng OwnedRng) Color {
	h := random_f32(mut rng, 0, 1)
	s := random_f32(mut rng, 0.25, 0.9)
	l := random_f32(mut rng, 0.18, 0.82)
	return Color{ h: h, s: s, l: l, a: 1 }
}

fn random_opacity(mut rng OwnedRng) f32 { return random_f32(mut rng, 0.25, 1) }

pub fn text_style_default() TextStyle {
	return TextStyle{ color: Color{ a: 1 }, highlight_color: Color{ a: 1 }, font_size: 14, line_height_relative: true, line_height: 1.3 }
}

pub fn rich_layout_default() RichLayout { return RichLayout{ text: text_style_default() } }

fn features_random(density f64, mut rng OwnedRng) Features {
	a := random_bool(mut rng, density)
	c := random_bool(mut rng, density)
	k := random_bool(mut rng, density)
	return Features{ action_handler: a, click_handler: c, key_context: k }
}

fn features_handler_count(features &Features) int {
	return int(features.action_handler) + int(features.click_handler)
}

fn style_random_root(mut rng OwnedRng) ElementStyle {
	background := random_color(mut rng)
	border_color := random_color(mut rng)
	opacity := random_opacity(mut rng)
	border := random_f32(mut rng, 0, 4)
	radius := random_f32(mut rng, 0, 18)
	width := random_f32(mut rng, 520, 980)
	height := random_f32(mut rng, 360, 760)
	padding := random_f32(mut rng, 4, 18)
	gap := random_f32(mut rng, 2, 14)
	clipped := random_bool(mut rng, 0.5)
	vertical := random_bool(mut rng, 0.5)
	wrap := random_bool(mut rng, 0.7)
	return ElementStyle{ background: background, border_color: border_color, opacity: opacity, border_width: border, corner_radius: radius, width: width, height: height, padding: padding, gap: gap, clipped: clipped, visible: true, vertical: vertical, wrap: wrap, rich: rich_layout_default() }
}

fn style_random_child(mut rng OwnedRng) ElementStyle {
	background := random_color(mut rng)
	border_color := random_color(mut rng)
	opacity := random_opacity(mut rng)
	border := random_f32(mut rng, 0, 4)
	radius := random_f32(mut rng, 0, 14)
	width := random_f32(mut rng, 36, 220)
	height := random_f32(mut rng, 28, 180)
	padding := random_f32(mut rng, 1, 10)
	gap := random_f32(mut rng, 1, 8)
	clipped := random_bool(mut rng, 0.3)
	visible := random_bool(mut rng, 0.9)
	vertical := random_bool(mut rng, 0.5)
	wrap := random_bool(mut rng, 0.4)
	return ElementStyle{ background: background, border_color: border_color, opacity: opacity, border_width: border, corner_radius: radius, width: width, height: height, padding: padding, gap: gap, clipped: clipped, visible: visible, vertical: vertical, wrap: wrap, rich: rich_layout_default() }
}

fn style_randomize_border(mut style ElementStyle, mut rng OwnedRng) {
	style.border_color = random_color(mut rng)
	style.border_width = random_f32(mut rng, 0, 5)
	style.corner_radius = random_f32(mut rng, 0, 18)
}

fn style_mutate_layout(mut style ElementStyle, mut rng OwnedRng) {
	if random_bool(mut rng, 0.2) {
		style.vertical = random_bool(mut rng, 0.5)
		style.wrap = random_bool(mut rng, 0.4)
		style.padding = random_f32(mut rng, 0, 12)
		style.gap = random_f32(mut rng, 0, 10)
		rich_randomize_layout(mut style.rich, mut rng)
		return
	}
	match random_i32(mut rng, 0, 14) {
		0 { style.vertical = !style.vertical }
		1 { style.wrap = !style.wrap }
		2 { style.padding = random_f32(mut rng, 0, 12) }
		3 { style.gap = random_f32(mut rng, 0, 10) }
		else { rich_mutate_one_layout_field(mut style.rich, mut rng) }
	}
}

fn popup_random(mut rng OwnedRng) Popup {
	priority := random_usize(mut rng, 0, 3)
	x := random_f32(mut rng, 0, 400)
	y := random_f32(mut rng, 0, 300)
	width := random_f32(mut rng, 40, 180)
	height := random_f32(mut rng, 20, 90)
	label := random_usize(mut rng, 0, labels.len)
	color := random_color(mut rng)
	return Popup{ priority: priority, offset_x: x, offset_y: y, width: width, height: height, label: label, color: color }
}

fn popup_mutate(mut popup Popup, mut rng OwnedRng) {
	match random_i32(mut rng, 0, 6) {
		0 { popup.priority = random_usize(mut rng, 0, 3) }
		1 {
			popup.offset_x = random_f32(mut rng, 0, 400)
			popup.offset_y = random_f32(mut rng, 0, 300)
		}
		2 { popup.width = random_f32(mut rng, 40, 180) }
		3 { popup.height = random_f32(mut rng, 20, 90) }
		4 { popup.label = (popup.label + random_usize(mut rng, 1, labels.len)) % labels.len }
		else { popup.color = random_color(mut rng) }
	}
}

fn rich_random(mut rng OwnedRng) RichLayout {
	mut rich := rich_layout_default()
	rich.display_none = random_bool(mut rng, 0.06)
	rich_randomize_layout(mut rich, mut rng)
	if random_bool(mut rng, 0.5) {
		rich.text_override = true
		text_randomize(mut rich.text, mut rng)
	}
	if random_bool(mut rng, 0.6) { rich_randomize_measured(mut rich, mut rng) }
	if random_bool(mut rng, 0.2) { rich.popup = popup_random(mut rng) }
	return rich
}

fn random_pair(mut rng OwnedRng, max u16) Pair16 {
	first := random_u16(mut rng, 1, max)
	second := random_u16(mut rng, 1, max)
	return Pair16{first, second}
}

fn random_inset(mut rng OwnedRng) Point {
	x := random_f32(mut rng, 0, 24)
	y := random_f32(mut rng, 0, 24)
	return Point{x, y}
}

fn optional_f32(mut rng OwnedRng, probability f64, low f32, high f32) ?f32 {
	if random_bool(mut rng, probability) { return random_f32(mut rng, low, high) }
	return none
}

fn rich_randomize_layout(mut rich RichLayout, mut rng OwnedRng) {
	rich.grid = if random_bool(mut rng, 0.18) { ?Pair16(random_pair(mut rng, 3)) } else { none }
	rich.grid_span = if random_bool(mut rng, 0.15) {
		?Pair16(random_pair(mut rng, 2))
	} else {
		none
	}
	rich.absolute_inset = if random_bool(mut rng, 0.12) {
		?Point(random_inset(mut rng))
	} else {
		none
	}
	rich.auto_width = random_bool(mut rng, 0.45)
	rich.auto_height = random_bool(mut rng, 0.45)
	rich.min_width = optional_f32(mut rng, 0.2, 0, 60)
	rich.max_width = optional_f32(mut rng, 0.2, 60, 240)
	rich.min_height = optional_f32(mut rng, 0.2, 0, 50)
	rich.max_height = optional_f32(mut rng, 0.2, 50, 200)
	rich.rem_sized = random_bool(mut rng, 0.35)
	rich.rem_size_override = optional_f32(mut rng, 0.15, 10, 22)
	rich.margin = if random_bool(mut rng, 0.4) { random_f32(mut rng, 0, 8) } else { 0 }
	rich.flex_basis = optional_f32(mut rng, 0.2, 16, 120)
	rich.flex_grow = if random_bool(mut rng, 0.25) { 1 } else { 0 }
	rich.flex_shrink = if random_bool(mut rng, 0.5) { 1 } else { 0 }
	rich.scrollbar_width = optional_f32(mut rng, 0.15, 0, 12)
	rich.align_items = random_align_items(mut rng)
	rich.align_self = random_align_self(mut rng)
	rich.align_content = random_align_content(mut rng)
	rich.justify_content = random_justify_content(mut rng)
	rich.aspect_ratio = optional_f32(mut rng, 0.15, 0.5, 2.5)
	rich.unkeyed = random_bool(mut rng, 0.3)
}

fn toggle_float(value ?f32, mut rng OwnedRng, low f32, high f32) ?f32 {
	if value != none && random_bool(mut rng, 0.5) { return none }
	return random_f32(mut rng, low, high)
}

fn rich_mutate_one_layout_field(mut rich RichLayout, mut rng OwnedRng) {
	match random_i32(mut rng, 0, 22) {
		0 { rich.auto_width = !rich.auto_width }
		1 { rich.auto_height = !rich.auto_height }
		2 { rich.rem_sized = !rich.rem_sized }
		3 {
			rich.margin = if rich.margin == 0 || random_bool(mut rng, 0.7) {
				random_f32(mut rng, 0, 8)
			} else {
				0
			}
		}
		4 { rich.flex_grow = if rich.flex_grow == 0 { 1 } else { 0 } }
		5 { rich.flex_shrink = if rich.flex_shrink == 0 { 1 } else { 0 } }
		6 { rich.align_items = random_align_items(mut rng) }
		7 { rich.justify_content = random_justify_content(mut rng) }
		8 { rich.aspect_ratio = toggle_float(rich.aspect_ratio, mut rng, 0.5, 2.5) }
		9 { rich.unkeyed = !rich.unkeyed }
		10 {
			rich.grid = if rich.grid != none && random_bool(mut rng, 0.5) {
				none
			} else {
				?Pair16(random_pair(mut rng, 3))
			}
		}
		11 {
			rich.grid_span = if rich.grid_span != none && random_bool(mut rng, 0.5) {
				none
			} else {
				?Pair16(random_pair(mut rng, 2))
			}
		}
		12 {
			rich.absolute_inset = if rich.absolute_inset != none && random_bool(mut rng, 0.5) {
				none
			} else {
				?Point(random_inset(mut rng))
			}
		}
		13 { rich.min_width = toggle_float(rich.min_width, mut rng, 0, 60) }
		14 { rich.max_width = toggle_float(rich.max_width, mut rng, 60, 240) }
		15 { rich.min_height = toggle_float(rich.min_height, mut rng, 0, 50) }
		16 { rich.max_height = toggle_float(rich.max_height, mut rng, 50, 200) }
		17 { rich.rem_size_override = toggle_float(rich.rem_size_override, mut rng, 10, 22) }
		18 { rich.flex_basis = toggle_float(rich.flex_basis, mut rng, 16, 120) }
		19 { rich.scrollbar_width = toggle_float(rich.scrollbar_width, mut rng, 0, 12) }
		20 { rich.align_self = random_align_self(mut rng) }
		else { rich.align_content = random_align_content(mut rng) }
	}
}

fn random_align_items(mut rng OwnedRng) ?Alignment {
	return match random_i32(mut rng, 0, 5) {
		0 { ?Alignment(.flex_start) }
		1 { ?Alignment(.center) }
		2 { ?Alignment(.flex_end) }
		3 { ?Alignment(.stretch) }
		else { none }
	}
}

fn random_align_self(mut rng OwnedRng) ?Alignment {
	return match random_i32(mut rng, 0, 5) {
		0 { ?Alignment(.flex_start) }
		1 { ?Alignment(.center) }
		2 { ?Alignment(.flex_end) }
		3 { ?Alignment(.stretch) }
		else { none }
	}
}

fn random_align_content(mut rng OwnedRng) ?Alignment {
	return match random_i32(mut rng, 0, 5) {
		0 { ?Alignment(.flex_start) }
		1 { ?Alignment(.center) }
		2 { ?Alignment(.space_between) }
		3 { ?Alignment(.flex_end) }
		else { none }
	}
}

fn random_justify_content(mut rng OwnedRng) ?Alignment {
	return match random_i32(mut rng, 0, 5) {
		0 { ?Alignment(.flex_start) }
		1 { ?Alignment(.center) }
		2 { ?Alignment(.space_between) }
		3 { ?Alignment(.flex_end) }
		else { none }
	}
}

fn text_randomize(mut text TextStyle, mut rng OwnedRng) {
	text.color = random_color(mut rng)
	text.highlight_color = random_color(mut rng)
	text.highlight_bg = random_color(mut rng)
	text.size_in_rems = random_bool(mut rng, 0.5)
	text.font_size = if text.size_in_rems {
		random_f32(mut rng, 0.75, 1.5)
	} else {
		random_f32(mut rng, 10, 22)
	}
	text.line_height_relative = random_bool(mut rng, 0.5)
	text.line_height = if text.line_height_relative {
		random_f32(mut rng, 1.1, 1.8)
	} else {
		random_f32(mut rng, 0.9, 2.0)
	}
	text.white_space = if random_bool(mut rng, 0.35) { .nowrap } else { .normal }
	text.text_overflow = random_text_overflow(mut rng)
	text.line_clamp = random_line_clamp(mut rng)
	text.text_align = random_text_align(mut rng)
	text.kind = random_text_kind(mut rng)
}

fn text_mutate(mut text TextStyle, mut rng OwnedRng) {
	if random_bool(mut rng, 0.2) {
		text_randomize(mut text, mut rng)
		return
	}
	match random_i32(mut rng, 0, 9) {
		0 { text.color = random_color(mut rng) }
		1 {
			text.highlight_color = random_color(mut rng)
			text.highlight_bg = random_color(mut rng)
		}
		2 {
			text.size_in_rems = random_bool(mut rng, 0.5)
			text.font_size = if text.size_in_rems {
				random_f32(mut rng, 0.75, 1.5)
			} else {
				random_f32(mut rng, 10, 22)
			}
		}
		3 {
			text.line_height_relative = random_bool(mut rng, 0.5)
			text.line_height = if text.line_height_relative {
				random_f32(mut rng, 1.1, 1.8)
			} else {
				random_f32(mut rng, 0.9, 2.0)
			}
		}
		4 { text.white_space = if text.white_space == .normal { .nowrap } else { .normal } }
		5 { text.text_overflow = random_text_overflow(mut rng) }
		6 { text.line_clamp = random_line_clamp(mut rng) }
		7 { text.text_align = random_text_align(mut rng) }
		else { text.kind = random_text_kind(mut rng) }
	}
}

fn random_text_overflow(mut rng OwnedRng) ?TextOverflow {
	return match random_i32(mut rng, 0, 5) {
		0 { ?TextOverflow(.truncate) }
		1 { ?TextOverflow(.truncate_start) }
		2 { ?TextOverflow(.truncate_middle) }
		else { none }
	}
}

fn random_line_clamp(mut rng OwnedRng) ?int {
	return match random_i32(mut rng, 0, 4) {
		0 { ?int(1) }
		1 { ?int(2) }
		else { none }
	}
}

fn random_text_align(mut rng OwnedRng) TextAlign {
	return match random_i32(mut rng, 0, 3) {
		0 { .left }
		1 { .center }
		else { .right }
	}
}

fn random_text_kind(mut rng OwnedRng) TextKind {
	return match random_i32(mut rng, 0, 3) {
		0 { .plain }
		1 { .styled_runs }
		else { .interactive }
	}
}
