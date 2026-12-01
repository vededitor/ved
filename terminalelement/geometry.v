// SPDX-License-Identifier: GPL-3.0-or-later
module terminalelement

import math

pub const block_columns = 8
pub const block_lines = 24

pub fn hsla_equal(a Hsla, b Hsla) bool {
	return math.f32_bits(a.h) == math.f32_bits(b.h) && math.f32_bits(a.s) == math.f32_bits(b.s)
		&& math.f32_bits(a.l) == math.f32_bits(b.l) && math.f32_bits(a.a) == math.f32_bits(b.a)
}

fn copy_color(value &Color) Color {
	return Color{ kind: value.kind, named: value.named, r: value.r, g: value.g, b: value.b, index: value.index }
}

fn optional_color_equal(a ?Hsla, b ?Hsla) bool {
	if left := a {
		if right := b { return hsla_equal(left, right) }
		return false
	}
	return b == none
}

fn decoration_equal(a ?Decoration, b ?Decoration) bool {
	if left := a {
		if right := b {
			return optional_color_equal(left.color, right.color) && left.thickness == right.thickness && left.wavy == right.wavy
		}
		return false
	}
	return b == none
}

pub fn display_cursor_from(point GridPoint, display_offset u64) DisplayCursor {
	return DisplayCursor{ line: point.line + int(u32(display_offset)), col: point.column }
}

pub fn display_cursor_line(value DisplayCursor) int { return value.line }

pub fn display_cursor_col(value DisplayCursor) u64 { return value.col }

pub fn clone_display_cursor(value DisplayCursor) DisplayCursor { return value }

pub fn layout_point_new(line int, column int) LayoutPoint {
	return LayoutPoint{ line: line, column: column }
}

pub fn layout_point_line(value LayoutPoint) int { return value.line }

pub fn layout_point_column(value LayoutPoint) int { return value.column }

pub fn clone_layout_point(value LayoutPoint) LayoutPoint { return value }

pub fn default_layout_point() LayoutPoint { return LayoutPoint{} }

pub fn debug_layout_point(value LayoutPoint) string {
	return 'LayoutPoint { line: ${value.line}, column: ${value.column} }'
}

pub fn rust_f32_to_u64(value f32) u64 {
	if math.is_nan(f64(value)) || value <= 0 { return 0 }
	if f64(value) >= 18446744073709551616.0 { return u64(0xffffffffffffffff) }
	return u64(value)
}

pub fn rust_f32_to_i32(value f32) int {
	if math.is_nan(f64(value)) { return 0 }
	if value >= f32(2147483648.0) { return 2147483647 }
	if value <= f32(-2147483648.0) { return -2147483647 - 1 }
	return int(value)
}

fn saturating_add_i32(a int, b int) int {
	value := i64(a) + i64(b)
	if value > 2147483647 { return 2147483647 }
	if value < -2147483648 { return -2147483647 - 1 }
	return int(value)
}

fn floor32(v f32) f32 { return f32(math.floor(f64(v))) }

fn ceil32(v f32) f32 { return f32(math.ceil(f64(v))) }

fn round32(v f32) f32 { return f32(math.round(f64(v))) }

fn rust_max(a f32, b f32) f32 {
	if math.is_nan(f64(a)) { return b }
	if math.is_nan(f64(b)) { return a }
	return if a > b { a } else { b }
}

fn rust_min(a f32, b f32) f32 {
	if math.is_nan(f64(a)) { return b }
	if math.is_nan(f64(b)) { return a }
	return if a < b { a } else { b }
}

pub fn num_lines(bounds TerminalBounds) u64 {
	return rust_f32_to_u64(floor32(next_up_f32(bounds.bounds.size.height / bounds.line_height)))
}

pub fn num_columns(bounds TerminalBounds) u64 {
	return rust_f32_to_u64(floor32(next_up_f32(bounds.bounds.size.width / bounds.cell_width)))
}

pub fn next_up_f32(value f32) f32 {
	bits := math.f32_bits(value)
	if math.is_nan(f64(value)) || bits == 0x7f800000 { return value }
	if value == 0 { return math.f32_from_bits(1) }
	return math.f32_from_bits(if value > 0 { bits + 1 } else { bits - 1 })
}

fn length_pixels(value AbsoluteLength, rem_size f32) f32 {
	return if value.kind == .pixels { value.value } else { value.value * rem_size }
}

fn add_point(a Point, b Point) Point { return Point{ x: a.x + b.x, y: a.y + b.y } }

fn translated(bounds Bounds, origin Point) Bounds {
	return Bounds{ origin: add_point(bounds.origin, origin), size: bounds.size }
}

fn bounds_contains(bounds Bounds, point Point) bool {
	return pixels_cmp(point.x, bounds.origin.x) >= 0 && pixels_cmp(point.y, bounds.origin.y) >= 0 && pixels_cmp(point.x, bounds.origin.x + bounds.size.width) < 0 && pixels_cmp(point.y, bounds.origin.y + bounds.size.height) < 0
}

pub fn pixels_cmp(a f32, b f32) int {
	if !math.is_nan(f64(a)) && !math.is_nan(f64(b)) {
		if a < b { return -1 }
		if a > b { return 1 }
		return 0
	}
	left := math.f32_bits(a)
	right := math.f32_bits(b)
	l := if left & 0x80000000 != 0 { ~left } else { left | 0x80000000 }
	r := if right & 0x80000000 != 0 { ~right } else { right | 0x80000000 }
	if l < r { return -1 }
	if l > r { return 1 }
	return 0
}

fn pixels_max(a f32, b f32) f32 { return if pixels_cmp(a, b) > 0 { a } else { b } }

fn pixels_min(a f32, b f32) f32 { return if pixels_cmp(a, b) <= 0 { a } else { b } }

fn intersect_bounds(a Bounds, b Bounds) Bounds {
	x := pixels_max(a.origin.x, b.origin.x)
	y := pixels_max(a.origin.y, b.origin.y)
	right := pixels_max(pixels_min(a.origin.x + a.size.width, b.origin.x + b.size.width), x)
	bottom := pixels_max(pixels_min(a.origin.y + a.size.height, b.origin.y + b.size.height), y)
	return Bounds{ origin: Point{ x: x, y: y }, size: Size{ width: right - x, height: bottom - y } }
}

fn point_before_or_equal(a GridPoint, b GridPoint) bool {
	return a.line < b.line || (a.line == b.line && a.column <= b.column)
}

fn range_contains(range GridRange, point GridPoint) bool {
	return point_before_or_equal(range.start, point) && point_before_or_equal(point, range.end)
}

pub fn block_rect_new(point LayoutPoint, columns u64, lines u64, color Hsla) BlockElementLayoutRect {
	return BlockElementLayoutRect{ point: point, num_columns: columns, num_lines: lines, color: color }
}

pub fn clone_block_rect(value BlockElementLayoutRect) BlockElementLayoutRect { return value }

pub fn block_rect_line(value BlockElementLayoutRect) int {
	return (value.point.line + int(u32(value.num_lines)) - 1) / block_lines
}

pub fn block_rect_paint(value BlockElementLayoutRect, origin Point, dimensions TerminalBounds, host &Host) {
	w := dimensions.cell_width / f32(block_columns)
	h := dimensions.line_height / f32(block_lines)
	call(host, Command{ op: .paint_quad, bounds: Bounds{ origin: Point{ x: origin.x + f32(value.point.column) * w, y: origin.y + f32(value.point.line) * h }, size: Size{ width: f32(value.num_columns) * w, height: f32(value.num_lines) * h } }, color: value.color })
}

pub fn layout_rect_new(point LayoutPoint, cells u64, color Hsla) LayoutRect {
	return LayoutRect{ point: point, num_cells: cells, color: color }
}

pub fn clone_layout_rect(value LayoutRect) LayoutRect { return value }

pub fn default_layout_rect() LayoutRect { return LayoutRect{} }

pub fn layout_rect_paint(value LayoutRect, origin Point, dimensions TerminalBounds, host &Host) {
	call(host, Command{ op: .paint_quad, bounds: Bounds{ origin: Point{ x: floor32(origin.x + f32(value.point.column) * dimensions.cell_width), y: origin.y + f32(value.point.line) * dimensions.line_height }, size: Size{ width: ceil32(dimensions.cell_width * f32(value.num_cells)), height: dimensions.line_height } }, color: value.color })
}

pub fn background_region_new(line int, column int, color Hsla) BackgroundRegion {
	return background_region_with_extents(line, column, line, column, color)
}

pub fn background_region_with_extents(start_line int, start_col int, end_line int, end_col int, color Hsla) BackgroundRegion {
	return BackgroundRegion{ start_line: start_line, end_line: end_line, start_col: start_col, end_col: end_col, color: color }
}

pub fn clone_background_region(value BackgroundRegion) BackgroundRegion { return value }

pub fn background_can_merge(a BackgroundRegion, b BackgroundRegion) bool {
	if !hsla_equal(a.color, b.color) { return false }
	if a.start_line == b.start_line && a.end_line == b.end_line {
		return a.end_col + 1 == b.start_col || b.end_col + 1 == a.start_col
	}
	if a.start_col == b.start_col && a.end_col == b.end_col {
		return a.end_line + 1 == b.start_line || b.end_line + 1 == a.start_line
	}
	return false
}

pub fn background_merge(mut a BackgroundRegion, b BackgroundRegion) {
	a.start_line = if a.start_line < b.start_line { a.start_line } else { b.start_line }
	a.end_line = if a.end_line > b.end_line { a.end_line } else { b.end_line }
	a.start_col = if a.start_col < b.start_col { a.start_col } else { b.start_col }
	a.end_col = if a.end_col > b.end_col { a.end_col } else { b.end_col }
}

pub fn merge_background_regions(input Regions) Regions {
	mut regions := input.values.clone()
	mut changed := true
	for changed {
		changed = false
		for i := 0; i < regions.len; i++ {
			mut j := i + 1
			for j < regions.len {
				if background_can_merge(regions[i], regions[j]) {
					other := regions[j]
					regions.delete(j)
					background_merge(mut regions[i], other)
					changed = true
				} else {
					j++
				}
			}
		}
	}
	return Regions{ values: regions }
}

pub fn cursor_position(cursor DisplayCursor, dimensions TerminalBounds) ?Point {
	if cursor.line < int(u32(num_lines(dimensions))) {
		return Point{ x: floor32(f32(cursor.col) * dimensions.cell_width), y: floor32(f32(cursor.line) * dimensions.line_height) }
	}
	return none
}

pub fn is_decorative_character(c rune) bool {
	n := u32(c)
	return (n >= 0x2500 && n <= 0x257f) || (n >= 0x2580 && n <= 0x259f) || (n >= 0x25a0 && n <= 0x25ff) || (n >= 0x1fb00 && n <= 0x1fb3b) || (n >= 0xe0b0 && n <= 0xe0b7) || (n >= 0xe0b8 && n <= 0xe0bf) || (n >= 0xe0c0 && n <= 0xe0ca) || (n >= 0xe0cc && n <= 0xe0d1) || (n >= 0xe0d2 && n <= 0xe0d7)
}

pub fn is_app_chosen_exact_color(color Color) bool {
	return color.kind == .rgb || (color.kind == .indexed && color.index >= 16)
}

pub fn is_default_background_color(color Color) bool {
	return color.kind == .named && color.named == .background
}

pub fn sextant_char_to_filled_bits(c rune) ?u8 {
	if u32(c) < 0x1fb00 { return none }
	offset := u32(c) - 0x1fb00
	if offset > 0x3b { return none }
	return u8(offset + 1 + u32(offset >= 20) + u32(offset >= 40))
}

pub fn quadrant_char_to_filled_bits(c rune) ?u8 {
	return match c {
		`▘` { u8(1) }
		`▝` { u8(2) }
		`▖` { u8(4) }
		`▗` { u8(8) }
		`▚` { u8(9) }
		`▞` { u8(6) }
		`▛` { u8(7) }
		`▜` { u8(11) }
		`▙` { u8(13) }
		`▟` { u8(14) }
		else { none }
	}
}

pub fn block_char_to_rect(c rune) ?BlockRect {
	n := u32(c)
	if n == 0x2580 { return BlockRect{ width: 8, height: 12 } }
	if n >= 0x2581 && n <= 0x2588 {
		h := int(n - 0x2580) * 3
		return BlockRect{ line: 24 - h, width: 8, height: h }
	}
	if n >= 0x2589 && n <= 0x258f { return BlockRect{ width: int(0x2590 - n), height: 24 } }
	return match n {
		0x2590 { BlockRect{ column: 4, width: 4, height: 24 } }
		0x2594 { BlockRect{ width: 8, height: 3 } }
		0x2595 { BlockRect{ column: 7, width: 1, height: 24 } }
		else { none }
	}
}

pub fn shade_char_to_opacity(c rune) ?f32 {
	return match c {
		`░` { f32(0.25) }
		`▒` { f32(0.5) }
		`▓` { f32(0.75) }
		else { none }
	}
}

pub fn push_block_element_region(mut regions Regions, point LayoutPoint, rect BlockRect, color Hsla) {
	sl := point.line * block_lines + rect.line
	sc := point.column * block_columns + rect.column
	el := sl + rect.height - 1
	ec := sc + rect.width - 1
	if regions.values.len > 0 {
		last := regions.values.last()
		if hsla_equal(last.color, color) && last.start_line == sl && last.end_line == el && last.end_col + 1 == sc {
			regions.values[regions.values.len - 1].end_col = ec
			return
		}
	}
	regions.values << background_region_with_extents(sl, sc, el, ec, color)
}

pub fn collect_block_element_regions(mut regions Regions, point LayoutPoint, c rune, color Hsla) bool {
	if rect := block_char_to_rect(c) {
		push_block_element_region(mut regions, point, rect, color)
		return true
	}
	if bits := quadrant_char_to_filled_bits(c) {
		for row in 0 .. 2 {
			for column in 0 .. 2 {
				if bits & (u8(1) << u8(row * 2 + column)) != 0 {
					push_block_element_region(mut regions, point, BlockRect{ column: column * 4, line: row * 12, width: 4, height: 12 }, color)
				}
			}
		}
		return true
	}
	if bits := sextant_char_to_filled_bits(c) {
		for row in 0 .. 3 {
			for column in 0 .. 2 {
				if bits & (u8(1) << u8(row * 2 + column)) != 0 {
					push_block_element_region(mut regions, point, BlockRect{ column: column * 4, line: row * 8, width: 4, height: 8 }, color)
				}
			}
		}
		return true
	}
	if opacity := shade_char_to_opacity(c) {
		push_block_element_region(mut regions, point, BlockRect{ width: 8, height: 24 }, Hsla{ h: color.h, s: color.s, l: color.l, a: color.a * opacity })
		return true
	}
	return false
}

pub fn block_element_regions_to_rects(regions Regions) GridLayout {
	merged := merge_background_regions(regions)
	mut rects := []BlockElementLayoutRect{cap: merged.values.len}
	for region in merged.values {
		rects << block_rect_new(layout_point_new(region.start_line, region.start_col), u64(region.end_col - region.start_col + 1), u64(region.end_line - region.start_line + 1), region.color)
	}
	return GridLayout{ block_rects: rects }
}

pub fn is_blank(cell &Cell) bool {
	return (cell.character == ` ` || cell.character == `\t`) && is_default_background_color(cell.bg) && !cell.hyperlink_present && !(cell.underline || cell.inverse || cell.strikeout)
}

pub fn to_highlighted_range_lines(range GridRange, layout &LayoutState, origin Point) HighlightLines {
	offset := if layout.display_offset > 2147483647 {
		2147483647
	} else {
		int(layout.display_offset)
	}
	start := saturating_add_i32(range.start.line, offset)
	end := saturating_add_i32(range.end.line, offset)
	nlines := num_lines(layout.dimensions)
	ncolumns := num_columns(layout.dimensions)
	line_limit := int(u32(nlines))
	if end < 0 || start > line_limit { return HighlightLines{} }
	clamped_start := u64(if start > 0 { start } else { 0 })
	clamped_end := u64(if end < line_limit { end } else { line_limit })
	mut lines := []FloatRange{}
	for line := clamped_start; line <= clamped_end; line++ {
		mut first := u64(0)
		mut last := ncolumns
		if line == clamped_start && start >= 0 { first = range.start.column }
		if line == clamped_end && end <= line_limit { last = range.end.column + 1 }
		lines << FloatRange{ start: origin.x + f32(first) * layout.dimensions.cell_width, end: origin.x + f32(last) * layout.dimensions.cell_width }
		if line == u64(0xffffffffffffffff) { break }
	}
	return HighlightLines{ present: true, start_y: origin.y + f32(clamped_start) * layout.dimensions.line_height, lines: lines }
}

pub fn convert_color(color Color, theme Theme, host &Host) Hsla {
	if color.kind != .named { return host.palette(host.owner.id, color, theme) or { panic(err) } }
	return match color.named {
		.black { theme.black }
		.red { theme.red }
		.green { theme.green }
		.yellow { theme.yellow }
		.blue { theme.blue }
		.magenta { theme.magenta }
		.cyan { theme.cyan }
		.white { theme.white }
		.bright_black { theme.bright_black }
		.bright_red { theme.bright_red }
		.bright_green { theme.bright_green }
		.bright_yellow { theme.bright_yellow }
		.bright_blue { theme.bright_blue }
		.bright_magenta { theme.bright_magenta }
		.bright_cyan { theme.bright_cyan }
		.bright_white { theme.bright_white }
		.dim_black { theme.dim_black }
		.dim_red { theme.dim_red }
		.dim_green { theme.dim_green }
		.dim_yellow { theme.dim_yellow }
		.dim_blue { theme.dim_blue }
		.dim_magenta { theme.dim_magenta }
		.dim_cyan { theme.dim_cyan }
		.dim_white { theme.dim_white }
		.foreground { theme.foreground }
		.background { theme.ansi_background }
		.cursor { theme.cursor }
		.bright_foreground { theme.bright_foreground }
		.dim_foreground { theme.dim_foreground }
	}
}

pub fn debug_block_rect(value BlockElementLayoutRect, host &Host) string {
	p := debug_layout_point(value.point)
	c := native_debug(host, DebugRequest{ kind: .hsla, color: value.color })
	return 'BlockElementLayoutRect { point: ${p}, num_of_columns: ${value.num_columns}, num_of_lines: ${value.num_lines}, color: ${c} }'
}

pub fn debug_layout_rect(value LayoutRect, host &Host) string {
	p := debug_layout_point(value.point)
	c := native_debug(host, DebugRequest{ kind: .hsla, color: value.color })
	return 'LayoutRect { point: ${p}, num_of_cells: ${value.num_cells}, color: ${c} }'
}

pub fn debug_background_region(value BackgroundRegion, host &Host) string {
	c := native_debug(host, DebugRequest{ kind: .hsla, color: value.color })
	return 'BackgroundRegion { start_line: ${value.start_line}, start_col: ${value.start_col}, end_line: ${value.end_line}, end_col: ${value.end_col}, color: ${c} }'
}
