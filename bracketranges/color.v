// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

fn (mut chunk ChunkBrackets['a]) deduplicate_overlapping_patterns['a]() {
	mut seen := []RangePair{}
	mut kept := []BracketMatchCandidate{}
	for i in 0 .. chunk.candidates.len {
		candidate := &chunk.candidates[i]
		ranges := RangePair{ open: candidate.bracket_match.open_range, close: candidate.bracket_match.close_range }
		if ranges in seen { continue }
		seen << ranges
		kept << candidate.clone()
	}
	chunk.candidates = kept
}

struct ColorPair implements Copy {
	open  ByteRange
	close ByteRange
	index int
}

fn compare_color_pair(a &ColorPair, b &ColorPair) int {
	if a.close.end != b.close.end { return if a.close.end < b.close.end { -1 } else { 1 } }
	// Explicit sequence indices preserve Rust's stable ordering for equal closes.
	return if a.index < b.index {
		-1
	} else if a.index > b.index {
		1
	} else {
		0
	}
}

struct OpenOrder implements Copy {
	open  ByteRange
	index int
}

fn compare_open_order(a &OpenOrder, b &OpenOrder) int {
	first := compare_range(&a.open, &b.open)
	return if first != 0 {
		first
	} else if a.index < b.index {
		-1
	} else if a.index > b.index {
		1
	} else {
		0
	}
}

fn (chunk ChunkBrackets['a]) into_colorized_matches['a]() BracketMatches {
	mut opens := []ByteRange{}
	mut color_pairs := []ColorPair{}
	mut all := BracketMatches{}
	mut order := []OpenOrder{}
	for i in 0 .. chunk.candidates.len {
		candidate := &chunk.candidates[i]
		value := &candidate.bracket_match
		should_color := !candidate.rainbow_exclude
			&& (value.open_range.end - value.open_range.start == 1 || value.close_range.end - value.close_range.start == 1)
		if should_color {
			opens << value.open_range
			color_pairs << ColorPair{ open: value.open_range, close: value.close_range, index: i }
		}
		order << OpenOrder{ open: value.open_range, index: i }
		all.entries << value.clone()
	}
	opens.sort_with_compare(compare_range)
	mut unique_opens := []ByteRange{}
	for open in opens {
		if unique_opens.len == 0 || unique_opens.last() != open { unique_opens << open }
	}
	color_pairs.sort_with_compare(compare_color_pair)
	mut stack := []ByteRange{}
	mut open_index := 0
	for pair in color_pairs {
		for open_index < unique_opens.len && unique_opens[open_index].start < pair.close.start {
			stack << unique_opens[open_index]
			open_index++
		}
		if stack.len > 0 && stack.last() == pair.open {
			all.entries[pair.index].color_index = stack.len - 1
			stack.pop()
		}
	}
	order.sort_with_compare(compare_open_order)
	mut result := BracketMatches{}
	for position in order { result.entries << all.entries[position.index].clone() }
	drop_owned(chunk)
	return result
}
