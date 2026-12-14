// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/extension/src/extension_resources.rs.
module extensionmanifest

import os
import modules.foundation.relpath

pub interface ResourceFs {
	mkdir_all(path &string) !
	write_manifest(path &string, text &string) !
	copy_file(source &string, target &string) !
	copy_recursive(source &string, target &string) !
}

pub fn (_ &NativeFs) mkdir_all(path &string) ! {
	os.mkdir_all(*path)!
}

pub fn (_ &NativeFs) write_manifest(path &string, text &string) ! {
	os.write_file(*path, *text)!
}

pub fn (_ &NativeFs) copy_file(source &string, target &string) ! {
	os.cp(*source, *target)!
}

pub fn (_ &NativeFs) copy_recursive(source &string, target &string) ! {
	os.cp_all(*source, *target, true)!
}

fn create_dir(fs &ResourceFs, path &string) ! {
	fs.mkdir_all(path) or { return error('creating "${*path}": ${err}') }
}

fn copy_tree(fs &ResourceFs, source &string, target &string) ! {
	fs.copy_recursive(source, target) or { return error('copying "${*source}" to "${*target}": ${err}') }
}

// Themes and languages are flattened to their final component. Schemas and
// snippets retain the full relative path, including any nested directories.
fn copy_named(fs &ResourceFs, root &string, output &string, paths &[]relpath.RelPathBuf, directory string, kind string) ! {
	if paths.len == 0 { return }
	dir := os.join_path(*output, directory)
	create_dir(fs, &dir)!
	for path in *paths {
		relative := path.text()
		name := native_file_name(&relative) or { return error('invalid ${kind} path') }
		source := os.join_path(*root, relative)
		target := os.join_path(dir, name)
		if kind == 'language' {
			copy_tree(fs, &source, &target)!
		} else {
			fs.copy_file(&source, &target) or { return error('copying ${kind} "${relative}": ${err}') }
		}
	}
}

fn copy_relative(fs &ResourceFs, root &string, output &string, path &relpath.RelPathBuf) ! {
	relative := path.text()
	if relative.len == 0 { return error('empty resource path') }
	source := os.join_path(*root, relative)
	target := os.join_path(*output, relative)
	if relative.contains('/') {
		parent := os.dir(target)
		create_dir(fs, &parent)!
	}
	copy_tree(fs, &source, &target)!
}

pub fn copy_extension_resources(manifest &ExtensionManifest, extension_path &string, output_dir &string, fs &ResourceFs) ! {
	create_dir(fs, output_dir)!
	text := manifest.to_toml() or { return error('serializing extension manifest: ${err}') }
	path := os.join_path(*output_dir, 'extension.toml')
	fs.write_manifest(&path, &text) or { return error('writing "${path}": ${err}') }
	if manifest.lib.kind != none {
		source := os.join_path(*extension_path, 'extension.wasm')
		target := os.join_path(*output_dir, 'extension.wasm')
		fs.copy_file(&source, &target) or { return error('copying "${source}" to "${target}": ${err}') }
	}
	if manifest.grammars.len > 0 {
		dir := os.join_path(*output_dir, 'grammars')
		create_dir(fs, &dir)!
		for key, _ in manifest.grammars {
			grammar := local_relpath(&key)!
			name := grammar.text()
			stem := native_file_stem(&name) or { return error('invalid grammar name') }
			filename := os.join_path(os.dir(name), stem + '.wasm')
			source := os.join_path(*extension_path, 'grammars', filename)
			target := os.join_path(dir, filename)
			fs.copy_file(&source, &target) or { return error('copying grammar "${filename}": ${err}') }
		}
	}
	copy_named(fs, extension_path, output_dir, &manifest.themes, 'themes', 'theme')!
	copy_named(fs, extension_path, output_dir, &manifest.icon_themes, 'icon_themes', 'icon theme')!
	if manifest.icon_themes.len > 0 {
		source := os.join_path(*extension_path, 'icons')
		target := os.join_path(*output_dir, 'icons')
		create_dir(fs, &target)!
		copy_tree(fs, &source, &target)!
	}
	copy_named(fs, extension_path, output_dir, &manifest.languages, 'languages', 'language')!
	for adapter, entry in manifest.debug_adapters {
		schema := build_debug_adapter_schema_path(&adapter, &entry)!
		if schema.as_rel_path().is_empty() { return error('invalid empty schema path for ${adapter}') }
		copy_relative(fs, extension_path, output_dir, &schema)!
	}
	if manifest.snippets != none {
		for snippet in manifest.snippets.paths_list {
			relative := local_relpath(&snippet)!
			copy_relative(fs, extension_path, output_dir, &relative)!
		}
	}
}
