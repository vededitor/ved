// SPDX-License-Identifier: GPL-3.0-or-later
module fuzzynucleopaths

import sync.arc
import math
import encoding.utf8

pub enum PathStyle { unix windows }
pub enum Case { ignore smart }
pub struct CharBag implements Copy { pub: bits u64 }
pub fn char_bag(text &string) CharBag {
	mut bits := u64(0)
	for original in text.runes() {
		lower := utf8.to_lower(original.str()).runes()
		c := if lower.len > 0 { lower[0] } else { original }
		if c >= `a` && c <= `z` {
			shift := u32(c - `a`) * 2
			bits |= ((((bits >> shift) << 1) | 1) & 3) << shift
		} else if c >= `0` && c <= `9` { bits |= u64(1) << (u32(c - `0`) + 52) }
		else if c == `-` { bits |= u64(1) << 62 }
	}
	return CharBag{bits: bits}
}
pub fn (bag CharBag) is_superset(other CharBag) bool { return bag.bits & other.bits == other.bits }
pub struct PathMatchCandidate implements Owned, IClone, Drop {
pub:
	is_dir bool
	char_bag CharBag
mut:
	path_owner arc.Arc[string] @[required]
}
pub fn new_candidate(path arc.Arc[string], is_dir bool, prefix ?arc.Arc[string]) PathMatchCandidate {
	mut combined := ''
	if owner := prefix { combined += *owner.get() }
	combined += *path.get()
	return PathMatchCandidate{is_dir: is_dir, path_owner: path, char_bag: char_bag(&combined)}
}
pub fn (candidate &PathMatchCandidate) clone() PathMatchCandidate { return PathMatchCandidate{is_dir: candidate.is_dir, char_bag: candidate.char_bag, path_owner: candidate.path_owner.clone()} }
pub fn (candidate &'a PathMatchCandidate) path['a]() &'a string { return candidate.path_owner.get() }
pub fn (mut candidate PathMatchCandidate) drop() { candidate.path_owner.drop() }
pub struct Cancellation implements Owned, IClone, Drop { mut: flag arc.Atomic[int] }
pub fn new_cancellation(cancelled bool) Cancellation { return Cancellation{flag: arc.new_atomic(if cancelled { 1 } else { 0 })} }
pub fn (flag &Cancellation) clone() Cancellation { return Cancellation{flag: flag.flag.clone()} }
pub fn (flag &Cancellation) cancel() { flag.flag.store(1) }
pub fn (flag &Cancellation) is_cancelled() bool { return flag.flag.load() != 0 }
pub fn (mut flag Cancellation) drop() { flag.flag.drop() }
pub struct PathMatchOptions implements Owned {
pub:
	// A zero limit represents MaxResults::All; positive values are NonZero limits.
	max_results int
	cancel_flag ?Cancellation
	case_mode Case
}
pub fn default_options() PathMatchOptions { return PathMatchOptions{} }
fn (options &PathMatchOptions) cancelled() bool { return if flag := options.cancel_flag { flag.is_cancelled() } else { false } }
fn (options &PathMatchOptions) resolve(count int) int { return if options.max_results <= 0 || options.max_results > count { count } else { options.max_results } }
pub struct PathMatch implements Owned, IClone, Drop {
pub:
	score f64
	positions []int
	worktree_id uint
	path arc.Arc[string] @[required]
	path_prefix arc.Arc[string] @[required]
	is_dir bool
	distance_to_relative_ancestor uint = ~uint(0)
}
pub fn (found &PathMatch) clone() PathMatch { return PathMatch{score: found.score, positions: found.positions.clone(), worktree_id: found.worktree_id, path: found.path.clone(), path_prefix: found.path_prefix.clone(), is_dir: found.is_dir, distance_to_relative_ancestor: found.distance_to_relative_ancestor} }
pub fn (mut found PathMatch) drop() { found.path.drop(); found.path_prefix.drop(); unsafe { found.positions.free() } }
fn total_cmp(a f64, b f64) int {
	mut left := i64(math.f64_bits(a))
	mut right := i64(math.f64_bits(b))
	left ^= i64(u64(left >> 63) >> 1)
	right ^= i64(u64(right >> 63) >> 1)
	return if left < right { -1 } else if left > right { 1 } else { 0 }
}
pub fn (a &PathMatch) cmp(b &PathMatch) int {
	score := total_cmp(a.score, b.score)
	if score != 0 { return score }
	if a.worktree_id != b.worktree_id { return if a.worktree_id < b.worktree_id { -1 } else { 1 } }
	if a.distance_to_relative_ancestor != b.distance_to_relative_ancestor { return if b.distance_to_relative_ancestor < a.distance_to_relative_ancestor { -1 } else { 1 } }
	return if *a.path.get() < *b.path.get() { -1 } else if *a.path.get() > *b.path.get() { 1 } else { 0 }
}
pub fn (a &PathMatch) eq(b &PathMatch) bool { return a.cmp(b) == 0 }
pub fn (a &PathMatch) partial_cmp(b &PathMatch) ?int { return a.cmp(b) }
pub struct CandidateSet implements Owned, Drop {
	worktree_id uint
	root_file bool
	root arc.Arc[string] @[required]
	paths []PathMatchCandidate
	style PathStyle
}
pub fn new_candidate_set(id uint, prefix arc.Arc[string], paths []PathMatchCandidate, root_is_file bool, style PathStyle) CandidateSet { return CandidateSet{worktree_id: id, root: prefix, paths: paths, root_file: root_is_file, style: style} }
pub fn (mut set CandidateSet) drop() {
	set.root.drop()
	for set.paths.len > 0 { mut value := set.paths.pop(); value.drop() }
	unsafe { set.paths.free() }
}

// Keep the consuming Vec boundary explicit even if the compiler infers that
// the slice reads inside the matching loop merely borrow the array parameter.
struct CandidateOwner implements Owned, Drop { mut: values []PathMatchCandidate }
fn (mut owner CandidateOwner) drop() {
	for owner.values.len > 0 { mut value := owner.values.pop(); value.drop() }
	unsafe { owner.values.free() }
}
pub fn (set &CandidateSet) id() uint { return set.worktree_id }
pub fn (set &CandidateSet) len() int { return set.paths.len }
pub fn (set &CandidateSet) is_empty() bool { return set.len() == 0 }
pub fn (set &CandidateSet) root_is_file() bool { return set.root_file }
pub fn (set &CandidateSet) prefix() arc.Arc[string] { return set.root.clone() }
pub fn (set &CandidateSet) path_style() PathStyle { return set.style }
pub fn (set &CandidateSet) candidates(start int) []PathMatchCandidate {
	mut out := []PathMatchCandidate{}
	if start < 0 || start > set.paths.len { return out }
	for i in start .. set.paths.len { out << set.paths[i].clone() }
	return out
}
