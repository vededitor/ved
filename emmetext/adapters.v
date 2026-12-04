// SPDX-License-Identifier: GPL-3.0-or-later
module emmetext

fn min_int(a int, b int) int { return if a < b { a } else { b } }
fn max_int(a int, b int) int { return if a > b { a } else { b } }

fn is_space(value rune) bool {
	return value in [rune(9), rune(10), rune(11), rune(12), rune(13), rune(32), rune(0x85), rune(0xa0),
		rune(0x1680), rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)]
		|| (value >= 0x2000 && value <= 0x200a)
}

fn trim_space(text &string) string {
	chars := text.runes()
	mut start := 0
	mut end := text.len
	for value in chars {
		if !is_space(value) { break }
		start += value.str().len
	}
	for index := chars.len - 1; index >= 0; index-- {
		if end == start || !is_space(chars[index]) { break }
		end -= chars[index].str().len
	}
	return (*text)[start..end]
}

fn trim_end_space(text &string) string {
	chars := text.runes()
	mut end := text.len
	for index := chars.len - 1; index >= 0; index-- {
		if !is_space(chars[index]) { break }
		end -= chars[index].str().len
	}
	return (*text)[..end]
}

fn debug_quoted(text &string) string {
	mut result := '"'.to_owned()
	for value in text.runes() {
		match value {
			0 { result += '\\0' }
			9 { result += '\\t' }
			10 { result += '\\n' }
			13 { result += '\\r' }
			34 { result += '\\"' }
			92 { result += '\\\\' }
			else {
				if value < 32 || (value >= 0x7f && value <= 0x9f) {
					result += '\\u{' + int(value).hex() + '}'
				} else { result += value.str() }
			}
		}
	}
	return result + '"'
}

fn (snapshot &Snapshot) offset_to_point(offset int) Point {
	mut row := 0
	mut start := 0
	for index in 0 .. min_int(offset, snapshot.text.len) {
		if snapshot.text[index] == u8(10) { row++; start = index + 1 }
	}
	return Point{row: row, column: offset - start}
}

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

fn (snapshot &Snapshot) line_len(row int) int {
	start := snapshot.line_start(row)
	mut end := start
	for end < snapshot.text.len && snapshot.text[end] != u8(10) { end++ }
	return end - start
}

// A supplied syntax snapshot replaces tree-sitter traversal. Prefer the
// smallest strict ancestor; an unchanged root is returned to terminate loops.
fn (snapshot &Snapshot) syntax_ancestor(range Range) ?int {
	mut best := -1
	mut equal := -1
	mut extent := snapshot.text.len + 1
	for index in 0 .. snapshot.nodes.len {
		node := &snapshot.nodes[index]
		if node.range.start <= range.start && node.range.end >= range.end {
			if node.range == range { equal = index; continue }
			size := node.range.end - node.range.start
			if size < extent { best = index; extent = size }
		}
	}
	if best >= 0 { return best }
	if equal >= 0 { return equal }
	return none
}

fn (snapshot &Snapshot) language_at(position int) ?string {
	for index in 0 .. snapshot.language_regions.len {
		region := &snapshot.language_regions[index]
		if region.range.start <= position && position <= region.range.end {
			return region.name.clone()
		}
	}
	return none
}

// Inclusive endpoints mirror the single-buffer anchor adapter. Real
// MultiBuffer routing must supply exact excerpt/anchor ownership at boundaries.
fn (project &Project) buffer_at(position int) ?int {
	for index in 0 .. project.buffers.len {
		if project.buffers[index].range.start <= position && position <= project.buffers[index].range.end {
			return index
		}
	}
	return none
}

// Flat-buffer application preserves edit ordering. Native hosts resolve stable
// anchors against the live buffer and implement snippet autoindent/undo/scroll.
fn (mut editor Editor) apply_edits(edits []TextEdit, transaction bool) {
	mut ordered := edits
	ordered.sort(a.range.start < b.range.start)
	mut text := ''.to_owned()
	mut offset := 0
	for edit in ordered {
		assert edit.range.start >= offset && edit.range.end <= editor.snapshot.text.len
		text += editor.snapshot.text[offset..edit.range.start]
		text += edit.text
		offset = edit.range.end
	}
	text += editor.snapshot.text[offset..]
	editor.snapshot = Snapshot{text: text}
	editor.applied_edits = ordered
	if transaction { editor.transaction_count++ }
}

