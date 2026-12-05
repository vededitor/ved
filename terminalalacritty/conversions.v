// SPDX-License-Identifier: GPL-3.0-or-later
module terminalalacritty

import sync.arc

pub const alac_mode_app_cursor = u64(1) << 0
pub const alac_mode_app_keypad = u64(1) << 1
pub const alac_mode_show_cursor = u64(1) << 2
pub const alac_mode_line_wrap = u64(1) << 3
pub const alac_mode_origin = u64(1) << 4
pub const alac_mode_insert = u64(1) << 5
pub const alac_mode_line_feed_new_line = u64(1) << 6
pub const alac_mode_focus_in_out = u64(1) << 7
pub const alac_mode_alternate_scroll = u64(1) << 8
pub const alac_mode_bracketed_paste = u64(1) << 9
pub const alac_mode_sgr_mouse = u64(1) << 10
pub const alac_mode_utf8_mouse = u64(1) << 11
pub const alac_mode_alt_screen = u64(1) << 12
pub const alac_mode_mouse_report_click = u64(1) << 13
pub const alac_mode_mouse_drag = u64(1) << 14
pub const alac_mode_mouse_motion = u64(1) << 15
pub const alac_mode_vi = u64(1) << 16
pub const mode_app_cursor = u64(1) << 0
pub const mode_app_keypad = u64(1) << 1
pub const mode_show_cursor = u64(1) << 2
pub const mode_line_wrap = u64(1) << 3
pub const mode_origin = u64(1) << 4
pub const mode_insert = u64(1) << 5
pub const mode_line_feed_new_line = u64(1) << 6
pub const mode_focus_in_out = u64(1) << 7
pub const mode_alternate_scroll = u64(1) << 8
pub const mode_bracketed_paste = u64(1) << 9
pub const mode_sgr_mouse = u64(1) << 10
pub const mode_utf8_mouse = u64(1) << 11
pub const mode_alt_screen = u64(1) << 12
pub const mode_mouse_report_click = u64(1) << 13
pub const mode_mouse_drag = u64(1) << 14
pub const mode_mouse_motion = u64(1) << 15
pub const mode_vi = u64(1) << 16

pub fn terminal_modes_from_alacritty(mode u64) u64 {
	mut terminal_modes := u64(0)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_app_cursor, mode_app_cursor)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_app_keypad, mode_app_keypad)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_show_cursor, mode_show_cursor)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_line_wrap, mode_line_wrap)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_origin, mode_origin)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_insert, mode_insert)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_line_feed_new_line, mode_line_feed_new_line)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_focus_in_out, mode_focus_in_out)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_alternate_scroll, mode_alternate_scroll)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_bracketed_paste, mode_bracketed_paste)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_sgr_mouse, mode_sgr_mouse)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_utf8_mouse, mode_utf8_mouse)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_alt_screen, mode_alt_screen)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_mouse_report_click, mode_mouse_report_click)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_mouse_drag, mode_mouse_drag)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_mouse_motion, mode_mouse_motion)
	terminal_modes = add_terminal_mode(terminal_modes, mode, alac_mode_vi, mode_vi)
	return terminal_modes
}

pub fn add_terminal_mode(terminal_modes u64, alacritty_modes u64, alacritty_mode u64, terminal_mode u64) u64 {
	if alacritty_modes & alacritty_mode == alacritty_mode { return terminal_modes | terminal_mode }
	return terminal_modes
}

pub fn (scroll Scroll) to_alacritty() AlacScroll {
	return match scroll.kind {
		.delta { AlacScroll{ kind: .delta, delta: scroll.delta } }
		.page_up { AlacScroll{ kind: .page_up } }
		.page_down { AlacScroll{ kind: .page_down } }
		.top { AlacScroll{ kind: .top } }
		.bottom { AlacScroll{ kind: .bottom } }
	}
}

pub fn (motion ViMotion) to_alacritty() AlacViMotion {
	return match motion {
		.up { .up }
		.down { .down }
		.left { .left }
		.right { .right }
		.first { .first }
		.last { .last }
		.first_occupied { .first_occupied }
		.high { .high }
		.middle { .middle }
		.low { .low }
		.word_left { .word_left }
		.word_right { .word_right }
		.word_right_end { .word_right_end }
		.bracket { .bracket }
		.paragraph_up { .paragraph_up }
		.paragraph_down { .paragraph_down }
	}
}

pub fn new_search(query string, api &NativeApi) ?Search {
	native := api.search_new(query) or { return none }
	return Search{ search: AlacrittySearch{ native: native } }
}

pub fn (search Search) into_alacritty() AlacrittySearch { return search.search }

pub fn (side SelectionSide) to_alacritty() AlacDirection {
	return match side {
		.left { .left }
		.right { .right }
	}
}

pub fn (kind SelectionType) to_alacritty() AlacSelectionType {
	return match kind {
		.simple { .simple }
		.semantic { .semantic }
		.lines { .lines }
	}
}

pub fn (value &Selection) to_alacritty(api &NativeApi) AlacSelection {
	mut selection := api.selection_new(value.ty.to_alacritty(), value.start.point.to_alacritty(), value.start.side.to_alacritty())
	if value.start.point != value.end.point || value.start.side != value.end.side {
		api.selection_update(mut selection, value.end.point.to_alacritty(), value.end.side.to_alacritty())
	}
	return selection
}

pub fn new_hyperlink(id ?string, uri string) Hyperlink {
	mut ids := []arc.Arc[string]{}
	if value := id { ids << arc.new(value) }
	return Hyperlink{ kind: .owned, owned: [OwnedHyperlink{ id: ids, uri: arc.new(uri) }] }
}

pub fn (link &'a Hyperlink) id['a]() ?HyperlinkStringBorrow['a] {
	if link.kind == .native {
		return HyperlinkStringBorrow{ source: link, slots: [&link.native[0].data.get().id] }
	}
	if link.owned[0].id.len == 0 { return none }
	return HyperlinkStringBorrow{ source: link, slots: [link.owned[0].id[0].get()] }
}

pub fn (link &'a Hyperlink) uri['a]() HyperlinkStringBorrow['a] {
	if link.kind == .native {
		return HyperlinkStringBorrow{ source: link, slots: [&link.native[0].data.get().uri] }
	}
	return HyperlinkStringBorrow{ source: link, slots: [link.owned[0].uri.get()] }
}

pub fn hyperlink_from_alacritty(link AlacHyperlink) Hyperlink {
	return Hyperlink{ kind: .native, native: [link] }
}

pub fn terminal_hyperlink_from_alacritty(link AlacHyperlink) Hyperlink {
	return hyperlink_from_alacritty(link)
}

pub fn hyperlink_into_alacritty(link Hyperlink, api &NativeApi) AlacHyperlink {
	if link.kind == .native {
		return link.native[0].clone()
	}
	mut id := ?string(none)
	if link.owned[0].id.len > 0 { id = link.owned[0].id[0].get().clone() }
	return api.hyperlink_new(id, link.owned[0].uri.get().clone())
}

pub fn terminal_cell_from_alacritty(cell &AlacCell) Cell { return Cell{ cell: cell.clone() } }

pub fn (cell &Cell) character() rune { return cell.cell.c }

pub fn (cell &Cell) foreground() Color { return cell.cell.fg }

pub fn (cell &Cell) background() Color { return cell.cell.bg }

pub fn (cell &'a Cell) zerowidth['a]() ?ZeroWidthBorrow['a] {
	if cell.cell.extra.len == 0 || !cell.cell.extra[0].get().zerowidth_present { return none }
	return ZeroWidthBorrow{ source: cell, slots: [&cell.cell.extra[0].get().zerowidth] }
}

pub fn (cell &Cell) hyperlink() ?Hyperlink {
	if cell.cell.extra.len == 0 || cell.cell.extra[0].get().hyperlinks.len == 0 { return none }
	return terminal_hyperlink_from_alacritty(cell.cell.extra[0].get().hyperlinks[0].clone())
}

pub fn (cell &Cell) is_inverse() bool { return cell.cell.flags & cell_inverse == cell_inverse }

pub fn (cell &Cell) is_wide_char_spacer() bool {
	return cell.cell.flags & cell_wide_char_spacer == cell_wide_char_spacer
}

pub fn (cell &Cell) is_dim() bool { return cell.cell.flags & cell_dim != 0 }

pub fn (cell &Cell) has_underline() bool { return cell.cell.flags & cell_all_underlines != 0 }

pub fn (cell &Cell) has_undercurl() bool {
	return cell.cell.flags & cell_undercurl == cell_undercurl
}

pub fn (cell &Cell) has_strikeout() bool { return cell.cell.flags & cell_strikeout != 0 }

pub fn (cell &Cell) is_bold() bool { return cell.cell.flags & cell_bold != 0 }

pub fn (cell &Cell) is_italic() bool { return cell.cell.flags & cell_italic != 0 }

pub fn (cell &Cell) has_visible_style_modifier() bool {
	return cell.cell.flags & (cell_all_underlines | cell_inverse | cell_strikeout) != 0
}

pub fn new_renderable_cells['a](term &'a Term) RenderableCells['a] {
	return term.borrow_renderable_cells()
}

pub fn (term &'a Term) borrow_renderable_cells['a]() RenderableCells['a] {
	return RenderableCells{ source: term, slots: [&term.rendering.cells] }
}

pub fn (mut cells RenderableCells['a]) next['a]() ?IndexedCell {
	if cells.position >= cells.slots[0].len { return none }
	index := cells.position
	cells.position++
	native := &(*cells.slots[0])[index]
	return IndexedCell{ point: terminal_point_from_alacritty(native.point), cell: terminal_cell_from_alacritty(&native.cell) }
}

pub fn (cells &RenderableCells['a]) size_hint['a]() (int, ?int) {
	remaining := cells.slots[0].len - cells.position
	return remaining, remaining
}

pub fn cursor_from_alacritty(cursor RenderableCursor) Cursor {
	return Cursor{ shape: terminal_cursor_shape_from_alacritty(cursor.shape), point: terminal_point_from_alacritty(cursor.point) }
}

pub fn terminal_cursor_shape_from_alacritty(shape AlacCursorShape) CursorShape {
	return match shape {
		.block { .block }
		.underline { .underline }
		.beam { .bar }
		.hollow_block { .hollow_block }
		.hidden { .hidden }
	}
}

pub fn (point Point) to_alacritty() AlacPoint {
	return AlacPoint{ line: point.line, column: point.column }
}

pub fn terminal_point_from_alacritty(point AlacPoint) Point {
	return Point{ line: point.line, column: point.column }
}

pub fn range_from_alacritty(range AlacRange) Range {
	return Range{ start: terminal_point_from_alacritty(range.start), end: terminal_point_from_alacritty(range.end) }
}

pub fn terminal_selection_range_from_alacritty(range AlacSelectionRange) SelectionRange {
	return SelectionRange{ start: terminal_point_from_alacritty(range.start), end: terminal_point_from_alacritty(range.end), is_block: range.is_block }
}
