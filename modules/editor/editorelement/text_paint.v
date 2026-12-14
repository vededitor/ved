// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

fn text_frame_input(layout &EditorLayout) TextPaintInput {
	mut input := layout.text.clone()
	input.lines = layout.position_map.line_layouts.clone()
	input.content_origin = layout.content_origin
	input.scroll_position = layout.position_map.scroll_position
	input.scroll_pixel_position = layout.position_map.scroll_pixel_position
	input.line_height = layout.position_map.line_height
	input.em_advance = layout.position_map.em_advance
	input.visible_rows = layout.visible_display_row_range
	input.text_align = layout.text_align
	input.content_width = layout.content_width
	return input
}

pub fn (line &LineWithInvisibles) draw(input &TextPaintInput, row int, content_origin PixelPoint, whitespace_setting WhitespaceSetting, selections []PointRange, mut cx ElementContext) {
	line.draw_with_custom_offset(input, row, content_origin, input.line_height * f32(f64(row) - input.scroll_position.y), whitespace_setting, selections, mut cx)
}

// Rust L7914: diagnostic ranges normally paint with the shaped line. When point
// diagnostics exist we intercept underline spans, split them by diagnostic
// severity and arbitrate their final physical pixels with the point markers.
pub fn (line &LineWithInvisibles) draw_with_custom_offset(input &TextPaintInput, row int, content_origin PixelPoint, line_y f32, whitespace_setting WhitespaceSetting, selections []PointRange, mut cx ElementContext) {
	mut origin := content_origin.add(PixelPoint{line.alignment_offset(input.text_align, input.content_width) - f32(input.scroll_pixel_position.x), line_y})
	mut points := line.point_diagnostics.filter(it.column <= line.len)
	points.sort(a.column < b.column)
	has_points := points.len > 0
	mut point_ix := 0
	mut underlines := []DiagnosticUnderline{}
	mut diagnostic_ix := 0
	mut fragment_start := 0
	mut end_underline_offset := input.underline_offset
	for fragment in line.fragments {
		fragment_len := if fragment.kind == .text { fragment.line.len } else { fragment.len }
		fragment_width := if fragment.kind == .text {
			fragment.line.width
		} else {
			fragment.size.width
		}
		if fragment.kind == .text {
			shape := &fragment.line
			if has_points {
				prepared := text_prepare_underline_paint(shape, origin, input.line_height, mut cx) or { return }
				// GPUI's paint layer surrounds its glyphs and the immediate
				// callback draws. Diagnostic spans stay deferred until the sweep.
				cx.paint(PaintCommand{ kind: 'layer.begin' })
				for step in prepared.steps {
					text_replay_underline_segment(step.native_record_id, &prepared.input, mut cx)
					native := step.callback
					underline_origin := native.origin
					bounds := text_underline_bounds(underline_origin, native.width, native.style, mut cx)
					if bounds.is_empty() { continue }
					source_range := if shape.text.len == shape.len {
						RowRange{fragment_start + native.range.start, fragment_start + native.range.end}
					} else {
						RowRange{fragment_start, fragment_start + shape.len}
					}
					if source_range.is_empty() {
						text_paint_underline(underline_origin, native.width, native.style, []PixelRange{}, mut cx)
						continue
					}
					mut start := source_range.start
					mut span_start := bounds.left()
					for start < source_range.end {
						for diagnostic_ix < line.diagnostic_underline_severity_ranges.len && line.diagnostic_underline_severity_ranges[diagnostic_ix].range.end <= start {
							diagnostic_ix++
						}
						mut end := source_range.end
						mut has_severity := false
						mut severity := 0
						if diagnostic_ix < line.diagnostic_underline_severity_ranges.len {
							entry := line.diagnostic_underline_severity_ranges[diagnostic_ix]
							if entry.range.start <= start {
								end = if entry.range.end < end { entry.range.end } else { end }
								has_severity = true
								severity = entry.severity
							} else {
								end = if entry.range.start < end { entry.range.start } else { end }
							}
						}
						mut span_end := bounds.right()
						if end != source_range.end {
							x := origin.x + shape.x_for_index(end - fragment_start)
							native_bound := text_underline_bounds(PixelPoint{x, underline_origin.y}, 0, native.style, mut cx)
							span_end = f32(math.max(span_start, math.min(bounds.right(), native_bound.left())))
						}
						if span_start < span_end {
							if has_severity {
								underlines << DiagnosticUnderline{ origin: underline_origin, width: native.width, style: native.style, bounds: bounds, span: PixelRange{span_start, span_end}, severity: severity }
							} else {
								text_paint_underline(underline_origin, native.width, native.style, [
									PixelRange{bounds.left(), span_start},
									PixelRange{span_end, bounds.right()},
								], mut cx)
							}
						}
						start = end
						span_start = span_end
					}
				}
				text_replay_underline_segment(prepared.tail_native_record_id, &prepared.input, mut cx)
				cx.paint(PaintCommand{ kind: 'layer.end' })
				if failure := prepared.failure {
					cx.emit(HostEffect{ kind: 'log.error', text: failure.clone() })
				}
			} else {
				shape.paint(origin, input.line_height, mut cx)
			}
		}
		fragment_end := fragment_start + fragment_len
		if has_points {
			has_glyphs := fragment.kind == .text && fragment.line.glyphs.len > 0
			underline_offset := if has_glyphs {
				text_underline_offset(input.line_height, fragment.line.ascent, fragment.line.descent)
			} else {
				input.underline_offset
			}
			if fragment_len > 0 || fragment_width != 0 || has_glyphs {
				end_underline_offset = underline_offset
			}
			for point_ix < points.len && points[point_ix].column < fragment_end {
				diagnostic := points[point_ix]
				mut x := f32(0)
				if fragment.kind == .text {
					index := if fragment.line.text.len == fragment.line.len {
						diagnostic.column - fragment_start
					} else {
						0
					}
					x = fragment.line.x_for_index(index)
				}
				underlines << DiagnosticUnderline.point(diagnostic, origin.add(PixelPoint{x, underline_offset}), input.em_advance, mut cx)
				point_ix++
			}
		}
		origin.x += fragment_width
		fragment_start = fragment_end
	}
	for point_ix < points.len {
		underlines << DiagnosticUnderline.point(points[point_ix], origin.add(PixelPoint{0, end_underline_offset}), input.em_advance, mut cx)
		point_ix++
	}
	line.draw_invisibles(selections, input, content_origin, line_y, row, input.line_height, whitespace_setting, mut cx)
	DiagnosticUnderline.paint_all(underlines, mut cx)
}

pub fn (line &LineWithInvisibles) draw_background(input &TextPaintInput, row int, content_origin PixelPoint, mut cx ElementContext) {
	line_y := input.line_height * f32(f64(row) - input.scroll_position.y)
	mut origin := content_origin.add(PixelPoint{line.alignment_offset(input.text_align, input.content_width) - f32(input.scroll_pixel_position.x), line_y})
	for fragment in line.fragments {
		if fragment.kind == .text {
			text_native_paint('text_background', &fragment.line, origin, input.line_height, mut cx)
			origin.x += fragment.line.width
		} else {
			origin.x += fragment.size.width
		}
	}
}

// This helper intentionally preserves the source's paint order, including its
// manual redraw of the left neighbor and selection-triggered boundary marks.
pub fn (line &LineWithInvisibles) visible_invisible_indices(setting WhitespaceSetting, selections []PointRange, row int) []int {
	mut indices := []int{}
	match setting {
		.none {}
		.all {
			for i in 0 .. line.invisibles.len { indices << i }
		}
		.selection {
			for i, invisible in line.invisibles {
				point := DisplayPoint{row, invisible.line_start_offset}
				for range in selections {
					if range.contains(point) {
						indices << i
						break
					}
				}
			}
		}
		.trailing {
			mut previous := line.len
			for i := line.invisibles.len - 1; i >= 0; i-- {
				invisible := line.invisibles[i]
				if previous != invisible.line_end_offset { break }
				previous = invisible.line_start_offset
				indices << i
			}
		}
		.boundary {
			mut has_last := false
			mut last_render := false
			mut last_end := 0
			mut last_index := 0
			for i, invisible in line.invisibles {
				start := invisible.line_start_offset
				end := invisible.line_end_offset
				should_render := invisible.kind == .tab || (has_last && last_end == start)
				if should_render || start == 0 || end == line.len {
					indices << i
					if has_last && !last_render && last_end == start { indices << last_index }
				}
				point := DisplayPoint{row, start}
				for range in selections {
					if range.contains(point) {
						indices << i
						break
					}
				}
				has_last = true
				last_render = should_render
				last_end = end
				last_index = i
			}
		}
	}
	return indices
}

// Rust L8164: center each marker in its actual glyph advance, including
// proportional fonts and multi-byte whitespace; never assume an em-width cell.
pub fn (line &LineWithInvisibles) draw_invisibles(selections []PointRange, input &TextPaintInput, content_origin PixelPoint, line_y f32, row int, line_height f32, setting WhitespaceSetting, mut cx ElementContext) {
	origin := content_origin.add(PixelPoint{line.alignment_offset(input.text_align, input.content_width) - f32(input.scroll_pixel_position.x), line_y})
	for i in line.visible_invisible_indices(setting, selections, row) {
		invisible := line.invisibles[i]
		symbol := if invisible.kind == .tab {
			input.tab_invisible.clone()
		} else {
			input.space_invisible.clone()
		}
		x := line.x_for_index(invisible.line_start_offset)
		glyph_width := f32(math.max(0, line.x_for_index(invisible.line_end_offset) - x))
		offset := f32(math.max(0, glyph_width - symbol.width)) / 2
		symbol.paint(origin.add(PixelPoint{x + offset, 0}), line_height, mut cx)
	}
}

// Rust L5925: preserve cursor-style precedence and the complete text paint
// order. Native paint requests reference typed records in TextHost.
pub fn (mut e EditorElement) paint_text(mut layout EditorLayout, mut cx ElementContext) {
	input := text_frame_input(&layout)
	previous_mask := cx.content_mask
	cx.content_mask = previous_mask.intersect(input.bounds)
	cx.paint(PaintCommand{ kind: 'content_mask.push', bounds: input.bounds })
	mut cursor := 'ibeam'
	if input.drag_ready {
		if input.drag_elapsed_ms >= input.drag_delay_ms {
			cursor = 'drag_copy'
		} else {
			cursor = ''
		}
	} else if input.dragging {
		cursor = 'drag_copy'
	} else if input.hovered_links {
		cursor = 'pointing_hand'
	} else if !input.modifiers_modified && input.hovered_inlay_command_available {
		glyph := layout.position_map.inlay_hint_glyph_for_position(cx.mouse_position)
		if text_inlay_command_contains(&input, glyph, mut cx) { cursor = 'pointing_hand' }
	}
	if cursor.len > 0 {
		cx.emit(HostEffect{ kind: 'window.set_cursor_style', text: cursor, bounds: input.bounds })
	}
	e.paint_lines_background(mut layout, mut cx)
	selections := e.paint_highlights(mut layout, mut cx)
	e.paint_document_colors(mut layout, mut cx)
	e.paint_lines(selections, mut layout, mut cx)
	e.paint_redactions(mut layout, mut cx)
	e.paint_navigation_overlays(mut layout, mut cx)
	e.paint_cursors(mut layout, mut cx)
	e.paint_inline_diagnostics(mut layout, mut cx)
	e.paint_inline_blame(mut layout, mut cx)
	e.paint_inline_code_actions(mut layout, mut cx)
	e.paint_diff_hunk_controls(mut layout, mut cx)
	for trailer in input.crease_trailers { cx.paint_element(&trailer) }
	cx.paint(PaintCommand{ kind: 'content_mask.pop', bounds: previous_mask })
	cx.content_mask = previous_mask
}

fn text_inlay_command_contains(input &TextPaintInput, glyph ?DisplayPoint, mut cx ElementContext) bool {
	for sample in input.hovered_inlay_command_hits {
		if sample.glyph == glyph { return sample.contains }
	}
	mut points := []DisplayPoint{}
	if value := glyph { points << value }
	cx.emit(HostEffect{ kind: 'editor.hovered_inlay_command_contains_glyph', points: points })
	cx.text.incomplete = true
	return false
}

pub fn (mut e EditorElement) paint_highlights(mut layout EditorLayout, mut cx ElementContext) []PointRange {
	input := text_frame_input(&layout)
	mut ranges := []PointRange{}
	cx.paint(PaintCommand{ kind: 'layer.begin' })
	for highlight in input.highlighted_ranges {
		e.paint_highlighted_range(highlight.range, true, highlight.color, 0, 0.15 * input.line_height, &layout, mut cx)
	}
	radius := if input.rounded_selection { f32(0.15) * input.line_height } else { f32(0) }
	for selection in input.selections {
		e.paint_highlighted_range(selection.range, true, selection.color, radius, radius * 2, &layout, mut cx)
		if selection.is_local && !selection.range.is_empty() { ranges << selection.range }
	}
	cx.paint(PaintCommand{ kind: 'layer.end' })
	return ranges
}

pub fn (mut e EditorElement) paint_lines(selections []PointRange, mut layout EditorLayout, mut cx ElementContext) {
	input := text_frame_input(&layout)
	for i, line in input.lines {
		line.draw(&input, input.visible_rows.start + i, input.content_origin, input.whitespace_setting, selections, mut cx)
	}
	for element in input.line_elements { cx.paint_element(&element) }
}

pub fn (mut e EditorElement) paint_lines_background(mut layout EditorLayout, mut cx ElementContext) {
	input := text_frame_input(&layout)
	for i, line in input.lines {
		line.draw_background(&input, input.visible_rows.start + i, input.content_origin, mut cx)
	}
}

pub fn (mut e EditorElement) paint_redactions(mut layout EditorLayout, mut cx ElementContext) {
	input := text_frame_input(&layout)
	if input.redacted_ranges.len == 0 { return }
	// A softer than perfect black, from rgb(0x0e1111).
	color := text_hsla(TextRgba{f32(14) / 255, f32(17) / 255, f32(17) / 255, 1})
	cx.paint(PaintCommand{ kind: 'layer.begin' })
	for range in input.redacted_ranges {
		e.paint_highlighted_range(range, true, color, 0, layout.line_end_overshoot(), &layout, mut cx)
	}
	cx.paint(PaintCommand{ kind: 'layer.end' })
}
