// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. and contributors.
module linewrapper

import math
import sync.arc

// Determines whether to truncate text from the start or end.
pub enum TruncateFrom {
	start  // Truncate text from the start.
	end    // Truncate text from the end.
	middle // Truncate text from the middle, preserving the start and end.
}

// Controls how soft-wrapped continuation lines are indented.
pub enum IndentKind {
	no_indent     // No indent - continuation lines start at column 0.
	same_indent   // Match the original line's leading whitespace.
	extra_columns // Add N extra columns of indent (in space-character widths).
}

pub struct IndentAdjustment {
pub:
	kind  IndentKind = .same_indent
	extra u32
}

// TextRun is the external text-system style record. style identifies the retained
// font/color/decoration payload; local truncation changes only the UTF-8 length.
pub struct TextRun {
pub mut:
	len   int
	style u64
}

// Missing GPUI font rasterization and ICU/unicode-segmentation services are explicit
// injected dependencies. The placeholders fail loudly until the embedding module
// supplies these services; no local wrapping or truncation logic is stubbed.
pub struct TextSystem {
pub:
	layout_width     fn (int, f32, rune) f32 = missing_layout_width
	line_breaks      fn (&string) []int      = missing_line_breaks
	grapheme_indices fn (&string) []int      = missing_grapheme_indices
}

fn missing_layout_width(_ int, _ f32, _ rune) f32 { panic('TODO external TextSystem.layout_width') }

fn missing_line_breaks(_ &string) []int { panic('TODO external ICU LineSegmenter.segment_str') }

fn missing_grapheme_indices(_ &string) []int {
	panic('TODO external UnicodeSegmentation.grapheme_indices')
}

// Cached character widths for one font and size.
pub struct CharWidthCache {
pub mut:
	ascii         [128]f32
	ascii_present [128]bool
	other         map[rune]f32
}

pub fn char_width_cache_default() CharWidthCache { return CharWidthCache{} }

// The GPUI line wrapper, used to wrap lines of text to a given width.
pub struct LineWrapper {
pub mut:
	text_system arc.Arc[TextSystem]
	font_id     int
	font_size   f32
	char_widths CharWidthCache
	text_buffer string
}

// The maximum indent that can be applied to a line.
pub const max_indent = u32(256)

pub fn new(font_id int, font_size f32, text_system arc.Arc[TextSystem], char_widths CharWidthCache) LineWrapper {
	return LineWrapper{ font_id: font_id, font_size: font_size, text_system: text_system, char_widths: char_widths }
}

pub fn (wrapper LineWrapper) into_char_widths() CharWidthCache { return wrapper.char_widths }

// A fragment of a line that can be wrapped. Text borrows its caller's bytes.
pub struct LineFragment['a] {
pub:
	// The text content of the fragment.
	text &'a string = unsafe { nil }
	// A non-text element with a fixed width.
	is_element bool
	// The width of the element in pixels.
	width f32
	// The UTF-8 encoded length of the element.
	len_utf8 int
}

// Creates a new text fragment from the given text.
pub fn text_fragment['a](text &'a string) LineFragment['a] { return LineFragment['a]{ text: text } }

// Creates a new non-text element with the given width and UTF-8 encoded length.
pub fn element_fragment['a](width f32, len_utf8 int) LineFragment['a] {
	return LineFragment['a]{ is_element: true, width: width, len_utf8: len_utf8 }
}

struct WrapBoundaryCandidate {
	// A text fragment consisting of characters.
	character  rune
	is_element bool
	width      f32
	byte_len   int
}

fn (candidate &WrapBoundaryCandidate) len_utf8() int { return candidate.byte_len }

fn (fragment &LineFragment['a]) wrap_boundary_candidates['a]() []WrapBoundaryCandidate {
	if fragment.is_element {
		return [WrapBoundaryCandidate{ is_element: true, width: fragment.width, byte_len: fragment.len_utf8 }]
	}
	mut result := []WrapBoundaryCandidate{}
	for character in fragment.text.runes() {
		result << WrapBoundaryCandidate{ character: character, byte_len: character.str().len }
	}
	return result
}

// A boundary between two lines of text.
pub struct Boundary {
pub:
	// The index of the last character in a line.
	ix int
	// The indent of the next line.
	next_indent u32
}

pub fn boundary_new(ix int, next_indent u32) Boundary {
	return Boundary{ ix: ix, next_indent: next_indent }
}

// Wrap a line of text to the given width with this wrapper's font and font size.
// The Rust lazy iterator is materialized as owned boundaries; fragment borrows
// remain confined to this call and no text storage escapes.
pub fn (mut wrapper LineWrapper) wrap_line['a](fragments &[]LineFragment['a], wrap_width f32, indent_adjustment IndentAdjustment) []Boundary {
	mut width := f32(0)
	mut first_non_whitespace_ix := -1
	mut base_indent := -1
	mut last_candidate_ix := 0
	mut last_candidate_width := f32(0)
	mut last_wrap_ix := 0
	mut index := 0
	wrapper.text_buffer = ''
	mut candidates := []WrapBoundaryCandidate{}
	for fragment in fragments {
		if fragment.is_element {
			// This placeholder keeps inline elements attached to adjacent words.
			wrapper.text_buffer += 'a'.repeat(fragment.len_utf8)
		} else {
			wrapper.text_buffer += *fragment.text
		}
		candidates << fragment.wrap_boundary_candidates()
	}
	break_indices := wrapper.break_indices(&wrapper.text_buffer)
	grapheme_indices := (wrapper.text_system.get().grapheme_indices)(&wrapper.text_buffer)
	mut break_cursor := 0
	mut grapheme_cursor := 0
	mut grapheme_index := 0
	mut width_before_grapheme := f32(0)
	mut result := []Boundary{}
	for candidate in candidates {
		ix := index
		index += candidate.len_utf8()
		for grapheme_cursor < grapheme_indices.len && grapheme_indices[grapheme_cursor] < ix {
			grapheme_cursor++
		}
		is_grapheme_boundary := grapheme_cursor < grapheme_indices.len && grapheme_indices[grapheme_cursor] == ix
		if is_grapheme_boundary {
			grapheme_cursor++
			grapheme_index = ix
			width_before_grapheme = width
		}
		is_break := break_cursor < break_indices.len && break_indices[break_cursor] == ix
		if is_break { break_cursor++ }
		if is_break && is_grapheme_boundary && first_non_whitespace_ix >= 0 {
			last_candidate_ix = ix
			last_candidate_width = width
		}
		mut item_width := candidate.width
		if candidate.is_element {
			if first_non_whitespace_ix < 0 { first_non_whitespace_ix = ix }
		} else {
			c := candidate.character
			if c == `\n` { continue }
			if c != ` ` && first_non_whitespace_ix < 0 { first_non_whitespace_ix = ix }
			item_width = wrapper.width_for_char(c)
		}
		width += item_width
		if width > wrap_width && grapheme_index > last_wrap_ix {
			wrap_at_candidate := last_candidate_ix > last_wrap_ix && width - last_candidate_width <= wrap_width
			carried_width := if wrap_at_candidate {
				width - last_candidate_width
			} else {
				width - width_before_grapheme
			}
			// Compute base indentation from the first non-whitespace character on the line
			// and retain it for all subsequent wrap rows. If the line begins with leading
			// whitespace that wraps before any non-whitespace character (or is all whitespace),
			// base_indent remains absent so continuation rows within the leading whitespace
			// do not receive ExtraColumns indentation and degrade into cascading short rows.
			if base_indent < 0 && first_non_whitespace_ix >= 0 {
				base_indent = int(u32_min(max_indent, u32(int_max(0, first_non_whitespace_ix - last_wrap_ix))))
			}
			mut next_indent := u32(0)
			match indent_adjustment.kind {
				.no_indent {}
				.same_indent {
					if base_indent >= 0 { next_indent = u32(base_indent) }
				}
				.extra_columns {
					if base_indent >= 0 {
						candidate_indent := saturating_add(u32(base_indent), indent_adjustment.extra)
						candidate_indent_width := wrapper.width_for_char(` `) * f32(candidate_indent)
						// Reserve headroom for any carried suffix from an earlier word boundary
						// (and at least 2 columns for a full-width character) so the continuation
						// line does not immediately exceed wrap width.
						min_headroom := f32_max(carried_width, wrapper.width_for_char(` `) * 2)
						if candidate_indent_width + min_headroom <= wrap_width {
							next_indent = u32_min(max_indent, candidate_indent)
						}
					}
				}
			}
			if wrap_at_candidate {
				last_wrap_ix = last_candidate_ix
				width -= last_candidate_width
				width_before_grapheme -= last_candidate_width
			} else {
				// An oversized grapheme stays intact, even if it exceeds the line width.
				last_wrap_ix = grapheme_index
				width -= width_before_grapheme
				width_before_grapheme = 0
			}
			last_candidate_ix = 0
			indent_width := wrapper.width_for_char(` `) * f32(next_indent)
			width += indent_width
			width_before_grapheme += indent_width
			result << boundary_new(last_wrap_ix, next_indent)
		}
	}
	return result
}

// Determines if a line should be truncated based on its width.
// Returns the truncation index in line.
pub fn (mut wrapper LineWrapper) should_truncate_line(line &string, truncate_width f32, truncation_affix &string, truncate_from TruncateFrom) ?int {
	mut width := f32(0)
	suffix_width := wrapper.text_width(truncation_affix)
	mut truncate_ix := 0
	chars := char_indices(line)
	match truncate_from {
		.start {
			for i := chars.len - 1; i >= 0; i-- {
				if width + suffix_width < truncate_width { truncate_ix = chars[i].index }
				width += wrapper.width_for_char(chars[i].character)
				if math.floor(f64(width)) > f64(truncate_width) { return truncate_ix }
			}
		}
		.end {
			for item in chars {
				if width + suffix_width < truncate_width { truncate_ix = item.index }
				width += wrapper.width_for_char(item.character)
				if math.floor(f64(width)) > f64(truncate_width) { return truncate_ix }
			}
		}
		.middle {}
	}
	return none
}

struct MiddleSplit {
	front int
	back  int
}

fn (mut wrapper LineWrapper) should_truncate_line_middle(line &string, truncate_width f32, truncation_affix &string) ?MiddleSplit {
	suffix_width := wrapper.text_width(truncation_affix)
	total_width := wrapper.text_width(line)
	if total_width <= truncate_width { return none }
	content_budget := truncate_width - suffix_width
	if content_budget <= 0 { return MiddleSplit{ back: line.len } }
	front_budget := content_budget * f32(2.0 / 3.0)
	back_budget := content_budget - front_budget
	mut front_width := f32(0)
	mut front_end_ix := 0
	chars := char_indices(line)
	for item in chars {
		char_width := wrapper.width_for_char(item.character)
		if front_width + char_width > front_budget { break }
		front_width += char_width
		front_end_ix = item.index + item.byte_len
	}
	mut back_width := f32(0)
	mut back_start_ix := line.len
	for i := chars.len - 1; i >= 0; i-- {
		char_width := wrapper.width_for_char(chars[i].character)
		if back_width + char_width > back_budget { break }
		back_width += char_width
		back_start_ix = chars[i].index
	}
	if front_end_ix >= back_start_ix { return MiddleSplit{ back: line.len } }
	return MiddleSplit{ front: front_end_ix, back: back_start_ix }
}

// Rust Cow preserves a borrowed run slice when text is unchanged and owns the
// adjusted copy when truncated. The explicit lifetime ties borrowed_runs to its
// source. text is the consumed SharedString lowered to owned UTF-8 storage.
pub struct Truncation['a] {
pub:
	text          string
	borrowed_runs &'a []TextRun
	owned_runs    []TextRun
	changed       bool
}

pub fn (result &Truncation['a]) runs['a]() &[]TextRun {
	if result.changed { return &result.owned_runs }
	return result.borrowed_runs
}

// Truncate a line of text to the given width with this wrapper's font and font size.
pub fn (mut wrapper LineWrapper) truncate_line['a](line string, truncate_width f32, truncation_affix &string, runs &'a []TextRun, truncate_from TruncateFrom) Truncation['a] {
	if truncate_from == .middle {
		if split := wrapper.should_truncate_line_middle(&line, truncate_width, truncation_affix) {
			result := line[..split.front] + *truncation_affix + line[split.back..]
			mut owned_runs := runs.clone()
			update_runs_after_middle_truncation(truncation_affix, mut owned_runs, split.front, split.back)
			return Truncation['a]{ text: result, borrowed_runs: runs, owned_runs: owned_runs, changed: true }
		}
		return Truncation['a]{ text: line, borrowed_runs: runs }
	}
	if truncate_ix := wrapper.should_truncate_line(&line, truncate_width, truncation_affix, truncate_from) {
		result := match truncate_from {
			.start { *truncation_affix + line[ceil_char_boundary(&line, truncate_ix + 1)..] }
			.end { trim_truncation_end(&line[..truncate_ix]) + *truncation_affix }
			.middle { panic('Middle truncation is handled above') }
		}
		mut owned_runs := runs.clone()
		update_runs_after_truncation(&result, truncation_affix, mut owned_runs, truncate_from)
		return Truncation['a]{ text: result, borrowed_runs: runs, owned_runs: owned_runs, changed: true }
	}
	return Truncation['a]{ text: line, borrowed_runs: runs }
}

// Truncate text to fit within a given number of wrapped lines.
// Unlike truncate_line which treats the text as a flat width budget
// (width * max_lines), this method accounts for word-boundary wrapping:
// it walks through characters once, tracking wrap boundaries and the
// truncation point simultaneously. When text overflows on the last
// allowed line, it truncates there and appends the affix.
// For max_lines == 1, this delegates to truncate_line.
pub fn (mut wrapper LineWrapper) truncate_wrapped_line['a](text string, wrap_width f32, max_lines int, truncation_affix &string, runs &'a []TextRun, truncate_from TruncateFrom) Truncation['a] {
	if max_lines <= 1 || truncate_from == .start {
		return wrapper.truncate_line(text, wrap_width * f32(max_lines), truncation_affix, runs, truncate_from)
	}
	if truncate_from == .middle {
		return wrapper.truncate_line(text, wrap_width, truncation_affix, runs, truncate_from)
	}
	affix_width := wrapper.text_width(truncation_affix)
	mut width := f32(0)
	mut line := 0
	mut first_non_whitespace_ix := -1
	mut last_candidate_ix := 0
	mut last_candidate_width := f32(0)
	mut last_wrap_ix := 0
	mut indent := -1
	mut truncate_ix := 0
	break_indices := wrapper.break_indices(&text)
	mut break_cursor := 0
	for item in char_indices(&text) {
		ix := item.index
		c := item.character
		// Consume boundaries on newlines too, so skipping an empty line does not
		// leave the iterator stuck before subsequent text.
		is_break := break_cursor < break_indices.len && break_indices[break_cursor] == ix
		if is_break { break_cursor++ }
		if c == `\n` {
			if line >= max_lines - 1 && unicode_trim(&text[ix + 1..]).len > 0 {
				// Newline on the last allowed line with real content below. Truncate here.
				result := trim_truncation_end(&text[..truncate_ix]) + *truncation_affix
				mut owned_runs := runs.clone()
				update_runs_after_truncation(&result, truncation_affix, mut owned_runs, .end)
				return Truncation['a]{ text: result, borrowed_runs: runs, owned_runs: owned_runs, changed: true }
			}
			// Newline before the last line: it consumes a line.
			line++
			width = 0
			first_non_whitespace_ix = -1
			last_candidate_ix = 0
			last_candidate_width = 0
			last_wrap_ix = ix + 1
			indent = -1
			truncate_ix = ix + 1
			continue
		}
		char_width := wrapper.width_for_char(c)
		if is_break && first_non_whitespace_ix >= 0 {
			last_candidate_ix = ix
			last_candidate_width = width
		}
		if c != ` ` && first_non_whitespace_ix < 0 { first_non_whitespace_ix = ix }
		width += char_width
		if line < max_lines - 1 {
			// Before the last line: replicate wrap_line's boundary logic.
			if width > wrap_width && ix > last_wrap_ix {
				if indent < 0 && first_non_whitespace_ix >= 0 {
					indent = int(u32_min(max_indent, u32(first_non_whitespace_ix - last_wrap_ix)))
				}
				if last_candidate_ix > last_wrap_ix {
					last_wrap_ix = last_candidate_ix
					width -= last_candidate_width
					last_candidate_ix = 0
				} else {
					last_wrap_ix = ix
					width = char_width
				}
				if indent >= 0 { width += wrapper.width_for_char(` `) * f32(indent) }
				line++
				truncate_ix = last_wrap_ix
			}
		} else {
			// On the last line: track the furthest point where the affix
			// still fits, and stop as soon as the line overflows.
			if width + affix_width <= wrap_width { truncate_ix = ix + item.byte_len }
			if width > wrap_width {
				result := trim_truncation_end(&text[..truncate_ix]) + *truncation_affix
				mut owned_runs := runs.clone()
				update_runs_after_truncation(&result, truncation_affix, mut owned_runs, .end)
				return Truncation['a]{ text: result, borrowed_runs: runs, owned_runs: owned_runs, changed: true }
			}
		}
	}
	// Text fits within max_lines without truncation.
	return Truncation['a]{ text: text, borrowed_runs: runs }
}

// The byte offsets in text at which a line break is allowed.
pub fn (wrapper &LineWrapper) break_indices(text &string) []int {
	return (wrapper.text_system.get().line_breaks)(text)
}

pub fn (mut wrapper LineWrapper) width_for_char(c rune) f32 {
	return width_for_char(mut wrapper.char_widths, c, wrapper.text_system.get(), wrapper.font_id, wrapper.font_size)
}

fn width_for_char(mut char_widths CharWidthCache, c rune, text_system &TextSystem, font_id int, font_size f32) f32 {
	if u32(c) < 128 {
		if char_widths.ascii_present[int(c)] { return char_widths.ascii[int(c)] }
		width := (text_system.layout_width)(font_id, font_size, c)
		char_widths.ascii[int(c)] = width
		char_widths.ascii_present[int(c)] = true
		return width
	}
	if cached_width := char_widths.other[c] { return cached_width }
	width := (text_system.layout_width)(font_id, font_size, c)
	char_widths.other[c] = width
	return width
}

pub fn update_runs_after_truncation(result &string, ellipsis &string, mut runs []TextRun, truncate_from TruncateFrom) {
	mut truncate_at := result.len - ellipsis.len
	match truncate_from {
		.start {
			for index := runs.len - 1; index >= 0; index-- {
				if runs[index].len <= truncate_at {
					truncate_at -= runs[index].len
				} else {
					runs[index].len = truncate_at + ellipsis.len
					runs.delete_many(0, index)
					break
				}
			}
		}
		.end {
			for index in 0 .. runs.len {
				if runs[index].len <= truncate_at {
					truncate_at -= runs[index].len
				} else {
					runs[index].len = truncate_at + ellipsis.len
					runs.trim(index + 1)
					break
				}
			}
		}
		.middle { panic('Middle truncation calls this function with TruncateFrom::End directly') }
	}
}

pub fn update_runs_after_middle_truncation(ellipsis &string, mut runs []TextRun, front_end_ix int, back_start_ix int) {
	original_runs := runs.clone()
	mut result_runs := []TextRun{cap: original_runs.len}
	// Front segment [0, front_end_ix) + ellipsis: walk forward until the run
	// that straddles or ends at front_end_ix, then extend that run's length
	// to include the ellipsis.
	mut front_remaining := front_end_ix
	mut front_done := false
	for run in original_runs {
		if front_done { break }
		if run.len <= front_remaining {
			result_runs << run
			front_remaining -= run.len
		} else {
			mut partial := run
			partial.len = front_remaining + ellipsis.len
			result_runs << partial
			front_done = true
		}
	}
	if !front_done {
		// front_end_ix landed exactly on a run boundary; append ellipsis to
		// the last front run (or, if the front is empty, to the first back run).
		if result_runs.len > 0 {
			result_runs[result_runs.len - 1].len += ellipsis.len
		} else if original_runs.len > 0 {
			mut affix_run := original_runs[0]
			affix_run.len = ellipsis.len
			result_runs << affix_run
		}
	}
	// Back segment [back_start_ix, original.len()): skip runs entirely in the
	// removed middle, keep the rest.
	mut byte_pos := 0
	for run in original_runs {
		run_end := byte_pos + run.len
		if run_end > back_start_ix {
			if byte_pos < back_start_ix {
				// Run straddles back_start_ix; keep only the tail.
				mut partial := run
				partial.len = run_end - back_start_ix
				result_runs << partial
			} else {
				result_runs << run
			}
		}
		byte_pos = run_end
	}
	runs = result_runs.clone()
}

struct CharIndex {
	index     int
	character rune
	byte_len  int
}

fn char_indices(text &string) []CharIndex {
	mut items := []CharIndex{}
	mut index := 0
	for character in text.runes() {
		byte_len := character.str().len
		items << CharIndex{ index: index, character: character, byte_len: byte_len }
		index += byte_len
	}
	return items
}

fn ceil_char_boundary(text &string, index int) int {
	mut result := int_min(text.len, index)
	for result < text.len && ((*text)[result] & 0xc0) == 0x80 { result++ }
	return result
}

fn is_whitespace(c rune) bool {
	return (c >= 9 && c <= 13) || c == 32 || c == 0x85 || c == 0xa0 || c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c == 0x2028 || c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000
}

fn is_ascii_punctuation(c rune) bool {
	return (c >= 33 && c <= 47) || (c >= 58 && c <= 64) || (c >= 91 && c <= 96) || (c >= 123 && c <= 126)
}

fn trim_truncation_end(text &string) string {
	chars := char_indices(text)
	mut end := text.len
	for i := chars.len - 1; i >= 0; i-- {
		if !is_whitespace(chars[i].character) && !is_ascii_punctuation(chars[i].character) { break }
		end = chars[i].index
	}
	return text[..end]
}

fn unicode_trim(text &string) string {
	chars := char_indices(text)
	mut start := 0
	mut end := text.len
	for item in chars {
		if !is_whitespace(item.character) { break }
		start = item.index + item.byte_len
	}
	for i := chars.len - 1; i >= 0; i-- {
		if !is_whitespace(chars[i].character) { break }
		end = chars[i].index
	}
	return if start <= end { text[start..end] } else { '' }
}

fn (mut wrapper LineWrapper) text_width(text &string) f32 {
	mut width := f32(0)
	for c in text.runes() { width += wrapper.width_for_char(c) }
	return width
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn u32_min(a u32, b u32) u32 { return if a < b { a } else { b } }

fn f32_max(a f32, b f32) f32 { return if a > b { a } else { b } }

fn saturating_add(a u32, b u32) u32 {
	return if u64(a) + u64(b) > u64(0xffffffff) { u32(0xffffffff) } else { a + b }
}
