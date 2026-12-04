// SPDX-License-Identifier: GPL-3.0-or-later
module eslintadapter

import json2

pub struct LegacyDirectoryItem {
pub:
	directory string
	change_process_cwd bool
}
pub struct DirectoryItem {
pub mut:
	directory string
	not_cwd ?bool
}
pub struct PatternItem {
pub:
	pattern string
	not_cwd ?bool
}
pub enum ModeEnum { auto location }
pub struct ModeItem implements Owned {
pub:
	mode ModeEnum
}

pub type WorkingDirectory = string | LegacyDirectoryItem | DirectoryItem | PatternItem | ModeItem
pub type ResultWorkingDirectory = ModeItem | DirectoryItem

enum SelectionKind { absent mode directory }

pub fn determine_working_directory(uri Uri, working_directories []WorkingDirectory, workspace_folder_path string, glob_host &LspDelegate) ?ResultWorkingDirectory {
	return determine_working_directory_for(uri, working_directories, workspace_folder_path, glob_host, native_path_flavor())
}

fn determine_working_directory_for(uri Uri, working_directories []WorkingDirectory, workspace_folder_path string, glob_host &LspDelegate, flavor PathFlavor) ?ResultWorkingDirectory {
	separator := path_separator_for(flavor)
	source_file_path := uri_file_path(&uri)
	mut selected_kind := SelectionKind.absent
    mut selected_mode := ModeEnum.auto
    mut selected_path := ''.to_owned()
    mut selected_no_cwd := false
	for item in working_directories {
		mut directory := ?string(none)
		mut pattern := ?string(none)
		mut no_cwd := false
		match item {
			string { directory = normalize_separators_for(&item, flavor) }
			LegacyDirectoryItem {
				directory = normalize_separators_for(&item.directory, flavor)
				no_cwd = !item.change_process_cwd
			}
			DirectoryItem {
				directory = normalize_separators_for(&item.directory, flavor)
				no_cwd = item.not_cwd or { false }
			}
			PatternItem {
				pattern = normalize_separators_for(&item.pattern, flavor)
				no_cwd = item.not_cwd or { false }
			}
			ModeItem {
				selected_kind = .mode
                selected_mode = item.mode
                selected_path = ''.to_owned()
                continue
			}
		}
		mut item_value := ?string(none)
		if uri.scheme == 'file' {
			if file := clone_optional_string(&source_file_path) {
				if dir := directory {
					mut value := if path_is_absolute_for(&dir, flavor) { dir.clone() } else { path_join_for(&workspace_folder_path, &dir, flavor) }
					if !value.ends_with(separator) { value += separator }
					if path_starts_with_for(&file, &value, flavor) { item_value = value }
				} else if glob := pattern {
					if glob.len > 0 {
						mut value := if path_is_absolute_for(&glob, flavor) { glob.clone() } else { path_join_for(&workspace_folder_path, &glob, flavor) }
						if !value.ends_with(separator) { value += separator }
						item_value = match_glob_pattern_for(&value, &file, glob_host, flavor)
					}
				}
			}
		}
        if value := item_value {
            // Borrowed inspection of the previous Rust enum becomes scalar state,
            // avoiding a consuming option unwrap when a shorter match is ignored.
            if selected_kind != .directory || selected_path.len < value.len {
                selected_kind = .directory
                selected_path = value
                selected_no_cwd = no_cwd
            }
        }
    }
    return match selected_kind {
        .absent { none }
        .mode { ResultWorkingDirectory(ModeItem{ mode: selected_mode }) }
        .directory { ResultWorkingDirectory(DirectoryItem{ directory: selected_path, not_cwd: selected_no_cwd }) }
    }
}

pub fn match_glob_pattern(pattern &string, file_path &string, host &LspDelegate) ?string {
	return match_glob_pattern_for(pattern, file_path, host, native_path_flavor())
}

fn match_glob_pattern_for(pattern &string, file_path &string, host &LspDelegate, flavor PathFlavor) ?string {
	separator := path_separator_for(flavor)
	mut glob := new_glob_owner(host.compile_glob_literal_separator(pattern) or { return none })
	defer { glob.drop() }
	mut current := file_path.clone()
	mut matched := ?string(none)
	for {
		parent := parent_path_for(&current, flavor) or { break }
		mut prefix := parent.clone()
		if !prefix.ends_with(separator) { prefix += separator }
		if glob.matchers[0].is_match(&prefix) { matched = prefix }
		current = parent
	}
	return matched
}

// Preserve serde's untagged-variant order, including legacy objects before modern ones.
fn parse_working_directory(value &json2.Any) ?WorkingDirectory {
	match value {
		string { return WorkingDirectory(value.clone()) }
		map[string]json2.Any {
			if directory := value['directory'] {
				if directory is string {
					if change := value['changeProcessCWD'] {
						if change is bool {
							return WorkingDirectory(LegacyDirectoryItem{ directory: directory.clone(), change_process_cwd: change })
						}
					}
					if not_cwd := optional_json_bool(value, '!cwd') {
						return WorkingDirectory(DirectoryItem{ directory: directory.clone(), not_cwd: not_cwd.value })
					}
				}
			}
			if pattern := value['pattern'] {
				if pattern is string {
					if not_cwd := optional_json_bool(value, '!cwd') {
						return WorkingDirectory(PatternItem{ pattern: pattern.clone(), not_cwd: not_cwd.value })
					}
				}
			}
			if mode := value['mode'] {
				if mode is string {
					if mode == 'auto' { return WorkingDirectory(ModeItem{ mode: .auto }) }
					if mode == 'location' { return WorkingDirectory(ModeItem{ mode: .location }) }
				}
			}
		}
		else {}
	}
	return none
}

struct OptionalBool implements Copy { value ?bool }

fn optional_json_bool(value &map[string]json2.Any, key string) ?OptionalBool {
	if item := value[key] {
		if item is bool { return OptionalBool{ value: item } }
		if item is json2.Null { return OptionalBool{} }
		return none
	}
	return OptionalBool{}
}

fn parse_working_directories(value &json2.Any) ?[]WorkingDirectory {
	if value is []json2.Any {
		mut directories := []WorkingDirectory{}
		for item in value {
			parsed := parse_working_directory(&item) or { return none }
			directories << parsed
		}
		return directories
	}
	return none
}

fn working_directory_json(value &ResultWorkingDirectory) json2.Any {
	match value {
		ModeItem { return json2.Any({ 'mode': json2.Any(if value.mode == .auto { 'auto'.to_owned() } else { 'location'.to_owned() }) }) }
		DirectoryItem {
			mut output := {
				'directory': json2.Any(value.directory.clone())
				'!cwd': json2.Any(json2.Null{})
			}
			if flag := value.not_cwd { output['!cwd'] = json2.Any(flag) }
			return json2.Any(output)
		}
	}
}

struct GlobOwner implements Drop {
mut:
	matchers []GlobMatcher
	closed bool
}

fn new_glob_owner(matcher GlobMatcher) GlobOwner {
	return GlobOwner{ matchers: [matcher] }
}

@[markused]
fn (mut owner GlobOwner) drop() {
	if owner.closed { return }
	owner.closed = true
	for owner.matchers.len > 0 {
		matcher := owner.matchers.pop()
		drop_owned(matcher)
	}
	unsafe { owner.matchers.free() }
}

fn uri_file_path(uri &Uri) ?string {
    if uri.scheme == 'file' {
        if path := uri.file_path { return path.clone() }
    }
    return none
}
