// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/fuzzy/src/matcher.rs.
module fuzzymatcher

import sync.arc

const base_distance_penalty = 0.6
const additional_distance_penalty = 0.05
const min_distance_penalty = 0.2

pub struct CharBag {
pub:
	bits u64
}

pub fn char_bag(chars &[]rune) CharBag {
	mut bits := u64(0)
	for raw in chars {
		c := simple_lowercase(*raw)
		if c >= `a` && c <= `z` {
			shift := u32(c - `a`) * 2
			bits |= ((((bits >> shift) << 1) | 1) & 3) << shift
		} else if c >= `0` && c <= `9` {
			bits |= u64(1) << (u32(c - `0`) + 52)
		} else if c == `-` {
			bits |= u64(1) << 62
		}
	}
	return CharBag{bits}
}

pub fn (bag CharBag) is_superset(other CharBag) bool { return bag.bits & other.bits == other.bits }

fn lower_chars(chars &[]rune) []rune {
	mut lower := []rune{cap: chars.len}
	for c in chars { lower << simple_lowercase(*c) }
	return lower
}

fn rune_bytes(c rune) int {
	return if c < 0x80 {
		1
	} else if c < 0x800 {
		2
	} else if c < 0x10000 {
		3
	} else {
		4
	}
}

pub struct StringCandidate {
pub:
	id   int
	text string
	bag  CharBag
}

pub fn string_candidate(id int, text string) StringCandidate {
	chars := text.runes()
	defer { drop_owned(chars) }
	return StringCandidate{ id: id, text: text, bag: char_bag(&chars) }
}

pub fn (candidate &StringCandidate) has_chars(bag CharBag) bool {
	return candidate.bag.is_superset(bag)
}

pub fn (candidate &StringCandidate) candidate_chars() []rune { return candidate.text.runes() }

struct ScoreCell {
mut:
	known bool
	value f64
}

pub struct Matcher implements Drop {
	query           []rune
	lowercase_query []rune
	query_char_bag  CharBag
	smart_case      bool
	penalize_length bool
mut:
	min_score            f64
	match_positions      []int
	last_positions       []int
	score_matrix         []ScoreCell
	best_position_matrix []int
}

fn (mut matcher Matcher) drop() {
	unsafe {
		matcher.query.free()
		matcher.lowercase_query.free()
		matcher.match_positions.free()
		matcher.last_positions.free()
		matcher.score_matrix.free()
		matcher.best_position_matrix.free()
	}
}

pub fn new(query &[]rune, lowercase_query &[]rune, bag CharBag, smart_case bool, penalize_length bool) Matcher {
	return Matcher{
		query:           query.clone()
		lowercase_query: lowercase_query.clone()
		query_char_bag:  bag
		smart_case:      smart_case
		penalize_length: penalize_length
		last_positions:  []int{len: lowercase_query.len}
		match_positions: []int{len: query.len}
	}
}

pub fn from_query(query &string, smart_case bool, penalize_length bool) Matcher {
	chars := query.runes()
	defer { drop_owned(chars) }
	lower := lower_chars(&chars)
	defer { drop_owned(lower) }
	return new(&chars, &lower, char_bag(&lower), smart_case, penalize_length)
}

// Generic C supplies the two source MatchCandidate methods. The callback borrows
// candidate and position data synchronously; a result must retain/copy what it owns.
pub fn (mut matcher Matcher) match_candidates[C, R](prefix &[]rune, lowercase_prefix &[]rune,
	candidates &[]C, mut results []R, cancel_flag &arc.Atomic[bool], build_match fn (&C, f64, &[]int) R) {
	mut candidate_chars := []rune{}
	defer { drop_owned(candidate_chars) }
	mut lowercase_candidate_chars := []rune{}
	defer { drop_owned(lowercase_candidate_chars) }
	for candidate in candidates {
		if !candidate.has_chars(matcher.query_char_bag) { continue }
		if cancel_flag.load() { break }
		candidate_chars.clear()
		lowercase_candidate_chars.clear()
		chars := candidate.candidate_chars()
		defer { drop_owned(chars) }
		for c in chars {
			candidate_chars << c
			lowercase_candidate_chars << simple_lowercase(c)
		}
		if !matcher.find_last_positions(lowercase_prefix, &lowercase_candidate_chars) { continue }
		matrix_len := matcher.query.len * (lowercase_prefix.len + lowercase_candidate_chars.len)
		matcher.score_matrix = []ScoreCell{len: matrix_len}
		matcher.best_position_matrix = []int{len: matrix_len}
		score := matcher.score_match(&candidate_chars, &lowercase_candidate_chars, prefix, lowercase_prefix)
		if score > 0.0 { results << build_match(candidate, score, &matcher.match_positions) }
	}
}

fn (mut matcher Matcher) find_last_positions(prefix &[]rune, candidate &[]rune) bool {
	mut prefix_end := prefix.len
	mut candidate_end := candidate.len
	mut i := matcher.lowercase_query.len
	for i > 0 {
		i--
		c := matcher.lowercase_query[i]
		mut found := false
		for candidate_end > 0 {
			candidate_end--
			if candidate[candidate_end] == c {
				matcher.last_positions[i] = candidate_end + prefix_end
				found = true
				break
			}
		}
		if found { continue }
		for prefix_end > 0 {
			prefix_end--
			if prefix[prefix_end] == c {
				matcher.last_positions[i] = prefix_end
				found = true
				break
			}
		}
		if !found { return false }
	}
	return true
}

fn character_at(prefix &[]rune, path &[]rune, index int) rune {
	return if index < prefix.len { prefix[index] } else { path[index - prefix.len] }
}

fn (mut matcher Matcher) score_match(path &[]rune, lower &[]rune, prefix &[]rune, lowercase_prefix &[]rune) f64 {
	score := matcher.recursive_score_match(path, lower, prefix, lowercase_prefix, 0, 0, f64(matcher.query.len)) * f64(matcher.query.len)
	if score <= 0.0 { return 0.0 }
	path_len := prefix.len + path.len
	mut current_start := 0
	mut byte_index := 0
	mut char_index := 0
	for i in 0 .. matcher.query.len {
		match_index := matcher.best_position_matrix[i * path_len + current_start]
		for char_index < match_index {
			byte_index += rune_bytes(character_at(prefix, path, char_index))
			char_index++
		}
		matcher.match_positions[i] = byte_index
		byte_index += rune_bytes(character_at(prefix, path, match_index))
		current_start = match_index + 1
		char_index = match_index + 1
	}
	return score
}

fn (mut matcher Matcher) recursive_score_match(path &[]rune, lower &[]rune, prefix &[]rune, lowercase_prefix &[]rune,
	query_index int, path_index int, current_score f64) f64 {
	if query_index == matcher.query.len { return 1.0 }
	limit := matcher.last_positions[query_index]
	max_valid_index := if prefix.len + lower.len > 0 { prefix.len + lower.len - 1 } else { 0 }
	safe_limit := if limit < max_valid_index { limit } else { max_valid_index }
	if path_index > safe_limit { return 0.0 }
	path_len := prefix.len + path.len
	memo := matcher.score_matrix[query_index * path_len + path_index]
	if memo.known { return memo.value }
	mut score := 0.0
	mut best_position := 0
	query_char := matcher.lowercase_query[query_index]
	mut last_slash := 0
	for j in path_index .. safe_limit + 1 {
		mut path_char := rune(0)
		if j < prefix.len {
			path_char = lowercase_prefix[j]
		} else {
			index := j - prefix.len
			if index >= lower.len { continue }
			path_char = lower[index]
		}
		is_path_sep := path_char == `/`
		if query_index == 0 && is_path_sep { last_slash = j }
		if query_char != path_char && !(is_path_sep && query_char == `_`) { continue }
		current := character_at(prefix, path, j)
		mut char_score := 1.0
		if j > path_index {
			last := character_at(prefix, path, j - 1)
			if last == `/` {
				char_score = 0.9
			} else if last == `-` || last == `_` || last == ` ` || is_numeric(last) || (is_lowercase(last) && is_uppercase(current)) {
				char_score = 0.8
			} else if last == `.` {
				char_score = 0.7
			} else if query_index == 0 {
				char_score = base_distance_penalty
			} else {
				distance := base_distance_penalty - f64(j - path_index - 1) * additional_distance_penalty
				char_score = if distance > min_distance_penalty {
					distance
				} else {
					min_distance_penalty
				}
			}
		}
		if (matcher.smart_case || current == `/`) && matcher.query[query_index] != current {
			char_score *= 0.001
		}
		mut multiplier := char_score
		if matcher.penalize_length && query_index == 0 {
			multiplier /= f64(prefix.len + path.len - last_slash)
		}
		mut next_score := 1.0
		if matcher.min_score > 0.0 {
			next_score = current_score * multiplier
			if next_score < matcher.min_score {
				if score == 0.0 { score = 1e-18 }
				continue
			}
		}
		new_score := matcher.recursive_score_match(path, lower, prefix, lowercase_prefix, query_index + 1, j + 1, next_score) * multiplier
		if new_score > score {
			score = new_score
			best_position = j
			if new_score == 1.0 { break }
		}
	}
	if best_position != 0 {
		matcher.best_position_matrix[query_index * path_len + path_index] = best_position
	}
	matcher.score_matrix[query_index * path_len + path_index] = ScoreCell{true, score}
	return score
}
