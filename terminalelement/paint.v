// SPDX-License-Identifier: GPL-3.0-or-later
module terminalelement

import time

pub fn paint(element &TerminalElement, bounds Bounds, mut layout LayoutState, global_id ?u64, inspector_id ?u64) {
	started := time.sys_mono_now()
	call(&element.host, Command{ op: .begin_mask, bounds: bounds })
	defer { call(&element.host, Command{ op: .end_mask }) }
	view := snapshot(&element.host, .view, element.terminal_view.id, 0, 0)
	window := snapshot(&element.host, .window, 0, element.focus.id, layout.hitbox.id)
	mut origin := layout.dimensions.bounds.origin
	origin.y -= view.view.scroll_top
	origin = Point{ x: floor32(origin.x * window.window.scale_factor) / window.window.scale_factor, y: floor32(origin.y * window.window.scale_factor) / window.window.scale_factor }
	mut cursor_bounds := ?Bounds(none)
	if cursor := layout.ime_cursor_bounds { cursor_bounds = translated(cursor, origin) }
	handler := TerminalInputHandler{ terminal_view: clone_native(&element.terminal_view), workspace: element.workspace.clone(), cursor_bounds: cursor_bounds, host: clone_host(&element.host) }
	register_mouse_listeners(element, &layout.hitbox, layout.content_mode, view.view.mouse_input_mode)
	if window.window.secondary_modifier && bounds_contains(bounds, window.window.mouse_position) && view.view.hovers.len > 0 {
		call(&element.host, Command{ op: .cursor_pointer, target: layout.hitbox.id })
	} else {
		call(&element.host, Command{ op: .cursor_ibeam, target: layout.hitbox.id })
	}
	original_cursor := layout.cursor.clone()
	tooltips := Natives{ values: layout.hyperlink_tooltip.clone() }
	block_elements := Natives{ values: layout.block_below_cursor_element.clone() }
	layout.cursor.clear()
	layout.hyperlink_tooltip.clear()
	layout.block_below_cursor_element.clear()
	call(&element.host, Command{ op: .begin_paint, target: element.interactivity.owner.id, other: layout.hitbox.id, bounds: bounds, global_id: global_id, inspector_id: inspector_id })
	defer { call(&element.host, Command{ op: .end_paint, target: element.interactivity.owner.id }) }
	bind_input(&element.host, element.focus.id, handler)
	bind(&element.host, Callback{ kind: .modifiers, host: clone_host(&element.host), terminal: [clone_native(&element.terminal)], mouse_mode: view.view.mouse_input_mode })
	for rect in layout.rects { layout_rect_paint(rect, origin, layout.dimensions, &element.host) }
	for range in layout.relative_highlighted_ranges {
		lines := to_highlighted_range_lines(range.range, layout, origin)
		if lines.present {
			settings := snapshot(&element.host, .settings, 0, 0, 0)
			radius := if settings.settings.rounded_selection {
				f32(0.15) * layout.dimensions.line_height
			} else {
				f32(0)
			}
			call(&element.host, Command{ op: .paint_highlight, position: Point{ y: lines.start_y }, line_height: layout.dimensions.line_height, lines: lines.lines.clone(), color: range.color, value: radius, boolean: true, bounds: bounds })
		}
	}
	text_started := time.sys_mono_now()
	for batch in layout.batched_text_runs {
		batched_paint(&batch, origin, layout.dimensions, &element.host)
	}
	for block in layout.block_element_rects {
		block_rect_paint(block, origin, layout.dimensions, &element.host)
	}
	text_elapsed := time.sys_mono_now() - text_started
	if view.view.marked_text.len > 0 && view.view.marked_text[0].len > 0 {
		if ime := layout.ime_cursor_bounds {
			paint_marked_text(&element.host, &view.view.marked_text[0], translated(ime, origin).origin, layout)
		}
	}
	if element.cursor_visible && view.view.marked_text.len == 0 && original_cursor.len > 0 {
		cursor := &original_cursor[0]
		mut text_id := u64(0)
		if cursor.text.len > 0 { text_id = cursor.text[0].owner.id }
		call(&element.host, Command{ op: .paint_cursor, bounds: cursor.bounds, position: origin, color: cursor.color, cursor_shape: cursor.shape, target: text_id })
	}
	for native in block_elements.values {
		call(&element.host, Command{ op: .paint_element, target: native.id })
	}
	for native in tooltips.values {
		call(&element.host, Command{ op: .paint_element, target: native.id })
	}
	call(&element.host, Command{ op: .log_paint, text: 'Terminal paint: {} text runs, {} rects, text paint took {:?}, total paint took {total_paint_time:?}', count_a: u64(layout.batched_text_runs.len), count_b: u64(layout.rects.len), duration_ns: text_elapsed, total_duration_ns: time.sys_mono_now() - started })
}

fn paint_marked_text(host &Host, text &string, position Point, layout &LayoutState) {
	window := snapshot(host, .window, 0, 0, 0)
	mut style := layout.base_text_style.clone()
	style.underline = Decoration{ color: style.color, thickness: 1 }
	line := shape_line(host, ShapeRequest{ text: text.clone(), font_size: length_pixels(style.font_size, window.window.rem_size), style: TextRun{ len: u64(text.len), font: style.font.clone(), color: style.color, underline: style.underline } })
	call(host, Command{ op: .paint_quad, bounds: Bounds{ origin: position, size: Size{ width: line.width, height: layout.dimensions.line_height } }, color: layout.background_color })
	paint_shaped(host, &line, position, layout.dimensions.line_height)
}
