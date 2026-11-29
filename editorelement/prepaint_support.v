// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

fn frame_rows(snapshot &FrameSnapshot, rows RowRange) []LayoutRowInfo {
	mut result := []LayoutRowInfo{}
	for row in rows.start .. rows.end {
		if row >= 0 && row < snapshot.rows.len { result << snapshot.rows[row].clone() }
	}
	return result
}

fn update_selection_buffer_inputs(snapshot &FrameSnapshot, mut cx ElementContext) {
	mut selected := []u64{}
	mut anchors := map[u64]string{}
	if cx.editor.singleton {
		if newest := snapshot.newest_selection_anchor {
			anchors[newest.buffer_id] = newest.anchor.clone()
		}
	} else {
		// The source only removes adjacent duplicate IDs while visiting every
		// selection range. Preserve that order rather than globally sorting.
		for range in snapshot.selected_buffer_ranges {
			for id in range.buffer_ids {
				if selected.len == 0 || selected.last() != id { selected << id }
			}
		}
		mut newest_ids := map[u64]u64{}
		for anchor in snapshot.selection_anchors {
			if anchor.buffer_id !in newest_ids || anchor.selection_id > newest_ids[anchor.buffer_id] {
				newest_ids[anchor.buffer_id] = anchor.selection_id
				anchors[anchor.buffer_id] = anchor.anchor.clone()
			}
		}
	}
	cx.layout.blocks.selected_buffer_ids = selected
	cx.layout.blocks.latest_selection_anchors = anchors
}

fn frame_text_selections(groups []SelectionGroup) []TextPaintSelection {
	mut result := []TextPaintSelection{}
	for group in groups {
		for selection in group.selections {
			result << TextPaintSelection{ range: selection.range, color: group.color.selection, is_local: selection.is_local }
		}
	}
	return result
}

fn (snapshot &FrameSnapshot) document_color_snapshot() ?DocumentColors {
	if colors := snapshot.document_colors { return colors.clone() }
	return none
}

fn (layout &EditorLayout) scrollbar_snapshot() ?EditorScrollbars {
	if bars := layout.scrollbars_layout { return bars.clone() }
	return none
}

fn (host &FrameHost) frozen_snapshot() ?FrozenScrollState { return host.frozen_scroll_state }

fn (host &FrameHost) sticky_headers_snapshot() ?StickyHeaders {
	if value := host.sticky_headers { return value.clone() }
	return none
}

fn (host &FrameHost) sticky_buffer_snapshot() ?UiElement {
	if value := host.sticky_buffer_header { return value.clone() }
	return none
}

fn (host &FrameHost) prediction_snapshot() ?UiElement {
	if value := host.edit_prediction_popover { return value.clone() }
	return none
}

fn (host &FrameHost) mouse_menu_snapshot() ?UiElement {
	if value := host.mouse_context_menu { return value.clone() }
	return none
}

fn (e &EditorElement) frame_highlighted_rows(snapshot &FrameSnapshot, rows RowRange, mut cx ElementContext) map[int]LineHighlight {
	mut highlights := snapshot.highlighted_rows.clone()
	for row in rows.start .. rows.end {
		if row < 0 || row >= snapshot.rows.len { continue }
		if status := snapshot.rows[row].diff_status {
			if status.kind == .modified {
				cx.emit(HostEffect{ kind: 'debug.error', text: 'modified diff status for row info' })
				continue
			}
			prefix := if status.kind == .added {
				'editor_diff_hunk_added'
			} else {
				'editor_diff_hunk_deleted'
			}
			hollow := e.diff_hunk_hollow(status, mut cx)
			if row !in highlights {
				highlights[row] = LineHighlight{ background: cx.color(prefix + if hollow {
					'_hollow_background'
				} else {
					'_background'
				}), border: if hollow {
					?Color(cx.color(prefix + '_hollow_border'))
				} else {
					?Color(none)
				}, include_gutter: true }
			}
		}
	}
	if drag := snapshot.diff_review_drag_rows {
		// The native drag snapshot is inclusive at both ends, unlike row spans.
		for row in drag.start .. drag.end + 1 {
			if row !in highlights {
				highlights[row] = LineHighlight{ background: cx.color('editor_active_line_background'), border: cx.color('border_focused'), include_gutter: true }
			}
		}
	}
	return highlights
}

fn update_renderer_widths(lines []LineWithInvisibles, mut cx ElementContext) bool {
	mut changed := false
	for line in lines {
		for fragment in line.fragments {
			if fragment.kind != .element { continue }
			previous := cx.editor.renderer_widths[fragment.id] or { f32(-1) }
			if previous != fragment.size.width {
				changed = true
				cx.editor.renderer_widths[fragment.id] = fragment.size.width
			}
		}
	}
	if changed {
		cx.emit(HostEffect{ kind: 'editor.update_renderer_widths', editor_id: cx.editor.id, widths: cx.editor.renderer_widths.clone() })
		consume_snapshot_update('renderer_widths', mut cx)
	}
	return changed
}

fn (e &EditorElement) longest_blame_width(mut cx ElementContext) f32 {
	if !cx.layout.inline.blame_inline_enabled || !cx.frame.inline_blame_location_inline { return 0 }
	if element := (&cx.frame).longest_line_blame {
		measured := cx.measure_element(&element, PixelSize{})
		return measured.width + cx.frame.inline_blame_padding * cx.metrics.em_advance
	}
	return 0
}

fn sticky_header_height(layout &EditorLayout, frame &LayoutFrame, cx &ElementContext) f32 {
	mut height := f32(0)
	if sticky := layout.sticky_headers {
		if sticky.lines.len > 0 { height = sticky.lines.last().offset + frame.line_height }
	}
	if layout.sticky_buffer_header != none || (cx.frame.buffer_headers_enabled && cx.frame.sticky_header_excerpt_id != none) {
		full := f32(cx.frame.file_header_height) * frame.line_height
		mut offset := full
		for block in layout.ui.blocks.non_spacer_blocks {
			if !block.is_buffer_header { continue }
			if row := block.row {
				if f64(row) > frame.scroll_position.y {
					max_row := int(math.max(0, row - cx.frame.file_header_height))
					slide := f32(math.max(0, frame.scroll_position.y - f64(max_row))) * frame.line_height
					offset = f32(math.max(0, full - slide))
					break
				}
			}
		}
		height += offset - cx.frame.header_bottom_padding
	}
	return height
}

fn (e &EditorElement) layout_frame_gutter_controls(frame &LayoutFrame, snapshot &FrameSnapshot, mut layout EditorLayout, mut cx ElementContext) {
	mut host := cx.layout.clone()
	gutter := layout_gutter(frame, &host)
	if cx.frame.gutter_runnables {
		layout.test_indicators = e.layout_run_indicators(&gutter, &host, mut cx)
	}
	show_bookmarks := snapshot.show_bookmarks or { cx.frame.gutter_bookmarks }
	show_breakpoints := snapshot.show_breakpoints or { cx.frame.gutter_breakpoints }
	mut run_rows := map[int]bool{}
	mut breakpoint_rows := map[int]bool{}
	for item in host.run_indicators { run_rows[item.row] = true }
	for item in host.breakpoints { breakpoint_rows[item.row] = true }
	host.bookmarks = host.bookmarks.filter(it.row !in run_rows && it.row !in breakpoint_rows)
	if show_bookmarks { layout.bookmarks = e.layout_bookmarks(&gutter, &host, mut cx) }
	host.breakpoints = host.breakpoints.filter(it.row !in run_rows)
	if show_breakpoints { layout.breakpoints = e.layout_breakpoints(&gutter, &host, mut cx) }
	if item := host.hover_gutter_item {
		mut occupied := item.row in run_rows || item.row in breakpoint_rows
		for bookmark in host.bookmarks { if bookmark.row == item.row { occupied = true } }
		if !occupied && (show_bookmarks || show_breakpoints) {
			if button := e.layout_gutter_hover_button(&gutter, item.clone(), mut cx) {
				layout.breakpoints << button
			}
		}
	}
	if indicator := e.should_render_diff_review_button(frame, &host) {
		available := frame.gutter.left_padding - (frame.gutter_strip_width + frame.gutter.blame_width)
		widest := int(math.max(1, host.settings.widest_line_number)).str().len
		row_digits := if row := indicator.buffer_row { (row + 1).str().len } else { 0 }
		wide := (widest >= host.settings.min_line_number_digits && row_digits == widest) || frame.gutter.right_padding == 0
		width := available + if wide { f32(0) } else { frame.em_width } - 6
		cx.emit(HostEffect{ kind: 'editor.render_diff_review_button', editor_id: e.editor_id, values: [
			f64(indicator.row),
			f64(width),
		] })
		if element := (&cx.frame).diff_review_button {
			layout.diff_review_button = gutter.prepaint_button(element.clone(), indicator.row, mut cx)
		} else {
			cx.frame.request_pending = true
		}
	}
}
