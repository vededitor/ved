// SPDX-License-Identifier: GPL-3.0-or-later
module streamingdiff

pub struct LineOperation {
pub mut:
	kind  OperationKind
	lines u32
}

pub struct LineDiff implements Owned {
mut:
	inserted_newline_at_end bool
	// Extent of kept/deleted old text and kept/inserted new text.
	old_end Point
	new_end Point
	// Deleted old rows and inserted new rows are sorted on output.
	deleted_rows    map[u32]bool
	inserted_rows   map[u32]bool
	buffered_insert string
	// Deletion after a newline waits for a kept/inserted character.
	buffered_delete int
}

pub fn (mut diff LineDiff) push_char_operations(operations &[]CharOperation, old_text &Rope) {
	for i in 0 .. operations.len { diff.push_char_operation(&(*operations)[i], old_text) }
}

pub fn (mut diff LineDiff) push_char_operation(operation &CharOperation, old_text &Rope) {
	match operation.kind {
		.insert {
			diff.flush_delete(old_text)
			if is_line_start(diff.old_end) {
				mut newline := -1
				for i in 0 .. operation.text.len { if operation.text[i] == u8(10) { newline = i } }
				if newline >= 0 {
					diff.buffered_insert += operation.text[..newline + 1]
					diff.flush_insert(old_text)
					diff.buffered_insert += operation.text[newline + 1..]
				} else {
					diff.buffered_insert += operation.text
				}
			} else {
				diff.buffered_insert += operation.text
				if !operation.text.ends_with('\n') { diff.flush_insert(old_text) }
			}
		}
		.delete {
			diff.buffered_delete += operation.bytes
			common := diff.trim_buffered_end(old_text)
			diff.flush_insert(old_text)
			if common > 0 || !is_line_end(diff.old_end, old_text) {
				diff.flush_delete(old_text)
				diff.keep(common, old_text)
			}
		}
		.keep {
			diff.flush_delete(old_text)
			diff.flush_insert(old_text)
			diff.keep(operation.bytes, old_text)
		}
	}
}

fn (mut diff LineDiff) flush_insert(old_text &Rope) {
	if diff.buffered_insert.len == 0 { return }
	new_start := diff.new_end
	diff.new_end = point_add(diff.new_end, text_extent(&diff.buffered_insert))
	if is_line_start(diff.old_end) {
		if diff.new_end.column == 0 {
			for row in new_start.row .. diff.new_end.row { diff.inserted_rows[row] = true }
		} else {
			diff.deleted_rows[diff.old_end.row] = true
			for row in new_start.row .. diff.new_end.row + 1 { diff.inserted_rows[row] = true }
		}
	} else if is_line_end(diff.old_end, old_text) {
		if diff.buffered_insert.starts_with('\n') {
			for row in new_start.row + 1 .. diff.new_end.row + 1 { diff.inserted_rows[row] = true }
			diff.inserted_newline_at_end = true
		} else {
			if !diff.inserted_newline_at_end { diff.deleted_rows[diff.old_end.row] = true }
			for row in new_start.row .. diff.new_end.row + 1 { diff.inserted_rows[row] = true }
		}
	} else {
		diff.deleted_rows[diff.old_end.row] = true
		for row in new_start.row .. diff.new_end.row + 1 { diff.inserted_rows[row] = true }
	}
	diff.buffered_insert = ''
}

fn (mut diff LineDiff) flush_delete(old_text &Rope) {
	if diff.buffered_delete == 0 { return }
	old_start := diff.old_end
	diff.old_end = old_text.offset_to_point(old_text.point_to_offset(diff.old_end) + diff.buffered_delete)
	if is_line_end(old_start, old_text) && is_line_end(diff.old_end, old_text) {
		for row in old_start.row + 1 .. diff.old_end.row + 1 { diff.deleted_rows[row] = true }
	} else if is_line_start(old_start) && is_line_start(diff.old_end)
		&& point_less(diff.old_end, old_text.max_point()) && diff.new_end.column == 0 {
		for row in old_start.row .. diff.old_end.row { diff.deleted_rows[row] = true }
	} else {
		diff.inserted_rows[diff.new_end.row] = true
		for row in old_start.row .. diff.old_end.row + 1 { diff.deleted_rows[row] = true }
	}
	diff.inserted_newline_at_end = false
	diff.buffered_delete = 0
}

fn (mut diff LineDiff) keep(bytes int, old_text &Rope) {
	if bytes == 0 { return }
	next := old_text.offset_to_point(old_text.point_to_offset(diff.old_end) + bytes)
	lines := point_sub(next, diff.old_end)
	diff.old_end = point_add(diff.old_end, lines)
	diff.new_end = point_add(diff.new_end, lines)
	diff.inserted_newline_at_end = false
}

fn (mut diff LineDiff) trim_buffered_end(old_text &Rope) int {
	start := old_text.point_to_offset(diff.old_end)
	end := start + diff.buffered_delete
	new_chars := diff.buffered_insert.runes()
	old_chars := old_text.text[start..end].runes()
	mut common := 0
	mut i := new_chars.len - 1
	mut j := old_chars.len - 1
	for i >= 0 && j >= 0 {
		if new_chars[i] != old_chars[j] { break }
		common += rune_bytes(new_chars[i])
		i--
		j--
	}
	diff.buffered_delete -= common
	diff.buffered_insert = diff.buffered_insert[..diff.buffered_insert.len - common].clone()
	return common
}

pub fn (mut diff LineDiff) finish(old_text &Rope) {
	diff.flush_insert(old_text)
	diff.flush_delete(old_text)
	old_start := diff.old_end
	diff.old_end = old_text.max_point()
	diff.new_end = point_add(diff.new_end, point_sub(diff.old_end, old_start))
}

pub fn (diff &LineDiff) line_operations() []LineOperation {
	mut ops := []LineOperation{}
	mut deleted := diff.deleted_rows.keys()
	mut inserted := diff.inserted_rows.keys()
	deleted.sort()
	inserted.sort()
	mut d := 0
	mut n := 0
	mut old_row := u32(0)
	mut new_row := u32(0)
	for d < deleted.len || n < inserted.len {
		// Check for a run of deleted lines at the current old row.
		if d < deleted.len && old_row == deleted[d] {
			append_line_operation(mut ops, .delete, 1)
			old_row++
			d++
		} else if n < inserted.len && new_row == inserted[n] {
			append_line_operation(mut ops, .insert, 1)
			new_row++
			n++
		} else {
			// Keep to the next deletion, insertion, or end of the old text.
			next_delete := (if n < inserted.len { inserted[n] } else { diff.new_end.row + 1 }) - new_row
			next_insert := (if d < deleted.len { deleted[d] } else { diff.old_end.row + 1 }) - old_row
			minimum := if next_insert < next_delete { next_insert } else { next_delete }
			kept := if minimum > 1 { minimum } else { u32(1) }
			ops << LineOperation{ kind: .keep, lines: kept }
			old_row += kept
			new_row += kept
		}
	}
	if old_row < diff.old_end.row + 1 {
		ops << LineOperation{ kind: .keep, lines: diff.old_end.row + 1 - old_row }
	}
	return ops
}

fn is_line_start(point Point) bool { return point.column == 0 }

fn is_line_end(point Point, text &Rope) bool { return text.line_len(point.row) == point.column }

fn append_line_operation(mut operations []LineOperation, kind OperationKind, lines u32) {
	if operations.len > 0 && operations[operations.len - 1].kind == kind {
		operations[operations.len - 1].lines += lines
	} else {
		operations << LineOperation{ kind: kind, lines: lines }
	}
}
