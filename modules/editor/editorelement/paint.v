// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

fn paint_row_highlight(first int, last int, highlight LineHighlight, top f32, bottom f32, layout &EditorLayout, mut cx ElementContext) {
	x := if highlight.include_gutter {
		layout.hitbox.bounds.left()
	} else {
		layout.position_map.text_hitbox.bounds.left()
	}
	width := if highlight.include_gutter {
		layout.hitbox.bounds.size.width
	} else {
		layout.position_map.text_hitbox.bounds.size.width
	}
	y := layout.hitbox.bounds.top() + f32((f64(first) - layout.position_map.scroll_position.y) * layout.position_map.line_height)
	cx.paint(PaintCommand{
		kind:          'quad'
		bounds:        Bounds{ origin: PixelPoint{x, y}, size: PixelSize{width, f32(last - first + 1) * layout.position_map.line_height} }
		color:         highlight.background
		border_color:  highlight.border or { Color{} }
		border_top:    if highlight.border != none { top } else { 0 }
		border_bottom: if highlight.border != none { bottom } else { 0 }
	})
}

// Rust L5117: active rows merge by selection occupancy; custom adjacent row
// highlights share borders so stacked ranges do not draw a double-width seam.
pub fn (mut e EditorElement) paint_background(mut layout EditorLayout, mut cx ElementContext) {
	cx.paint(PaintCommand{ kind: 'fill', bounds: layout.gutter_hitbox.bounds, color: cx.color('editor_gutter_background') })
	cx.paint(PaintCommand{ kind: 'fill', bounds: layout.position_map.text_hitbox.bounds, color: e.style.background })
	if layout.mode !in [.full, .minimap] { return }
	show_active := layout.mode == .minimap || cx.editor.show_active_line_background
	mut rows := layout.ui.active_rows.keys()
	rows.sort()
	mut index := 0
	for index < rows.len {
		first := rows[index]
		mut last := first
		selected := layout.ui.active_rows[first].selection
		index++
		for index < rows.len && rows[index] == last + 1 && layout.ui.active_rows[rows[index]].selection == selected {
			last = rows[index]
			index++
		}
		if !show_active || selected || cx.frame.current_line_highlight == .none { continue }
		range := match cx.frame.current_line_highlight {
			.gutter { PixelRange{layout.hitbox.bounds.left(), layout.gutter_hitbox.bounds.right()} }
			.line {
				PixelRange{layout.position_map.text_hitbox.bounds.left(), layout.position_map.text_hitbox.bounds.right()}
			}
			else { PixelRange{layout.hitbox.bounds.left(), layout.hitbox.bounds.right()} }
		}
		cx.paint(PaintCommand{ kind: 'fill', color: cx.color('editor_active_line_background'), bounds: Bounds{ origin: PixelPoint{range.start, layout.hitbox.bounds.top() + f32((f64(first) - layout.position_map.scroll_position.y) * layout.position_map.line_height)}, size: PixelSize{range.end - range.start, f32(last - first + 1) * layout.position_map.line_height} } })
	}
	mut highlighted := layout.highlighted_rows.keys()
	highlighted.sort()
	mut i := 0
	for i < highlighted.len {
		first := highlighted[i]
		mut last := first
		highlight := layout.highlighted_rows[first]
		top := if i > 0 && highlighted[i - 1] + 1 == first { f32(0) } else { f32(1) }
		i++
		for i < highlighted.len && highlighted[i] == last + 1 && layout.highlighted_rows[highlighted[i]] == highlight {
			last = highlighted[i]
			i++
		}
		bottom := if i < highlighted.len && highlighted[i] == last + 1 { f32(0) } else { f32(1) }
		paint_row_highlight(first, last, highlight, top, bottom, layout, mut cx)
	}
	for guide in layout.ui.wrap_guides {
		cx.paint(PaintCommand{ kind: 'fill', color: cx.color(if guide.active {
			'editor_active_wrap_guide'
		} else {
			'editor_wrap_guide'
		}), bounds: pixel_snap_bounds(Bounds{ origin: PixelPoint{guide.x, layout.position_map.text_hitbox.bounds.top()}, size: PixelSize{1, layout.position_map.text_hitbox.bounds.size.height} }, cx) })
	}
}

fn pixel_snap_bounds(bounds Bounds, cx &ElementContext) Bounds {
	x := cx.pixel_snap(bounds.left())
	y := cx.pixel_snap(bounds.top())
	return Bounds{ origin: PixelPoint{x, y}, size: PixelSize{cx.pixel_snap(bounds.size.width), cx.pixel_snap(bounds.size.height)} }
}

// Rust L5290. Indent-aware alpha constants remain fixed as in the source.
pub fn (mut e EditorElement) paint_indent_guides(mut layout EditorLayout, mut cx ElementContext) {
	for guide in layout.ui.indent_guides {
		accent := if cx.frame.indent_accents.len > 0 {
			cx.frame.indent_accents[guide.depth % cx.frame.indent_accents.len]
		} else {
			Color{}
		}
		line_color := match guide.settings.coloring {
			.disabled { ?Color(none) }
			.fixed {
				?Color(cx.color(if guide.active {
					'editor_indent_guide_active'
				} else {
					'editor_indent_guide'
				}))
			}
			.indent_aware { ?Color(accent.with_alpha(if guide.active { f32(0.4) } else { f32(0.2) })) }
		}
		background := if guide.settings.background_coloring == .indent_aware {
			?Color(accent.with_alpha(if guide.active { f32(0.2) } else { f32(0.1) }))
		} else {
			?Color(none)
		}
		mut indicator_width := f32(0)
		if requested_width := guide.settings.visible_line_width(guide.active) {
			if color := line_color {
				indicator_width = requested_width
				cx.paint(PaintCommand{ kind: 'fill', color: color, bounds: pixel_snap_bounds(Bounds{ origin: guide.origin, size: PixelSize{indicator_width, guide.length} }, cx) })
			}
		}
		if color := background {
			cx.paint(PaintCommand{ kind: 'fill', color: color, bounds: pixel_snap_bounds(Bounds{ origin: guide.origin.add(PixelPoint{indicator_width, 0}), size: PixelSize{guide.single_indent_width - indicator_width, guide.length} }, cx) })
		}
	}
}

pub fn (mut e EditorElement) paint_line_numbers(mut layout EditorLayout, mut cx ElementContext) {
	cx.emit(HostEffect{ kind: 'window.set_cursor_style', entity_id: layout.gutter_hitbox.id, text: 'arrow' })
	for _, number in layout.ui.line_numbers {
		for segment in number.segments {
			if hitbox := segment.hitbox {
				if !cx.editor.singleton && hitbox.id in cx.geometry.hovered_hitboxes {
					line := e.shape_line_number(segment.shaped_line.text.clone(), cx.color('editor_hover_line_number'), mut cx)
					if line.pending { continue }
					line.paint(hitbox.bounds.origin, layout.position_map.line_height, mut cx)
				} else {
					if segment.shaped_line.pending { continue }
					segment.shaped_line.paint(hitbox.bounds.origin, layout.position_map.line_height, mut cx)
				}
				// Native text paint can fail. The source logs that failure and
				// skips the cursor-style change; the completion below owns this
				// decision after the native renderer reports its actual result.
				paint_id := cx.text.paint_requests.last().request_id
				cx.line_number_paints[paint_id] = LineNumberPaintContinuation{ editor_id: e.editor_id, hitbox_id: hitbox.id, cursor_style: if cx.editor.singleton {
					'ibeam'
				} else {
					'pointing_hand'
				} }
			}
		}
	}
}

pub fn EditorElement.gutter_strip_width(line_height f32, cx &ElementContext) f32 {
	if custom := cx.frame.git_gutter_width { return custom }
	return f32(math.floor(0.275 * line_height))
}

pub fn EditorElement.deleted_marker_base_width(custom ?f32, line_height f32) f32 {
	if width := custom {
		scaled := width * (f32(0.35) / 0.275)
		if scaled <= 0 { return 0 }
		boost := f32(math.max(0, 1 - width / (0.275 * line_height)))
		return scaled + line_height * 0.2 * boost
	}
	return f32(math.floor(0.275 * line_height * (f32(0.35) / 0.275)))
}

// Rust L5567. A multibuffer marker ends at the first excerpt/header block,
// while an empty deleted range is centered on the row boundary.
pub fn (e &EditorElement) diff_hunk_bounds(frame &LayoutFrame, hunk &DisplayDiffHunk, cx &ElementContext) Bounds {
	scroll_top := frame.scroll_position.y * frame.line_height
	mut width := EditorElement.gutter_strip_width(frame.line_height, cx)
	mut start_y := f32(f64(hunk.rows.start) * frame.line_height - scroll_top)
	mut end_row := hunk.rows.end
	mut height := frame.line_height
	if hunk.folded { /* A folded hunk occupies exactly one display line. */
	} else if hunk.status.kind == .deleted && hunk.rows.is_empty() {
		start_y = f32(f64(hunk.rows.start) * f64(frame.line_height) - f64(frame.line_height / 2) - scroll_top)
		width = EditorElement.deleted_marker_base_width(cx.frame.git_gutter_width, frame.line_height)
	} else {
		for block in cx.layout.blocks.blocks {
			if block.row >= hunk.rows.start && block.row < end_row && block.kind in [
				.excerpt_boundary,
				.buffer_header,
			] {
				end_row = block.row
			}
		}
		height = f32(f64(end_row) * frame.line_height - scroll_top) - start_y
	}
	return Bounds{ origin: frame.gutter_bounds.origin.add(PixelPoint{0, start_y}), size: PixelSize{width, height} }
}

fn (cx &ElementContext) line_number_paint_snapshot(request_id u64) ?LineNumberPaintContinuation {
	if pending := cx.line_number_paints[request_id] { return pending.clone() }
	return none
}

pub fn (e &EditorElement) complete_line_number_paint(request_id u64, failure ?string, mut cx ElementContext) {
	pending := cx.line_number_paint_snapshot(request_id) or { return }
	cx.line_number_paints.delete(request_id)
	cx.text.paint_pending.delete(request_id)
	if pending.editor_id != e.editor_id || !cx.editor.alive { return }
	if message := failure {
		cx.emit(HostEffect{ kind: 'log.error', text: message.clone() })
		return
	}
	cx.emit(HostEffect{ kind: 'window.set_cursor_style', entity_id: pending.hitbox_id, text: pending.cursor_style.clone() })
}

pub fn (e &EditorElement) diff_hunk_hollow(status DiffHunkStatus, mut cx ElementContext) bool {
	key := '${status.kind}:${status.secondary}'
	if staged := cx.frame.staged_statuses[key] { return !staged == cx.frame.unstaged_hollow }
	cx.frame.request_pending = true
	cx.emit(HostEffect{ kind: 'diff_renderer.render_hunk_as_staged', editor_id: e.editor_id, text: key })
	return false
}

pub fn (mut e EditorElement) paint_gutter_diff_hunks(mut layout EditorLayout, split_side ?SplitSide, mut cx ElementContext) {
	for entry in layout.ui.hunks {
		hunk := &entry.hunk
		mut bounds := Bounds{}
		mut status := DiffHunkStatus{ kind: hunk.status.kind, secondary: hunk.status.secondary }
		mut color := cx.color('version_control_modified')
		mut radius := f32(0)
		if hunk.folded {
			bounds = e.diff_hunk_bounds(&layout.frame, hunk, cx)
			status = DiffHunkStatus{ kind: .modified }
		} else {
			hitbox := entry.hitbox or { continue }
			bounds = hitbox.bounds
			if side := split_side {
				color = cx.color(if side == .left {
					'version_control_deleted'
				} else {
					'version_control_added'
				})
			} else {
				color = cx.color(match status.kind {
					.added { 'version_control_added' }
					.modified { 'version_control_modified' }
					.deleted { 'version_control_deleted' }
				})
			}
			if status.kind == .deleted && hunk.rows.is_empty() {
				bounds.origin.x -= bounds.size.width
				bounds.size.width *= 2
				radius = layout.position_map.line_height
			}
		}
		// Flatten translucent hunks against the editor background, preventing
		// native elements below them from showing through.
		background := cx.color('editor_background')
		flattened := blend_text_background(background, color)
		hollow := e.diff_hunk_hollow(status, mut cx)
		cx.paint(PaintCommand{
			kind:          'quad'
			bounds:        bounds
			corner_radius: radius
			color:         if hollow {
				blend_text_background(background, color.opacity(0.3))
			} else {
				flattened
			}
			border_width:  if hollow { f32(1) } else { f32(0) }
			border_color:  flattened
		})
	}
}

pub fn (mut e EditorElement) paint_gutter_indicators(mut layout EditorLayout, mut cx ElementContext) {
	for item in layout.ui.crease_toggles { cx.paint_element(&item) }
	for item in layout.ui.expand_toggles { cx.paint_element(&item.element) }
	for item in layout.bookmarks { cx.paint_element(&item) }
	for item in layout.breakpoints { cx.paint_element(&item) }
	for item in layout.test_indicators { cx.paint_element(&item) }
	if item := (&layout).diff_review_button { cx.paint_element(&item) }
}

pub fn (mut e EditorElement) paint_gutter_highlights(mut layout EditorLayout, mut cx ElementContext) {
	if !layout.all_diff_hunks_expanded {
		for hunk in layout.ui.hunks {
			if hitbox := hunk.hitbox {
				cx.emit(HostEffect{ kind: 'window.set_cursor_style', entity_id: hitbox.id, text: 'pointing_hand' })
			}
		}
	}
	if layout.show_git_diff_gutter { e.paint_gutter_diff_hunks(mut layout, e.split_side, mut cx) }
	for highlight in layout.highlighted_gutter_ranges {
		start := if highlight.range.start.row < layout.visible_display_row_range.start {
			layout.visible_display_row_range.start - 1
		} else {
			highlight.range.start.row
		}
		end := if highlight.range.end.row > layout.visible_display_row_range.end {
			layout.visible_display_row_range.end + 1
		} else {
			highlight.range.end.row
		}
		y := layout.gutter_hitbox.bounds.top() + f32(f64(start) * layout.position_map.line_height - layout.position_map.scroll_pixel_position.y)
		bottom := layout.gutter_hitbox.bounds.top() + f32(f64(end + 1) * layout.position_map.line_height - layout.position_map.scroll_pixel_position.y)
		cx.paint(PaintCommand{ kind: 'fill', color: highlight.color, corner_radius: 0.05 * layout.position_map.line_height, bounds: Bounds{ origin: PixelPoint{layout.gutter_hitbox.bounds.left(), y}, size: PixelSize{0.275 * layout.position_map.line_height, bottom - y} } })
	}
}

pub fn (mut e EditorElement) paint_blamed_display_rows(mut layout EditorLayout, mut cx ElementContext) {
	items := layout.ui.blamed_rows.clone()
	layout.ui.blamed_rows.clear()
	for item in items { cx.paint_element(&item) }
}

pub fn (e &EditorElement) paint_highlighted_range(range PointRange, fill bool, color Color, corner_radius f32, line_end_overshoot f32, layout &EditorLayout, mut cx ElementContext) {
	if range.is_empty() { return }
	start := int(math.max(range.start.row, layout.visible_display_row_range.start))
	end := int(math.min(if range.end.column == 0 { range.end.row } else { range.end.row + 1 }, layout.visible_display_row_range.end))
	mut lines := []HighlightedRangeLine{}
	for row in start .. end {
		index := row - layout.visible_display_row_range.start
		if index < 0 || index >= layout.position_map.line_layouts.len { continue }
		line := &layout.position_map.line_layouts[index]
		align := line.alignment_offset(layout.text_align, layout.content_width)
		scroll_x := layout.position_map.scroll_pixel_position.x
		start_x := if row == range.start.row {
			layout.content_origin.x + f32(f64(line.x_for_index(range.start.column) + align) - scroll_x)
		} else {
			layout.content_origin.x + align - f32(scroll_x)
		}
		end_x := if row == range.end.row {
			layout.content_origin.x + f32(f64(line.x_for_index(range.end.column) + align) - scroll_x)
		} else {
			f32(f64(layout.content_origin.x + line.width + align + line_end_overshoot) - scroll_x)
		}
		lines << HighlightedRangeLine{ start_x: start_x, end_x: end_x }
	}
	highlight := HighlightedRange{ color: color, line_height: layout.position_map.line_height, corner_radius: corner_radius, start_y: layout.content_origin.y + f32((f64(start) - layout.position_map.scroll_position.y) * layout.position_map.line_height), lines: lines }
	highlight.paint(fill, layout.position_map.text_hitbox.bounds, mut cx)
}

pub fn (mut e EditorElement) paint_navigation_overlays(mut layout EditorLayout, mut cx ElementContext) {
	for label in layout.ui.navigation { cx.paint_element(&label.element) }
}

pub fn (mut e EditorElement) paint_document_colors(mut layout EditorLayout, mut cx ElementContext) {
	if colors := (&layout).document_colors {
		if colors.mode in [.none, .inlay] { return }
		for color in colors.ranges {
			e.paint_highlighted_range(color.range, colors.mode == .background, color.color, 0, layout.line_end_overshoot(), layout, mut cx)
		}
	}
}

pub fn (mut e EditorElement) paint_cursors(mut layout EditorLayout, mut cx ElementContext) {
	for mut cursor in layout.ui.cursors { cursor.paint(layout.content_origin, mut cx) }
}

pub fn (mut e EditorElement) paint_inline_diagnostics(mut layout EditorLayout, mut cx ElementContext) {
	items := layout.inline_diagnostics.clone()
	layout.inline_diagnostics.clear()
	for _, item in items { cx.paint_element(&item) }
}

pub fn (mut e EditorElement) paint_inline_blame(mut layout EditorLayout, mut cx ElementContext) {
	if item := layout.ui.inline_blame { cx.paint_element(&item.element) }
	layout.ui.inline_blame = none
}

pub fn (mut e EditorElement) paint_inline_code_actions(mut layout EditorLayout, mut cx ElementContext) {
	if item := layout.ui.inline_code_actions { cx.paint_element(&item) }
	layout.ui.inline_code_actions = none
}

pub fn (mut e EditorElement) paint_diff_hunk_controls(mut layout EditorLayout, mut cx ElementContext) {
	items := layout.ui.diff_controls.elements.clone()
	layout.ui.diff_controls.elements.clear()
	for item in items { cx.paint_element(&item) }
}

pub fn (mut e EditorElement) paint_spacer_blocks(mut layout EditorLayout, mut cx ElementContext) {
	blocks := layout.ui.blocks.spacer_blocks.clone()
	layout.ui.blocks.spacer_blocks.clear()
	previous := cx.content_mask
	mut bounds := layout.hitbox.bounds
	bounds.origin.x += layout.gutter_hitbox.bounds.size.width
	cx.content_mask = previous.intersect(bounds)
	for block in blocks { cx.paint_element(&block.element) }
	cx.content_mask = previous
}

pub fn (mut e EditorElement) paint_non_spacer_blocks(mut layout EditorLayout, mut cx ElementContext) {
	blocks := layout.ui.blocks.non_spacer_blocks.clone()
	layout.ui.blocks.non_spacer_blocks.clear()
	previous := cx.content_mask
	for block in blocks {
		if !block.overlaps_gutter {
			mut bounds := layout.hitbox.bounds
			bounds.origin.x += layout.gutter_hitbox.bounds.size.width
			cx.content_mask = previous.intersect(bounds)
		}
		cx.paint_element(&block.element)
		cx.content_mask = previous
	}
}

pub fn (mut e EditorElement) paint_edit_prediction_popover(mut layout EditorLayout, mut cx ElementContext) {
	if item := (&layout).edit_prediction_popover { cx.paint_element(&item) }
}

pub fn (mut e EditorElement) paint_mouse_context_menu(mut layout EditorLayout, mut cx ElementContext) {
	if item := (&layout).mouse_context_menu { cx.paint_element(&item) }
}

pub fn (e &EditorElement) shape_line_number(text string, color Color, mut cx ElementContext) ShapedLine {
	run := TextRun{ len: text.len, font_id: e.style.text.font_id, font_features: e.style.text.font_features.clone(), color: color }
	return shape_text_line(text, editor_font_size(&e.style.text, cx.rem_size), [run], mut cx)
}
