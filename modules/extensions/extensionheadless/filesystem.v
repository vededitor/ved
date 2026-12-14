// SPDX-License-Identifier: GPL-3.0-or-later
module extensionheadless

import sync.arc
import os
import time

pub struct SweepJob implements Owned {
	fs arc.Arc[FsState]
	services arc.Arc[Services]
pub:
	directory string
	ttl_ms u64
}
// The executor schedules this immediately, then every ttl_ms. Owning the job
// retains the filesystem and runtime until its cancellation handle is dropped.
pub fn (job &SweepJob) run_once() {
	remove_stale_uploads(&job.fs.get().fs, &job.directory, job.ttl_ms, time.now().unix_milli(), &job.services.get().runtime)
}
pub fn remove_stale_uploads(fs &FileSystem, uploads_dir &string, ttl_ms u64, now_ms i64, runtime &Runtime) {
	entries := fs.read_dir(uploads_dir) or { return }
	for entry in entries {
		if failure := entry.failure { runtime.log_error(&failure); continue }
		metadata := fs.metadata(&entry.path) or { continue }
		if value := metadata.value {
			// Rust handles timestamps in the future using error.duration().
			age := if now_ms >= value.mtime_ms { u64(now_ms) - u64(value.mtime_ms) } else { u64(value.mtime_ms) - u64(now_ms) }
			if age <= ttl_ms { continue }
			if value.is_dir { fs.remove_dir(&entry.path, true, true) or { message := err.msg(); runtime.log_error(&message) } } else { fs.remove_file(&entry.path, false, true) or { message := err.msg(); runtime.log_error(&message) } }
		}
	}
}
pub fn fingerprint_directory(fs &FileSystem, path &string, runtime &Runtime) ?u64 {
	return hash_directory_contents(fs, path, runtime) or { message := err.msg(); runtime.log_error(&message); return none }
}
pub fn hash_directory_contents(fs &FileSystem, root &string, runtime &Runtime) !u64 {
	mut hasher := runtime.new_hasher()
	mut directories := [root.clone()]
	for directories.len > 0 {
		directory := directories.pop()
		entries := fs.read_dir(&directory)!
		mut paths := []string{}
		for entry in entries { if message := entry.failure { return error(message.clone()) }; paths << entry.path.clone() }
		paths.sort()
		for path in paths {
			metadata := fs.metadata(&path)!
			value := metadata.value or { return error('missing metadata for ${path}') }
			relative := os.path_rel(*root, path.clone())!
			if relative == '..' || relative.starts_with('../') || relative.starts_with('..\\') { return error('path is outside root: ${path}') }
			for component in relative.split(os.path_separator) {
				if component != '' && component != '.' { hasher.hash_string(&component) }
			}
			if value.is_symlink {
				hasher.hash_u8(2)
				target := fs.read_link(&path)!
				hasher.hash_string(&target)
			} else if value.is_dir {
				hasher.hash_u8(1)
				directories << path.clone()
			} else {
				hasher.hash_u8(0)
				bytes := fs.load_bytes(&path)!
				hasher.hash_bytes(&bytes)
			}
		}
	}
	return hasher.finish()
}
