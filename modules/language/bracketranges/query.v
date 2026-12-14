// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

struct ChunkBrackets['a] implements Owned {
	snapshot    &'a BufferSnapshot
	chunk_range ByteRange
mut:
	error_layers                     []int
	grammar_ids                      []u64
	configs                          []int
	candidates                       []BracketMatchCandidate
	delimiter_kinds_by_pattern       []KindsByPattern
	syntax_layer_depths_by_delimiter map[string]int
	bogus_patterns                   PatternSet
	incomplete_patterns              PatternSet
	syntax_opens_by_pattern          DelimiterSet
	syntax_closes_by_pattern         DelimiterSet
}

fn new_chunk_brackets['a](snapshot &'a BufferSnapshot, range ByteRange) ChunkBrackets['a] {
	mut layers := []int{}
	for i in 0 .. snapshot.data.layers.len {
		layer := &snapshot.data.layers[i]
		root := &layer.nodes[layer.root]
		if overlaps(root.range, range) && root.has_error { layers << i }
	}
	return ChunkBrackets['a]{ snapshot: snapshot, chunk_range: range, error_layers: layers }
}

fn (mut chunk ChunkBrackets['a]) grammar_index['a](index int) int {
	id := chunk.snapshot.data.grammars[index].id
	for i, existing in chunk.grammar_ids {
		if existing == id { return i }
	}
	chunk.grammar_ids << id
	chunk.configs << index
	return chunk.grammar_ids.len - 1
}

fn (mut chunk ChunkBrackets['a]) collect_queried_candidates['a]() {
	mut query_ranges := [chunk.chunk_range]
	for offset in [chunk.chunk_range.start, chunk.chunk_range.end] {
		query_ranges << ByteRange{
			start: chunk.snapshot.clip_offset(if offset == 0 { 0 } else { offset - 1 }, false)
			end:   chunk.snapshot.clip_offset(offset + 1, true)
		}
	}
	mut seen_pairs := PairSet{}
	mut close_by_open := map[string]Delimiter{}
	for query_index, range in query_ranges {
		options := if query_index == 0 {
			QueryOptions{ max_bytes_to_query: max_bytes_to_query }
		} else {
			QueryOptions{}
		}
		batch := chunk.snapshot.data.query_provider(&chunk.snapshot.data, range, options)
		mut grammar_indices := []int{}
		for index in batch.grammar_indices { grammar_indices << chunk.grammar_index(index) }
		for i in 0 .. batch.matches.len {
			value := &batch.matches[i]
			grammar := grammar_indices[value.grammar_index]
			pattern_key := PatternKey{ grammar_index: grammar, pattern_index: value.pattern_index }
			config := config_at(chunk.snapshot, chunk.configs[grammar])
			pattern := config.patterns[value.pattern_index]
			mut open := ?Capture(none)
			mut close := ?Capture(none)
			for capture in value.captures {
				if capture.index == config.open_capture_ix {
					open = capture
				} else if capture.index == config.close_capture_ix {
					close = capture
				}
			}
			open_capture := open or { continue }
			close_capture := close or { continue }
			if !pair_overlaps_chunk(open_capture.range, close_capture.range, chunk.chunk_range) {
				continue
			}
			candidate := BracketMatchCandidate{
				bracket_match:   BracketMatch{
					open_range:         open_capture.range
					close_range:        close_capture.range
					syntax_layer_depth: value.depth
					newline_only:       pattern.newline_only
				}
				pattern:         pattern_key
				rainbow_exclude: pattern.rainbow_exclude
			}
			if chunk.error_layers.len > 0 {
				mut entry_index := -1
				for j in 0 .. chunk.delimiter_kinds_by_pattern.len {
					if chunk.delimiter_kinds_by_pattern[j].pattern == pattern_key {
						entry_index = j
						break
					}
				}
				if entry_index < 0 {
					entry_index = chunk.delimiter_kinds_by_pattern.len
					chunk.delimiter_kinds_by_pattern << KindsByPattern{ pattern: pattern_key }
				}
				if open_capture.kind !in chunk.delimiter_kinds_by_pattern[entry_index].opens {
					chunk.delimiter_kinds_by_pattern[entry_index].opens << open_capture.kind
				}
				if close_capture.kind !in chunk.delimiter_kinds_by_pattern[entry_index].closes {
					chunk.delimiter_kinds_by_pattern[entry_index].closes << close_capture.kind
				}
			}
			pair := DelimiterPair{ open: candidate.open_delimiter(), close: candidate.close_delimiter() }
			if seen_pairs.has(pair) { continue }
			seen_pairs.insert(pair)
			open_key := pair.open.key()
			if open_key in close_by_open { chunk.bogus_patterns.insert(pattern_key) }
			close_by_open[open_key] = pair.close
			chunk.candidates << candidate
		}
	}
}
