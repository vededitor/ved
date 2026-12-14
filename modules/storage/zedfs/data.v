// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

import encoding.utf8

pub fn path(text string) Path { return Path{ raw: text } }

pub fn wide_path(units []u16) Path { return Path{ encoding: .utf16, wide: units } }

pub fn path_event_into_path(event PathEvent) Path { return clone_path(&event.path) }

fn trashed_entry_from_item(item TrashItem) TrashedEntry {
	return TrashedEntry{ id: clone_path(&item.id), name: clone_path(&item.name), original_parent: clone_path(&item.original_parent) }
}

fn into_trash_item(entry TrashedEntry) TrashItem {
	return TrashItem{ id: clone_path(&entry.id), name: clone_path(&entry.name), original_parent: clone_path(&entry.original_parent), time_deleted: 0 }
}

pub fn restore_error_from_native(error &FsError, path []Path) TrashRestoreError {
	return TrashRestoreError{ kind: if error.kind == .collision { .collision } else { .unknown }, path: path, description: error.message.clone() }
}

pub fn restore_error_message(value &TrashRestoreError, hooks PathHooks) string {
	return match value.kind {
		.not_found {
			"The specified `path` (${if value.path.len > 0 {
				hooks.display(&value.path[0])
			} else {
				''
			}}) was not found in the system's trash."
		}
		.collision {
			'File or directory (${if value.path.len > 0 {
				hooks.display(&value.path[0])
			} else {
				''
			}}) already exists at the restore destination.'
		}
		.already_restored { 'The item was already restored' }
		.unknown { 'Unknown error (${value.description})' }
	}
}

pub fn global(slot &GlobalFs) Fs {
	assert slot.value.len == 1, 'GlobalFs has not been registered'
	return clone_fs(&slot.value[0])
}

pub fn set_global(mut slot GlobalFs, fs Fs) { slot.value = [fs] }

fn new_file_lock(owner NativeHandle) FileLock { return FileLock{ owner: owner } }

pub fn file_lock_debug(_lock &FileLock) string { return 'FileLock { .. }' }

pub fn file_lock_native_id(value &FileLock) u64 { return value.owner.id }

pub fn from_seconds_and_nanos(seconds u64, nanos u32) MTime {
	carry := u64(nanos / 1000000000)
	assert seconds <= ~u64(0) - carry, 'duration overflow'
	return MTime{ seconds: seconds + carry, nanos: nanos % 1000000000 }
}

pub fn to_seconds_and_nanos_for_persistence(time MTime) ?ProtoTimestamp {
	if time.before_epoch { return none }
	return ProtoTimestamp{ seconds: time.seconds, nanos: time.nanos }
}

pub fn timestamp_for_user(time MTime) MTime { return time }

pub fn bad_is_greater_than(time MTime, other MTime) bool {
	if time.before_epoch != other.before_epoch { return !time.before_epoch }
	comparison := if time.seconds < other.seconds {
		-1
	} else if time.seconds > other.seconds {
		1
	} else if time.nanos < other.nanos {
		-1
	} else if time.nanos > other.nanos {
		1
	} else {
		0
	}
	return if time.before_epoch { comparison < 0 } else { comparison > 0 }
}

pub fn mtime_from_proto(timestamp ProtoTimestamp) MTime {
	return from_seconds_and_nanos(timestamp.seconds, timestamp.nanos)
}

pub fn mtime_to_proto(time MTime) ProtoTimestamp {
	return if time.before_epoch {
		ProtoTimestamp{}
	} else {
		ProtoTimestamp{ seconds: time.seconds, nanos: time.nanos }
	}
}

pub fn trash_id_from_proto(value u64) TrashId {
	return TrashId{ index: u32(value & 0xffffffff), generation: u32(value >> 32) | 1 }
}

pub fn trash_id_to_proto(id TrashId) u64 { return (u64(id.generation) << 32) | u64(id.index) }

fn io_error(kind ErrorKind, message string) FsError {
	return FsError{ kind: kind, message: message }
}

fn contextual_error(error &FsError, context string) FsError {
	return FsError{ kind: error.kind, message: '${context}: ${error.message}', os_code: error.os_code }
}

fn reply_error(reply &NativeReply) FsError {
	if reply.errors.len > 0 { return clone_error(&reply.errors[0]) }
	return io_error(.other, 'native adapter returned failure without an error')
}

fn failed(error FsError) TaskOutput { return TaskOutput{ status: .failed, errors: [error] } }

fn strict_utf8(bytes &[]u8) !string {
	text := bytes.bytestr()
	if !utf8.validate_str(text) { return error('invalid utf-8 sequence') }
	return text
}

fn lossy_utf8(bytes &[]u8) string {
	// Preserve each valid UTF-8 run and replace the same maximal invalid sequence
	// that Rust String::from_utf8_lossy replaces, including truncated suffixes.
	mut output := []u8{cap: bytes.len}
	mut index := 0
	for index < bytes.len {
		first := bytes[index]
		if first < 0x80 {
			output << first
			index++
			continue
		}
		width := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if width == 0 {
			output << [u8(0xef), 0xbf, 0xbd]
			index++
			continue
		}
		mut consumed := 1
		mut valid := true
		for offset in 1 .. width {
			if index + offset >= bytes.len {
				valid = false
				consumed = offset
				break
			}
			byte := bytes[index + offset]
			continuation := byte >= 0x80 && byte <= 0xbf
			constrained := offset != 1 || !((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte >= 0xa0) || (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte >= 0x90))
			if !continuation || !constrained {
				valid = false
				consumed = offset
				break
			}
			consumed++
		}
		if valid {
			for offset in 0 .. width { output << bytes[index + offset] }
			index += width
		} else {
			output << [u8(0xef), 0xbf, 0xbd]
			index += consumed
		}
	}
	return output.bytestr()
}

fn chunks_with_line_ending(rope &RopeSnapshot, ending LineEnding) []string {
	mut output := []string{}
	delimiter := if ending == .unix { '\n' } else { '\r\n' }
	for chunk in rope.chunks {
		if chunk.len == 0 { continue }
		ends_with_newline := chunk.ends_with('\n')
		mut lines := chunk.split('\n')
		if ends_with_newline { lines.delete_last() }
		for index in 0 .. lines.len {
			if index > 0 { output << delimiter.clone() }
			if (index < lines.len - 1 || ends_with_newline) && lines[index].ends_with('\r') {
				output << lines[index][..lines[index].len - 1].clone()
			} else {
				output << lines[index].clone()
			}
		}
		if ends_with_newline { output << delimiter.clone() }
	}
	return output
}

pub fn default_start_native_watcher() ! {}

pub fn default_record_watcher_diagnostics() []WatchRecording { return []WatchRecording{} }

fn rust_whitespace(value rune) bool {
	return value in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (value >= rune(0x2000) && value <= rune(0x200a))
}

fn rust_trim(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && rust_whitespace(runes[start]) { start++ }
	for end > start && rust_whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}
