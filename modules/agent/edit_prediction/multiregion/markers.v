// SPDX-License-Identifier: GPL-3.0-or-later
module multiregion

import strings

fn find_from(text &string, needle string, from int) ?int {
	if from < 0 || from > text.len {
		return none
	}
	for i := from; i <= text.len - needle.len; i++ {
		mut same := true
		for j in 0 .. needle.len {
			if (*text)[i + j] != needle[j] {
				same = false
				break
			}
		}
		if same {
			return i
		}
	}
	return none
}

fn find_last(text &string, needle string) ?int {
	for i := text.len - needle.len; i >= 0; i-- {
		mut same := true
		for j in 0 .. needle.len {
			if (*text)[i + j] != needle[j] {
				same = false
				break
			}
		}
		if same {
			return i
		}
	}
	return none
}

fn append_slice(mut output strings.Builder, text &string, start int, end int) {
	part := text_slice(text, start, end)
	output.write_string(part)
}

fn parse_unsigned(text &string) ?u64 {
	if text.len == 0 {
		return none
	}
	start := if (*text)[0] == 43 { 1 } else { 0 }
	if start == text.len {
		return none
	}
	mut value := u64(0)
	for i in start .. text.len {
		byte := (*text)[i]
		if byte < 48 || byte > 57 {
			return none
		}
		digit := u64(byte - 48)
		if value > (u64(-1) - digit) / 10 {
			return none
		}
		value = value * 10 + digit
	}
	return value
}

fn parse_absolute_tag(text &string) ?i64 {
	value := parse_unsigned(text) or { return none }
	// Rust's usize-as-isize conversion preserves all 64 bits.
	return i64(value)
}

fn parse_relative_tag(text &string) ?i64 {
	if text.len == 0 {
		return none
	}
	negative := (*text)[0] == 45
	has_sign := negative || (*text)[0] == 43
	start := if has_sign { 1 } else { 0 }
	payload := text_slice(text, start, text.len)
	if payload.len == 0 || payload[0] == 43 {
		return none
	}
	magnitude := parse_unsigned(&payload) or { return none }
	limit := if negative { u64(9_223_372_036_854_775_808) } else { u64(9_223_372_036_854_775_807) }
	if magnitude > limit {
		return none
	}
	if negative {
		if magnitude == u64(9_223_372_036_854_775_808) {
			return i64(-9_223_372_036_854_775_807) - 1
		}
		return -i64(magnitude)
	}
	return i64(magnitude)
}

// The legacy format adds format-level newlines around each absolute marker.
pub fn write_editable_with_markers(mut output strings.Builder, editable_text &string, cursor_offset_in_editable int, cursor_marker &string) {
	markers := compute_marker_offsets(editable_text)
	mut cursor_placed := false
	for i, offset in markers {
		if output.len > 0 && output[output.len - 1] != 10 {
			output.write_u8(10)
		}
		output.write_string(marker_tag(u64(i + 1)))
		if i + 1 < markers.len {
			next_offset := markers[i + 1]
			output.write_u8(10)
			if !cursor_placed && cursor_offset_in_editable >= offset && cursor_offset_in_editable <= next_offset {
				cursor_placed = true
				append_slice(mut output, editable_text, offset, cursor_offset_in_editable)
				output.write_string(*cursor_marker)
				append_slice(mut output, editable_text, cursor_offset_in_editable, next_offset)
			} else {
				append_slice(mut output, editable_text, offset, next_offset)
			}
		}
	}
}

// Remove tags, including a newline immediately following each complete tag.
pub fn strip_marker_tags(text &string) string {
	mut result := owned_builder(text.len)
	mut pos := 0
	for {
		tag_start := find_from(text, marker_tag_prefix, pos) or { break }
		append_slice(mut result, text, pos, tag_start)
		num_start := tag_start + marker_tag_prefix.len
		if suffix := find_from(text, marker_tag_suffix, num_start) {
			mut end := suffix + marker_tag_suffix.len
			if end < text.len && (*text)[end] == 10 {
				end++
			}
			pos = end
		} else {
			result.write_string(marker_tag_prefix)
			pos = num_start
		}
	}
	append_slice(mut result, text, pos, text.len)
	owned_output := OwnedText{ text: finish_builder(result) }
	return string(owned_output.text).to_owned()
}

// Parse first/last absolute tags, preserving trailing content newlines.
// Intermediate tags are removed from the returned owned string.
pub fn extract_marker_span(text &string) !(u64, u64, string) {
	first := find_from(text, marker_tag_prefix, 0) or { return error('no start marker found in output') }
	first_num_start := first + marker_tag_prefix.len
	first_num_end := find_from(text, marker_tag_suffix, first_num_start) or { return error('malformed start marker tag') }
	start_text := text_slice(text, first_num_start, first_num_end)
	start_num := parse_unsigned(&start_text) or { return error('start marker number is not a valid integer') }
	first_tag_end := first_num_end + marker_tag_suffix.len
	last := find_last(text, marker_tag_prefix) or { return error('no end marker found in output') }
	last_num_start := last + marker_tag_prefix.len
	last_num_end := find_from(text, marker_tag_suffix, last_num_start) or { return error('malformed end marker tag') }
	end_text := text_slice(text, last_num_start, last_num_end)
	end_num := parse_unsigned(&end_text) or { return error('end marker number is not a valid integer') }
	if start_num == end_num {
		return error('start and end markers are the same (marker ' + start_num.str() + ')')
	}
	mut content_start := first_tag_end
	if content_start < text.len && (*text)[content_start] == 10 {
		content_start++
	}
	content_end := if last > content_start { last } else { content_start }
	content := text_slice(text, content_start, content_end)
	return start_num, end_num, strip_marker_tags(&content)
}

fn absolute_boundary_range(offsets &[]int, start u64, end u64) !ByteRange {
	if start == 0 || end == 0 {
		return error('marker numbers are 1-indexed')
	}
	if start - 1 >= u64(offsets.len) {
		return error('start marker number out of range')
	}
	if end - 1 >= u64(offsets.len) {
		return error('end marker number out of range')
	}
	return ByteRange{ start: offsets[int(start - 1)], end: offsets[int(end - 1)] }
}

// The legacy protocol normalizes one trailing newline to match the old span.
pub fn apply_marker_span(old_editable &string, output &string) !string {
	start_num, end_num, raw_span := extract_marker_span(output)!
	offsets := compute_marker_offsets(old_editable)
	bounds := absolute_boundary_range(&offsets, start_num, end_num)!
	if bounds.start > bounds.end {
		return error('start marker must come before end marker')
	}
	old_span := text_slice(old_editable, bounds.start, bounds.end)
	mut new_span := raw_span
	if old_span.ends_with('\n') && !new_span.ends_with('\n') && new_span.len > 0 {
		new_span += '\n'
	}
	if !old_span.ends_with('\n') && new_span.ends_with('\n') {
		new_span = text_slice(&new_span, 0, new_span.len - 1)
	}
	mut result := owned_builder(old_editable.len + new_span.len)
	append_slice(mut result, old_editable, 0, bounds.start)
	result.write_string(new_span)
	append_slice(mut result, old_editable, bounds.end, old_editable.len)
	owned_output := OwnedText{ text: finish_builder(result) }
	return string(owned_output.text).to_owned()
}

pub fn encode_from_old_and_new(old_editable &string, new_editable &string, cursor_offset_in_new ?int, cursor_marker &string, end_marker &string, no_edits_marker &string) !string {
	if *old_editable == *new_editable {
		mut result := no_edits_marker.clone()
		result += *end_marker
		return result
	}
	offsets := compute_marker_offsets(old_editable)
	common_prefix, common_suffix := common_prefix_suffix(old_editable, new_editable)
	change_end := old_editable.len - common_suffix
	mut start_index := 0
	for i, offset in offsets {
		if offset <= common_prefix {
			start_index = i
		}
	}
	mut end_index := offsets.len - 1
	for i, offset in offsets {
		if offset >= change_end {
			end_index = i
			break
		}
	}
	new_start := offsets[start_index]
	new_end := int(saturating_sub(u64(new_editable.len), saturating_sub(u64(old_editable.len), u64(offsets[end_index]))))
	new_span := text_slice(new_editable, new_start, new_end)
	mut result := owned_builder(new_span.len + 64)
	result.write_string(marker_tag(u64(start_index + 1)))
	result.write_u8(10)
	if cursor := cursor_offset_in_new {
		if cursor >= new_start && cursor <= new_end {
			bounded := if cursor - new_start < new_span.len { cursor - new_start } else { new_span.len }
			append_slice(mut result, &new_span, 0, bounded)
			result.write_string(*cursor_marker)
			append_slice(mut result, &new_span, bounded, new_span.len)
		} else {
			result.write_string(new_span)
		}
	} else {
		result.write_string(new_span)
	}
	if result.len == 0 || result[result.len - 1] != 10 {
		result.write_u8(10)
	}
	result.write_string(marker_tag(u64(end_index + 1)))
	result.write_u8(10)
	result.write_string(*end_marker)
	owned_output := OwnedText{ text: finish_builder(result) }
	return string(owned_output.text).to_owned()
}

// Extract all block contents between the outer tags and strip protocol newlines.
pub fn extract_editable_region_from_markers(text &string) ?string {
	first := find_from(text, marker_tag_prefix, 0) or { return none }
	mut markers := []ByteRange{}.clone()
	mut search_start := first
	for {
		tag_start := find_from(text, marker_tag_prefix, search_start) or { break }
		num_start := tag_start + marker_tag_prefix.len
		num_end := find_from(text, marker_tag_suffix, num_start) or { return none }
		tag_end := num_end + marker_tag_suffix.len
		markers << ByteRange{ start: tag_start, end: tag_end }
		search_start = tag_end
	}
	if markers.len < 2 {
		return none
	}
	mut start := markers[0].end
	if start < text.len && (*text)[start] == 10 {
		start++
	}
	mut end := markers.last().start
	if end > start && (*text)[end - 1] == 10 {
		end--
	}
	raw := text_slice(text, start, end)
	result := strip_marker_tags(&raw)
	if result.ends_with('\n') {
		return text_slice(&result, 0, result.len - 1)
	}
	return result
}

struct ParsedTag implements Copy {
	value i64
	tag_start int
	tag_end int
}

fn collect_tags(text &string, prefix string, parse fn (&string) ?i64) []ParsedTag {
	mut tags := []ParsedTag{}.clone()
	mut search_from := 0
	for {
		tag_start := find_from(text, prefix, search_from) or { break }
		payload_start := tag_start + prefix.len
		if payload_end := find_from(text, marker_tag_suffix, payload_start) {
			payload := text_slice(text, payload_start, payload_end)
			if value := parse(&payload) {
				tag_end := payload_end + marker_tag_suffix.len
				tags << ParsedTag{ value: value, tag_start: tag_start, tag_end: tag_end }
				search_from = tag_end
				continue
			}
		}
		search_from = payload_start
	}
	return tags
}

fn collect_marker_tags(text &string) []ParsedTag {
	return collect_tags(text, marker_tag_prefix, parse_absolute_tag)
}

fn collect_relative_marker_tags(text &string) []ParsedTag {
	return collect_tags(text, relative_marker_tag_prefix, parse_relative_tag)
}

pub fn nearest_marker_number(cursor_offset ?int, marker_offsets &[]int) u64 {
	cursor := cursor_offset or { 0 }
	mut best := i64(9_223_372_036_854_775_807)
	mut number := u64(1)
	for i, offset in marker_offsets {
		delta := i64(offset) - i64(cursor)
		distance := if delta < 0 { -delta } else { delta }
		if distance < best {
			best = distance
			number = u64(i + 1)
		}
	}
	return number
}

fn cursor_block_index(cursor_offset ?int, marker_offsets &[]int) int {
	cursor := cursor_offset or { 0 }
	for i := 0; i + 1 < marker_offsets.len; i++ {
		if cursor >= marker_offsets[i] && cursor < marker_offsets[i + 1] {
			return i
		}
	}
	return if marker_offsets.len >= 2 { marker_offsets.len - 2 } else { 0 }
}

fn common_prefix_suffix(a &string, b &string) (int, int) {
	mut prefix := 0
	for prefix < a.len && prefix < b.len && (*a)[prefix] == (*b)[prefix] {
		prefix++
	}
	max_suffix := if a.len - prefix < b.len - prefix { a.len - prefix } else { b.len - prefix }
	mut suffix := 0
	for suffix < max_suffix && (*a)[a.len - suffix - 1] == (*b)[b.len - suffix - 1] {
		suffix++
	}
	return prefix, suffix
}
