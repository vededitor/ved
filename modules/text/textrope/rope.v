// SPDX-License-Identifier: GPL-3.0-or-later
// The source sum tree is represented by an immutable owned chunk sequence.
module textrope

import encoding.utf8
import sync.arc

struct RopeData implements Owned, Drop {
	chunks  []Chunk
	text    string
	summary TextSummary
}

@[markused]
fn (mut data RopeData) drop() {
	data.chunks.clear()
	unsafe {
		data.chunks.free()
		data.text.free()
	}
}

pub struct Rope implements Owned, IClone, Drop {
mut:
	owner arc.Arc[RopeData] = arc.new(RopeData{})
}

pub fn new_rope() Rope { return rope_from_chunks([]Chunk{}) }

pub fn (rope &Rope) clone() Rope { return Rope{ owner: rope.owner.clone() } }

@[markused]
pub fn (mut rope Rope) drop() { rope.owner.drop() }

pub fn (rope &Rope) strong_count() u64 { return rope.owner.strong_count() }

pub fn (rope &'a Rope) text['a]() &'a string { return &rope.owner.get().text }

fn rope_data(chunks []Chunk) RopeData {
	mut text := ''.to_owned()
	mut summary := TextSummary{}
	for chunk in &chunks {
		text += chunk.text
		chunk_summary := chunk.summary()
		summary.add_assign(&chunk_summary.text)
	}
	return RopeData{ chunks: chunks, text: text, summary: summary }
}

fn rope_from_chunks(chunks []Chunk) Rope {
	data := rope_data(chunks)
	return Rope{ owner: arc.new(data) }
}

fn (mut rope Rope) replace_chunks(chunks []Chunk) {
	mut text := ''.to_owned()
	mut summary := TextSummary{}
	for chunk in &chunks {
		text += chunk.text
		chunk_summary := chunk.summary()
		summary.add_assign(&chunk_summary.text)
	}
	next := arc.new(RopeData{ chunks: chunks, text: text, summary: summary })
	rope.owner.drop()
	rope.owner = next
}

pub fn rope_from_str(text &string) Rope {
	mut rope := new_rope()
	rope.push(text)
	return rope
}

pub fn rope_from_string(text string) Rope { return rope_from_str(&text) }

pub fn rope_from_string_ref(text &string) Rope { return rope_from_str(text) }

pub fn rope_from_iter(texts &[]string) Rope {
	mut rope := new_rope()
	for text in texts { rope.push(text) }
	return rope
}

pub fn (rope &Rope) len() int { return rope.owner.get().summary.len }

pub fn (rope &Rope) is_empty() bool { return rope.len() == 0 }

pub fn (rope &Rope) summary() TextSummary { return rope.owner.get().summary }

pub fn (rope &Rope) max_point() Point { return rope.owner.get().summary.lines }

pub fn (rope &Rope) max_point_utf16() PointUtf16 { return rope.owner.get().summary.lines_utf16() }

pub fn (rope &Rope) is_char_boundary(offset int) bool { return boundary(rope.text(), offset) }

pub fn (rope &Rope) assert_char_boundary(offset int, should_panic bool) bool {
	if rope.is_char_boundary(offset) { return true }
	if offset < 0 || offset > rope.len() {
		message := 'byte index ${offset} is out of bounds of rope (length: ${rope.len()})'
		if should_panic { panic(message) }
		eprintln(message)
	} else {
		mut must_panic := should_panic
		$if debug {
			must_panic = true
		}
		boundary_error(rope.text(), offset, must_panic)
	}
	return false
}

pub fn (rope &Rope) floor_char_boundary(offset int) int {
	return floor_boundary(rope.text(), offset)
}

pub fn (rope &Rope) ceil_char_boundary(offset int) int { return ceil_boundary(rope.text(), offset) }

pub fn (mut rope Rope) push(text &string) {
	assert utf8.validate_str(*text)
	mut chunks := rope.owner.get().chunks.clone()
	mut start := 0
	if chunks.len > 0 {
		last := chunks.len - 1
		mut split := if chunks[last].text.len + text.len <= max_base {
			text.len
		} else {
			minimum(maximum(0, min_base - chunks[last].text.len), text.len)
		}
		for !boundary(text, split) { split++ }
		joined := chunks[last].text + text[..split]
		chunks[last] = new_chunk(&joined)
		start = split
	}
	if start == text.len {
		rope.replace_chunks(chunks)
		rope.check_invariants()
		return
	}
	if text.len - start > 4 * max_base - 4 * 4 {
		rope.replace_chunks(chunks)
		remainder := text[start..]
		rope.push_large(&remainder)
		return
	}
	for start < text.len {
		mut end := minimum(start + max_base, text.len)
		for !boundary(text, end) { end-- }
		part := text[start..end]
		chunks << new_chunk(&part)
		start = end
	}
	rope.replace_chunks(chunks)
	rope.check_invariants()
}

fn (mut rope Rope) push_large(text &string) {
	// The same UTF-8 partitioning is evaluated serially in this representation.
	// Native SumTree.par_extend scheduling is not needed to determine its result.
	capacity := (text.len + (max_base - 3) - 1) / (max_base - 3)
	mut added := []Chunk{cap: capacity}
	mut start := 0
	for start < text.len {
		mut end := minimum(start + max_base, text.len)
		for !boundary(text, end) { end-- }
		part := text[start..end]
		added << new_chunk(&part)
		start = end
	}
	mut chunks := rope.owner.get().chunks.clone()
	chunks << added
	rope.replace_chunks(chunks)
	rope.check_invariants()
}

fn (mut rope Rope) push_chunk(chunk &Chunk) {
	mut chunks := rope.owner.get().chunks.clone()
	mut start := 0
	if chunks.len > 0 {
		last := chunks.len - 1
		mut split := if chunks[last].text.len + chunk.text.len <= max_base {
			chunk.text.len
		} else {
			minimum(maximum(0, min_base - chunks[last].text.len), chunk.text.len)
		}
		for !boundary(&chunk.text, split) { split++ }
		joined := chunks[last].text + chunk.text[..split]
		chunks[last] = new_chunk(&joined)
		start = split
	}
	if start < chunk.text.len {
		remaining := chunk.text[start..]
		chunks << new_chunk(&remaining)
	}
	rope.replace_chunks(chunks)
}

pub fn (mut rope Rope) append(suffix Rope) {
	mut incoming := suffix
	defer { incoming.drop() }
	if incoming.owner.get().chunks.len == 0 {
		rope.check_invariants()
		return
	}
	first := &incoming.owner.get().chunks[0]
	current := rope.owner.get()
	if (current.chunks.len > 0 && current.chunks[current.chunks.len - 1].text.len < min_base) || first.text.len < min_base {
		rope.push_chunk(first)
		mut chunks := rope.owner.get().chunks.clone()
		for i in 1 .. incoming.owner.get().chunks.len {
			chunks << incoming.owner.get().chunks[i].clone()
		}
		rope.replace_chunks(chunks)
	} else {
		mut chunks := current.chunks.clone()
		chunks << incoming.owner.get().chunks.clone()
		rope.replace_chunks(chunks)
	}
	rope.check_invariants()
}

pub fn (mut rope Rope) push_front(text &string) {
	if text.len == 0 { return }
	if rope.is_empty() {
		rope.push(text)
		return
	}
	if rope.owner.get().chunks[0].text.len + text.len <= max_base {
		mut chunks := rope.owner.get().chunks.clone()
		joined := *text + chunks[0].text
		chunks[0] = new_chunk(&joined)
		rope.replace_chunks(chunks)
		rope.check_invariants()
		return
	}
	mut replacement := rope_from_str(text)
	replacement.append(rope.clone())
	rope.owner.drop()
	rope.owner = replacement.owner.clone()
	replacement.drop()
}

pub fn (mut rope Rope) replace(range ByteRange, text &string) {
	mut result := new_rope()
	mut cursor := rope.cursor(0)
	result.append(cursor.slice(range.start))
	cursor.seek_forward(range.end)
	result.push(text)
	result.append(cursor.suffix())
	rope.owner.drop()
	rope.owner = result.owner.clone()
	result.drop()
}

pub fn (rope &Rope) slice(range ByteRange) Rope {
	mut cursor := rope.cursor(0)
	defer { cursor.drop() }
	cursor.seek_forward(range.start)
	return cursor.slice(range.end)
}

pub fn (rope &Rope) slice_rows(range RowRange) Rope {
	return rope.slice(ByteRange{rope.point_to_offset(Point{range.start, 0}), rope.point_to_offset(Point{range.end, 0})})
}

pub fn (rope &Rope) check_invariants() {
	// The Rust check is cfg(test); it is also exposed as a useful V assertion.
	data := rope.owner.get()
	for i, chunk in data.chunks {
		assert chunk.text.len <= max_base && utf8.validate_str(chunk.text)
		if i + 1 < data.chunks.len {
			assert chunk.text.len + 3 >= min_base
		}
	}
}

pub fn (rope &Rope) starts_with(pattern &string) bool { return rope.text().starts_with(*pattern) }

pub fn (rope &Rope) ends_with(pattern &string) bool { return rope.text().ends_with(*pattern) }

pub fn (rope &Rope) str() string { return rope.text().clone() }

pub fn (rope &Rope) debug_string() string {
	mut text := '"'.to_owned()
	for character in rope.text().runes() {
		text += match character {
			`\n` { '\\n' }
			`\r` { '\\r' }
			`\t` { '\\t' }
			`\0` { '\\0' }
			`\\` { '\\\\' }
			`"` { '\\"' }
			else {
				if rust_debug_needs_escape(u32(character)) {
					'\\u{${u32(character).hex()}}'
				} else {
					character.str()
				}
			}
		}
	}
	return text + '"'
}
