// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import math

// Rust: git_graph.rs:1260 lane_center_x
pub fn lane_center_x(bounds Bounds, lane f32) f32 {
	return bounds.x + left_padding + lane * lane_width + lane_width / 2
}

// Rust: git_graph.rs:1264 to_row_center
pub fn to_row_center(to_row int, row_height f32, scroll_offset f32, bounds Bounds) f32 {
	return bounds.y + f32(to_row) * row_height + row_height / 2 - scroll_offset
}

// Rust: git_graph.rs:1273 fill_circle
pub fn fill_circle(center_x f32, center_y f32, radius f32, color Color) PaintCommand {
	// Start at the rightmost point of the circle.
	// Draw its top and bottom halves with two arc_to operations.
	return PaintCommand{
		kind:       .path
		filled:     true
		color:      color
		operations: [
			PathOperation{ kind: .move_to, point: Point{center_x + radius, center_y} },
			PathOperation{ kind: .arc_to, radii: Point{radius, radius}, sweep: true, point: Point{center_x - radius, center_y} },
			PathOperation{ kind: .arc_to, radii: Point{radius, radius}, sweep: true, point: Point{center_x + radius, center_y} },
			PathOperation{ kind: .close },
		]
	}
}

// Rust: git_graph.rs:1307 paint_dashed_connector
pub fn paint_dashed_connector(from_x f32, to_x f32, y f32, color Color) []PaintCommand {
	mut commands := []PaintCommand{}
	mut x := fmin(from_x, to_x)
	end := fmax(from_x, to_x)
	for x < end {
		segment_end := fmin(x + 4, end)
		commands << PaintCommand{ kind: .quad, color: color, bounds: Bounds{ x: x, y: y - 0.5, width: segment_end - x, height: 1 } }
		x = segment_end + 3
	}
	return commands
}

// Rust: git_graph.rs:1341 draw_commit_circle
pub fn draw_commit_circle(center_x f32, center_y f32, color Color, background Color) []PaintCommand {
	return [
		// Halo clears space around the node so crossing lines do not touch it.
		fill_circle(center_x, center_y, commit_circle_radius + commit_circle_halo_width, background),
		// Outer branch-colored ring.
		fill_circle(center_x, center_y, commit_circle_radius, color),
		// Inner background fill leaves a ring instead of a solid dot.
		fill_circle(center_x, center_y, fmax(commit_circle_radius - commit_circle_stroke_width, 0), background),
	]
}

pub struct ViewportRows {
pub:
	first           int
	end             int
	vertical_offset f32
	row_height      f32
}

fn (graph &GitGraph) viewport_rows(cx &Host) ViewportRows {
	height := row_height(cx)
	viewport_height := graph.table_interaction_state.last_item_height or { cx.viewport.height }
	loaded := graph.graph_data.commits.len
	max_scroll := fmax(height * f32(loaded) - viewport_height, 0)
	offset := clamp(-graph.table_interaction_state.scroll_offset.y, 0, max_scroll)
	first := int(math.floor(f64(offset / height)))
	return ViewportRows{ first: first, end: imin(first + graph.visible_row_count(cx) + 1, loaded), vertical_offset: offset - f32(first) * height, row_height: height }
}

fn (graph &GitGraph) context_menu_target_index() ?int {
	if menu := graph.context_menu { return menu.target_entry_index }
	return none
}

fn (graph &GitGraph) rows_focused(cx &Host) bool {
	return cx.focused_handle == graph.focus_id || cx.focused_handle == graph.table_interaction_state.focus_id
}

// Rust: git_graph.rs:3610 GitGraph::render_graph_canvas
pub fn (graph &GitGraph) render_graph_canvas(cx &Host) UiElement {
	viewport := graph.viewport_rows(cx)
	loaded := graph.graph_data.commits.len
	start := imin(viewport.first, imax(loaded - 1, 0))
	mut lines := []CommitLine{}
	for line in graph.graph_data.lines {
		if line.interval_start <= viewport.end && line.interval_end >= start {
			lines << line.clone()
		}
	}
	snapshot := CanvasSnapshot{
		rows:                      graph.graph_data.commits[start..viewport.end].clone()
		commit_lines:              lines
		first_visible_row:         viewport.first
		vertical_scroll_offset:    viewport.vertical_offset
		row_height:                viewport.row_height
		hovered_entry_idx:         graph.hovered_entry_idx
		selected_entry_idx:        graph.selected_entry_idx
		context_menu_target_index: graph.context_menu_target_index()
		is_focused:                graph.rows_focused(cx)
		paint_ref_connectors:      graph.is_refs_column_visible()
		graph:                     WeakEntity{ id: graph.id, kind: .graph }
	}
	return UiElement{
		kind:            'canvas'
		styles:          {
			'width':     'full'
			'min_width': '${graph.graph_canvas_content_width()}'
			'height':    'full'
		}
		canvas_snapshot: snapshot
		bindings:        [UiBinding{ event: 'paint', action: 'paint_graph_canvas', weak: WeakEntity{ id: graph.id, kind: .graph } }]
	}
}

// Source-local canvas paint callback, retaining its row and line snapshots.
pub fn (snapshot &CanvasSnapshot) paint_graph_canvas(bounds Bounds, cx &Host) []PaintCommand {
	mut paints := []PaintCommand{}
	hover_bg := cx.element_hover.opacity(0.6)
	selected_bg := if snapshot.is_focused { cx.element_selected } else { cx.element_hover }
	height := snapshot.row_height
	first := snapshot.first_visible_row
	offset := snapshot.vertical_scroll_offset
	for row_idx in 0 .. snapshot.rows.len {
		absolute := first + row_idx
		hovered := index_is(snapshot.hovered_entry_idx, absolute)
		selected := index_is(snapshot.selected_entry_idx, absolute)
		target := index_is(snapshot.context_menu_target_index, absolute)
		if hovered || selected || target {
			paints << PaintCommand{
				kind:   .quad
				color:  if selected || target {
					selected_bg
				} else {
					hover_bg
				}
				bounds: Bounds{ x: bounds.x, y: bounds.y + f32(row_idx) * height - offset, width: bounds.width, height: height }
			}
		}
	}
	// Nodes precede lines: the lines pass over halos and meet the rings.
	for row_idx, row in snapshot.rows {
		absolute := first + row_idx
		color := cx.color_for_index(row.color_idx)
		center_y := bounds.y + f32(row_idx) * height + height / 2 - offset
		center_x := lane_center_x(bounds, f32(row.lane))
		if snapshot.paint_ref_connectors && row.data.ref_names.len > 0 {
			paints << paint_dashed_connector(bounds.x, center_x - commit_circle_radius, center_y, color.opacity(0.5))
		}
		// Match the halo to the effective hovered/selected row background.
		background := if index_is(snapshot.selected_entry_idx, absolute) || index_is(snapshot.context_menu_target_index, absolute) {
			cx.editor_background.blend(selected_bg)
		} else if index_is(snapshot.hovered_entry_idx, absolute) {
			cx.editor_background.blend(hover_bg)
		} else {
			cx.editor_background
		}
		paints << draw_commit_circle(center_x, center_y, color, background)
	}
	mut by_color := map[int][]PaintCommand{}
	for line in snapshot.commit_lines {
		visible := line.get_first_visible_segment_idx(first) or { continue }
		line_x := lane_center_x(bounds, f32(visible.column))
		start_row := line.interval_start - first
		from_y := bounds.y + f32(start_row) * height + height / 2 - offset + commit_circle_radius
		mut current_row := from_y
		mut current_column := line_x
		mut operations := [PathOperation{ kind: .move_to, point: Point{line_x, from_y} }]
		segments := line.segments[visible.index..].clone()
		desired_curve_height := height / 3
		desired_curve_width := lane_width / 3
		for segment_idx, segment in segments {
			is_last := segment_idx + 1 == segments.len
			if segment.kind == .straight {
				mut dest_row := to_row_center(segment.to_row - first, height, offset, bounds)
				if is_last { dest_row -= commit_circle_radius }
				destination := Point{current_column, dest_row}
				current_row = destination.y
				operations << PathOperation{ kind: .line_to, point: destination }
				operations << PathOperation{ kind: .move_to, point: destination }
			} else {
				mut to_column := lane_center_x(bounds, f32(segment.to_column))
				mut to_row := to_row_center(segment.on_row - first, height, offset, bounds)
				// This branch was a checkout when its destination is on another lane.
				going_right := to_column > current_column
				shift := if going_right {
					commit_circle_radius + commit_circle_stroke_width
				} else {
					-commit_circle_radius - commit_circle_stroke_width
				}
				if segment.curve_kind == .checkout {
					if is_last { to_column -= shift }
					curve_width := fmin(desired_curve_width, fabs(to_column - current_column))
					curve_height := fmin(desired_curve_height, fabs(to_row - current_row))
					signed_width := if going_right { curve_width } else { -curve_width }
					curve_start := Point{current_column, to_row - curve_height}
					curve_end := Point{current_column + signed_width, to_row}
					control := Point{current_column, to_row}
					operations << PathOperation{ kind: .move_to, point: Point{current_column, current_row} }
					operations << PathOperation{ kind: .line_to, point: curve_start }
					operations << PathOperation{ kind: .move_to, point: curve_start }
					operations << PathOperation{ kind: .curve_to, point: curve_end, control: control }
					operations << PathOperation{ kind: .move_to, point: curve_end }
					operations << PathOperation{ kind: .line_to, point: Point{to_column, to_row} }
				} else {
					if is_last { to_row -= commit_circle_radius }
					merge_start := Point{current_column + shift, current_row - commit_circle_radius}
					curve_width := fmin(desired_curve_width, fabs(to_column - merge_start.x))
					curve_height := fmin(desired_curve_height, fabs(to_row - merge_start.y))
					signed_width := if going_right { curve_width } else { -curve_width }
					curve_start := Point{to_column - signed_width, merge_start.y}
					curve_end := Point{to_column, merge_start.y + curve_height}
					control := Point{to_column, merge_start.y}
					operations << PathOperation{ kind: .move_to, point: merge_start }
					operations << PathOperation{ kind: .line_to, point: curve_start }
					operations << PathOperation{ kind: .move_to, point: curve_start }
					operations << PathOperation{ kind: .curve_to, point: curve_end, control: control }
					operations << PathOperation{ kind: .move_to, point: curve_end }
					operations << PathOperation{ kind: .line_to, point: Point{to_column, to_row} }
				}
				current_row = to_row
				current_column = to_column
				operations << PathOperation{ kind: .move_to, point: Point{current_column, current_row} }
			}
		}
		operations << PathOperation{ kind: .close }
		mut group := (by_color[line.color_idx] or { []PaintCommand{} }).clone()
		group << PaintCommand{ kind: .path, stroke_width: line_width, operations: operations, color: cx.color_for_index(line.color_idx) }
		by_color[line.color_idx] = group
	}
	mut colors := by_color.keys()
	colors.sort()
	for color in colors { paints << by_color[color] }
	return paints
}

pub fn (mut graph GitGraph) paint_canvas(element UiElement, bounds Bounds, cx &Host) []PaintCommand {
	graph.graph_canvas_bounds = bounds
	snapshot := element.canvas_snapshot or { return []PaintCommand{} }
	return snapshot.paint_graph_canvas(bounds, cx)
}

// Rust: git_graph.rs:2024 GitGraph::render_dashed_connector
pub fn render_dashed_connector(color Color) UiElement {
	return UiElement{
		kind:     'dashed_connector_canvas'
		color:    color
		styles:   {
			'flex':   '1'
			'height': 'full'
		}
		bindings: [UiBinding{ event: 'paint', action: 'paint_dashed_connector' }]
	}
}

pub fn paint_connector_element(element UiElement, bounds Bounds) []PaintCommand {
	return paint_dashed_connector(bounds.x, bounds.x + bounds.width, bounds.y + bounds.height / 2, element.color)
}

// Rust: git_graph.rs:3913 GitGraph::render_graph_ref_labels
// Ref rows use exactly the canvas scroll math, with highlight bands first.
pub fn (graph &GitGraph) render_graph_ref_labels(cx &Host) UiElement {
	viewport := graph.viewport_rows(cx)
	start := imin(viewport.first, imax(graph.graph_data.commits.len - 1, 0))
	mut head := ?string(none)
	if repo := graph.get_repository(cx) { head = repo.branch_name }
	hover_bg := cx.element_hover.opacity(0.6)
	selected_bg := if graph.rows_focused(cx) { cx.element_selected } else { cx.element_hover }
	target := graph.context_menu_target_index()
	mut elements := []UiElement{}
	// Highlight bands are painted first so labels remain on top.
	for absolute in start .. viewport.end {
		selected := index_is(graph.selected_entry_idx, absolute) || index_is(target, absolute)
		hovered := index_is(graph.hovered_entry_idx, absolute)
		if !selected && !hovered { continue }
		top := f32(absolute - viewport.first) * viewport.row_height - viewport.vertical_offset
		elements << UiElement{
			kind:       'background_band'
			bounds:     Bounds{ y: top, height: viewport.row_height }
			background: if selected {
				selected_bg
			} else {
				hover_bg
			}
			styles:     {
				'position': 'absolute'
				'left':     '0'
				'width':    'full'
			}
		}
	}
	for absolute in start .. viewport.end {
		commit := graph.graph_data.commits[absolute].clone()
		if commit.data.ref_names.len == 0 { continue }
		color := cx.color_for_index(commit.color_idx)
		// Prefer the checked-out branch for the single primary badge. Remaining
		// refs stay accessible through the +N counter instead of overcrowding it.
		mut primary := commit.data.ref_names[0].clone()
		mut is_head := false
		for name in commit.data.ref_names {
			if is_head_ref(name.clone(), head) {
				primary = name.clone()
				is_head = true
				break
			}
		}
		mut row := UiElement{
			kind:     'h_flex'
			styles:   {
				'height':       'full'
				'width':        'full'
				'min_width':    '0'
				'items':        'center'
				'justify':      'start'
				'gap':          '1'
				'padding_left': '1.5'
			}
			children: [graph.render_ref_chip(primary.clone(), color, is_head, absolute, cx.editor_background)]
		}
		mut hidden := []string{}
		for name in commit.data.ref_names { if name != primary { hidden << name.clone() } }
		if hidden.len > 0 { row.children << graph.render_ref_count_chip(hidden, color, absolute) }
		if graph.is_graph_column_visible() {
			row.children << render_dashed_connector(color.opacity(0.5))
		}
		top := f32(absolute - viewport.first) * viewport.row_height - viewport.vertical_offset
		elements << UiElement{
			kind:     'div'
			styles:   {
				'position': 'absolute'
				'left':     '0'
				'width':    'full'
			}
			bounds:   Bounds{ y: top, height: viewport.row_height }
			children: [row]
		}
	}
	return UiElement{
		kind:     'div'
		styles:   {
			'position': 'absolute'
			'inset':    '0'
			'overflow': 'hidden'
		}
		children: elements
		bindings: [UiBinding{ event: 'layout', action: 'record_ref_labels_bounds', weak: WeakEntity{ id: graph.id, kind: .graph } }]
	}
}
