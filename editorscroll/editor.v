module editorscroll

import math

pub struct Editor {
pub mut:
	scroll_manager                      ScrollManager
	snapshot                            DisplaySnapshot
	mode                                EditorMode = .full_default
	workspace_id                        ?u64
	prediction_previous_scroll_position ?FloatPoint
	selections                          []Selection
	rename_active                       bool
	gutter_margin                       f64
	last_position_map                   ?PositionMap
}

pub fn new_editor(snapshot DisplaySnapshot, context &EditorContext) Editor {
	return Editor{ scroll_manager: new_scroll_manager(context), snapshot: snapshot }
}

pub fn (editor &Editor) has_autoscroll_request() bool {
	return editor.scroll_manager.has_autoscroll_request()
}

pub fn (mut editor Editor) set_forbid_vertical_scroll(forbid bool) {
	editor.scroll_manager.set_forbid_vertical_scroll(forbid)
}

pub fn (editor &Editor) scroll_top_display_point(snapshot &DisplaySnapshot) DisplayPoint {
	return editor.scroll_manager.scroll_top_display_point(snapshot)
}

pub fn (editor &Editor) vertical_scroll_margin() uint {
	return float_to_uint(editor.scroll_manager.vertical_margin)
}

pub fn (editor &Editor) scroll_beyond_last_line(context &EditorContext) ScrollBeyondLastLine {
	return if editor.mode in [.minimap, .full_default] {
		context.settings.scroll_beyond_last_line
	} else {
		.off
	}
}

pub fn (mut editor Editor) set_vertical_scroll_margin(rows uint, mut context EditorContext) {
	editor.scroll_manager.vertical_margin = f64(rows)
	context.notify()
}

pub fn (editor &Editor) visible_line_count() ?f64 { return editor.scroll_manager.visible_lines }

pub fn (editor &Editor) visible_row_count() ?u32 {
	if lines := editor.visible_line_count() { return float_to_u32(lines) - u32(1) }
	return none
}

pub fn (editor &Editor) visible_column_count() ?f64 { return editor.scroll_manager.visible_columns }

pub fn (mut editor Editor) set_visible_line_count(lines f64, mut context EditorContext) {
	first := editor.scroll_manager.visible_lines == none
	editor.scroll_manager.visible_lines = lines
	if first {
		context.initial_scroll_updates++
		context.services.update_data_on_scroll(context.entity_id, false)
	}
}

pub fn (mut editor Editor) set_visible_column_count(columns f64) {
	editor.scroll_manager.visible_columns = columns
}

pub fn (mut editor Editor) apply_scroll_delta(delta FloatPoint, mut context EditorContext) {
	adjusted_y := if editor.scroll_manager.vertical_forbidden { 0.0 } else { delta.y }
	position := editor.scroll_manager.scroll_position(&editor.snapshot)
	editor.set_scroll_position_taking_display_map(FloatPoint{position.x + delta.x, position.y + adjusted_y}, true, false, editor.snapshot.clone(), mut context)
}

pub fn (mut editor Editor) set_scroll_position(position FloatPoint, mut context EditorContext) WasScrolled {
	mut adjusted := position
	if editor.scroll_manager.vertical_forbidden { adjusted.y = editor.scroll_position().y }
	return editor.set_scroll_position_internal(adjusted, true, false, mut context)
}

// Scrolls so that `row` is at the top of the editor view.
pub fn (mut editor Editor) set_scroll_top_row(row u32, mut context EditorContext) {
	core := &editor.snapshot.native
	point := core.display_to_buffer_fn(core, DisplayPoint{row, 0})
	anchor := core.buffer.anchor_before_fn(&core.buffer, point)
	editor.set_scroll_anchor(ScrollAnchor{ anchor: anchor }, mut context)
}

pub fn (mut editor Editor) set_scroll_position_internal(position FloatPoint, local bool, autoscroll bool, mut context EditorContext) WasScrolled {
	return editor.set_scroll_position_taking_display_map(position, local, autoscroll, editor.snapshot.clone(), mut context)
}

pub fn (mut editor Editor) set_scroll_position_taking_display_map(position FloatPoint, local bool, autoscroll bool, snapshot DisplaySnapshot, mut context EditorContext) WasScrolled {
	context.hide_hover()
	editor.prediction_previous_scroll_position = none
	adjusted := if editor.scroll_manager.vertical_forbidden {
		FloatPoint{position.x, editor.scroll_manager.scroll_position(&snapshot).y}
	} else {
		position
	}
	beyond := editor.scroll_beyond_last_line(context)
	return editor.scroll_manager.set_scroll_position(adjusted, &snapshot, beyond, local, autoscroll, editor.workspace_id, mut context)
}

pub fn (editor &Editor) scroll_position() FloatPoint {
	return editor.scroll_manager.scroll_position(&editor.snapshot)
}

pub fn (mut editor Editor) set_scroll_anchor(anchor ScrollAnchor, mut context EditorContext) {
	context.hide_hover()
	top := editor.snapshot.native.buffer.anchor_point_fn(&editor.snapshot.native.buffer, anchor.anchor).row
	editor.scroll_manager.set_anchor(anchor, &editor.snapshot, top, true, false, editor.workspace_id, mut context)
}

pub fn (mut editor Editor) set_scroll_anchor_remote(anchor ScrollAnchor, mut context EditorContext) {
	context.hide_hover()
	buffer := &editor.snapshot.native.buffer
	if !buffer.valid_anchor_fn(buffer, anchor.anchor) {
		context.log('Invalid scroll anchor: ${anchor}')
		return
	}
	top := buffer.anchor_point_fn(buffer, anchor.anchor).row
	editor.scroll_manager.set_anchor(anchor, &editor.snapshot, top, false, false, editor.workspace_id, mut context)
}

pub fn (mut editor Editor) scroll_screen(amount &ScrollAmount, mut context EditorContext) {
	if editor.mode == .single_line {
		context.propagated_events++
		context.services.propagate()
		return
	}
	if editor.rename_active {
		editor.rename_active = false
		context.services.rename_taken(context.entity_id, true)
		return
	}
	mut current := editor.scroll_position()
	lines := editor.visible_line_count() or { return }
	mut columns := editor.visible_column_count() or { return }
	// Respect bounded preferred-line wrapping when calculating horizontal pages.
	if context.settings.bounded_soft_wrap && context.settings.preferred_line_length < columns {
		columns = context.settings.preferred_line_length
	}
	// The first rightward motion includes the gutter margin at the left edge.
	if current.x == 0.0 && amount.columns(columns) > 0.0 {
		if map := editor.last_position_map { current.x += editor.gutter_margin / map.em_advance }
	}
	editor.set_scroll_position(FloatPoint{current.x + amount.columns(columns), current.y + amount.lines(lines)}, mut context)
}

pub fn (mut editor Editor) scroll_screen_with_cursor_margin(amount &ScrollAmount, mut context EditorContext) {
	editor.scroll_screen(amount, mut context)
	visible := editor.visible_line_count() or { return }
	top := editor.scroll_manager.scroll_top_display_point(&editor.snapshot)
	margin := u32(math.min(u32(editor.vertical_scroll_margin()), float_to_u32(visible) / 2))
	max_point := editor.snapshot.native.max_point
	min_row := if top.row == 0 { u32(0) } else { top.row + margin }
	bottom := top.row + float_to_u32(visible)
	max_row := if bottom >= max_point.row {
		max_point.row
	} else {
		saturating_sub(bottom, 1 + margin)
	}
	for mut selection in editor.selections {
		head := selection.head
		row := if head.row < min_row {
			min_row
		} else if head.row > max_row {
			max_row
		} else {
			head.row
		}
		if row != head.row {
			clipped := editor.snapshot.native.clip_point_fn(&editor.snapshot.native, DisplayPoint{row, head.column})
			selection.start = clipped
			selection.end = clipped
			selection.head = clipped
		}
	}
	context.services.change_selections(context.entity_id, &editor.selections, SelectionEffects{ scroll: false, navigation_history: false })
}

// Equal means on screen; Less means above/left; Greater means below/right.
pub fn (editor &Editor) newest_selection_on_screen(context &EditorContext) Ordering {
	mut newest := DisplayPoint{}
	mut generation := u64(0)
	for index, selection in editor.selections {
		if index == 0 || selection.generation >= generation {
			generation = selection.generation
			newest = selection.head
		}
	}
	top := editor.scroll_manager.scroll_top_display_point(&editor.snapshot)
	if point_before(newest, top) { return .less }
	if lines := editor.visible_line_count() {
		if columns := editor.visible_column_count() {
			if newest.row <= top.row + float_to_u32(lines) {
				core := &editor.snapshot.native
				on_screen := if advance := context.services.em_advance() {
					core.x_for_point_fn(core, newest, advance) <= core.x_for_point_fn(core, top, advance) + advance * columns
				} else {
					newest.column <= top.column + float_to_u32(columns)
				}
				if on_screen { return .equal }
			}
		}
	}
	return .greater
}

pub fn (mut editor Editor) read_scroll_position_from_db(item_id u64, workspace_id u64, mut context EditorContext) {
	if stored := context.services.read_position(item_id, workspace_id) {
		if position := stored.value {
			buffer := &editor.snapshot.native.buffer
			anchor := buffer.anchor_before_fn(buffer, BufferPoint{position.top_row, 0})
			editor.set_scroll_anchor(ScrollAnchor{ offset: FloatPoint{position.x, position.y}, anchor: anchor }, mut context)
		}
	}
}

pub fn (mut editor Editor) run_due_tasks(mut context EditorContext) {
	editor.scroll_manager.run_due_tasks(mut context)
}
