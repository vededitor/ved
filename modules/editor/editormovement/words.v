// SPDX-License-Identifier: GPL-3.0-or-later
module editormovement

import modules.vim.vimmotion as unicode

enum WordBoundaryKind {
	previous_word
	previous_newline
	previous_subword
	next_word
	next_newline
	next_subword
	next_subword_newline
}

struct WordBoundary implements Owned, Drop {
	classifier       CharClassifier @[required]
	kind             WordBoundaryKind
	skip_punctuation bool
mut:
	first           bool = true
	on_starting_row bool = true
}

fn (mut value WordBoundary) drop() { value.classifier.drop() }

fn (mut value WordBoundary) matches(left rune, right rune) bool {
	match value.kind {
		.previous_word {
			if value.skip_punctuation && value.first && value.classifier.is_punctuation(right) && !value.classifier.is_punctuation(left) && left != `\n` {
				value.first = false
				return false
			}
			value.first = false
			return (value.classifier.kind(left) != value.classifier.kind(right) && !value.classifier.is_whitespace(right)) || left == `\n`
		}
		.previous_newline {
			return (value.classifier.kind(left) != value.classifier.kind(right) && !value.classifier.is_whitespace(right)) || left == `\n` || right == `\n`
		}
		.previous_subword {
			return is_subword_start(left, right, &value.classifier) || left == `\n` || right == `\n`
		}
		.next_word {
			if value.skip_punctuation && value.first && value.classifier.is_punctuation(left) && !value.classifier.is_punctuation(right) && right != `\n` {
				value.first = false
				return false
			}
			value.first = false
			return (value.classifier.kind(left) != value.classifier.kind(right) && !value.classifier.is_whitespace(left)) || right == `\n`
		}
		.next_newline {
			if left == `\n` { value.on_starting_row = false }
			return (value.classifier.kind(left) != value.classifier.kind(right) && ((value.on_starting_row && !unicode.unicode_whitespace(left)) || (!value.on_starting_row && !unicode.unicode_whitespace(right)))) || right == `\n`
		}
		.next_subword {
			return is_subword_end(left, right, &value.classifier) || left == `\n` || right == `\n`
		}
		.next_subword_newline {
			if left == `\n` { value.on_starting_row = false }
			return ((value.classifier.kind(left) != value.classifier.kind(right) || is_subword_boundary_end(left, right, &value.classifier)) && ((value.on_starting_row && !unicode.unicode_whitespace(left)) || (!value.on_starting_row && !unicode.unicode_whitespace(right)))) || right == `\n`
		}
	}
}

fn word_boundary(display &DisplaySnapshot, point DisplayPoint, kind WordBoundaryKind, skip bool) WordBoundary {
	raw := display.owner.get().api.to_point(point)
	return WordBoundary{ classifier: display.buffer.owner.get().api.char_classifier_at(raw), kind: kind, skip_punctuation: skip }
}

pub fn previous_word_start(display &DisplaySnapshot, point DisplayPoint, skip_punctuation bool) DisplayPoint {
	mut predicate := word_boundary(display, point, .previous_word, skip_punctuation)
	defer { predicate.drop() }
	return find_preceding_boundary_display_point(display, point, .multi_line, mut predicate)
}

pub fn previous_word_start_or_newline(display &DisplaySnapshot, point DisplayPoint) DisplayPoint {
	mut predicate := word_boundary(display, point, .previous_newline, false)
	defer { predicate.drop() }
	return find_preceding_boundary_display_point(display, point, .multi_line, mut predicate)
}

pub fn previous_subword_start(display &DisplaySnapshot, point DisplayPoint) DisplayPoint {
	mut predicate := word_boundary(display, point, .previous_subword, false)
	defer { predicate.drop() }
	return find_preceding_boundary_display_point(display, point, .multi_line, mut predicate)
}

pub fn previous_subword_start_or_newline(display &DisplaySnapshot, point DisplayPoint) DisplayPoint {
	mut predicate := word_boundary(display, point, .previous_subword, false)
	defer { predicate.drop() }
	return find_preceding_boundary_display_point(display, point, .multi_line, mut predicate)
}

pub fn is_subword_start(left rune, right rune, classifier &CharClassifier) bool {
	word_start := classifier.kind(left) != classifier.kind(right) && !unicode.unicode_whitespace(right)
	subword_start := (classifier.is_word(`-`) && left == `-` && right != `-`) || (left == `_` && right != `_`) || (left != `_` && right == `_`) || (unicode.unicode_lowercase(left) && unicode.unicode_uppercase(right))
	return word_start || subword_start
}

pub fn next_word_end(display &DisplaySnapshot, point DisplayPoint, skip_punctuation bool) DisplayPoint {
	mut predicate := word_boundary(display, point, .next_word, skip_punctuation)
	defer { predicate.drop() }
	return find_boundary(display, point, .multi_line, mut predicate)
}

pub fn next_word_end_or_newline(display &DisplaySnapshot, point DisplayPoint) DisplayPoint {
	mut predicate := word_boundary(display, point, .next_newline, false)
	defer { predicate.drop() }
	return find_boundary(display, point, .multi_line, mut predicate)
}

pub fn next_subword_end(display &DisplaySnapshot, point DisplayPoint) DisplayPoint {
	mut predicate := word_boundary(display, point, .next_subword, false)
	defer { predicate.drop() }
	return find_boundary(display, point, .multi_line, mut predicate)
}

pub fn next_subword_end_or_newline(display &DisplaySnapshot, point DisplayPoint) DisplayPoint {
	mut predicate := word_boundary(display, point, .next_subword_newline, false)
	defer { predicate.drop() }
	return find_boundary(display, point, .multi_line, mut predicate)
}

pub fn is_subword_end(left rune, right rune, classifier &CharClassifier) bool {
	return (classifier.kind(left) != classifier.kind(right) && !classifier.is_whitespace(left)) || is_subword_boundary_end(left, right, classifier)
}

pub fn is_subword_boundary_end(left rune, right rune, classifier &CharClassifier) bool {
	return (classifier.is_word(`-`) && left != `-` && right == `-`) || (left != `_` && right == `_`) || (left == `_` && right != `_`) || (unicode.unicode_lowercase(left) && unicode.unicode_uppercase(right))
}

pub fn adjust_greedy_deletion(display &DisplaySnapshot, from DisplayPoint, until DisplayPoint, ignore_brackets bool) DisplayPoint {
	if from == until { return until }
	backwards := point_greater(from, until)
	range := if backwards {
		ByteRange{display.to_offset(until, .left), display.to_offset(from, .right)}
	} else {
		ByteRange{display.to_offset(from, .left), display.to_offset(until, .right)}
	}
	mut trimmed := range
	if !ignore_brackets {
		brackets := display.buffer.owner.get().api.bracket_ranges(range)
		mut closest := ?u64(none)
		for pair in brackets {
			for offset in [pair.left.start, pair.left.end, pair.right.start, pair.right.end] {
				if range.start < offset && offset < range.end {
					if old := closest {
						if (backwards && offset > old) || (!backwards && offset < old) {
							closest = offset
						}
					} else {
						closest = offset
					}
				}
			}
		}
		if backwards {
			trimmed = ByteRange{closest or { range.start }, range.end}
		} else {
			trimmed = ByteRange{range.start, closest or { range.end }}
		}
	}
	mut chars := buffer_chars(&display.buffer, trimmed.start, false)
	mut sequences := []ByteRange{}
	mut current := trimmed.start
	mut length := u64(0)
	mut start := u64(0)
	for {
		item := chars.next() or { break }
		if item.range.start >= trimmed.end { break }
		if unicode.unicode_whitespace(item.ch) {
			if length == 0 { start = current }
			length++
		} else {
			if length >= 2 { sequences << ByteRange{start, current} }
			start = 0
			length = 0
		}
		current = item.range.end
	}
	if length >= 2 { sequences << ByteRange{start, current} }
	offset := if sequences.len > 0 {
		if backwards { sequences[sequences.len - 1].start } else { sequences[0].end }
	} else {
		if backwards { trimmed.start } else { trimmed.end }
	}
	return display.offset_to_display(offset)
}
