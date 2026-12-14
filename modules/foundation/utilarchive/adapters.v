// SPDX-License-Identifier: Apache-2.0
module utilarchive

import sync.arc

pub enum Platform {
	unix
	windows
}

pub type CloseResource = fn (voidptr)

// Native ZIP/file objects have one owner. Only this narrow FFI boundary carries
// an opaque native pointer; all extraction code borrows the owner, never copies it.
pub struct Resource implements Owned, Drop {
mut:
	handle voidptr
	close  CloseResource = close_empty
}

fn close_empty(handle voidptr) { _ = handle }

pub fn native_resource(handle voidptr, close CloseResource) Resource {
	assert handle != unsafe { nil }
	return Resource{ handle: handle, close: close }
}

pub fn (resource &Resource) native_handle() voidptr {
	return resource.handle
}

fn (mut resource Resource) drop() {
	if resource.handle != unsafe { nil } {
		resource.close(resource.handle)
		resource.handle = unsafe { nil }
	}
}

pub struct ZipEntry implements IClone {
pub:
	name           string
	filename_error string
	directory      bool
	metadata_error string
	permissions    ?u16
}

pub fn (entry &ZipEntry) filename() !string {
	if entry.filename_error.len > 0 { return error(entry.filename_error.clone()) }
	return entry.name.clone()
}

pub fn (entry &ZipEntry) is_directory() !bool {
	if entry.metadata_error.len > 0 { return error(entry.metadata_error.clone()) }
	return entry.directory
}

pub struct StreamStep {
pub:
	done  bool
	entry ZipEntry
}

// Each Result is an awaited external operation. Implementations own their
// executor/async_zip/filesystem integration; success means the operation finished.
// Source-reader, decoder, entry-reader, temporary-file and output-file handles are
// distinct Resource owners and must each be closed exactly once by their bridge.
pub interface ArchiveBackend {
	canonicalize(path &string) !string
	create_temporary() !Resource
	copy_stream(input &Resource, output &Resource) !
	open_seekable(input &Resource) !Resource
	open_stream(input &Resource) !Resource
	entries(archive &Resource) ![]ZipEntry
	next_stream(archive &Resource) !StreamStep
	skip_stream(archive &Resource) !
	create_directory(path &string) !
	create_file(path &string) !Resource
	entry_reader(archive &Resource, index int) !Resource
	copy_entry(input &Resource, output &Resource) !
	copy_stream_entry(archive &Resource, output &Resource) !
	set_permissions(file &Resource, mode u32) !
}

@[heap]
pub struct ArchiveServices {
pub:
	backend ArchiveBackend
}

// Each pending task keeps a strong owner of the adapter. This permits the
// caller's service variable to leave scope or be replaced without invalidating IO.
pub fn new_services(backend ArchiveBackend) arc.Arc[ArchiveServices] {
	return arc.new(ArchiveServices{ backend: backend })
}
