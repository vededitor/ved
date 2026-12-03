// SPDX-License-Identifier: GPL-3.0-or-later
module settingsstore

// BEGIN settings_store source comments L672-L685
// Reverse the sorted local paths to list highest precedence first. This UI list
// intentionally ignores profiles, OS overrides, release-channel overrides, global
// settings and extension settings, matching the source exclusions.
// END settings_store source comments
pub fn (store &SettingsStore) get_all_files() []SettingsFile {
	mut files := []SettingsFile{}
	// BTreeMap path order is reversed so the deepest/highest precedence is first.
	for index := store.locals.len - 1; index >= 0; index-- {
		local := &store.locals[index]
		files << SettingsFile{ kind: .project, worktree_id: local.worktree_id, path: local.path.clone() }
	}
	if store.server_settings.len > 0 { files << SettingsFile{ kind: .server } }
	// The upstream UI list intentionally omits profiles, OS/release overrides,
	// global settings, and extension settings.
	if store.user_settings.len > 0 { files << SettingsFile{ kind: .user } }
	files << SettingsFile{ kind: .default_file }
	return files
}

pub fn (store &SettingsStore) get_content_for_file(file &SettingsFile) ?Content {
	match file.kind {
		.default_file { return store.default_settings.get().clone() }
		.user {
			if store.user_settings.len > 0 { return store.user_settings[0].content.clone() }
		}
		.global {
			if store.global_settings.len > 0 { return store.global_settings[0].clone() }
		}
		.server {
			if store.server_settings.len > 0 { return store.server_settings[0].clone() }
		}
		.project {
			index, found := store.local_index(file.worktree_id, &file.path)
			if found { return store.locals[index].content.clone() }
		}
	}
	return none
}

pub fn (store &SettingsStore) get_overrides_for_field(target &SettingsFile, pick fn (&Content) ?Json) []SettingsFile {
	files := store.get_all_files()
	mut found := false
	mut overrides := []SettingsFile{}
	for index := files.len - 1; index >= 0; index-- {
		file := &files[index]
		if !found {
			found = same_file(file, target)
			continue
		}
		if unrelated_project(file, target) { continue }
		if content := store.get_content_for_file(file) {
			if _ := pick(&content) { overrides << file.clone() }
		}
	}
	return overrides
}

// BEGIN settings_store source comments L726-L726
// A local-file query must skip settings from a different worktree or from a
// directory that is not an ancestor of the queried path.
// END settings_store source comments
// BEGIN settings_store source comments L791-L791
// When walking fallback values for a local file, enforce the same worktree and
// component-aware ancestor restriction as the override query.
// END settings_store source comments
fn unrelated_project(file &SettingsFile, target &SettingsFile) bool {
	// Local queries must not see unrelated worktrees or sibling directories.
	return file.kind == .project && target.kind == .project
		&& (file.worktree_id != target.worktree_id || !path_starts_with(&target.path, &file.path))
}

// Search the target and every lower-precedence eligible file. Missing values
// ultimately return Default plus no value, even if the target was not in the list.
// BEGIN settings_store source comments L741-L744
// Search the requested file and lower-precedence files for the first field value.
// If every file lacks it, return Default with an empty values array.
// END settings_store source comments
pub fn (store &SettingsStore) get_value_from_file(target &SettingsFile, pick fn (&Content) ?Json) FieldValue {
	return store.get_value_from_file_inner(target, pick, true)
}

// Excluding the target reveals the value it would override.
// BEGIN settings_store source comments L753-L754
// Search the value that the target file overrides by excluding that target file.
// END settings_store source comments
pub fn (store &SettingsStore) get_value_up_to_file(target &SettingsFile, pick fn (&Content) ?Json) FieldValue {
	return store.get_value_from_file_inner(target, pick, false)
}

// BEGIN settings_store source comments L769-L772
// TODO(settings_ui): Add contextual override metadata for saturating booleans or
// extended arrays whose behavior differs from replacement. TODO: cache the file
// list when suitable invalidation exists.
// END settings_store source comments
fn (store &SettingsStore) get_value_from_file_inner(target &SettingsFile, pick fn (&Content) ?Json, include_target bool) FieldValue {
	// TODO(settings_ui): Some fields saturate or extend instead of overriding;
	// preserve the source UI policy until it gains contextual override metadata.
	// TODO(settings_ui): Cache the file list when an invalidation policy exists.
	files := store.get_all_files()
	mut found := false
	for file in files {
		if !found && file.kind != .default_file {
			if !same_file(&file, target) { continue }
			found = true
			if !include_target { continue }
		}
		if unrelated_project(&file, target) { continue }
		if content := store.get_content_for_file(&file) {
			if value := pick(&content) { return FieldValue{ file: file.clone(), values: [value] } }
		}
	}
	return FieldValue{ file: SettingsFile{ kind: .default_file } }
}
