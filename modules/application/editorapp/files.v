// SPDX-License-Identifier: GPL-3.0-or-later
// Concrete local-file attachment for the translated editor's open/save
// boundary. Native descriptor ownership is expressed with V Owned and Drop;
// file bytes and paths are borrowed only for the duration of each syscall.
module editorapp

import os
import modules.text.textbuffer as tb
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
struct FileDescriptor implements Owned, Drop {
mut:
	fd int = -1
}

@[markused]
fn (mut handle FileDescriptor) drop() {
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
	return os.join_path(os.real_path(os.dir(absolute.clone())), os.file_name(absolute))
}

pub fn open_or_new_document(path string) !Document {
	target := document_path(&path)!
	if os.exists(target) { return open_document(target) }
	mut document := new_untitled()
	document.path = target
	return document
}

fn read_document_file(path &string) !string {
	metadata := os.stat(*path) or { return error('Cannot open ${*path}: ${err.msg()}') }
	if metadata.get_filetype() != .regular {
		return error('Only regular local files can be opened as text.')
	}
	return os.read_file(*path) or { return error('Cannot read ${*path}: ${err.msg()}') }
}

fn document_bom_length(bytes &string) int {
	return if bytes.starts_with(utf8_bom) { utf8_bom.len } else { 0 }
}

pub fn open_document(path string) !Document {
	check_path(&path)!
	absolute := os.abs_path(path)
	target := os.real_path(absolute)
	stamp := disk_stamp(&target)
	bytes := read_document_file(&target)!
	return document_from_disk(target, bytes, stamp)
}

fn document_from_disk(target string, bytes string, stamp DiskStamp) !Document {
	bom := document_bom_length(&bytes)
	contents := bytes[bom..]
	mut document := new_document(contents)!
	// Follow a symlink while opening and retain its resolved target. A later
	// atomic save then replaces the target file, never the user's link itself.
	document.path = target
	document.saved_text = document.text()
	document.disk_bytes = bytes
	document.has_disk_snapshot = true
	document.has_bom = bom > 0
	document.observed_disk = stamp
	return document
}

// Reload the original file into the existing buffer. Callers confirm unsaved
// changes before invoking this operation. Reading and validation precede edits.
pub fn (mut d Document) reload() ! {
	d.reload_tracking(0)!
}

// reload_tracking maps a byte offset through the same edit as the selections.
pub fn (mut d Document) reload_tracking(offset int) !int {
	if !d.has_saved_file() || d.path.len == 0 {
		return error('This tab has no file to reload.')
	}
	if os.is_link(d.path) {
		return error('The original file is now a symbolic link. Open its target separately.')
	}
	if !d.has_canonical_parent() {
		return error('The original folder now points elsewhere. Open its target separately.')
	}
	stamp := disk_stamp(&d.path)
	return d.apply_disk_snapshot_tracking(read_document_file(&d.path)!, stamp, offset)
}

fn (mut d Document) apply_disk_snapshot(bytes string, stamp DiskStamp) ! {
	d.apply_disk_snapshot_tracking(bytes, stamp, 0)!
}

fn (mut d Document) apply_disk_snapshot_tracking(bytes string, stamp DiskStamp, offset int) !int {
	mut tracked := d.clip_offset(offset)
	bom := document_bom_length(&bytes)
	text, ending := normalize_reload_text(&bytes[bom..]) or {
		drop_owned(bytes)
		return err
	}
	mut transaction := ?tb.Lamport(none)
	if d.buffer.snapshot_value.visible_text != text {
		start, old_end, new_end := reload_range(&d.buffer.snapshot_value.visible_text, &text)
		tracked = reloaded_offset(tracked, start, old_end, new_end, &text)
		mut selections := d.selections()
		for mut selection in selections {
			selection = SelectionState{
				id: selection.id
				anchor: reloaded_offset(selection.anchor, start, old_end, new_end, &text)
				cursor: reloaded_offset(selection.cursor, start, old_end, new_end, &text)
			}
		}
		replacement := text[start..new_end]
		edits := [tb.TextEdit{ range: tb.Range[int]{ start: start, end: old_end }, text: replacement }]
		d.break_undo_group()
		if selections.len == 1 {
			transaction = d.apply_edits(edits, selections[0], false)
		} else {
			transaction = d.apply_multi_edits(edits, &selections, false)
		}
		d.break_undo_group()
	}
	if d.line_ending() != d.saved_line_ending {
		d.record_line_ending_change(ending, transaction)
	} else {
		d.buffer.set_line_ending(ending)
	}
	d.saved_line_ending = ending
	d.baseline_generation++
	d.saved_text = text
	d.disk_bytes = bytes
	d.has_bom = bom > 0
	d.observed_disk = stamp
	d.disk_status_value = .current
	return tracked
}

fn normalize_reload_text(contents &string) !(string, tb.LineEnding) {
	validate_document_text(contents)!
	return tb.normalize_text(contents), tb.LineEnding.detect(contents)
}

// Keep the common prefix and suffix in the text buffer. A shared byte run
// can end in the middle of a scalar when two characters differ.
fn reload_range(before &string, after &string) (int, int, int) {
	common := imin(before.len, after.len)
	mut start := 0
	for start < common && (*before)[start] == (*after)[start] { start++ }
	start = floor_boundary(before, start)
	mut old_end := before.len
	mut new_end := after.len
	for old_end > start && new_end > start && (*before)[old_end - 1] == (*after)[new_end - 1] {
		old_end--
		new_end--
	}
	if old_end < before.len && ((*before)[old_end] & 0xc0) == 0x80 {
		aligned := next_scalar(before, old_end)
		new_end += aligned - old_end
		old_end = aligned
	}
	return start, old_end, new_end
}

fn reloaded_offset(offset int, start int, old_end int, new_end int, text &string) int {
	if offset < start { return offset }
	if offset >= old_end { return offset + new_end - old_end }
	return floor_boundary(text, imin(offset, new_end))
}

// Stored document paths are resolved when opened. Check the folder
// separately because a new or deleted file may not exist yet.
fn (d &Document) has_canonical_parent() bool {
	parent := os.dir(d.path.clone())
	defer { drop_owned(parent) }
	return is_canonical_path(&parent)
}

// Permission changes can leave the same file and contents in place.
// Never carry history across a replacement, even with identical bytes.
fn (d &Document) matches_cached_file(stamp DiskStamp) bool {
	previous := d.observed_disk or { return false }
	return d.has_disk_snapshot && previous.status == .current
		&& d.disk_status_value in [.current, .missing, .unavailable]
		&& stamp.status == .current && stamp.identity() == previous.identity()
		&& stamp.size == previous.size && is_canonical_path(&d.path)
}

// A missing leaf can hide a redirected ancestor, including a dangling link.
// Check each component without following its final link. An inaccessible
// component alone gives no evidence that the stored path changed type.
fn (d &Document) has_replaced_ancestor() bool {
	for i := d.path.len - 1; i > 0; i-- {
		if d.path[i] != os.path_separator[0] { continue }
		parent := d.path[..i]
		stamp := disk_stamp(&parent)
		drop_owned(parent)
		if stamp.mode != 0 && !stamp.is_directory() { return true }
	}
	return false
}

// A search refresh can keep history during a temporary outage. Opening
// the cached document still requires verifying its saved contents.
pub fn (mut d Document) retain_saved_history() bool {
	stamp := disk_stamp(&d.path)
	// ENOTDIR confirms a path component changed type. A missing folder
	// alone can return with the original file and history intact.
	if stamp.non_dir_parent { return false }
	// A failed lookup leaves mode unset. A directory or symlink also
	// reports unavailable, but its mode identifies a different file type.
	if stamp.status == .missing || (stamp.status == .unavailable && stamp.mode == 0) {
		if d.has_replaced_ancestor() { return false }
		d.disk_status_value = stamp.status
		return true
	}
	if !d.matches_cached_file(stamp) { return false }
	if previous := d.observed_disk {
		if d.disk_status_value == .current && previous == stamp { return true }
	}
	if stamp.size > auto_reload_max_bytes { return false }
	bytes := read_monitored_file(&d.path, stamp) or {
		d.disk_status_value = .unavailable
		return true
	}
	defer { drop_owned(bytes) }
	if bytes != d.disk_bytes { return false }
	d.observed_disk = stamp
	d.disk_status_value = .current
	return true
}

// Opening a cached document always verifies the contents.
pub fn (mut d Document) verify_cached_snapshot() bool {
	stamp := disk_stamp(&d.path)
	if !d.matches_cached_file(stamp) { return false }
	bytes := read_document_file(&d.path) or { return false }
	defer { drop_owned(bytes) }
	if bytes != d.disk_bytes || disk_stamp(&d.path) != stamp { return false }
	d.observed_disk = stamp
	d.disk_status_value = .current
	return true
}

fn (d &Document) check_save_path() ! {
	if d.path.len == 0 { return error('Untitled documents require Save As.') }
	if !d.has_disk_snapshot && os.exists(d.path) {
		return error('The file appeared on disk after this document was created; use Save As to confirm replacement.')
	}
	if !d.has_canonical_parent() {
		return error('The original folder now points elsewhere. Use Save As to choose a destination.')
	}
}

// Check a batch member without writing it or changing the saved baseline.
// Save repeats the checks in case the file changes while the batch runs.
pub fn (d &Document) check_save() ! {
	d.check_save_path()!
	target := d.checked_save_target(&d.path)!
	drop_owned(target)
}

fn (d &Document) checked_save_target(path &string) !string {
	check_path(path)!
	target := os.abs_path(*path)
	check_save_target(&target)!
	if d.has_disk_snapshot && target == d.path {
		current := os.read_file(target) or {
			return error('The original file is no longer readable; use Save As. ${err}')
		}
		if current != d.disk_bytes {
			return error('The file changed on disk. Reload File or save to another path.')
		}
	}
	return target
}

fn check_save_target(target &string) ! {
	if os.is_link(*target) {
		return error('Save As does not replace symbolic links; choose the resolved target.')
	}
	if metadata := os.stat(*target) {
		check_save_metadata(&metadata)!
	}
}

fn check_save_metadata(metadata &os.Stat) ! {
	if metadata.get_filetype() != .regular {
		return error('The save destination is not a regular file.')
	}
	if metadata.mode & 0o222 == 0 {
		return error('The file is read-only; use Save As.')
	}
}

pub fn (mut d Document) save() ! {
	d.check_save_path()!
	d.save_as(d.path.clone())!
}

pub fn (mut d Document) save_as(path string) ! {
	target := d.checked_save_target(&path)!
	text := d.buffer.snapshot_value.text_with_line_endings()
	bytes := if d.has_bom { utf8_bom + text } else { text.clone() }
	stamp := atomic_replace(&target, &bytes)!
	// Updating the saved baseline is the final step, after write, sync, close,
	// replacement and directory sync. Every error leaves path/history/baseline
	// unchanged, so the UI cannot report a failed save as a clean document.
	d.path = target
	d.baseline_generation++
	d.saved_text = d.text()
	d.saved_line_ending = d.line_ending()
	d.disk_bytes = bytes
	d.has_disk_snapshot = true
	d.observed_disk = if stamp.status == .current { ?DiskStamp(stamp) } else { none }
	d.disk_status_value = .current
	d.break_undo_group()
}

fn new_temporary_directory(parent &string) !string {
	for attempt in 0 .. 32 {
		name := '.zed-v-save-${os.getpid()}-${time.sys_mono_now()}-${attempt}'
		path := os.join_path(*parent, name)
		os.mkdir(path, mode: 0o700) or {
			if os.exists(path) { continue }
			return error('Cannot create a save file in ${*parent}: ${err}')
		}
		return path
	}
	return error('Could not reserve a unique temporary save directory.')
}

fn open_save_descriptor(path &string, directory bool) !FileDescriptor {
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
		return FileDescriptor{ fd: fd }
	}
}

fn (mut handle FileDescriptor) write_all(bytes &string) ! {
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

fn (mut handle FileDescriptor) sync_and_close() ! {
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

fn atomic_replace(path &string, bytes &string) !DiskStamp {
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
			check_save_metadata(&metadata)!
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
		written := disk_stamp(&temporary)
		// Direct rename preserves exact path semantics: os.rename also accepts
		// directory destinations, which must never redirect an editor save.
		if C.rename(&char(temporary.str), &char(path.str)) != 0 { return os.error_posix() }
		stamp := disk_stamp(path)
		mut directory_owner := open_save_descriptor(&parent, true)!
		if C.fsync(directory_owner.fd) != 0 {
			return error('The file was replaced but its directory could not be synced: ${os.error_posix()}')
		}
		return if written.same_written_file(stamp) { stamp } else { DiskStamp{ status: .unavailable } }
	}
}
