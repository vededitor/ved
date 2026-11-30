// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

import math

pub fn (motion &Motion) default_kind() MotionKind {
	return motion_default_kind_impl(motion)
}

fn motion_default_kind_impl(motion &Motion) MotionKind {
	if motion.kind in [.repeat_find, .repeat_find_reversed] {
		if motion.last_find.len == 1 { return motion.last_find[0].default_kind() }
		return .exclusive
	}
	if motion.kind == .jump { return if motion.line { .linewise } else { .exclusive } }
	if motion.kind in [.down, .up, .start_of_document, .end_of_document, .current_line,
		.next_line_start, .previous_line_start, .start_of_line_downward, .window_top, .window_middle,
		.window_bottom, .next_section_start, .next_section_end, .previous_section_start,
		.previous_section_end, .next_method_start, .next_method_end, .previous_method_start,
		.previous_method_end, .next_comment, .previous_comment, .previous_lesser_indent,
		.previous_greater_indent, .previous_same_indent, .next_lesser_indent, .next_greater_indent,
		.next_same_indent, .go_to_percentage] {
		return .linewise
	}
	if motion.kind in [.end_of_line, .end_of_line_downward, .matching, .find_forward, .next_word_end,
		.previous_word_end, .next_subword_end, .previous_subword_end] {
		return .inclusive
	}
	return .exclusive
}

pub fn (motion &Motion) skip_exclusive_special_case() bool {
	return motion_skip_exclusive_special_case_impl(motion)
}

fn motion_skip_exclusive_special_case_impl(motion &Motion) bool {
	return motion.kind in [.wrapping_left, .wrapping_right]
}

pub fn (motion &Motion) push_to_jump_list() bool {
	return motion_push_to_jump_list_impl(motion)
}

fn motion_push_to_jump_list_impl(motion &Motion) bool {
	return motion.kind !in [.current_line, .down, .end_of_line, .end_of_line_downward, .find_backward,
		.find_forward, .first_non_whitespace, .go_to_column, .left, .middle_of_line, .next_line_start,
		.next_subword_end, .next_subword_start, .next_word_end, .next_word_start, .previous_line_start,
		.previous_subword_end, .previous_subword_start, .previous_word_end, .previous_word_start,
		.repeat_find, .repeat_find_reversed, .right, .start_of_line, .start_of_line_downward, .up,
		.wrapping_left, .wrapping_right]
}

pub fn (motion &Motion) infallible() bool {
	return motion_infallible_impl(motion)
}

fn motion_infallible_impl(motion &Motion) bool {
	return motion.kind in [.start_of_document, .end_of_document, .current_line, .end_of_line]
}

fn (motion &Motion) repeat_point(snapshot &DisplaySnapshot, point Point, times int) ?MoveResult {
	return motion_repeat_point_impl(motion, snapshot, point, times)
}

fn motion_repeat_point_impl(motion &Motion, snapshot &DisplaySnapshot, point Point, times int) ?MoveResult {
	if motion.last_find.len != 1 { return none }
	last := &motion.last_find[0]
	reversed := motion.kind == .repeat_find_reversed
	if (last.kind == .find_forward && reversed) || (last.kind == .find_backward && !reversed) {
		after := if last.kind == .find_forward { last.before } else { last.after }
		mut candidate := find_backward(snapshot, point, after, last.character, times, last.find_range, last.smartcase)
		if candidate == point {
			candidate = find_backward(snapshot, point, after, last.character, times + 1, last.find_range, last.smartcase)
		}
		if candidate == point { return none }
		return MoveResult{ point: candidate }
	}
	if (last.kind == .find_forward && !reversed) || (last.kind == .find_backward && reversed) {
		before := if last.kind == .find_forward { last.before } else { last.after }
		mut candidate := find_forward(snapshot, point, before, last.character, times, last.find_range, last.smartcase) or { return none }
		if candidate == point {
			candidate = find_forward(snapshot, point, before, last.character, times + 1, last.find_range, last.smartcase) or { return none }
		}
		return MoveResult{ point: candidate }
	}
	if last.kind in [.sneak, .sneak_backward] {
		backward := (last.kind == .sneak && reversed) || (last.kind == .sneak_backward && !reversed)
		mut candidate := if backward {
			sneak_backward(snapshot, point, last.first_char, last.second_char, times, last.smartcase) or { return none }
		} else {
			sneak(snapshot, point, last.first_char, last.second_char, times, last.smartcase) or { return none }
		}
		if candidate == point {
			candidate = if backward {
				sneak_backward(snapshot, point, last.first_char, last.second_char, times + 1, last.smartcase) or { return none }
			} else {
				sneak(snapshot, point, last.first_char, last.second_char, times + 1, last.smartcase) or { return none }
			}
		}
		return MoveResult{ point: candidate }
	}
	return none
}

pub fn (motion &Motion) move_point(snapshot &DisplaySnapshot, point Point, goal SelectionGoal, maybe_times ?int, layout &TextLayoutDetails) ?MoveResult {
	return motion_move_point_impl(motion, snapshot, point, goal, maybe_times, layout)
}

fn motion_move_point_impl(motion &Motion, snapshot &DisplaySnapshot, point Point, goal SelectionGoal, maybe_times ?int, layout &TextLayoutDetails) ?MoveResult {
	times := maybe_times or { 1 }
	mut result := MoveResult{}
	match motion.kind {
		.left { result = MoveResult{ point: left(snapshot, point, times) } }
		.wrapping_left { result = MoveResult{ point: wrapping_left(snapshot, point, times) } }
		.right { result = MoveResult{ point: right(snapshot, point, times) } }
		.wrapping_right { result = MoveResult{ point: wrapping_right(snapshot, point, times) } }
		.down {
			result = if motion.display_lines {
				down_display(snapshot, point, goal, times, layout)
			} else {
				up_down_buffer_rows(snapshot, point, goal, times, layout)
			}
		}
		.up {
			result = if motion.display_lines {
				up_display(snapshot, point, goal, times, layout)
			} else {
				up_down_buffer_rows(snapshot, point, goal, -times, layout)
			}
		}
		.next_word_start {
			result = MoveResult{ point: next_word_start(snapshot, point, motion.ignore_punctuation, times) }
		}
		.next_word_end {
			result = MoveResult{ point: next_word_end(snapshot, point, motion.ignore_punctuation, times, true, true) }
		}
		.previous_word_start {
			result = MoveResult{ point: previous_word_start(snapshot, point, motion.ignore_punctuation, times) }
		}
		.previous_word_end {
			result = MoveResult{ point: previous_word_end(snapshot, point, motion.ignore_punctuation, times) }
		}
		.next_subword_start {
			result = MoveResult{ point: next_subword_start(snapshot, point, motion.ignore_punctuation, times) }
		}
		.next_subword_end {
			result = MoveResult{ point: next_subword_end(snapshot, point, motion.ignore_punctuation, times, true) }
		}
		.previous_subword_start {
			result = MoveResult{ point: previous_subword_start(snapshot, point, motion.ignore_punctuation, times) }
		}
		.previous_subword_end {
			result = MoveResult{ point: previous_subword_end(snapshot, point, motion.ignore_punctuation, times) }
		}
		.first_non_whitespace {
			result = MoveResult{ point: first_non_whitespace(snapshot, motion.display_lines, point) }
		}
		.start_of_line {
			result = MoveResult{ point: start_of_line(snapshot, motion.display_lines, point) }
		}
		.middle_of_line {
			result = MoveResult{ point: middle_of_line(snapshot, motion.display_lines, point, maybe_times) }
		}
		.end_of_line {
			result = MoveResult{ point: end_of_line(snapshot, motion.display_lines, point, times), goal: SelectionGoal{ kind: .horizontal_position, x: math.inf(1) } }
		}
		.sentence_backward {
			result = MoveResult{ point: sentence_backwards(snapshot, point, times) }
		}
		.sentence_forward {
			result = MoveResult{ point: sentence_forwards(snapshot, point, times) }
		}
		.start_of_paragraph {
			result = MoveResult{ point: start_of_paragraph(snapshot, point, times) }
		}
		.end_of_paragraph {
			result = MoveResult{ point: snapshot.clip_at_line_end(end_of_paragraph(snapshot, point, times)) }
		}
		.current_line { result = MoveResult{ point: next_line_end(snapshot, point, times) } }
		.start_of_document {
			result = MoveResult{ point: start_of_document(snapshot, point, maybe_times) }
		}
		.end_of_document {
			result = MoveResult{ point: end_of_document(snapshot, point, maybe_times) }
		}
		.matching { result = MoveResult{ point: matching(snapshot, point, motion.match_quotes) } }
		.go_to_percentage { result = MoveResult{ point: go_to_percentage(snapshot, point, times) } }
		.unmatched_forward {
			result = MoveResult{ point: unmatched_forward(snapshot, point, motion.character, times) }
		}
		.unmatched_backward {
			result = MoveResult{ point: unmatched_backward(snapshot, point, motion.character, times) }
		}
		.find_forward {
			destination := find_forward(snapshot, point, motion.before, motion.character, times, motion.find_range, motion.smartcase) or { return none }
			return MoveResult{ point: destination }
		}
		.find_backward {
			result = MoveResult{ point: find_backward(snapshot, point, motion.after, motion.character, times, motion.find_range, motion.smartcase) }
		}
		.sneak {
			destination := sneak(snapshot, point, motion.first_char, motion.second_char, times, motion.smartcase) or { return none }
			return MoveResult{ point: destination }
		}
		.sneak_backward {
			destination := sneak_backward(snapshot, point, motion.first_char, motion.second_char, times, motion.smartcase) or { return none }
			return MoveResult{ point: destination }
		}
		.repeat_find, .repeat_find_reversed { return motion.repeat_point(snapshot, point, times) }
		.next_line_start { result = MoveResult{ point: next_line_start(snapshot, point, times) } }
		.previous_line_start {
			result = MoveResult{ point: previous_line_start(snapshot, point, times) }
		}
		.start_of_line_downward {
			result = MoveResult{ point: next_line_start(snapshot, point, int_max(0, times - 1)) }
		}
		.end_of_line_downward {
			result = MoveResult{ point: last_non_whitespace(snapshot, point, times) }
		}
		.go_to_column { result = MoveResult{ point: go_to_column(snapshot, point, times) } }
		.window_top { result = window_top(snapshot, point, layout, int_max(0, times - 1)) }
		.window_middle { result = window_middle(snapshot, point, layout) }
		.window_bottom { result = window_bottom(snapshot, point, layout, int_max(0, times - 1)) }
		.jump {
			reply := snapshot.project(ProjectionRequest{ kind: .jump, anchor: motion.anchor, line: motion.line })
			result = MoveResult{ point: reply.point, goal: reply.goal }
		}
		.zed_search_result {
			// Search::SelectNextMatch selects exactly one match.
			if motion.new_selections.len == 0 { return none }
			result = MoveResult{ point: snapshot.anchor_point(motion.new_selections[0].start) }
		}
		.next_section_start {
			result = MoveResult{ point: section_motion(snapshot, point, times, .next, true) }
		}
		.next_section_end {
			result = MoveResult{ point: section_motion(snapshot, point, times, .next, false) }
		}
		.previous_section_start {
			result = MoveResult{ point: section_motion(snapshot, point, times, .prev, true) }
		}
		.previous_section_end {
			result = MoveResult{ point: section_motion(snapshot, point, times, .prev, false) }
		}
		.next_method_start {
			result = MoveResult{ point: method_motion(snapshot, point, times, .next, true) }
		}
		.next_method_end {
			result = MoveResult{ point: method_motion(snapshot, point, times, .next, false) }
		}
		.previous_method_start {
			result = MoveResult{ point: method_motion(snapshot, point, times, .prev, true) }
		}
		.previous_method_end {
			result = MoveResult{ point: method_motion(snapshot, point, times, .prev, false) }
		}
		.next_comment {
			result = MoveResult{ point: comment_motion(snapshot, point, times, .next) }
		}
		.previous_comment {
			result = MoveResult{ point: comment_motion(snapshot, point, times, .prev) }
		}
		.previous_lesser_indent {
			result = MoveResult{ point: indent_motion(snapshot, point, times, .prev, .lesser) }
		}
		.previous_greater_indent {
			result = MoveResult{ point: indent_motion(snapshot, point, times, .prev, .greater) }
		}
		.previous_same_indent {
			result = MoveResult{ point: indent_motion(snapshot, point, times, .prev, .same) }
		}
		.next_lesser_indent {
			result = MoveResult{ point: indent_motion(snapshot, point, times, .next, .lesser) }
		}
		.next_greater_indent {
			result = MoveResult{ point: indent_motion(snapshot, point, times, .next, .greater) }
		}
		.next_same_indent {
			result = MoveResult{ point: indent_motion(snapshot, point, times, .next, .same) }
		}
	}
	if result.point != point || motion.infallible() { return result }
	return none
}

// Compute an operator's range without consuming the motion or snapshot owner.
pub fn (motion &Motion) range(snapshot &DisplaySnapshot, original Selection, times ?int, layout &TextLayoutDetails, forced bool) ?MotionRange {
	return motion_range_impl(motion, snapshot, original, times, layout, forced)
}

fn motion_range_impl(motion &Motion, snapshot &DisplaySnapshot, original Selection, times ?int, layout &TextLayoutDetails, forced bool) ?MotionRange {
	if motion.kind == .zed_search_result {
		if motion.prior_selections.len == 0 || motion.new_selections.len == 0 { return none }
		start := point_min(snapshot.anchor_point(motion.prior_selections[0].start), snapshot.anchor_point(motion.new_selections[0].start))
		end := point_max(snapshot.anchor_point(motion.new_selections[0].end), snapshot.anchor_point(motion.prior_selections[0].end))
		return MotionRange{ range: PointRange{ start: point_min(start, end), end: point_max(start, end) }, kind: .exclusive }
	}
	mut selection := original
	result := motion.move_point(snapshot, selection.head(), selection.goal, times, layout) or {
		if !forced { return none }
		MoveResult{ point: selection.head(), goal: selection.goal }
	}
	selection.set_head(result.point, result.goal)
	mut kind := motion.default_kind()
	if forced { kind = if kind == .exclusive { .inclusive } else { .exclusive } }
	if motion.kind == .next_word_start {
		// Operator+w stops at the last word on this line, not the next line.
		// An empty range becomes linewise so dw can remove its newline while
		// the change operator can preserve the cw blank-line exception.
		start := snapshot.to_buffer(selection.start)
		end := snapshot.to_buffer(selection.end)
		if end.row > start.row {
			selection.end = snapshot.from_buffer(Point{ row: start.row, column: snapshot.raw_line_len(start.row) })
			if selection.start == selection.end {
				return MotionRange{ range: PointRange{ start: selection.start, end: selection.end }, kind: .linewise }
			}
		}
	} else if kind == .exclusive && !motion.skip_exclusive_special_case() {
		start_point := snapshot.to_buffer(selection.start)
		mut end_point := snapshot.to_buffer(selection.end)
		next := snapshot.clip(Point{ row: selection.end.row, column: selection.end.column + 1 }, .right)
		if snapshot.to_buffer(next) == end_point && forced {
			selection.end = saturating_left(snapshot, selection.end)
		}
		if end_point.row > start_point.row {
			indent := snapshot.line_indent(start_point.row).raw_len()
			if end_point.column == 0 {
				// Exclusive motions ending in column zero stop on the preceding
				// line. Starting before its first nonblank makes them linewise.
				kind = if start_point.column <= indent { .linewise } else { .inclusive }
				end_point.row--
				end_point.column = 0
				selection.end = snapshot.clip(snapshot.next_line_boundary(end_point).point, .left)
			} else if motion.kind == .end_of_paragraph {
				// With no following blank line, include the final nonblank character.
				selection.end = saturating_right(snapshot, selection.end)
			}
		}
	} else if kind == .inclusive {
		selection.end = saturating_right(snapshot, selection.end)
	}
	if kind == .linewise {
		selection.start = snapshot.prev_line_boundary(snapshot.to_buffer(selection.start)).point
		selection.end = snapshot.next_line_boundary(snapshot.to_buffer(selection.end)).point
	}
	return MotionRange{ range: PointRange{ start: selection.start, end: selection.end }, kind: kind }
}

pub fn (motion &Motion) expand_selection(snapshot &DisplaySnapshot, mut selection Selection, times ?int, layout &TextLayoutDetails, forced bool) ?MotionKind {
	return motion_expand_selection_impl(motion, snapshot, mut selection, times, layout, forced)
}

fn motion_expand_selection_impl(motion &Motion, snapshot &DisplaySnapshot, mut selection Selection, times ?int, layout &TextLayoutDetails, forced bool) ?MotionKind {
	result := motion.range(snapshot, selection, times, layout, forced) or { return none }
	selection.start = result.range.start
	selection.end = result.range.end
	return result.kind
}
