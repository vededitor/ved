module projectsearchquery

pub fn invalid_data() IError { return error('InvalidData: stream did not contain valid UTF-8') }

pub fn count_newlines(bytes &[]u8) int {
	mut result := 0
	for byte in *bytes { if byte == `\n` { result++ } }
	return result
}

// Returns the valid prefix length, retaining at most one incomplete UTF-8
// codepoint. Invalid sequences are errors even if their final byte is missing.
fn valid_utf8_prefix(bytes &[]u8) !int {
	mut index := 0
	for index < bytes.len {
		lead := (*bytes)[index]
		if lead < 0x80 {
			index++
			continue
		}
		count := if lead >= 0xc2 && lead <= 0xdf {
			2
		} else if lead >= 0xe0 && lead <= 0xef {
			3
		} else if lead >= 0xf0 && lead <= 0xf4 {
			4
		} else {
			return invalid_data()
		}
		available := int_min(count, bytes.len - index)
		for j in 1 .. available {
			byte := (*bytes)[index + j]
			if byte < 0x80 || byte > 0xbf { return invalid_data() }
			if j == 1 && ((lead == 0xe0 && byte < 0xa0) || (lead == 0xed && byte > 0x9f) || (lead == 0xf0 && byte < 0x90) || (lead == 0xf4 && byte > 0x8f)) {
				return invalid_data()
			}
		}
		if available < count { return index }
		index += count
	}
	return index
}

pub struct TextSearchWindow {
pub mut:
	bytes               []u8
	batch_start         int
	validated_len       int
	lines_before_window int
	first_match         ?MatchPositionHint
}

pub fn (mut window TextSearchWindow) extend(bytes &[]u8, max_capacity int) ! {
	if bytes.len > max_capacity - window.bytes.len {
		return error('search window capacity exceeded')
	}
	window.bytes << *bytes
}

pub fn (mut window TextSearchWindow) find_matching_line_end(pattern &string, case_sensitive bool) ?int {
	mut start := window.batch_start
	if window.first_match == none {
		found := find_literal(&window.bytes, pattern, 0, case_sensitive) or { return none }
		prefix := window.bytes[..found.start].clone()
		lines := u64(window.lines_before_window + count_newlines(&prefix))
		window.first_match = MatchPositionHint{.line, if lines > u64(0xffffffff) {
			u64(0xffffffff)
		} else {
			lines
		}}
		start = found.end
	}
	for index in start .. window.bytes.len { if window.bytes[index] == `\n` { return index + 1 } }
	return none
}

pub fn (mut window TextSearchWindow) validate_prefix(line_end ?int, read_failed bool) ! {
	mut end := window.bytes.len
	if boundary := line_end {
		end = boundary
	} else if read_failed {
		end = window.validated_len
		for i := window.bytes.len - 1; i >= 0; i-- {
			if window.bytes[i] == `\n` {
				end = int_max(i + 1, window.validated_len)
				break
			}
		}
	}
	suffix := window.bytes[window.validated_len..end].clone()
	window.validated_len += valid_utf8_prefix(&suffix)!
}

pub fn (mut window TextSearchWindow) retain_suffix(length int) {
	consumed := int_max(window.bytes.len - length, 0)
	prefix := window.bytes[..consumed].clone()
	window.lines_before_window += count_newlines(&prefix)
	remaining := window.bytes[consumed..].clone()
	window.bytes = remaining
	window.batch_start = window.bytes.len
	window.validated_len -= consumed
}

pub fn detect_single_line(pattern &string, case_sensitive bool, mut reader Reader) !MatchDetection {
	block_bytes := 65536
	batch_size := int_max(pattern.len, block_bytes)
	carry := int_max(pattern.len - 1, 3)
	mut block := []u8{len: block_bytes}
	mut window := TextSearchWindow{}
	for {
		batch_end := window.batch_start + if window.first_match != none {
			block_bytes
		} else {
			batch_size
		}
		limit := int_min(batch_end - window.bytes.len, block_bytes)
		mut destination := []u8{len: limit}
		mut failure := ?string(none)
		read := reader.read(mut destination) or {
			if err.code() == 4 { continue }
			failure = err.msg()
			-1
		}
		if read >= 0 {
			if read > limit { return error('reader exceeded requested length') }
			block = destination[..read].clone()
			window.extend(&block, batch_size + carry)!
			if read > 0 && window.bytes.len < batch_end {
				reader.yield_now()
				continue
			}
		}
		line_end := window.find_matching_line_end(pattern, case_sensitive)
		window.validate_prefix(line_end, failure != none)!
		if line_end != none { return MatchDetection{ hint: window.first_match } }
		if message := failure { return error(message) }
		if read == 0 {
			if window.validated_len < window.bytes.len { return invalid_data() }
			return MatchDetection{ hint: window.first_match }
		}
		window.retain_suffix(if window.first_match != none { 3 } else { carry })
		reader.yield_now()
	}
	return MatchDetection{}
}

pub fn read_to_string(mut reader Reader) !string {
	mut bytes := []u8{}
	mut batch := 0
	for {
		mut block := []u8{len: 65536 - batch}
		read := reader.read(mut block) or {
			if err.code() == 4 { continue }
			return err
		}
		if read < 0 || read > block.len { return error('invalid reader byte count') }
		if read == 0 {
			if valid_utf8_prefix(&bytes)! != bytes.len { return invalid_data() }
			return bytes.bytestr()
		}
		bytes << block[..read]
		batch += read
		if batch == 65536 {
			reader.yield_now()
			batch = 0
		}
	}
	return ''.to_owned()
}

pub fn (query &SearchQuery) detect(mut reader Reader) !MatchDetection {
	if query.is_empty() { return MatchDetection{} }
	if query.kind == .text && !query.inner.query.contains('\n') {
		return detect_single_line(&query.inner.query, query.case_sensitive_value, mut reader)
	}
	raw := read_to_string(mut reader)!
	content := normalize(&raw)
	if query.kind == .text {
		bytes := content.bytes()
		if _ := find_literal(&bytes, &query.inner.query, 0, query.case_sensitive_value) {
			return MatchDetection{ hint: default_match_position_hint() }
		}
	} else {
		if query.compiled.len == 0 { return error('missing compiled regex') }
		compiled := &query.compiled[0]
		found := compiled.get().captures(&content, 0)!
		if captures := found.value {
			if range := captures.ranges[0] {
				return MatchDetection{ hint: MatchPositionHint{.byte_offset, u64(range.start)} }
			}
		}
	}
	return MatchDetection{}
}
