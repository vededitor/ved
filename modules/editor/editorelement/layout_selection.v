// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

fn layout_min(a f32, b f32) f32 { return if a < b { a } else { b } }

fn layout_max(a f32, b f32) f32 { return if a > b { a } else { b } }

fn layout_min_int(a int, b int) int { return if a < b { a } else { b } }

fn layout_max_int(a int, b int) int { return if a > b { a } else { b } }

fn layout_point_lt(a DisplayPoint, b DisplayPoint) bool {
	return a.row < b.row || (a.row == b.row && a.column < b.column)
}

fn layout_point_le(a DisplayPoint, b DisplayPoint) bool { return a == b || layout_point_lt(a, b) }

fn layout_contains(range PointRange, point DisplayPoint) bool {
	return layout_point_le(range.start, point) && layout_point_lt(point, range.end)
}

fn layout_right(b Bounds) f32 { return b.origin.x + b.size.width }

fn layout_bottom(b Bounds) f32 { return b.origin.y + b.size.height }

fn layout_inside(inner Bounds, outer Bounds) bool {
	return inner.origin.x >= outer.origin.x && inner.origin.y >= outer.origin.y && layout_right(inner) <= layout_right(outer) && layout_bottom(inner) <= layout_bottom(outer)
}

fn layout_intersects(a Bounds, b Bounds) bool {
	return a.origin.x < layout_right(b) && layout_right(a) > b.origin.x && a.origin.y < layout_bottom(b) && layout_bottom(a) > b.origin.y
}

fn layout_union(a Bounds, b Bounds) Bounds {
	x := layout_min(a.origin.x, b.origin.x)
	y := layout_min(a.origin.y, b.origin.y)
	return Bounds{ origin: PixelPoint{ x: x, y: y }, size: PixelSize{ width: layout_max(layout_right(a), layout_right(b)) - x, height: layout_max(layout_bottom(a), layout_bottom(b)) - y } }
}

fn layout_color(color Color) string {
	return 'hsla(${color.h * 360},${color.s * 100}%,${color.l * 100}%,${color.a})'
}

fn layout_effect(kind string, data map[string]string, mut cx ElementContext) {
	cx.emit(HostEffect{ kind: kind, editor_id: cx.editor.id, data: data })
}

fn layout_measure(mut element UiElement, available PixelSize, mut cx ElementContext) PixelSize {
	size := cx.measure_element(&element, available)
	element.bounds.size = size
	return size
}

fn layout_place(mut element UiElement, origin PixelPoint, mut cx ElementContext) {
	element.bounds.origin = origin
	cx.prepaint_element(mut element, origin)
}

fn layout_defer(mut element UiElement, origin PixelPoint, priority int, mut cx ElementContext) {
	layout_place(mut element, origin, mut cx)
	cx.emit(HostEffect{
		kind:     'window.defer_draw'
		bounds:   element.bounds
		position: origin
		data:     {
			'element_id': element.id
			'priority':   priority.str()
		}
	})
	cx.paint(PaintCommand{
		kind:    'deferred_element'
		bounds:  element.bounds
		element: element.clone()
		data:    {
			'priority': priority.str()
		}
	})
}

// Rust L117: breakpoints take precedence over active and diff row styling.
pub fn LineNumberStyle.new(active bool, breakpoint bool, diff ?DiffHunkStatus) LineNumberStyle {
	if breakpoint { return .breakpoint }
	if active { return .active }
	if status := diff {
		if status.kind == .added { return .diff_added }
		if status.kind == .deleted { return .diff_deleted }
	}
	return .inactive
}

pub fn (style LineNumberStyle) color(theme &LayoutTheme) Color {
	return match style {
		.breakpoint { theme.debugger_accent }
		.diff_added { theme.version_control_added }
		.diff_deleted { theme.version_control_deleted }
		.active { theme.editor_active_line_number }
		.inactive { theme.editor_line_number }
	}
}

// Rust L268. The host supplies the display-map conversion results; cursor
// adjustment, visual-line expansion and active-row boundaries remain local.
pub fn SelectionLayout.new(input SelectionInput, line_mode bool, cursor_offset bool, shape CursorShape, map_snapshot &PositionSnapshot, newest bool, local bool, name ?string) SelectionLayout {
	mut range := input.range
	mut head := input.head
	if !line_mode {
		if contiguous := input.contiguous_range {
			range = contiguous
			// Anchor bias can place the head across an inlay excluded by the highlight.
			head = if input.reversed { range.start } else { range.end }
		}
	}
	mut active := input.active_rows
	if line_mode { range = input.expanded_line_range }
	if cursor_offset && range.start != range.end && !input.reversed {
		if head.column > 0 {
			head = map_snapshot.clip_point(DisplayPoint{ row: head.row, column: head.column - 1 }, .left)
		} else if head.row > 0 {
			head = map_snapshot.clip_point(DisplayPoint{ row: head.row - 1, column: map_snapshot.line_len(head.row - 1) }, .left)
			// Clipping past a multibuffer divider may move the head another row up.
			range.end = DisplayPoint{ row: head.row + 1, column: 0 }
			active.end = head.row
		}
	}
	return SelectionLayout{ id: input.id, head: head, cursor_shape: shape, is_newest: newest, is_local: local, range: range, active_rows: active, user_name: name }
}

pub fn (e &EditorElement) layout_selections(frame &LayoutFrame, host &SelectionHost) SelectionsOutput {
	mut selection_output := SelectionsOutput{}
	if !host.editor_available { return SelectionsOutput{} }
	if host.show_local {
		mut locals := []SelectionLayout{}
		for input in host.local {
			newest := input.id == host.newest_id
			item := SelectionLayout.new(input.clone(), host.line_mode, host.cursor_offset, host.cursor_shape, &host.map, newest, host.leader_id == none, none)
			if newest { selection_output.newest_head = item.head }
			first := layout_max_int(item.active_rows.start, frame.visible_rows.start)
			last := layout_min_int(item.active_rows.end, frame.visible_rows.end)
			if first <= last {
				for row in first .. last + 1 {
					mut spec := selection_output.active_rows[row] or { LineHighlightSpec{} }
					spec.selection = spec.selection || input.range.start != input.range.end
					selection_output.active_rows[row] = spec
				}
			}
			locals << item
		}
		mut color := host.current_color
		if !host.focused { color.selection.a *= 0.5 }
		selection_output.groups << SelectionGroup{ color: color, selections: locals }
		if host.dragging && !host.hide_drop_cursor {
			if drop := host.drop_cursor {
				if layout_point_lt(drop.range.start, host.dragged_range.start) || layout_point_lt(host.dragged_range.end, drop.range.end) {
					item := SelectionLayout.new(drop.clone(), false, host.cursor_offset, .bar, &host.map, false, false, none)
					selection_output.groups << SelectionGroup{ color: host.absent_color, selections: [item] }
				}
			}
		}
	}
	if host.collaboration {
		// Following uses the leader's color; remote leader selections are not doubled.
		if leader_color := host.leader_color {
			if selection_output.groups.len > 0 { selection_output.groups[0].color = leader_color }
		}
		mut replicas := map[u64]int{}
		for input in host.remote {
			if leader := host.leader_id {
				if leader == input.collaborator_id { continue }
			}
			name := if host.show_cursor_names || input.hovered {
				input.user_name
			} else {
				?string(none)
			}
			item := SelectionLayout.new(input.clone(), input.line_mode, host.cursor_offset, input.cursor_shape, &host.map, false, false, name)
			if index := replicas[input.replica_id] {
				selection_output.groups[index].selections << item
			} else {
				replicas[input.replica_id] = selection_output.groups.len
				selection_output.groups << SelectionGroup{ color: input.color, selections: [item] }
			}
		}
	} else if !host.focused && host.show_cursor_when_unfocused {
		mut items := []SelectionLayout{}
		for input in host.unfocused {
			items << SelectionLayout.new(input.clone(), input.line_mode, host.cursor_offset, input.cursor_shape, &host.map, false, false, none)
		}
		selection_output.groups << SelectionGroup{ color: host.current_color, selections: items }
	}
	return selection_output.clone()
}

pub fn (e &EditorElement) layout_navigation_overlays(frame &LayoutFrame, host &LayoutHost, mut cx ElementContext) []NavigationLabelLayout {
	mut sets := host.overlays.clone()
	sets.sort(a.key < b.key)
	mut result := []NavigationLabelLayout{}
	for set in sets {
		for label in set.labels {
			if placed := EditorElement.layout_navigation_label(label, frame, editor_font_size(&e.style.text, cx.rem_size), mut cx) {
				result << placed
			}
		}
	}
	return result
}

pub fn EditorElement.layout_navigation_label(label NavigationLabel, frame &LayoutFrame, font_size f32, mut cx ElementContext) ?NavigationLabelLayout {
	if label.point.row < frame.visible_rows.start || label.point.row >= frame.visible_rows.end {
		return none
	}
	index := label.point.row - frame.visible_rows.start
	if index >= frame.line_layouts.len { return none }
	line := &frame.line_layouts[index]
	column := layout_min_int(label.point.column, line.len)
	x := line.x_for_index(column) + line.alignment_offset(frame.text_align, frame.text_bounds.size.width) - f32(frame.scroll_pixels.x) + label.x_offset
	y := f32((f64(label.point.row) - frame.scroll_position.y) * f64(frame.line_height))
	origin := PixelPoint{ x: frame.content_origin.x + x, y: frame.content_origin.y + y }
	text_size := layout_max(font_size * layout_max(label.scale_factor, 0), 1)
	mut element := UiElement{
		kind:   'navigation_label'
		text:   label.text.clone()
		styles: {
			'text_size':                 text_size.str()
			'text_color':                layout_color(label.color)
			'line_height':               frame.line_height.str()
			'block_mouse_except_scroll': 'true'
		}
	}
	layout_measure(mut element, PixelSize{}, mut cx)
	layout_place(mut element, origin, mut cx)
	return NavigationLabelLayout{ element: element, origin: origin }
}

fn layout_cursor_grapheme(point DisplayPoint, host &CursorHost) ?string {
	for glyph in host.graphemes { if glyph.point == point { return glyph.text.clone() } }
	if host.empty_buffer { return host.placeholder_grapheme }
	return none
}

fn layout_is_ascii_whitespace(text string) bool {
	for b in text.bytes() { if b !in [u8(9), 10, 11, 12, 13, 32] { return false } }
	return true
}

pub fn (e &EditorElement) layout_visible_cursors(frame &LayoutFrame, groups []SelectionGroup, row_block_types map[int]bool, host &LayoutHost, mut cx ElementContext) []CursorLayout {
	mut result := []CursorLayout{}
	mut handled := []string{}
	mut request_frame := false
	mut autoscroll := ?Bounds(none)
	animate := host.cursors.animation_enabled && !host.cursors.reduce_motion
	if animate {
		newest := if !host.cursors.leader_present && cursor_shape_supports_cursor_animation(host.cursors.cursor_shape) {
			host.cursors.newest_id.str()
		} else {
			''
		}
		layout_effect('cursor_animations.reconcile_newest_selection', {
			'selection_id': newest
		}, mut cx)
	} else {
		layout_effect('cursor_animations.clear', map[string]string{}, mut cx)
	}
	for group in groups {
		for selection in group.selections {
			point := selection.head
			if (selection.is_local && !host.cursors.show_local) || point.row < frame.visible_rows.start || point.row >= frame.visible_rows.end || (row_block_types[point.row] or { false }) {
				continue
			}
			index := point.row - frame.visible_rows.start
			if index < 0 || index >= frame.line_layouts.len { continue }
			line := &frame.line_layouts[index]
			align := line.alignment_offset(frame.text_align, frame.text_bounds.size.width)
			x0 := line.x_for_index(point.column) + align
			x1 := line.x_for_index(point.column + 1) + align
			mut cell_width := x1 - x0
			if cell_width == 0 { cell_width = frame.em_advance }
			mut block_width := cell_width
			mut block_text := ?ShapedLine(none)
			mut redacted := false
			for range in frame.redacted_ranges {
				if layout_contains(range, point) {
					redacted = true
					break
				}
			}
			if selection.cursor_shape == .block && !redacted {
				if text := layout_cursor_grapheme(point, &host.cursors) {
					font_id := line.font_id_for_index(point.column) or { e.style.text.font_id }
					mut color := host.theme.editor_background
					// Translucent editor backgrounds need an opaque inverse block-cursor glyph.
					if color.a < 0.75 {
						color = Color{ l: if host.theme.dark { f32(0) } else { f32(1) }, a: 1 }
					}
					shape := shape_text_line(text.clone(), line.font_size, [TextRun{ len: text.len, font_id: font_id, font_features: e.style.text.font_features.clone(), color: color }], mut cx)
					if !layout_is_ascii_whitespace(text) {
						block_width = layout_max(block_width, shape.width)
					}
					block_text = shape
				}
			}
			x := x0 - f32(frame.scroll_pixels.x)
			y := f32((f64(point.row) - frame.scroll_position.y) * f64(frame.line_height))
			if selection.is_newest {
				cx.emit(HostEffect{ kind: 'editor.set_newest_cursor_pixel_position', position: PixelPoint{ x: frame.text_bounds.origin.x + x + block_width / 2, y: frame.text_bounds.origin.y + y + frame.line_height / 2 } })
				if host.cursors.autoscroll_containing_element {
					left := frame.text_bounds.origin.x + f32(math.max(f64(point.column) - frame.scroll_position.x - 3, f64(0)) * f64(frame.em_width))
					top := frame.text_bounds.origin.y + f32(math.max(f64(point.row) - frame.scroll_position.y - 3, f64(0)) * f64(frame.line_height))
					right := frame.text_bounds.origin.x + f32((f64(point.column) - frame.scroll_position.x + 4) * f64(frame.em_width))
					bottom := frame.text_bounds.origin.y + f32((f64(point.row) - frame.scroll_position.y + 4) * f64(frame.line_height))
					autoscroll = Bounds{ origin: PixelPoint{ x: left, y: top }, size: PixelSize{ width: right - left, height: bottom - top } }
				}
			}
			mut cursor := CursorLayout.new(PixelPoint{ x: x, y: y }, block_width, frame.line_height, group.color.cursor, selection.cursor_shape, block_text)
			name := if value := selection.user_name {
				?CursorName(CursorName{ string: value.clone(), color: e.style.background, is_top_row: point.row == 0 })
			} else {
				?CursorName(none)
			}
			cursor.layout(frame.content_origin, name, mut cx)
			if selection.is_local && cursor_shape_supports_cursor_animation(selection.cursor_shape) && animate {
				handled << selection.id.str()
				cx.emit(HostEffect{
					kind:   'cursor_animations.update'
					bounds: cursor.bounds(frame.content_origin)
					data:   {
						'selection_id': selection.id.str()
						'row':          point.row.str()
						'column':       point.column.str()
					}
					values: [frame.scroll_position.x, frame.scroll_position.y, frame.scroll_pixels.x,
						frame.scroll_pixels.y, f64(frame.line_height), f64(frame.em_advance)]
				})
				for animation in host.cursors.animation_results {
					if animation.id == selection.id && animation.corners.len == 4 {
						cursor.animated_corners = [animation.corners[0], animation.corners[1],
							animation.corners[2], animation.corners[3]]!
						request_frame = true
					}
				}
			} else if selection.is_local && animate {
				layout_effect('cursor_animations.remove', {
					'selection_id': selection.id.str()
				}, mut cx)
			}
			result << cursor
		}
	}
	if animate {
		layout_effect('cursor_animations.capture_newest_state', map[string]string{}, mut cx)
		layout_effect('cursor_animations.retain', {
			'selection_ids': handled.join(',')
		}, mut cx)
		if request_frame {
			layout_effect('window.request_animation_frame', map[string]string{}, mut cx)
		}
	}
	if bounds := autoscroll {
		cx.emit(HostEffect{ kind: 'window.request_autoscroll', bounds: bounds })
	}
	return result
}
