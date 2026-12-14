// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelix

import modules.vim.vimmotion as motion

pub enum BoundaryKind {
	right
	left
	subword_start
	subword_end
}

// Rust's returned FnMut captures only two Copy booleans. This value is its
// explicit synchronous environment; classifiers remain borrowed per scan.
pub struct Boundary {
pub:
	kind               BoundaryKind
	ignore_punctuation bool
	reversed           bool
}

pub fn is_boundary_right(ignore_punctuation bool) Boundary {
	return Boundary{ kind: .right, ignore_punctuation: ignore_punctuation }
}

pub fn is_boundary_left(ignore_punctuation bool) Boundary {
	return Boundary{ kind: .left, ignore_punctuation: ignore_punctuation }
}

pub fn subword_boundary_start(ignore_punctuation bool, reversed bool) Boundary {
	return Boundary{ kind: .subword_start, ignore_punctuation: ignore_punctuation, reversed: reversed }
}

pub fn subword_boundary_end(ignore_punctuation bool, reversed bool) Boundary {
	return Boundary{ kind: .subword_end, ignore_punctuation: ignore_punctuation, reversed: reversed }
}

fn character_kind(classifier &motion.WordClassifier, character rune, ignore_punctuation bool) motion.CharKind {
	if motion.unicode_whitespace(character) { return .whitespace }
	if ignore_punctuation || motion.rust_is_alphanumeric(character) || classifier.word_characters.contains(character.str()) {
		return .word
	}
	return .punctuation
}

pub fn boundary_matches(boundary Boundary, left rune, right rune, classifier &motion.WordClassifier) bool {
	left_kind := character_kind(classifier, left, boundary.ignore_punctuation)
	right_kind := character_kind(classifier, right, boundary.ignore_punctuation)
	at_newline := (left == `\n`) != (right == `\n`)
	if boundary.kind == .right {
		return (left_kind != right_kind && right_kind != .whitespace) || at_newline
	}
	if boundary.kind == .left {
		return (left_kind != right_kind && left_kind != .whitespace) || at_newline
	}
	// Reversed scans yield the two characters in reverse text order. Flip the
	// camelCase check while retaining each start/end whitespace predicate.
	left_separator := left in [`_`, `$`, `=`]
	right_separator := right in [`_`, `$`, `=`]
	camel := if boundary.reversed {
		motion.unicode_lowercase(right) && motion.unicode_uppercase(left)
	} else {
		motion.unicode_lowercase(left) && motion.unicode_uppercase(right)
	}
	if boundary.kind == .subword_start {
		word := left_kind != right_kind && right_kind != .whitespace
		subword := (left_separator && !right_separator) || camel
		return word || (subword && !motion.unicode_whitespace(right)) || at_newline
	}
	word := left_kind != right_kind && left_kind != .whitespace
	subword := (!left_separator && right_separator) || camel
	return word || (subword && !motion.unicode_whitespace(left)) || at_newline
}

fn movement_left(snapshot &motion.DisplaySnapshot, from motion.Point) motion.Point {
	return motion.wrapping_left(snapshot, from, 1)
}

fn movement_right(snapshot &motion.DisplaySnapshot, from motion.Point) motion.Point {
	mut point := from
	if point.column < snapshot.line_len(point.row) {
		point.column++
	} else if point.row < snapshot.max_point().row {
		point.row++
		point.column = 0
	}
	return snapshot.clip(point, .right)
}

fn saturating_left(snapshot &motion.DisplaySnapshot, from motion.Point) motion.Point {
	return motion.left(snapshot, from, 1)
}

fn saturating_right(snapshot &motion.DisplaySnapshot, from motion.Point) motion.Point {
	return snapshot.clip(motion.Point{ row: from.row, column: from.column + 1 }, .right)
}

// These two small scanner adapters preserve editor/movement.rs's newline
// skipping, trail-update and argument-order rules. They use the shared UTF-8
// scalar index rather than byte-wise or ASCII boundary approximations.
struct BoundaryTrail {
	tail ?motion.Point
	head motion.Point
}

fn following_trail(snapshot &motion.DisplaySnapshot, head motion.Point, boundary Boundary, classifier &motion.WordClassifier) BoundaryTrail {
	mut offset := snapshot.to_offset(head, .right)
	mut index := snapshot.char_index(offset)
	mut previous := rune(0)
	mut has_previous := index > 0
	if has_previous { previous = snapshot.characters[index - 1].value }
	mut trail := ?int(none)
	for index < snapshot.characters.len && snapshot.characters[index].value == `\n` {
		previous = snapshot.characters[index].value
		has_previous = true
		offset += snapshot.characters[index].len
		trail = offset
		index++
	}
	start := offset
	for index < snapshot.characters.len {
		character := snapshot.characters[index]
		if has_previous && boundary_matches(boundary, previous, character.value, classifier) {
			if start == offset { trail = offset } else { break }
		}
		offset += character.len
		previous = character.value
		has_previous = true
		index++
	}
	return BoundaryTrail{
		tail: if value := trail {
			?motion.Point(snapshot.clip(snapshot.from_offset(value), .right))
		} else {
			none
		}
		head: snapshot.clip(snapshot.from_offset(offset), .right)
	}
}

fn preceding_trail(snapshot &motion.DisplaySnapshot, head motion.Point, boundary Boundary, classifier &motion.WordClassifier) BoundaryTrail {
	mut offset := snapshot.to_offset(head, .left)
	mut index := snapshot.char_index(offset) - 1
	mut previous := rune(0)
	mut has_previous := index + 1 < snapshot.characters.len
	if has_previous { previous = snapshot.characters[index + 1].value }
	mut trail := ?int(none)
	for index >= 0 && snapshot.characters[index].value == `\n` {
		previous = snapshot.characters[index].value
		has_previous = true
		offset -= snapshot.characters[index].len
		trail = offset
		index--
	}
	start := offset
	for index >= 0 {
		character := snapshot.characters[index]
		if has_previous && boundary_matches(boundary, previous, character.value, classifier) {
			if start == offset { trail = offset } else { break }
		}
		offset -= character.len
		previous = character.value
		has_previous = true
		index--
	}
	return BoundaryTrail{
		tail: if value := trail {
			?motion.Point(snapshot.clip(snapshot.from_offset(value), .left))
		} else {
			none
		}
		head: snapshot.clip(snapshot.from_offset(offset), .left)
	}
}

enum CursorChangeKind {
	forward_range
	backward_range
	find_forward
	find_backward
}

struct CursorChange implements Owned {
	kind     CursorChangeKind
	boundary Boundary
	movement motion.Motion
	times    ?int
}

struct HeadTail {
	head motion.Point
	tail motion.Point
}

fn helix_new_selections(mut vim Vim, change CursorChange) {
	if !vim.editor.available { return }
	mut result := []Selection{cap: vim.editor.selections.len}
	for original in vim.editor.selections {
		mut selection := original
		cursor := cursor_start(&vim.editor.snapshot, &selection)
		if range := changed_cursor(&change, &vim.editor.snapshot, cursor) {
			set_head_tail(mut selection, range.head, range.tail, motion.SelectionGoal{})
		}
		result << selection
	}
	replace_selections(mut vim.editor, result, false)
}

fn changed_cursor(change &CursorChange, snapshot &motion.DisplaySnapshot, cursor motion.Point) ?HeadTail {
	if change.kind == .forward_range {
		return forward_range(snapshot, cursor, change.times, change.boundary)
	}
	if change.kind == .backward_range {
		return backward_range(snapshot, cursor, change.times, change.boundary)
	}
	mut boundary := cursor
	for _ in 0 .. count_or_one(change.times) {
		if change.kind == .find_forward {
			boundary = find_character_boundary(snapshot, movement_right(snapshot, boundary), &change.movement, true)
		} else {
			boundary = find_character_boundary(snapshot, boundary, &change.movement, false)
		}
	}
	return HeadTail{
		head: boundary
		tail: if change.kind == .find_backward {
			movement_right(snapshot, cursor)
		} else {
			cursor
		}
	}
}

fn forward_range(snapshot &motion.DisplaySnapshot, cursor motion.Point, times ?int, boundary Boundary) ?HeadTail {
	mut head := movement_right(snapshot, cursor)
	mut tail := cursor
	classifier := motion.classifier_at(snapshot, head)
	if head == snapshot.max_point() { return none }
	for _ in 0 .. count_or_one(times) {
		result := following_trail(snapshot, head, boundary, &classifier)
		if result.head == head && (result.tail or { result.head }) == tail { break }
		head = result.head
		if next_tail := result.tail { tail = next_tail }
	}
	return HeadTail{ head: head, tail: tail }
}

fn backward_range(snapshot &motion.DisplaySnapshot, cursor motion.Point, times ?int, boundary Boundary) ?HeadTail {
	mut head := cursor
	// The backward scan begins at the left side of the one-character cursor;
	// its tail must be one character to the right to include that character.
	mut tail := movement_right(snapshot, cursor)
	classifier := motion.classifier_at(snapshot, head)
	if head == motion.Point{} { return none }
	for _ in 0 .. count_or_one(times) {
		result := preceding_trail(snapshot, head, boundary, &classifier)
		if result.head == head && (result.tail or { result.head }) == tail { break }
		head = result.head
		if next_tail := result.tail { tail = next_tail }
	}
	return HeadTail{ head: head, tail: tail }
}

fn helix_find_range_forward(mut vim Vim, times ?int, boundary Boundary) {
	helix_new_selections(mut vim, CursorChange{ kind: .forward_range, boundary: boundary, times: times })
}

fn helix_find_range_backward(mut vim Vim, times ?int, boundary Boundary) {
	helix_new_selections(mut vim, CursorChange{ kind: .backward_range, boundary: boundary, times: times })
}

fn find_character_boundary(snapshot &motion.DisplaySnapshot, from motion.Point, movement &motion.Motion, forward bool) motion.Point {
	mut offset := snapshot.to_offset(from, if forward {
		motion.Bias.right
	} else {
		motion.Bias.left
	})
	mut index := snapshot.char_index(offset)
	if !forward { index-- }
	mut previous := rune(0)
	mut has_previous := false
	for index >= 0 && index < snapshot.characters.len {
		character := snapshot.characters[index]
		if movement.find_range == .single_line && character.value == `\n` { break }
		if has_previous {
			left := if forward { previous } else { character.value }
			right := if forward { character.value } else { previous }
			current := if forward {
				if movement.before { right } else { left }
			} else {
				if movement.after { left } else { right }
			}
			if motion.is_character_match(movement.character, current, movement.smartcase) { break }
		}
		offset += if forward { character.len } else { -character.len }
		previous = character.value
		has_previous = true
		index += if forward { 1 } else { -1 }
	}
	return snapshot.clip(snapshot.from_offset(offset), if forward {
		motion.Bias.right
	} else {
		motion.Bias.left
	})
}

// gg uses a one-based buffer line count and always column zero; ge ignores it.
pub fn start_of_document(snapshot &motion.DisplaySnapshot, times ?int) motion.Point {
	row := if count := times {
		int_min(int_max(count - 1, 0), snapshot.raw_max_point().row)
	} else {
		0
	}
	return snapshot.from_buffer(motion.Point{ row: row })
}

pub fn end_of_document(snapshot &motion.DisplaySnapshot) motion.Point {
	return snapshot.from_buffer(motion.Point{ row: snapshot.raw_max_point().row })
}

pub fn helix_normal_motion(mut vim Vim, movement motion.Motion, times ?int) {
	helix_move_cursor(mut vim, movement, times)
}

pub fn helix_move_and_collapse(mut vim Vim, movement motion.Motion, times ?int) {
	if !vim.editor.available { return }
	mut result := []Selection{cap: vim.editor.selections.len}
	for original in vim.editor.selections {
		mut selection := original
		cursor := cursor_start(&vim.editor.snapshot, &selection)
		next := movement.move_point(&vim.editor.snapshot, cursor, selection.goal, times, &vim.editor.layout) or { motion.MoveResult{ point: cursor, goal: selection.goal } }
		collapse_to(mut selection, next.point, next.goal)
		result << selection
	}
	replace_selections(mut vim.editor, result, false)
}

pub fn helix_move_cursor(mut vim Vim, movement motion.Motion, times ?int) {
	match movement.kind {
		.next_word_start {
			helix_find_range_forward(mut vim, times, is_boundary_right(movement.ignore_punctuation))
		}
		.next_word_end {
			helix_find_range_forward(mut vim, times, is_boundary_left(movement.ignore_punctuation))
		}
		.previous_word_start {
			helix_find_range_backward(mut vim, times, is_boundary_left(movement.ignore_punctuation))
		}
		.previous_word_end {
			helix_find_range_backward(mut vim, times, is_boundary_right(movement.ignore_punctuation))
		}
		// The same four subword commands as Helix itself, with reversed predicates
		// for previous-word scans rather than Vim's distinct subword semantics.
		.next_subword_start {
			helix_find_range_forward(mut vim, times, subword_boundary_start(movement.ignore_punctuation, false))
		}
		.next_subword_end {
			helix_find_range_forward(mut vim, times, subword_boundary_end(movement.ignore_punctuation, false))
		}
		.previous_subword_start {
			helix_find_range_backward(mut vim, times, subword_boundary_end(movement.ignore_punctuation, true))
		}
		.previous_subword_end {
			helix_find_range_backward(mut vim, times, subword_boundary_start(movement.ignore_punctuation, true))
		}
		.start_of_document, .end_of_document, .end_of_line {
			collapse_special_motion(mut vim, &movement, times)
		}
		.find_forward {
			helix_new_selections(mut vim, CursorChange{ kind: .find_forward, movement: movement, times: times })
		}
		.find_backward {
			helix_new_selections(mut vim, CursorChange{ kind: .find_backward, movement: movement, times: times })
		}
		else { helix_move_and_collapse(mut vim, movement, times) }
	}
}

fn collapse_special_motion(mut vim Vim, movement &motion.Motion, times ?int) {
	if !vim.editor.available { return }
	mut result := []Selection{cap: vim.editor.selections.len}
	for original in vim.editor.selections {
		mut selection := original
		mut point := start_of_document(&vim.editor.snapshot, times)
		if movement.kind == .end_of_document { point = end_of_document(&vim.editor.snapshot) }
		if movement.kind == .end_of_line {
			cursor := cursor_start(&vim.editor.snapshot, &selection)
			next := movement.move_point(&vim.editor.snapshot, cursor, selection.goal, times, &vim.editor.layout) or { motion.MoveResult{ point: cursor, goal: selection.goal } }
			// Helix's end-of-line cursor sits ON the last character.
			point = saturating_left(&vim.editor.snapshot, next.point)
		}
		collapse_to(mut selection, point, motion.SelectionGoal{})
		result << selection
	}
	replace_selections(mut vim.editor, result, false)
}

pub fn helix_select_motion(mut vim Vim, movement motion.Motion, times ?int) {
	if !vim.editor.available { return }
	if movement.kind == .zed_search_result {
		replace_selection_ranges(mut vim.editor, selections_from_anchors(&vim.editor.snapshot, &movement.new_selections), false)
		return
	}
	mut result := []Selection{cap: vim.editor.selections.len}
	for original in vim.editor.selections {
		mut selection := original
		was_reversed := selection.reversed
		// Forward visual mode places the current character just before the end.
		current_head := cursor_start(&vim.editor.snapshot, &selection)
		next := select_motion_head(&movement, &vim.editor.snapshot, current_head, selection.goal, times, &vim.editor.layout)
		set_head(mut selection, next.point, next.goal)
		// Include the current character and keep the anchor character selected
		// when the direction crosses the original anchor.
		if !selection.reversed {
			selection.end = movement_right(&vim.editor.snapshot, selection.end)
		}
		if was_reversed && !selection.reversed {
			selection.start = movement_left(&vim.editor.snapshot, selection.start)
		} else if !was_reversed && selection.reversed {
			selection.end = movement_right(&vim.editor.snapshot, selection.end)
		}
		result << selection
	}
	replace_selections(mut vim.editor, result, false)
}

fn select_motion_head(movement &motion.Motion, snapshot &motion.DisplaySnapshot, current motion.Point, goal motion.SelectionGoal, times ?int, layout &motion.TextLayoutDetails) motion.MoveResult {
	if movement.kind == .start_of_document {
		return motion.MoveResult{ point: start_of_document(snapshot, times) }
	}
	if movement.kind == .end_of_document {
		return motion.MoveResult{ point: end_of_document(snapshot) }
	}
	if movement.kind == .next_word_start {
		return select_next_word_start(snapshot, current, times, movement.ignore_punctuation)
	}
	next := movement.move_point(snapshot, current, goal, times, layout) or { motion.MoveResult{ point: current, goal: goal } }
	// Adjust EndOfLine left before the common right expansion, to include the
	// final character without spilling into the newline.
	if movement.kind == .end_of_line {
		return motion.MoveResult{ point: saturating_left(snapshot, next.point), goal: next.goal }
	}
	return next
}

fn select_next_word_start(snapshot &motion.DisplaySnapshot, current motion.Point, times ?int, ignore_punctuation bool) motion.MoveResult {
	// Unlike Vim w, Helix w selects through the character before the next word.
	mut head := movement_right(snapshot, current)
	classifier := motion.classifier_at(snapshot, head)
	for _ in 0 .. count_or_one(times) {
		head = following_trail(snapshot, head, is_boundary_right(ignore_punctuation), &classifier).head
	}
	return motion.MoveResult{ point: movement_left(snapshot, head) }
}
