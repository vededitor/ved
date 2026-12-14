// SPDX-License-Identifier: GPL-3.0-or-later
module extensionmanifest

import os
import modules.foundation.relpath
import sync.arc

pub interface Fs {
	is_file(path &string) bool
	is_dir(path &string) bool
	load(path &string) !string
	read_dir(path &string) ![]DirectoryEntry
}

// A directory stream can fail after earlier entries have already been applied.
// Preserve those per-entry errors separately from opening the directory itself.
pub struct DirectoryEntry implements Owned, IClone {
pub:
	path_value    string
	error_message ?string
}

pub fn (entry &DirectoryEntry) path() !string {
	if entry.error_message != none { return error(entry.error_message.clone()) }
	return entry.path_value.clone()
}

struct FsState {
	backend Fs
}

pub struct Filesystem implements Owned {
	state arc.Arc[FsState]
}

pub fn filesystem(backend Fs) Filesystem { return Filesystem{arc.new(FsState{backend})} }

pub fn (fs &Filesystem) clone() Filesystem { return Filesystem{fs.state.clone()} }

pub struct NativeFs {}

pub fn (_ &NativeFs) is_file(path &string) bool { return os.is_file(*path) }

pub fn (_ &NativeFs) is_dir(path &string) bool { return os.is_dir(*path) }

pub fn (_ &NativeFs) load(path &string) !string { return os.read_file(*path) }

pub fn (_ &NativeFs) read_dir(path &string) ![]DirectoryEntry {
	names := os.ls(*path)!
	mut result := []DirectoryEntry{}
	for name in names { result << DirectoryEntry{ path_value: os.join_path(*path, name) } }
	return result
}

// Tasks own cloned path text and the filesystem Arc until execution completes.
pub struct LoadTask implements Owned {
	fs   Filesystem
	path string
}

pub fn load_task(fs Filesystem, extension_dir &string) LoadTask {
	return LoadTask{fs, extension_dir.clone()}
}

pub fn (task LoadTask) run() !ExtensionManifest {
	return run_load(task.fs, task.path)
}

fn run_load(fs Filesystem, path string) !ExtensionManifest {
	manifest := load_now(&fs, &path) or {
		drop_owned(path)
		return err
	}
	// Parsing returns owned data, so the task's input path can end here.
	drop_owned(path)
	return manifest
}

pub fn load(fs Filesystem, extension_dir &string) !ExtensionManifest {
	return load_task(fs, extension_dir).run()
}

fn load_now(fs &Filesystem, extension_dir &string) !ExtensionManifest {
	name := native_utf8_file_name(extension_dir) or { return error('invalid extension name') }
	manifest_path := os.join_path(*extension_dir, 'extension.toml')
	backend := &fs.state.get().backend
	if backend.is_file(&manifest_path) {
		toml_content := backend.load(&manifest_path) or { return error('loading ${name} extension.toml, ${manifest_path}: ${err}') }
		return parse_loaded_manifest(toml_content, &name)
	}
	legacy_path := os.join_path(*extension_dir, 'extension.json')
	if backend.is_file(&legacy_path) {
		legacy_content := backend.load(&legacy_path) or { return error('loading ${name} extension.json, ${legacy_path}: ${err}') }
		return parse_loaded_old_manifest(legacy_content, &name)
	}
	return error('No extension manifest found for extension ${name}')
}

// Give each loaded string one owning scope across successful and failed parsing.
fn parse_loaded_manifest(content string, name &string) !ExtensionManifest {
	manifest := parse_manifest(&content) or { return error('Invalid extension.toml for extension ${*name}:\n${err}') }
	return manifest
}

fn parse_loaded_old_manifest(content string, name &string) !ExtensionManifest {
	old := parse_old_manifest(&content) or { return error('invalid extension.json for extension ${*name}: ${err}') }
	return manifest_from_old_manifest(old, name)
}

fn relative_path(path &string, root &string) !relpath.RelPathBuf {
	components := native_components(path)
	prefix := native_components(root)
	if prefix.len > components.len { return error('path is outside extension directory: ${*path}') }
	for index in 0 .. prefix.len {
		if components[index] != prefix[index] {
			return error('path is outside extension directory: ${*path}')
		}
	}
	text := components[prefix.len..].join(os.path_separator)
	$if windows {
		return relpath.new_path(&text, .windows)!.into_owned()
	} $else {
		return relpath.new_path(&text, .unix)!.into_owned()
	}
}

fn append_unique(mut paths []relpath.RelPathBuf, value relpath.RelPathBuf) {
	for index in 0 .. paths.len { if paths[index].cmp(&value) == 0 { return } }
	paths << value
}

pub fn (mut manifest ExtensionManifest) populate_defaults(extension_path &string, fs Filesystem) ! {
	populate_defaults_with_fs(mut manifest, extension_path, fs.state)!
}

fn populate_defaults_with_fs(mut manifest ExtensionManifest, extension_path &string, state arc.Arc[FsState]) ! {
	backend := &state.get().backend
	if manifest.schema_version.is_v0() {
		manifest.languages = []relpath.RelPathBuf{}
		manifest.grammars = map[string]GrammarManifestEntry{}
		manifest.themes = []relpath.RelPathBuf{}
	}
	cargo_path := os.join_path(*extension_path, 'Cargo.toml')
	if os.exists(cargo_path) { manifest.lib.kind = .rust }
	languages_dir := os.join_path(*extension_path, 'languages')
	if backend.is_dir(&languages_dir) {
		entries := backend.read_dir(&languages_dir) or { return error('listing languages directory: ${err}') }
		for item in entries {
			entry := item.path()!
			config := os.join_path(entry, 'config.toml')
			if backend.is_file(&config) {
				append_unique(mut manifest.languages, relative_path(&entry, extension_path)!)
			}
		}
	}
	for directory in ['themes', 'icon_themes'] {
		dir := os.join_path(*extension_path, directory)
		if backend.is_dir(&dir) {
			entries := backend.read_dir(&dir) or { return error('listing ${directory.replace('_', ' ')} directory: ${err}') }
			for item in entries {
				entry := item.path()!
				extension := native_extension(&entry) or { continue }
				if extension == 'json' {
					path := relative_path(&entry, extension_path)!
					if directory == 'themes' {
						append_unique(mut manifest.themes, path)
					} else {
						append_unique(mut manifest.icon_themes, path)
					}
				}
			}
		}
	}
	snippets_path := os.join_path(*extension_path, 'snippets.json')
	if manifest.snippets == none && backend.is_file(&snippets_path) {
		relative_snippets := 'snippets.json'
		manifest.snippets = snippets_from_str(&relative_snippets)
	}
	if manifest.schema_version.is_v0() {
		grammars_dir := os.join_path(*extension_path, 'grammars')
		if backend.is_dir(&grammars_dir) {
			entries := backend.read_dir(&grammars_dir) or { return error('listing grammars directory: ${err}') }
			for item in entries {
				entry := item.path()!
				extension := native_extension(&entry) or { continue }
				if extension != 'toml' { continue }
				content := backend.load(&entry)!
				grammar := parse_grammar_config(&content)!
				name := native_file_stem(&entry) or { return error('no grammar name') }
				if name !in manifest.grammars { manifest.grammars[name] = grammar }
			}
		}
	}
}
