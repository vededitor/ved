// SPDX-License-Identifier: GPL-3.0-or-later
module gitcloneprogress

// Sibling async-read adapter. A read returns 0 on EOF; a failure propagates.
// The adapter can wait for its asynchronous source before returning.
pub interface Reader {
mut:
	read(mut buffer []u8) !int
}

pub type ProgressCallback = fn (string)

pub fn read(mut stderr Reader, on_progress ProgressCallback) ![]u8 {
	mut stderr_output := []u8{}
	mut read_buffer := []u8{len: 8192}
	mut progress := new()
	for {
		count := stderr.read(mut read_buffer)!
		if count == 0 { break }
		if count < 0 || count > read_buffer.len { return error('invalid read length') }
		bytes := read_buffer[..count].clone()
		stderr_output << bytes.clone()
		progress.push(&bytes, on_progress)
	}
	progress.finish(on_progress)
	return stderr_output
}

// Equivalent of Rust String::from_utf8_lossy. Invalid sequences are replaced
// with U+FFFD, with truncated valid prefixes replaced once.
fn utf8_lossy(bytes &[]u8) string {
	mut result := []u8{cap: bytes.len}
	mut i := 0
	for i < bytes.len {
		b := (*bytes)[i]
		if b < 0x80 {
			result << b
			i++
			continue
		}
		width := if b >= 0xc2 && b <= 0xdf { 2 } else if b >= 0xe0 && b <= 0xef { 3 } else if b >= 0xf0 && b <= 0xf4 { 4 } else { 0 }
		mut consumed := 1
		if width > 0 {
			for consumed < width && i + consumed < bytes.len {
				next := (*bytes)[i + consumed]
				if next < 0x80 || next > 0xbf { break }
				if consumed == 1 && ((b == 0xe0 && next < 0xa0) || (b == 0xed && next > 0x9f) || (b == 0xf0 && next < 0x90) || (b == 0xf4 && next > 0x8f)) { break }
				consumed++
			}
		}
		if width > 0 && consumed == width {
			for j in i .. i + consumed { result << (*bytes)[j] }
		} else {
			result << u8(0xef)
			result << u8(0xbf)
			result << u8(0xbd)
		}
		i += consumed
	}
	return result.bytestr()
}

pub fn failure_message(stderr &[]u8) string {
	text := utf8_lossy(stderr)
	lines := text.replace('\r', '\n').split('\n')
	for i := lines.len - 1; i >= 0; i-- {
		line := lines[i].trim_space()
		if line.len > 0 { return line.clone() }
	}
	return 'unknown error'
}

pub struct GitCloneProgress {
mut:
	pending []u8
	last_message ?string
}

pub fn new() GitCloneProgress {
	return GitCloneProgress{}
}

pub fn (mut progress GitCloneProgress) push(bytes &[]u8, on_progress ProgressCallback) {
	for byte in *bytes {
		if byte == 13 || byte == 10 {
			progress.flush(on_progress)
		} else {
			progress.pending << byte
		}
	}
}

pub fn (mut progress GitCloneProgress) finish(on_progress ProgressCallback) {
	progress.flush(on_progress)
}

fn (mut progress GitCloneProgress) flush(on_progress ProgressCallback) {
	if progress.pending.len == 0 { return }
	decoded := utf8_lossy(&progress.pending)
	message := decoded.trim_space().clone()
	mut duplicate := false
	if previous := progress.last_message {
		duplicate = previous == message
	}
	if message.len > 0 && !duplicate {
		progress.last_message = message.clone()
		on_progress(message)
	}
	progress.pending.clear()
}
