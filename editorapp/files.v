// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete local-file attachment for the translated editor's open/save
// boundary. Native descriptor ownership is expressed with V Owned and Drop;
// file bytes and paths are borrowed only for the duration of each syscall.
module editorapp

import os
import time

$if !windows {
	#include <errno.h>
	#include <fcntl.h>
	#include <sys/stat.h>
	#include <unistd.h>
	fn C.fsync(fd int) int
	fn C.fchmod(fd int, mode u32) int
	fn C.fchown(fd int, owner u32, group u32) int
}

// A descriptor is an owning resource even though its representation is an int.
// Moving it transfers the one close obligation; there is no cloning API.
struct SaveDescriptor implements Owned, Drop {
mut:
	fd int = -1
}

@[markused]
fn (mut handle SaveDescriptor) drop() {
	$if !windows {
		if handle.fd >= 0 {
			C.close(handle.fd)
			handle.fd = -1
		}
	}
}

fn check_path(path &string) ! {
	if path.len == 0 || path.contains('\x00') {
		return error('A nonempty file path without NUL is required.')
	}
}

const utf8_bom = '\xef\xbb\xbf'

// Use a resolved path as the identity of an open file or proposed destination.
pub fn document_path(path &string) !string {
	check_path(path)!
	absolute := os.abs_path(*path)
	if os.exists(absolute) { return os.real_path(absolute) }
	return os.join_path(os.real_path(os.dir(absolute)), os.file_name(absolute))
}

pub fn open_or_new_document(path string) !Document {
	target := document_path(&path)!
	if os.exists(target) { return open_document(target) }
	mut document := new_untitled()
	document.path = target
	return document
}

pub fn open_document(path string) !Document {
	check_path(&path)!
	absolute := os.abs_path(path)
	metadata := os.stat(absolute) or { return error('Cannot open ${absolute}: ${err.msg()}') }
	if metadata.get_filetype() != .regular {
		return error('Only regular local files can be opened as text.')
	}
	bytes := os.read_file(absolute) or { return error('Cannot read ${absolute}: ${err.msg()}') }
	has_bom := bytes.starts_with(utf8_bom)
	contents := if has_bom { bytes[utf8_bom.len..].clone() } else { bytes.clone() }
	mut document := new_document(contents)!
	// Follow a symlink while opening and retain its resolved target. A later
	// atomic save then replaces the target file, never the user's link itself.
	document.path = os.real_path(absolute)
	document.saved_text = document.text()
	document.disk_bytes = bytes
	document.has_disk_snapshot = true
	document.has_bom = has_bom
	return document
}

pub fn (mut d Document) save() ! {
	if d.path.len == 0 { return error('Untitled documents require Save As.') }
	if !d.has_disk_snapshot && os.exists(d.path) {
		return error('The file appeared on disk after this document was created; use Save As to confirm replacement.')
	}
	d.save_as(d.path.clone())!
}

pub fn (mut d Document) save_as(path string) ! {
	check_path(&path)!
	target := os.abs_path(path)
	if os.is_link(target) {
		return error('Save As does not replace symbolic links; choose the resolved target.')
	}
	if d.has_disk_snapshot && target == d.path {
		current := os.read_file(target) or {
			return error('The original file is no longer readable; use Save As. ${err}')
		}
		if current != d.disk_bytes {
			return error('The file changed on disk; reopen it or save to another path.')
		}
	}
	text := d.buffer.snapshot_value.text_with_line_endings()
	bytes := if d.has_bom { utf8_bom + text } else { text.clone() }
	atomic_replace(&target, &bytes)!
	// Updating the saved baseline is the final step, after write, sync, close,
	// replacement and directory sync. Every error leaves path/history/baseline
	// unchanged, so the UI cannot report a failed save as a clean document.
	d.path = target
	d.saved_text = d.text()
	d.disk_bytes = bytes
	d.has_disk_snapshot = true
	d.break_undo_group()
}

fn new_temporary_directory(parent &string) !string {
	for attempt in 0 .. 32 {
		name := '.zed-v-save-${os.getpid()}-${time.sys_mono_now()}-${attempt}'
		path := os.join_path(*parent, name)
		os.mkdir(path, mode: 0o700) or {
			if os.exists(path) { continue }
			return error('Cannot create a save file in ${parent}: ${err}')
		}
		return path
	}
	return error('Could not reserve a unique temporary save directory.')
}

fn open_save_descriptor(path &string, directory bool) !SaveDescriptor {
	$if windows {
		return error('Missing Windows atomic replacement adapter.')
	} $else {
		flags := if directory {
			C.O_RDONLY | C.O_DIRECTORY | C.O_CLOEXEC
		} else {
			C.O_WRONLY | C.O_CREAT | C.O_EXCL | C.O_CLOEXEC
		}
		fd := C.open(&char(path.str), flags, 0o666)
		if fd < 0 { return os.error_posix() }
		return SaveDescriptor{ fd: fd }
	}
}

fn (mut handle SaveDescriptor) write_all(bytes &string) ! {
	$if windows {
		return error('Missing Windows atomic replacement adapter.')
	} $else {
		mut offset := 0
		for offset < bytes.len {
			remaining := imin(bytes.len - offset, 1 << 20)
			written := C.write(handle.fd, unsafe { bytes.str + offset }, u32(remaining))
			if written < 0 {
				if C.errno == C.EINTR { continue }
				return os.error_posix()
			}
			if written == 0 { return error('The save operation made no write progress.') }
			offset += int(written)
		}
	}
}

fn (mut handle SaveDescriptor) sync_and_close() ! {
	$if windows {
		return error('Missing Windows atomic replacement adapter.')
	} $else {
		if C.fsync(handle.fd) != 0 { return os.error_posix() }
		fd := handle.fd
		handle.fd = -1
		// A close error must not cause a second close: the descriptor may already
		// have been released and reused by the kernel.
		if C.close(fd) != 0 { return os.error_posix() }
	}
}

fn atomic_replace(path &string, bytes &string) ! {
	$if windows {
		// Do not implement replacement as remove-then-rename: that could destroy
		// the previous file when replacement fails. The Windows host must supply
		// its ReplaceFileW/MoveFileExW attachment before this path is available.
		return error('Missing Windows atomic replacement adapter.')
	} $else {
		parent := os.dir(*path)
		mut old := os.Stat{}
		mut existed := false
		if metadata := os.stat(*path) {
			if metadata.get_filetype() != .regular {
				return error('The save destination is not a regular file.')
			}
			if metadata.mode & 0o222 == 0 {
				return error('The file is read-only; use Save As.')
			}
			old = metadata
			existed = true
		}
		directory := new_temporary_directory(&parent)!
		temporary := os.join_path(directory, 'contents')
		defer {
			// Both paths are inside a directory exclusively reserved by mkdir.
			// After successful rename the temporary file no longer exists.
			os.rm(temporary) or {}
			os.rmdir(directory) or {}
		}
		mut output := open_save_descriptor(&temporary, false)!
		output.write_all(bytes)!
		if existed {
			// Preserve owner, group and permission bits before committing. Failure
			// is reported with the original destination still intact.
			if C.fchown(output.fd, old.uid, old.gid) != 0 { return os.error_posix() }
			if C.fchmod(output.fd, old.mode & 0o7777) != 0 { return os.error_posix() }
		}
		output.sync_and_close()!
		// Direct rename preserves exact path semantics: os.rename also accepts
		// directory destinations, which must never redirect an editor save.
		if C.rename(&char(temporary.str), &char(path.str)) != 0 { return os.error_posix() }
		mut directory_owner := open_save_descriptor(&parent, true)!
		if C.fsync(directory_owner.fd) != 0 {
			return error('The file was replaced but its directory could not be synced: ${os.error_posix()}')
		}
	}
}
