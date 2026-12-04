// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

pub struct CoveredEntry implements IClone {
pub:
	depth int
	key   WatchKey
}

pub struct PathRegistrationState implements IClone {
pub mut:
	path        string
	watcher_ids []u32
	watched     bool
	covered     []CoveredEntry
	ancestor    WatchKey
	stale       bool
}

struct PathEntry implements IClone {
	key WatchKey
mut:
	registration PathRegistrationState
}

pub struct WatchPaths {
mut:
	entries       []PathEntry
	exact_depths  map[int]int
	folded_depths map[int]int
}

pub fn (mut paths WatchPaths) insert(key WatchKey, registration PathRegistrationState, rules &PathRules) {
	if index := paths.get_mut(&key) {
		paths.entries[index].registration = registration
		return
	}
	depth := path_depth(&key.path, rules)
	if key.kind == .exact { paths.exact_depths[depth]++ } else { paths.folded_depths[depth]++ }
	paths.entries << PathEntry{ key: key, registration: registration }
}

pub fn (mut paths WatchPaths) remove(key &WatchKey, rules &PathRules) ?PathRegistrationState {
	index := paths.get_mut(key) or { return none }
	registration := paths.entries[index].registration.clone()
	paths.entries.delete(index)
	depth := path_depth(&key.path, rules)
	if key.kind == .exact {
		if depth in paths.exact_depths {
			paths.exact_depths[depth]--
			if paths.exact_depths[depth] == 0 { paths.exact_depths.delete(depth) }
		}
	} else {
		if depth in paths.folded_depths {
			paths.folded_depths[depth]--
			if paths.folded_depths[depth] == 0 { paths.folded_depths.delete(depth) }
		}
	}
	return registration
}

pub fn (paths &WatchPaths) contains(key &WatchKey) bool { return paths.get_mut(key) != none }

// An index is an internal mutation lease while the caller holds the state lock.
// It never exposes a mutable borrow that can outlive or alias the owner.
fn (paths &WatchPaths) get_mut(key &WatchKey) ?int {
	for index, entry in paths.entries { if key_equal(&entry.key, key) { return index } }
	return none
}

pub struct KeyMatch implements IClone {
pub:
	found bool
	key   WatchKey
}

pub fn (paths &WatchPaths) covering_ancestor(path &string, recursive bool, rules &PathRules) !KeyMatch {
	if !recursive { return KeyMatch{} }
	ancestors := rules.ancestors(path)
	for ancestor in ancestors[1..] {
		keys := [exact(&ancestor, rules), folded(&ancestor, rules)!]
		for key in keys {
			if index := paths.get_mut(&key) {
				if paths.entries[index].registration.watched {
					return KeyMatch{ found: true, key: key.clone() }
				}
			}
		}
	}
	return KeyMatch{}
}

fn (paths &WatchPaths) covered_by_mut(key &WatchKey) ?int {
	index := paths.get_mut(key) or { return none }
	if !paths.entries[index].registration.watched { return none }
	return index
}

fn (mut paths WatchPaths) add_covered(ancestor &WatchKey, entry CoveredEntry, rules &PathRules) {
	index := paths.covered_by_mut(ancestor) or { return }
	for existing in paths.entries[index].registration.covered {
		if existing.depth == entry.depth && key_equal(&existing.key, &entry.key) { return }
	}
	paths.entries[index].registration.covered << entry
	sort_covered(mut paths.entries[index].registration.covered, rules)
}

fn sort_covered(mut entries []CoveredEntry, rules &PathRules) {
	if rules.platform == .windows {
		entries.sort_with_compare(compare_covered_windows)
	} else {
		entries.sort_with_compare(compare_covered_unix)
	}
}

fn compare_covered(left &CoveredEntry, right &CoveredEntry, rules &PathRules) int {
	if left.depth != right.depth { return if left.depth < right.depth { -1 } else { 1 } }
	if key_equal(&left.key, &right.key) { return 0 }
	return if key_less(&left.key, &right.key, rules) { -1 } else { 1 }
}

fn compare_covered_windows(left &CoveredEntry, right &CoveredEntry) int {
	return compare_covered(left, right, &PathRules{ platform: .windows })
}

fn compare_covered_unix(left &CoveredEntry, right &CoveredEntry) int {
	return compare_covered(left, right, &PathRules{ platform: .linux })
}

pub fn (paths &WatchPaths) watcher_ids_covering(path &string, mut ids []u32, rules &PathRules) ! {
	for ancestor in ancestors_at_depths(path, &paths.exact_depths, rules) {
		key := exact(&ancestor, rules)
		if index := paths.get_mut(&key) { ids << paths.entries[index].registration.watcher_ids }
	}
	if rules.platform != .macos {
		if paths.folded_depths.len > 0 {
			for ancestor in rules.ancestors(path) {
				key := folded(&ancestor, rules)!
				if index := paths.get_mut(&key) {
					ids << paths.entries[index].registration.watcher_ids
				}
			}
		}
	} else {
		ancestors := ancestors_at_depths(path, &paths.folded_depths, rules)
		if ancestors.len > 0 {
			folded_name := folded_path(&ancestors[0], rules)!
			for ancestor in ancestors_at_depths(&folded_name, &paths.folded_depths, rules) {
				key := WatchKey{ kind: .folded, path: ancestor.clone() }
				if index := paths.get_mut(&key) {
					ids << paths.entries[index].registration.watcher_ids
				}
			}
		}
	}
}
