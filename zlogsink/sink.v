// SPDX-License-Identifier: Apache-2.0
module zlogsink

import os
import sync
import sync.arc
import time

$if windows {
	#include <io.h>
} $else {
	#include <unistd.h>
}
fn C.write(int, voidptr, uint) int
fn C._write(int, voidptr, u32) int

// ANSI color escape codes for log levels
pub const ansi_reset = '\x1b[0m'
pub const ansi_bold = '\x1b[1m'
const ansi_red = '\x1b[31m'
const ansi_yellow = '\x1b[33m'
const ansi_green = '\x1b[32m'
const ansi_blue = '\x1b[34m'
const ansi_magenta = '\x1b[35m'

pub enum Level { off error warn info debug trace }

pub struct Record['a] {
pub:
	scope &'a []string
	level Level
	message &'a string
	module_path ?&'a string
	line ?u32
}

pub struct Sink {
	state arc.Arc[SinkState]
}
struct SinkState {
	file_lock arc.Arc[SinkMutex]
	console_lock arc.Arc[SinkMutex]
	backend Backend
	// NB: Since this can be accessed in tests, we probably should stick to atomics here.
	/// Whether stdout output is enabled.
	stdout_enabled arc.Atomic[bool]
	/// Whether stderr output is enabled.
	stderr_enabled arc.Atomic[bool]
	/// Atomic counter for the size of the log file in bytes.
	file_size arc.Atomic[u64]
mut:
	/// Is Some(file) if file output is enabled.
	files []SinkFile
	path ?string
	path_rotate ?string
	initialized bool
}

/// Maximum size of the log file before it will be rotated, in bytes.
pub const sink_file_size_bytes_max = u64(1024*1024) // 1 MB

struct SinkMutex implements Drop {
mut:
	raw sync.Mutex
}
fn (mut guard SinkMutex) drop() { guard.raw.destroy() }
fn (guard &SinkMutex) lock() { mut raw := unsafe { &SinkMutex(guard) }; raw.raw.lock() }
fn (guard &SinkMutex) try_lock() bool { mut raw := unsafe { &SinkMutex(guard) }; return raw.raw.try_lock() }
fn (guard &SinkMutex) unlock() { mut raw := unsafe { &SinkMutex(guard) }; raw.raw.unlock() }

@[heap]
pub struct SinkFile implements Owned, Drop {
mut:
	file os.File
	closed bool
}
fn (mut file SinkFile) drop() { if !file.closed { file.file.close(); file.closed = true } }

// The native console/time boundary allows deterministic tests. File operations
// use real OS files with unbuffered descriptor writes, as Rust std::fs::File does.
pub struct Backend {
pub:
	local_timestamp fn () string = local_timestamp
	write_console fn (stderr bool, text &string) ! = write_console
	flush_console fn (stderr bool) ! = flush_console
}
fn local_timestamp() string {
	now := time.now()
	offset := time.offset()
	sign := if offset < 0 { '-' } else { '+' }
	absolute := if offset < 0 { -offset } else { offset }
	return '${now.year:04}-${now.month:02}-${now.day:02}T${now.hour:02}:${now.minute:02}:${now.second:02}${sign}${absolute/3600:02}:${(absolute%3600)/60:02}'
}
fn write_descriptor(fd int, bytes &[]u8) !int {
	mut written := 0
	$if windows { written = C._write(fd,bytes.data,u32(bytes.len)) } $else { written = C.write(fd,bytes.data,uint(bytes.len)) }
	if written < 0 { return error('log write failed: ${os.last_error()}') }
	return written
}
fn write_console(stderr bool, text &string) ! {
	bytes := text.bytes()
	mut written := 0
	for written < bytes.len {
		part := bytes[written..]
		count := write_descriptor(if stderr {2}else{1},&part)!
		if count == 0 { return error('log write returned zero bytes') }
		written += count
	}
}
fn flush_console(stderr bool) ! {
	mut file := if stderr {os.stderr()}else{os.stdout()}
	file.flush()
}

pub fn new_sink(backend Backend) Sink {
	return Sink{state:arc.new(SinkState{
		file_lock:arc.new(SinkMutex{}),console_lock:arc.new(SinkMutex{}),backend:backend,
		stdout_enabled:arc.new_atomic(false),stderr_enabled:arc.new_atomic(false),file_size:arc.new_atomic(u64(0))
	})}
}
pub fn (sink &Sink) clone() Sink { return Sink{state:sink.state.clone()} }

pub fn (sink &Sink) init_output_stdout() {
	// Use atomics here instead of just a `static mut`, since in the context
	// of tests these accesses can be multi-threaded.
	sink.state.get().stdout_enabled.store(true)
}
pub fn (sink &Sink) init_output_stderr() { sink.state.get().stderr_enabled.store(true) }

pub fn (sink &Sink) init_output_file(path &string, path_rotate ?&string) ! {
	mut state := unsafe { &SinkState(sink.state.get()) }
	if !state.file_lock.get().try_lock() { panic('Log file lock is available during init') }
	defer { state.file_lock.get().unlock() }
	if state.initialized { panic('Init file output should only be called once') }
	state.initialized = true
	state.path = path.clone()
	if rotate := path_rotate { state.path_rotate = rotate.clone() }
	file := open_or_create_log_file(path,path_rotate,sink_file_size_bytes_max)!
	state.file_size.store(os.file_size(*path))
	state.files << file
}

pub fn open_or_create_log_file(path &string, path_rotate ?&string, maximum u64) !SinkFile {
	if os.exists(*path) && os.file_size(*path) >= maximum {
		mut rotated := rotate_log_file(path,path_rotate)!
		if rotated.files.len == 0 { panic('configured log path must open a file') }
		return rotated.files.pop()
	}
	return SinkFile{file:os.open_file(*path,'ab')!}
}

pub const level_output_strings = [
	'     ', // nop: ERROR = 1
	'ERROR', //
	'WARN ', //
	'INFO ', //
	'DEBUG', //
	'TRACE', //
]

// Colors for different log levels
const level_ansi_colors = [
	'', // nop
	ansi_red, // Error: Red
	ansi_yellow, // Warn: Yellow
	ansi_green, // Info: Green
	ansi_blue, // Debug: Blue
	ansi_magenta, // Trace: Magenta
]

// PERF: batching
pub fn (sink &Sink) submit['a](record Record['a]) {
	assert record.scope.len == 4
	mut line := record.line
	if path := record.module_path {
		if !path.ends_with('.rs') { line = none }
	} else { line = none }
	// Only render line numbers for actual rust files emitted by `log_err` and friends
	mut state := unsafe { &SinkState(sink.state.get()) }
	to_stdout := state.stdout_enabled.load()
	if to_stdout || state.stderr_enabled.load() {
		state.console_lock.get().lock()
		formatted := SourceFmt['a]{scope:record.scope,module_path:record.module_path,line:line,ansi:true}.fmt()
		text := '${state.backend.local_timestamp()} ${ansi_bold}${level_ansi_colors[int(record.level)]}${level_output_strings[int(record.level)]}${ansi_reset} ${formatted} ${*record.message}\n'
		state.backend.write_console(!to_stdout,&text) or {}
		state.console_lock.get().unlock()
	}
	state.file_lock.get().lock()
	defer { state.file_lock.get().unlock() }
	if state.files.len == 0 { return }
	formatted := SourceFmt['a]{scope:record.scope,module_path:record.module_path,line:line,ansi:false}.fmt()
	text := '${state.backend.local_timestamp()} ${level_output_strings[int(record.level)]} ${formatted} ${*record.message}\n'
	written := write_record(&state.files[0],&text)
	file_size := state.file_size.add(written)+written
	if file_size > sink_file_size_bytes_max {
		state.files.clear()
		if rotation := rotate_state_file(state) {
			mut result := rotation
			if result.files.len > 0 { state.files << result.files.pop() }
		} else { eprintln('Failed to open log file: ${err.msg()}') }
		state.file_size.store(0)
	}
}

pub struct SizedWriter['a] {
	file &'a SinkFile
pub mut:
	written u64
}
pub fn (mut writer SizedWriter['a]) write['a](buf &[]u8) !int {
	write_descriptor(writer.file.file.fd,buf)!
	writer.written += u64(buf.len)
	return buf.len
}
pub fn (mut writer SizedWriter['a]) flush['a]() ! {
	// Unbuffered std::fs::File writes have no pending user-space buffer.
}
fn write_record(file &SinkFile, text &string) u64 {
	mut writer := SizedWriter{file:file}
	bytes := text.bytes()
	writer.write(&bytes) or {}
	return writer.written
}

pub fn (sink &Sink) flush() {
	mut state := unsafe { &SinkState(sink.state.get()) }
	if state.stdout_enabled.load() {
		state.console_lock.get().lock()
		state.backend.flush_console(false) or {}
		state.console_lock.get().unlock()
	}
	state.file_lock.get().lock()
	defer { state.file_lock.get().unlock() }
	if state.files.len > 0 {
		mut writer := SizedWriter{file:&state.files[0]}
		writer.flush() or { eprintln('Failed to flush log file: ${err.msg()}') }
	}
}

pub struct SourceFmt['a] {
pub:
	scope &'a []string
	module_path ?&'a string
	line ?u32
	ansi bool
}

pub fn (source &SourceFmt['a]) fmt['a]() string {
	assert source.scope.len == 4
	mut text := '['
	if source.ansi { text += ansi_bold }
	// NOTE: if no longer prefixing scopes with their crate name, check if scope[0] is empty
	if ((*source.scope)[1].len == 0 && source.module_path != none) || (*source.scope)[0].len == 0 {
		if path := source.module_path { text += *path } else { text += '?' }
	} else {
		text += (*source.scope)[0]
		for i in 1..4 {
			if (*source.scope)[i].len == 0 { break }
			text += '.' + (*source.scope)[i]
		}
	}
	if line := source.line { text += ':${line}' }
	if source.ansi { text += ansi_reset }
	return text + ']'
}

pub struct RotationResult {
pub mut:
	files []SinkFile
}

pub fn rotate_log_file(path ?&string, path_rotate ?&string) !RotationResult {
	mut rotation_error := ?string(none)
	if source := path {
		if rotate := path_rotate {
			os.cp(*source,*rotate) or { rotation_error = err.msg() }
		} else { rotation_error = 'No rotation log file path configured' }
	} else { rotation_error = 'No log file path configured' }
	if failure := rotation_error {
		eprintln('Log file rotation failed. Truncating log file anyways: ${failure}')
	}
	if source := path { return RotationResult{files:[SinkFile{file:os.open_file(*source,'wb')!}]} }
	return RotationResult{}
}

fn rotate_state_file(state &SinkState) !RotationResult {
	if path := state.path {
		if rotate := state.path_rotate { return rotate_log_file(&path,&rotate) }
		return rotate_log_file(&path,none)
	}
	return rotate_log_file(none,none)
}
