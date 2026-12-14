// SPDX-License-Identifier: GPL-3.0-or-later
module editormovement

import modules.vim.vimmotion as unicode

pub fn start_of_paragraph(display &DisplaySnapshot, display_point DisplayPoint, count u64) DisplayPoint {
	point := display.owner.get().api.to_point(display_point)
	if point.row == 0 { return DisplayPoint{} }
	mut remaining := count
	mut found_non_blank := false
	mut row := i64(point.row)
	for row >= 0 {
		blank := display.buffer.owner.get().api.is_line_blank(u32(row))
		if found_non_blank && blank {
			if remaining <= 1 {
				return display.owner.get().api.to_display_point(Point{ row: u32(row) })
			}
			remaining--
			found_non_blank = false
		}
		found_non_blank = found_non_blank || !blank
		row--
	}
	return DisplayPoint{}
}

pub fn end_of_paragraph(display &DisplaySnapshot, display_point DisplayPoint, count u64) DisplayPoint {
	point := display.owner.get().api.to_point(display_point)
	last := display.buffer.owner.get().api.max_row()
	if point.row == last { return display.owner.get().api.max_point() }
	mut remaining := count
	mut found_non_blank := false
	mut row := u64(point.row)
	for row <= u64(last) {
		blank := display.buffer.owner.get().api.is_line_blank(u32(row))
		if found_non_blank && blank {
			if remaining <= 1 {
				return display.owner.get().api.to_display_point(Point{ row: u32(row) })
			}
			remaining--
			found_non_blank = false
		}
		found_non_blank = found_non_blank || !blank
		row++
	}
	return display.owner.get().api.max_point()
}

pub fn is_comment_paragraph_line(snapshot &BufferSnapshot, row u32) bool {
	if snapshot.owner.get().api.is_line_blank(row) { return false }
	start := Point{ row: row, column: snapshot.owner.get().api.indent_size(row) }
	scope := snapshot.owner.get().api.scope_override(start) or { return false }
	if scope !in ['comment', 'comment.inclusive'] { return false }
	end := Point{ row: row, column: snapshot.owner.get().api.line_len(row) }
	mut chars := buffer_chars(snapshot, snapshot.owner.get().api.point_to_offset(start), false)
	limit := snapshot.owner.get().api.point_to_offset(end)
	for {
		item := chars.next() or { break }
		if item.range.start >= limit { break }
		if unicode.rust_is_alphanumeric(item.ch) { return true }
	}
	return false
}

fn is_comment_start(snapshot &BufferSnapshot, row u32) bool {
	return is_comment_paragraph_line(snapshot, row) && (row == 0 || !is_comment_paragraph_line(snapshot, row - 1))
}

fn paragraph_start(snapshot &BufferSnapshot, row u32) Point {
	return Point{ row: row, column: snapshot.owner.get().api.indent_size(row) }
}

pub fn comment_paragraph(display &DisplaySnapshot, from DisplayPoint, direction Direction) DisplayPoint {
	point := display.owner.get().api.to_point(from)
	mut target := ?Point(none)
	if direction == .next {
		mut row := u64(point.row)
		last := u64(display.buffer.owner.get().api.max_row())
		for row <= last {
			candidate := paragraph_start(&display.buffer, u32(row))
			if point_greater(candidate, point) && is_comment_start(&display.buffer, u32(row)) {
				target = candidate
				break
			}
			row++
		}
	} else {
		// If the caret is within a comment paragraph, skip over the whole
		// current paragraph so we land on the *previous* paragraph rather
		// than stopping at the current paragraph's own start.
		mut boundary := point.row
		if is_comment_paragraph_line(&display.buffer, boundary) {
			for boundary > 0 && is_comment_paragraph_line(&display.buffer, boundary - 1) {
				boundary--
			}
			mut row := i64(boundary) - 1
			for row >= 0 {
				if is_comment_start(&display.buffer, u32(row)) {
					target = paragraph_start(&display.buffer, u32(row))
					break
				}
				row--
			}
		} else {
			mut row := i64(point.row)
			for row >= 0 {
				candidate := paragraph_start(&display.buffer, u32(row))
				if point_less(candidate, point) && is_comment_start(&display.buffer, u32(row)) {
					target = candidate
					break
				}
				row--
			}
		}
	}
	if result := target {
		return display.owner.get().api.clip_point(display.owner.get().api.to_display_point(result), .right)
	}
	return from
}
