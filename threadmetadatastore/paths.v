// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

import json2
import strconv

// Executable sibling projection of util::PathList: equality and map keys ignore
// display order, whereas ordered_paths preserves it. Duplicate paths remain.
pub struct PathList implements IClone {
	paths    []string
	order    []u64
	adapters PathAdapters
}

pub struct SerializedPathList implements IClone {
pub:
	paths string
	order string
}

pub fn path_list(paths []string) PathList { return path_list_with_adapters(paths, PathAdapters{}) }

pub fn path_list_with_adapters(paths []string, adapters PathAdapters) PathList {
	mut sanitized := []string{}
	for path in paths { sanitized << adapters.sanitize(path.clone()) }
	mut order := []int{len: sanitized.len, init: index}
	for i in 1 .. order.len {
		mut j := i
		for j > 0 && compare_path_indices(&sanitized, order[j], order[j - 1], &adapters) < 0 {
			swap_indices(mut order, j, j - 1)
			j--
		}
	}
	mut sorted := []string{}
	mut display_order := []u64{}
	for index in order {
		sorted << sanitized[index].clone()
		display_order << u64(index)
	}
	return PathList{ paths: sorted, order: display_order, adapters: adapters }
}

fn swap_indices(mut values []int, a int, b int) {
	old := values[a]
	values[a] = values[b]
	values[b] = old
}

pub fn paths_copy(paths &PathList) []string { return paths.paths.clone() }

pub fn ordered_paths(paths &PathList) []string {
	mut indices := []int{len: paths.paths.len, init: index}
	for i in 1 .. indices.len {
		mut j := i
		for j > 0 && paths.order[indices[j]] < paths.order[indices[j - 1]] {
			swap_indices(mut indices, j, j - 1)
			j--
		}
	}
	mut result := []string{}
	for index in indices { result << paths.paths[index].clone() }
	return result
}

pub fn path_list_equal(a &PathList, b &PathList) bool {
	if a.paths.len != b.paths.len { return false }
	for i, path in a.paths { if a.adapters.compare(&path, &b.paths[i]) != 0 { return false } }
	return true
}

fn path_key(paths &PathList) string {
	mut result := ''
	for path in paths.paths {
		key := paths.adapters.key(&path)
		result += '${key.len}:${key}'
	}
	return result
}

pub fn serialize_paths(paths &PathList) SerializedPathList {
	mut order := []string{}
	for i in paths.order { order << i.str() }
	mut serialized := ''
	for path in paths.paths {
		if serialized.len > 0 { serialized += '\n' }
		serialized += path
	}
	return SerializedPathList{ paths: serialized, order: order.join(',') }
}

pub fn deserialize_paths(serialized &SerializedPathList) PathList {
	return deserialize_paths_with_adapters(serialized, PathAdapters{})
}

pub fn deserialize_paths_with_adapters(serialized &SerializedPathList, adapters PathAdapters) PathList {
	mut paths := if serialized.paths.len == 0 { []string{} } else { serialized.paths.split('\n') }
	mut order := []u64{}
	for part in serialized.order.split(',') {
		value := strconv.parse_uint(part, 10, 64) or { continue }
		order << value
	}
	mut sorted := true
	for i in 1 .. paths.len {
		if compare_path_indices(&paths, i, i - 1, &adapters) < 0 { sorted = false }
	}
	if !sorted || order.len != paths.len {
		order = []u64{len: paths.len, init: u64(index)}
		mut indices := []int{len: paths.len, init: index}
		for i in 1 .. indices.len {
			mut j := i
			for j > 0 && compare_path_indices(&paths, indices[j], indices[j - 1], &adapters) < 0 {
				swap_indices(mut indices, j, j - 1)
				j--
			}
		}
		mut sorted_paths := []string{}
		for i in indices { sorted_paths << paths[i].clone() }
		paths = sorted_paths.clone()
	}
	return PathList{ paths: paths, order: order, adapters: adapters }
}

pub struct DeltaClone implements IClone {
pub:
	path               string @[required]
	is_linked_worktree bool
	checkout_path      ?string @[json_null]
}

pub struct WorktreePaths implements IClone {
pub mut:
	folders      PathList
	mains        PathList
	delta_clones map[string]DeltaClone
}

pub struct PathPair implements IClone {
pub:
	main   string
	folder string
}

pub fn worktree_paths_from_folder_paths(folders &PathList) WorktreePaths {
	return WorktreePaths{ folders: folders.clone(), mains: folders.clone() }
}

pub fn worktree_paths_from_lists(mains PathList, folders PathList) !WorktreePaths {
	if mains.paths.len != folders.paths.len {
		return error('main_worktree_paths has ${mains.paths.len} entries but folder_paths has ${folders.paths.len}')
	}
	return WorktreePaths{ mains: mains, folders: folders }
}

pub fn ordered_pairs(paths &WorktreePaths) []PathPair {
	mains := ordered_paths(&paths.mains)
	folders := ordered_paths(&paths.folders)
	mut result := []PathPair{}
	for i, folder in folders {
		if i >= mains.len { break }
		result << PathPair{ main: mains[i].clone(), folder: folder.clone() }
	}
	return result
}

pub fn worktree_paths_equal(a &WorktreePaths, b &WorktreePaths) bool {
	left := ordered_pairs(a)
	right := ordered_pairs(b)
	if left.len != right.len || a.delta_clones.len != b.delta_clones.len { return false }
	for i, pair in left {
		if a.folders.adapters.compare(&pair.folder, &right[i].folder) != 0 || a.mains.adapters.compare(&pair.main, &right[i].main) != 0 {
			return false
		}
	}
	for key, clone in a.delta_clones {
		other_key := equivalent_map_key(&b.delta_clones, &key, &a.folders.adapters) or { return false }
		other_clone := b.delta_clones[other_key].clone()
		if !delta_clone_equal(&clone, &other_clone, &a.folders.adapters) { return false }
	}
	return true
}

pub fn with_delta_clones(mut paths WorktreePaths, clones map[string]DeltaClone) {
	paths.delta_clones = map[string]DeltaClone{}
	for key, clone in clones {
		if path_list_contains(&paths.folders, &key) {
			stored_key := equivalent_map_key(&paths.delta_clones, &key, &paths.folders.adapters) or { key.clone() }
			paths.delta_clones[stored_key] = clone.clone()
		}
	}
	drop_owned(clones)
}

pub fn serialized_delta_clones(paths &WorktreePaths) OptionalText {
	if paths.delta_clones.len == 0 { return OptionalText{} }
	keys := paths.delta_clones.keys()
	mut indices := []int{len: keys.len, init: index}
	for i in 1 .. indices.len {
		mut j := i
		for j > 0 && compare_path_indices(&keys, indices[j], indices[j - 1], &paths.folders.adapters) < 0 {
			swap_indices(mut indices, j, j - 1)
			j--
		}
	}
	mut fields := []string{}
	for index in indices {
		key := keys[index].clone()
		clone := paths.delta_clones[key].clone()
		fields << '${json2.encode(key)}:${json2.encode(clone)}'
	}
	return some_text('{${fields.join(',')}}')
}

pub fn with_serialized_delta_clones(mut paths WorktreePaths, value &OptionalText) []string {
	paths.delta_clones = map[string]DeltaClone{}
	if !has_text(value) { return []string{} }
	clones := json2.decode_standard[map[string]DeltaClone](optional_text_copy(value), strict: true) or {
		message := err.msg()
		paths.folders.adapters.log_error(&message)
		return [message]
	}
	with_delta_clones(mut paths, clones)
	return []string{}
}

pub struct WorktreePathColumns implements IClone {
pub:
	folder_paths              OptionalText
	folder_paths_order        OptionalText
	main_worktree_paths       OptionalText
	main_worktree_paths_order OptionalText
	delta_clones              OptionalText
	path_adapters             PathAdapters
}

fn paths_from_columns(paths &OptionalText, order &OptionalText, adapters PathAdapters) PathList {
	if !has_text(paths) { return PathList{ adapters: adapters } }
	return deserialize_paths_with_adapters(&SerializedPathList{ paths: optional_text_copy(paths), order: optional_text_copy(order) }, adapters)
}

pub fn worktree_paths_from_columns(columns WorktreePathColumns) WorktreePaths {
	folders := paths_from_columns(&columns.folder_paths, &columns.folder_paths_order, columns.path_adapters)
	mains := paths_from_columns(&columns.main_worktree_paths, &columns.main_worktree_paths_order, columns.path_adapters)
	mut result := worktree_paths_from_lists(mains, folders) or { WorktreePaths{ folders: PathList{ adapters: columns.path_adapters }, mains: PathList{ adapters: columns.path_adapters } } }
	// Corrupt list lengths become empty paths. Invalid delta JSON logs and is ignored.
	diagnostics := with_serialized_delta_clones(mut result, &columns.delta_clones)
	drop_owned(diagnostics)
	return result
}

pub fn add_worktree_path(mut paths WorktreePaths, main &string, folder &string) {
	mut pairs := ordered_pairs(paths)
	for i, pair in pairs {
		if paths.mains.adapters.compare(&pair.main, main) == 0 && paths.folders.adapters.compare(&pair.folder, folder) == 0 {
			return
		}
		if paths.folders.adapters.compare(&pair.folder, folder) == 0 {
			pairs[i] = PathPair{ main: main.clone(), folder: folder.clone() }
			replace_pairs(mut paths, &pairs)
			return
		}
	}
	pairs << PathPair{ main: main.clone(), folder: folder.clone() }
	replace_pairs(mut paths, &pairs)
}

pub fn remove_main_path(mut paths WorktreePaths, main &string) {
	mut pairs := []PathPair{}
	for pair in ordered_pairs(paths) {
		if paths.mains.adapters.compare(&pair.main, main) != 0 { pairs << pair.clone() }
	}
	replace_pairs(mut paths, &pairs)
	clones := paths.delta_clones.clone()
	with_delta_clones(mut paths, clones)
}

fn replace_pairs(mut paths WorktreePaths, pairs &[]PathPair) {
	mut mains := []string{}
	mut folders := []string{}
	for pair in pairs {
		mains << pair.main.clone()
		folders << pair.folder.clone()
	}
	paths.mains = path_list_with_adapters(mains, paths.mains.adapters)
	paths.folders = path_list_with_adapters(folders, paths.folders.adapters)
}

fn path_file_name(path &string) ?string {
	components := posix_components(path)
	if components.len == 0 || components.last().kind != 4 { return none }
	return components.last().text.clone()
}

fn path_parent(path &string) ?string {
	components := posix_components(path)
	if components.len == 0 || (components.len == 1 && components[0].kind == 1) { return none }
	mut parts := []string{}
	for i in 0 .. components.len - 1 {
		component := &components[i]
		parts << match component.kind {
			1 { '' }
			2 { '.' }
			3 { '..' }
			else { component.text.clone() }
		}
	}
	if parts.len == 1 && parts[0] == '' { return '/' }
	return parts.join('/')
}

fn linked_short_name(main &string, folder &string, adapters &PathAdapters) ?string {
	if adapters.compare(main, folder) == 0 { return none }
	project := adapters.file_name(main) or { return none }
	name := adapters.file_name(folder) or { return none }
	if name != project { return name }
	parent := adapters.parent(folder) or { return none }
	return adapters.file_name(&parent)
}

fn delta_short_name(clone &DeltaClone, folder &string, adapters &PathAdapters) ?string {
	mut checkout := folder.clone()
	if value := owned_optional(clone.checkout_path) { checkout = value }
	parent := adapters.parent(&clone.path) or { '' }
	namespace := adapters.file_name(&parent) or { '' }
	directory := adapters.file_name(&clone.path) or { return none }
	clone_name := directory.trim_string_right('.git')
	primary := !clone.is_linked_worktree && clone.checkout_path != none
	mut linked_name := ''
	if !primary {
		name := adapters.file_name(&checkout) or { return none }
		identity := if directory.starts_with('.') { parent.clone() } else { clone.path.clone() }
		identity_name := adapters.file_name(&identity) or { '' }
		checkout_parent := adapters.parent(&checkout) or { '' }
		parent_name := adapters.file_name(&checkout_parent) or { '' }
		linked_name = if (name == clone_name || name == identity_name) && parent_name.len > 0 {
			'${parent_name}/${name}'
		} else {
			name.clone()
		}
	}
	mut in_namespace := false
	mut ancestor := checkout.clone()
	for primary && namespace.len > 0 {
		name := adapters.file_name(&ancestor) or { '' }
		if name == namespace {
			in_namespace = true
			break
		}
		next := adapters.parent(&ancestor) or { break }
		if next == ancestor { break }
		ancestor = next
	}
	mut numbered := false
	if dash := clone_name.last_index('-') {
		suffix := clone_name[dash + 1..]
		numbered = suffix.len > 0 && suffix.bytes().all(it >= `0` && it <= `9`)
	}
	mut parts := []string{}
	if namespace.len > 0 { parts << namespace.clone() }
	if clone_name.len > 0 && (!in_namespace || numbered) { parts << clone_name.clone() }
	if linked_name.len > 0 { parts << linked_name }
	if parts.len == 0 { return none }
	return parts.join('/')
}

pub enum WorktreeKind {
	main
	linked
}

pub struct ThreadItemWorktreeInfo implements IClone {
pub mut:
	worktree_name       OptionalText
	full_path           string
	highlight_positions []int
	kind                WorktreeKind
	branch_name         OptionalText
}

// Derives worktree display info from a thread's stored path list.
pub fn worktree_info_from_thread_paths(paths &WorktreePaths, branch_names &map[string]string) []ThreadItemWorktreeInfo {
	mut infos := []ThreadItemWorktreeInfo{}
	mut unique_mains := map[string]bool{}
	mut linked_projects := []string{}
	for pair in ordered_pairs(paths) {
		unique_mains[paths.mains.adapters.key(&pair.main)] = true
		mut branch := OptionalText{}
		if branch_key := equivalent_map_key(branch_names, &pair.folder, &paths.folders.adapters) {
			branch = some_text(branch_names[branch_key].clone())
		}
		if paths.folders.adapters.compare(&pair.main, &pair.folder) != 0 {
			mut short := ''
			mut has_delta_name := false
			if clone_key := equivalent_map_key(&paths.delta_clones, &pair.folder, &paths.folders.adapters) {
				clone := paths.delta_clones[clone_key].clone()
				if name := delta_short_name(&clone, &pair.folder, &paths.folders.adapters) {
					short = name
					has_delta_name = true
				}
			}
			if !has_delta_name {
				short = linked_short_name(&pair.main, &pair.folder, &paths.folders.adapters) or { '' }
			}
			linked_projects << paths.mains.adapters.file_name(&pair.main) or { '' }
			infos << ThreadItemWorktreeInfo{ worktree_name: some_text(short), full_path: pair.folder.clone(), kind: .linked, branch_name: branch }
		} else {
			name := paths.folders.adapters.file_name(&pair.folder) or { continue }
			infos << ThreadItemWorktreeInfo{ worktree_name: some_text(name), full_path: pair.folder.clone(), kind: .main, branch_name: branch }
		}
	}
	mut same_name := infos.len > 1
	for info in infos {
		if !optional_text_equal(&info.worktree_name, &infos[0].worktree_name) { same_name = false }
	}
	if unique_mains.len > 1 && !same_name {
		mut linked_index := 0
		for mut info in infos {
			if info.kind != .linked { continue }
			if has_text(&info.worktree_name) {
				info.worktree_name = some_text('${linked_projects[linked_index]}:${optional_text_copy(&info.worktree_name)}')
			}
			linked_index++
		}
	}
	return infos
}
