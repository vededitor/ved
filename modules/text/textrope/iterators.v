// SPDX-License-Identifier: GPL-3.0-or-later
// Retained immutable owners replace aggregate borrowing iterators safely.
module textrope

pub struct Chunks implements Owned, IClone, Drop {
mut:
	rope     Rope
	range    ByteRange
	position int
	reversed bool
}

pub struct ChunkBitmaps implements Owned, IClone, Drop {
pub:
	text     string
	chars    Bitmap
	tabs     Bitmap
	newlines Bitmap
}

@[markused]
pub fn (mut value ChunkBitmaps) drop() {
	unsafe { value.text.free() }
}

pub struct ChunkWithBitmaps implements Owned, Drop {
mut:
	chunks Chunks
}

struct ChunkRange implements Copy {
	index int
	start int
	end   int
}

pub fn new_chunks(rope &Rope, range ByteRange, reversed bool) Chunks {
	assert range.start >= 0 && range.end >= range.start
	position := if reversed { range.end } else { range.start }
	found := rope.find_chunk[int](position, if reversed { Bias.left } else { Bias.right })
	if found.index < rope.owner.get().chunks.len {
		if !rope.owner.get().chunks[found.index].is_char_boundary(position - found.start.len) {
			boundary_error(&rope.owner.get().chunks[found.index].text, position - found.start.len, true)
		}
	}
	return Chunks{ rope: rope.clone(), range: range, position: position, reversed: reversed }
}

pub fn (rope &Rope) chunks() Chunks { return rope.chunks_in_range(ByteRange{0, rope.len()}) }

pub fn (rope &Rope) chunks_in_range(range ByteRange) Chunks {
	return new_chunks(rope, range, false)
}

pub fn (rope &Rope) reversed_chunks_in_range(range ByteRange) Chunks {
	return new_chunks(rope, range, true)
}

pub fn (chunks &Chunks) clone() Chunks {
	return Chunks{ rope: chunks.rope.clone(), range: chunks.range, position: chunks.position, reversed: chunks.reversed }
}

@[markused]
pub fn (mut chunks Chunks) drop() { chunks.rope.drop() }

pub fn (chunks &Chunks) offset() int { return chunks.position }

fn (chunks &Chunks) offset_is_valid() bool {
	return if chunks.reversed {
		chunks.position > chunks.range.start && chunks.position <= chunks.range.end
	} else {
		chunks.position >= chunks.range.start && chunks.position < chunks.range.end
	}
}

pub fn (mut chunks Chunks) seek(offset int) {
	chunks.position = clamp(offset, chunks.range.start, chunks.range.end)
}

pub fn (mut chunks Chunks) set_range(range ByteRange) {
	chunks.range = range
	chunks.seek(range.start)
}

fn (chunks &Chunks) current_chunk() ?ChunkRange {
	if !chunks.offset_is_valid() { return none }
	found := chunks.rope.find_chunk[int](chunks.position, if chunks.reversed {
		Bias.left
	} else {
		Bias.right
	})
	if found.index >= chunks.rope.owner.get().chunks.len { return none }
	return if chunks.reversed {
		ChunkRange{found.index, maximum(found.start.len, chunks.range.start) - found.start.len, chunks.position - found.start.len}
	} else {
		ChunkRange{found.index, chunks.position - found.start.len, minimum(found.end.len, chunks.range.end) - found.start.len}
	}
}

pub fn (chunks &Chunks) peek() ?string {
	range := chunks.current_chunk() or { return none }
	text := &chunks.rope.owner.get().chunks[range.index].text
	assert boundary(text, range.start) && boundary(text, range.end), 'chunk text range is not UTF-8 aligned'
	return (*text)[range.start..range.end]
}

pub fn (chunks &Chunks) peek_bytes() ?[]u8 {
	range := chunks.current_chunk() or { return none }
	text := &chunks.rope.owner.get().chunks[range.index].text
	mut result := []u8{cap: range.end - range.start}
	for i in range.start .. range.end { result << (*text)[i] }
	return result
}

pub fn (chunks &Chunks) peek_with_bitmaps() ?ChunkBitmaps {
	range := chunks.current_chunk() or { return none }
	chunk := &chunks.rope.owner.get().chunks[range.index]
	assert boundary(&chunk.text, range.start) && boundary(&chunk.text, range.end)
	return ChunkBitmaps{ text: chunk.text[range.start..range.end], chars: chunk.chars.shifted_right(range.start), tabs: chunk.tabs.shifted_right(range.start), newlines: chunk.newlines.shifted_right(range.start) }
}

pub fn (mut chunks Chunks) next() ?string {
	value := chunks.peek() or { return none }
	if chunks.reversed { chunks.position -= value.len } else { chunks.position += value.len }
	return value
}

pub fn chunk_with_bitmaps(chunks Chunks) ChunkWithBitmaps {
	return ChunkWithBitmaps{ chunks: chunks }
}

@[markused]
pub fn (mut chunks ChunkWithBitmaps) drop() { chunks.chunks.drop() }

pub fn (mut chunks ChunkWithBitmaps) next() ?ChunkBitmaps {
	value := chunks.chunks.peek_with_bitmaps() or { return none }
	if chunks.chunks.reversed {
		chunks.chunks.position -= value.text.len
	} else {
		chunks.chunks.position += value.text.len
	}
	return value
}

pub fn (mut chunks Chunks) next_line() bool {
	assert !chunks.reversed
	if !chunks.offset_is_valid() { return false }
	_ = chunks.current_chunk() or { return false }
	text := chunks.rope.text()
	for i in chunks.position .. minimum(chunks.range.end, text.len) {
		if (*text)[i] == `\n` {
			chunks.position = i + 1
			return true
		}
	}
	chunks.position = minimum(chunks.range.end, text.len)
	return false
}

pub fn (mut chunks Chunks) prev_line() bool {
	assert !chunks.reversed
	initial := chunks.position
	text := chunks.rope.text()
	mut end := minimum(initial, text.len)
	if end > 0 && (*text)[end - 1] == `\n` { end-- }
	mut i := end - 1
	for i >= 0 {
		if (*text)[i] == `\n` {
			candidate := i + 1
			if candidate >= chunks.range.start && candidate < chunks.range.end {
				chunks.position = candidate
				return true
			}
			break
		}
		i--
	}
	chunks.position = chunks.range.start
	return chunks.position < initial && chunks.position == 0
}

pub fn (chunks &Chunks) equals_str(other &string) bool {
	mut iterator := chunks.clone()
	defer { iterator.drop() }
	mut offset := if iterator.reversed { other.len } else { 0 }
	for {
		value := iterator.next() or { break }
		if iterator.reversed {
			if !other[..offset].ends_with(value) { return false }
			offset -= value.len
		} else {
			if offset >= other.len { return false }
			if !other[offset..].starts_with(value) { return false }
			offset += value.len
		}
	}
	return offset == if iterator.reversed { 0 } else { other.len }
}

pub struct CharIterator implements Owned, Drop {
mut:
	chunks  Chunks
	current []rune
	index   int
}

pub fn (rope &Rope) chars() CharIterator { return rope.chars_at(0) }

pub fn (rope &Rope) chars_at(start int) CharIterator {
	return CharIterator{ chunks: rope.chunks_in_range(ByteRange{start, rope.len()}) }
}

pub fn (rope &Rope) reversed_chars_at(start int) CharIterator {
	return CharIterator{ chunks: rope.reversed_chunks_in_range(ByteRange{0, start}) }
}

@[markused]
pub fn (mut chars CharIterator) drop() {
	chars.chunks.drop()
	unsafe { chars.current.free() }
}

pub fn (mut chars CharIterator) next() ?rune {
	if chars.index >= chars.current.len {
		value := chars.chunks.next() or { return none }
		chars.current = value.runes()
		if chars.chunks.reversed { chars.current.reverse_in_place() }
		chars.index = 0
	}
	result := chars.current[chars.index]
	chars.index++
	return result
}

pub struct Lines implements Owned, Drop {
mut:
	chunks       Chunks
	current_line string
	done         bool
	reversed     bool
}

pub fn (chunks Chunks) lines() Lines {
	reversed := chunks.reversed
	return Lines{ chunks: chunks, reversed: reversed }
}

@[markused]
pub fn (mut lines Lines) drop() {
	lines.chunks.drop()
	unsafe { lines.current_line.free() }
}

pub fn (mut lines Lines) next() ?string {
	if lines.done { return none }
	text := lines.chunks.rope.text()
	start := minimum(lines.chunks.range.start, text.len)
	end := minimum(lines.chunks.range.end, text.len)
	position := clamp(lines.chunks.position, start, end)
	if lines.reversed {
		mut i := position - 1
		for i >= start {
			if (*text)[i] == `\n` {
				lines.current_line = (*text)[i + 1..position]
				lines.chunks.seek(i)
				return lines.current_line.clone()
			}
			i--
		}
		lines.current_line = (*text)[start..position]
		lines.chunks.seek(start)
	} else {
		for i in position .. end {
			if (*text)[i] == `\n` {
				lines.current_line = (*text)[position..i]
				lines.chunks.seek(i + 1)
				return lines.current_line.clone()
			}
		}
		lines.current_line = (*text)[position..end]
		lines.chunks.seek(end)
	}
	lines.done = true
	return lines.current_line.clone()
}

pub fn (mut lines Lines) seek(offset int) {
	lines.chunks.seek(offset)
	lines.current_line = ''
	lines.done = false
}

pub fn (lines &Lines) offset() int { return lines.chunks.offset() }

pub struct Bytes implements Owned, Drop {
mut:
	rope     Rope
	range    ByteRange
	index    int
	reversed bool
}

pub fn new_bytes(rope &Rope, range ByteRange, reversed bool) Bytes {
	assert range.start >= 0 && range.end >= range.start
	found := rope.find_chunk[int](if reversed { range.end } else { range.start }, if reversed {
		Bias.left
	} else {
		Bias.right
	})
	return Bytes{ rope: rope.clone(), range: range, index: found.index, reversed: reversed }
}

pub fn (rope &Rope) bytes_in_range(range ByteRange) Bytes { return new_bytes(rope, range, false) }

pub fn (rope &Rope) reversed_bytes_in_range(range ByteRange) Bytes {
	return new_bytes(rope, range, true)
}

@[markused]
pub fn (mut bytes Bytes) drop() { bytes.rope.drop() }

pub fn (bytes &Bytes) peek() ?[]u8 {
	data := bytes.rope.owner.get()
	if bytes.index < 0 || bytes.index >= data.chunks.len { return none }
	mut base := 0
	for i in 0 .. bytes.index { base += data.chunks[i].text.len }
	chunk := &data.chunks[bytes.index]
	if bytes.reversed && bytes.range.start >= base + chunk.text.len { return none }
	if bytes.range.end <= base { return none }
	start := maximum(0, bytes.range.start - base)
	end := minimum(chunk.text.len, bytes.range.end - base)
	mut result := []u8{cap: end - start}
	for i in start .. end { result << chunk.text[i] }
	return result
}

pub fn (mut bytes Bytes) next() ?[]u8 {
	value := bytes.peek() or { return none }
	if bytes.reversed { bytes.index-- } else { bytes.index++ }
	return value
}

pub fn (mut bytes Bytes) read(mut buffer []u8) !int {
	chunk := bytes.peek() or { return 0 }
	length := minimum(buffer.len, chunk.len)
	if bytes.reversed {
		for i in 0 .. length { buffer[i] = chunk[chunk.len - 1 - i] }
		bytes.range = ByteRange{bytes.range.start, bytes.range.end - length}
	} else {
		for i in 0 .. length { buffer[i] = chunk[i] }
		bytes.range = ByteRange{bytes.range.start + length, bytes.range.end}
	}
	if length == chunk.len {
		if bytes.reversed { bytes.index-- } else { bytes.index++ }
	}
	return length
}
