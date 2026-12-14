// Zed crates/project/src/yarn.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module projectyarn

import os

// This module deals with everything related to path handling for Yarn, the package manager for Web ecosystem.
// Yarn is a bit peculiar, because it references paths within .zip files, which we obviously can't handle.
// It also uses virtual paths for peer dependencies.
//
// Long story short, before we attempt to resolve a path as a "real" path, we try to treat is as a yarn path;
// for .zip handling, we unpack the contents into the temp directory (yes, this is bad, against the spirit of Yarn and what-not)

// Returns None when passed path is a malformed virtual path or it's not a virtual path at all.
pub fn resolve_virtual(path &string) ?string {
	// The host supplies slash-normalized UTF-8 paths.
	components := path.split('/')
	mut non_virtual := []string{}
	mut i := 0
	mut is_virtual := false
	absolute := path.starts_with('/')
	for i < components.len {
		// Detect the __virtual__ segment
		if components[i] == '__virtual__' {
			if i + 2 >= components.len { return none }
			count_text := &components[i + 2]
			if count_text.len == 0 { return none }
			for c in count_text.bytes() { if c < `0` || c > `9` { return none } }
			count := count_text.u64()
			// Apply dirname operation pop_count times
			for j := u64(0); j < count && non_virtual.len > 0; j++ { non_virtual.delete_last() }
			i += 3 // Skip hash and pop_count components
			is_virtual = true
			continue
		}
		if components[i] != '' && components[i] != '.' { non_virtual << components[i].clone() }
		i++
	}
	if !is_virtual { return none }
	joined := non_virtual.join('/')
	return if absolute { '/${joined}' } else { joined }
}
pub struct TempDir implements Drop {
pub:
	path string
mut:
	active bool
}
pub fn new_temp_dir(path string) TempDir { return TempDir{path: path, active: true} }
pub fn (mut dir TempDir) drop() {
	if dir.active {
		dir.active = false
		os.rmdir_all(dir.path) or {}
	}
}
pub struct YarnPathStore {
mut:
	temp_dirs map[string]TempDir
}
pub fn new() YarnPathStore { return YarnPathStore{} }

pub struct ResolvedPath {
pub:
	root string
	relative string
}
// Missing sibling fs/archive service. Extraction must validate archive
// entries and create an owned temporary directory, or return an error.
pub interface ArchiveHost {
	load_bytes(path &string) ![]u8
	create_temp_dir() !TempDir
	extract_zip(root &string, contents []u8) !
	validate_relative(path &string) !string
}
fn zip_path(path &string) ?string {
	i := path.index('.zip/') or { return none }
	return (*path)[..i + 4] // ".zip" is 4 characters long
}
fn dump_zip(path &string, host &ArchiveHost) !TempDir {
	dir := host.create_temp_dir()!
	contents := host.load_bytes(path)!
	host.extract_zip(&dir.path, contents)!
	return dir
}
pub fn (mut store YarnPathStore) process_path(path &string, protocol &string, host &ArchiveHost) ?ResolvedPath {
	mut is_zip := *protocol == 'zip'
	mut normalized := path.clone()
	if normalized.starts_with('/zip:') {
		// typescript-language-server prepends the paths with zip:, which is messy.
		is_zip = true
		normalized = normalized[5..]
	}
	if virtual := resolve_virtual(&normalized) {
		normalized = virtual
	} else if !is_zip { return none }
	zip := zip_path(&normalized) or { return none }
	if zip !in store.temp_dirs {
		tempdir := dump_zip(&zip, host) or { return none }
		store.temp_dirs[zip.clone()] = tempdir
	}
	// Rebase zip-path onto new temp path.
	remainder := normalized[zip.len..].trim_left('/')
	relative := host.validate_relative(&remainder) or { return none }
	return ResolvedPath{root: store.temp_dirs[zip].path.clone(), relative: relative}
}
