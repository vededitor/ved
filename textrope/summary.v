// SPDX-License-Identifier: GPL-3.0-or-later
// crates/rope/src/rope.rs:1252–1430, pinned 1ee5d079e0c70319134f3579db345be210b808bb.
module textrope

pub struct TextSummary implements Copy {
pub mut:
	len                 int
	chars               int
	len_utf16           OffsetUtf16
	lines               Point
	first_line_chars    u32
	last_line_chars     u32
	last_line_len_utf16 u32
	longest_row         u32
	longest_row_chars   u32
}

pub struct ChunkSummary implements Copy {
pub mut:
	text TextSummary
}

pub fn zero_summary() TextSummary { return TextSummary{} }

pub fn zero_chunk_summary() ChunkSummary { return ChunkSummary{} }

pub fn (summary &TextSummary) lines_utf16() PointUtf16 {
	return PointUtf16{summary.lines.row, summary.last_line_len_utf16}
}

pub fn newline_summary() TextSummary {
	return TextSummary{ len: 1, chars: 1, len_utf16: OffsetUtf16{1}, lines: Point{1, 0} }
}

pub fn summary_from_text(text &string) TextSummary {
	mut result := TextSummary{ len: text.len }
	for c in text.runes() {
		result.chars++
		units := if u32(c) >= 0x10000 { 2 } else { 1 }
		result.len_utf16.value += units
		if c == `\n` {
			result.lines.row++
			result.lines.column = 0
			result.last_line_len_utf16 = 0
			result.last_line_chars = 0
		} else {
			result.lines.column += u32(grapheme_rune_width(c))
			result.last_line_len_utf16 += u32(units)
			result.last_line_chars++
		}
		if result.lines.row == 0 { result.first_line_chars = result.last_line_chars }
		if result.last_line_chars > result.longest_row_chars {
			result.longest_row = result.lines.row
			result.longest_row_chars = result.last_line_chars
		}
	}
	return result
}

pub fn (mut summary TextSummary) add_assign(other &TextSummary) {
	joined := summary.last_line_chars + other.first_line_chars
	if joined > summary.longest_row_chars {
		summary.longest_row = summary.lines.row
		summary.longest_row_chars = joined
	}
	if other.longest_row_chars > summary.longest_row_chars {
		summary.longest_row = summary.lines.row + other.longest_row
		summary.longest_row_chars = other.longest_row_chars
	}
	if summary.lines.row == 0 { summary.first_line_chars += other.first_line_chars }
	if other.lines.row == 0 {
		summary.last_line_chars += other.first_line_chars
		summary.last_line_len_utf16 += other.last_line_len_utf16
	} else {
		summary.last_line_chars = other.last_line_chars
		summary.last_line_len_utf16 = other.last_line_len_utf16
	}
	summary.chars += other.chars
	summary.len += other.len
	summary.len_utf16.add_assign(&other.len_utf16)
	summary.lines.add_assign(&other.lines)
}

pub fn (summary &TextSummary) add(other &TextSummary) TextSummary {
	mut result := *summary
	result.add_assign(other)
	return result
}

pub fn (mut summary TextSummary) add_summary(other &TextSummary) { summary.add_assign(other) }

pub fn (mut summary ChunkSummary) add_summary(other &ChunkSummary) {
	summary.text.add_assign(&other.text)
}

pub fn (chunk &Chunk) summary() ChunkSummary {
	return ChunkSummary{ text: summary_from_text(&chunk.text) }
}
