// SPDX-License-Identifier: GPL-3.0-or-later
module textbuffer

import encoding.utf8

pub fn default_line_ending() LineEnding {
	$if windows {
		return .windows
	} $else {
		return .unix
	}
}

pub fn (ending LineEnding) as_str() string { return if ending == .unix { '\n' } else { '\r\n' } }

pub fn (ending LineEnding) label() string { return if ending == .unix { 'LF' } else { 'CRLF' } }

pub fn LineEnding.detect(text &string) LineEnding {
	end := floor_boundary(text, min(text.len, 1000))
	for i in 0 .. end {
		if (*text)[i] == `\n` {
			return if i > 0 && (*text)[i - 1] == `\r` { .windows } else { .unix }
		}
	}
	return default_line_ending()
}

pub fn normalize_text(text &string) string {
	mut bytes := []u8{cap: text.len}
	defer { drop_owned(bytes) }
	mut i := 0
	for i < text.len {
		if (*text)[i] == `\r` {
			bytes << `\n`
			if i + 1 < text.len && (*text)[i + 1] == `\n` { i++ }
		} else {
			bytes << (*text)[i]
		}
		i++
	}
	return (&bytes).bytestr()
}

pub fn LineEnding.normalize(text string) string { return normalize_text(&text) }

pub fn LineEnding.normalize_arc(text SharedText) SharedText {
	payload := text.str()
	if payload.contains('\r') { return shared_text(normalize_text(&payload)) }
	return text
}

pub fn LineEnding.normalize_cow(text string) string {
	if text.contains('\r') { return normalize_text(&text) }
	return text
}

// text.rs adapted L3691-L3695
// Detect the first newline before changing line endings. An already matching input transfers ownership unchanged; mixed endings are intentionally not fully normalized in that branch.
// end text.rs adapted
pub fn (ending LineEnding) apply(text string) string {
	if LineEnding.detect(&text) == ending { return text }
	if ending == .windows { return text.replace('\n', '\r\n') }
	return normalize_text(&text)
}

pub fn chunks_with_line_ending(rope &string, ending LineEnding) []string {
	mut chunks := []string{}
	mut start := 0
	for i in 0 .. rope.len {
		if (*rope)[i] == `\n` {
			chunks << (*rope)[start..i]
			chunks << ending.as_str()
			start = i + 1
		}
	}
	if start < rope.len { chunks << (*rope)[start..] }
	return chunks
}

fn floor_boundary(text &string, offset int) int {
	mut p := min(max(offset, 0), text.len)
	for p > 0 && p < text.len && ((*text)[p] & 0xc0) == 0x80 { p-- }
	return p
}

fn ceil_boundary(text &string, offset int) int {
	mut p := min(max(offset, 0), text.len)
	for p < text.len && ((*text)[p] & 0xc0) == 0x80 { p++ }
	return p
}

fn utf8_width(first u8) int {
	return if first < 0x80 {
		1
	} else if first < 0xe0 {
		2
	} else if first < 0xf0 {
		3
	} else {
		4
	}
}

fn utf16_width(first u8) int { return if first >= 0xf0 { 2 } else { 1 } }

fn summary_of(text &string) TextSummary {
	mut s := TextSummary{ bytes: text.len }
	mut i := 0
	for i < text.len {
		width := utf8_width((*text)[i])
		units := utf16_width((*text)[i])
		s.utf16_units += units
		if (*text)[i] == `\n` {
			s.lines++
			s.last_line_bytes = 0
			s.last_line_utf16 = 0
		} else {
			s.last_line_bytes += u32(width)
			s.last_line_utf16 += u32(units)
		}
		i += width
	}
	return s
}

pub fn summary_dimension[T](summary TextSummary) T {
	$if T is int {
		return summary.bytes
	} $else $if T is Point {
		return Point{summary.lines, summary.last_line_bytes}
	} $else $if T is PointUtf16 {
		return PointUtf16{summary.lines, summary.last_line_utf16}
	} $else $if T is OffsetUtf16 {
		return OffsetUtf16{summary.utf16_units}
	} $else $if T is TextSummary {
		return summary
	} $else {
		$compile_error('unsupported text dimension')
	}
}

pub struct LineIndent {
pub:
	tabs       u32
	spaces     u32
	line_blank bool = true
}

pub fn LineIndent.from_chunk_values(chunks &[]string) LineIndent {
	mut tabs := u32(0)
	mut spaces := u32(0)
	for chunk in chunks {
		for ch in chunk.runes() {
			if ch == `\t` {
				tabs++
			} else if ch == ` ` {
				spaces++
			} else {
				return LineIndent{tabs, spaces, ch == `\n`}
			}
		}
	}
	return LineIndent{tabs, spaces, true}
}

// text.rs adapted L677-L677
// Constructs a new `LineIndent` which only contains spaces.
// end text.rs adapted
pub fn LineIndent.spaces(count u32) LineIndent { return LineIndent{ spaces: count } }

// text.rs adapted L686-L686
// Constructs a new `LineIndent` which only contains tabs.
// end text.rs adapted
pub fn LineIndent.tabs(count u32) LineIndent { return LineIndent{ tabs: count } }

// text.rs adapted L695-L695
// Indicates whether the line is empty.
// end text.rs adapted
pub fn (i LineIndent) is_line_empty() bool { return i.tabs == 0 && i.spaces == 0 && i.line_blank }

// text.rs adapted L700-L700
// Indicates whether the line is blank (contains only whitespace).
// end text.rs adapted
pub fn (i LineIndent) is_line_blank() bool { return i.line_blank }

// text.rs adapted L705-L705
// Returns the number of indentation characters (tabs or spaces).
// end text.rs adapted
pub fn (i LineIndent) raw_len() u32 { return i.tabs + i.spaces }

// text.rs adapted L710-L710
// Returns the number of indentation characters (tabs or spaces), taking tab size into account.
// end text.rs adapted
pub fn (i LineIndent) len(tab_size u32) u32 { return i.tabs * tab_size + i.spaces }

pub fn LineIndent.from(text &string) LineIndent { return LineIndent.from_iter(text.runes()) }

pub fn LineIndent.from_iter(chars []rune) LineIndent {
	mut tabs := u32(0)
	mut spaces := u32(0)
	for ch in chars {
		if ch == `\t` {
			tabs++
		} else if ch == ` ` {
			spaces++
		} else {
			return LineIndent{tabs, spaces, ch == `\n`}
		}
	}
	return LineIndent{tabs, spaces, true}
}

pub fn (s &BufferSnapshot) as_rope() string { return s.visible_text.clone() }

pub fn (s &BufferSnapshot) rope_for_version(version &Global) string {
	mut text := ''
	for f in s.fragments { if f.was_visible(version, &s.undo_map) { text += f.text } }
	return text
}

pub fn (s &BufferSnapshot) remote_id() BufferId { return s.remote_id_value }

pub fn (s &BufferSnapshot) replica_id() u16 { return s.replica_id_value }

pub fn (s &BufferSnapshot) row_count() u32 { return s.max_point().row + 1 }

pub fn (s &BufferSnapshot) len() int { return s.visible_text.len }

pub fn (s &BufferSnapshot) is_empty() bool { return s.len() == 0 }

pub fn (s &BufferSnapshot) chars() []rune { return s.visible_text.runes() }

pub fn (s &BufferSnapshot) chars_for_range(range Range[int]) []rune {
	return s.visible_text[range.start..range.end].runes()
}

pub fn (s &BufferSnapshot) reversed_chars_for_range(range Range[int]) []rune {
	return s.chars_for_range(range).reverse()
}

pub fn (s &BufferSnapshot) contains_str_at(position int, needle &string) bool {
	return position >= 0 && position <= s.len() && position == s.clip_offset(position, .left) && s.visible_text[position..].starts_with(needle)
}

pub fn (s &BufferSnapshot) common_prefix_at_offset(position int, needle &string) Range[int] {
	mut longest := 0
	mut length := 0
	for length <= needle.len && length <= position {
		left := rust_lower_text(s.visible_text[position - length..position])
		right := rust_lower_text((*needle)[..length])
		if left == right { longest = length }
		if length == needle.len { break }
		length += utf8_width((*needle)[length])
	}
	return Range[int]{position - longest, position}
}

pub fn (s &BufferSnapshot) text() string { return s.visible_text.clone() }

pub fn (s &BufferSnapshot) text_with_line_endings() string {
	if s.line_ending_value == .unix { return s.text() }
	return s.visible_text.replace('\n', '\r\n')
}

pub fn (s &BufferSnapshot) line_ending() LineEnding { return s.line_ending_value }

pub fn (s &BufferSnapshot) deleted_text() string { return s.deleted_text_value.clone() }

pub fn (s &BufferSnapshot) text_summary() TextSummary { return summary_of(&s.visible_text) }

pub fn (s &BufferSnapshot) max_point() Point {
	summary := s.text_summary()
	return Point{summary.lines, summary.last_line_bytes}
}

pub fn (s &BufferSnapshot) max_point_utf16() PointUtf16 {
	summary := s.text_summary()
	return PointUtf16{summary.lines, summary.last_line_utf16}
}

fn (s &BufferSnapshot) row_start(row u32) int {
	if row == 0 { return 0 }
	mut current := u32(0)
	for i in 0 .. s.len() {
		if s.visible_text[i] == `\n` {
			current++
			if current == row { return i + 1 }
		}
	}
	return s.len()
}

pub fn (s &BufferSnapshot) point_to_offset(point Point) int {
	start := s.row_start(point.row)
	return min(start + int(point.column), start + int(s.line_len(point.row)))
}

pub fn (s &BufferSnapshot) point_to_offset_utf16(point Point) OffsetUtf16 {
	return s.offset_to_offset_utf16(s.point_to_offset(point))
}

pub fn (s &BufferSnapshot) point_utf16_to_offset_utf16(point PointUtf16) OffsetUtf16 {
	return s.offset_to_offset_utf16(s.point_utf16_to_offset(point))
}

pub fn (s &BufferSnapshot) point_utf16_to_offset(point PointUtf16) int {
	mut offset := s.row_start(point.row)
	end := offset + int(s.line_len(point.row))
	mut units := u32(0)
	for offset < end {
		next := units + u32(utf16_width(s.visible_text[offset]))
		if next > point.column { break }
		offset += utf8_width(s.visible_text[offset])
		units = next
	}
	return offset
}

pub fn (s &BufferSnapshot) unclipped_point_utf16_to_offset(point UnclippedPointUtf16) int {
	return s.point_utf16_to_offset(point.value)
}

pub fn (s &BufferSnapshot) unclipped_point_utf16_to_point(point UnclippedPointUtf16) Point {
	return s.offset_to_point(s.unclipped_point_utf16_to_offset(point))
}

pub fn (s &BufferSnapshot) offset_utf16_to_offset(offset OffsetUtf16) int {
	mut bytes := 0
	mut units := 0
	for bytes < s.len() {
		n := utf16_width(s.visible_text[bytes])
		if units + n > offset.value { break }
		units += n
		bytes += utf8_width(s.visible_text[bytes])
	}
	return bytes
}

pub fn (s &BufferSnapshot) offset_to_offset_utf16(offset int) OffsetUtf16 {
	text := s.visible_text[..s.clip_offset(offset, .left)]
	return OffsetUtf16{summary_of(&text).utf16_units}
}

pub fn (s &BufferSnapshot) offset_to_point(offset int) Point {
	end := min(max(0, offset), s.len())
	mut row := u32(0)
	mut start := 0
	for i in 0 .. end {
		if s.visible_text[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return Point{row, u32(end - start)}
}

pub fn (s &BufferSnapshot) offset_to_point_utf16(offset int) PointUtf16 {
	text := s.visible_text[..s.clip_offset(offset, .left)]
	summary := summary_of(&text)
	return PointUtf16{summary.lines, summary.last_line_utf16}
}

pub fn (s &BufferSnapshot) point_to_point_utf16(point Point) PointUtf16 {
	return s.offset_to_point_utf16(s.point_to_offset(point))
}

pub fn (s &BufferSnapshot) point_utf16_to_point(point PointUtf16) Point {
	return s.offset_to_point(s.point_utf16_to_offset(point))
}

pub fn (s &BufferSnapshot) version() Global { return s.version_value.clone() }

pub fn (s &BufferSnapshot) chars_at(offset int) []rune {
	return s.visible_text[s.clip_offset(offset, .left)..].runes()
}

pub fn (s &BufferSnapshot) reversed_chars_at(offset int) []rune {
	return s.visible_text[..s.clip_offset(offset, .left)].runes().reverse()
}

pub fn (s &BufferSnapshot) reversed_chunks_in_range(range Range[int]) []string {
	return [s.visible_text[range.start..range.end]]
}

pub fn (s &BufferSnapshot) bytes_in_range(range Range[int]) []u8 {
	return s.visible_text[range.start..range.end].bytes()
}

pub fn (s &BufferSnapshot) reversed_bytes_in_range(range Range[int]) []u8 {
	return s.bytes_in_range(range).reverse()
}

pub fn (s &BufferSnapshot) text_for_range(range Range[int]) []string {
	return [s.visible_text[range.start..range.end]]
}

pub fn (s &BufferSnapshot) line_len(row u32) u32 {
	start := s.row_start(row)
	mut end := start
	for end < s.len() && s.visible_text[end] != `\n` { end++ }
	return u32(end - start)
}

// text.rs adapted L2316-L2316
// A function to convert character offsets from e.g. user's `go.mod:22:33` input into byte-offset Point columns.
// end text.rs adapted
pub fn (s &BufferSnapshot) point_from_external_input(row u32, characters u32) Point {
	r := min(row, s.max_point().row)
	start := s.row_start(r)
	end := start + int(s.line_len(r))
	mut offset := start
	mut count := u32(0)
	for offset < end && count < characters {
		offset += utf8_width(s.visible_text[offset])
		count++
	}
	return Point{r, u32(offset - start)}
}

pub struct RowIndent {
pub:
	row    u32
	indent LineIndent
}

pub fn (s &BufferSnapshot) line_indents_in_row_range(range Range[u32]) []RowIndent {
	mut result := []RowIndent{}
	for row := range.start; row <= min(range.end, s.max_point().row); row++ {
		result << RowIndent{row, s.line_indent_for_row(row)}
	}
	return result
}

// text.rs adapted L2369-L2369
// Returns the line indents in the given row range, exclusive of end row, in reversed order.
// end text.rs adapted
// text.rs adapted L2387-L2387
// Reverse indentation starts at the beginning of the last requested line, then walks earlier line starts. The end row remains exclusive.
// end text.rs adapted
pub fn (s &BufferSnapshot) reversed_line_indents_in_row_range(range Range[u32]) []RowIndent {
	mut result := []RowIndent{}
	mut row := if range.end > range.start { range.end - 1 } else { range.start }
	row = min(row, s.max_point().row)
	for {
		result << RowIndent{row, s.line_indent_for_row(row)}
		if row <= range.start { break }
		row--
	}
	return result
}

pub fn (s &BufferSnapshot) line_indent_for_row(row u32) LineIndent {
	start := s.row_start(row)
	return LineIndent.from_iter(s.visible_text[start..].runes())
}

pub fn (s &BufferSnapshot) is_line_blank(row u32) bool {
	start := s.row_start(row)
	end := start + int(s.line_len(row))
	for ch in s.visible_text[start..end].runes() { if !utf8.is_space(ch) { return false } }
	return true
}

pub fn (s &BufferSnapshot) text_summary_for_range[T](range Range[int]) T {
	text := s.visible_text[range.start..range.end]
	return summary_dimension[T](summary_of(&text))
}

pub fn (s &BufferSnapshot) clip_offset(offset int, bias Bias) int {
	return if bias == .left {
		floor_boundary(&s.visible_text, offset)
	} else {
		ceil_boundary(&s.visible_text, offset)
	}
}

pub fn (s &BufferSnapshot) clip_point(point Point, bias Bias) Point {
	row := min(point.row, s.max_point().row)
	start := s.row_start(row)
	offset := min(start + int(point.column), start + int(s.line_len(row)))
	return Point{row, u32(s.clip_offset(offset, bias) - start)}
}

pub fn (s &BufferSnapshot) clip_offset_utf16(offset OffsetUtf16, bias Bias) OffsetUtf16 {
	byte := s.offset_utf16_to_offset(offset)
	mut clipped := s.offset_to_offset_utf16(byte).value
	if clipped < offset.value && bias == .right && byte < s.len() {
		clipped += utf16_width(s.visible_text[byte])
	}
	return OffsetUtf16{clipped}
}

pub fn (s &BufferSnapshot) clip_point_utf16(point UnclippedPointUtf16, bias Bias) PointUtf16 {
	row := min(point.value.row, s.max_point().row)
	byte := s.point_utf16_to_offset(PointUtf16{row, point.value.column})
	mut clipped := s.offset_to_point_utf16(byte)
	if clipped.column < point.value.column && bias == .right && byte < s.len() && s.visible_text[byte] != `\n` {
		clipped.column += u32(utf16_width(s.visible_text[byte]))
	}
	return clipped
}

fn rust_lower_text(text string) string {
	mut result := ''
	for c in text.runes() { result += rust_lowercase(c) }
	return result
}
