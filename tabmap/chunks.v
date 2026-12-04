// SPDX-License-Identifier: GPL-3.0-or-later
module tabmap

pub struct TabChunks implements IClone {
	snapshot             TabSnapshot
	max_expansion_column u32
	tab_size             u32
mut:
	max_output_position Point
	// region: iteration state
	fold_chunks        FoldChunks
	chunk              Chunk
	column             u32
	output_position    Point
	input_column       u32
	inside_leading_tab bool
	// endregion: iteration state
}

fn spaces_chunk(len u32, style u64) Chunk {
	mut chars := Bitmap{}
	for i in 0 .. int(len) { chars.set(i) }
	return Chunk{ text: spaces[..int(len)], is_tab: true, chars: chars, style: style }
}

pub fn (snapshot &TabSnapshot) chunks(range TabRange, options ChunkOptions) TabChunks {
	collapsed := snapshot.tab_point_to_fold_point(range.start, .left)
	input_start := snapshot.fold_snapshot.to_offset(collapsed.point)
	input_end := snapshot.fold_snapshot.to_offset(snapshot.tab_point_to_fold_point(range.end, .right).point)
	stop := if before(range.end.point, range.start.point.add(Point{ column: collapsed.to_next_stop })) {
		range.end.column() - range.start.column()
	} else {
		collapsed.to_next_stop
	}
	return TabChunks{ snapshot: snapshot.clone(), fold_chunks: snapshot.fold_snapshot.chunks(OffsetRange{ start: input_start, end: input_end }, options), input_column: collapsed.point.column, column: collapsed.expanded_char_column, max_expansion_column: snapshot.max_expansion_column, output_position: range.start.point, max_output_position: range.end.point, tab_size: snapshot.tab_size, chunk: spaces_chunk(stop, 0), inside_leading_tab: stop > 0 }
}

pub fn (mut chunks TabChunks) seek(range TabRange) {
	collapsed := chunks.snapshot.tab_point_to_fold_point(range.start, .left)
	input_start := chunks.snapshot.fold_snapshot.to_offset(collapsed.point)
	input_end := chunks.snapshot.fold_snapshot.to_offset(chunks.snapshot.tab_point_to_fold_point(range.end, .right).point)
	stop := if before(range.end.point, range.start.point.add(Point{ column: collapsed.to_next_stop })) {
		range.end.column() - range.start.column()
	} else {
		collapsed.to_next_stop
	}
	chunks.fold_chunks.seek(OffsetRange{ start: input_start, end: input_end })
	chunks.input_column = collapsed.point.column
	chunks.column = collapsed.expanded_char_column
	chunks.output_position = range.start.point
	chunks.max_output_position = range.end.point
	chunks.chunk = spaces_chunk(stop, 0)
	chunks.inside_leading_tab = stop > 0
}

fn chunk_suffix(chunk &Chunk, at int) Chunk {
	return Chunk{ text: chunk.text[at..], is_tab: chunk.is_tab, chars: chunk.chars.shift_right(at), tabs: chunk.tabs.shift_right(at), newlines: chunk.newlines.shift_right(at), style: chunk.style }
}

fn (mut chunks TabChunks) advance_text(chunk &Chunk) {
	len := u32(chunk.text.len)
	newlines := chunk.newlines.count()
	if newlines > 0 {
		last_newline := chunk.newlines.last() + 1
		chars_after := chunk.chars.shift_right(last_newline).count()
		bytes_after := len - u32(last_newline)
		chunks.column = chars_after
		chunks.input_column = bytes_after
		chunks.output_position = Point{ row: chunks.output_position.row + newlines, column: bytes_after }
	} else {
		chunks.column += chunk.chars.count()
		if !chunks.inside_leading_tab { chunks.input_column += len }
		chunks.output_position.column += len
	}
}

pub fn (mut chunks TabChunks) next() ?Chunk {
	for chunks.chunk.text.len == 0 {
		next := chunks.fold_chunks.next() or { return none }
		chunks.chunk = next
		if chunks.inside_leading_tab {
			chunks.chunk = chunk_suffix(&chunks.chunk, 1)
			chunks.inside_leading_tab = false
			chunks.input_column++
		}
	}
	if chunks.chunk.tabs.has(0) {
		chunks.chunk = chunk_suffix(&chunks.chunk, 1)
		tab_size := if chunks.input_column < chunks.max_expansion_column {
			chunks.tab_size
		} else {
			u32(1)
		}
		mut len := tab_size - chunks.column % tab_size
		next_position := minimum(chunks.output_position.add(Point{ column: len }), chunks.max_output_position)
		len = next_position.column - chunks.output_position.column
		chunks.column += len
		chunks.input_column++
		chunks.output_position = next_position
		return spaces_chunk(len, chunks.chunk.style)
	}
	// Fast path: no tabs in the remaining chunk, return it directly.
	if !chunks.chunk.tabs.any() {
		chunk := chunks.chunk.clone()
		chunks.chunk = Chunk{ text: '' }
		chunks.advance_text(&chunk)
		return chunk
	}
	// Split at the next tab position.
	len := chunks.chunk.tabs.trailing()
	current := chunks.chunk.clone()
	prefix := Chunk{ text: current.text[..len], is_tab: current.is_tab, chars: current.chars.range_mask(0, len), newlines: current.newlines.range_mask(0, len), style: current.style }
	chunks.chunk = chunk_suffix(&current, len)
	chunks.advance_text(&prefix)
	return prefix
}
