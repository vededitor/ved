// SPDX-License-Identifier: GPL-3.0-or-later
module vimpaste

fn (snapshot &Snapshot) line_start(row int) int {
	if row <= 0 { return 0 }
	mut current := 0
	for index in 0 .. snapshot.text.len {
		if snapshot.text[index] == u8(10) {
			current++
			if current == row { return index + 1 }
		}
	}
	return snapshot.text.len
}

pub fn (snapshot &Snapshot) line_len(row int) int {
	start := snapshot.line_start(row)
	mut end := start
	for end < snapshot.text.len && snapshot.text[end] != u8(10) { end++ }
	return end - start
}

pub fn (snapshot &Snapshot) max_point() Point {
	return snapshot.offset_to_point(snapshot.text.len)
}

pub fn (snapshot &Snapshot) point_to_offset(point Point) int {
	return snapshot.line_start(point.row) + min_int(point.column, snapshot.line_len(point.row))
}

pub fn (snapshot &Snapshot) offset_to_point(target int) Point {
	end := min_int(target, snapshot.text.len)
	mut row := 0
	mut start := 0
	for index in 0 .. end {
		if snapshot.text[index] == u8(10) {
			row++
			start = index + 1
		}
	}
	return Point{ row: row, column: end - start }
}

pub fn (snapshot &Snapshot) clip_point(point Point) Point {
	maximum := snapshot.max_point()
	row := min_int(point.row, maximum.row)
	start := snapshot.line_start(row)
	mut column := min_int(point.column, snapshot.line_len(row))
	for column > 0 && start + column < snapshot.text.len
		&& (snapshot.text[start + column] & u8(0xc0)) == u8(0x80) {
		column--
	}
	return Point{ row: row, column: column }
}

fn (snapshot &Snapshot) left(point Point) Point {
	offset := snapshot.point_to_offset(point)
	if offset == 0 { return Point{} }
	return snapshot.offset_to_point(previous_boundary(&snapshot.text, offset))
}

fn (snapshot &Snapshot) saturating_left(point Point) Point {
	if point.column == 0 { return point }
	return snapshot.left(point)
}

fn (snapshot &Snapshot) saturating_right(point Point) Point {
	offset := snapshot.point_to_offset(point)
	if point.column >= snapshot.line_len(point.row) { return point }
	mut next := offset + 1
	for next < snapshot.text.len && (snapshot.text[next] & u8(0xc0)) == u8(0x80) { next++ }
	return snapshot.offset_to_point(next)
}

fn (snapshot &Snapshot) indented_line_beginning(point Point) Point {
	start := snapshot.line_start(point.row)
	length := snapshot.line_len(point.row)
	mut column := 0
	for column < length && snapshot.text[start + column] in [u8(32), u8(9)] { column++ }
	return Point{ row: point.row, column: column }
}

// Editor keeps independent owning edit records. Native integrations must
// execute the recorded block-indent request before resolving native anchors.
struct EditOrder {
	start int
	index int
}

fn (mut editor Editor) apply_edits(edits []TextEdit, indent_columns []?int, block_indent bool) {
	if editor.read_only { return }
	assert indent_columns.len == 0 || indent_columns.len == edits.len
	// Multiple clipped block-paste fragments can share an insertion point. Sort
	// by the original index as well, keeping their source order deterministic.
	mut order := []EditOrder{cap: edits.len}
	for index, edit in edits { order << EditOrder{ start: edit.start, index: index } }
	order.sort_with_compare(fn (a &EditOrder, b &EditOrder) int {
		if a.start < b.start { return -1 }
		if a.start > b.start { return 1 }
		if a.index < b.index { return -1 }
		if a.index > b.index { return 1 }
		return 0
	})
	mut ordered := []TextEdit{cap: edits.len}
	mut ordered_indents := []?int{cap: indent_columns.len}
	for item in order {
		ordered << edits[item.index].clone()
		if indent_columns.len > 0 { ordered_indents << indent_columns[item.index] }
	}
	mut output := ''.to_owned()
	mut offset := 0
	for edit in ordered {
		assert edit.start >= offset && edit.end >= edit.start && edit.end <= editor.text.len
		output += editor.text[offset..edit.start]
		output += edit.text
		offset = edit.end
	}
	output += editor.text[offset..]
	editor.text = output
	editor.applied_edits = ordered
	editor.original_indent_columns = ordered_indents
	editor.block_indent_requested = block_indent
}

fn (editor &Editor) resolve_anchor(anchor Anchor) int {
	mut delta := 0
	for index in 0 .. editor.applied_edits.len {
		edit := &editor.applied_edits[index]
		if anchor.offset < edit.start { break }
		if anchor.offset <= edit.end {
			if anchor.bias == .left { return edit.start + delta }
			mut resolved := edit.start + delta + edit.text.len
			// A right-biased anchor belongs after every insertion at this
			// boundary. In particular, anchor_after(EOF) remains the buffer's
			// maximum anchor when additional block fragments clip to EOF.
			for next in index + 1 .. editor.applied_edits.len {
				following := &editor.applied_edits[next]
				if following.start != anchor.offset || following.end != anchor.offset { break }
				resolved += following.text.len
			}
			return resolved
		}
		delta += edit.text.len - (edit.end - edit.start)
	}
	return anchor.offset + delta
}

fn (mut editor Editor) insert(text &string) {
	snapshot := Snapshot{ text: editor.text.clone() }
	mut edits := []TextEdit{}
	mut anchors := []Anchor{}
	for selection in editor.selections {
		start := snapshot.point_to_offset(selection.start)
		end := snapshot.point_to_offset(selection.end)
		edits << TextEdit{ start: start, end: end, text: text.clone() }
		anchors << Anchor{ offset: start, bias: .left }
	}
	editor.apply_edits(edits, []?int{}, false)
	after := Snapshot{ text: editor.text.clone() }
	mut selections := []Selection{}
	for anchor in anchors {
		start := after.offset_to_point(editor.resolve_anchor(anchor))
		selections << Selection{ start: start, end: start }
	}
	editor.selections = selections
}

fn (mut editor Editor) collapse_to_start() {
	snapshot := Snapshot{ text: editor.text.clone() }
	mut selections := []Selection{}
	for selection in editor.selections {
		start := snapshot.clip_point(selection.start)
		selections << Selection{ start: start, end: start }
	}
	editor.selections = selections
	editor.no_scroll_changes++
}
