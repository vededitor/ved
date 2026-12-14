// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/util/src/archive.rs.
module utilarchive

import json2
import sync.arc

pub fn archive_path_is_normal(filename &string, platform Platform) bool {
	if filename.len == 0 { return true }
	if (*filename)[0] == `/` { return false }
	if platform == .windows {
		if (*filename)[0] == `\\` { return false }
		if filename.len >= 2 && (*filename)[1] == `:` && (((*filename)[0] >= `A` && (*filename)[0] <= `Z`) || ((*filename)[0] >= `a` && (*filename)[0] <= `z`)) {
			return false
		}
	}
	separated := if platform == .windows { filename.replace('\\', '/') } else { filename.clone() }
	for component in separated.split('/') {
		if component == '..' { return false }
	}
	return true
}

enum ExtractionKind {
	windows_stream
	unix_stream
	unix_seekable
}

// The Rust async function captures destination and reader in its future. This
// lazy task owns the reader, a destination copy, and a strong adapter lease.
// Constructors borrow caller inputs while cloning the path and the Arc owner;
// pending work never refers to a caller variable that can be replaced or dropped. Dropping an unstarted task cancels its work and
// releases the reader. run() drives the adapter's awaited operations to completion.
pub struct ExtractionTask implements Owned, Drop {
mut:
	services    arc.Arc[ArchiveServices]
	destination string
	kind        ExtractionKind
	reader      Resource
}

pub fn extract_zip(destination &string, reader Resource, services &arc.Arc[ArchiveServices], platform Platform) ExtractionTask {
	return ExtractionTask{
		services:    services.clone()
		reader:      reader
		destination: destination.clone()
		kind:        if platform == .windows {
			.windows_stream
		} else {
			.unix_stream
		}
	}
}

pub fn extract_seekable_zip(destination &string, reader Resource, services &arc.Arc[ArchiveServices]) ExtractionTask {
	return ExtractionTask{ services: services.clone(), reader: reader, destination: destination.clone(), kind: .unix_seekable }
}

pub fn run(task ExtractionTask) ! {
	mut owned := task
	match owned.kind {
		.windows_stream {
			extract_windows(&owned.destination, &owned.reader, &owned.services.get().backend)!
		}
		.unix_stream {
			// Unix needs file permissions copied when extracting.
			// This is only possible to do when a reader impls `AsyncSeek` and `seek::ZipFileReader` is used.
			// `stream::ZipFileReader` also has the `unix_permissions` method, but it will always return `Some(0)`.
			//
			// A typical `reader` comes from a streaming network response, so cannot be sought right away,
			// and reading the entire archive into the memory seems wasteful.
			//
			// So, save the stream into a temporary file first and then get it read with a seeking reader.
			file := owned.services.get().backend.create_temporary() or { return error('creating a temporary file: ${err.msg()}') }
			owned.services.get().backend.copy_stream(&owned.reader, &file) or { return error('saving archive contents into the temporary file: ${err.msg()}') }
			// BufReader::new(reader) is a temporary in Rust: its owner ends after copy.
			owned.reader.drop()
			extract_seekable(&owned.destination, &file, &owned.services.get().backend)!
		}
		.unix_seekable {
			extract_seekable(&owned.destination, &owned.reader, &owned.services.get().backend)!
		}
	}
}

fn (mut task ExtractionTask) drop() {
	task.reader.drop()
	task.services.drop()
	unsafe { task.destination.free() }
}

fn canonical_destination(destination &string, backend &ArchiveBackend) string {
	return backend.canonicalize(destination) or { return destination.clone() }
}

fn joined_path(destination &string, filename &string, platform Platform) string {
	if destination.len == 0 { return filename.clone() }
	if filename.len == 0 { return destination.clone() }
	// A bare disk prefix is drive-relative; adding a separator makes it rooted.
	if platform == .windows && destination.len == 2 && windows_prefix_length(destination) == 2 {
		return '${*destination}${*filename}'
	}
	separator := if platform == .windows { '\\' } else { '/' }
	if destination.ends_with('/') || (platform == .windows && destination.ends_with('\\')) {
		return '${*destination}${*filename}'
	}
	return '${*destination}${separator}${*filename}'
}

fn is_separator(c u8, platform Platform) bool {
	return c == `/` || (platform == .windows && c == `\\`)
}

fn component_end(path &string, start int, platform Platform) int {
	mut end := start
	for end < path.len && !is_separator((*path)[end], platform) { end++ }
	return end
}

fn windows_prefix_length(path &string) int {
	if path.len >= 2 && (*path)[1] == `:` && (((*path)[0] >= `A` && (*path)[0] <= `Z`) || ((*path)[0] >= `a` && (*path)[0] <= `z`)) {
		return 2
	}
	if path.len < 2 || !is_separator((*path)[0], .windows) || !is_separator((*path)[1], .windows) {
		return 0
	}
	mut start := 2
	if path.len >= 4 && (*path)[2] in [`?`, `.`] && is_separator((*path)[3], .windows) {
		start = 4
		if path.len >= 8 && (*path)[4..7] == 'UNC' && is_separator((*path)[7], .windows) {
			start = 8
		} else {
			return component_end(path, start, .windows)
		}
	}
	server_end := component_end(path, start, .windows)
	if server_end == start || server_end == path.len { return 0 }
	share_start := server_end + 1
	share_end := component_end(path, share_start, .windows)
	if share_end == share_start { return 0 }
	return share_end
}

struct PathComponent {
	end       int
	removable bool
}

// std::path::Path::parent removes the last normalized Component. Trailing
// separators and non-leading CurDir components are absent from that iterator.
// Preserve the original spelling between the remaining component boundaries.
fn parent_path(path &string, platform Platform) ?string {
	if path.len == 0 { return none }
	prefix := if platform == .windows { windows_prefix_length(path) } else { 0 }
	mut components := []PathComponent{}
	mut index := prefix
	if prefix > 0 { components << PathComponent{ end: prefix } }
	if index < path.len && is_separator((*path)[index], platform) {
		components << PathComponent{ end: index + 1 }
		for index < path.len && is_separator((*path)[index], platform) { index++ }
	}
	for index < path.len {
		end := component_end(path, index, platform)
		if end > index {
			part := (*path)[index..end]
			if part != '.' || components.len == 0 {
				components << PathComponent{ end: end, removable: true }
			}
		}
		index = end
		for index < path.len && is_separator((*path)[index], platform) { index++ }
	}
	if components.len == 0 || !components.last().removable { return none }
	if components.len == 1 { return ''.to_owned() }
	return (*path)[..components[components.len - 2].end]
}

fn quoted(path &string) string { return json2.encode(*path) }

fn extract_windows(destination &string, input &Resource, backend &ArchiveBackend) ! {
	archive := backend.open_stream(input)!
	base := canonical_destination(destination, backend)
	for {
		step := backend.next_stream(&archive)!
		if step.done { break }
		filename := step.entry.filename() or { return error('reading zip entry file name: ${err.msg()}') }
		if !archive_path_is_normal(&filename, .windows) {
			backend.skip_stream(&archive) or { return error('reading next zip entry: ${err.msg()}') }
			continue
		}
		path := joined_path(&base, &filename, .windows)
		is_directory := step.entry.is_directory() or { return error('reading zip entry metadata for path ${quoted(&path)}: ${err.msg()}') }
		if is_directory {
			backend.create_directory(&path) or { return error('creating directory ${quoted(&path)}: ${err.msg()}') }
		} else {
			parent := parent_path(&path, .windows) or { return error('no parent directory for ${quoted(&path)}') }
			backend.create_directory(&parent) or { return error('creating parent directory ${quoted(&parent)}: ${err.msg()}') }
			file := backend.create_file(&path) or { return error('creating file ${quoted(&path)}: ${err.msg()}') }
			backend.copy_stream_entry(&archive, &file) or { return error('extracting into file ${quoted(&path)}: ${err.msg()}') }
		}
		backend.skip_stream(&archive) or { return error('reading next zip entry: ${err.msg()}') }
	}
}

fn extract_seekable(destination &string, input &Resource, backend &ArchiveBackend) ! {
	archive := backend.open_seekable(input) or { return error('reading the zip archive: ${err.msg()}') }
	base := canonical_destination(destination, backend)
	entries := backend.entries(&archive)!
	for index, entry in entries {
		filename := entry.filename() or { return error('reading zip entry file name: ${err.msg()}') }
		if !archive_path_is_normal(&filename, .unix) { continue }
		path := joined_path(&base, &filename, .unix)
		is_directory := entry.is_directory() or { return error('reading zip entry metadata for path ${quoted(&path)}: ${err.msg()}') }
		if is_directory {
			backend.create_directory(&path) or { return error('creating directory ${quoted(&path)}: ${err.msg()}') }
		} else {
			parent := parent_path(&path, .unix) or { return error('no parent directory for ${quoted(&path)}') }
			backend.create_directory(&parent) or { return error('creating parent directory ${quoted(&parent)}: ${err.msg()}') }
			file := backend.create_file(&path) or { return error('creating file ${quoted(&path)}: ${err.msg()}') }
			reader := backend.entry_reader(&archive, index) or { return error('reading entry for path ${quoted(&path)}: ${err.msg()}') }
			backend.copy_entry(&reader, &file) or { return error('extracting into file ${quoted(&path)}: ${err.msg()}') }
			if perms := entry.permissions {
				if perms != 0o000 {
					backend.set_permissions(&file, u32(perms)) or { return error('setting permissions for file ${quoted(&path)}: ${err.msg()}') }
				}
			}
		}
	}
}
