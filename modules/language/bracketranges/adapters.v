// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

import encoding.utf8
import sync

pub const max_bytes_to_query = 16 * 1024

pub struct Pattern implements Copy {
pub:
	newline_only    bool
	rainbow_exclude bool
}

pub struct BracketsConfig implements Owned, IClone {
pub:
	open_capture_ix  u32
	close_capture_ix u32
	patterns         []Pattern
}

pub struct Grammar implements Owned, IClone {
pub:
	id              u64
	brackets_config BracketsConfig
}

pub struct Capture implements Copy {
pub:
	index u32
	range ByteRange
	kind  u16
}

pub struct QueryMatch implements Owned, IClone {
pub:
	grammar_index int
	pattern_index int
	depth         int
	captures      []Capture
	// The external query engine's matched syntax-node extent.
	scope ByteRange
}

pub struct QueryOptions implements Copy {
pub:
	max_bytes_to_query ?int
	max_start_depth    ?int
}

pub struct QueryBatch implements Owned, IClone {
pub:
	// Indices into SnapshotData.grammars, in this query batch's grammar order.
	grammar_indices []int
	matches         []QueryMatch
}

pub struct SyntaxNode implements Owned, IClone {
pub:
	range     ByteRange
	kind      u16
	is_error  bool
	has_error bool
	children  []int
}

pub struct SyntaxLayer implements Owned, IClone {
pub:
	grammar_index ?int
	depth         int
	root          int
	nodes         []SyntaxNode
}

pub struct RowChunk implements Copy {
pub:
	id      int
	rows    RowRange
	anchors ByteRange
}

pub type QueryProvider = fn (&SnapshotData, ByteRange, QueryOptions) QueryBatch
pub type RangeFilter = fn (ByteRange, ByteRange) bool

pub struct SnapshotData implements Owned, IClone {
pub:
	text                 string
	language_has_grammar bool
	grammars             []Grammar
	layers               []SyntaxLayer
	chunks               []RowChunk
	query_matches        []QueryMatch
	query_provider       QueryProvider = query_records
}

// This executable external adapter filters already-produced syntax query records.
// Applications supply query_provider to run their Tree-sitter query service.
pub fn query_records(data &SnapshotData, range ByteRange, options QueryOptions) QueryBatch {
	mut grammars := []int{}
	for i in 0 .. data.grammars.len { grammars << i }
	mut matches := []QueryMatch{}
	for i in 0 .. data.query_matches.len {
		value := &data.query_matches[i]
		if value.scope.start >= range.end || value.scope.end < range.start { continue }
		if limit := options.max_bytes_to_query {
			midpoint := range.start + (range.end - range.start) / 2
			start := if midpoint < limit / 2 { 0 } else { midpoint - limit / 2 }
			if value.scope.start < start || value.scope.end > start + limit { continue }
		}
		if depth := options.max_start_depth {
			if value.depth > depth { continue }
		}
		matches << value.clone()
	}
	return QueryBatch{ grammar_indices: grammars, matches: matches }
}

@[heap]
struct BracketCache implements Owned, Drop {
mut:
	mutex  &sync.Mutex = sync.new_mutex()
	values map[int]BracketMatches
}

fn (mut cache BracketCache) drop() {
	cache.values = map[int]BracketMatches{}
	cache.mutex.destroy()
	unsafe { free(cache.mutex) }
}

@[heap; noinit]
pub struct BufferSnapshot implements Owned, Drop {
mut:
	data  SnapshotData
	cache &BracketCache
}

pub fn new_snapshot(data SnapshotData) BufferSnapshot {
	assert utf8.validate_str(data.text), 'buffer text must be valid UTF-8'
	return BufferSnapshot{ data: data, cache: &BracketCache{} }
}

pub fn (mut snapshot BufferSnapshot) drop() {
	snapshot.data = SnapshotData{}
	snapshot.cache.drop()
	unsafe { free(snapshot.cache) }
}

pub fn (snapshot &'a BufferSnapshot) text['a]() &'a string { return &snapshot.data.text }

pub fn (snapshot &BufferSnapshot) cached_chunk_count() int {
	snapshot.cache.mutex.lock()
	defer { snapshot.cache.mutex.unlock() }
	return snapshot.cache.values.len
}

fn (snapshot &BufferSnapshot) clip_offset(index int, right bool) int {
	mut offset := if index < 0 {
		0
	} else if index > snapshot.data.text.len {
		snapshot.data.text.len
	} else {
		index
	}
	for offset > 0 && offset < snapshot.data.text.len && snapshot.data.text[offset] & 0xc0 == 0x80 {
		offset += if right { 1 } else { -1 }
	}
	return offset
}

fn (snapshot &BufferSnapshot) row_at(offset int) u32 {
	mut row := u32(0)
	end := snapshot.clip_offset(offset, false)
	for byte in snapshot.data.text[..end] {
		if byte == `\n` { row++ }
	}
	return row
}

fn (snapshot &BufferSnapshot) applicable_chunks(range ByteRange) []RowChunk {
	start_row := snapshot.row_at(range.start)
	end_row := snapshot.row_at(range.end)
	mut result := []RowChunk{}
	for chunk in snapshot.data.chunks {
		// RowChunks includes chunks touching either endpoint row.
		if chunk.rows.start <= end_row && start_row <= chunk.rows.end { result << chunk }
	}
	result.sort(a.id < b.id)
	return result
}

fn config_at['a](snapshot &'a BufferSnapshot, index int) &'a BracketsConfig {
	return &snapshot.data.grammars[index].brackets_config
}
