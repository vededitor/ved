// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

// A typed rope::Chunks dependency adapter. It owns a snapshot of its chunks;
// moving the cursor never invalidates the BufferSnapshot from which it came.
pub struct Chunks implements IClone {
	chunks []string
	text   string
mut:
	position int
}

pub fn Chunks.new(chunks []string) Chunks {
	mut text := ''
	for chunk in chunks { text += chunk }
	return Chunks{ chunks: chunks, text: text }
}

pub fn (c &Chunks) peek() ?string {
	mut end := 0
	for chunk in c.chunks {
		end += chunk.len
		if end > c.position { return c.text[c.position..end] }
	}
	return none
}

pub fn (mut c Chunks) next() ?string {
	text := c.peek() or { return none }
	c.position += text.len
	return text
}

pub fn (c &Chunks) offset() int { return c.position }

pub fn (mut c Chunks) seek(offset int) {
	assert offset >= 0 && offset <= c.text.len
	c.position = offset
}

pub fn (mut c Chunks) next_line() bool {
	for c.position < c.text.len {
		ch := c.text[c.position]
		c.position++
		if ch == `\n` { return true }
	}
	return false
}

pub fn (mut c Chunks) prev_line() bool {
	if c.position == 0 { return false }
	mut p := c.position - 1
	if c.text[p] == `\n` && p > 0 { p-- }
	for p > 0 && c.text[p - 1] != `\n` { p-- }
	c.position = p
	return true
}

// text.rs adapted L639-L639
// Stores information about the indentation of a line (tabs and spaces).
// end text.rs adapted
pub fn LineIndent.from_chunks(mut chunks Chunks) LineIndent {
	mut tabs := u32(0)
	mut spaces := u32(0)
	for {
		chunk := chunks.peek() or { break }
		for ch in chunk.runes() {
			if ch == `\t` {
				tabs++
			} else if ch == ` ` {
				spaces++
			} else {
				return LineIndent{tabs, spaces, ch == `\n`}
			}
		}
		chunks.next()
	}
	return LineIndent{tabs, spaces, true}
}

pub fn position_to_offset[T](position T, snapshot &BufferSnapshot) int {
	$if T is int {
		return snapshot.clip_offset(position, .left)
	} $else $if T is Point {
		return snapshot.point_to_offset(position)
	} $else $if T is PointUtf16 {
		return snapshot.point_utf16_to_offset(position)
	} $else $if T is Anchor {
		return snapshot.offset_for_anchor(&position)
	} $else $if T is UnclippedPointUtf16 {
		return snapshot.unclipped_point_utf16_to_offset(position)
	} $else $if T is ByteOffset {
		return snapshot.clip_offset(position.value, .left)
	} $else {
		$compile_error('unsupported position type')
	}
}

pub fn (s &BufferSnapshot) common_prefix_at[T](position T, needle &string) Range[T] {
	byte_range := s.common_prefix_at_offset(position_to_offset[T](position, s), needle)
	return Range[T]{s.text_summary_for_range[T](Range[int]{0, byte_range.start}), position}
}

pub struct PositionEdit[T] {
pub:
	range Range[T]
	text  string
}

pub fn (mut b Buffer) edit_positions[T](edits []PositionEdit[T]) Operation {
	mut offsets := []TextEdit{}
	for edit in edits {
		offsets << TextEdit{ range: Range[int]{position_to_offset[T](edit.range.start, b.snapshot()), position_to_offset[T](edit.range.end, b.snapshot())}, text: edit.text.clone() }
	}
	return b.edit(offsets)
}

pub fn (mut b Buffer) snapshot_with_position_edits[T](edits []PositionEdit[T]) EditedBufferSnapshot {
	mut offsets := []TextEdit{}
	for edit in edits {
		offsets << TextEdit{ range: Range[int]{position_to_offset[T](edit.range.start, b.snapshot()), position_to_offset[T](edit.range.end, b.snapshot())}, text: edit.text.clone() }
	}
	return b.snapshot_with_edits(offsets)
}
