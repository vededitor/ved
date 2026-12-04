// SPDX-License-Identifier: GPL-3.0-or-later
module eslintadapter

import json2
import time

pub enum EslintConfigKind { flat legacy }

pub struct EslintSettingsOverrides implements Owned, IClone {
pub:
	use_flat_config ?bool
	experimental_use_flat_config ?bool
}

pub fn ancestor_directories(worktree_root &string, requested_file ?string) []string {
	return ancestor_directories_for(worktree_root, requested_file, native_path_flavor())
}

fn ancestor_directories_for(worktree_root &string, requested_file ?string, flavor PathFlavor) []string {
	mut start := worktree_root.clone()
	if file := requested_file {
		if path_starts_with_for(&file, worktree_root, flavor) {
			start = parent_path_for(&file, flavor) or { worktree_root.clone() }
		}
	}
	mut directories := []string{}
	mut current := start
	for path_starts_with_for(&current, worktree_root, flavor) {
		directories << current.clone()
		next := parent_path_for(&current, flavor) or { break }
		current = next
	}
	return directories
}

pub fn flat_config_file_names(version ?Version) []string {
	if actual := version {
		if actual.major >= 10 {
			return ['eslint.config.js'.to_owned(), 'eslint.config.mjs'.to_owned(), 'eslint.config.cjs'.to_owned(), 'eslint.config.ts'.to_owned(), 'eslint.config.cts'.to_owned(), 'eslint.config.mts'.to_owned()]
		}
		if actual.major == 9 || (actual.major == 8 && actual.minor >= 57) {
			return ['eslint.config.js'.to_owned(), 'eslint.config.mjs'.to_owned(), 'eslint.config.cjs'.to_owned()]
		}
		if actual.major == 8 && actual.minor >= 21 {
			return ['eslint.config.js'.to_owned()]
		}
	}
	return []string{}
}

pub fn find_eslint_config_kind(worktree_root &string, requested_file ?string, version ?Version, fs &FileSystem) ?EslintConfigKind {
	flat_names := flat_config_file_names(version)
	for directory in ancestor_directories(worktree_root, requested_file) {
		for name in flat_names {
			path := path_join(&directory, name)
			if fs.is_file(&path) { return .flat }
		}
		for name in ['.eslintrc', '.eslintrc.js', '.eslintrc.cjs', '.eslintrc.yaml', '.eslintrc.yml', '.eslintrc.json'] {
			path := path_join(&directory, name)
			if fs.is_file(&path) { return .legacy }
		}
	}
	return none
}

pub fn eslint_settings_overrides_for(version ?Version, config_kind ?EslintConfigKind) EslintSettingsOverrides {
	// vscode-eslint 3.x handles active-file discovery and working directories.
	// Only ESLint 8.21–8.56 flat configuration needs the experimental switch;
	// ESLint 9 legacy configuration needs useFlatConfig=false. Defer all other
	// cases to the server's own defaults.
	actual := version or { return EslintSettingsOverrides{} }
	kind := config_kind or { return EslintSettingsOverrides{} }
	if kind == .flat && actual.major == 8 && actual.minor >= 21 && actual.minor < 57 {
		return EslintSettingsOverrides{ experimental_use_flat_config: true }
	}
	if kind == .legacy && actual.major == 9 {
		return EslintSettingsOverrides{ use_flat_config: false }
	}
	return EslintSettingsOverrides{}
}

pub fn (overrides EslintSettingsOverrides) apply_to(mut workspace_configuration json2.Any) {
	if mut workspace_configuration is map[string]json2.Any {
		if flat := overrides.use_flat_config {
			workspace_configuration['useFlatConfig'] = json2.Any(flat)
		}
		if experimental_flat := overrides.experimental_use_flat_config {
			if existing := workspace_configuration['experimental'] {
				mut experimental := clone_json(&existing)
				if mut experimental is map[string]json2.Any {
					experimental['useFlatConfig'] = json2.Any(experimental_flat)
				}
				workspace_configuration['experimental'] = experimental
			} else {
				workspace_configuration['experimental'] = json2.Any({
					'useFlatConfig': json2.Any(experimental_flat)
				})
			}
		}
	}
}

pub fn find_eslint_version(delegate &LspDelegate, worktree_root &string, requested_file ?string) !VersionLookup {
	package := 'eslint'
	for directory in ancestor_directories(worktree_root, requested_file) {
		modules := path_join(&directory, 'node_modules')
		found := delegate.read_package_installed_version(&modules, &package)!
		if version := found.value {
			return VersionLookup{ value: version }
		}
	}
	fallback := delegate.npm_package_installed_version(&package)!
	if installed := fallback.value {
		return VersionLookup{ value: installed.version }
	}
	return VersionLookup{}
}

// Native Windows uses backslashes; Unix leaves the path spelling unchanged.
pub fn normalize_path_separators(path &string) string {
	$if windows {
        owned := OwnedPath{ value: path.replace('/', '\\') }
        return string(owned.value).to_owned()
    } $else { return string(*path).to_owned() }
}

fn clone_json(value &json2.Any) json2.Any {
	match value {
		map[string]json2.Any {
			mut object := map[string]json2.Any{}
			for key, child in value { object[key.clone()] = clone_json(&child) }
			return json2.Any(object)
		}
		[]json2.Any {
			mut items := []json2.Any{}
			for child in value { items << clone_json(&child) }
			return json2.Any(items)
		}
		string { return json2.Any(value.clone()) }
		bool { return json2.Any(value) }
f64 { return json2.Any(value) }
f32 { return json2.Any(value) }
i64 { return json2.Any(value) }
int { return json2.Any(value) }
i32 { return json2.Any(value) }
i16 { return json2.Any(value) }
i8 { return json2.Any(value) }
u64 { return json2.Any(value) }
u32 { return json2.Any(value) }
u16 { return json2.Any(value) }
u8 { return json2.Any(value) }
time.Time { return json2.Any(value) }
json2.Null { return json2.Any(value) }
	}
}

struct OwnedPath {
    value string
}
