// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed's crates/vim/src/normal/scroll.rs.
module vimscroll

pub enum Action {
	line_up
	line_down
	column_right
	column_left
	scroll_up
	scroll_down
	page_up
	page_down
	half_page_right
	half_page_left
}

pub enum AmountKind {
	line
	page
	column
	page_width
}

pub struct ScrollAmount {
pub:
	kind  AmountKind
	value f32
}

pub fn (amount ScrollAmount) is_full_page() bool {
	return amount.kind == .page && (amount.value == 1.0 || amount.value == -1.0)
}

pub fn (amount ScrollAmount) lines(visible f64) f64 {
	return match amount.kind {
		.line { f64(amount.value) }
		.page { f64(int((visible - if amount.is_full_page() { 1.0 } else { 0.0 }) * amount.value)) }
		else { 0.0 }
	}
}

pub fn (amount ScrollAmount) columns(visible f64) f64 {
	return match amount.kind {
		.column { f64(amount.value) }
		.page_width { f64(int(visible * amount.value)) }
		else { 0.0 }
	}
}

pub struct Point {
pub:
	row    int
	column int
}

pub struct Selection {
pub:
	tail Point
	head Point
	goal ?int
}

pub enum Mode {
	normal
	visual
	visual_line
	visual_block
}

pub struct Editor {
pub mut:
	line_lengths           []int
	valid_columns          [][]int
	selections             []Selection
	top                    Point
	visible_lines          ?f64
	visible_columns        ?f64
	newest_on_screen       bool = true
	vertical_scroll_margin int
	selection_changes      int
	visual_block_motions   int
	navigation_history     bool = true
	autoscroll             bool = true
}

pub struct Vim {
pub mut:
	editor                 Editor
	mode                   Mode
	count                  ?int
	forced_motion          bool
	temporary_normal       bool
	temporary_normal_exits int
}

// The native scroll manager owns hover scrolling, screen clamping and layout.
// It returns the resulting top display point after scrolling the screen.
pub interface ScrollService {
mut:
	scroll_hover(amount ScrollAmount) bool
	scroll_screen(amount ScrollAmount, old_top Point) !Point
	visual_block_motion(selections []Selection) ![]Selection
}

pub struct UnavailableScrollService {}

pub fn (mut service UnavailableScrollService) scroll_hover(amount ScrollAmount) bool {
	return false
}

pub fn (mut service UnavailableScrollService) scroll_screen(amount ScrollAmount, old_top Point) !Point {
	return error('native editor scroll manager is unavailable')
}

pub fn (mut service UnavailableScrollService) visual_block_motion(selections []Selection) ![]Selection {
	return error('native visual block motion is unavailable')
}

// The host binds these action identifiers to the scroll method.
pub fn register() []Action {
	return [.line_down, .line_up, .column_right, .column_left, .page_down, .page_up, .half_page_right,
		.half_page_left, .scroll_down, .scroll_up]
}

pub fn (mut vim Vim) scroll(action Action, mut service ScrollService) ! {
	count := vim.count
	vim.count = none
	vim.forced_motion = false
	vim.temporary_normal = false
	vim.temporary_normal_exits++
	amount := match action {
		.line_down { ScrollAmount{.line, f32(count or { 1 })} }
		.line_up { ScrollAmount{.line, -f32(count or { 1 })} }
		.column_right { ScrollAmount{.column, f32(count or { 1 })} }
		.column_left { ScrollAmount{.column, -f32(count or { 1 })} }
		.page_down { ScrollAmount{.page, f32(count or { 1 })} }
		.page_up { ScrollAmount{.page, -f32(count or { 1 })} }
		.half_page_right {
			if c := count {
				ScrollAmount{.page_width, f32(c)}
			} else {
				ScrollAmount{.page_width, 0.5}
			}
		}
		.half_page_left {
			if c := count {
				ScrollAmount{.page_width, -f32(c)}
			} else {
				ScrollAmount{.page_width, -0.5}
			}
		}
		.scroll_down {
			if c := count { ScrollAmount{.line, f32(c)} } else { ScrollAmount{.page, 0.5} }
		}
		.scroll_up {
			if c := count { ScrollAmount{.line, -f32(c)} } else { ScrollAmount{.page, -0.5} }
		}
	}
	vim.scroll_editor(action in [.scroll_down, .scroll_up], amount, mut service)!
}

fn min(a int, b int) int { return if a < b { a } else { b } }

fn max(a int, b int) int { return if a > b { a } else { b } }

fn (editor &Editor) clip(point Point) Point {
	row := min(max(point.row, 0), editor.line_lengths.len - 1)
	mut column := min(max(point.column, 0), editor.line_lengths[row])
	if row < editor.valid_columns.len && editor.valid_columns[row].len > 0 {
		mut valid := 0
		for boundary in editor.valid_columns[row] {
			if boundary <= column { valid = boundary } else { break }
		}
		column = valid
	}
	return Point{row, column}
}

pub fn (mut vim Vim) scroll_editor(preserve_cursor_position bool, original ScrollAmount, mut service ScrollService) ! {
	should_move := vim.editor.newest_on_screen
	old_top := vim.editor.top
	if service.scroll_hover(original) { return }
	full_page_up := original.is_full_page() && original.value < 0
	mut amount := original
	if original.is_full_page() {
		if visible := vim.editor.visible_lines {
			amount = ScrollAmount{.line, f32(original.lines(visible) + if original.value < 0 {
				1.0
			} else {
				-1.0
			})}
		}
	}
	vim.editor.top = service.scroll_screen(amount, old_top)!
	if !should_move { return }
	visible_lines := vim.editor.visible_lines or { return }
	visible_columns := vim.editor.visible_columns or { return }
	top := vim.editor.top
	max_row := vim.editor.line_lengths.len - 1
	margin := min(vim.editor.vertical_scroll_margin, int(visible_lines) / 2)
	mut selections := []Selection{}
	for selection in vim.editor.selections {
		mut head := selection.head
		starting_column := head.column
		if preserve_cursor_position {
			new_row := if old_top.row == top.row {
				max(head.row + int(amount.lines(visible_lines)), 0)
			} else {
				max(top.row + head.row - old_top.row, 0)
			}
			head = vim.editor.clip(Point{new_row, head.column})
		}
		min_row := if top.row == 0 { 0 } else { top.row + margin }
		max_visible_row := top.row + max(int(visible_lines) - 1 - margin, 0)
		// scroll off the end.
		last_row := if top.row + int(visible_lines) >= max_row {
			max_row
		} else {
			max(top.row + int(visible_lines) - 1 - margin, 0)
		}
		// Special-casing ctrl-b/page-up, which is special-cased by Vim, it seems
		// to always put the cursor on the last line of the page, even if the cursor
		// was before that.
		new_row := if full_page_up {
			max_visible_row
		} else if head.row < min_row {
			min_row
		} else if head.row > last_row {
			last_row
		} else {
			head.row
		}
		min_column := if preserve_cursor_position { old_top.column } else { top.column }
		row_column := if new_row >= 0 && new_row <= max_row {
			vim.editor.line_lengths[new_row]
		} else {
			0
		}
		max_column := min(min_column + int(visible_columns), row_column)
		new_column := if starting_column < min_column {
			min_column
		} else if starting_column > max_column {
			max_column
		} else {
			starting_column
		}
		new_head := vim.editor.clip(Point{new_row, new_column})
		goal := if amount.kind in [.column, .page_width] { ?int(none) } else { selection.goal }
		collapse := selection.tail == selection.head || vim.mode == .normal
		selections << Selection{if collapse { new_head } else { selection.tail }, new_head, goal}
	}
	if vim.mode == .visual_block {
		vim.editor.selections = service.visual_block_motion(selections)!
		vim.editor.visual_block_motions++
	} else {
		vim.editor.selections = selections
		vim.editor.selection_changes++
		vim.editor.navigation_history = false
		vim.editor.autoscroll = false
	}
}
