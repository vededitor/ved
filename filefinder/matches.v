// SPDX-License-Identifier: GPL-3.0-or-later
module filefinder

import math

pub struct CurrentPath implements IClone {
pub:
	present bool
	value   FoundPath
}

pub struct CurrentQuery implements IClone {
pub:
	present bool
	value   FileSearchQuery
}

pub struct Matches implements IClone {
pub mut:
	separate_history bool
	items            []Match
}

pub struct MatchPosition implements Copy {
pub:
	found bool
	index int
}

pub fn (m &Matches) len() int { return file_finder_matches_len(m) }

fn file_finder_matches_len(m &Matches) int { return m.items.len }

pub fn (m &Matches) get(index int) ?Match {
	return file_finder_matches_get(m, index)
}

fn file_finder_matches_get(m &Matches, index int) ?Match {
	if index < 0 || index >= m.items.len { return none }
	return m.items[index].clone()
}

pub fn match_score(m &Match) f64 {
	match m.kind {
		.history, .search {
			if p := m.panel_match() { return p.score }
			return 0
		}
		.absolute { return 1 }
		.channel { return m.channel_score }
		.create_new { return 0 }
	}
}

// BEGIN file_finder adapted L698
// If a < b, then a is a worse match, aligning with the `PathMatch` ordering.
// END file_finder adapted
// BEGIN file_finder adapted L712
// Handle CreateNew variant - always put it at the end
// END file_finder adapted
// BEGIN file_finder adapted L720
// bubble currently opened files to the top
// END file_finder adapted
// BEGIN file_finder adapted L740
// For file-vs-file matches, use the existing detailed comparison.
// END file_finder adapted
// BEGIN file_finder adapted L747
// When at least one side is a channel, compare by raw score.
// END file_finder adapted
pub fn cmp_matches(separate_history bool, current &CurrentPath, a &Match, b &Match) int {
	if a.kind == .absolute && b.kind == .absolute { return compare_strings(a.absolute, b.absolute) }
	if a.kind == .absolute { return 1 }
	if b.kind == .absolute { return -1 }
	if a.kind == .create_new { return -1 }
	if b.kind == .create_new { return 1 }
	if current.present && a.kind == .history && a.found.equals(&current.value) { return 1 }
	if current.present && b.kind == .history && b.found.equals(&current.value) { return -1 }
	if separate_history {
		if a.kind == .history && b.kind == .search { return 1 }
		if a.kind == .search && b.kind == .history { return -1 }
	}
	if ap := a.panel_match() {
		if bp := b.panel_match() { return project_panel_cmp(&ap, &bp) }
	}
	av := match_score(a)
	bv := match_score(b)
	if math.is_nan(av) || math.is_nan(bv) || av == bv { return 0 }
	return if av > bv { 1 } else { -1 }
}

pub fn (matches &Matches) position(entry &Match, current &CurrentPath) MatchPosition {
	return file_finder_matches_position(matches, entry, current)
}

// BEGIN file_finder adapted L607
// Slow case: linear search by path. Should not happen actually,
// END file_finder adapted
// BEGIN file_finder adapted L608
// since we call `position` only if matches set changed, but the query has not changed.
// END file_finder adapted
// BEGIN file_finder adapted L609
// And History entries do not have panel_match if query is empty, so there's no
// END file_finder adapted
// BEGIN file_finder adapted L610
// reason for the matches set to change.
// END file_finder adapted
// BEGIN file_finder adapted L620
// `reverse()` since if cmp_matches(a, b) == 1, then a is better than b.
// END file_finder adapted
// BEGIN file_finder adapted L621
// And we want the better entries go first.
// END file_finder adapted
fn file_finder_matches_position(matches &Matches, entry &Match, current &CurrentPath) MatchPosition {
	if entry.kind == .history && entry.panel == none {
		// The empty-query history fallback is linear; changed matches with an
		// unchanged empty query should not normally reach this branch.
		for i, m in matches.items {
			if path := m.relative_path() {
				if path == entry.found.project.path { return MatchPosition{true, i} }
			}
		}
		return MatchPosition{false, 0}
	}
	// cmp_matches ranks better items greater; the array stores better items first.
	mut left := 0
	mut right := matches.items.len
	for left < right {
		mid := left + (right - left) / 2
		ordering := -cmp_matches(matches.separate_history, current, &matches.items[mid], entry)
		if ordering == 0 { return MatchPosition{true, mid} }
		if ordering < 0 { left = mid + 1 } else { right = mid }
	}
	return MatchPosition{false, left}
}

pub fn should_hide_root_in_entry_path(project &ProjectSnapshot, settings &Settings) bool {
	mut directory_count := 0
	for w in project.worktrees { if w.visible && !w.single_file { directory_count++ } }
	return settings.hide_root && directory_count < 2
}

pub fn worktree_names_for_history_matching(project &ProjectSnapshot, settings &Settings) map[u64]string {
	hide := should_hide_root_in_entry_path(project, settings)
	mut names := map[u64]string{}
	for w in project.worktrees { if !hide || w.single_file { names[w.id] = w.root_name.clone() } }
	return names
}

pub fn project_path_for_search_match(project &ProjectSnapshot, path_match &PathMatch) ProjectPath {
	if w := project.worktree(path_match.worktree_id) {
		if w.single_file { return ProjectPath{path_match.worktree_id, ''} }
	}
	return ProjectPath{path_match.worktree_id, path_match.path.clone()}
}

pub fn (m &Match) abs_path(project &ProjectSnapshot) ?string {
	return file_finder_match_abs_path(m, project)
}

fn file_finder_match_abs_path(m &Match, project &ProjectSnapshot) ?string {
	match m.kind {
		.history { return m.found.absolute.clone() }
		.absolute { return m.absolute.clone() }
		.search {
			p := m.panel_match() or { return none }
			path := project_path_for_search_match(project, &p)
			return project.absolute_path(&path)
		}
		.channel, .create_new { return none }
	}
}

pub fn (m &Match) resolve_project_path(host &Host, project &ProjectSnapshot) !ProjectPath {
	return file_finder_match_resolve_project_path(m, host, project)
}

fn file_finder_match_resolve_project_path(m &Match, host &Host, project &ProjectSnapshot) !ProjectPath {
	mut path := ProjectPath{}
	match m.kind {
		.history {
			if _ := project.worktree(m.found.project.worktree_id) {
				path = m.found.project.clone()
			} else {
				return host.api().resolve_project_path(&m.found.absolute)
			}
		}
		.search {
			p := m.panel_match() or { return error('search match has no path') }
			path = project_path_for_search_match(project, &p)
		}
		.create_new { path = m.create_path.clone() }
		.absolute { return host.api().resolve_project_path(&m.absolute) }
		.channel { return error('not a file') }
	}
	if _ := project.worktree(path.worktree_id) { return path }
	return error('worktree no longer exists')
}

pub fn (path &FoundPath) is_file(host &Host, project &ProjectSnapshot) !bool {
	return file_finder_found_path_is_file(path, host, project)
}

fn file_finder_found_path_is_file(path &FoundPath, host &Host, project &ProjectSnapshot) !bool {
	if entry := project.entry(&path.project) { return entry.is_file }
	if project.local { return host.api().is_local_file(&path.absolute) }
	if project.via_remote_server {
		// Rust Path::to_str rejects invalid encoded paths before remote resolution.
		if !valid_utf8(&path.absolute) { return false }
		resolved := host.api().resolve_abs(&path.absolute, false)!
		return resolved.present && resolved.is_file
	}
	return true
}

// BEGIN file_finder adapted L777
// Only match history items names, otherwise their paths may match too many queries,
// END file_finder adapted
// BEGIN file_finder adapted L778
// producing false positives. E.g. `foo` would match both `something/foo/bar.rs` and
// END file_finder adapted
// BEGIN file_finder adapted L779
// `something/foo/foo.rs` and if the former is a history item, it would be shown first
// END file_finder adapted
// BEGIN file_finder adapted L780
// always, despite the latter being a better match.
// END file_finder adapted
// BEGIN file_finder adapted L818
// filter matches where at least one matched position is in filename portion, to prevent directory matches, nucleo scores them higher as history items are matched against their full path
// END file_finder adapted
// BEGIN file_finder adapted L836
// For single-file worktrees, fuzzy_nucleo moves the worktree root name
// END file_finder adapted
// BEGIN file_finder adapted L837
// into path_match.path (root_is_file handling), so the stored key of ""
// END file_finder adapted
// BEGIN file_finder adapted L838
// won't match. Fall back to an empty-path lookup for those entries.
// END file_finder adapted
// BEGIN file_finder adapted L846
// Key with path_match.path so the deduplication check in push_new_matches
// END file_finder adapted
// BEGIN file_finder adapted L847
// (which also uses path_match.path) correctly suppresses the search duplicate.
// END file_finder adapted
pub fn matching_history_items(history &[]FoundPath, current &CurrentPath, project &ProjectSnapshot, settings &Settings, query &FileSearchQuery, host &Host) ![]Match {
	names := worktree_names_for_history_matching(project, settings)
	mut all := history.clone()
	if current.present { all << current.value.clone() }
	mut candidate_paths := map[string]FoundPath{}
	mut groups := map[u64][]FixedCandidate{}
	for found in all {
		// Fuzzy history matches must include a filename byte; directory-only hits
		// would incorrectly outrank better project matches.
		key := found.project.key()
		candidate_paths[key] = found.clone()
		prefix := if found.project.worktree_id in names {
			names[found.project.worktree_id].clone()
		} else {
			''.clone()
		}
		candidate := FixedCandidate{found.project.path.clone(), prefix.clone()}
		groups[found.project.worktree_id] << candidate
	}
	mut results := []Match{}
	for id, candidates in groups {
		root := if id in names { names[id].clone() } else { ''.clone() }
		matched := host.api().fixed_matches(&candidates, id, &root, query.path_query(), project.style)!
		for m in matched {
			name := filename(&m.path, .unix)
			start := m.path.len - name.len
			mut in_filename := name.len == 0
			for pos in m.positions {
				if pos >= start {
					in_filename = true
					break
				}
			}
			if !in_filename { continue }
			pp := ProjectPath{m.worktree_id, m.path.clone()}
			key := pp.key()
			fallback := ProjectPath{m.worktree_id, ''}
			fallback_key := fallback.key()
			mut lookup := key.clone()
			if lookup !in candidate_paths { lookup = fallback_key.clone() }
			if lookup !in candidate_paths { continue }
			found := candidate_paths[lookup].clone()
			candidate_paths.delete(lookup)
			// The displayed single-file name, rather than the empty project path, is
			// the deduplication key shared with fuzzy project results.
			results << history_match(found, m.clone())
		}
	}
	return results
}

pub fn (mut matches Matches) push_new_matches(project &ProjectSnapshot, settings &Settings, history &[]FoundPath, current &CurrentPath, query &CurrentQuery, new_search &[]PathMatch, extend_old bool, host &Host) ! {
	file_finder_matches_push_new_matches(mut matches, project, settings, history, current, query, new_search, extend_old, host)!
}

// BEGIN file_finder adapted L639
// assuming that if there's no query, then there's no search matches.
// END file_finder adapted
// BEGIN file_finder adapted L670
// since we take history matches instead of new search matches
// END file_finder adapted
// BEGIN file_finder adapted L671
// and history matches has not changed(since the query has not changed and we do not extend old matches otherwise),
// END file_finder adapted
// BEGIN file_finder adapted L672
// old matches can't contain paths present in history_matches as well.
// END file_finder adapted
// BEGIN file_finder adapted L678
// At this point we have an unsorted set of new history matches, an unsorted set of new search matches
// END file_finder adapted
// BEGIN file_finder adapted L679
// and a sorted set of old search matches.
// END file_finder adapted
// BEGIN file_finder adapted L680
// It is possible that the new search matches' paths contain some of the old search matches' paths.
// END file_finder adapted
// BEGIN file_finder adapted L681
// History matches' paths are unique, since store in a V map by path.
// END file_finder adapted
// BEGIN file_finder adapted L682
// We build a sorted []Match, eliminating duplicate search matches.
// END file_finder adapted
// BEGIN file_finder adapted L683
// Search matches with the same paths should have equal `PathMatch`, so we should
// END file_finder adapted
// BEGIN file_finder adapted L684
// not have any duplicates after building the final list.
// END file_finder adapted
fn file_finder_matches_push_new_matches(mut matches Matches, project &ProjectSnapshot, settings &Settings, history &[]FoundPath, current &CurrentPath, query &CurrentQuery, new_search &[]PathMatch, extend_old bool, host &Host) ! {
	if !query.present {
		matches.items = []Match{}
		for found in history { matches.items << history_match(found.clone(), none) }
		return
	}
	history_matches := matching_history_items(history, current, project, settings, &query.value, host)!
	mut history_keys := map[string]bool{}
	for item in history_matches {
		if p := item.panel_match() {
			key := ProjectPath{p.worktree_id, p.path.clone()}.key()
			history_keys[key] = true
		}
	}
	mut new_matches := history_matches.clone()
	for p in new_search {
		key := ProjectPath{p.worktree_id, p.path.clone()}.key()
		if key !in history_keys { new_matches << search_match(p.clone()) }
	}
	mut kept := []Match{}
	if extend_old {
		for item in matches.items { if item.kind == .search { kept << item.clone() } }
	}
	matches.items = kept
	// Keep the previously sorted search matches and insert all new history and
	// search matches in rank order, deduplicating equal rank/path combinations.
	for item in new_matches {
		position := matches.position(&item, current)
		if position.found { continue }
		matches.items.insert(position.index, item.clone())
		if matches.items.len == 100 { break }
	}
}
