module callhierarchy

import encoding.utf8

// Rust char::is_alphanumeric uses the Alphabetic property plus all number
// categories, including Other_Alphabetic marks; Unicode category L alone does not.
// The local table matches the pinned Rust toolchain's Unicode 18.0.0 properties.
pub fn is_word(ch rune) bool {
	return ch == `_` || rust_is_alphanumeric(ch)
}

pub fn trim_unicode(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && utf8.is_space(runes[start]) { start++ }
	for end > start && utf8.is_space(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

pub fn collapse_whitespace(text &string) string {
	mut result := ''.to_owned()
	mut previous_indent := 0
	for line in text.split('\n') {
		trimmed := trim_unicode(&line)
		if trimmed.len == 0 { continue }
		mut indent := 0
		for ch in line.runes() {
			if !utf8.is_space(ch) { break }
			indent++
		}
		mut fragment_runes := []rune{}
		mut space_pending := false
		for ch in trimmed.runes() {
			if utf8.is_space(ch) {
				space_pending = true
				continue
			}
			if space_pending && fragment_runes.len > 0 { fragment_runes << ` ` }
			fragment_runes << ch
			space_pending = false
		}
		fragment := fragment_runes.clone().string()
		if result.len == 0 {
			result = fragment.clone()
		} else {
			result_runes := result.runes()
			opens_block := indent > previous_indent && !is_word(result_runes[result_runes.len - 1])
			closes_block := indent < previous_indent && !is_word(fragment_runes[0])
			if closes_block && result.ends_with(',') { result = result[..result.len - 1].clone() }
			if !opens_block && !closes_block { result += ' ' }
			result += fragment
		}
		previous_indent = indent
	}
	if result.ends_with(',') { return result[..result.len - 1].clone() }
	return result
}

pub fn find_symbol_name(text &string, symbol_name &string) ?int {
	if symbol_name.len == 0 { return none }
	mut offset := 0
	for offset <= text.len - symbol_name.len {
		part := text[offset..]
		relative := part.index(*symbol_name) or { break }
		start := offset + relative
		before := text[..start].runes()
		after := text[start + symbol_name.len..].runes()
		if (before.len == 0 || !is_word(before[before.len - 1])) && (after.len == 0 || !is_word(after[0])) {
			return start
		}
		offset = start + symbol_name.len
	}
	return none
}

fn utf8_boundary(text &string, offset int) bool {
	return offset >= 0 && offset <= text.len && (offset == text.len || ((*text)[offset] & 0xc0) != 0x80)
}

pub fn detail_from_label_suffix(label &CodeLabel) ?string {
	if !utf8_boundary(&label.text, label.filter_range.end) { return none }
	slice := label.text[label.filter_range.end..]
	suffix := trim_unicode(&slice)
	if suffix.len == 0 { return none }
	return suffix
}

pub fn trim_detail_after_symbol_name(detail &string, symbol_name &string) ?string {
	start := find_symbol_name(detail, symbol_name) or { return none }
	if !utf8_boundary(detail, start + symbol_name.len) { return none }
	slice := detail[start + symbol_name.len..]
	suffix := trim_unicode(&slice)
	if suffix.len == 0 { return none }
	return suffix
}

pub fn extract_call_detail(call &Call) ?string {
	if call.labels.len > 0 {
		if suffix := detail_from_label_suffix(call.labels[0].get()) {
			return collapse_whitespace(&suffix)
		}
	}
	if original := call.item.detail {
		detail := trim_unicode(&original)
		if detail.len == 0 { return none }
		if suffix := trim_detail_after_symbol_name(&detail, &call.item.name) {
			return collapse_whitespace(&suffix)
		}
		return collapse_whitespace(&detail)
	}
	return none
}

pub fn identity_matches(count int) []StringMatch {
	mut result := []StringMatch{}
	for index in 0 .. count { result << StringMatch{ candidate_id: index } }
	return result
}

pub fn position_at(buffer &Buffer, offset int) Point {
	end := if offset < 0 {
		0
	} else if offset > buffer.text.len {
		buffer.text.len
	} else {
		offset
	}
	mut row := 0
	mut column := 0
	for index in 0 .. end {
		if buffer.text[index] == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}
