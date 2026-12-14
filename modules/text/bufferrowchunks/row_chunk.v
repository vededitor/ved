// SPDX-License-Identifier: GPL-3.0-or-later
module bufferrowchunks

import modules.text.textbuffer

// A row chunk is an exclusive range of rows (BufferRow) within a buffer of a
// certain version (Global).
// All but the last chunk are of a constant, given size.
pub type RowChunkId = int

// A range of rows, exclusive as lsp::Range and
// https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#range
// denote.
//
// Represents an area in a text editor, adjacent to other ones.
// Together, chunks form the entire document at a particular version (Global).
// Each chunk is queried for inlays as (start_row, 0)..(end_exclusive, 0) via
// https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#inlayHintParams
//
// Chunk boundaries are derived arithmetically from the buffer's last row.
// Each chunk's anchors are computed when the chunk is first queried and memoized:
// resolving an anchor requires sum tree seeks, which gets expensive if done for
// all chunks of a large buffer at once.
//
// V uses an exclusive mutable borrow for cache updates, rather than implicit
// interior mutation through a Rust mutex.
pub struct RowChunks {
	buffer_snapshot textbuffer.BufferSnapshot
	last_row u32
	max_rows_per_chunk u32
mut:
	computed_chunks map[RowChunkId]RowChunk
}

pub fn new(snapshot &textbuffer.BufferSnapshot, max_rows_per_chunk u32) RowChunks {
	assert max_rows_per_chunk > 0
	return RowChunks{
		last_row: snapshot.max_point().row
		buffer_snapshot: snapshot.clone()
		max_rows_per_chunk: max_rows_per_chunk
	}
}

pub fn (chunks &RowChunks) version() textbuffer.Global {
	return chunks.buffer_snapshot.version()
}

pub fn (chunks &RowChunks) len() int {
	return int(chunks.last_row / chunks.max_rows_per_chunk) + 1
}

pub fn (chunks &RowChunks) str() string {
	return 'RowChunks { len: ${chunks.len()}, max_rows_per_chunk: ${chunks.max_rows_per_chunk}, computed_chunks: ${chunks.computed_chunks.len} }'
}

pub fn (mut chunks RowChunks) applicable_chunks(ranges &[]textbuffer.Range[textbuffer.Point]) []RowChunk {
	last_id := chunks.len() - 1
	mut ids := map[int]bool{}
	for point_range in ranges {
		// Be lenient and yield multiple chunks if they "touch" the exclusive part of the range.
		// This will result in LSP hints [re-]queried for more ranges, but also more hints already visible when scrolling around.
		size := u64(chunks.max_rows_per_chunk)
		start_row := u64(point_range.start.row)
		mut first := int((start_row + size - 1) / size) - 1
		if first < 0 { first = 0 }
		mut last := int(u64(point_range.end.row) / size)
		if last > last_id { last = last_id }
		for id in first .. last + 1 {
			span := chunks.chunk_row_range(id)
			if span.start <= point_range.end.row && span.end >= point_range.start.row {
				ids[id] = true
			}
		}
	}
	mut sorted := ids.keys()
	sorted.sort()
	mut result := []RowChunk{cap: sorted.len}
	for id in sorted {
		result << chunks.chunk(id)
	}
	return result
}

fn (chunks &RowChunks) chunk_row_range(id int) textbuffer.Range[u32] {
	assert id >= 0
	mut start := u64(id) * u64(chunks.max_rows_per_chunk)
	if start > u64(chunks.last_row) { start = u64(chunks.last_row) }
	mut end := start + u64(chunks.max_rows_per_chunk)
	if end > u64(chunks.last_row) { end = u64(chunks.last_row) }
	return textbuffer.Range[u32]{start: u32(start), end: u32(end)}
}

fn (mut chunks RowChunks) chunk(id int) RowChunk {
	key := RowChunkId(id)
	if cached := chunks.computed_chunks[key] {
		return cached
	}
	span := chunks.chunk_row_range(id)
	start := textbuffer.Point{row: span.start}
	end := textbuffer.Point{
		row: span.end
		column: if id == chunks.len() - 1 { chunks.buffer_snapshot.line_len(span.end) } else { u32(0) }
	}
	value := RowChunk{
		id: key
		start: span.start
		end_exclusive: span.end
		start_anchor: chunks.buffer_snapshot.anchor_before(chunks.buffer_snapshot.point_to_offset(start))
		end_anchor: chunks.buffer_snapshot.anchor_after(chunks.buffer_snapshot.point_to_offset(end))
	}
	chunks.computed_chunks[key] = value
	return value
}

pub struct RowChunk {
pub:
	id RowChunkId
	start u32
	end_exclusive u32
	start_anchor textbuffer.Anchor
	end_anchor textbuffer.Anchor
}

pub fn (chunk &RowChunk) row_range() textbuffer.Range[u32] {
	return textbuffer.Range[u32]{start: chunk.start, end: chunk.end_exclusive}
}

pub fn (chunk &RowChunk) anchor_range() textbuffer.Range[textbuffer.Anchor] {
	return textbuffer.Range[textbuffer.Anchor]{start: chunk.start_anchor, end: chunk.end_anchor}
}
