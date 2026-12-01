// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed columnar_selection.rs at the pinned source revision.
module columnarselection

import math

const tab_characters = '\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t'

// columnar_selection.rs:339. Buffer chunks do not carry expanded-tab markers.
fn row_text['a](row &'a SnapshotRow) RowText['a] {
	return RowText['a]{ ascii: row.ascii, length: row.length, chunks: RowChunks['a]{ row: row } }
}

// columnar_selection.rs:343. Snapshot-owned strings remain borrowed while only the
// lazily discovered chunk positions are owned by this traversal.
fn row_text_with_tabs['a](row &'a SnapshotRow) RowText['a] {
	return RowText['a]{ ascii: row.ascii, length: row.length, chunks: RowChunks['a]{ row: row, with_tabs: true } }
}

// columnar_selection.rs:353.
fn (text &RowText['a]) cursor['a](byte u32) BoundaryCursor {
	return BoundaryCursor{ graphemes: text.chunks.row.graphemes.new_cursor(math.min(byte, text.length), text.length) }
}

// columnar_selection.rs:364. Cloning a Rust cursor copies its independent scalar state.
fn (text &RowText['a]) forward_cursor['a]() ForwardCursor {
	boundary := text.cursor(0)
	return ForwardCursor{ boundary: boundary, next: boundary }
}

// columnar_selection.rs:373.
fn (mut text RowText['a]) floor_forward['a](mut cursor ForwardCursor, byte u32) {
	assert byte >= cursor.boundary.byte()
	if text.ascii {
		cursor.column = math.min(byte, text.length)
		text.chunks.row.graphemes.set_cursor(mut cursor.boundary.graphemes, cursor.column)
		return
	}
	for cursor.boundary.byte() < byte {
		if cursor.next.byte() == cursor.boundary.byte() {
			text.next_boundary(mut cursor.next) or { break }
		}
		if cursor.next.byte() > byte { break }
		cursor.boundary = cursor.next
		cursor.column++
	}
}

// columnar_selection.rs:403.
fn (mut text RowText['a]) advance_columns['a](mut cursor BoundaryCursor, count u32) {
	if text.ascii {
		// Widen before addition to retain Rust u32::saturating_add semantics.
		byte := u32(math.min(u64(cursor.byte()) + u64(count), u64(text.length)))
		text.chunks.row.graphemes.set_cursor(mut cursor.graphemes, byte)
	} else {
		for _ in u32(0) .. count { text.next_boundary(mut cursor) or { break } }
	}
}

// columnar_selection.rs:417. First floor to a UTF-8 scalar, then a grapheme boundary.
fn (mut text RowText['a]) floor_at['a](byte u32) BoundaryCursor {
	mut cursor := text.cursor(byte)
	if !text.ascii && cursor.byte() > 0 && cursor.byte() < text.length {
		cursor.chunk_index = text.chunks.locate(cursor.byte())
		chunk := text.chunks.chunk(cursor.chunk_index)
		source := text.chunks.chunk_text(chunk)
		mut offset := cursor.byte() - chunk.start
		for offset > 0 && ((*source)[offset] & 0xc0) == 0x80 { offset-- }
		text.chunks.row.graphemes.set_cursor(mut cursor.graphemes, chunk.start + offset)
		if text.chunks.resolve(mut cursor, .check) == none {
			text.chunks.resolve(mut cursor, .previous) or { panic('non-boundary has a preceding boundary') }
		}
	}
	return cursor
}

// columnar_selection.rs:439.
fn (mut text RowText['a]) retreat_to['a](mut cursor BoundaryCursor, byte u32) {
	if text.ascii {
		text.chunks.row.graphemes.set_cursor(mut cursor.graphemes, math.min(cursor.byte(), byte))
	} else {
		for cursor.byte() > byte { text.previous_boundary(mut cursor) or { break } }
	}
}

// columnar_selection.rs:453.
fn (mut text RowText['a]) next_boundary['a](mut cursor BoundaryCursor) ?u32 {
	if text.ascii {
		if cursor.byte() >= text.length { return none }
		text.chunks.row.graphemes.set_cursor(mut cursor.graphemes, cursor.byte() + 1)
		return cursor.byte()
	}
	return text.chunks.resolve(mut cursor, .next)
}

// columnar_selection.rs:466.
fn (mut text RowText['a]) previous_boundary['a](mut cursor BoundaryCursor) ?u32 {
	if text.ascii {
		if cursor.byte() == 0 { return none }
		text.chunks.row.graphemes.set_cursor(mut cursor.graphemes, cursor.byte() - 1)
		return cursor.byte()
	}
	return text.chunks.resolve(mut cursor, .previous)
}

// columnar_selection.rs:479. Poll only as far as requested, skip empty chunks, and
// replace expanded tabs by control characters so combining marks cannot join them.
fn (mut chunks RowChunks['a]) chunk['a](index int) CachedChunk {
	assert index >= 0
	for chunks.chunks.len <= index {
		for chunks.remaining < chunks.row.chunks.len && chunks.row.chunks[chunks.remaining].text.len == 0 {
			chunks.remaining++
		}
		if chunks.remaining >= chunks.row.chunks.len { panic('row chunks must cover the row') }
		source_index := chunks.remaining
		chunks.remaining++
		length := u32(chunks.row.chunks[source_index].text.len)
		is_tab := chunks.with_tabs && chunks.row.chunks[source_index].is_tab
		if is_tab {
			assert length <= 128
		}
		start := if chunks.chunks.len == 0 {
			u32(0)
		} else {
			chunks.chunks.last().start + chunks.chunks.last().length
		}
		chunks.chunks << CachedChunk{ start: start, source_index: source_index, length: length, is_tab: is_tab }
	}
	return chunks.chunks[index]
}

fn (chunks &RowChunks['a]) chunk_text['a](chunk CachedChunk) &'a string {
	if chunk.is_tab { return &tab_characters[..int(chunk.length)] }
	return &chunks.row.chunks[chunk.source_index].text
}

// columnar_selection.rs:505. Locate with the same partition-point boundary rule.
fn (mut chunks RowChunks['a]) locate['a](byte u32) int {
	for chunks.chunks.len == 0 || chunks.chunks.last().start + chunks.chunks.last().length <= byte {
		chunks.chunk(chunks.chunks.len)
	}
	mut low := 0
	mut high := chunks.chunks.len
	for low < high {
		middle := low + (high - low) / 2
		if chunks.chunks[middle].start <= byte {
			low = middle + 1
		} else {
			high = middle
		}
	}
	return low - 1
}

// columnar_selection.rs:516. Keep the external cursor's resumable chunk protocol:
// a two-scalar bridge at joins, arbitrary previous context, and directional retries.
fn (mut chunks RowChunks['a]) resolve['a](mut cursor BoundaryCursor, query BoundaryQuery) ?u32 {
	for {
		offset := cursor.graphemes.offset
		if query == .check && (offset == 0 || offset == chunks.row.length) { return offset }
		if (query == .next && offset == chunks.row.length) || (query == .previous && offset == 0) {
			return none
		}
		mut chunk := CachedChunk{}
		for {
			chunk = chunks.chunk(cursor.chunk_index)
			if offset < chunk.start || (query == .previous && offset == chunk.start) {
				cursor.chunk_index--
			} else if offset > chunk.start + chunk.length || (query != .previous && offset == chunk.start + chunk.length) {
				cursor.chunk_index++
			} else {
				break
			}
		}
		source := chunks.chunk_text(chunk)
		if query != .previous && offset == chunk.start && offset > 0 {
			previous := chunks.chunk(cursor.chunk_index - 1)
			previous_text := chunks.chunk_text(previous)
			assert previous_text.len > 0 && source.len > 0
			previous_scalar := (*previous_text)[last_scalar_start(previous_text)..]
			following_scalar := (*source)[..first_scalar_end(source)]
			bridge := previous_scalar + following_scalar
			result := chunks.resolve_text(mut cursor, query, &bridge, offset - u32(previous_scalar.len))
			if result.status == .boundary { return result.byte }
			if result.status == .none { return none }
		} else {
			result := chunks.resolve_text(mut cursor, query, source, chunk.start)
			if result.status == .boundary { return result.byte }
			if result.status == .none { return none }
		}
	}
	return none
}

// Decode only the end scalars, keeping bridge work bounded to eight UTF-8 bytes.
fn last_scalar_start(text &string) int {
	mut start := text.len - 1
	for start > 0 && ((*text)[start] & 0xc0) == 0x80 { start-- }
	return start
}

fn first_scalar_end(text &string) int {
	mut end := 1
	for end < text.len && ((*text)[end] & 0xc0) == 0x80 { end++ }
	return end
}

fn (mut chunks RowChunks['a]) resolve_text['a](mut cursor BoundaryCursor, query BoundaryQuery, text &string, start u32) BoundaryResult {
	for {
		result := chunks.row.graphemes.query(mut cursor.graphemes, text, start, query)
		match result.status {
			.boundary, .none { return result }
			.pre_context {
				assert result.byte > 0
				index := chunks.locate(result.byte - 1)
				context := chunks.chunk(index)
				context_source := chunks.chunk_text(context)
				context_text := &(*context_source)[..int(result.byte - context.start)]
				chunks.row.graphemes.provide_context(mut cursor.graphemes, context_text, context.start)
			}
			.next_chunk, .previous_chunk { return result }
			.invalid { panic('row grapheme cursor: invalid offset') }
		}
	}
	return BoundaryResult{ status: .invalid }
}
