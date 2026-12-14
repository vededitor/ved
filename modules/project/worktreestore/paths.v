// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

import json2

// Typed util::PathList projection. The sorted membership list and insertion
// order remain separate, including duplicate main paths for linked worktrees.
pub struct PathList implements Owned, IClone {
	values []string
	order  []int
}

pub fn path_list(paths &[]string) PathList {
	mut order := []int{len: paths.len, init: index}
	for i in 1 .. order.len {
		mut j := i
		for j > 0 && (*paths)[order[j]] < (*paths)[order[j - 1]] {
			old := order[j]
			order[j] = order[j - 1]
			order[j - 1] = old
			j--
		}
	}
	mut values := []string{}
	for i in order { values << (*paths)[i].clone() }
	return PathList{ values: values, order: order }
}

pub fn (paths &'a PathList) paths['a]() &'a []string { return &paths.values }

pub fn (paths &PathList) ordered_paths() []string {
	mut result := []string{len: paths.values.len}
	for i in 0 .. paths.values.len { result[paths.order[i]] = paths.values[i].clone() }
	return result
}

pub struct DeltaClone implements Owned, IClone {
pub:
	path               string @[required]
	is_linked_worktree bool
	checkout_path      ?string @[json_null]
}

pub struct PathPair implements Owned, IClone {
pub:
	main   string
	folder string
}

pub struct WorktreePaths implements Owned, IClone {
mut:
	folders PathList
	mains   PathList
	clones  map[string]DeltaClone
}

pub fn (left &WorktreePaths) eq(right &WorktreePaths) bool {
	return left.ordered_pairs() == right.ordered_pairs() && left.clones == right.clones
}

// Source line 71: /// Build from two parallel `PathList`s that already share the same
// Source line 72: /// insertion order. Used for deserialization from DB.
// Source line 73: ///
// Source line 74: /// Returns an error if the two lists have different lengths, which
// Source line 75: /// indicates corrupted data from a prior migration bug.
pub fn from_path_lists(main_worktree_paths PathList, folder_paths PathList) !WorktreePaths {
	if main_worktree_paths.values.len != folder_paths.values.len {
		return error('main_worktree_paths has ${main_worktree_paths.values.len} entries but folder_paths has ${folder_paths.values.len}')
	}
	return WorktreePaths{ folders: folder_paths, mains: main_worktree_paths }
}

pub fn (value WorktreePaths) with_delta_clones(clones map[string]DeltaClone) WorktreePaths {
	mut result := value
	mut kept := map[string]DeltaClone{}
	for key, clone in clones {
		if key in result.folders.values { kept[key.clone()] = clone.clone() }
	}
	result.clones = kept
	return result
}

pub fn (value WorktreePaths) with_serialized_delta_clones(encoded &[]string) WorktreePaths {
	if encoded.len == 0 { return value.with_delta_clones(map[string]DeltaClone{}) }
	clones := json2.decode_standard[map[string]DeltaClone]((*encoded)[0], strict: true) or {
		eprintln(err.msg())
		return value.with_delta_clones(map[string]DeltaClone{})
	}
	return value.with_delta_clones(clones)
}

pub fn (value &WorktreePaths) serialized_delta_clones() ?string {
	if value.clones.len == 0 { return none }
	mut keys := value.clones.keys()
	keys.sort()
	mut fields := []string{}
	for key in keys {
		fields << '${json2.encode(key.clone())}:${json2.encode(value.clones[key].clone())}'
	}
	return '{${fields.join(',')}}'
}

pub fn (value &'a WorktreePaths) delta_clones['a]() &'a map[string]DeltaClone {
	return &value.clones
}

pub fn (value &'a WorktreePaths) delta_clone['a](folder &string) ?&'a DeltaClone {
	if *folder !in value.clones { return none }
	// The map is immutably borrowed for the returned reference lifetime.
	return unsafe { &value.clones[*folder] }
}

pub fn (mut value WorktreePaths) set_delta_clone(folder &string, clone []DeltaClone) {
	if clone.len > 0 && *folder in value.folders.values {
		value.clones[folder.clone()] = clone[0].clone()
	} else {
		value.clones.delete(*folder)
	}
}

// Source line 140: /// Build for non-linked worktrees where main == folder for every path.
pub fn from_folder_paths(folders &PathList) WorktreePaths {
	return WorktreePaths{ folders: folders.clone(), mains: folders.clone() }
}

pub fn (value &WorktreePaths) is_empty() bool { return value.folders.values.len == 0 }

// Source line 153: /// The folder paths (for workspace matching / `threads_by_paths` index).
pub fn (value &'a WorktreePaths) folder_path_list['a]() &'a PathList { return &value.folders }

// Source line 158: /// The main worktree paths (for group key / `threads_by_main_paths` index).
pub fn (value &'a WorktreePaths) main_worktree_path_list['a]() &'a PathList { return &value.mains }

// Source line 163: /// Iterate the (main_worktree_path, folder_path) pairs in insertion order.
pub fn (value &WorktreePaths) ordered_pairs() []PathPair {
	mains := value.mains.ordered_paths()
	folders := value.folders.ordered_paths()
	mut result := []PathPair{cap: mains.len}
	for i in 0 .. mains.len {
		result << PathPair{ main: mains[i].clone(), folder: folders[i].clone() }
	}
	return result
}

// Source line 170: /// Add a new path pair. If the exact (main, folder) pair already exists,
// Source line 171: /// this is a no-op. Rebuilds both internal `PathList`s to maintain
// Source line 172: /// consistent ordering.
pub fn (mut value WorktreePaths) add_path(main_path &string, folder_path &string) {
	pairs := value.ordered_pairs()
	for i in 0 .. pairs.len {
		if pairs[i].main == *main_path && pairs[i].folder == *folder_path { return }
	}
	mut mains := []string{}
	mut folders := []string{}
	mut replaced := false
	for i in 0 .. pairs.len {
		if !replaced && pairs[i].folder == *folder_path {
			mains << main_path.clone()
			replaced = true
		} else {
			mains << pairs[i].main.clone()
		}
		folders << pairs[i].folder.clone()
	}
	if !replaced {
		mains << main_path.clone()
		folders << folder_path.clone()
	}
	value.mains = path_list(&mains)
	value.folders = path_list(&folders)
}

// Source line 198: /// Remove all pairs whose main worktree path matches the given path.
// Source line 199: /// This removes the corresponding entries from both lists.
pub fn (mut value WorktreePaths) remove_main_path(main_path &string) {
	pairs := value.ordered_pairs()
	mut mains := []string{}
	mut folders := []string{}
	for i in 0 .. pairs.len {
		if pairs[i].main != *main_path {
			mains << pairs[i].main.clone()
			folders << pairs[i].folder.clone()
		}
	}
	value.mains = path_list(&mains)
	value.folders = path_list(&folders)
	keys := value.clones.keys()
	for key in keys { if key !in folders { value.clones.delete(key) } }
}

// Source line 212: /// Remove all pairs whose folder path matches the given path.
// Source line 213: /// This removes the corresponding entries from both lists.
pub fn (mut value WorktreePaths) remove_folder_path(folder_path &string) {
	pairs := value.ordered_pairs()
	mut mains := []string{}
	mut folders := []string{}
	for i in 0 .. pairs.len {
		if pairs[i].folder != *folder_path {
			mains << pairs[i].main.clone()
			folders << pairs[i].folder.clone()
		}
	}
	value.mains = path_list(&mains)
	value.folders = path_list(&folders)
	value.clones.delete(*folder_path)
}
