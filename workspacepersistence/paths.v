// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

import strconv

struct IndexedPath {
	path            string
	index           u64
	source_position int
}

// Supporting value implementation of the sibling util::PathList DTO. Its sorted
// path sequence determines identity; order is used only to recover display order.
// Native paths supplied here are already SanitizedPath values, matching the
// project bridge contract. No filesystem access or canonicalization is invented.
pub fn new_path_list(paths []string) PathList {
	mut indexed := []IndexedPath{}
	for index, path in paths { indexed << IndexedPath{ path: path.clone(), index: u64(index) } }
	indexed.sort_with_compare(fn (a &IndexedPath, b &IndexedPath) int {
		comparison := native_path_compare(a.path, b.path)
		if comparison != 0 { return comparison }
		return if a.index < b.index {
			-1
		} else if a.index > b.index {
			1
		} else {
			0
		}
	})
	mut sorted := []string{}
	mut order := []u64{}
	for entry in indexed {
		sorted << entry.path
		order << entry.index
	}
	return PathList{ paths: sorted, order: order }
}

pub fn (paths &PathList) is_empty() bool { return paths.paths.len == 0 }

pub fn (paths &PathList) same_paths(other PathList) bool {
	if paths.paths.len != other.paths.len { return false }
	for index, path in paths.paths {
		if native_path_compare(path, other.paths[index]) != 0 { return false }
	}
	return true
}

pub fn (paths &PathList) ordered_paths() []string {
	mut indexed := []IndexedPath{}
	for index, path in paths.paths {
		if index >= paths.order.len { break }
		indexed << IndexedPath{ path: path.clone(), index: paths.order[index], source_position: index }
	}
	indexed.sort_with_compare(fn (a &IndexedPath, b &IndexedPath) int {
		return if a.index < b.index {
			-1
		} else if a.index > b.index {
			1
		} else {
			a.source_position - b.source_position
		}
	})
	return indexed.map(it.path)
}

pub fn (paths &PathList) serialize() SerializedPathList {
	mut serialized := ''
	for path in paths.paths {
		if serialized != '' { serialized += '\n' }
		serialized += path_to_string_lossy(path)
	}
	return SerializedPathList{ paths: serialized, order: paths.order.map(it.str()).join(',') }
}

pub fn deserialize_path_list(value SerializedPathList) PathList {
	mut paths := if value.paths == '' { []string{} } else { value.paths.split('\n') }
	mut order := []u64{}
	for part in value.order.split(',') {
		if part == '' || part.starts_with('-') || part.trim_space() != part { continue }
		index := strconv.parse_uint(part, 10, 64) or { continue }
		order << index
	}
	mut sorted := true
	for i in 1 .. paths.len {
		if native_path_compare(paths[i - 1], paths[i]) > 0 {
			sorted = false
			break
		}
	}
	if !sorted || order.len != paths.len {
		order.clear()
		for i in 0 .. paths.len { order << u64(i) }
		paths.sort_with_compare(fn (a &string, b &string) int { return native_path_compare(a, b) })
	}
	return PathList{ paths: paths, order: order }
}

// Rust: persistence.rs:70
pub fn contains_wsl_path(paths PathList) bool {
	$if windows {
		for path in paths.paths {
			mut unc := path.replace('/', '\\')
			if unc.starts_with('\\\\?\\UNC\\') {
				unc = unc[8..]
			} else if unc.starts_with('\\\\') {
				unc = unc[2..]
			} else {
				continue
			}
			parts := unc.split('\\')
			if parts.len >= 2 && parts[0] in ['wsl$', 'wsl.localhost'] && parts[1] != '' {
				return true
			}
		}
	}
	return false
}

// RelPath::from_unix_str is a sibling dependency. This value projection keeps
// its path validity checks before accepting restored toolchain scopes.
fn relative_unix_path(path &string) !string {
	mut normalized := path.clone()
	for normalized.starts_with('./') { normalized = normalized[2..] }
	for normalized.ends_with('/') && normalized.len > 1 {
		normalized = normalized[..normalized.len - 1]
	}
	if normalized.starts_with('/') { return error('Invalid relative Unix path: ${path}') }
	if normalized == '' { return '' }
	for component in normalized.split('/') {
		if component == '' || component == '.' || component == '..' {
			return error('Invalid normalized relative path: ${path}')
		}
	}
	return normalized
}

// std::path::Path equality/order compare components, not the entire byte string.
// Keep interior ParentDir components and ignore repeated separators/CurDir.
fn native_path_components(path &string) []string {
	mut text := path.clone()
	mut result := []string{}
	$if windows {
		text = text.replace('\\', '/')
		if text.len >= 2 && text[1] == `:` {
			result << '0:disk:${text[..1].to_upper()}'
			text = text[2..]
		} else if text.starts_with('//') {
			parts := text[2..].split('/')
			if parts.len >= 2 {
				result << '0:unc:${parts[0]}:${parts[1]}'
				text = '/' + parts[2..].join('/')
			}
		}
	}
	if text.starts_with('/') {
		result << '1:'
	} else if text == '.' || text.starts_with('./') {
		result << '2:'
	}
	for component in text.split('/') {
		if component == '' || component == '.' { continue }
		result << if component == '..' { '3:' } else { '4:${component}' }
	}
	return result
}

fn native_path_compare(a &string, b &string) int {
	left := native_path_components(a)
	right := native_path_components(b)
	limit := if left.len < right.len { left.len } else { right.len }
	for index in 0 .. limit {
		if left[index] != right[index] { return if left[index] < right[index] { -1 } else { 1 } }
	}
	return if left.len < right.len {
		-1
	} else if left.len > right.len {
		1
	} else {
		0
	}
}

fn native_path_identity_key(path &string) string {
	components := native_path_components(path)
	mut key := '${components.len}:'
	for component in components { key += '${component.len}:${component}' }
	return key
}

// PathBuf is byte preserving on Unix; the persisted textual PathList uses
// Rust's lossy UTF-8 conversion and the SQL Path bindings remain raw bytes.
fn path_to_string_lossy(path &string) string {
	text := path.clone()
	mut bytes := []u8{}
	mut index := 0
	for index < text.len {
		first := text[index]
		if first < 0x80 {
			bytes << first
			index++
			continue
		}
		length := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if length == 0 {
			bytes << [u8(0xef), 0xbf, 0xbd]
			index++
			continue
		}
		mut consumed := 1
		for consumed < length && index + consumed < text.len {
			value := text[index + consumed]
			mut valid := value >= 0x80 && value <= 0xbf
			if consumed == 1 {
				if first == 0xe0 { valid = value >= 0xa0 && value <= 0xbf }
				if first == 0xed { valid = value >= 0x80 && value <= 0x9f }
				if first == 0xf0 { valid = value >= 0x90 && value <= 0xbf }
				if first == 0xf4 { valid = value >= 0x80 && value <= 0x8f }
			}
			if !valid { break }
			consumed++
		}
		if consumed == length {
			bytes << text[index..index + length].bytes()
		} else {
			bytes << [u8(0xef), 0xbf, 0xbd]
		}
		index += consumed
	}
	return bytes.bytestr()
}
