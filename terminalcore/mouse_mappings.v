// SPDX-License-Identifier: GPL-3.0-or-later
// Zed crates/terminal/src/mappings/mouse.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module terminalcore

import math

/// Most of the code, and specifically the constants, in this are copied from Alacritty,
/// with modifications for our circumstances
enum MouseFormat {
	normal
	utf8
	sgr
}

fn from_mode(mode Modes) MouseFormat {
	if mode.contains(mode_sgr_mouse) { return .sgr }
	if mode.contains(mode_utf8_mouse) { return .utf8 }
	return .normal
}

enum MouseButtonCode {
	left_button   = 0
	middle_button = 1
	right_button  = 2
	left_move     = 32
	middle_move   = 33
	right_move    = 34
	none_move     = 35
	scroll_up     = 64
	scroll_down   = 65
	other         = 99
}

fn from_move_button(button ?MouseButton) MouseButtonCode {
	pressed := button or { return .none_move }
	return match pressed {
		.left { .left_move }
		.middle { .middle_move }
		.right { .right_move }
		.navigate { .other }
	}
}

fn from_button(button MouseButton) MouseButtonCode {
	return match button {
		.left { .left_button }
		.middle { .middle_button }
		.right { .right_button }
		.navigate { .other }
	}
}

fn from_scroll(event ScrollEvent) MouseButtonCode {
	return if event.delta_y > 0 { .scroll_up } else { .scroll_down }
}

fn (button MouseButtonCode) is_other() bool {
	return button == .other
}

// Keep a single encoded report, even for large scroll deltas.
pub struct ScrollReports implements Owned {
pub:
	bytes []u8
	count u32
}

fn line_count(lines int) u32 {
	// The source delta is i32 even on hosts with a wider int.
	if lines <= min_i32 { return u32(2147483648) }
	if lines >= max_i32 { return u32(max_i32) }
	return if lines < 0 { u32(-i64(lines)) } else { u32(lines) }
}

pub fn scroll_report(point Point, lines int, event ScrollEvent, mode Modes) ?ScrollReports {
	if !mode.intersects(mode_mouse) { return none }
	report := mouse_report(point, from_scroll(event), true, event.modifiers, from_mode(mode))?
	return ScrollReports{bytes: report, count: line_count(lines)}
}

pub fn alt_scroll(lines int) ![]u8 {
	count := line_count(lines)
	// Keep the buffer representable on hosts with 32-bit array lengths.
	if count > u32(max_i32 / 3) { return error('Alternate scroll exceeds byte array limit') }
	cmd := if lines > 0 { u8(`A`) } else { u8(`B`) }
	mut content := []u8{cap: int(count) * 3}
	for _ in 0 .. count {
		content << u8(0x1b)
		content << u8(`O`)
		content << cmd
	}
	return content
}

pub fn mouse_button_report(point Point, button MouseButton, modifiers Modifiers, pressed bool, mode Modes) ?[]u8 {
	code := from_button(button)
	if code.is_other() || !mode.intersects(mode_mouse) { return none }
	return mouse_report(point, code, pressed, modifiers, from_mode(mode))
}

pub fn mouse_moved_report(point Point, button ?MouseButton, modifiers Modifiers, mode Modes) ?[]u8 {
	code := from_move_button(button)
	if code.is_other() || !mode.intersects(mode_mouse_motion.bitor(mode_mouse_drag)) { return none }
	//Only drags are reported in drag mode, so block NoneMove.
	if mode.contains(mode_mouse_drag) && code == .none_move { return none }
	return mouse_report(point, code, true, modifiers, from_mode(mode))
}

pub fn grid_point(pos PixelPoint, size TerminalBounds, display_offset int) Point {
	point, _ := grid_point_and_side(pos, size, display_offset)
	return point
}

// Rust float-to-integer casts saturate, including when the cursor is offscreen.
fn cell_index(value f32) int {
	if math.is_nan(value) { return 0 }
	if value >= f32(max_int) { return max_int }
	if value <= f32(min_int) { return min_int }
	return int(value)
}

pub fn grid_point_and_side(pos PixelPoint, size TerminalBounds, display_offset int) (Point, SelectionSide) {
	if size.cell_width <= 0 || size.line_height <= 0 { return Point{}, .left }
	mut column := int_max(0, cell_index(pos.x / size.cell_width))
	cell_x := math.mod(math.max(0, f64(pos.x)), f64(size.cell_width))
	mut side := if cell_x > size.cell_width / 2 { SelectionSide.right } else { SelectionSide.left }
	last_column := int_max(0, size.num_columns() - 1)
	if column > last_column {
		column = last_column
		side = .right
	}
	mut line := int_max(min_i32, int_min(max_i32, cell_index(pos.y / size.line_height)))
	bottom := int_max(0, size.num_lines() - 1)
	if line > bottom {
		line = bottom
		side = .right
	} else if line < 0 {
		side = .left
	}
	offset := int_max(0, int_min(max_i32, display_offset))
	line = if line < min_i32 + offset { int(min_i32) } else { line - offset }
	return Point.new(line, column), side
}

///Generate the bytes to send to the terminal, from the cell location, a mouse event, and the terminal mode
fn mouse_report(point Point, button MouseButtonCode, pressed bool, modifiers Modifiers, format MouseFormat) ?[]u8 {
	if point.line < 0 || point.column < 0 { return none }
	mut mods := u8(0)
	if modifiers.shift { mods += 4 }
	if modifiers.alt { mods += 8 }
	if modifiers.control { mods += 16 }
	if format == .sgr {
		return sgr_mouse_report(point, u8(button) + mods, pressed).bytes()
	}
	code := if pressed { u8(button) } else { u8(3) }
	return normal_mouse_report(point, code + mods, format == .utf8)
}

fn append_mouse_position(mut msg []u8, position int, utf8 bool) {
	value := 33 + position
	if utf8 && position >= 95 {
		msg << u8(0xc0 + value / 64)
		msg << u8(0x80 + (value & 63))
	} else {
		msg << u8(value)
	}
}

fn normal_mouse_report(point Point, button u8, utf8 bool) ?[]u8 {
	limit := if utf8 { 2015 } else { 223 }
	if point.line >= limit || point.column >= limit { return none }
	mut msg := [u8(0x1b), u8(`[`), u8(`M`), u8(32 + button)]
	append_mouse_position(mut msg, point.column, utf8)
	append_mouse_position(mut msg, point.line, utf8)
	return msg
}

fn sgr_mouse_report(point Point, button u8, pressed bool) string {
	suffix := if pressed { 'M' } else { 'm' }
	return '\x1b[<${button};${u64(point.column) + 1};${u64(point.line) + 1}${suffix}'
}
