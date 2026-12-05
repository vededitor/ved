// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

import sync.arc

pub struct PathInclusionMatcher {
pub:
	included []PathHandle
	query    arc.Arc[SearchQuery]
}

pub fn new_path_inclusion_matcher(query arc.Arc[SearchQuery]) PathInclusionMatcher {
	mut included := []PathHandle{}
	if query.get().filters_path {
		for pattern in query.get().include_patterns {
			if prefix := query.get().backend.partition_glob(&pattern) {
				mut duplicate := false
				for existing in included {
					if existing.compare(&prefix) == 0 {
						duplicate = true
						break
					}
				}
				if !duplicate {
					included << prefix
				} else {
					drop_owned(prefix)
				}
			}
		}
	}
	included.sort_with_compare(fn (a &PathHandle, b &PathHandle) int { return a.compare(b) })
	return PathInclusionMatcher{ included: included, query: query }
}

pub fn (matcher &PathInclusionMatcher) should_scan_gitignored_dir(entry &Entry, snapshot &WorktreeSnapshot, settings &WorktreeSettings) bool {
	if !entry.ignored || entry.kind != .unloaded_directory { return false }
	query := matcher.query.get()
	if !query.include_ignored || settings.is_path_excluded(&entry.path) { return false }
	if !query.filters_path { return true }
	if matcher.path_is_definitely_excluded(&entry.path, snapshot) { return false }
	if matcher.included.len == 0 { return true }
	mut absolute := []PathHandle{}
	defer { drop_owned(absolute) }
	for index in 0 .. matcher.included.len {
		prefix := &matcher.included[index]
		if prefix.is_absolute() {
			if absolute.len == 0 { absolute << snapshot.abs_path.join(&entry.path) }
			candidate := absolute[0].clone()
			included := prefix.starts_with(&candidate) || candidate.starts_with(prefix)
			drop_owned(candidate)
			if included { return true }
		} else if relative := prefix.to_relative(snapshot.path_style) {
			if snapshot.abs_path.relative_starts_with(&relative, &entry.path) || snapshot.abs_path.relative_starts_with(&entry.path, &relative) {
				return true
			}
		}
	}
	return false
}

pub fn (matcher &PathInclusionMatcher) path_is_definitely_excluded(path &string, snapshot &WorktreeSnapshot) bool {
	query := matcher.query.get()
	if query.exclude_patterns.len == 0 { return false }
	mut current := if query.match_full_paths {
		snapshot.abs_path.relative_join(&snapshot.root_name, path)
	} else {
		path.clone()
	}
	defer { drop_owned(current) }
	for {
		if query.backend.match_exclusion(&current) { return true }
		if parent := snapshot.abs_path.relative_parent(&current) {
			current = parent
		} else {
			return false
		}
	}
	return false
}

pub fn is_utf8_prefix(bytes &[]u8) bool {
	mut offset := 0
	for offset < bytes.len {
		first := bytes[offset]
		if first < 0x80 {
			offset++
			continue
		}
		width := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			return false
		}
		for index in 1 .. width {
			if offset + index >= bytes.len { return true }
			byte := bytes[offset + index]
			if byte < 0x80 || byte > 0xbf { return false }
			if index == 1 && ((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte > 0x9f) || (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte > 0x8f)) {
				return false
			}
		}
		offset += width
	}
	return true
}

pub fn path_key_sort_key(buffer &Buffer, mut services ProjectServices) SortKey {
	info := services.buffer_info(buffer)
	key := if info.file.len > 0 {
		SortKey{ has_file: true, worktree_id: u64(info.file[0].worktree_id), path: info.file[0].path.clone() }
	} else {
		SortKey{ unnamed_id: buffer.remote_id.str() }
	}
	drop_owned(info)
	return key
}

struct SortableBuffer {
	key     SortKey
	buffer  Buffer
	ordinal int
}

fn sorted_buffers(buffers []Buffer, mut services ProjectServices) []Buffer {
	mut sorting := []SortableBuffer{}
	for ordinal in 0 .. buffers.len {
		buffer := &buffers[ordinal]
		key := path_key_sort_key(buffer, mut services)
		sorting << SortableBuffer{ key: key, buffer: buffer.clone(), ordinal: ordinal }
	}
	drop_owned(buffers)
	sorting.sort_with_compare(fn (a &SortableBuffer, b &SortableBuffer) int {
		if a.key.before(&b.key) { return -1 }
		if b.key.before(&a.key) { return 1 }
		if a.ordinal < b.ordinal { return -1 }
		if a.ordinal > b.ordinal { return 1 }
		return 0
	})
	mut result := []Buffer{}
	for index in 0 .. sorting.len { result << sorting[index].buffer.clone() }
	drop_owned(sorting)
	return result
}

pub fn (search &Search) all_loaded_buffers(query &SearchQuery, mut services ProjectServices) []Buffer {
	mut buffers := []Buffer{}
	for index in 0 .. query.buffers.len {
		buffer := &query.buffers[index]
		info := services.buffer_info(buffer)
		defer { drop_owned(info) }
		if info.file.len > 0 {
			file := &info.file[0]
			if file.deleted || !query.backend.match_path(&file.path) { continue }
			if !query.include_ignored {
				if entry_id := info.entry_id {
					if ignored := services.entry_ignored(&search.worktree_store, entry_id) {
						if ignored { continue }
					}
				}
			}
		}
		buffers << buffer.clone()
	}
	ordered := sorted_buffers(buffers, mut services)
	mut result := []Buffer{}
	mut previous := u64(0)
	mut has_previous := false
	for index in 0 .. ordered.len {
		buffer := &ordered[index]
		if has_previous && previous == buffer.entity_id { continue }
		previous = buffer.entity_id
		has_previous = true
		result << buffer.clone()
	}
	drop_owned(ordered)
	return result
}
