// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/zeta_prompt/src/multi_region.rs.
module multiregion

import strings

pub const marker_tag_prefix = '<|marker_'
pub const marker_tag_suffix = '|>'
pub const relative_marker_tag_prefix = '<|marker'
const v0316_min_block_lines = 3
const v0316_max_block_lines = 8
const v0318_min_block_lines = 6
const v0318_max_block_lines = 16
const v0618_min_block_lines = 3
const v0618_max_block_lines = 32
const max_nudge_lines = 5
pub const v0316_end_marker = '<[end▁of▁sentence]>'
pub const v0317_end_marker = '<[end▁of▁sentence]>'
pub const v0318_end_marker = '<[end▁of▁sentence]>'
pub const v0327_end_marker = '<[end▁of▁sentence]>'

pub struct ByteRange implements Copy {
pub:
	start int
	end int
}

struct LineInfo implements Copy {
	start int
	is_blank bool
	is_good_start bool
}

pub fn marker_tag(number u64) string {
	mut output := owned_builder(32)
	output.write_string(marker_tag_prefix)
	output.write_u_decimal(number)
	output.write_string(marker_tag_suffix)
	owned_output := OwnedText{ text: finish_builder(output) }
	return string(owned_output.text).to_owned()
}

pub fn marker_tag_relative(delta i64) string {
	if delta > 0 {
		mut output := owned_builder(32)
		output.write_string('<|marker+')
		output.write_decimal(delta)
		output.write_string('|>')
		owned_output := OwnedText{ text: finish_builder(output) }
		return string(owned_output.text).to_owned()
	} else if delta == 0 {
		return '<|marker-0|>'.to_owned()
	}
	mut output := owned_builder(32)
	output.write_string('<|marker')
	output.write_decimal(delta)
	output.write_string('|>')
	owned_output := OwnedText{ text: finish_builder(output) }
	return string(owned_output.text).to_owned()
}

// Rust str.trim follows Unicode White_Space, including non-ASCII whitespace.
fn rust_whitespace(ch rune) bool {
	return (ch >= 9 && ch <= 13) || ch == 32 || ch == 0x85 || ch == 0xa0
		|| ch == 0x1680 || (ch >= 0x2000 && ch <= 0x200a) || ch == 0x2028
		|| ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000
}

fn rune_width(ch rune) int {
	return if ch < 0x80 { 1 } else if ch < 0x800 { 2 } else if ch < 0x10000 { 3 } else { 4 }
}

fn trim_rust_space(text &string) string {
	runes := text.runes()
	mut first := 0
	mut last := runes.len
	mut start := 0
	mut end := text.len
	for first < last && rust_whitespace(runes[first]) {
		start += rune_width(runes[first])
		first++
	}
	for last > first && rust_whitespace(runes[last - 1]) {
		end -= rune_width(runes[last - 1])
		last--
	}
	return text_slice(text, start, end)
}

fn char_boundary(text &string, offset int) bool {
	return offset == 0 || offset == text.len
		|| (offset > 0 && offset < text.len && ((*text)[offset] & 0xc0) != 0x80)
}

fn floor_char_boundary(text &string, offset int) int {
	mut bounded := if offset < text.len { offset } else { text.len }
	assert bounded >= 0
	for !char_boundary(text, bounded) {
		bounded--
	}
	return bounded
}

// Preserve Rust str's UTF-8 boundary contract; the returned V slice owns bytes.
fn text_slice(text &string, start int, end int) string {
	assert start >= 0 && start <= end && end <= text.len
	assert char_boundary(text, start) && char_boundary(text, end)
	return (*text)[start..end]
}

fn collect_line_info(text &string) []LineInfo {
	mut lines := []LineInfo{}.clone()
	mut offset := 0
	for line in text.split('\n') {
		trimmed := trim_rust_space(&line)
		is_blank := trimmed.len == 0
		lines << LineInfo{
			start: offset
			is_blank: is_blank
			is_good_start: !is_blank && !is_structural_tail(&trimmed)
		}
		offset += line.len + 1
	}
	// Remove the phantom final split element while preserving one empty line.
	if text.ends_with('\n') && lines.len > 1 {
		lines.pop()
	}
	return lines
}

// A nonempty, nonstructural line is suitable for a model-visible block boundary.
pub fn is_good_block_start(trimmed_line &string) bool {
	return trimmed_line.len > 0 && !is_structural_tail(trimmed_line)
}

fn is_structural_tail(trimmed_line &string) bool {
	if trimmed_line.len > 0 && (*trimmed_line)[0] in [u8(125), 93, 41] {
		return true
	}
	mut end := trimmed_line.len
	for end > 0 && (*trimmed_line)[end - 1] == 59 {
		end--
	}
	tail := text_slice(trimmed_line, 0, end)
	return tail in ['break', 'continue', 'return', 'throw', 'end']
}

// Search at most max_nudge_lines following lines for a good block start.
fn skip_to_good_start(lines &[]LineInfo, from int) ?int {
	last := if lines.len - from < max_nudge_lines { lines.len } else { from + max_nudge_lines }
	for i in from .. last {
		if lines[i].is_good_start {
			return i
		}
	}
	return none
}

// Include both byte boundaries, preferring blank lines and enforcing the hard cap.
fn compute_marker_offsets_with_limits(editable_text &string, min_block_lines int, max_block_lines int) []int {
	if editable_text.len == 0 {
		return [0, 0].clone()
	}
	lines := collect_line_info(editable_text)
	mut offsets := [0].clone()
	mut last_boundary_line := 0
	mut i := 0
	for i < lines.len {
		gap := i - last_boundary_line
		// A blank-line split may supersede a pending hard-cap boundary.
		if gap >= min_block_lines && !lines[i].is_blank && i > 0 && lines[i - 1].is_blank {
			target := if lines[i].is_good_start { i } else { skip_to_good_start(&lines, i) or { i } }
			if lines.len - target >= min_block_lines && lines[target].start > offsets.last() {
				offsets << lines[target].start
				last_boundary_line = target
				i = target + 1
				continue
			}
		}
		// Nudge a hard-cap split forward without duplicating a previous boundary.
		if gap >= max_block_lines {
			target := skip_to_good_start(&lines, i) or { i }
			if lines[target].start > offsets.last() {
				offsets << lines[target].start
				last_boundary_line = target
				i = target + 1
				continue
			}
		}
		i++
	}
	if offsets.last() != editable_text.len {
		offsets << editable_text.len
	}
	return offsets
}

// V0316 and V0317 use the original block sizing rules.
pub fn compute_marker_offsets(editable_text &string) []int {
	return compute_marker_offsets_with_limits(editable_text, v0316_min_block_lines, v0316_max_block_lines)
}

pub fn compute_marker_offsets_v0318(editable_text &string) []int {
	return compute_marker_offsets_with_limits(editable_text, v0318_min_block_lines, v0318_max_block_lines)
}

pub fn compute_marker_offsets_v0618(editable_text &string) []int {
	return compute_marker_offsets_with_limits(editable_text, v0618_min_block_lines, v0618_max_block_lines)
}

fn line_start_at_or_before(text &string, offset int) int {
	bounded := floor_char_boundary(text, offset)
	for i := bounded - 1; i >= 0; i-- {
		if (*text)[i] == 10 {
			return i + 1
		}
	}
	return 0
}

fn line_end_at_or_after(text &string, offset int) int {
	bounded := floor_char_boundary(text, offset)
	for i in bounded .. text.len {
		if (*text)[i] == 10 {
			return i + 1
		}
	}
	return text.len
}

fn saturating_sub(a u64, b u64) u64 {
	return if a > b { a - b } else { 0 }
}

fn saturating_add(a u64, b u64) u64 {
	return if a > u64(-1) - b { u64(-1) } else { a + b }
}

fn grow_v0327_candidate_range(text &string, cursor_offset int, editable_token_limit u64) ByteRange {
	if text.len == 0 {
		return ByteRange{}
	}
	assert cursor_offset >= 0
	product := if editable_token_limit > u64(-1) / 3 { u64(-1) } else { editable_token_limit * 3 }
	byte_budget := if product > 0 { product } else { u64(1) }
	mut start := saturating_sub(u64(cursor_offset), byte_budget / 2)
	added := saturating_add(start, byte_budget)
	mut end := if added < u64(text.len) { added } else { u64(text.len) }
	if saturating_sub(end, start) < byte_budget {
		start = saturating_sub(end, byte_budget)
	}
	start = u64(line_start_at_or_before(text, int(if start < u64(text.len) { start } else { u64(text.len) })))
	end = u64(line_end_at_or_after(text, int(end)))
	if start < end {
		return ByteRange{ start: int(start), end: int(end) }
	}
	line_start := line_start_at_or_before(text, cursor_offset)
	line_end := line_end_at_or_after(text, cursor_offset)
	return ByteRange{ start: line_start, end: if line_end > line_start { line_end } else { line_start } }
}

fn trim_v0327_candidate_range_to_markers(text &string, candidate_range ByteRange, cursor_offset int) ByteRange {
	candidate_text := text_slice(text, candidate_range.start, candidate_range.end)
	markers := compute_marker_offsets_v0318(&candidate_text)
	if markers.len <= 2 {
		return candidate_range
	}
	relative := if cursor_offset > candidate_range.start { cursor_offset - candidate_range.start } else { 0 }
	cursor := if relative < candidate_text.len { relative } else { candidate_text.len }
	first := if cursor >= markers[1] { 1 } else { 0 }
	last_internal := markers.len - 2
	last := if cursor <= markers[last_internal] { last_internal } else { markers.len - 1 }
	start := candidate_range.start + markers[first]
	end := candidate_range.start + markers[last]
	if start < end {
		return ByteRange{ start: start, end: end }
	}
	block := cursor_block_index(cursor, &markers)
	block_start := candidate_range.start + markers[block]
	block_end := candidate_range.start + markers[block + 1]
	return if block_start < block_end {
		ByteRange{ start: block_start, end: block_end }
	} else {
		candidate_range
	}
}

pub fn compute_v0327_editable_range(text &string, cursor_offset int, editable_token_limit u64) ByteRange {
	candidate := grow_v0327_candidate_range(text, cursor_offset, editable_token_limit)
	return trim_v0327_candidate_range_to_markers(text, candidate, cursor_offset)
}

// Explicit owned construction propagates allocation ownership through helper returns.
fn owned_builder(capacity int) strings.Builder {
	mut builder := strings.Builder([]u8{}.clone())
	builder.ensure_cap(capacity)
	return builder
}

struct OwnedText {
	text string
}

struct OwnedBuilder {
mut:
	value strings.Builder
}

fn finish_builder(builder strings.Builder) string {
	mut owned := OwnedBuilder{ value: builder }
	text := OwnedText{ text: owned.value.str() }
	return string(text.text).to_owned()
}
