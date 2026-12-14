// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed 1.31.0's crates/fuzzy_nucleo: string and
// path matching on nucleo-matcher, as the command palette, file finder, tab
// switcher and outline rank their items.
module fuzzynucleo

import modules.search.fuzzymatcher
import math
import modules.search.nucleomatcher

// Case is how a query's capitals count. Matching always ignores case, as
// nucleo's Smart case matching would reject `Editor: Backspace` for the
// action `editor: backspace`. Smart case instead downranks candidates whose
// matched characters differ in case from a query that has capitals.
pub enum Case {
	smart
	ignore
}

// length_penalty is what each byte of a candidate costs its score.
pub const length_penalty = 0.01
const smart_case_penalty_per_mismatch = 0.9
const tail_reward_scale = 1.5

// Query is a parsed query: nucleo's pattern over its whitespace-separated
// words, the query's characters when smart case charges for mismatches,
// and its character bag for the prefilter.
struct Query {
mut:
	pattern     nucleomatcher.Pattern
	query_chars []rune
	bag         fuzzymatcher.CharBag
}

// build_query is none for a query of only whitespace.
fn build_query(query &string, case Case) ?Query {
	if query.trim_space().len == 0 { return none }
	words := query.fields()
	normalized := words.join(' ')
	mut chars := []rune{}
	runes := query.runes()
	wants_penalty := case == .smart && runes.any(it != it.to_lower())
	if wants_penalty {
		for character in runes {
			if character !in [` `, `\t`, `\n`, `\r`] { chars << character }
		}
	}
	return Query{
		pattern: nucleomatcher.Pattern.new(&normalized, .ignore, .smart, .fuzzy)
		query_chars: chars
		bag: fuzzymatcher.char_bag(&runes)
	}
}

// count_case_mismatches counts the matched characters whose case differs
// from the query's character they matched, when the indices align with
// the query's characters one to one.
fn count_case_mismatches(query_chars &[]rune, matched &[]u32, candidate &[]rune) int {
	if query_chars.len == 0 || query_chars.len != matched.len { return 0 }
	mut mismatches := 0
	for index in 0 .. query_chars.len {
		position := int(matched[index])
		if position >= candidate.len { continue }
		have := candidate[position]
		want := query_chars[index]
		if have != want && have < 0x80 && want < 0x80 && ascii_lower(have) == ascii_lower(want) {
			mismatches++
		}
	}
	return mismatches
}

fn ascii_lower(character rune) rune {
	return if character >= `A` && character <= `Z` { character + 32 } else { character }
}

fn case_penalty(mismatches int) f64 {
	return if mismatches == 0 { 1.0 } else { math.pow(smart_case_penalty_per_mismatch, f64(mismatches)) }
}

// sorted_unique sorts matched character offsets and drops repeats.
fn sorted_unique(matched &[]u32) []u32 {
	mut sorted := matched.clone()
	sorted.sort()
	mut unique := []u32{cap: sorted.len}
	for index in 0 .. sorted.len {
		if unique.len == 0 || unique.last() != sorted[index] { unique << sorted[index] }
	}
	return unique
}

// byte_positions turns sorted character offsets into byte offsets.
fn byte_positions(text &string, sorted &[]u32) []int {
	mut out := []int{cap: sorted.len}
	mut next := 0
	mut character := u32(0)
	mut offset := 0
	for offset < text.len && next < sorted.len {
		if sorted[next] == character {
			out << offset
			next++
		}
		offset += utf8_char_len((*text)[offset])
		character++
	}
	return out
}

fn utf8_char_len(lead u8) int {
	return if lead < 0x80 { 1 } else if lead < 0xe0 { 2 } else if lead < 0xf0 { 3 } else { 4 }
}

// StringMatch is a matched candidate: its score, and its matched
// characters as byte offsets and as character offsets.
pub struct StringMatch {
pub:
	candidate_id int
	score        f64
	positions    []int
	char_positions []int
}

// match_strings ranks the candidates against the query as Zed's
// match_strings does: nucleo's score, less 10% per case mismatch under
// smart case, less a hundredth per byte with the length penalty, best
// first and, at equal scores, the later candidate first. An empty query
// lists the candidates in order. max_results 0 keeps every match.
pub fn match_strings(candidates &[]fuzzymatcher.StringCandidate, query &string, case Case, penalize_length bool, max_results int) []StringMatch {
	mut results := []StringMatch{}
	if candidates.len == 0 { return results }
	limit := if max_results <= 0 { candidates.len } else { imin(max_results, candidates.len) }
	mut parsed := build_query(query, case) or {
		for index in 0 .. limit {
			results << StringMatch{ candidate_id: candidates[index].id }
		}
		return results
	}
	mut matcher := nucleomatcher.Matcher.new(nucleomatcher.Config.default())
	mut matched := []u32{}
	for index in 0 .. candidates.len {
		candidate := unsafe { &candidates[index] }
		if !candidate.bag.is_superset(parsed.bag) { continue }
		haystack := nucleomatcher.Utf32Str.new(&candidate.text)
		matched.clear()
		score := parsed.pattern.indices(&haystack, mut matcher, mut matched) or { continue }
		candidate_chars := candidate.text.runes()
		mismatches := count_case_mismatches(&parsed.query_chars, &matched, &candidate_chars)
		sorted := sorted_unique(&matched)
		penalty := if penalize_length { f64(candidate.text.len) * length_penalty } else { 0.0 }
		mut chars := []int{cap: sorted.len}
		for offset in sorted { chars << int(offset) }
		results << StringMatch{
			candidate_id: candidate.id
			score: f64(score) * case_penalty(mismatches) - penalty
			positions: byte_positions(&candidate.text, &sorted)
			char_positions: chars
		}
	}
	results.sort_with_compare(fn (a &StringMatch, b &StringMatch) int {
		if a.score != b.score { return if a.score > b.score { -1 } else { 1 } }
		return b.candidate_id - a.candidate_id
	})
	if results.len > limit { results.trim(limit) }
	return results
}

fn imin(a int, b int) int { return if a < b { a } else { b } }

// PathQuery matches paths as Zed's match_path_sets does, with nucleo's
// path bonuses, for a query that matches many paths in turn.
pub struct PathQuery {
mut:
	query   Query
	matcher nucleomatcher.Matcher
}

pub fn path_query(query &string, case Case) ?PathQuery {
	parsed := build_query(query, case)?
	return PathQuery{
		query: parsed
		matcher: nucleomatcher.Matcher.new(nucleomatcher.Config.default().match_paths())
	}
}

// PathScore is a matched path's score and its matched bytes.
pub struct PathScore {
pub:
	score     f64
	positions []int
}

// bag is the query's character bag, for a prefilter over candidates.
pub fn (query &PathQuery) bag() fuzzymatcher.CharBag { return query.query.bag }

// match_path scores a project-relative path: nucleo's score plus a bonus
// for the words that match its file name, relative to the name's length,
// and one for matches near its end, less 10% per case mismatch under smart
// case and a hundredth per byte.
pub fn (mut query PathQuery) match_path(path &string) ?PathScore {
	haystack := nucleomatcher.Utf32Str.new(path)
	mut matched := []u32{}
	score := query.query.pattern.indices(&haystack, mut query.matcher, mut matched)?
	path_chars := path.runes()
	mismatches := count_case_mismatches(&query.query.query_chars, &matched, &path_chars)
	sorted := sorted_unique(&matched)
	filename_bonus := query.filename_bonus(path)
	tail_bonus := tail_proximity_bonus(&sorted, u32(haystack.len()))
	positive := (f64(score) + filename_bonus + tail_bonus) * case_penalty(mismatches)
	return PathScore{
		score: positive - f64(path.len) * length_penalty
		positions: byte_positions(path, &sorted)
	}
}

// filename_bonus sums the query words' scores against the path's file name,
// over the name's length in bytes.
fn (mut query PathQuery) filename_bonus(path &string) f64 {
	slash := path.last_index('/') or { -1 }
	name := (*path)[slash + 1..]
	if name.len == 0 { return 0.0 }
	haystack := nucleomatcher.Utf32Str.new(&name)
	mut total := u32(0)
	for index in 0 .. query.query.pattern.atoms.len {
		if score := query.query.pattern.atoms[index].score(&haystack, mut query.matcher) {
			total += u32(score)
		}
	}
	return f64(total) / f64(imax(name.len, 1))
}

fn imax(a int, b int) int { return if a > b { a } else { b } }

fn tail_proximity_bonus(matched &[]u32, haystack_len u32) f64 {
	if matched.len == 0 || haystack_len == 0 { return 0.0 }
	mut trailing := u32(0)
	for index in 0 .. matched.len { trailing += haystack_len - 1 - matched[index] }
	mean := f64(trailing) / f64(matched.len)
	return (1.0 / (1.0 + mean)) * tail_reward_scale
}
