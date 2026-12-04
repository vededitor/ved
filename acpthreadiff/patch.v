// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/acp_thread/src/diff.rs.
module acpthreadiff

import sync.arc

pub struct DiffPatch implements Drop {
pub mut:
	files    []DiffPatchFile
	fallback []arc.Arc[NativeHandle]
}

pub struct DiffPatchFile {
pub:
	change_index int
pub mut:
	hunks []DiffPatchHunk
}

pub struct DiffPatchHunk implements Drop {
pub mut:
	header      arc.Arc[string]
	buffer      arc.Arc[NativeHandle]
	update_diff arc.Arc[NativeHandle]
}

@[markused]
fn (mut hunk DiffPatchHunk) drop() {
	hunk.buffer.drop()
	hunk.update_diff.drop()
	hunk.header.drop()
}

@[markused]
fn (mut patch DiffPatch) drop() {
	for patch.files.len > 0 {
		file := patch.files.pop()
		drop_owned(file)
	}
	release_handles(mut patch.fallback)
	unsafe {
		patch.files.free()
		patch.fallback.free()
	}
}

pub fn new_patch(source &SourceDiff, registry &arc.Arc[NativeHandle], mut parser PatchParser, paths &PathServices, mut host Host) DiffPatch {
	mut files := []DiffPatchFile{cap: source.changes.len}
	for index in 0 .. source.changes.len { files << DiffPatchFile{ change_index: index } }
	// A patch in a format Zed doesn't recognize renders as if it were omitted.
	if source.patch == none { return DiffPatch{ files: files } }
	if source.patch.format != .git_patch { return DiffPatch{ files: files } }
	mut parsed := parse_patch_diff(source, mut parser, paths) or {
		preview := 'Diff preview unavailable: ${err.msg()}\n\n${host.patch_preview(source)}'
		return DiffPatch{ files: files, fallback: [host.create_markdown(preview, registry)] }
	}
	parsed.reverse_in_place()
	for parsed.len > 0 {
		mut entry := parsed.pop()
		path := if entry.file.has_new_path {
			entry.file.new_path.clone()
		} else if entry.file.has_old_path {
			entry.file.old_path.clone()
		} else {
			''.to_owned()
		}
		if entry.change_index >= 0 && entry.change_index < files.len {
			entry.file.hunks.reverse_in_place()
			for entry.file.hunks.len > 0 {
				hunk := entry.file.hunks.pop()
				files[entry.change_index].hunks << new_patch_hunk(hunk, &path, registry.clone(), mut host)
			}
		}
	}
	return DiffPatch{ files: files }
}

pub fn parse_patch_diff(source &SourceDiff, mut parser PatchParser, services &PathServices) ![]IndexedPatchFile {
	if source.patch == none { return error('no patch supplied') }
	if source.changes.len == 0 { return error('patch has no reported file changes') }
	mut indices := map[string]int{}
	mut unique_changes := []int{}
	for index in 0 .. source.changes.len {
		if paths := diff_change_paths(&source.changes[index]) {
			key := paths_key(&paths, services)
			if key in indices {
				indices[key] = -1
			} else {
				indices[key] = index
				unique_changes << index
			}
		}
	}
	mut seen := map[int]bool{}
	mut parsed := parser.parse_patch(&source.patch.text)!
	mut result := []IndexedPatchFile{cap: parsed.len}
	parsed.reverse_in_place()
	for parsed.len > 0 {
		mut file := parsed.pop()
		index := resolve_patch_index(&file, source, &indices, &unique_changes, services)!
		if index in seen { return error('repeated patch file') }
		seen[index] = true
		if index < 0 || index >= source.changes.len { return error('missing file change') }
		if source.changes[index].file_type != none && source.changes[index].file_type != .text {
			return error('text patch supplied for a non-text file')
		}
		if reported := diff_change_paths(&source.changes[index]) {
			file.has_old_path = reported.old_path != none
			file.has_new_path = reported.new_path != none
			file.old_path = owned_path(reported.old_path)
			file.new_path = owned_path(reported.new_path)
		}
		for hunk in file.hunks {
			if (!file.has_old_path && hunk.old_count != 0) || (!file.has_new_path && hunk.new_count != 0) {
				return error('hunk contents conflict with the reported file operation')
			}
		}
		result << IndexedPatchFile{ change_index: index, file: file }
	}
	return result
}

fn owned_path(path ?&string) string {
	if value := path { return value.clone() }
	return ''.to_owned()
}

fn file_paths['a](file &'a PatchFile) Paths['a] {
	return Paths['a]{ old_path: if file.has_old_path { &file.old_path } else { none }, new_path: if file.has_new_path {
		&file.new_path
	} else {
		none
	} }
}

fn resolve_patch_index(file &PatchFile, source &SourceDiff, indices &map[string]int, unique_changes &[]int, services &PathServices) !int {
	mut paths := file_paths(file)
	if paths.old_path == none && paths.new_path == none {
		if source.changes.len != 1 {
			return error('patch without filenames requires exactly one file change')
		}
		paths = diff_change_paths(&source.changes[0]) or { return error('unsupported file operation') }
	}
	key := paths_key(&paths, services)
	mut index := -1
	if key in indices {
		index = indices[key]
	} else if relative_path(paths.old_path, services) || relative_path(paths.new_path, services) {
		// Relative Git paths have no declared root. Only associate a
		// hunk when both sides identify one reported file operation.
		mut matches := 0
		for candidate in *unique_changes {
			reported := diff_change_paths(&source.changes[candidate]) or { continue }
			if patch_path_matches(paths.old_path, reported.old_path, services) && patch_path_matches(paths.new_path, reported.new_path, services) {
				matches++
				if matches > 1 { return error('ambiguous relative patch paths') }
				index = indices[paths_key(&reported, services)]
			}
		}
	}
	if index < 0 {
		return error('patch paths are ambiguous or do not match the reported file changes')
	}
	return index
}

fn relative_path(path ?&string, services &PathServices) bool {
	if value := path { return !services.windows_has_root(value) }
	return false
}

fn paths_key(paths &Paths, services &PathServices) string {
	old := path_key(paths.old_path, services)
	new := path_key(paths.new_path, services)
	return '${old.len}:${old}${new.len}:${new}'
}

fn path_key(path ?&string, services &PathServices) string {
	if value := path { return 's${services.key(value)}' }
	return 'n'.to_owned()
}

fn patch_path_matches(patch ?&string, reported ?&string, services &PathServices) bool {
	if patch == none && reported == none { return true }
	if patch != none && reported != none {
		return if services.windows_has_root(patch) {
			services.equal(patch, reported)
		} else {
			services.ends_with(reported, patch)
		}
	}
	return false
}

fn diff_change_paths['a](change &'a Change) ?Paths['a] {
	return match change.operation {
		.add { Paths['a]{ new_path: &change.path } }
		.delete { Paths['a]{ old_path: &change.path } }
		.modify { Paths['a]{ old_path: &change.path, new_path: &change.path } }
		.move, .copy { Paths['a]{ old_path: &change.old_path, new_path: &change.path } }
		.unsupported { none }
	}
}

pub fn diff_change_label(change &Change) string {
	return match change.operation {
		.add { 'Added ${change.path}' }
		.delete { 'Deleted ${change.path}' }
		.modify { 'Modified ${change.path}' }
		.move { 'Moved ${change.old_path} → ${change.path}' }
		.copy { 'Copied ${change.old_path} → ${change.path}' }
		.unsupported { 'Unsupported file operation'.to_owned() }
	}
}
