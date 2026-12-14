// SPDX-License-Identifier: GPL-3.0-or-later
module extensioncli

import modules.extensions.extensionmanifest as em
import modules.foundation.relpath

fn resource_paths(paths &[]string) ![]relpath.RelPathBuf {
	mut result := []relpath.RelPathBuf{cap: paths.len}
	for path in *paths {
		$if windows {
			result << relpath.new_path(&path, .windows)!.into_owned()
		} $else {
			result << relpath.buffer_from_str(&path)!
		}
	}
	return result
}

// The CLI validation model omits grammar metadata, capabilities and provider
// settings. Rehydrate the full native manifest before writing the archive.
fn copy_native_resources(compiled &Manifest, source &string, output &string) ! {
	fs := em.NativeFs{}
	mut manifest := em.load(em.filesystem(fs), source)!
	if manifest.schema_version.is_v0() { manifest.populate_defaults(source, em.filesystem(fs))! }
	// Use the resource lists that passed CLI validation, including any paths
	// discovered by the compiler that were absent from the source TOML.
	manifest.languages = resource_paths(&compiled.languages)!
	manifest.themes = resource_paths(&compiled.themes)!
	manifest.icon_themes = resource_paths(&compiled.icon_themes)!
	if compiled.snippets.len > 0 {
		mut single := compiled.snippets.len == 1
		if manifest.snippets != none { single = single && manifest.snippets.single }
		manifest.snippets = em.ExtensionSnippets{single: single, paths_list: compiled.snippets.clone()}
	} else {
		manifest.snippets = none
	}
	if version := compiled.wasm_api_version {
		manifest.lib.kind = .rust
		manifest.lib.version = version.clone()
	}
	em.copy_extension_resources(&manifest, source, output, &fs)!
}
