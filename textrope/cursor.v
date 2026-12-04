// SPDX-License-Identifier: GPL-3.0-or-later
module textrope

pub struct Cursor implements Owned, IClone, Drop {
mut:
	rope     Rope
	position int
}

pub fn new_cursor(rope &Rope, offset int) Cursor {
	assert offset >= 0
	return Cursor{ rope: rope.clone(), position: offset }
}

pub fn (rope &Rope) cursor(offset int) Cursor { return new_cursor(rope, offset) }

pub fn (cursor &Cursor) clone() Cursor {
	return Cursor{ rope: cursor.rope.clone(), position: cursor.position }
}

@[markused]
pub fn (mut cursor Cursor) drop() { cursor.rope.drop() }

pub fn (cursor &Cursor) offset() int { return cursor.position }

pub fn (cursor &'a Cursor) text['a]() &'a string { return cursor.rope.text() }

pub fn (mut cursor Cursor) seek_forward(end_offset int) {
	assert end_offset >= cursor.position, 'cannot seek backward'
	assert end_offset <= cursor.rope.len(), 'cannot summarize past end of rope'
	cursor.position = end_offset
}

pub fn (mut cursor Cursor) slice(end_offset int) Rope {
	assert end_offset >= cursor.position, 'cannot slice backward'
	assert end_offset <= cursor.rope.len(), 'cannot summarize past end of rope'
	mut result := new_rope()
	found := cursor.rope.find_chunk[int](cursor.position, .right)
	data := cursor.rope.owner.get()
	if found.index < data.chunks.len {
		mut first := data.chunks[found.index].slice(ByteRange{cursor.position - found.start.len, minimum(end_offset, found.end.len) - found.start.len})
		result.push_chunk(&first)
		first.drop()
	}
	if end_offset > found.end.len {
		mut offset := found.end.len
		mut index := found.index + 1
		mut middle := []Chunk{}
		for index < data.chunks.len && offset + data.chunks[index].text.len <= end_offset {
			middle << data.chunks[index].clone()
			offset += data.chunks[index].text.len
			index++
		}
		result.append(rope_from_chunks(middle))
		if index < data.chunks.len {
			mut tail := data.chunks[index].slice(ByteRange{0, end_offset - offset})
			result.push_chunk(&tail)
			tail.drop()
		}
	}
	cursor.position = end_offset
	return result
}

pub fn (mut cursor Cursor) summary[D](end_offset int) D {
	assert end_offset >= cursor.position, 'cannot summarize backward'
	assert end_offset <= cursor.rope.len(), 'cannot summarize past end of rope'
	mut result := dimension_zero[D]()
	found := cursor.rope.find_chunk[int](cursor.position, .right)
	data := cursor.rope.owner.get()
	if found.index < data.chunks.len {
		mut first := data.chunks[found.index].slice(ByteRange{cursor.position - found.start.len, minimum(end_offset, found.end.len) - found.start.len})
		value := dimension_from_chunk[D](&first)
		dimension_add_assign[D](mut result, &value)
		first.drop()
	}
	if end_offset > found.end.len {
		mut offset := found.end.len
		mut index := found.index + 1
		for index < data.chunks.len && offset + data.chunks[index].text.len <= end_offset {
			chunk_summary := data.chunks[index].summary()
			value := dimension_from_text_summary[D](&chunk_summary.text)
			dimension_add_assign[D](mut result, &value)
			offset += data.chunks[index].text.len
			index++
		}
		if index < data.chunks.len {
			mut tail := data.chunks[index].slice(ByteRange{0, end_offset - offset})
			value := dimension_from_chunk[D](&tail)
			dimension_add_assign[D](mut result, &value)
			tail.drop()
		}
	}
	cursor.position = end_offset
	return result
}

pub fn (cursor Cursor) suffix() Rope {
	mut owned := cursor
	defer { owned.drop() }
	return owned.slice(owned.rope.len())
}
