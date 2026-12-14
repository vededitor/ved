// SPDX-License-Identifier: GPL-3.0-or-later
module threadmetadatastore

// POSIX Path/PathBuf compares components and keeps its original spelling for
// display/serialization. Other native path platforms supply these
// operations, including dunce::simplified for SanitizedPath on Windows.
pub struct PathAdapters {
pub:
	sanitize  fn (string) string        = posix_sanitize
	compare   fn (&string, &string) int = posix_path_compare
	key       fn (&string) string       = posix_path_key
	file_name fn (&string) ?string      = path_file_name
	parent    fn (&string) ?string      = path_parent
	log_error fn (&string)              = default_path_log_error
}

fn default_path_log_error(message &string) { eprintln(*message) }

fn posix_sanitize(path string) string { return path }

struct PathComponent implements IClone {
	kind int
	text string
}

fn posix_components(path &string) []PathComponent {
	mut result := []PathComponent{}
	rooted := path.starts_with('/')
	if rooted { result << PathComponent{ kind: 1 } }
	for i, value in path.split('/') {
		mut kind := 0
		if value.len > 0 {
			if value == '.' {
				if !rooted && i == 0 { kind = 2 }
			} else if value == '..' {
				kind = 3
			} else {
				kind = 4
			}
		}
		if kind > 0 {
			result << PathComponent{ kind: kind, text: if kind == 4 { value.clone() } else { '' } }
		}
	}
	return result
}

fn compare_path_indices(paths &[]string, a int, b int, adapters &PathAdapters) int {
	left := paths[a].clone()
	right := paths[b].clone()
	return adapters.compare(&left, &right)
}

pub fn posix_path_compare(a &string, b &string) int {
	left := posix_components(a)
	right := posix_components(b)
	for i, component in left {
		if i >= right.len { return 1 }
		if component.kind < right[i].kind { return -1 }
		if component.kind > right[i].kind { return 1 }
		if component.text < right[i].text { return -1 }
		if component.text > right[i].text { return 1 }
	}
	return if left.len < right.len { -1 } else { 0 }
}

pub fn posix_path_key(path &string) string {
	mut key := ''
	for component in posix_components(path) {
		key += '${component.kind}:${component.text.len}:${component.text}'
	}
	return key
}

pub fn path_list_contains(paths &PathList, path &string) bool {
	for value in paths.paths { if paths.adapters.compare(&value, path) == 0 { return true } }
	return false
}

fn equivalent_map_key[T](values &map[string]T, path &string, adapters &PathAdapters) ?string {
	for key in values.keys() { if adapters.compare(&key, path) == 0 { return key.clone() } }
	return none
}

fn delta_clone_equal(a &DeltaClone, b &DeltaClone, adapters &PathAdapters) bool {
	if a.is_linked_worktree != b.is_linked_worktree || adapters.compare(&a.path, &b.path) != 0 {
		return false
	}
	if (a.checkout_path == none) != (b.checkout_path == none) { return false }
	if a.checkout_path == none { return true }
	left := owned_optional(a.checkout_path) or { return false }
	right := owned_optional(b.checkout_path) or { return false }
	return adapters.compare(&left, &right) == 0
}
