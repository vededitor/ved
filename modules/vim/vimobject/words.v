// SPDX-License-Identifier: GPL-3.0-or-later
module vimobject

import modules.vim.vimmotion

enum BoundaryKind { word subword_start subword_end around_subword_start around_subword_end next_word next_unit }

struct BoundaryState {
mut:
	word_found bool
}

fn classify(classifier &vimmotion.WordClassifier, value rune, ignore_punctuation bool) vimmotion.CharKind {
	if vimmotion.unicode_whitespace(value) { return .whitespace }
	if ignore_punctuation || vimmotion.rust_is_alphanumeric(value) || classifier.word_characters.contains(value.str()) { return .word }
	return .punctuation
}

fn boundary_matches(classifier &vimmotion.WordClassifier, left rune, right rune, ignore bool, kind BoundaryKind, mut state BoundaryState) bool {
	left_kind := classify(classifier, left, ignore)
	right_kind := classify(classifier, right, ignore)
	match kind {
		.word { return left_kind != right_kind }
		.subword_start { return left_kind != right_kind || vimmotion.is_subword_start(left, right, '._-') }
		.subword_end { return left_kind != right_kind || vimmotion.is_subword_end(left, right, '._-') }
		.around_subword_start {
			return (left_kind != right_kind && left !in [`.`, `_`, `-`]) || vimmotion.is_subword_start(left, right, '._-')
		}
		.around_subword_end {
			return (left_kind != right_kind && right !in [`.`, `_`, `-`]) || vimmotion.is_subword_end(left, right, '._-')
		}
		.next_word {
			found := (state.word_found && left_kind != right_kind) || (right == `\n` && left == `\n`)
			if right_kind != .whitespace { state.word_found = true }
			return found
		}
		.next_unit { return (left_kind != .whitespace && left_kind != right_kind) || (right == `\n` && left == `\n`) }
	}
}

// These synchronous scanners implement the external movement predicate calls
// over the owned UTF-8 snapshot. The language classifier remains borrowed and
// fixed at the original cursor even when repeated words cross a language span.
fn following_boundary(snapshot &Snapshot, from vimmotion.Point, across_lines bool, classifier &vimmotion.WordClassifier, ignore bool, kind BoundaryKind, mut state BoundaryState) vimmotion.Point {
	mut offset := snapshot.to_offset(from, .right)
	mut previous := rune(0)
	mut has_previous := false
	for index := snapshot.display.char_index(offset); index < snapshot.display.characters.len; index++ {
		ch := snapshot.display.characters[index]
		if !across_lines && ch.value == `\n` { break }
		if has_previous && boundary_matches(classifier, previous, ch.value, ignore, kind, mut state) { break }
		offset = ch.offset + ch.len
		previous = ch.value
		has_previous = true
	}
	return snapshot.display.clip(snapshot.from_offset(offset), .right)
}

fn preceding_boundary(snapshot &Snapshot, from vimmotion.Point, classifier &vimmotion.WordClassifier, ignore bool, kind BoundaryKind) vimmotion.Point {
	mut offset := snapshot.to_offset(from, .left)
	mut previous := rune(0)
	mut has_previous := false
	mut state := BoundaryState{}
	for index := snapshot.display.char_index(offset) - 1; index >= 0; index-- {
		ch := snapshot.display.characters[index]
		if ch.value == `\n` { break }
		if has_previous && boundary_matches(classifier, ch.value, previous, ignore, kind, mut state) { break }
		offset = ch.offset
		previous = ch.value
		has_previous = true
	}
	return snapshot.display.clip(snapshot.from_offset(offset), .left)
}

// At a word start this selects the word; between words it selects whitespace.
// Additional units skip whitespace but keep punctuation as a separate word.
pub fn in_word(snapshot &Snapshot, relative_to vimmotion.Point, ignore_punctuation bool, times int) ?Range {
	classifier := vimmotion.classifier_at(&snapshot.display, relative_to)
	// Include the character under the cursor when searching backwards.
	start := preceding_boundary(snapshot, vimmotion.right(&snapshot.display, relative_to, 1), &classifier, ignore_punctuation, .word)
	mut state := BoundaryState{}
	mut end := following_boundary(snapshot, relative_to, false, &classifier, ignore_punctuation, .word, mut state)
	for i := 1; i < times; i++ {
		ch := snapshot.display.char_at(snapshot.to_offset(end, .right))
		mut next_end := end
		if value := ch {
			if classify(&classifier, value, ignore_punctuation) == .whitespace {
				after_whitespace := following_boundary(snapshot, end, true, &classifier, ignore_punctuation, .word, mut state)
				next_end = following_boundary(snapshot, after_whitespace, true, &classifier, ignore_punctuation, .word, mut state)
			} else { next_end = following_boundary(snapshot, end, true, &classifier, ignore_punctuation, .word, mut state) }
		} else { next_end = following_boundary(snapshot, end, true, &classifier, ignore_punctuation, .word, mut state) }
		if next_end == end { break }
		end = next_end
	}
	return Range{start: start, end: end}
}

pub fn in_subword(snapshot &Snapshot, relative_to vimmotion.Point, ignore_punctuation bool) ?Range {
	offset := snapshot.to_offset(relative_to, .left)
	classifier := vimmotion.classifier_at(&snapshot.display, relative_to)
	mut in_subword_value := false
	if ch := snapshot.display.char_at(offset) {
		in_subword_value = !vimmotion.unicode_whitespace(ch) && ch !in [`.`, `_`, `-`]
	}
	mut state := BoundaryState{}
	start := if in_subword_value {
		preceding_boundary(snapshot, vimmotion.right(&snapshot.display, relative_to, 1), &classifier, ignore_punctuation, .subword_start)
	} else {
		following_boundary(snapshot, relative_to, false, &classifier, ignore_punctuation, .subword_start, mut state)
	}
	end := following_boundary(snapshot, relative_to, false, &classifier, ignore_punctuation, .subword_end, mut state)
	return Range{start: start, end: end}
}

// In a word, include trailing whitespace (or preceding whitespace as fallback).
// In whitespace, include the whitespace and the next word instead.
pub fn around_word(snapshot &Snapshot, relative_to vimmotion.Point, ignore_punctuation bool, times int) ?Range {
	offset := snapshot.to_offset(relative_to, .left)
	mut in_word_value := false
	if ch := snapshot.display.char_at(offset) { in_word_value = !vimmotion.unicode_whitespace(ch) }
	return if in_word_value {
		around_containing_word(snapshot, relative_to, ignore_punctuation, times)
	} else { around_next_word(snapshot, relative_to, ignore_punctuation, times) }
}

pub fn around_subword(snapshot &Snapshot, relative_to vimmotion.Point, ignore_punctuation bool) ?Range {
	classifier := vimmotion.classifier_at(&snapshot.display, relative_to)
	start := preceding_boundary(snapshot, vimmotion.right(&snapshot.display, relative_to, 1), &classifier, ignore_punctuation, .around_subword_start)
	mut state := BoundaryState{}
	end := following_boundary(snapshot, relative_to, false, &classifier, ignore_punctuation, .around_subword_end, mut state)
	return expand_to_include_whitespace(snapshot, Range{start: start, end: end}, true)
}

pub fn around_containing_word(snapshot &Snapshot, relative_to vimmotion.Point, ignore_punctuation bool, times int) ?Range {
	range := in_word(snapshot, relative_to, ignore_punctuation, times)?
	stop_at_newline := range.start.row == range.end.row
	line_start := snapshot.to_offset(vimmotion.Point{row: range.start.row}, .left)
	start_offset := snapshot.to_offset(range.start, .left)
	mut indentation_count := 0
	for i := snapshot.display.char_index(line_start); i < snapshot.display.characters.len; i++ {
		ch := snapshot.display.characters[i]
		if ch.offset >= start_offset || !vimmotion.unicode_whitespace(ch.value) { break }
		indentation_count++
	}
	mut expanded := expand_to_include_whitespace(snapshot, range, stop_at_newline)
	// Preserve upstream's exact first-word test and trim indentation from it.
	if indentation_count > 0 { expanded.start = range.start }
	return expanded
}

pub fn around_next_word(snapshot &Snapshot, relative_to vimmotion.Point, ignore_punctuation bool, times int) ?Range {
	classifier := vimmotion.classifier_at(&snapshot.display, relative_to)
	start := preceding_boundary(snapshot, vimmotion.right(&snapshot.display, relative_to, 1), &classifier, ignore_punctuation, .word)
	mut state := BoundaryState{}
	mut end := following_boundary(snapshot, relative_to, true, &classifier, ignore_punctuation, .next_word, mut state)
	for i := 1; i < times; i++ {
		next_end := following_boundary(snapshot, end, true, &classifier, ignore_punctuation, .next_unit, mut state)
		if next_end == end { break }
		end = next_end
	}
	return Range{start: start, end: end}
}

// Prefer trailing whitespace; only use preceding whitespace when none follows.
pub fn expand_to_include_whitespace(snapshot &Snapshot, range Range, stop_at_newline bool) Range {
	mut start := snapshot.to_offset(range.start, .left)
	mut end := snapshot.to_offset(range.end, .right)
	mut whitespace_included := false
	for index := snapshot.display.char_index(end); index < snapshot.display.characters.len; index++ {
		ch := snapshot.display.characters[index]
		if ch.value == `\n` && stop_at_newline { break }
		if !vimmotion.unicode_whitespace(ch.value) { break }
		end = ch.offset + ch.len
		whitespace_included = true
	}
	if !whitespace_included {
		for index := snapshot.display.char_index(start) - 1; index >= 0; index-- {
			ch := snapshot.display.characters[index]
			if ch.value == `\n` && stop_at_newline { break }
			if !vimmotion.unicode_whitespace(ch.value) { break }
			start = ch.offset
		}
	}
	return display_range(snapshot, OffsetRange{start: start, end: end})
}
