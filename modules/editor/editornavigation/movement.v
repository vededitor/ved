// SPDX-License-Identifier: GPL-3.0-or-later
// Selection mutation policy. Glyph/word/layout movement remains a typed sibling call.
module editornavigation

pub struct MovePolicy implements Copy {
	kind                MovementKind
	extend              bool
	vertical            bool
	from_end            bool
	collapse_nonempty   bool
	reset_goal          bool
	rename              bool
	inline_history      bool
	menu_edge           bool
	single_line_guard   bool
	propagate_unchanged bool
	page                bool
	rows                u32
	stop_at_indent      bool
	stop_at_soft_wraps  bool
	direction           Direction
	effects             SelectionEffects
}

fn (value &Editor) apply_movement(policy MovePolicy) ! {
	host := value.host.get()
	if policy.rename && host.flag(Call{ kind: .take_rename, objects: [value.native.clone()], window_id: value.window_id, flag: true })! {
		return
	}
	if policy.inline_history && host.flag(Call{ kind: .inline_history, objects: [value.native.clone()], window_id: value.window_id, direction: policy.direction })! {
		return
	}
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	if policy.menu_edge && snapshot.context_menu.len > 0 {
		mut objects := NativeBatch{ values: snapshot.context_menu.clone() }
		defer { objects.drop() }
		objects.values << snapshot.completion_provider.clone()
		if host.flag(Call{
			kind:      if policy.direction == .prev {
				CallKind.menu_select_first
			} else {
				CallKind.menu_select_last
			}
			objects:   objects.values.clone()
			window_id: value.window_id
		})! {
			return
		}
	}
	if policy.single_line_guard && snapshot.mode == .single_line {
		host.perform(Call{ kind: .propagate, objects: [value.native.clone()] })!
		return
	}
	mut rows := policy.rows
	if policy.page { rows = snapshot.visible_rows or { return } }
	mut layout := NativeBatch{}
	defer { layout.drop() }
	if policy.vertical {
		layout.values << host.one_native(Call{ kind: .text_layout, objects: [value.native.clone()], window_id: value.window_id })!
	}
	mut selections := snapshot.selections.clone()
	for i in 0 .. selections.len {
		mut selection := selections[i]
		mut goal := selection.goal
		if policy.reset_goal || (policy.vertical && !policy.extend && !selection.is_empty()) {
			goal = SelectionGoal{}
		}
		point := if policy.extend || !policy.vertical {
			selection.head()
		} else if policy.from_end {
			selection.end
		} else {
			selection.start
		}
		mut result := MovementResult{}
		if policy.collapse_nonempty && !selection.is_empty() {
			result = MovementResult{
				point: if policy.kind == .left {
					selection.start
				} else {
					selection.end
				}
			}
		} else {
			input := if policy.collapse_nonempty {
				if policy.kind == .left { selection.start } else { selection.end }
			} else {
				point
			}
			result = host.move_point(MovementRequest{ kind: policy.kind, display: snapshot.display.clone(), point: input, goal: goal, layout: layout.values.clone(), rows: rows, direction: policy.direction, stop_at_indent: policy.stop_at_indent && snapshot.mode != .single_line, stop_at_soft_wraps: policy.stop_at_soft_wraps })!
		}
		next_goal := if policy.vertical { result.goal } else { SelectionGoal{} }
		if policy.extend {
			selection.set_head(result.point, next_goal)
		} else {
			selection.collapse_to(result.point, next_goal)
		}
		selections[i] = selection
	}
	host.perform(Call{ kind: .change_selections, objects: [value.native.clone()], window_id: value.window_id, space: .display, selections: selections, effects: policy.effects })!
	if policy.propagate_unchanged && snapshot.anchor_selections.len == 1 {
		mut after := value.snapshot()!
		defer { after.drop() }
		if after.anchor_selections.len > 0 && snapshot.anchor_selections[0].start == after.anchor_selections[0].start && snapshot.anchor_selections[0].end == after.anchor_selections[0].end {
			host.perform(Call{ kind: .propagate, objects: [value.native.clone()] })!
		}
	}
}

pub fn (value &Editor) move_left() ! {
	value.apply_movement(MovePolicy{ kind: .left, collapse_nonempty: true })!
}

pub fn (value &Editor) move_right() ! {
	value.apply_movement(MovePolicy{ kind: .right, collapse_nonempty: true })!
}

pub fn (value &Editor) select_left() ! {
	value.apply_movement(MovePolicy{ kind: .left, extend: true })!
}

pub fn (value &Editor) select_right() ! {
	value.apply_movement(MovePolicy{ kind: .right, extend: true })!
}

pub fn (value &Editor) move_up() ! {
	value.apply_movement(MovePolicy{ kind: .up, vertical: true, rename: true, inline_history: true, single_line_guard: true, propagate_unchanged: true, from_end: false, direction: .prev })!
}

pub fn (value &Editor) select_up() ! {
	value.apply_movement(MovePolicy{ kind: .up, vertical: true, extend: true })!
}

pub fn (value &Editor) move_up_by_lines(lines u32) ! {
	value.apply_movement(MovePolicy{ kind: .up_by_rows, vertical: true, rename: true, single_line_guard: true, rows: lines })!
}

pub fn (value &Editor) select_up_by_lines(lines u32) ! {
	value.apply_movement(MovePolicy{ kind: .up_by_rows, vertical: true, extend: true, rows: lines })!
}

pub fn (value &Editor) select_page_up() ! {
	value.apply_movement(MovePolicy{ kind: .up_by_rows, vertical: true, extend: true, page: true })!
}

pub fn (value &Editor) move_page_up(center_cursor bool) ! {
	value.apply_movement(MovePolicy{
		kind:              .up_by_rows
		vertical:          true
		rename:            true
		menu_edge:         true
		single_line_guard: true
		page:              true
		from_end:          true
		direction:         .prev
		effects:           SelectionEffects{
			scroll: if center_cursor {
				ScrollKind.center
			} else {
				ScrollKind.default_scroll
			}
		}
	})!
}

pub fn (value &Editor) move_down() ! {
	value.apply_movement(MovePolicy{ kind: .down, vertical: true, rename: true, inline_history: true, single_line_guard: true, propagate_unchanged: true, from_end: true, direction: .next })!
}

pub fn (value &Editor) select_down() ! {
	value.apply_movement(MovePolicy{ kind: .down, vertical: true, extend: true })!
}

pub fn (value &Editor) move_down_by_lines(lines u32) ! {
	value.apply_movement(MovePolicy{ kind: .down_by_rows, vertical: true, rename: true, single_line_guard: true, rows: lines })!
}

pub fn (value &Editor) select_down_by_lines(lines u32) ! {
	value.apply_movement(MovePolicy{ kind: .down_by_rows, vertical: true, extend: true, rows: lines })!
}

pub fn (value &Editor) select_page_down() ! {
	value.apply_movement(MovePolicy{ kind: .down_by_rows, vertical: true, extend: true, page: true })!
}

pub fn (value &Editor) move_page_down(center_cursor bool) ! {
	value.apply_movement(MovePolicy{
		kind:              .down_by_rows
		vertical:          true
		rename:            true
		menu_edge:         true
		single_line_guard: true
		page:              true
		from_end:          true
		direction:         .next
		effects:           SelectionEffects{
			scroll: if center_cursor {
				ScrollKind.center
			} else {
				ScrollKind.default_scroll
			}
		}
	})!
}

pub fn (value &Editor) move_to_previous_word_start() ! {
	value.apply_movement(MovePolicy{ kind: .previous_word_start, extend: false, reset_goal: true })!
}

pub fn (value &Editor) move_to_previous_subword_start() ! {
	value.apply_movement(MovePolicy{ kind: .previous_subword_start, extend: false, reset_goal: true })!
}

pub fn (value &Editor) move_to_next_word_end() ! {
	value.apply_movement(MovePolicy{ kind: .next_word_end, extend: false, reset_goal: true })!
}

pub fn (value &Editor) move_to_next_subword_end() ! {
	value.apply_movement(MovePolicy{ kind: .next_subword_end, extend: false, reset_goal: true })!
}

pub fn (value &Editor) move_to_beginning_of_line(stop_at_soft_wraps bool, stop_at_indent bool) ! {
	value.apply_movement(MovePolicy{ kind: .indented_line_beginning, extend: false, stop_at_soft_wraps: stop_at_soft_wraps, stop_at_indent: stop_at_indent })!
}

pub fn (value &Editor) move_to_end_of_line(stop_at_soft_wraps bool) ! {
	value.apply_movement(MovePolicy{ kind: .line_end, extend: false, stop_at_soft_wraps: stop_at_soft_wraps })!
}

pub fn (value &Editor) move_to_start_of_paragraph() ! {
	value.apply_movement(MovePolicy{ kind: .start_of_paragraph, extend: false, single_line_guard: true })!
}

pub fn (value &Editor) move_to_end_of_paragraph() ! {
	value.apply_movement(MovePolicy{ kind: .end_of_paragraph, extend: false, single_line_guard: true })!
}

pub fn (value &Editor) move_to_start_of_excerpt() ! {
	value.apply_movement(MovePolicy{ kind: .start_of_excerpt, extend: false, single_line_guard: true, direction: .prev })!
}

pub fn (value &Editor) move_to_start_of_next_excerpt() ! {
	value.apply_movement(MovePolicy{ kind: .start_of_excerpt, extend: false, single_line_guard: true, direction: .next })!
}

pub fn (value &Editor) move_to_end_of_excerpt() ! {
	value.apply_movement(MovePolicy{ kind: .end_of_excerpt, extend: false, single_line_guard: true, direction: .next })!
}

pub fn (value &Editor) move_to_end_of_previous_excerpt() ! {
	value.apply_movement(MovePolicy{ kind: .end_of_excerpt, extend: false, single_line_guard: true, direction: .prev })!
}

pub fn (value &Editor) select_to_previous_word_start() ! {
	value.apply_movement(MovePolicy{ kind: .previous_word_start, extend: true, reset_goal: true })!
}

pub fn (value &Editor) select_to_previous_subword_start() ! {
	value.apply_movement(MovePolicy{ kind: .previous_subword_start, extend: true, reset_goal: true })!
}

pub fn (value &Editor) select_to_next_word_end() ! {
	value.apply_movement(MovePolicy{ kind: .next_word_end, extend: true, reset_goal: true })!
}

pub fn (value &Editor) select_to_next_subword_end() ! {
	value.apply_movement(MovePolicy{ kind: .next_subword_end, extend: true, reset_goal: true })!
}

pub fn (value &Editor) select_to_beginning_of_line(stop_at_soft_wraps bool, stop_at_indent bool) ! {
	value.apply_movement(MovePolicy{ kind: .indented_line_beginning, extend: true, stop_at_soft_wraps: stop_at_soft_wraps, stop_at_indent: stop_at_indent })!
}

pub fn (value &Editor) select_to_end_of_line(stop_at_soft_wraps bool) ! {
	value.apply_movement(MovePolicy{ kind: .line_end, extend: true, stop_at_soft_wraps: stop_at_soft_wraps })!
}

pub fn (value &Editor) select_to_start_of_paragraph() ! {
	value.apply_movement(MovePolicy{ kind: .start_of_paragraph, extend: true, single_line_guard: true })!
}

pub fn (value &Editor) select_to_end_of_paragraph() ! {
	value.apply_movement(MovePolicy{ kind: .end_of_paragraph, extend: true, single_line_guard: true })!
}

pub fn (value &Editor) select_to_start_of_excerpt() ! {
	value.apply_movement(MovePolicy{ kind: .start_of_excerpt, extend: true, single_line_guard: true, direction: .prev })!
}

pub fn (value &Editor) select_to_start_of_next_excerpt() ! {
	value.apply_movement(MovePolicy{ kind: .start_of_excerpt, extend: true, single_line_guard: true, direction: .next })!
}

pub fn (value &Editor) select_to_end_of_excerpt() ! {
	value.apply_movement(MovePolicy{ kind: .end_of_excerpt, extend: true, single_line_guard: true, direction: .next })!
}

pub fn (value &Editor) select_to_end_of_previous_excerpt() ! {
	value.apply_movement(MovePolicy{ kind: .end_of_excerpt, extend: true, single_line_guard: true, direction: .prev })!
}

pub fn (value &Editor) move_to_next_comment_paragraph() ! {
	value.apply_movement(MovePolicy{ kind: .comment_paragraph, single_line_guard: true, direction: .next, effects: SelectionEffects{ scroll: .top_relative, offset: 5 } })!
}

pub fn (value &Editor) move_to_previous_comment_paragraph() ! {
	value.apply_movement(MovePolicy{ kind: .comment_paragraph, single_line_guard: true, direction: .prev, effects: SelectionEffects{ scroll: .top_relative, offset: 5 } })!
}

pub fn (value &Editor) move_to_beginning() ! {
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	if snapshot.mode == .single_line {
		value.host.get().perform(Call{ kind: .propagate, objects: [value.native.clone()] })!
		return
	}
	anchor := Anchor{ kind: .minimum }
	value.host.get().perform(Call{ kind: .change_selections, objects: [value.native.clone()], window_id: value.window_id, space: .anchor, anchor_ranges: [AnchorRange{ start: anchor, end: anchor }] })!
}

pub fn (value &Editor) select_to_beginning() ! {
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	if snapshot.point_selections.len == 0 { return error('selection snapshot is empty') }
	mut selection := snapshot.point_selections.last()
	selection.set_head(Point{}, SelectionGoal{})
	value.host.get().perform(Call{ kind: .change_selections, objects: [value.native.clone()], window_id: value.window_id, space: .point, selections: [selection] })!
}

pub fn (value &Editor) move_to_end() ! {
	mut snapshot := value.snapshot()!
	defer { snapshot.drop() }
	if snapshot.mode == .single_line {
		value.host.get().perform(Call{ kind: .propagate, objects: [value.native.clone()] })!
		return
	}
	value.host.get().perform(Call{
		kind:      .change_selections
		objects:   [value.native.clone()]
		window_id: value.window_id
		space:     .offset
		offsets:   [
			snapshot.buffer_length,
			snapshot.buffer_length,
		]
	})!
}
