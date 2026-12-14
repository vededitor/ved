// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/fuzzy/src/paths.rs.
module fuzzypaths

import modules.search.fuzzymatcher
import sync.arc

pub enum PathStyle { unix windows }
pub const unknown_distance = ~u64(0)

// Candidate paths retain immutable shared storage. Rust borrows RelPath from
// its candidate set; an Arc lease makes the same lifetime safe across the UI2
// executor boundary without copying the path bytes for each borrowed view.
pub struct PathMatchCandidate implements Drop {
pub:
	is_dir bool
	path arc.Arc[string]
	char_bag fuzzymatcher.CharBag
}

pub fn candidate(path string, is_dir bool) PathMatchCandidate {
	chars := path.runes()
	return PathMatchCandidate{is_dir, arc.new(path), fuzzymatcher.char_bag(&chars)}
}

pub fn (candidate &PathMatchCandidate) clone() PathMatchCandidate {
	return PathMatchCandidate{candidate.is_dir, candidate.path.clone(), candidate.char_bag}
}
pub fn (candidate &PathMatchCandidate) has_chars(bag fuzzymatcher.CharBag) bool { return candidate.char_bag.is_superset(bag) }
pub fn (candidate &PathMatchCandidate) candidate_chars() []rune { return candidate.path.get().runes() }
fn (mut candidate PathMatchCandidate) drop() { candidate.path.drop() }

pub struct PathMatch implements Drop {
pub:
	score f64
	positions []int
	worktree_id u64
	path arc.Arc[string]
	path_prefix arc.Arc[string]
	is_dir bool
	// Number of steps from the relative path's shared parent; closer paths win.
	distance_to_relative_ancestor u64
}
fn (mut value PathMatch) drop() {
	value.path.drop()
	value.path_prefix.drop()
	unsafe { value.positions.free() }
}
pub fn (value &PathMatch) clone() PathMatch {
	return PathMatch{value.score, value.positions.clone(), value.worktree_id, value.path.clone(),
		value.path_prefix.clone(), value.is_dir, value.distance_to_relative_ancestor}
}
pub fn (a &PathMatch) cmp(b &PathMatch) int {
	// Rust partial_cmp treats unordered (NaN) scores as equal before tie breaks.
	if a.score < b.score { return -1 }
	if a.score > b.score { return 1 }
	if a.worktree_id < b.worktree_id { return -1 }
	if a.worktree_id > b.worktree_id { return 1 }
	if a.distance_to_relative_ancestor < b.distance_to_relative_ancestor { return 1 }
	if a.distance_to_relative_ancestor > b.distance_to_relative_ancestor { return -1 }
	return relative_path_cmp(a.path.get(), b.path.get())
}

// RelPath::cmp orders by path component: '/' ranks below every other byte.
// This sibling comparison is part of PathMatch's final ordering tie break.
fn relative_path_cmp(a &string, b &string) int {
	common := if a.len < b.len { a.len } else { b.len }
	for i in 0 .. common {
		left := (*a)[i]
		right := (*b)[i]
		if left == right { continue }
		left_rank := if left == `/` { 0 } else { int(left) + 1 }
		right_rank := if right == `/` { 0 } else { int(right) + 1 }
		return if left_rank < right_rank { -1 } else { 1 }
	}
	return if a.len < b.len { -1 } else if a.len > b.len { 1 } else { 0 }
}
pub fn (a &PathMatch) eq(b &PathMatch) bool { return a.cmp(b) == 0 }
pub fn (a &PathMatch) partial_cmp(b &PathMatch) ?int { return a.cmp(b) }

pub interface PathMatchCandidateSet {
	id() u64
	len() int
	is_empty() bool
	root_is_file() bool
	prefix() arc.Arc[string]
	candidates(start int) []PathMatchCandidate
	path_style() PathStyle
}

pub struct CandidateSet implements Drop {
pub:
	worktree_id u64
	is_file bool
	style PathStyle
	root arc.Arc[string]
	entries []PathMatchCandidate
}
pub fn (set &CandidateSet) id() u64 { return set.worktree_id }
pub fn (set &CandidateSet) len() int { return set.entries.len }
pub fn (set &CandidateSet) is_empty() bool { return set.len() == 0 }
pub fn (set &CandidateSet) root_is_file() bool { return set.is_file }
pub fn (set &CandidateSet) prefix() arc.Arc[string] { return set.root.clone() }
pub fn (set &CandidateSet) path_style() PathStyle { return set.style }
pub fn (set &CandidateSet) candidates(start int) []PathMatchCandidate {
	mut result := []PathMatchCandidate{}
	for i in start .. set.entries.len { result << set.entries[i].clone() }
	return result
}
fn (mut set CandidateSet) drop() {
	set.root.drop()
	for mut entry in set.entries { entry.drop() }
	unsafe { set.entries.free() }
}

struct ScoredPath implements Drop {
	score f64
	positions []int
	path arc.Arc[string]
	is_dir bool
}
fn (mut value ScoredPath) drop() { value.path.drop(); unsafe { value.positions.free() } }
fn scored(candidate &PathMatchCandidate, score f64, positions &[]int) ScoredPath {
	return ScoredPath{score, positions.clone(), candidate.path.clone(), candidate.is_dir}
}

fn lower(chars &[]rune) []rune {
	mut result := []rune{cap: chars.len}
	for c in chars { result << fuzzymatcher.simple_lowercase(*c) }
	return result
}

fn retain_best(mut results []PathMatch, limit int) {
	results.sort_with_compare(fn (a &PathMatch, b &PathMatch) int { return b.cmp(a) })
	// delete_last releases owned Arc/position payloads in ownership mode.
	for results.len > limit { results.delete_last() }
}

pub fn match_fixed_path_set(candidates []PathMatchCandidate, worktree_id u64,
	worktree_root_name ?arc.Arc[string], query &string, smart_case bool, max_results int, path_style PathStyle) []PathMatch {
	assert max_results >= 0
	chars := query.runes()
	lowercase := lower(&chars)
	mut matcher := fuzzymatcher.new(&chars, &lowercase, fuzzymatcher.char_bag(&lowercase), smart_case, true)
	has_root := worktree_root_name != none
	path_prefix := if root := worktree_root_name { root.clone() } else { arc.new(''.to_owned()) }
	mut prefix := []rune{}
	if has_root {
		text := if path_style == .windows { path_prefix.get().replace('/', '\\') } else { path_prefix.get().clone() }
		prefix = text.runes()
		prefix << if path_style == .windows { `\\` } else { `/` }
	}
	lower_prefix := lower(&prefix)
	cancel := arc.new_atomic(false)
	mut found := []ScoredPath{}
	matcher.match_candidates[PathMatchCandidate, ScoredPath](&prefix, &lower_prefix, &candidates, mut found, &cancel, scored)
	frozen := found
	mut results := []PathMatch{cap: frozen.len}
	for i in 0 .. frozen.len {
		value := &frozen[i]
		results << PathMatch{value.score, value.positions.clone(), worktree_id, value.path.clone(),
			path_prefix.clone(), value.is_dir, unknown_distance}
	}
	retain_best(mut results, max_results)
	return results
}

// The host supplies CPU capacity. Scoped job scheduling is deliberately a
// typed UI2 boundary; this portable runner executes the exact partitions in
// order. It borrows candidate sets and cancellation state until every job ends.
pub struct Ui2BackgroundExecutor {
pub:
	num_cpus int = 1
}

pub fn match_path_sets[S](candidate_sets &[]S, query &string, relative_to ?&arc.Arc[string],
	smart_case bool, max_results int, cancel_flag &arc.Atomic[bool], executor Ui2BackgroundExecutor) []PathMatch {
	assert max_results >= 0 && executor.num_cpus > 0
	mut count := 0
	for set in candidate_sets { count += set.len() }
	if count == 0 { return []PathMatch{} }
	style := candidate_sets[0].path_style()
	mut chars := query.runes()
	if style == .windows {
		for mut c in chars { if c == `\\` { c = `/` } }
	}
	lowercase := lower(&chars)
	bag := fuzzymatcher.char_bag(&lowercase)
	cpu_count := if executor.num_cpus < count { executor.num_cpus } else { count }
	segment_size := (count + cpu_count - 1) / cpu_count
	mut results := []PathMatch{}
	for segment in 0 .. cpu_count {
		start := segment * segment_size
		end := start + segment_size
		mut matcher := fuzzymatcher.new(&chars, &lowercase, bag, smart_case, true)
		mut tree_start := 0
		for set in candidate_sets {
			if cancel_flag.load() { break }
			tree_end := tree_start + set.len()
			if tree_start < end && start < tree_end {
				local_start := if tree_start > start { 0 } else { start - tree_start }
				local_end := if tree_end < end { tree_end - tree_start } else { end - tree_start }
				candidates := set.candidates(local_start)
				mut selected := []PathMatchCandidate{cap: local_end - local_start}
				for i in 0 .. local_end - local_start { selected << candidates[i].clone() }
				prefix_owner := set.prefix()
				mut prefix := prefix_owner.get().runes()
				if !set.root_is_file() && prefix.len > 0 { prefix << `/` }
				lower_prefix := lower(&prefix)
				mut found := []ScoredPath{}
				matcher.match_candidates[PathMatchCandidate, ScoredPath](&prefix, &lower_prefix, &selected, mut found, cancel_flag, scored)
				frozen := found
				for i in 0 .. frozen.len {
					value := &frozen[i]
					mut distance := unknown_distance
					if relative := relative_to { distance = distance_between_paths(value.path.get(), relative.get()) }
					results << PathMatch{value.score, value.positions.clone(), set.id(), value.path.clone(),
						set.prefix(), value.is_dir, distance}
				}
			}
			if tree_end >= end { break }
			tree_start = tree_end
		}
	}
	if cancel_flag.load() { return []PathMatch{} }
	retain_best(mut results, max_results)
	return results
}

// Preserve the Rust iterator-consumption rule, including its one-step result
// for identical or empty paths. The original comment's usize::MAX claim is not
// implemented by that function; changing it here would change ranking behavior.
pub fn distance_between_paths(path &string, relative_to &string) u64 {
	a := path.split('/').filter(it.len > 0)
	b := relative_to.split('/').filter(it.len > 0)
	mut ai := 0
	mut bi := 0
	for {
		has_a := ai < a.len
		has_b := bi < b.len
		left := ai
		right := bi
		if has_a { ai++ }
		if has_b { bi++ }
		if !has_a || !has_b || a[left] != b[right] { break }
	}
	return u64(a.len - ai + b.len - bi + 1)
}
