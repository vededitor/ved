// SPDX-License-Identifier: Apache-2.0
module utilarchive

// Compileable placeholders for external async_zip, tempfile and filesystem
// services. Applications inject an ArchiveBackend; missing services never report
// a successful extraction or create fake resources.
pub struct MissingArchiveBackend {}

pub fn (backend &MissingArchiveBackend) canonicalize(path &string) !string {
	_ = path
	return error('filesystem canonicalization adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) create_temporary() !Resource {
	return error('temporary-file adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) copy_stream(input &Resource, output &Resource) ! {
	_ = input
	_ = output
	return error('stream copy adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) open_seekable(input &Resource) !Resource {
	_ = input
	return error('seekable ZIP adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) open_stream(input &Resource) !Resource {
	_ = input
	return error('streaming ZIP adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) entries(archive &Resource) ![]ZipEntry {
	_ = archive
	return error('ZIP entry metadata adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) next_stream(archive &Resource) !StreamStep {
	_ = archive
	return error('streaming ZIP entry adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) skip_stream(archive &Resource) ! {
	_ = archive
	return error('streaming ZIP skip adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) create_directory(path &string) ! {
	_ = path
	return error('filesystem directory adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) create_file(path &string) !Resource {
	_ = path
	return error('filesystem create-file adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) entry_reader(archive &Resource, index int) !Resource {
	_ = archive
	_ = index
	return error('ZIP entry reader adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) copy_entry(input &Resource, output &Resource) ! {
	_ = input
	_ = output
	return error('ZIP entry copy adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) copy_stream_entry(archive &Resource, output &Resource) ! {
	_ = archive
	_ = output
	return error('streaming ZIP entry copy adapter is not connected')
}

pub fn (backend &MissingArchiveBackend) set_permissions(file &Resource, mode u32) ! {
	_ = file
	_ = mode
	return error('filesystem permissions adapter is not connected')
}
