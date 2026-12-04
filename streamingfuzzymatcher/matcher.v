// SPDX-License-Identifier: GPL-3.0-or-later
module streamingfuzzymatcher

import math

const replacement_cost = u32(1)
const insertion_cost = u32(3)
const deletion_cost = u32(10)
// Two matches prove ambiguity; exact byte-identical matches cannot be ranked.
const max_exact_matches = 2

pub struct ByteRange {
pub mut:
	start int
	end   int
}

pub struct LinePair {
pub:
	query_row  u32
	buffer_row u32
}

// Matched byte range and zero-based query/buffer alignment pairs.
pub struct SearchMatch implements IClone {
pub mut:
	range      ByteRange
	line_pairs []LinePair
}

pub enum MatchKind {
	exact
	fuzzy
}

pub struct SearchMatches {
pub:
	kind    MatchKind
	matches []SearchMatch
}

// Incrementally processes query chunks and returns the best current match.
pub struct StreamingFuzzyMatcher implements Owned {
mut:
	snapshot        TextBufferSnapshot
	query_lines     []string
	line_hint       ?u32
	incomplete_line string
	raw_query       string
	matches         []SearchMatch
	matrix          SearchMatrix
	// Cached on the first fuzzy pass, which early exact-only queries bypass.
	buffer_lines       BufferLines
	buffer_lines_ready bool
}

pub fn new_matcher(snapshot TextBufferSnapshot) StreamingFuzzyMatcher {
	cols := int(snapshot.max_point().row) + 2
	return StreamingFuzzyMatcher{ snapshot: snapshot, matrix: new_search_matrix(cols) }
}

// Return independently owned query lines. The current ownership compiler accepts
// mutation while a returned array borrow is live; a snapshot preserves safe
// access when later chunks extend the matcher without exposing a stale header.
pub fn (matcher &StreamingFuzzyMatcher) query_lines() []string {
	mut result := []string{cap: matcher.query_lines.len}
	for i in 0 .. matcher.query_lines.len {
		result << matcher.query_lines[i].clone()
	}
	return result
}

// Complete lines advance the fuzzy matrix; partial lines remain buffered.
pub fn (mut matcher StreamingFuzzyMatcher) push(chunk &string, line_hint ?u32) ?ByteRange {
	matcher.raw_query += *chunk
	matcher.incomplete_line += *chunk
	matcher.line_hint = line_hint
	mut last_newline := -1
	for i in 0 .. matcher.incomplete_line.len {
		if matcher.incomplete_line[i] == u8(10) { last_newline = i }
	}
	if last_newline >= 0 {
		complete := matcher.incomplete_line[..last_newline + 1].clone()
		matcher.query_lines << split_complete_lines(&complete)
		matcher.incomplete_line = matcher.incomplete_line[last_newline + 1..].clone()
		matcher.matches = matcher.resolve_location_fuzzy()
	}
	if best := matcher.select_best_match() { return best }
	if matcher.matches.len > 0 { return matcher.matches[0].range }
	return none
}

// Exact ranges take precedence; otherwise process the final incomplete line.
pub fn (mut matcher StreamingFuzzyMatcher) finish() SearchMatches {
	exact_ranges := find_exact_matches(&matcher.snapshot, &matcher.raw_query)
	if exact_ranges.len > 0 {
		if matcher.incomplete_line.len > 0 {
			matcher.query_lines << matcher.incomplete_line.clone()
			matcher.incomplete_line = ''
		}
		mut matches := []SearchMatch{}
		for range in exact_ranges {
			start_row := matcher.snapshot.offset_to_point(range.start).row
			mut pairs := []LinePair{}
			for row in 0 .. matcher.query_lines.len {
				pairs << LinePair{ query_row: u32(row), buffer_row: start_row + u32(row) }
			}
			matches << SearchMatch{ range: range, line_pairs: pairs }
		}
		return SearchMatches{ kind: .exact, matches: matches }
	}
	if matcher.incomplete_line.len > 0 {
		if matcher.matches.len == 1 {
			end := matcher.matches[0].range.end
			if end < matcher.snapshot.text.len && matcher.snapshot.contains_str_at(end + 1, &matcher.incomplete_line) {
				matcher.matches[0].range.end += 1 + matcher.incomplete_line.len
				extended_row := matcher.snapshot.offset_to_point(matcher.matches[0].range.end).row
				// Keep query lines and alignment pairs in sync with the extended range.
				matcher.query_lines << matcher.incomplete_line.clone()
				matcher.incomplete_line = ''
				matcher.matches[0].line_pairs << LinePair{ query_row: u32(matcher.query_lines.len - 1), buffer_row: extended_row }
				return SearchMatches{ kind: .fuzzy, matches: clone_matches(&matcher.matches) }
			}
		}
		matcher.query_lines << matcher.incomplete_line.clone()
		matcher.incomplete_line = ''
		matcher.matches = matcher.resolve_location_fuzzy()
	}
	return SearchMatches{ kind: .fuzzy, matches: clone_matches(&matcher.matches) }
}

pub fn (mut matcher StreamingFuzzyMatcher) refresh(snapshot TextBufferSnapshot) {
	if matcher.snapshot.version == snapshot.version { return }
	query := matcher.raw_query.clone()
	hint := matcher.line_hint
	matcher = new_matcher(snapshot)
	_ = matcher.push(&query, hint)
}

fn (mut matcher StreamingFuzzyMatcher) resolve_location_fuzzy() []SearchMatch {
	new_count := matcher.query_lines.len
	old_count := if matcher.matrix.rows > 0 { matcher.matrix.rows - 1 } else { 0 }
	if new_count == old_count { return []SearchMatch{} }
	matcher.matrix.resize_rows(new_count + 1)
	if !matcher.buffer_lines_ready {
		matcher.buffer_lines = new_buffer_lines(&matcher.snapshot)
		matcher.buffer_lines_ready = true
	}
	// Process only the newly completed query lines.
	for row in old_count .. new_count {
		trimmed := trim_unicode_space(&matcher.query_lines[row])
		mut query_line := new_query_line(&trimmed)
		matcher.matrix.set(row + 1, 0, new_search_state(u32(row + 1) * deletion_cost, .up))
		mut lines := matcher.buffer_lines.iter()
		mut col := 0
		for {
			buffer_line := lines.next() or { break }
			up := new_search_state(saturating_add(matcher.matrix.get(row, col + 1).cost, deletion_cost), .up)
			left := new_search_state(saturating_add(matcher.matrix.get(row + 1, col).cost, insertion_cost), .left)
			base := matcher.matrix.get(row, col).cost
			cost := if *query_line.text == *buffer_line {
				base
			} else if query_line.fuzzy_eq(buffer_line) {
				base + replacement_cost
			} else {
				saturating_add(base, deletion_cost + insertion_cost)
			}
			diagonal := new_search_state(cost, .diagonal)
			matcher.matrix.set(row + 1, col + 1, min_state(min_state(up, left), diagonal))
			col++
		}
	}
	// Gather every ending row with the minimum cost.
	buffer_count := int(matcher.snapshot.max_point().row) + 1
	mut best_cost := ~u32(0)
	mut best_ends := []u32{}
	for col in 1 .. buffer_count + 1 {
		cost := matcher.matrix.get(new_count, col).cost
		if cost < best_cost {
			best_cost = cost
			best_ends.clear()
			best_ends << u32(col)
		} else if cost == best_cost {
			best_ends << u32(col)
		}
	}
	// Backtrack alignment pairs and reject candidates below the 80% line ratio.
	mut matches := []SearchMatch{}
	for end_row in best_ends {
		mut pairs := []LinePair{}
		mut query_row := new_count
		mut start_row := end_row
		for query_row > 0 && start_row > 0 {
			current := matcher.matrix.get(query_row, int(start_row))
			match current.direction {
				.diagonal {
					query_row--
					start_row--
					pairs << LinePair{ query_row: u32(query_row), buffer_row: start_row }
				}
				.up { query_row-- }
				.left { start_row-- }
			}
		}
		pairs.reverse_in_place()
		matched_count := end_row - start_row
		denominator := if int(matched_count) > new_count { int(matched_count) } else { new_count }
		if f32(pairs.len) / f32(denominator) >= f32(0.8) {
			start := matcher.snapshot.point_to_offset(Point{ row: start_row })
			end := matcher.snapshot.point_to_offset(Point{ row: end_row - 1, column: matcher.snapshot.line_len(end_row - 1) })
			matches << SearchMatch{ range: ByteRange{ start: start, end: end }, line_pairs: pairs }
		}
	}
	return matches
}

// Prefer an unambiguous result, or the nearest hint within 200 rows.
pub fn (matcher &StreamingFuzzyMatcher) select_best_match() ?ByteRange {
	if matcher.matches.len == 0 { return none }
	if matcher.matches.len == 1 { return matcher.matches[0].range }
	hint := matcher.line_hint or { return none }
	mut best := ?ByteRange(none)
	mut best_distance := ~u32(0)
	for i in 0 .. matcher.matches.len {
		start := matcher.snapshot.offset_to_point(matcher.matches[i].range.start).row
		distance := if start > hint { start - hint } else { hint - start }
		if distance <= 200 && distance < best_distance {
			best_distance = distance
			best = matcher.matches[i].range
		}
	}
	return best
}

// KMP detects overlapping ambiguity without allocating a contiguous search copy.
fn find_exact_matches(snapshot &TextBufferSnapshot, query &string) []ByteRange {
	mut matches := []ByteRange{}
	if query.len == 0 { return matches }
	trailing_len := if query.ends_with('\r\n') {
		2
	} else if query.ends_with('\n') {
		1
	} else {
		0
	}
	mut prefixes := []int{len: query.len}
	mut prefix := 0
	for i in 1 .. query.len {
		for prefix > 0 && (*query)[i] != (*query)[prefix] { prefix = prefixes[prefix - 1] }
		if (*query)[i] == (*query)[prefix] {
			prefix++
			prefixes[i] = prefix
		}
	}
	mut matched := 0
	for offset in 0 .. snapshot.text.len {
		byte := snapshot.text[offset]
		for matched > 0 && byte != (*query)[matched] { matched = prefixes[matched - 1] }
		if byte == (*query)[matched] { matched++ }
		if matched == query.len {
			raw_end := offset + 1
			matches << ByteRange{ start: raw_end - query.len, end: raw_end - trailing_len }
			if matches.len == max_exact_matches { break }
			matched = prefixes[matched - 1]
		}
	}
	return matches
}

// Trimmed buffer lines share one owned string, prepared only once per snapshot.
struct BufferLines {
	text      string
	line_ends []int
}

fn new_buffer_lines(snapshot &TextBufferSnapshot) BufferLines {
	mut text := ''
	mut ends := []int{}
	mut start := 0
	for i in 0 .. snapshot.text.len + 1 {
		if i == snapshot.text.len || snapshot.text[i] == u8(10) {
			line := snapshot.text[start..i].clone()
			text += trim_unicode_space(&line)
			ends << text.len
			start = i + 1
		}
	}
	return BufferLines{ text: text, line_ends: ends }
}

struct BufferLineIterator['a] {
	source &'a BufferLines
mut:
	index int
	start int
}

fn (lines &'a BufferLines) iter['a]() BufferLineIterator['a] {
	return BufferLineIterator['a]{ source: lines }
}

fn (mut iter BufferLineIterator['a]) next['a]() ?&'a string {
	if iter.index == iter.source.line_ends.len { return none }
	end := iter.source.line_ends[iter.index]
	start := iter.start
	iter.start = end
	iter.index++
	return &iter.source.text[start..end]
}

// A query line borrows its trimmed text while owning its bit-vector workspace.
struct QueryLine['a] {
	text       &'a string
	word_count int
mut:
	byte_positions  []u64
	vertical_deltas []VerticalDelta
}

struct VerticalDelta {
mut:
	positive u64
	negative u64
}

fn new_query_line['a](text &'a string) QueryLine['a] {
	word_count := (text.len + 63) / 64
	mut positions := []u64{}
	if ascii_only(text) {
		positions = []u64{len: 128 * word_count}
		for index in 0 .. text.len {
			positions[int((*text)[index]) * word_count + index / 64] |= u64(1) << u32(index % 64)
		}
	}
	return QueryLine['a]{ text: text, word_count: word_count, byte_positions: positions }
}

fn (mut query QueryLine['a]) fuzzy_eq['a](other &string) bool {
	max_len := if query.text.len > other.len { query.text.len } else { other.len }
	min_distance := if query.text.len > other.len {
		query.text.len - other.len
	} else {
		other.len - query.text.len
	}
	if max_len > 0 && 1.0 - f64(min_distance) / f64(max_len) < 0.8 { return false }
	if query.byte_positions.len == 0 || !ascii_only(other) {
		return normalized_levenshtein(query.text, other) >= 0.8
	}
	// Round up the bound: 1 - 0.8 is not exactly representable in binary.
	max_distance := int(math.ceil((1.0 - 0.8) * f64(max_len)))
	distance := query.levenshtein(other, max_distance)
	return 1.0 - f64(distance) / f64(max_len) >= 0.8
}

// Myers/Hyyrö block bit-vector distance, with a lower-bound early exit.
fn (mut query QueryLine['a]) levenshtein['a](other &string, max_distance int) int {
	last_row := u64(1) << u32((query.text.len - 1) % 64)
	query.vertical_deltas = []VerticalDelta{len: query.word_count, init: VerticalDelta{ positive: ~u64(0) }}
	mut distance := query.text.len
	for index in 0 .. other.len {
		remaining := other.len - index
		lower_bound := if distance > remaining { distance - remaining } else { 0 }
		if lower_bound > max_distance { return lower_bound }
		mut positive_carry := u64(1)
		mut negative_carry := u64(0)
		for word in 0 .. query.word_count {
			positive := query.vertical_deltas[word].positive
			negative := query.vertical_deltas[word].negative
			matches := query.byte_positions[int((*other)[index]) * query.word_count + word] | negative_carry
			diagonal_zero := (((matches & positive) + positive) ^ positive) | matches | negative
			horizontal_positive := negative | ~(diagonal_zero | positive)
			horizontal_negative := diagonal_zero & positive
			if word + 1 == query.word_count {
				if horizontal_positive & last_row != 0 { distance++ }
				if horizontal_negative & last_row != 0 { distance-- }
			}
			shifted_positive := (horizontal_positive << 1) | positive_carry
			shifted_negative := (horizontal_negative << 1) | negative_carry
			positive_carry = horizontal_positive >> 63
			negative_carry = horizontal_negative >> 63
			query.vertical_deltas[word].positive = shifted_negative | ~(diagonal_zero | shifted_positive)
			query.vertical_deltas[word].negative = shifted_positive & diagonal_zero
		}
	}
	return distance
}

enum SearchDirection {
	up
	left
	diagonal
}

struct SearchState {
	cost      u32
	direction SearchDirection
}

fn new_search_state(cost u32, direction SearchDirection) SearchState {
	return SearchState{ cost: cost, direction: direction }
}

fn min_state(a SearchState, b SearchState) SearchState {
	return if a.cost < b.cost || (a.cost == b.cost && int(a.direction) <= int(b.direction)) {
		a
	} else {
		b
	}
}

struct SearchMatrix {
	cols int
mut:
	rows int
	data []SearchState
}

fn new_search_matrix(cols int) SearchMatrix { return SearchMatrix{ cols: cols } }

fn (mut matrix SearchMatrix) resize_rows(rows int) {
	assert rows > matrix.rows
	matrix.rows = rows
	for matrix.data.len < rows * matrix.cols { matrix.data << new_search_state(0, .diagonal) }
}

fn (matrix &SearchMatrix) get(row int, col int) SearchState {
	assert row < matrix.rows && col < matrix.cols
	return matrix.data[row * matrix.cols + col]
}

fn (mut matrix SearchMatrix) set(row int, col int, state SearchState) {
	assert row < matrix.rows && col < matrix.cols
	matrix.data[row * matrix.cols + col] = state
}

fn saturating_add(a u32, b u32) u32 {
	return if a > ~u32(0) - b { ~u32(0) } else { a + b }
}

fn clone_matches(matches &[]SearchMatch) []SearchMatch {
	mut out := []SearchMatch{cap: matches.len}
	for i in 0 .. matches.len { out << matches[i].clone() }
	return out
}

fn split_complete_lines(text &string) []string {
	mut lines := []string{}
	mut start := 0
	for i in 0 .. text.len {
		if (*text)[i] == u8(10) {
			end := if i > start && (*text)[i - 1] == u8(13) { i - 1 } else { i }
			lines << (*text)[start..end].clone()
			start = i + 1
		}
	}
	return lines
}

fn ascii_only(text &string) bool {
	for i in 0 .. text.len { if (*text)[i] >= 128 { return false } }
	return true
}

fn normalized_levenshtein(a &string, b &string) f64 {
	left := a.runes()
	right := b.runes()
	max_len := if left.len > right.len { left.len } else { right.len }
	if max_len == 0 { return 1.0 }
	mut previous := []int{len: left.len + 1, init: index}
	mut current := []int{len: left.len + 1}
	for j in 0 .. right.len {
		current[0] = j + 1
		for i in 1 .. left.len + 1 {
			insertion := previous[i] + 1
			deletion := current[i - 1] + 1
			substitution := previous[i - 1] + if left[i - 1] == right[j] { 0 } else { 1 }
			current[i] = int_min(int_min(insertion, deletion), substitution)
		}
		for i in 0 .. previous.len { previous[i] = current[i] }
	}
	return 1.0 - f64(previous[left.len]) / f64(max_len)
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn trim_unicode_space(text &string) string {
	chars := text.runes()
	mut start := 0
	mut end := chars.len
	for start < end && unicode_space(chars[start]) { start++ }
	for end > start && unicode_space(chars[end - 1]) { end-- }
	return chars[start..end].string()
}

fn unicode_space(ch rune) bool {
	return ch == 0x20 || (ch >= 0x09 && ch <= 0x0d) || ch == 0x85 || ch == 0xa0
		|| ch == 0x1680 || (ch >= 0x2000 && ch <= 0x200a) || ch == 0x2028
		|| ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000
}
