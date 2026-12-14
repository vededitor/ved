// SPDX-License-Identifier: GPL-3.0-or-later
module fuzzynucleopaths

import sync.arc
import math
import modules.foundation.pathcomponents

pub fn distance_between_paths(path &string, relative_to &string) uint {
	left := path.split('/').filter(it.len > 0)
	right := relative_to.split('/').filter(it.len > 0)
	mut l := 0
	mut r := 0
	for {
		li := l; ri := r
		if l < left.len { l++ }
		if r < right.len { r++ }
		if li >= left.len || ri >= right.len || left[li] != right[ri] { break }
	}
	return uint(left.len - l + right.len - r + 1)
}
fn get_filename_match_bonus(candidate &string, query &Query, matcher &MatcherLease) !f64 {
	mut components := pathcomponents.new_components($if windows { pathcomponents.PathStyle.windows } $else { pathcomponents.PathStyle.unix }, candidate)
	last := components.next_back() or { return 0.0 }
	if last.kind != .normal { return 0.0 }
	filename := last.borrow()
	if filename.len == 0 { return 0.0 }
	scores := matcher.factory.filename_scores(matcher.id, query, filename)!
	mut total := u32(0)
	for score in scores { total += u32(score) }
	return f64(total) / f64(filename.len)
}
pub fn get_tail_proximity_bonus(indices &[]u32, haystack_len u32) f64 {
	assert haystack_len > 0 && indices.len > 0
	mut trailing := u32(0)
	for index in *indices { assert index < haystack_len; trailing += haystack_len - 1 - index }
	return (1.0 / (1.0 + f64(trailing) / f64(indices.len))) * 1.5
}
fn ascii_lower(c rune) rune { return if c >= `A` && c <= `Z` { c + 32 } else { c } }
fn count_case_mismatches(query &Query, indices &[]u32, candidate &string) u32 {
	if !query.charge_case_penalty || query.query_chars.len != indices.len { return 0 }
	chars := candidate.runes()
	mut mismatches := u32(0)
	for i, index in *indices { if int(index) < chars.len && chars[index] != query.query_chars[i] && ascii_lower(chars[index]) == ascii_lower(query.query_chars[i]) { mismatches++ } }
	return mismatches
}
fn positions_from_sorted(text &string, indices &[]u32) []int {
	mut positions := []int{cap: indices.len}
	mut next := 0
	mut byte_offset := 0
	for char_offset, c in text.runes() {
		if next >= indices.len { break }
		if (*indices)[next] == u32(char_offset) { positions << byte_offset; next++ }
		byte_offset += c.length_in_bytes()
	}
	return positions
}
fn path_match_helper(matcher &MatcherLease, query &Query, candidates &[]PathMatchCandidate, start int, end int, mut results []PathMatch, worktree_id uint, prefix &arc.Arc[string], root_is_file bool, relative_to &[]arc.Arc[string], style PathStyle, options &PathMatchOptions) !bool {
	mut head := ''
	if prefix.get().len > 0 && !root_is_file {
		head = if style == .windows { prefix.get().replace('/', '\\') + '\\' } else { *prefix.get() + '/' }
	}
	for i in start .. end {
		if options.cancelled() { return true }
		candidate := &(*candidates)[i]
		if !candidate.char_bag.is_superset(query.char_bag) { continue }
		text := head + if root_is_file { *prefix.get() } else { *candidate.path() }
		matched := matcher.factory.indices(matcher.id, query, &text)!
		if !matched.matched { continue }
		mismatches := count_case_mismatches(query, &matched.indices, &text)
		mut sorted := matched.indices.clone()
		sorted.sort()
		mut indices := []u32{}
		for position in sorted { if indices.len == 0 || indices.last() != position { indices << position } }
		chars := text.runes().len
		if indices.len == 0 || int(indices.last()) >= chars { return error('nucleo returned invalid successful-match indices') }
		filename_bonus := get_filename_match_bonus(&text, query, matcher)!
		tail_bonus := get_tail_proximity_bonus(&indices, u32(chars))
		score := (f64(matched.score) + filename_bonus + tail_bonus) * math.pow(0.9, f64(mismatches)) - f64(text.len) * 0.01
		results << PathMatch{score: score, positions: positions_from_sorted(&text, &indices), worktree_id: worktree_id, path: if root_is_file { prefix.clone() } else { candidate.path_owner.clone() }, path_prefix: if root_is_file { arc.new('') } else { prefix.clone() }, is_dir: candidate.is_dir, distance_to_relative_ancestor: if relative_to.len > 0 { distance_between_paths(candidate.path(), (*relative_to)[0].get()) } else { ~uint(0) }}
	}
	return false
}
fn finish(mut results []PathMatch, limit int) {
	results.sort_with_compare(fn (a &PathMatch, b &PathMatch) int { return b.cmp(a) })
	for results.len > limit { drop_owned(results.pop()) }
}
pub fn match_fixed_path_set(candidates []PathMatchCandidate, worktree_id uint, root_name ?arc.Arc[string], text &string, options PathMatchOptions, style PathStyle, factory &MatcherFactory) ![]PathMatch {
	owned := CandidateOwner{values: candidates}
	prepared := factory.prepare(text, options.case_mode)!
	query := prepared.value or { return []PathMatch{} }
	mut matcher := acquire(factory)!
	limit := options.resolve(owned.values.len)
	mut root_is_file := root_name != none
	for i in 0 .. owned.values.len { if owned.values[i].path().len > 0 { root_is_file = false; break } }
	prefix := if root := root_name { root.clone() } else { arc.new('') }
	mut results := []PathMatch{}
	relative := []arc.Arc[string]{}
	cancelled := path_match_helper(&matcher, &query, &owned.values, 0, owned.values.len, mut results, worktree_id, &prefix, root_is_file, &relative, style, &options)!
	matcher.release()
	if cancelled || options.cancelled() { return []PathMatch{} }
	finish(mut results, limit)
	return results
}
pub fn match_path_sets(sets &[]CandidateSet, text &string, relative_to ?arc.Arc[string], options PathMatchOptions, executor BackgroundExecutor, factory &MatcherFactory) ![]PathMatch {
	mut path_count := 0
	for i in 0 .. sets.len { path_count += (*sets)[i].len() }
	if path_count == 0 { return []PathMatch{} }
	style := (*sets)[0].path_style()
	normalized := if style == .windows { text.replace('\\', '/') } else { text.clone() }
	prepared := factory.prepare(&normalized, options.case_mode)!
	query := prepared.value or { return []PathMatch{} }
	limit := options.resolve(path_count)
	if executor.num_cpus < 1 { return error('background executor must report at least one CPU') }
	workers := if executor.num_cpus < path_count { executor.num_cpus } else { path_count }
	segment_size := (path_count + workers - 1) / workers
	mut matchers := []MatcherLease{cap: workers}
	for _ in 0 .. workers { matchers << acquire(factory)! }
	mut relative := []arc.Arc[string]{}
	if path := relative_to { relative << path.clone() }
	mut results := []PathMatch{}
	for segment_idx, mut matcher in matchers {
		segment_start := segment_idx * segment_size
		segment_end := segment_start + segment_size
		mut tree_start := 0
		for set_index in 0 .. sets.len {
			set := &(*sets)[set_index]
			tree_end := tree_start + set.len()
			if tree_start < segment_end && segment_start < tree_end {
				start := if tree_start > segment_start { 0 } else { segment_start - tree_start }
				end := if tree_end < segment_end { set.len() } else { segment_end - tree_start }
				prefix := set.prefix()
				if path_match_helper(matcher, &query, &set.paths, start, end, mut results, set.id(), &prefix, set.root_is_file(), &relative, style, &options)! { break }
			}
			if tree_end >= segment_end { break }
			tree_start = tree_end
		}
	}
	for mut matcher in matchers { matcher.release() }
	if options.cancelled() { return []PathMatch{} }
	finish(mut results, limit)
	return results
}
