// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

struct OpenStack implements Owned {
	pattern PatternKey
mut:
	opens []Delimiter
}

fn (mut chunk ChunkBrackets['a]) stack_matched_pairs['a](counts &DelimiterPairCounts, mut existing PairSet) PairSet {
	indices := bogus_candidates(&chunk.candidates, &chunk.bogus_patterns)
	mut open_lengths := map[string]int{}
	mut opens := []Delimiter{}
	mut closes := []Delimiter{}
	mut cross_chunk_closes := DelimiterSet{}
	for index in indices.entries {
		candidate := &chunk.candidates[index]
		open := candidate.open_delimiter()
		close := candidate.close_delimiter()
		open_lengths[close.key()] = open.end - open.start
		opens << open
		closes << close
		if !contains(chunk.chunk_range, open.start) && counts.uniquely_paired(open, close) {
			cross_chunk_closes.insert(close)
		}
	}
	sorted_opens := chunk.repairable_delimiters(opens, &chunk.syntax_opens_by_pattern)
	unique_closes := chunk.repairable_delimiters(closes, &chunk.syntax_closes_by_pattern)
	mut valid := PairSet{}
	mut stacks := []OpenStack{}
	mut open_index := 0
	for close in unique_closes {
		for open_index < sorted_opens.len && sorted_opens[open_index].start < close.start {
			open := sorted_opens[open_index]
			mut stack_index := -1
			for i in 0 .. stacks.len {
				if stacks[i].pattern == open.pattern {
					stack_index = i
					break
				}
			}
			if stack_index < 0 {
				stack_index = stacks.len
				stacks << OpenStack{ pattern: open.pattern }
			}
			stacks[stack_index].opens << open
			open_index++
		}
		mut matched := false
		for i in 0 .. stacks.len {
			if stacks[i].pattern == close.pattern && stacks[i].opens.len > 0 {
				open := stacks[i].opens.pop()
				valid.insert(DelimiterPair{ open: open, close: close })
				matched = true
				break
			}
		}
		if matched || cross_chunk_closes.has(close) { continue }
		open_len := open_lengths[close.key()] or { continue }
		if close.start < open_len { continue }
		inferred := Delimiter{ start: close.start - open_len, end: close.start, pattern: close.pattern }
		pair := DelimiterPair{ open: inferred, close: close }
		valid.insert(pair)
		existing.insert(pair)
		depth := chunk.syntax_layer_depths_by_delimiter[close.key()]
		key := inferred.key()
		if key !in chunk.syntax_layer_depths_by_delimiter {
			chunk.syntax_layer_depths_by_delimiter[key] = depth
		}
		config := config_at(chunk.snapshot, chunk.configs[close.pattern.grammar_index])
		pattern := config.patterns[close.pattern.pattern_index]
		chunk.candidates << BracketMatchCandidate{
			bracket_match:   BracketMatch{
				open_range:         ByteRange{ start: inferred.start, end: inferred.end }
				close_range:        ByteRange{ start: close.start, end: close.end }
				newline_only:       pattern.newline_only
				syntax_layer_depth: depth
			}
			pattern:         close.pattern
			rainbow_exclude: pattern.rainbow_exclude
		}
	}
	return valid
}

fn (chunk &ChunkBrackets['a]) trust_cross_chunk_pairs['a](counts &DelimiterPairCounts, mut valid PairSet) {
	mut matched_opens := DelimiterSet{}
	mut matched_closes := DelimiterSet{}
	for pair in valid.entries {
		matched_opens.insert(pair.open)
		matched_closes.insert(pair.close)
	}
	indices := bogus_candidates(&chunk.candidates, &chunk.bogus_patterns)
	for index in indices.entries {
		candidate := &chunk.candidates[index]
		open := candidate.open_delimiter()
		close := candidate.close_delimiter()
		open_inside := contains(chunk.chunk_range, open.start)
		close_inside := contains(chunk.chunk_range, close.start)
		crosses := !open_inside || !close_inside
		unmatched := (!open_inside || !matched_opens.has(open)) && (!close_inside || !matched_closes.has(close))
		if crosses && unmatched && counts.uniquely_paired(open, close) && chunk.is_concrete(open) && chunk.is_concrete(close) {
			valid.insert(DelimiterPair{ open: open, close: close })
		}
	}
}

fn (mut chunk ChunkBrackets['a]) replace_bogus_pairs['a](valid PairSet, existing PairSet) {
	mut repaired := []DelimiterPair{}
	for pair in valid.entries {
		if !existing.has(pair) { repaired << pair }
	}
	repaired.sort_with_compare(compare_pair)
	for pair in repaired {
		open := pair.open
		close := pair.close
		config := config_at(chunk.snapshot, chunk.configs[open.pattern.grammar_index])
		pattern := config.patterns[open.pattern.pattern_index]
		depth := chunk.syntax_layer_depths_by_delimiter[open.key()] or {
			chunk.syntax_layer_depths_by_delimiter[close.key()]
		}
		chunk.candidates << BracketMatchCandidate{
			bracket_match:   BracketMatch{
				open_range:         ByteRange{ start: open.start, end: open.end }
				close_range:        ByteRange{ start: close.start, end: close.end }
				newline_only:       pattern.newline_only
				syntax_layer_depth: depth
			}
			pattern:         open.pattern
			rainbow_exclude: pattern.rainbow_exclude
		}
	}
	mut kept := []BracketMatchCandidate{}
	for i in 0 .. chunk.candidates.len {
		candidate := &chunk.candidates[i]
		if !chunk.bogus_patterns.has(candidate.pattern) || valid.has(DelimiterPair{
			open:  candidate.open_delimiter()
			close: candidate.close_delimiter()
		}) {
			kept << candidate.clone()
		}
	}
	chunk.candidates = kept
}
