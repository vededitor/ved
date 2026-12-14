// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import os

// Bound the amount of file I/O and buffer work the window loop performs
// automatically. The existing Reload File action also handles larger files.
const auto_reload_max_bytes = 16 * 1024 * 1024

pub enum DiskStatus {
	current
	changed
	missing
	unavailable
}

pub struct DiskStamp implements Copy {
	device        u64
	inode         u64
	size          u64
	modified_sec  i64
	modified_nsec i64
	changed_sec   i64
	changed_nsec  i64
	mode          u32
	status        DiskStatus
	non_dir_parent bool
}

pub struct FileIdentity implements Copy {
	device u64
	inode  u64
}

pub fn (stamp DiskStamp) identity() FileIdentity {
	return FileIdentity{ device: stamp.device, inode: stamp.inode }
}

pub fn (d &Document) saved_file_identity() FileIdentity {
	stamp := d.observed_disk or { return FileIdentity{} }
	return stamp.identity()
}

fn (stamp DiskStamp) is_directory() bool {
	$if linux || macos {
		return (stamp.mode & C.S_IFMT) == C.S_IFDIR
	} $else {
		return false
	}
}

// Renaming an inode can change ctime. Compare the written inode and its
// content metadata across the rename before accepting an after-save stamp.
fn (stamp DiskStamp) same_written_file(other DiskStamp) bool {
	return stamp.status == .current && other.status == .current && stamp.device == other.device
		&& stamp.inode == other.inode && stamp.size == other.size && stamp.mode == other.mode
		&& stamp.modified_sec == other.modified_sec && stamp.modified_nsec == other.modified_nsec
}

$if linux || macos {
	#include "@VMODROOT/modules/application/editorapp/disk_stamp.h"
	#include <fcntl.h>
	#include <unistd.h>

	@[typedef]
	struct C.zed_v_disk_stamp {
		device        u64
		inode         u64
		size          u64
		modified_sec  i64
		modified_nsec i64
		changed_sec   i64
		changed_nsec  i64
		mode          u32
	}

	fn C.zed_v_read_stamp(path &char, fd int, stamp &C.zed_v_disk_stamp) int

	fn read_native_stamp(path &string, fd int) DiskStamp {
		mut native := C.zed_v_disk_stamp{}
		result := C.zed_v_read_stamp(path.str, fd, &native)
		if result == C.ENOENT || result == C.ENOTDIR {
			return DiskStamp{ status: .missing, non_dir_parent: result == C.ENOTDIR }
		}
		if result != 0 { return DiskStamp{ status: .unavailable } }
		return DiskStamp{
			device:        native.device
			inode:         native.inode
			size:          native.size
			modified_sec:  native.modified_sec
			modified_nsec: native.modified_nsec
			changed_sec:   native.changed_sec
			changed_nsec:  native.changed_nsec
			mode:          native.mode
			status:        if (native.mode & C.S_IFMT) == C.S_IFREG { .current } else { .unavailable }
		}
	}
}

// Compare snapshots to detect edits and replacements without reading the file.
pub fn disk_stamp(path &string) DiskStamp {
	$if linux || macos {
		return read_native_stamp(path, -1)
	} $else {
		return DiskStamp{}
	}
}

fn read_monitored_file(path &string, stamp DiskStamp) !string {
	$if linux || macos {
		fd := C.open(&char(path.str), C.O_RDONLY | C.O_CLOEXEC | C.O_NOFOLLOW | C.O_NONBLOCK, 0)
		if fd < 0 { return os.error_posix() }
		defer { C.close(fd) }
		if read_native_stamp(path, fd) != stamp { return error('File changed before it was read.') }
		bytes, length := os.fd_read(fd, int(stamp.size) + 1)
		if length < 0 { return os.error_posix() }
		if u64(length) != stamp.size || read_native_stamp(path, fd) != stamp || disk_stamp(path) != stamp {
			drop_owned(bytes)
			return error('File changed while it was being read.')
		}
		return bytes
	} $else {
		return error('File monitoring requires a native desktop host.')
	}
}

pub fn (d &Document) disk_status() DiskStatus { return d.disk_status_value }

// A search preview has no user-visible reload transaction. Start a fresh
// history when the file changes, even if a replacement has identical bytes.
// Dirty previews keep their edits and use normal conflict detection.
pub fn (mut d Document) check_preview_disk() ?Document {
	if d.is_dirty() {
		d.check_disk()
		return none
	}
	stamp := disk_stamp(&d.path)
	if previous := d.observed_disk {
		if d.disk_status_value == .current && previous == stamp { return none }
	}
	d.disk_status_value = stamp.status
	if stamp.status != .current { return none }
	if stamp.size > auto_reload_max_bytes {
		d.disk_status_value = .changed
		return none
	}
	d.disk_status_value = .unavailable
	if !d.has_canonical_parent() { return none }
	bytes := read_monitored_file(&d.path, stamp) or { return none }
	if stamp.identity() == d.saved_file_identity() && bytes == d.disk_bytes {
		drop_owned(bytes)
		d.observed_disk = stamp
		d.disk_status_value = .current
		return none
	}
	return document_from_disk(d.path.clone(), bytes, stamp) or { return none }
}

// Return true when a clean document accepted a newer disk snapshot. Remember
// the examined metadata so unchanged files do not cause reads or redraws.
pub fn (mut d Document) check_disk() bool {
	return d.check_disk_tracking(0) != none
}

// Return the adjusted byte offset only when a new disk snapshot was applied.
pub fn (mut d Document) check_disk_tracking(offset int) ?int {
	$if !linux && !macos {
		return none
	}
	if !d.has_saved_file() || d.path.len == 0 { return none }
	stamp := disk_stamp(&d.path)
	if previous := d.observed_disk {
		if previous == stamp { return none }
	}
	// Never adopt a redirected file's identity or read it into this tab.
	// Forget the old stamp so restoring the same file clears the warning.
	if stamp.status == .current && !d.has_canonical_parent() {
		d.observed_disk = none
		d.disk_status_value = .unavailable
		return none
	}
	d.observed_disk = stamp
	d.disk_status_value = stamp.status
	if stamp.status != .current { return none }
	if stamp.size > auto_reload_max_bytes {
		d.disk_status_value = .changed
		return none
	}
	bytes := read_monitored_file(&d.path, stamp) or {
		d.disk_status_value = .unavailable
		return none
	}
	if bytes == d.disk_bytes {
		drop_owned(bytes)
		return none
	}
	if d.is_dirty() {
		drop_owned(bytes)
		d.disk_status_value = .changed
		return none
	}
	return d.apply_disk_snapshot_tracking(bytes, stamp, offset) or {
		d.disk_status_value = .unavailable
		return none
	}
}
