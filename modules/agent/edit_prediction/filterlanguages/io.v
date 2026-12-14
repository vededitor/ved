module filterlanguages

import os
import encoding.utf8

#include <stdio.h>

fn C.fopen(&char, &char) &C.FILE
fn C.fgetc(&C.FILE) int
fn C.ferror(&C.FILE) int
fn C.fclose(&C.FILE) int
fn C.fflush(&C.FILE) int
fn C.fwrite(voidptr, uint, uint, &C.FILE) uint

pub struct LineRead {
pub:
	has_line bool
	line     string
}

// Owns a file stream, or borrows the process stdin stream. Rust Box<dyn BufRead>
// becomes a move-only native handle whose Drop closes only an owned file.
pub struct LineStream implements Owned, Drop {
mut:
	stream        &C.FILE = unsafe { nil }
	close_on_drop bool
}

pub fn read_lines_streaming(input ?&string) !LineStream {
	if path := input {
		if path.contains('\x00') { return error('path contains a null byte') }
		stream := unsafe { C.fopen(&char(path.str), c'rb') }
		if isnil(stream) { return error("failed to open '${*path}'") }
		return LineStream{ stream: stream, close_on_drop: true }
	}
	return LineStream{ stream: C.stdin }
}

pub fn (mut lines LineStream) next() !LineRead {
	if isnil(lines.stream) { return error('stream is closed') }
	mut bytes := []u8{}
	mut terminated := false
	for {
		byte := C.fgetc(lines.stream)
		if byte == C.EOF {
			if C.ferror(lines.stream) != 0 { return error('file read error') }
			break
		}
		if byte == 10 {
			terminated = true
			break
		}
		bytes << u8(byte)
	}
	if bytes.len == 0 && !terminated { return LineRead{} }
	if terminated && bytes.len > 0 && bytes[bytes.len - 1] == 13 { bytes.delete_last() }
	line := bytes.bytestr()
	if !utf8.validate_str(line) { return error('stream did not contain valid UTF-8') }
	return LineRead{ has_line: true, line: line }
}

pub fn (mut lines LineStream) close() {
	if lines.close_on_drop && !isnil(lines.stream) { C.fclose(lines.stream) }
	lines.stream = unsafe { nil }
	lines.close_on_drop = false
}

struct FileWriter implements Owned, Drop {
mut:
	stream        &C.FILE = unsafe { nil }
	close_on_drop bool
}

fn open_writer(output ?&string) !FileWriter {
	if path := output {
		return open_path_writer(path)
	}
	return FileWriter{ stream: C.stdout }
}

// Keep the owned parent path at function scope. The current ownership compiler
// emits duplicate string cleanup when that local is in an option-guard return.
fn open_path_writer(path &string) !FileWriter {
	if path.contains('\x00') { return error('path contains a null byte') }
	parent := os.dir(*path)
	if parent != '' && parent != '.' {
		os.mkdir_all(parent) or { return error("failed to create directory '${parent}': ${err}") }
	}
	stream := unsafe { C.fopen(&char(path.str), c'wb') }
	if isnil(stream) { return error("failed to create '${*path}'") }
	return FileWriter{ stream: stream, close_on_drop: true }
}

fn (mut writer FileWriter) write_line(line &string) ! {
	if isnil(writer.stream) { return error('writer is closed') }
	count := unsafe { C.fwrite(line.str, 1, uint(line.len), writer.stream) }
	if count != uint(line.len) { return error('failed to write line') }
	if C.fwrite(c'\n', 1, 1, writer.stream) != 1 { return error('failed to write newline') }
}

fn (mut writer FileWriter) flush() ! {
	if isnil(writer.stream) { return error('writer is closed') }
	if C.fflush(writer.stream) != 0 { return error('failed to flush output') }
}

fn (mut writer FileWriter) close() {
	if writer.close_on_drop && !isnil(writer.stream) { C.fclose(writer.stream) }
	writer.stream = unsafe { nil }
	writer.close_on_drop = false
}

fn (mut lines LineStream) drop() { lines.close() }

fn (mut writer FileWriter) drop() { writer.close() }
