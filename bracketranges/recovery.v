// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

fn (mut chunk ChunkBrackets['a]) recover_error_node_delimiters['a]() {
	kinds := chunk.unambiguous_delimiter_kinds()
	chunk.collect_error_layer_delimiters(&kinds)
	chunk.mark_incomplete_patterns(&kinds)
}

fn (chunk &ChunkBrackets['a]) unambiguous_delimiter_kinds['a]() []UnambiguousKind {
	mut result := []UnambiguousKind{}
	for i in 0 .. chunk.delimiter_kinds_by_pattern.len {
		entry := &chunk.delimiter_kinds_by_pattern[i]
		if entry.opens.len != 1 || entry.closes.len != 1 { continue }
		open := entry.opens[0]
		close := entry.closes[0]
		if open != close {
			result << UnambiguousKind{ pattern: entry.pattern, open: open, close: close }
		}
	}
	return result
}

struct NodeVisit implements Copy {
	index        int
	inside_error bool
}

fn (mut chunk ChunkBrackets['a]) collect_error_layer_delimiters['a](kinds &[]UnambiguousKind) {
	if kinds.len == 0 { return }
	for layer_index in chunk.error_layers {
		layer := &chunk.snapshot.data.layers[layer_index]
		snapshot_grammar := layer.grammar_index or { continue }
		id := chunk.snapshot.data.grammars[snapshot_grammar].id
		mut grammar_index := -1
		for i, existing in chunk.grammar_ids {
			if existing == id {
				grammar_index = i
				break
			}
		}
		if grammar_index < 0 { continue }
		mut relevant := []UnambiguousKind{}
		for kind in kinds {
			if kind.pattern.grammar_index == grammar_index { relevant << kind }
		}
		if relevant.len == 0 { continue }
		mut nodes := [NodeVisit{ index: layer.root }]
		for nodes.len > 0 {
			visit := nodes.pop()
			node := &layer.nodes[visit.index]
			range := ByteRange{ start: node.range.start, end: node.range.end }
			if range.end <= chunk.chunk_range.start || range.start >= chunk.chunk_range.end {
				continue
			}
			inside_error := visit.inside_error || node.is_error
			if !inside_error && !node.has_error { continue }
			if node.children.len == 0 {
				if !inside_error || range.start == range.end || !contains(chunk.chunk_range, range.start) {
					continue
				}
				for kind in relevant {
					delimiter := Delimiter{ start: range.start, end: range.end, pattern: kind.pattern }
					if node.kind == kind.open {
						chunk.syntax_opens_by_pattern.insert(delimiter)
					} else if node.kind == kind.close {
						chunk.syntax_closes_by_pattern.insert(delimiter)
					} else {
						continue
					}
					key := delimiter.key()
					if key !in chunk.syntax_layer_depths_by_delimiter {
						chunk.syntax_layer_depths_by_delimiter[key] = layer.depth
					}
				}
			} else {
				for child in node.children {
					nodes << NodeVisit{ index: child, inside_error: inside_error }
				}
			}
		}
	}
}

fn (mut chunk ChunkBrackets['a]) mark_incomplete_patterns['a](kinds &[]UnambiguousKind) {
	for kind in kinds {
		pattern := kind.pattern
		syntax_opens := chunk.syntax_opens_by_pattern.for_pattern(pattern)
		syntax_closes := chunk.syntax_closes_by_pattern.for_pattern(pattern)
		// Both roles must occur in ERROR leaves and have balanced counts.
		if syntax_opens.len == 0 || syntax_closes.len == 0 || syntax_opens.len != syntax_closes.len {
			continue
		}
		mut query_opens := DelimiterSet{}
		mut query_closes := DelimiterSet{}
		for i in 0 .. chunk.candidates.len {
			candidate := &chunk.candidates[i]
			if candidate.pattern != pattern { continue }
			open := candidate.open_delimiter()
			close := candidate.close_delimiter()
			if contains(chunk.chunk_range, open.start) { query_opens.insert(open) }
			if contains(chunk.chunk_range, close.start) { query_closes.insert(close) }
		}
		mut missing := false
		for open in syntax_opens {
			if !query_opens.has(open) {
				missing = true
				break
			}
		}
		if !missing {
			for close in syntax_closes {
				if !query_closes.has(close) {
					missing = true
					break
				}
			}
		}
		if missing {
			chunk.bogus_patterns.insert(pattern)
			chunk.incomplete_patterns.insert(pattern)
		}
	}
}

fn (mut chunk ChunkBrackets['a]) repair_bogus_patterns['a]() {
	if chunk.bogus_patterns.entries.len == 0 { return }
	indices := bogus_candidates(&chunk.candidates, &chunk.bogus_patterns)
	for index in indices.entries {
		candidate := &chunk.candidates[index]
		depth := candidate.bracket_match.syntax_layer_depth
		for delimiter in [candidate.open_delimiter(), candidate.close_delimiter()] {
			key := delimiter.key()
			if key !in chunk.syntax_layer_depths_by_delimiter {
				chunk.syntax_layer_depths_by_delimiter[key] = depth
			}
		}
	}
	counts := chunk.bogus_pair_counts()
	mut existing := PairSet{}
	for index in indices.entries {
		candidate := &chunk.candidates[index]
		existing.insert(DelimiterPair{ open: candidate.open_delimiter(), close: candidate.close_delimiter() })
	}
	mut valid := chunk.stack_matched_pairs(&counts, mut existing)
	chunk.trust_cross_chunk_pairs(&counts, mut valid)
	chunk.replace_bogus_pairs(valid, existing)
}

fn (chunk &ChunkBrackets['a]) bogus_pair_counts['a]() DelimiterPairCounts {
	mut counts := DelimiterPairCounts{}
	indices := bogus_candidates(&chunk.candidates, &chunk.bogus_patterns)
	for index in indices.entries {
		candidate := &chunk.candidates[index]
		open_key := candidate.open_delimiter().key()
		close_key := candidate.close_delimiter().key()
		counts.opens[open_key]++
		counts.closes[close_key]++
	}
	return counts
}

fn (chunk &ChunkBrackets['a]) is_concrete['a](delimiter Delimiter) bool {
	return delimiter.start < delimiter.end || !chunk.incomplete_patterns.has(delimiter.pattern)
}

fn (chunk &ChunkBrackets['a]) repairable_delimiters['a](delimiters []Delimiter, recovered &DelimiterSet) []Delimiter {
	mut result := []Delimiter{}
	for delimiter in delimiters {
		if contains(chunk.chunk_range, delimiter.start) && chunk.is_concrete(delimiter) {
			result << delimiter
		}
	}
	for pattern in chunk.incomplete_patterns.entries {
		result << recovered.for_pattern(pattern)
	}
	result.sort_with_compare(compare_delimiter)
	mut unique := []Delimiter{cap: result.len}
	for value in result {
		if unique.len == 0 || unique.last() != value { unique << value }
	}
	return unique
}
