// SPDX-License-Identifier: GPL-3.0-or-later
module worktree

pub const stream_block_bytes = 1024 * 1024

pub struct DecodedText implements IClone {
pub:
	text        string
	line_ending LineEnding
	encoding    string
	has_bom     bool
}

pub struct TextRope implements IClone {
pub mut:
	chunks []string
}

pub struct NormalizationScratch implements IClone {
pub mut:
	bytes []u8
}

pub struct Utf8Rope implements IClone {
pub:
	rope        TextRope
	line_ending LineEnding
}

struct Utf8Prefix {
	length     int
	incomplete bool
	invalid    bool
}

// Validate UTF-8 at byte boundaries, including overlong, surrogate and maximum
// scalar constraints. Only a valid but incomplete suffix can cross a read block.
fn inspect_utf8(bytes &[]u8) Utf8Prefix {
	mut offset := 0
	for offset < bytes.len {
		first := bytes[offset]
		if first < 0x80 {
			offset++
			continue
		}
		length := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if length == 0 { return Utf8Prefix{ length: offset, invalid: true } }
		for index in 1 .. length {
			if offset + index >= bytes.len { return Utf8Prefix{ length: offset, incomplete: true } }
			value := bytes[offset + index]
			if value < 0x80 || value > 0xbf { return Utf8Prefix{ length: offset, invalid: true } }
			if index == 1 && ((first == 0xe0 && value < 0xa0) || (first == 0xed && value > 0x9f) || (first == 0xf0 && value < 0x90) || (first == 0xf4 && value > 0x8f)) {
				return Utf8Prefix{ length: offset, invalid: true }
			}
		}
		offset += length
	}
	return Utf8Prefix{ length: bytes.len }
}

pub fn utf8_prefix_length(bytes &[]u8, eof bool) int {
	result := inspect_utf8(bytes)
	// The prefix index remains useful at EOF too. Callers requiring a complete
	// string compare it to bytes.len; streaming additionally checks incomplete.
	if eof && result.incomplete { return result.length }
	return result.length
}

fn default_line_ending() LineEnding {
	$if unix {
		return .unix
	} $else {
		return .windows
	}
}

fn detect_line_ending(text string) LineEnding {
	// text::LineEnding::detect examines the first LF within 1000 bytes. The
	// byte scan cannot mistake a multibyte UTF-8 continuation for LF or CR.
	end := if text.len < 1000 { text.len } else { 1000 }
	for offset in 0 .. end {
		if text[offset] == `\n` {
			return if offset > 0 && text[offset - 1] == `\r` { .windows } else { .unix }
		}
	}
	return default_line_ending()
}

fn require_reader(reply FsReply, operation string) !NativeLease {
	lease := reply.lease or { return error('${operation} returned no native reader lease') }
	if lease.token == 0 || lease.kind !in [.reader, .file_handle] {
		return error('${operation} returned an invalid native reader lease')
	}
	return lease
}

fn release_reader(lease NativeLease, fs &FsBridge) {
	fs.release(lease) or { git_error(fs, 'releasing native reader: ${err}') }
}

// Native open/read/rewind and the sibling file_content codecs are the only
// external operations here. Fast-path selection, fallback, UTF-8 validation,
// chunking, normalization and native-reader release order execute in V.
pub fn decode_file_text_to_rope(fs &FsBridge, abs_path string) !DecodedText {
	opened := fs.call(FsRequest{ operation: .open_sync, path: abs_path }) or {
		return error('opening file ${abs_path}: ${err}')
	}
	file := require_reader(opened, 'open_sync')!
	defer { release_reader(file, fs) }
	header := fs.call(FsRequest{ operation: .read_byte_header, resource: file, path: abs_path }) or {
		return error('reading bytes of the file ${abs_path}: ${err}')
	}
	classification := fs.call(FsRequest{ operation: .decode_header, resource: file, bytes: header.bytes.clone() })!
	if classification.binary { return error('Binary files are not supported') }
	if classification.bom_encoding == none && classification.unknown_encoding {
		fast := stream_utf8_into_rope(fs, file, header.bytes.clone(), header.eof, abs_path, true)!
		if decoded := fast.value {
			return DecodedText{ text: decoded.rope.chunks.join(''), line_ending: decoded.line_ending, encoding: 'UTF-8', has_bom: false }
		}
	}
	fs.call(FsRequest{ operation: .rewind, resource: file, path: abs_path })!
	mut encoding := if bom := classification.bom_encoding {
		bom.clone()
	} else {
		classification.encoding.clone()
	}
	if encoding.len == 0 {
		if !classification.unknown_encoding {
			return error('decode_header returned no encoding classification')
		}
		detected := fs.call(FsRequest{ operation: .detect_encoding, resource: file, path: abs_path })!
		if detected.encoding.len == 0 { return error('detect_encoding returned no encoding') }
		encoding = detected.encoding.clone()
		fs.call(FsRequest{ operation: .rewind, resource: file, path: abs_path })!
	}
	created := fs.call(FsRequest{ operation: .decoding_reader, resource: file, path: abs_path, encoding: encoding })!
	reader := require_reader(created, 'decoding_reader')!
	defer { release_reader(reader, fs) }
	decoded_result := stream_utf8_into_rope(fs, reader, []u8{}, false, abs_path, false)!
	decoded := decoded_result.value or { return error('decoding the file ${abs_path}') }
	// DecodingReader can override the requested encoding when it consumes a
	// BOM, so use its reported actual encoding, not the initial detector result.
	final_encoding := fs.call(FsRequest{ operation: .reader_encoding, resource: reader, path: abs_path })!
	if final_encoding.encoding.len == 0 {
		return error('decoding reader returned no final encoding')
	}
	return DecodedText{
		text:        decoded.rope.chunks.join('')
		line_ending: decoded.line_ending
		encoding:    final_encoding.encoding
		has_bom:     classification.bom_encoding != none
	}
}

pub fn stream_utf8_into_rope(fs &FsBridge, file NativeLease, prefix []u8, reached_eof bool, abs_path string, reject_escape_sequences bool) !OptionalValue[Utf8Rope] {
	mut rope := TextRope{}
	mut ending := ?LineEnding(none)
	mut scratch := NormalizationScratch{}
	mut pending := prefix.clone()
	mut eof := reached_eof
	for {
		// Fill a block before constructing owned rope chunks. Keep native read
		// ordering and retain any incomplete UTF-8 scalar for the next block.
		for !eof && pending.len < stream_block_bytes {
			reply := fs.call(FsRequest{ operation: .read, resource: file, path: abs_path, block_size: stream_block_bytes }) or {
				return error('reading bytes of the file ${abs_path}: ${err}')
			}
			if reply.bytes.len == 0 { eof = true } else { pending << reply.bytes }
		}
		prefix_state := inspect_utf8(&pending)
		if prefix_state.invalid || (prefix_state.incomplete && eof) {
			return OptionalValue[Utf8Rope]{}
		}
		valid_len := prefix_state.length
		// A CR at the block boundary must wait for a possible following LF.
		emit_len := if !eof && valid_len > 0 && pending[valid_len - 1] == `\r` {
			valid_len - 1
		} else {
			valid_len
		}
		text := pending[..emit_len].bytestr()
		// ISO-2022-JP can pass UTF-8 validation while needing full detection.
		if reject_escape_sequences && text.contains('\x1b') { return OptionalValue[Utf8Rope]{} }
		if ending == none && text.len > 0 { ending = detect_line_ending(text) }
		push_normalized(mut rope, text, mut scratch)
		pending = pending[emit_len..].clone()
		if eof { break }
		fs.call(FsRequest{ operation: .yield_now })!
	}
	if pending.len > 0 { return OptionalValue[Utf8Rope]{} }
	return OptionalValue[Utf8Rope]{ value: Utf8Rope{ rope: rope, line_ending: ending or { default_line_ending() } } }
}

pub fn push_normalized(mut rope TextRope, text string, mut scratch NormalizationScratch) {
	if !text.contains('\r') {
		rope.chunks << text.clone()
		return
	}
	// Keep a reusable byte buffer, as Rust String::clear/reserve does. Repeated
	// immutable string concatenation would become quadratic on CR-heavy files.
	if scratch.bytes.cap < text.len {
		scratch.bytes = []u8{cap: text.len}
	} else {
		scratch.bytes.clear()
	}
	mut start := 0
	mut index := 0
	for index < text.len {
		if text[index] == `\r` {
			scratch.bytes << text[start..index].bytes()
			scratch.bytes << u8(`\n`)
			index += if index + 1 < text.len && text[index + 1] == `\n` { 2 } else { 1 }
			start = index
		} else {
			index++
		}
	}
	scratch.bytes << text[start..].bytes()
	rope.chunks << scratch.bytes.bytestr()
}
