// SPDX-License-Identifier: GPL-3.0-or-later
module tabmap

pub struct TabStop {
pub:
	char_offset u32
	byte_offset u32
}

struct TabStopChunk implements IClone {
	text  string
	chars Bitmap
mut:
	tabs     Bitmap
	newlines Bitmap
}

fn TabStopChunk.new(chunk Chunk) TabStopChunk {
	return TabStopChunk{ text: chunk.text.clone(), chars: chunk.chars, tabs: chunk.tabs, newlines: chunk.newlines }
}

fn (chunk &TabStopChunk) has_newline_in_byte_range(start u32, end u32) bool {
	return chunk.newlines.range_mask(int(start), int(end)).any()
}

struct StopCurrent implements IClone {
	chunk    TabStopChunk
	position u32
}

pub struct TabStopCursor implements IClone {
mut:
	chunks        FoldChunks
	byte_position u32
	char_position u32
	// Chunk and last tab position iterated through.
	current_chunk ?StopCurrent
	// Whether a seek moved past the end of the row it started on, which only
	// happens for columns beyond the end of the row.
	crossed_newline bool
}

pub fn TabStopCursor.new(chunks FoldChunks) TabStopCursor { return TabStopCursor{ chunks: chunks } }

pub fn (mut cursor TabStopCursor) seek_to(range OffsetRange) {
	cursor.chunks.seek(range)
	cursor.byte_position = 0
	cursor.char_position = 0
	cursor.current_chunk = none
	cursor.crossed_newline = false
}

// Moves to the start row_delta rows below, pulling at most max_chunks new
// chunks. On false the caller must reposition the cursor with seek_to.
pub fn (mut cursor TabStopCursor) advance_rows(row_delta u32, max_chunks int) bool {
	mut rows_remaining := row_delta
	mut chunks_remaining := max_chunks
	for {
		current := (cursor.current_chunk or {
			if chunks_remaining == 0 { return false }
			chunks_remaining--
			chunk := cursor.chunks.next() or { return false }
			StopCurrent{ chunk: TabStopChunk.new(chunk) }
		}).clone()
		cursor.current_chunk = none
		mut chunk := current.chunk.clone()
		mut pending := chunk.newlines.range_mask(int(current.position), 128)
		count := pending.count()
		if count < rows_remaining {
			rows_remaining -= count
			continue
		}
		for _ in u32(1) .. rows_remaining { pending = pending.clear_first() }
		row_start := pending.trailing() + 1
		// seek_forward relies on every remaining tab being at/after the chunk position.
		chunk.tabs = chunk.tabs.range_mask(row_start, 128)
		if row_start < chunk.text.len {
			cursor.current_chunk = StopCurrent{ chunk: chunk, position: u32(row_start) }
		}
		cursor.byte_position = 0
		cursor.char_position = 0
		return true
	}
	return false
}

pub fn (cursor &TabStopCursor) bytes_until_next_char() ?int {
	current := cursor.current_chunk or { return none }
	higher := current.chunk.chars.shift_right(int(current.position) + 1)
	if higher.any() { return higher.trailing() + 1 }
	return current.chunk.text.len - int(current.position)
}

pub fn (cursor &TabStopCursor) is_char_boundary() bool {
	current := cursor.current_chunk or { return false }
	return current.chunk.chars.has(int(current.position)) || int(current.position) == current.chunk.text.len
}

// distance: length to move forward while searching for the next tab stop.
pub fn (mut cursor TabStopCursor) seek_forward(distance u32) ?TabStop {
	if distance == 0 { return none }
	mut remaining := distance
	for {
		current := (cursor.current_chunk or {
			chunk := cursor.chunks.next() or { return none }
			StopCurrent{ chunk: TabStopChunk.new(chunk) }
		}).clone()
		cursor.current_chunk = none
		mut chunk := current.chunk.clone()
		position := current.position
		chunk_len := u32(chunk.text.len)
		if !chunk.tabs.any() {
			chunk_remaining := chunk_len - position
			if chunk_remaining >= remaining {
				end := position + remaining
				cursor.crossed_newline = cursor.crossed_newline || chunk.has_newline_in_byte_range(position, end)
				cursor.byte_position += remaining
				cursor.char_position += count_chars_in_byte_range(position, end - 1, chunk.chars)
				if end < 128 { cursor.current_chunk = StopCurrent{ chunk: chunk, position: end } }
				return none
			}
			cursor.crossed_newline = cursor.crossed_newline || chunk.has_newline_in_byte_range(position, chunk_len)
			cursor.byte_position += chunk_remaining
			if chunk_remaining > 0 {
				cursor.char_position += count_chars_in_byte_range(position, chunk_len - 1, chunk.chars)
			}
			remaining -= chunk_remaining
			continue
		}
		tab_end := u32(chunk.tabs.trailing() + 1)
		bytes_to_tab := tab_end - position
		if bytes_to_tab > remaining {
			end := position + remaining
			cursor.crossed_newline = cursor.crossed_newline || chunk.has_newline_in_byte_range(position, end)
			cursor.byte_position += remaining
			cursor.char_position += count_chars_in_byte_range(position, end - 1, chunk.chars)
			cursor.current_chunk = StopCurrent{ chunk: chunk, position: end }
			return none
		}
		cursor.crossed_newline = cursor.crossed_newline || chunk.has_newline_in_byte_range(position, tab_end)
		cursor.byte_position += bytes_to_tab
		cursor.char_position += count_chars_in_byte_range(position, tab_end - 1, chunk.chars)
		stop := TabStop{ char_offset: cursor.char_position, byte_offset: cursor.byte_position }
		chunk.tabs = chunk.tabs.clear_first()
		if tab_end != chunk_len {
			cursor.current_chunk = StopCurrent{ chunk: chunk, position: tab_end }
		}
		return stop
	}
	return none
}

pub fn (cursor &TabStopCursor) byte_offset() u32 { return cursor.byte_position }

pub fn (cursor &TabStopCursor) char_offset() u32 { return cursor.char_position }

pub fn count_chars_in_byte_range(start u32, end u32, bitmap Bitmap) u32 {
	return bitmap.range_mask(int(start), int(end) + 1).count()
}

// Maps FoldPoints to TabPoints, reusing scans. Non-decreasing input is fastest;
// a backward point remains correct at the cost of an extra seek.
pub struct TabPointCursor implements IClone {
	snapshot TabSnapshot
mut:
	tab_stop_cursor  ?TabStopCursor
	row              u32
	tab_count        u32
	expanded_tab_len u32
	needs_seek       bool
	max_scan_chunks  int = max_row_scan_chunks
}

// Resets the cursor to the start so it can seek backward again.
pub fn (mut cursor TabPointCursor) reset() { cursor.needs_seek = true }

pub fn (mut cursor TabPointCursor) map(point Point) TabPoint {
	snapshot := cursor.snapshot.clone()
	row := point.row
	end_column := min_u32(point.column, snapshot.max_expansion_column)
	mut stop := (cursor.tab_stop_cursor or {
		cursor.tab_count = 0
		cursor.expanded_tab_len = 0
		cursor.needs_seek = false
		TabStopCursor.new(snapshot.fold_snapshot.chunks_at(Point{ row: row }))
	}).clone()
	if cursor.tab_stop_cursor != none {
		can_continue := !cursor.needs_seek && !stop.crossed_newline
		if !(can_continue && row == cursor.row && end_column >= stop.byte_position) {
			// Scanning nearby rows is cheaper than seeking fold chunks.
			advanced := can_continue && row > cursor.row && stop.advance_rows(row - cursor.row, cursor.max_scan_chunks)
			if !advanced {
				start := snapshot.fold_snapshot.to_offset(Point{ row: row })
				stop.seek_to(OffsetRange{ start: start, end: snapshot.fold_snapshot.len() })
			}
			cursor.tab_count = 0
			cursor.expanded_tab_len = 0
			cursor.needs_seek = false
		}
	}
	cursor.row = row
	mut counters := TabCounters{ tab_count: cursor.tab_count, expanded_tab_len: cursor.expanded_tab_len }
	expanded := snapshot.expand_tabs(mut stop, mut counters, point.column)
	cursor.tab_count = counters.tab_count
	cursor.expanded_tab_len = counters.expanded_tab_len
	cursor.tab_stop_cursor = stop
	return TabPoint.new(row, expanded)
}
