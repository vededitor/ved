// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

enum BoundaryKind {
	next_word_start
	next_word_end
	previous_word_start
	previous_word_end
	next_subword_start
	next_subword_end
	previous_subword_start
	previous_subword_end
	find_character
	sneak
}

// An owning closure is unnecessary for these synchronous FnMut predicates.
// The scanner borrows this stack state exclusively, exactly as Rust &mut FnMut.
struct Boundary {
	kind                BoundaryKind
	classifier          WordClassifier
	ignore_punctuation  bool
	allow_cross_newline bool = true
	first               rune
	second              rune
	smartcase           bool
mut:
	crossed_newline bool
	need_next_char  bool
	found           bool
}

fn (mut predicate Boundary) matches(unused_argument_0 &DisplaySnapshot, left rune, right rune) bool {
	return boundary_matches_impl(mut predicate, unused_argument_0, left, right)
}

fn boundary_matches_impl(mut predicate Boundary, _ &DisplaySnapshot, left rune, right rune) bool {
	left_kind := predicate.classifier.kind(left, predicate.ignore_punctuation)
	right_kind := predicate.classifier.kind(right, predicate.ignore_punctuation)
	at_newline := right == `\n`
	match predicate.kind {
		.next_word_start {
			found := (left_kind != right_kind && right_kind != .whitespace) || (at_newline && predicate.crossed_newline) || (at_newline && left == `\n`)
			predicate.crossed_newline = predicate.crossed_newline || at_newline
			return found
		}
		.next_word_end, .next_subword_end {
			if !predicate.allow_cross_newline && at_newline {
				predicate.need_next_char = true
				return true
			}
			if predicate.kind == .next_word_end {
				return left_kind != right_kind && left_kind != .whitespace
			}
			stopping := '.$="\'{}[]()<>'.contains(left.str())
			word_end := left_kind != right_kind && (!ascii_punctuation(left) || stopping)
			return !unicode_whitespace(left) && (word_end || is_subword_end(left, right, '$_-'))
		}
		.previous_word_start {
			return (left_kind != right_kind && !unicode_whitespace(right)) || left == `\n`
		}
		.previous_word_end {
			return ((left_kind == .punctuation || left_kind == .word) && left_kind != right_kind)
				|| (left_kind == .whitespace && right_kind == .whitespace && left == `\n` && right == `\n`)
		}
		.next_subword_start, .previous_subword_start {
			stops := if predicate.kind == .next_subword_start {
				'$="\'{}[]()<>'
			} else {
				'.$="\'{}[]()<>'
			}
			word_start := left_kind != right_kind && (!ascii_punctuation(right) || stops.contains(right.str()))
			found := (!unicode_whitespace(right) && (word_start || is_subword_start(left, right, '.$_-')))
				|| (at_newline && predicate.crossed_newline) || (at_newline && left == `\n`)
			predicate.crossed_newline = predicate.crossed_newline || at_newline
			return found
		}
		.previous_subword_end {
			if is_subword_end(left, right, '$_-') { return true }
			return (left_kind == .word && (right_kind == .whitespace || right_kind == .punctuation))
				|| (left_kind == .punctuation && '.$;="\'{}[]()<>'.contains(left.str()))
				|| (left_kind == .whitespace && right_kind == .whitespace && left == `\n` && right == `\n`)
		}
		.find_character {
			predicate.found = is_character_match(predicate.first, right, predicate.smartcase)
			return predicate.found
		}
		.sneak {
			predicate.found = is_character_match(predicate.first, left, predicate.smartcase) && is_character_match(predicate.second, right, predicate.smartcase)
			return predicate.found
		}
	}
}

// Concrete adapter for editor::movement::find_boundary_point. Buffer scalar
// iteration skips inlay text; native projection/clipping is still honored.
fn following_boundary(snapshot &DisplaySnapshot, from Point, mode FindRange, exclusive bool, mut predicate Boundary) Point {
	mut offset := snapshot.to_offset(from, .right)
	mut previous_offset := offset
	mut previous := rune(0)
	mut has_previous := false
	start := snapshot.char_index(offset)
	for index := start; index < snapshot.characters.len; index++ {
		character := snapshot.characters[index]
		if mode == .single_line && character.value == `\n` { break }
		if has_previous && predicate.matches(snapshot, previous, character.value) {
			if exclusive { return snapshot.clip(snapshot.from_offset(previous_offset), .right) }
			break
		}
		previous_offset = offset
		offset += character.len
		previous = character.value
		has_previous = true
	}
	return snapshot.clip(snapshot.from_offset(offset), .right)
}

fn preceding_boundary_offset(snapshot &DisplaySnapshot, start int, mode FindRange, mut predicate Boundary) int {
	mut offset := start
	mut index := snapshot.char_index(offset) - 1
	mut previous := rune(0)
	mut has_previous := false
	for index >= 0 {
		character := snapshot.characters[index]
		if mode == .single_line && character.value == `\n` { break }
		if has_previous && predicate.matches(snapshot, character.value, previous) { break }
		offset -= character.len
		previous = character.value
		has_previous = true
		index--
	}
	return offset
}

fn preceding_boundary(snapshot &DisplaySnapshot, from Point, mode FindRange, mut predicate Boundary) Point {
	return snapshot.clip(snapshot.from_offset(preceding_boundary_offset(snapshot, snapshot.to_offset(from, .left), mode, mut predicate)), .left)
}

pub fn next_word_start(snapshot &DisplaySnapshot, from Point, ignore_punctuation bool, times int) Point {
	mut point := from
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: .next_word_start, classifier: classifier_at(snapshot, from), ignore_punctuation: ignore_punctuation }
		new_point := following_boundary(snapshot, point, .multi_line, false, mut predicate)
		if new_point == point { break }
		point = new_point
	}
	return point
}

fn next_end_impl(snapshot &DisplaySnapshot, from Point, times int, allow_cross_newline bool, always_advance bool, kind BoundaryKind, ignore_punctuation bool) Point {
	mut point := from
	for _ in 0 .. times {
		mut candidate := if always_advance {
			next_char(snapshot, point, allow_cross_newline)
		} else {
			point
		}
		mut predicate := Boundary{ kind: kind, classifier: classifier_at(snapshot, from), ignore_punctuation: ignore_punctuation, allow_cross_newline: allow_cross_newline }
		candidate = following_boundary(snapshot, candidate, .multi_line, true, mut predicate)
		if predicate.need_next_char { candidate = next_char(snapshot, candidate, true) }
		candidate = snapshot.clip(candidate, .left)
		if candidate == point { break }
		point = candidate
	}
	return point
}

pub fn next_word_end(snapshot &DisplaySnapshot, point Point, ignore_punctuation bool, times int, allow_cross_newline bool, always_advance bool) Point {
	return next_end_impl(snapshot, point, times, allow_cross_newline, always_advance, .next_word_end, ignore_punctuation)
}

pub fn next_subword_end(snapshot &DisplaySnapshot, point Point, ignore_punctuation bool, times int, allow_cross_newline bool) Point {
	return next_end_impl(snapshot, point, times, allow_cross_newline, true, .next_subword_end, ignore_punctuation)
}

pub fn previous_word_start(snapshot &DisplaySnapshot, from Point, ignore_punctuation bool, times int) Point {
	mut point := from
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: .previous_word_start, classifier: classifier_at(snapshot, from), ignore_punctuation: ignore_punctuation }
		candidate := preceding_boundary(snapshot, point, .multi_line, mut predicate)
		if candidate == point { break }
		point = candidate
	}
	return point
}

fn previous_end_impl(snapshot &DisplaySnapshot, from Point, ignore_punctuation bool, times int, kind BoundaryKind) Point {
	point := snapshot.to_buffer(from)
	mut offset := snapshot.raw_offset(point)
	if point.column < snapshot.raw_line_len(point.row) {
		index := snapshot.char_index(offset)
		if index < snapshot.characters.len { offset += snapshot.characters[index].len }
	}
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: kind, classifier: classifier_at(snapshot, from), ignore_punctuation: ignore_punctuation }
		candidate := preceding_boundary_offset(snapshot, offset, .multi_line, mut predicate)
		if candidate == offset { break }
		offset = candidate
	}
	return saturating_left(snapshot, snapshot.from_offset(offset))
}

pub fn previous_word_end(snapshot &DisplaySnapshot, point Point, ignore_punctuation bool, times int) Point {
	return previous_end_impl(snapshot, point, ignore_punctuation, times, .previous_word_end)
}

// Separator transitions and Unicode Lowercase -> Uppercase are independent of
// the language's word classifier, just as in the original predicates.
pub fn is_subword_start(left rune, right rune, separators string) bool {
	return (separators.contains(left.str()) && !separators.contains(right.str())) || (unicode_lowercase(left) && unicode_uppercase(right))
}

pub fn is_subword_end(left rune, right rune, separators string) bool {
	return (!separators.contains(left.str()) && separators.contains(right.str())) || (unicode_lowercase(left) && unicode_uppercase(right))
}

pub fn next_subword_start(snapshot &DisplaySnapshot, from Point, ignore_punctuation bool, times int) Point {
	mut point := from
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: .next_subword_start, classifier: classifier_at(snapshot, from), ignore_punctuation: ignore_punctuation }
		candidate := following_boundary(snapshot, point, .multi_line, false, mut predicate)
		if candidate == point { break }
		point = candidate
	}
	return point
}

pub fn previous_subword_start(snapshot &DisplaySnapshot, from Point, ignore_punctuation bool, times int) Point {
	mut point := from
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: .previous_subword_start, classifier: classifier_at(snapshot, from), ignore_punctuation: ignore_punctuation }
		candidate := preceding_boundary(snapshot, point, .multi_line, mut predicate)
		if candidate == point { break }
		point = candidate
	}
	return point
}

pub fn previous_subword_end(snapshot &DisplaySnapshot, point Point, ignore_punctuation bool, times int) Point {
	return previous_end_impl(snapshot, point, ignore_punctuation, times, .previous_subword_end)
}

pub fn find_forward(snapshot &DisplaySnapshot, from Point, before bool, target rune, times int, mode FindRange, smartcase bool) ?Point {
	mut to := from
	mut found := false
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: .find_character, first: target, smartcase: smartcase }
		candidate := following_boundary(snapshot, to, mode, false, mut predicate)
		found = predicate.found
		if to == candidate { break }
		to = candidate
	}
	if !found { return none }
	if before && to.column > 0 {
		to.column--
		return snapshot.clip(to, .left)
	} else if before && to.row > 0 {
		to.row--
		to.column = snapshot.line_len(to.row)
		return snapshot.clip(to, .left)
	}
	return to
}

pub fn find_backward(snapshot &DisplaySnapshot, from Point, after bool, target rune, times int, mode FindRange, smartcase bool) Point {
	mut to := from
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: .find_character, first: target, smartcase: smartcase }
		candidate := preceding_boundary(snapshot, to, mode, mut predicate)
		if candidate == to { break }
		to = candidate
	}
	if next := snapshot.char_at(snapshot.to_offset(to, .left)) {
		if is_character_match(target, next, smartcase) {
			if after {
				to.column++
				return snapshot.clip(to, .right)
			}
			return to
		}
	}
	return from
}

// Smart case intentionally uses ASCII lowercasing of the candidate, matching
// Rust to_ascii_lowercase. Unicode Uppercase still decides whether to fold.
pub fn is_character_match(target rune, other rune, smartcase bool) bool {
	if !smartcase || unicode_uppercase(target) { return target == other }
	lower := if other >= `A` && other <= `Z` { other + 32 } else { other }
	return target == lower
}

pub fn sneak(snapshot &DisplaySnapshot, from Point, first rune, second rune, times int, smartcase bool) ?Point {
	mut to := from
	mut found := false
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: .sneak, first: first, second: second, smartcase: smartcase }
		candidate := following_boundary(snapshot, movement_right(snapshot, to), .multi_line, false, mut predicate)
		found = predicate.found
		if to == candidate { break }
		to = candidate
	}
	if found { return movement_left(snapshot, to) }
	return none
}

pub fn sneak_backward(snapshot &DisplaySnapshot, from Point, first rune, second rune, times int, smartcase bool) ?Point {
	mut to := from
	mut found := false
	for _ in 0 .. times {
		mut predicate := Boundary{ kind: .sneak, first: first, second: second, smartcase: smartcase }
		candidate := preceding_boundary(snapshot, to, .multi_line, mut predicate)
		found = predicate.found
		if to == candidate { break }
		to = candidate
	}
	if found { return movement_left(snapshot, to) }
	return none
}
