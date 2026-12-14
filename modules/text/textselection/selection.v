// SPDX-License-Identifier: GPL-3.0-or-later
module textselection

import modules.text.textbuffer

pub struct NoGoal {}
pub struct HorizontalPosition {
pub:
	value f64
}
pub struct HorizontalRange {
pub:
	start f64
	end f64
}
pub struct WrappedHorizontalPosition {
pub:
	row u32
	position f32
}
pub type SelectionGoal = NoGoal | HorizontalPosition | HorizontalRange | WrappedHorizontalPosition

// T is a copyable text coordinate for the ordered operations. The clone
// callback variant can independently own non-copyable coordinate values.
pub struct Selection[T] {
pub mut:
	id usize
	start T
	end T
	reversed bool
	goal SelectionGoal
}

// A place where the selection had stopped at.
pub fn (selection &'a Selection[T]) head[T, 'a]() &'a T {
	if selection.reversed { return &selection.start }
	return &selection.end
}

// A place where selection was initiated from.
pub fn (selection &'a Selection[T]) tail[T, 'a]() &'a T {
	if selection.reversed { return &selection.end }
	return &selection.start
}

pub fn map_selection[T, S](selection &Selection[T], transform fn (&T) S) Selection[S] {
	return Selection[S]{
		id: selection.id
		start: transform(&selection.start)
		end: transform(&selection.end)
		reversed: selection.reversed
		goal: selection.goal
	}
}

pub fn (mut selection Selection[T]) collapse_to[T](point T, new_goal SelectionGoal) {
	selection.start = point
	selection.end = point
	selection.goal = new_goal
	selection.reversed = false
}

pub fn (mut selection Selection[T]) collapse_with_clone[T](point T, new_goal SelectionGoal, clone_point fn (&T) T) {
	selection.start = clone_point(&point)
	selection.end = point
	selection.goal = new_goal
	selection.reversed = false
}

pub fn (selection &Selection[T]) is_empty[T]() bool {
	return selection.start == selection.end
}

pub fn (mut selection Selection[T]) set_head[T](head T, new_goal SelectionGoal) {
	tail := if selection.reversed { selection.end } else { selection.start }
	if head < tail {
		if !selection.reversed {
			selection.end = selection.start
			selection.reversed = true
		}
		selection.start = head
	} else {
		if selection.reversed {
			selection.start = selection.end
			selection.reversed = false
		}
		selection.end = head
	}
	selection.goal = new_goal
}

pub fn (mut selection Selection[T]) set_tail[T](tail T, new_goal SelectionGoal) {
	head := if selection.reversed { selection.start } else { selection.end }
	if tail <= head {
		if selection.reversed {
			selection.end = selection.start
			selection.reversed = false
		}
		selection.start = tail
	} else {
		if !selection.reversed {
			selection.start = selection.end
			selection.reversed = true
		}
		selection.end = tail
	}
	selection.goal = new_goal
}

pub fn (mut selection Selection[T]) set_head_tail[T](head T, tail T, new_goal SelectionGoal) {
	if head < tail {
		selection.reversed = true
		selection.start = head
		selection.end = tail
	} else {
		selection.reversed = false
		selection.start = tail
		selection.end = head
	}
	selection.goal = new_goal
}

pub fn (selection &Selection[T]) range[T]() textbuffer.Range[T] {
	return textbuffer.Range[T]{start: selection.start, end: selection.end}
}

pub fn (selection &Selection[T]) len[T]() T {
	return selection.end - selection.start
}

pub fn from_offset[T](offset T) Selection[T] {
	return Selection[T]{start: offset, end: offset, goal: NoGoal{}}
}

pub fn (selection &Selection[T]) equals[T](offset_range &textbuffer.Range[T]) bool {
	return selection.start == offset_range.start && selection.end == offset_range.end
}

pub fn resolve[D](selection &Selection[textbuffer.Anchor], snapshot &textbuffer.BufferSnapshot) Selection[D] {
	return Selection[D]{
		id: selection.id
		start: snapshot.summary_for_anchor[D](&selection.start)
		end: snapshot.summary_for_anchor[D](&selection.end)
		reversed: selection.reversed
		goal: selection.goal
	}
}
