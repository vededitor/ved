// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/file_content/src/file_content.rs.
module filecontent

import encoding.utf8

// Classifies file contents as text or binary and decodes text of any
// supported encoding into UTF-8, both whole and as a stream.

// Number of leading bytes that analyze_byte_content inspects.
pub const file_analysis_bytes = 1024
pub const decoding_block_bytes = 64 * 1024

// Text produced by decode_text, with what is needed to write it back via encode_text.
pub struct DecodedText {
pub:
	// The decoded UTF-8 text.
	text string
	// The encoding the bytes were decoded from.
	encoding Encoding
	// Whether the bytes started with a byte order mark.
	has_bom bool
}

pub fn read_byte_header(mut reader Reader) !ByteHeader {
	mut header := []u8{len: file_analysis_bytes}
	mut length := 0
	for length < header.len {
		read := read_remaining(mut reader, mut header, length) or {
			if err.code() == interrupted_error { continue }
			return err
		}
		if read == 0 {
			header.trim(length)
			return ByteHeader{ bytes: header, eof: true }
		}
		length += read
	}
	return ByteHeader{ bytes: header, eof: false }
}

// The slice is valid for this call: start is checked, and the backing array is
// neither resized nor moved until read returns. This narrow unsafe operation is
// required by V when taking a mutable array-slice address; no borrow escapes.
fn read_remaining(mut reader Reader, mut buffer []u8, start int) !int {
	mut tail := unsafe { &buffer[start..] }
	return reader.read(mut tail)
}

// Inspects the start of a file.
// Returns the BOM encoding, if any, and otherwise the ByteContent classification of the prefix.
pub fn decode_byte_header(prefix &[]u8) HeaderClassification {
	if encoding := bom_encoding(prefix) {
		return HeaderClassification{ bom_encoding: encoding, content: .unknown }
	}
	return HeaderClassification{ content: analyze_byte_content(prefix) }
}

fn bom_encoding(prefix &[]u8) ?Encoding {
	bytes := *prefix
	if bytes.len >= 3 && bytes[0] == 0xef && bytes[1] == 0xbb && bytes[2] == 0xbf {
		return utf8_encoding
	}
	if bytes.len >= 2 && bytes[0] == 0xfe && bytes[1] == 0xff { return utf16be_encoding }
	if bytes.len >= 2 && bytes[0] == 0xff && bytes[1] == 0xfe { return utf16le_encoding }
	return none
}

// Decodes a whole file into UTF-8, detecting its encoding.
// Fails when the bytes are classified as ByteContent.binary.
pub fn decode_text(bytes []u8, mut codecs Codecs) !DecodedText {
	classification := decode_byte_header(&bytes)
	if encoding := classification.bom_encoding {
		return DecodedText{ text: codecs.decode(&bytes, encoding, true), encoding: encoding, has_bom: true }
	}
	if encoding := classification.content.encoding() {
		return DecodedText{ text: codecs.decode(&bytes, encoding, false), encoding: encoding }
	}
	if classification.content == .binary {
		return error('Binary files cannot be decoded into text')
	}
	if view := utf8.view(&bytes) {
		mut has_escape := false
		for byte in bytes {
			if byte == 0x1b {
				has_escape = true
				break
			}
		}
		if !has_escape { return DecodedText{ text: view.str(), encoding: utf8_encoding } }
	}
	return decode_with_detected_encoding(bytes, mut codecs)
}

// A poll is one segment of the Rust async future. Pending means precisely the
// source's yield_now().await boundary after feeding one complete 64 KiB block.
// The executor must schedule a later poll instead of spinning on pending.
pub struct DetectionTask['a] implements Drop {
mut:
	inner     ReaderLease['a]
	detectors []EncodingDetector
	block     []u8
	length    int
	completed bool
	dropped   bool
}

pub fn detect_encoding['a](reader ReaderLease['a], mut codecs Codecs) DetectionTask['a] {
	return DetectionTask['a]{ inner: reader, detectors: [codecs.new_detector()], block: []u8{len: decoding_block_bytes} }
}

fn (mut task DetectionTask['a]) drop['a]() {
	if task.dropped { return }
	task.dropped = true
	for task.detectors.len > 0 {
		detector := task.detectors.pop()
		drop_owned(detector)
	}
	task.inner.drop()
	unsafe {
		task.detectors.free()
		task.block.free()
	}
}

pub fn (mut task DetectionTask['a]) poll['a]() !DetectionPoll {
	if task.completed { return error('encoding detection was already completed') }
	for {
		read := read_lease_remaining(mut task.inner, mut task.block, task.length) or {
			if err.code() == interrupted_error { continue }
			task.completed = true
			return err
		}
		if read == 0 {
			bytes := &task.block[..task.length]
			task.detectors[0].feed(bytes, true)
			encoding := task.detectors[0].guess(true)
			task.completed = true
			return DetectionPoll{ kind: .ready, encoding: encoding }
		}
		task.length += read
		if task.length == task.block.len {
			task.detectors[0].feed(&task.block, false)
			task.length = 0
			return DetectionPoll{ kind: .pending }
		}
	}
	return error('unreachable encoding detection state')
}

fn read_lease_remaining['a](mut reader ReaderLease['a], mut buffer []u8, start int) !int {
	mut tail := unsafe { &buffer[start..] }
	return reader.read(mut tail)
}

// Inverse of decode_text: encodes UTF-8 text into encoding, prepending a BOM when asked.
pub fn encode_text(text string, encoding Encoding, has_bom bool, mut codecs Codecs) []u8 {
	if encoding == utf8_encoding && !has_bom { return text.bytes() }
	// encoding_rs follows the WHATWG standard and encodes UTF-16 labels as UTF-8.
	if encoding == utf16be_encoding || encoding == utf16le_encoding {
		mut bytes := []u8{cap: text.len * 2 + 2}
		little := encoding == utf16le_encoding
		if has_bom { append_u16(mut bytes, 0xfeff, little) }
		for ch in text.runes() {
			code := u32(ch)
			if code < 0x10000 {
				append_u16(mut bytes, u16(code), little)
			} else {
				value := code - 0x10000
				append_u16(mut bytes, u16(0xd800 + (value >> 10)), little)
				append_u16(mut bytes, u16(0xdc00 + (value & 0x3ff)), little)
			}
		}
		return bytes
	}
	encoded := codecs.encode(&text, encoding)
	if has_bom && encoding == utf8_encoding {
		mut bytes := []u8{cap: encoded.len + 3}
		bytes << [u8(0xef), 0xbb, 0xbf]
		bytes << encoded
		return bytes
	}
	return encoded
}

fn append_u16(mut bytes []u8, code u16, little bool) {
	if little {
		bytes << u8(code)
		bytes << u8(code >> 8)
	} else {
		bytes << u8(code >> 8)
		bytes << u8(code)
	}
}

// A Read adapter that transcodes its source into UTF-8 block by block, with bounded memory.
pub struct DecodingReader['a] implements Drop {
mut:
	inner           ReaderLease['a]
	decoders        []Decoder
	input           []u8
	output          []u8
	output_position int
	finished        bool
	dropped         bool
}

pub fn new_decoding_reader['a](inner ReaderLease['a], encoding Encoding, mut codecs Codecs) DecodingReader['a] {
	return DecodingReader['a]{ inner: inner, decoders: [codecs.new_decoder(encoding)], input: []u8{len: decoding_block_bytes} }
}

fn (mut reader DecodingReader['a]) drop['a]() {
	if reader.dropped { return }
	reader.dropped = true
	for reader.decoders.len > 0 {
		decoder := reader.decoders.pop()
		drop_owned(decoder)
	}
	reader.inner.drop()
	unsafe {
		reader.decoders.free()
		reader.input.free()
		reader.output.free()
	}
}

pub fn (reader &DecodingReader['a]) encoding['a]() Encoding { return reader.decoders[0].encoding() }

fn (mut reader DecodingReader['a]) fill_output['a]() ! {
	reader.output.clear()
	reader.output_position = 0
	read := reader.inner.read(mut reader.input)!
	reader.finished = read == 0
	block := &reader.input[..read]
	decode_block(mut reader.decoders[0], block, reader.finished, mut reader.output)!
}

pub fn (mut reader DecodingReader['a]) read['a](mut buffer []u8) !int {
	if buffer.len == 0 { return 0 }
	for reader.output_position == reader.output.len {
		if reader.finished { return 0 }
		reader.fill_output() or {
			if err.code() == interrupted_error { continue }
			return err
		}
	}
	count := int_min(reader.output.len - reader.output_position, buffer.len)
	for index in 0 .. count { buffer[index] = reader.output[reader.output_position + index] }
	reader.output_position += count
	return count
}

fn decode_block(mut decoder Decoder, block &[]u8, last bool, mut output []u8) ! {
	capacity := decoder.max_utf8_buffer_length(block.len) or { return error_with_code('decoded block is too large', out_of_memory_error) }
	start := output.len
	output << []u8{len: capacity}
	progress := decode_into_tail(mut decoder, block, last, mut output, start)
	output.trim(start + progress.written)
	if progress.result != .input_empty || progress.consumed != block.len {
		return error('decoder did not consume the whole block')
	}
}

// output has already been grown. The temporary mutable view ends before the
// caller truncates it; the decoder contract forbids retaining this borrow.
fn decode_into_tail(mut decoder Decoder, block &[]u8, last bool, mut output []u8, start int) DecodeProgress {
	mut tail := unsafe { &output[start..] }
	return decoder.decode_to_utf8(block, mut tail, last)
}

fn decode_with_detected_encoding(bytes []u8, mut codecs Codecs) DecodedText {
	mut detector := codecs.new_detector()
	detector.feed(&bytes, true)
	encoding := detector.guess(true)
	drop_owned(detector)
	return DecodedText{ text: codecs.decode(&bytes, encoding, false), encoding: encoding }
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }
