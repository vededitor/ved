// SPDX-License-Identifier: GPL-3.0-or-later
module filecontent

// Verdict of analyze_byte_content on a file prefix.
pub enum ByteContent {
	// UTF-16 little-endian text without a BOM.
	utf16_le
	// UTF-16 big-endian text without a BOM.
	utf16_be
	// Not text; the file must not be decoded or searched.
	binary
	// Text in UTF-8 or some yet unknown encoding.
	unknown
}

// The encoding this classification pins down, if any.
pub fn (content ByteContent) encoding() ?Encoding {
	return match content {
		.utf16_le { utf16le_encoding }
		.utf16_be { utf16be_encoding }
		.binary, .unknown { none }
	}
}

// Classifies the first file_analysis_bytes of a file.
//
// Heuristic check using null byte distribution plus a generic text-likeness
// heuristic. This prefers UTF-16 when many bytes are NUL and otherwise
// distinguishes between text-like and binary-like content.
pub fn analyze_byte_content(input &[]u8) ByteContent {
	bytes := *input
	if bytes.len < 2 { return .unknown }
	if has_binary_header(input, &known_binary_headers) { return .binary }
	limit := int_min(bytes.len, file_analysis_bytes)
	mut even_null_count := 0
	mut odd_null_count := 0
	mut non_text_like_count := 0
	for index in 0 .. limit {
		byte := bytes[index]
		if byte == 0 {
			if index % 2 == 0 { even_null_count++ } else { odd_null_count++ }
			non_text_like_count++
			continue
		}
		is_text_like := byte == `\t` || byte == `\n` || byte == `\r` || byte == 0x0c || (byte >= 0x20 && byte <= 0x7e) || (byte >= 0x80 && byte <= 0xbf) || (byte >= 0xc2 && byte <= 0xf4)
		if !is_text_like { non_text_like_count++ }
	}
	total_null_count := even_null_count + odd_null_count
	has_significant_nulls := total_null_count > 0 && total_null_count >= limit / 16
	nulls_skew_to_even := even_null_count > odd_null_count * 4
	nulls_skew_to_odd := odd_null_count > even_null_count * 4
	if has_significant_nulls {
		sample := &bytes[..limit]
		// UTF-16BE ASCII: [0x00, char] — nulls at even positions (high byte first)
		// UTF-16LE ASCII: [char, 0x00] — nulls at odd positions (low byte first)
		if nulls_skew_to_even && is_plausible_utf16_text(sample, false) { return .utf16_be }
		if nulls_skew_to_odd && is_plausible_utf16_text(sample, true) { return .utf16_le }
		return .binary
	}
	if has_binary_header(input, &additional_binary_headers) || is_bitmap_header(input) || is_gguf_header(input) || is_safetensors_header(input) {
		return .binary
	}
	return if total_null_count == 0 || non_text_like_count * 100 < limit * 8 {
		.unknown
	} else {
		.binary
	}
}

// Preserve partition_point's logarithmic header lookup and the original sorted
// prefix table; a linear scan is unnecessary for every analyzed file.
fn has_binary_header(input &[]u8, table &[][]u8) bool {
	headers := *table
	mut lo := 0
	mut hi := headers.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if compare_bytes(&headers[mid], input) <= 0 { lo = mid + 1 } else { hi = mid }
	}
	if lo == 0 { return false }
	return starts_with(input, &headers[lo - 1])
}

fn compare_bytes(a_ref &[]u8, b_ref &[]u8) int {
	a := *a_ref
	b := *b_ref
	for index in 0 .. int_min(a.len, b.len) {
		if a[index] < b[index] { return -1 }
		if a[index] > b[index] { return 1 }
	}
	return if a.len < b.len {
		-1
	} else if a.len > b.len {
		1
	} else {
		0
	}
}

fn starts_with(input &[]u8, prefix &[]u8) bool {
	bytes := *input
	start := *prefix
	if bytes.len < start.len { return false }
	for i in 0 .. start.len { if bytes[i] != start[i] { return false } }
	return true
}

fn is_gguf_header(input &[]u8) bool {
	bytes := *input
	return bytes.len >= 8 && bytes[0] == `G` && bytes[1] == `G` && bytes[2] == `U` && bytes[3] == `F` && bytes[5] == 0 && bytes[6] == 0 && bytes[7] == 0
}

fn is_bitmap_header(input &[]u8) bool {
	bytes := *input
	return bytes.len >= 10 && bytes[0] == `B` && bytes[1] == `M` && bytes[6] == 0 && bytes[7] == 0 && bytes[8] == 0 && bytes[9] == 0
}

fn is_safetensors_header(input &[]u8) bool {
	bytes := *input
	return bytes.len >= 9 && bytes[3] == 0 && bytes[4] == 0 && bytes[5] == 0 && bytes[6] == 0 && bytes[7] == 0 && bytes[8] == `{`
}

// Null byte skew alone is not enough to identify UTF-16 -- binary formats with
// small 16-bit values (like PCM audio) produce the same pattern. Decode the
// bytes as UTF-16 and reject if too many code units land in control character
// ranges or form unpaired surrogates, which real text almost never contains.
fn is_plausible_utf16_text(input &[]u8, little_endian bool) bool {
	mut suspicious_count := 0
	mut word_like_count := 0
	mut total := 0
	mut index := 0
	for {
		code_unit := read_u16(input, index, little_endian) or { break }
		total++
		if code_unit == 0x0009 || code_unit == 0x000a || code_unit == 0x000c || code_unit == 0x000d {
		} else if code_unit == 0x0020 || (code_unit >= 0x0030 && code_unit <= 0x0039) || (code_unit >= 0x0041 && code_unit <= 0x005a) || (code_unit >= 0x0061 && code_unit <= 0x007a) {
			word_like_count++
			// C0/C1 control characters and non-characters
		} else if code_unit <= 0x001f || (code_unit >= 0x007f && code_unit <= 0x009f) || code_unit == 0xfffe || code_unit == 0xffff {
			suspicious_count++
		} else if code_unit >= 0xd800 && code_unit <= 0xdbff {
			next_offset := index + 2
			next := read_u16(input, next_offset, little_endian) or { u16(0) }
			has_low_surrogate := next >= 0xdc00 && next <= 0xdfff
			if has_low_surrogate {
				total++
				word_like_count += 2
				index += 2
			} else {
				suspicious_count++
			}
			// Lone low surrogate without a preceding high surrogate
		} else if code_unit >= 0xdc00 && code_unit <= 0xdfff {
			suspicious_count++
		} else if code_unit >= 0x0100 {
			word_like_count++
		}
		index += 2
	}
	if total == 0 { return false }
	// Real UTF-16 text has near-zero control characters; binary data with
	// small 16-bit values typically exceeds 5%. 2% provides a safe margin.
	low_control_ratio := suspicious_count * 100 < total * 2
	// Binary formats that interleave short ASCII fragments with small
	// length/type fields (e.g. game asset formats) can dodge the control
	// character check above while barely containing any real words: their
	// code units land on ASCII punctuation and Latin-1 symbol values rather
	// than letters, digits, or spaces. Real text is overwhelmingly made of
	// word characters, so require a minimum share of them. Code units above
	// the Latin-1 range (and surrogate pairs) also count as word-like so
	// that scripts such as Cyrillic or Greek, whose letters are non-ASCII,
	// are still recognized -- tag bytes paired with a zero byte can never
	// land there.
	enough_word_chars := word_like_count * 100 >= total * 30
	return low_control_ratio && enough_word_chars
}

fn read_u16(input &[]u8, offset int, little_endian bool) ?u16 {
	bytes := *input
	if offset < 0 || offset >= bytes.len || offset + 1 >= bytes.len { return none }
	return if little_endian {
		u16(bytes[offset]) | (u16(bytes[offset + 1]) << 8)
	} else {
		(u16(bytes[offset]) << 8) | u16(bytes[offset + 1])
	}
}
