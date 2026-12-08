// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import encoding.base64
import encoding.utf8
import rand
import textcase

// The Rust convert_case dependency is represented by this owned adapter.
// Word boundaries are lower/upper, acronym, letter/digit, and the default
// space, underscore, and hyphen separators; original line margins survive.
pub enum EditingCase {
	title
	snake
	kebab
	upper_camel
	lower_camel
	sentence
}

fn editing_is_upper(ch rune) bool {
	return textcase.is_upper(ch)
}

fn editing_is_lower(ch rune) bool {
	return textcase.is_lower(ch)
}

fn editing_upper(text string) string { return textcase.uppercase(&text) }

fn editing_lower(text string) string { return textcase.lowercase(&text) }

fn editing_case_words(text string) []string {
	chars := text.runes()
	mut words := []string{}
	mut current := []rune{}
	for i, ch in chars {
		if ch == ` ` || ch == `_` || ch == `-` {
			if current.len > 0 {
				words << current.clone().string()
				current.clear()
			}
			continue
		}
		if i > 0 && current.len > 0 {
			previous := chars[i - 1]
			previous_digit := previous >= `0` && previous <= `9`
			digit := ch >= `0` && ch <= `9`
			letter_to_digit := digit && (editing_is_upper(previous) || editing_is_lower(previous))
			digit_to_letter := previous_digit && (editing_is_upper(ch) || editing_is_lower(ch))
			lower_to_upper := editing_is_lower(previous) && editing_is_upper(ch)
			acronym_end := editing_is_upper(previous) && editing_is_upper(ch) && i + 1 < chars.len && editing_is_lower(chars[i + 1])
			if letter_to_digit || digit_to_letter || lower_to_upper || acronym_end {
				words << current.clone().string()
				current.clear()
			}
		}
		current << ch
	}
	if current.len > 0 { words << current.clone().string() }
	return words
}

fn editing_capitalize(text string) string {
	chars := text.runes()
	if chars.len == 0 { return '' }
	return editing_upper(chars[0].str()) + editing_lower(chars[1..].string())
}

fn editing_case(text string, style EditingCase) string {
	words := editing_case_words(text)
	mut result := []string{}
	for i, word in words {
		result << match style {
			.title, .upper_camel { editing_capitalize(word) }
			.lower_camel {
				if i == 0 { editing_lower(word) } else { editing_capitalize(word) }
			}
			.sentence {
				if i == 0 { editing_capitalize(word) } else { editing_lower(word) }
			}
			else { editing_lower(word) }
		}
	}
	separator := match style {
		.title, .sentence { ' ' }
		.snake { '_' }
		.kebab { '-' }
		else { '' }
	}
	return result.join(separator)
}

// editor.rs:7382. Whitespace preservation is per line, not over the whole
// selection. This also preserves empty and whitespace-only lines verbatim.
fn editing_convert_text_case(text string, style EditingCase) string {
	mut lines := []string{}
	for line in text.split('\n') {
		chars := line.runes()
		mut start := 0
		for start < chars.len && utf8.is_space(chars[start]) { start++ }
		mut end := chars.len
		for end > start && utf8.is_space(chars[end - 1]) { end-- }
		lines << chars[..start].string() + editing_case(chars[start..end].string(), style) + chars[end..].string()
	}
	return lines.join('\n')
}

// editor.rs:7442. Strictly overlapping ranges coalesce; touching words remain
// separate selections. Anchors are captured before the edit batch.
pub fn (mut e Editor) manipulate_text(transform fn (string) string, mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	mut selections := []Selection{}
	for original in e.selections {
		mut range := original.offsets(&e.buffer)
		if range.start == range.end {
			if word := cx.editing_host.surrounding_words[range.start] {
				range = word
			} else {
				// editor::movement owns surrounding_word. The built-in adapter
				// supplies Unicode identifier words and leaves punctuation alone.
				range = editing_surrounding_word(e.buffer.text, range.start)
			}
		}
		selections << Selection{ id: original.id, start: e.buffer.anchor_before(range.start), end: e.buffer.anchor_after(range.end), reversed: original.reversed, goal: SelectionGoal{} }
	}
	selections.sort_with_compare(fn (a &Selection, b &Selection) int {
		return a.start.offset - b.start.offset
	})
	mut merged := []Selection{}
	for selection in selections {
		if merged.len > 0 && selection.start.offset < merged.last().end.offset {
			index := merged.len - 1
			if selection.end.offset > merged[index].end.offset { merged[index].end = selection.end }
		} else {
			merged << selection
		}
	}
	mut edits := []TextEdit{}
	for selection in merged {
		range := selection.offsets(&e.buffer)
		old_text := e.buffer.slice(range)
		new_text := transform(old_text.clone())
		if old_text != new_text { edits << TextEdit{ range: range, text: new_text } }
	}
	if edits.len == 0 { return }
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	e.editing_select(merged, true, mut cx)
	e.editing_end(mut window, mut cx)
}

fn editing_surrounding_word(text string, offset int) OffsetRange {
	mut starts := []int{}
	chars := text.runes()
	mut byte_offset := 0
	for ch in chars {
		starts << byte_offset
		byte_offset += ch.str().len
	}
	starts << byte_offset
	mut index := 0
	for index < chars.len && starts[index] < offset { index++ }
	if index == chars.len || (index < chars.len && !editing_word_char(chars[index])) {
		if index > 0 && editing_word_char(chars[index - 1]) {
			index--
		} else {
			return OffsetRange{ start: offset, end: offset }
		}
	}
	mut start := index
	mut end := index
	for start > 0 && editing_word_char(chars[start - 1]) { start-- }
	for end < chars.len && editing_word_char(chars[end]) { end++ }
	return OffsetRange{ start: starts[start], end: starts[end] }
}

fn editing_word_char(ch rune) bool { return utf8.is_letter(ch) || utf8.is_number(ch) || ch == `_` }

// editor.rs:6988. Adjacent selections are one line operation. The output
// range follows inserted/removed lines in preceding groups.
pub fn (mut e Editor) manipulate_lines(transform fn (string) EditingLineTransform, mut window EditorWindow, mut cx EditorContext) {
	if e.is_read_only() { return }
	selections := e.editing_points()
	mut index := 0
	mut line_delta := 0
	mut edits := []TextEdit{}
	mut updated := []EditingPointSelection{}
	for index < selections.len {
		first := selections[index]
		mut rows := e.editing_contiguous_rows(first)
		index++
		for index < selections.len && selections[index].start.row <= rows.end {
			next := e.editing_contiguous_rows(selections[index])
			rows.end = editing_max(rows.end, next.end)
			index++
		}
		start := e.buffer.point_to_offset(Point{ row: rows.start, column: 0 })
		end_row := editing_saturating_sub(rows.end, 1)
		end := e.buffer.point_to_offset(Point{ row: end_row, column: e.buffer.line_len(end_row) })
		result := transform(e.buffer.slice(OffsetRange{ start: start, end: end }))
		edits << TextEdit{ range: OffsetRange{ start: start, end: end }, text: result.text.clone() }
		new_start := editing_max(rows.start + line_delta, 0)
		updated << EditingPointSelection{ id: first.id, start: Point{ row: new_start, column: 0 }, end: Point{ row: new_start + editing_saturating_sub(result.after_lines, 1), column: 0 }, reversed: first.reversed, goal: SelectionGoal{} }
		line_delta += result.after_lines - result.before_lines
	}
	e.editing_begin(mut window, mut cx)
	e.editing_apply(edits, mut cx)
	for mut selection in updated { selection.end.column = e.buffer.line_len(selection.end.row) }
	e.editing_select_points(updated, true, mut cx)
	e.editing_end(mut window, mut cx)
}

pub fn (mut e Editor) manipulate_immutable_lines(transform fn (mut []string), mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_lines(fn [transform] (text string) EditingLineTransform {
		mut lines := text.split('\n')
		before := lines.len
		transform(mut lines)
		return EditingLineTransform{ text: lines.join('\n'), before_lines: before, after_lines: lines.len }
	}, mut window, mut cx)
}

pub fn (mut e Editor) manipulate_mutable_lines(transform fn (mut []string), mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_immutable_lines(transform, mut window, mut cx)
}

pub fn (mut e Editor) sort_lines_case_sensitive(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_immutable_lines(fn (mut lines []string) { lines.sort() }, mut window, mut cx)
}

pub fn (mut e Editor) sort_lines_by_length(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_immutable_lines(fn (mut lines []string) {
		// Stable insertion sort preserves the Rust sort_by_cached_key tie order.
		for i in 1 .. lines.len {
			mut j := i
			for j > 0 && lines[j].runes().len < lines[j - 1].runes().len {
				lines[j], lines[j - 1] = lines[j - 1], lines[j]
				j--
			}
		}
	}, mut window, mut cx)
}

pub fn (mut e Editor) sort_lines_case_insensitive(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_immutable_lines(fn (mut lines []string) {
		for i in 1 .. lines.len {
			mut j := i
			for j > 0 && editing_lower(lines[j]) < editing_lower(lines[j - 1]) {
				lines[j], lines[j - 1] = lines[j - 1], lines[j]
				j--
			}
		}
	}, mut window, mut cx)
}

pub fn (mut e Editor) unique_lines_case_insensitive(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_immutable_lines(fn (mut lines []string) {
		mut seen := map[string]bool{}
		mut result := []string{}
		for line in lines {
			key := editing_lower(line.clone())
			if key !in seen {
				seen[key] = true
				result << line
			}
		}
		lines = result.clone()
	}, mut window, mut cx)
}

pub fn (mut e Editor) unique_lines_case_sensitive(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_immutable_lines(fn (mut lines []string) {
		mut seen := map[string]bool{}
		mut result := []string{}
		for line in lines {
			if line !in seen {
				seen[line] = true
				result << line
			}
		}
		lines = result.clone()
	}, mut window, mut cx)
}

pub fn (mut e Editor) reverse_lines(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_immutable_lines(fn (mut lines []string) { lines.reverse_in_place() }, mut window, mut cx)
}

pub fn (mut e Editor) shuffle_lines(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_immutable_lines(fn (mut lines []string) {
		for i := lines.len - 1; i > 0; i-- {
			j := rand.intn(i + 1) or { 0 }
			lines[i], lines[j] = lines[j], lines[i]
		}
	}, mut window, mut cx)
}

// editor.rs:7130.
pub fn (mut e Editor) convert_indentation_to_spaces(mut window EditorWindow, mut cx EditorContext) {
	tab_size := editing_max(cx.language_settings.tab_size, 1)
	e.manipulate_mutable_lines(fn [tab_size] (mut lines []string) {
		for mut line in lines {
			mut prefix := ''
			mut column := 0
			mut offset := 0
			mut changed := false
			for ch in line.runes() {
				if ch == ` ` {
					prefix += ' '
					column++
					offset++
				} else if ch == `\t` {
					length := tab_size - column % tab_size
					prefix += ' '.repeat(length)
					column += length
					offset++
					changed = true
				} else {
					break
				}
			}
			if changed { line = prefix + line[offset..] }
		}
	}, mut window, mut cx)
}

// editor.rs:7185. A tab clears pending leading spaces, matching the original
// treatment of mixed indentation rather than simply replacing space groups.
pub fn (mut e Editor) convert_indentation_to_tabs(mut window EditorWindow, mut cx EditorContext) {
	tab_size := editing_max(cx.language_settings.tab_size, 1)
	e.manipulate_mutable_lines(fn [tab_size] (mut lines []string) {
		for mut line in lines {
			mut prefix := ''
			mut spaces := 0
			mut offset := 0
			mut changed := false
			for ch in line.runes() {
				if ch == ` ` {
					spaces++
					offset++
					changed = true
					if spaces == tab_size {
						prefix += '\t'
						spaces = 0
					}
				} else if ch == `\t` {
					prefix += '\t'
					spaces = 0
					offset++
				} else {
					break
				}
			}
			if changed { line = prefix + ' '.repeat(spaces) + line[offset..] }
		}
	}, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_upper_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(editing_upper, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_lower_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(editing_lower, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_title_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (s string) string { return editing_convert_text_case(s, .title) }, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_snake_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (s string) string { return editing_convert_text_case(s, .snake) }, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_kebab_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (s string) string { return editing_convert_text_case(s, .kebab) }, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_upper_camel_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (s string) string { return editing_convert_text_case(s, .upper_camel) }, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_lower_camel_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (s string) string { return editing_convert_text_case(s, .lower_camel) }, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_sentence_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (s string) string { return editing_convert_text_case(s, .sentence) }, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_opposite_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (text string) string {
		mut result := ''
		for ch in text.runes() {
			result += if editing_is_upper(ch) {
				editing_lower(ch.str())
			} else {
				editing_upper(ch.str())
			}
		}
		return result
	}, mut window, mut cx)
}

pub fn (mut e Editor) toggle_case(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (text string) string {
		for ch in text.runes() { if editing_is_upper(ch) { return editing_lower(text) } }
		return editing_upper(text)
	}, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_rot13(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (text string) string {
		mut chars := text.runes()
		for mut ch in chars {
			if (ch >= `a` && ch <= `m`) || (ch >= `A` && ch <= `M`) {
				ch += 13
			} else if (ch >= `n` && ch <= `z`) || (ch >= `N` && ch <= `Z`) {
				ch -= 13
			}
		}
		return chars.string()
	}, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_rot47(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (text string) string {
		mut chars := text.runes()
		for mut ch in chars { if ch >= 33 && ch <= 126 { ch = rune(33 + (int(ch) + 14) % 94) } }
		return chars.string()
	}, mut window, mut cx)
}

pub fn (mut e Editor) convert_to_base64(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(base64.encode_str, mut window, mut cx)
}

pub fn (mut e Editor) convert_from_base64(mut window EditorWindow, mut cx EditorContext) {
	e.manipulate_text(fn (text string) string {
		if text.len % 4 != 0 { return text }
		for i, ch in text.bytes() {
			if ch == `=` {
				if i < text.len - 2 { return text }
				continue
			}
			if !((ch >= `A` && ch <= `Z`) || (ch >= `a` && ch <= `z`) || (ch >= `0` && ch <= `9`) || ch == `+` || ch == `/`) {
				return text
			}
		}
		decoded := base64.decode_str(text)
		if base64.encode_str(decoded) != text || !utf8.validate_str(decoded) { return text }
		return decoded
	}, mut window, mut cx)
}
