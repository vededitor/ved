// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

// Results omit known chunks and may cover more than the requested byte range.
pub fn (snapshot &BufferSnapshot) fetch_bracket_ranges(range ByteRange, known_chunks ?&KnownChunks) BracketsByChunks {
	mut result := BracketsByChunks{}
	if !snapshot.data.language_has_grammar { return result }
	for chunk in snapshot.applicable_chunks(range) {
		if known := known_chunks {
			if chunk.rows in known.rows { continue }
		}
		mut cache := snapshot.cache
		cache.mutex.lock()
		if cached := cache.values[chunk.id] {
			cached_copy := cached.clone()
			cache.mutex.unlock()
			result.entries << ChunkMatches{ rows: chunk.rows, brackets: cached_copy }
			continue
		}
		cache.mutex.unlock()
		brackets := snapshot.chunk_bracket_matches(chunk.anchors)
		cache.mutex.lock()
		if chunk.id !in cache.values { cache.values[chunk.id] = brackets.clone() }
		cache.mutex.unlock()
		result.entries << ChunkMatches{ rows: chunk.rows, brackets: brackets }
	}
	return result
}

fn (snapshot &BufferSnapshot) chunk_bracket_matches(range ByteRange) BracketMatches {
	mut brackets := new_chunk_brackets(snapshot, range)
	brackets.collect_queried_candidates()
	brackets.recover_error_node_delimiters()
	brackets.repair_bogus_patterns()
	brackets.deduplicate_overlapping_patterns()
	return brackets.into_colorized_matches()
}

pub fn (snapshot &BufferSnapshot) all_bracket_ranges(range ByteRange) BracketMatches {
	chunks := snapshot.fetch_bracket_ranges(range, none)
	mut result := BracketMatches{}
	for i in 0 .. chunks.entries.len {
		for j in 0 .. chunks.entries[i].brackets.entries.len {
			value := &chunks.entries[i].brackets.entries[j]
			if overlaps(ByteRange{ start: value.open_range.start, end: value.close_range.end }, range) {
				result.entries << value.clone()
			}
		}
	}
	return result
}

// Returns pairs overlapping or adjacent to the range, excluding newline-only pairs.
pub fn (snapshot &BufferSnapshot) bracket_ranges(range ByteRange) BracketMatches {
	assert range.start >= 0 && range.start <= range.end && range.end <= snapshot.data.text.len
	assert snapshot.clip_offset(range.start, false) == range.start
	assert snapshot.clip_offset(range.end, false) == range.end
	start := snapshot.clip_offset(if range.start == 0 { 0 } else { range.start - 1 }, false)
	end := snapshot.clip_offset(range.end + 1, true)
	all := snapshot.all_bracket_ranges(ByteRange{ start: start, end: end })
	mut result := BracketMatches{}
	for i in 0 .. all.entries.len {
		if !all.entries[i].newline_only { result.entries << all.entries[i].clone() }
	}
	return result
}

pub fn (snapshot &BufferSnapshot) enclosing_bracket_ranges(range ByteRange) BracketMatches {
	all := snapshot.bracket_ranges(range)
	mut depth := 0
	for i in 0 .. all.entries.len {
		if all.entries[i].syntax_layer_depth > depth { depth = all.entries[i].syntax_layer_depth }
	}
	mut result := BracketMatches{}
	for i in 0 .. all.entries.len {
		value := &all.entries[i]
		if value.open_range.start <= range.start && value.close_range.end >= range.end && value.syntax_layer_depth == depth {
			result.entries << value.clone()
		}
	}
	return result
}

pub fn (snapshot &BufferSnapshot) innermost_enclosing_bracket_ranges(range ByteRange, range_filter ?RangeFilter) ?RangePair {
	all := snapshot.enclosing_bracket_ranges(range)
	mut result := ?RangePair(none)
	for i in 0 .. all.entries.len {
		pair := &all.entries[i]
		if filter := range_filter {
			if !filter(pair.open_range, pair.close_range) { continue }
		}
		len := pair.close_range.end - pair.open_range.start
		if existing := result {
			if len > existing.close.end - existing.open.start { continue }
		}
		result = RangePair{ open: pair.open_range, close: pair.close_range }
	}
	return result
}
