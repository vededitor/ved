module editorelement

import math

fn text_test_style() EditorTextStyle {
	return EditorTextStyle{ font_id: 7, font_size: 12, line_height: 10, color: Color{ l: 1, a: 1 } }
}

// Explicit fake native-shaper samples: positions are fixture data, not a font
// measurement fallback used by the translation.
fn text_test_shape(text string, widths []f32, runs []TextRun) ShapedLine {
	mut glyphs := []TextGlyph{}
	mut offset := 0
	mut x := f32(0)
	for i, ch in text.runes() {
		width := widths[i]
		glyphs << TextGlyph{ index: offset, x: x, advance: width, font_id: 7 }
		x += width
		offset += ch.str().len
	}
	return ShapedLine{ text: text, len: offset, width: x, font_size: 12, ascent: 8, descent: 0, runs: runs.clone(), glyphs: glyphs }
}

fn text_test_add_shape(mut cx ElementContext, text string, widths []f32, runs []TextRun) {
	shape := text_test_shape(text, widths, runs.clone())
	cx.text.shaping_samples << ShapingSample{ text: text, font_size: 12, runs: runs.clone(), line: shape }
}

fn test_text_chunks_preserve_utf8_offsets_across_renderer_replacements() {
	style := text_test_style()
	mut cx := ElementContext{}
	text_test_add_shape(mut cx, 'x', [f32(5)], [text_style_run(&style, 1)])
	text_test_add_shape(mut cx, '\u00a0 ', [f32(6), 3], [text_style_run(&style, 3)])
	cx.text.chunk_renderers << ChunkRendererSample{ id: 9, max_width: 100, line_height: 10, element: UiElement{ id: 'inlay' }, size: PixelSize{8, 6} }
	lines := LineWithInvisibles.from_chunks([
		HighlightedChunk{ text: 'x' },
		HighlightedChunk{ text: '*', replacement: .renderer, renderer_id: 9 },
		HighlightedChunk{ text: '\u00a0 ' },
	], LineBuildInput{ style: style, max_line_count: 1, text_width: 100 }, mut cx)
	assert !cx.text.incomplete
	assert lines.len == 1
	assert lines[0].len == 5
	assert lines[0].width == 22
	assert lines[0].invisibles == [Invisible{.whitespace, 2, 4}, Invisible{.whitespace, 4, 5}]
	assert lines[0].x_for_index(1) == 5
	assert lines[0].x_for_index(2) == 13
	assert lines[0].x_for_index(4) == 19
	assert lines[0].index_for_x(12) == ?int(1)
	assert lines[0].font_id_for_index(1) == none
	assert lines[0].font_id_for_index(2) == ?int(7)
}

fn test_text_max_length_clips_at_utf8_boundary_and_rejects_whole_replacements() {
	style := text_test_style()
	mut cx := ElementContext{}
	text_test_add_shape(mut cx, 'a', [f32(3)], [text_style_run(&style, 1)])
	lines := LineWithInvisibles.from_chunks([HighlightedChunk{ text: 'aéz' }], LineBuildInput{ style: style.clone(), max_line_len: 2 }, mut cx)
	assert lines[0].len == 1
	assert lines[0].fragments[0].line.text == 'a'
	assert !cx.text.incomplete
	second := LineWithInvisibles.from_chunks([
		HighlightedChunk{ text: 'a' },
		HighlightedChunk{ text: 'é', replacement: .text, replacement_text: 'replacement' },
		HighlightedChunk{ text: 'z' },
	], LineBuildInput{ style: style.clone(), max_line_len: 2 }, mut cx)
	assert second[0].len == 1
	assert second[0].fragments.len == 1
	assert cx.text.shape_requests.len == 0
}

fn test_text_soft_wrap_and_inlay_whitespace_are_not_shown_as_real_invisibles() {
	style := text_test_style()
	mut cx := ElementContext{}
	text_test_add_shape(mut cx, '  x \u00a0', [f32(2), 2, 5, 2, 4], [
		text_style_run(&style, 4),
		text_style_run(&style, 2),
	])
	lines := LineWithInvisibles.from_chunks([
		HighlightedChunk{ text: '  x ' },
		HighlightedChunk{ text: '\u00a0', is_inlay: true },
	], LineBuildInput{ style: style.clone(), soft_wrapped_rows: [true] }, mut cx)
	assert lines[0].invisibles == [Invisible{.whitespace, 3, 4}]
	text_test_add_shape(mut cx, ' x', [f32(2), 5], [text_style_run(&style, 2)])
	missing_row := LineWithInvisibles.from_chunks([HighlightedChunk{ text: ' x' }], LineBuildInput{ style: style, missing_rows_are_soft_wrapped: true }, mut cx)
	assert missing_row[0].invisibles.len == 0
}

fn test_text_backgrounds_preserve_overlay_order_and_exclusive_last_row() {
	base := Color{ l: 1, a: 1 }
	red := Color{ h: 0, s: 1, l: 0.5, a: 0.5 }
	blue := Color{ h: f32(2) / 3, s: 1, l: 0.5, a: 0.5 }
	ranges := [
		ColoredPointRange{PointRange{DisplayPoint{0, 0}, DisplayPoint{0, 5}}, red},
		ColoredPointRange{PointRange{DisplayPoint{0, 2}, DisplayPoint{0, 7}}, blue},
	]
	merged := EditorElement.merge_overlapping_ranges(ranges.clone(), base)
	assert merged.len == 3
	assert merged[1].range == PointRange{DisplayPoint{0, 2}, DisplayPoint{0, 5}}
	rgb := text_rgba(merged[1].color)
	assert math.abs(rgb.r - 0.5) < 0.0001
	assert math.abs(rgb.g - 0.25) < 0.0001
	assert math.abs(rgb.b - 0.75) < 0.0001
	rows := EditorElement.bg_segments_per_row(RowRange{0, 3}, [TextPaintSelection{ range: PointRange{DisplayPoint{0, 2}, DisplayPoint{2, 0}}, color: red }], []ColoredPointRange{}, base)
	assert rows.len == 3
	assert rows[0].len == 1 && rows[1].len == 1 && rows[2].len == 0
	assert EditorElement.bg_segments_per_row(RowRange{0, 1}, []TextPaintSelection{}, ranges, base.with_alpha(0.5)).len == 0
}

fn test_text_run_splitting_keeps_decoration_and_fragment_offset() {
	underline := UnderlineStyle{ color: Color{ a: 1 }, thickness: 1, wavy: true }
	run := TextRun{ len: 8, font_id: 19, color: Color{ l: 1, a: 1 }, underline: underline }
	background := Color{ l: 0.5, a: 1 }
	mut cx := ElementContext{}
	cx.text.contrast_samples << ContrastSample{ foreground: run.color, background: background, minimum: 4, result: Color{ a: 1 } }
	split := LineWithInvisibles.split_runs_by_bg_segments([run.clone()], [ColoredPointRange{PointRange{DisplayPoint{0, 5}, DisplayPoint{0, 8}}, background}], 4, 3, mut cx)
	assert split.len == 3
	assert split.map(it.len) == [2, 3, 3]
	assert split[0].color == run.color
	assert split[1].color == Color{ a: 1 }
	assert split[2].color == run.color
	for part in split {
		assert part.font_id == 19
		assert part.underline == ?UnderlineStyle(underline)
	}
	assert !cx.text.incomplete
}

fn test_text_prepaint_consumes_renderer_element_once_and_centers_it() {
	mut line := LineWithInvisibles{ fragments: [LineFragment{ kind: .element, len: 1, size: PixelSize{9, 4}, element: UiElement{ id: 'replacement' } }], width: 9, len: 1 }
	mut cx := ElementContext{}
	mut elements := []UiElement{}
	line.prepaint(10, ScrollPoint{}, ScrollPoint{}, 2, PixelPoint{3, 4}, .left, 100, mut elements, mut cx)
	assert line.fragments[0].element == none
	assert elements.len == 1
	assert elements[0].bounds.origin == PixelPoint{3, 27}
	assert elements[0].bounds.size == PixelSize{9, 4}
}

fn test_text_whitespace_boundary_and_trailing_use_byte_adjacency() {
	line := LineWithInvisibles{
		len:        9
		invisibles: [Invisible{.whitespace, 1, 2}, Invisible{.whitespace, 3, 5},
			Invisible{.whitespace, 5, 6}, Invisible{.tab, 8, 9}]
	}
	assert line.visible_invisible_indices(.none, []PointRange{}, 0).len == 0
	assert line.visible_invisible_indices(.trailing, []PointRange{}, 0) == [3]
	assert line.visible_invisible_indices(.boundary, []PointRange{}, 0) == [2, 1, 3]
	selected := [PointRange{DisplayPoint{0, 1}, DisplayPoint{0, 2}}]
	assert line.visible_invisible_indices(.selection, selected.clone(), 0) == [0]
	assert line.visible_invisible_indices(.boundary, selected, 0) == [0, 2, 1, 3]
}

fn test_text_invisible_markers_center_in_proportional_glyph_width() {
	shape := text_test_shape('a ', [f32(5), 9], []TextRun{})
	line := LineWithInvisibles{ len: 2, width: 14, fragments: [LineFragment{ line: shape }], invisibles: [Invisible{.whitespace, 1, 2}] }
	marker := ShapedLine{ text: '·', len: 2, width: 3, font_size: 12 }
	input := TextPaintInput{ space_invisible: marker, content_width: 14 }
	mut cx := ElementContext{}
	line.draw_invisibles([]PointRange{}, &input, PixelPoint{10, 20}, 0, 0, 10, .all, mut cx)
	assert cx.text.paint_requests.len == 1
	assert cx.text.paint_requests[0].origin == PixelPoint{18, 20}
}

fn test_text_point_diagnostic_anchor_clamps_after_right_bias_and_deduplicates_identity() {
	excerpt := DiagnosticExcerpt{
		buffer_id:            2
		start_offset:         0
		end_offset:           10
		context_start_offset: 2
		context_end_offset:   8
		anchor_points:        [
			DiagnosticAnchorPoint{2, DisplayPoint{3, 0}},
			DiagnosticAnchorPoint{8, DisplayPoint{3, 6}},
		]
	}
	entry := DiagnosticEntry{ start_offset: 1, end_offset: 1, biased_right_offset: 1, diagnostic: DiagnosticInfo{ id: 7, severity: 2 } }
	assert EditorElement.point_diagnostic_anchor(excerpt.clone(), entry.clone()) == ?DisplayPoint(DisplayPoint{3, 0})
	snapshot := PointDiagnosticSnapshot{ buffer_ranges: [DiagnosticBufferRange{ excerpt: excerpt.clone(), entries: [entry.clone()] }], deleted_ranges: [DeletedDiagnosticRange{ anchor_available: true, live_anchor_available: true, excerpt_available: true, live_offset: 1, excerpt: excerpt.clone(), entries: [entry.clone()] }] }
	result := EditorElement.point_diagnostics_in_range(snapshot, PointRange{DisplayPoint{3, 0}, DisplayPoint{3, 0}})
	assert result.len == 1
	assert result[0].point == DisplayPoint{3, 0}
	assert result[0].diagnostic.id == 7
}

fn test_text_point_admission_excludes_folds_and_keeps_highest_severity_per_column() {
	underline := UnderlineStyle{ color: Color{ a: 1 }, thickness: 1 }
	mut line := LineWithInvisibles{}
	line.add_point_diagnostic(PointDiagnostic{4, underline, 2})
	line.add_point_diagnostic(PointDiagnostic{4, underline, 1})
	line.add_point_diagnostic(PointDiagnostic{4, underline, 4})
	assert line.point_diagnostics.len == 1
	assert line.point_diagnostics[0].severity == 1
	e := EditorElement{}
	mut lines := [line]
	excerpt := DiagnosticExcerpt{ start_offset: 0, end_offset: 1, context_end_offset: 1, anchor_points: [DiagnosticAnchorPoint{0, DisplayPoint{0, 0}}] }
	input := PointDiagnosticsInput{ enabled: true, visible_rows: RowRange{0, 1}, query_range: PointRange{DisplayPoint{0, 0}, DisplayPoint{0, 1}}, snapshot: PointDiagnosticSnapshot{ buffer_ranges: [DiagnosticBufferRange{ excerpt: excerpt, entries: [DiagnosticEntry{ diagnostic: DiagnosticInfo{ id: 9, severity: 1 } }] }] }, projections: [DiagnosticProjection{ diagnostic_id: 9, intersects_fold: true, underline: underline }] }
	e.populate_point_diagnostics(input, mut lines)
	assert lines[0].point_diagnostics.len == 1
}

fn test_text_underline_sweep_uses_severity_then_range_ownership_and_clips_mask() {
	warning := UnderlineStyle{ color: Color{ h: 0.2, a: 1 }, thickness: 1 }
	error_style := UnderlineStyle{ color: Color{ h: 0.8, a: 1 }, thickness: 1 }
	mut cx := ElementContext{ content_mask: Bounds{ origin: PixelPoint{1, 0}, size: PixelSize{8, 3} } }
	DiagnosticUnderline.paint_all([
		DiagnosticUnderline{ origin: PixelPoint{0, 1}, width: 10, style: warning, bounds: Bounds{ origin: PixelPoint{0, 1}, size: PixelSize{10, 1} }, span: PixelRange{0, 10}, severity: 2 },
		DiagnosticUnderline{ origin: PixelPoint{2, 1}, width: 3, style: error_style, bounds: Bounds{ origin: PixelPoint{2, 1}, size: PixelSize{3, 1} }, span: PixelRange{2, 5}, severity: 2, is_point: true },
		DiagnosticUnderline{ origin: PixelPoint{4, 1}, width: 3, style: error_style, bounds: Bounds{ origin: PixelPoint{4, 1}, size: PixelSize{3, 1} }, span: PixelRange{4, 7}, severity: 1 },
	], mut cx)
	assert cx.text.paint_requests.len == 3
	assert cx.text.paint_requests[0].style == warning
	assert cx.text.paint_requests[0].exclusions == [PixelRange{0, 1}, PixelRange{4, 10}]
	assert cx.text.paint_requests[1].style == error_style
	assert cx.text.paint_requests[2].exclusions == [PixelRange{0, 7}, PixelRange{9, 10}]
}

fn test_text_points_at_utf8_eof_use_last_glyph_metrics() {
	shape := text_test_shape('é', [f32(5)], []TextRun{})
	style := UnderlineStyle{ color: Color{ a: 1 }, thickness: 1 }
	line := LineWithInvisibles{ len: 2, width: 5, fragments: [LineFragment{ line: shape }], point_diagnostics: [PointDiagnostic{2, style, 1}] }
	mut cx := ElementContext{ content_mask: Bounds{ size: PixelSize{50, 30} } }
	cx.text.underline_paint_samples << UnderlinePaintSample{ input: UnderlinePaintInput{ line: line.fragments[0].line.clone(), line_height: 10, mask: cx.content_mask, scale_factor: 1 }, tail_native_record_id: 71 }
	cx.text.underline_bounds_samples << UnderlineBoundsSample{ origin: PixelPoint{5, 9}, width: 3, style: style, bounds: Bounds{ origin: PixelPoint{5, 9}, size: PixelSize{3, 1} } }
	line.draw(&TextPaintInput{ line_height: 10, em_advance: 3, underline_offset: 7 }, 0, PixelPoint{}, .none, []PointRange{}, mut cx)
	assert !cx.text.incomplete
	assert cx.text.paint_requests.last().kind == 'underline'
	assert cx.text.paint_requests.last().origin == PixelPoint{5, 9}
}

fn test_text_inline_diagnostic_primary_choice_group_filter_and_popover_opacity() {
	mut cx := ElementContext{
		measurements: {
			'diagnostic-0': PixelSize{60, 10}
		}
	}
	e := EditorElement{}
	input := InlineDiagnosticInput{
		enabled:                        true
		max_severity:                   4
		active_group:                   u64(11)
		rows:                           RowRange{0, 1}
		lines:                          [LineWithInvisibles{ width: 20 }]
		content_origin:                 PixelPoint{10, 10}
		line_height:                    10
		em_width:                       5
		padding_columns:                2
		minimum_column_width:           40
		edit_prediction_popover_origin: PixelPoint{200, 15}
		severity_colors:                {
			1: Color{ a: 1 }
			2: Color{ h: 0.1, a: 1 }
		}
		diagnostics:                    [
			InlineDiagnostic{ severity: 1, message: 'non-primary' },
			InlineDiagnostic{ severity: 2, is_primary: true, message: 'primary' },
			InlineDiagnostic{ severity: 1, is_primary: true, group_id: 11, message: 'active group' },
		]
	}
	elements := e.layout_inline_diagnostics(input.clone(), mut cx)
	assert elements.len == 1
	assert elements[0].text == 'primary'
	assert elements[0].bounds.origin == PixelPoint{50, 10}
	assert elements[0].styles['opacity'] == '0.5'
	// Preserve the fractional remainder of a large horizontal scroll before
	// converting back to f32 pixels (casting the scroll first would lose 0.5).
	mut wide := input.clone()
	wide.content_origin.x = 0
	wide.lines = [LineWithInvisibles{ width: 16777216 }]
	wide.padding_columns = 0
	wide.minimum_column_width = 0
	wide.scroll_pixel_position.x = 16777215.5
	wide_elements := e.layout_inline_diagnostics(wide, mut cx)
	assert wide_elements[0].bounds.origin.x == 0.5
}

fn test_text_native_shaping_samples_survive_repeated_reads_and_missing_metrics_are_explicit() {
	style := text_test_style()
	run := text_style_run(&style, 1)
	mut cx := ElementContext{}
	text_test_add_shape(mut cx, 'x', [f32(7)], [run.clone()])
	for _ in 0 .. 2 {
		shape := shape_text_line('x', 12, [run.clone()], mut cx)
		assert shape.width == 7
		assert !shape.pending
	}
	assert cx.text.shaping_samples.len == 1
	missing := shape_text_line('z', 12, [run.clone()], mut cx)
	assert missing.pending
	assert cx.text.incomplete
	assert cx.text.shape_requests.len == 1
	assert cx.text.shape_requests[0].text == 'z'
}

fn test_text_cursor_hover_resolves_local_inlay_glyph_before_native_command_query() {
	shape := text_test_shape('ab', [f32(5), 5], []TextRun{})
	line := LineWithInvisibles{ len: 2, width: 10, fragments: [LineFragment{ line: shape }] }
	bounds := Bounds{ size: PixelSize{20, 10} }
	mut layout := EditorLayout{
		position_map:              PositionMap{
			line_height:       10
			visible_row_range: RowRange{0, 1}
			line_layouts:      [line]
			text_hitbox:       Hitbox{ bounds: bounds }
			content_width:     20
			snapshot:          PositionSnapshot{ line_lengths: [2], inlay_spans: [PointRange{DisplayPoint{0, 1}, DisplayPoint{0, 2}}] }
		}
		visible_display_row_range: RowRange{0, 1}
		content_width:             20
		text:                      TextPaintInput{
			bounds:                          bounds
			hovered_inlay_command_available: true
			hovered_inlay_command_hits:      [
				InlayCommandHitSample{ glyph: DisplayPoint{0, 1}, contains: true },
				InlayCommandHitSample{ glyph: none, contains: false },
			]
		}
	}
	mut e := EditorElement{}
	mut cx := ElementContext{ content_mask: bounds, mouse_position: PixelPoint{6, 2} }
	e.paint_text(mut layout, mut cx)
	first := cx.effects.filter(it.kind == 'window.set_cursor_style')
	assert first.last().text == 'pointing_hand'
	cx.mouse_position = PixelPoint{2, 2}
	e.paint_text(mut layout, mut cx)
	second := cx.effects.filter(it.kind == 'window.set_cursor_style')
	assert second.last().text == 'ibeam'
	assert !cx.text.incomplete
	assert layout.position_map.line_layouts.len == 1
}

fn test_text_native_paint_completions_log_once_and_route_cursor_success() {
	line := text_test_shape('a', [f32(5)], []TextRun{})
	e := EditorElement{ editor_id: 7 }
	mut cx := ElementContext{}
	line.paint(PixelPoint{}, 10, mut cx)
	first := cx.text.paint_requests.last().request_id
	e.complete_text_paint(first, 'native glyph paint failed', mut cx)
	e.complete_text_paint(first, 'duplicate failure', mut cx)
	assert cx.effects.filter(it.kind == 'log.error').len == 1
	assert cx.effects.last().text == 'native glyph paint failed'

	line.paint(PixelPoint{}, 10, mut cx)
	second := cx.text.paint_requests.last().request_id
	cx.line_number_paints[second] = LineNumberPaintContinuation{ editor_id: 7, hitbox_id: 19, cursor_style: 'ibeam' }
	e.complete_text_paint(second, 'line number paint failed', mut cx)
	assert cx.effects.filter(it.kind == 'log.error').len == 2
	assert cx.effects.filter(it.kind == 'window.set_cursor_style').len == 0
	assert cx.line_number_paints.len == 0

	line.paint(PixelPoint{}, 10, mut cx)
	third := cx.text.paint_requests.last().request_id
	cx.line_number_paints[third] = LineNumberPaintContinuation{ editor_id: 7, hitbox_id: 19, cursor_style: 'pointing_hand' }
	e.complete_text_paint(third, none, mut cx)
	e.complete_text_paint(third, 'duplicate success completion', mut cx)
	assert cx.effects.filter(it.kind == 'window.set_cursor_style').len == 1
	assert cx.effects.last().entity_id == 19
	assert cx.effects.last().text == 'pointing_hand'
	assert cx.effects.filter(it.kind == 'log.error').len == 2

	line.paint(PixelPoint{}, 10, mut cx)
	stale := cx.text.paint_requests.last().request_id
	cx.text.paint_pending.clear()
	e.complete_text_paint(stale, 'discarded frame failure', mut cx)
	assert cx.effects.filter(it.kind == 'log.error').len == 2
	assert cx.text.paint_pending.len == 0
}

fn test_text_handler_failure_replays_only_invoked_callbacks_in_source_order() {
	ordinary := UnderlineStyle{ color: Color{ h: 0.2, a: 1 }, thickness: 1 }
	warning := UnderlineStyle{ color: Color{ h: 0.4, a: 1 }, thickness: 1 }
	error_style := UnderlineStyle{ color: Color{ h: 0.8, a: 1 }, thickness: 1 }
	shape := text_test_shape('abc', [f32(4), 4, 4], [
		TextRun{ len: 1, underline: ordinary },
		TextRun{ len: 1, underline: warning },
		TextRun{ len: 1, underline: error_style },
	])
	line := LineWithInvisibles{
		len:                                  3
		width:                                12
		fragments:                            [LineFragment{ line: shape }]
		diagnostic_underline_severity_ranges: [DiagnosticSeverityRange{ range: RowRange{1, 3}, severity: 2 }]
		point_diagnostics:                    [PointDiagnostic{ column: 2, underline: error_style, severity: 1 }]
	}
	input := TextPaintInput{ line_height: 10, em_advance: 3, underline_offset: 9 }
	mut cx := ElementContext{ content_mask: Bounds{ size: PixelSize{40, 30} } }
	line.draw(&input, 0, PixelPoint{}, .none, []PointRange{}, mut cx)
	assert cx.text.incomplete
	assert cx.text.underline_paint_requests.len == 1
	assert cx.text.paint_requests.len == 0
	request := cx.text.underline_paint_requests[0].clone()
	assert request.input.line.text == 'abc'
	assert request.input.mask == cx.content_mask
	assert request.input.scale_factor == 1
	cx.text.underline_paint_samples << UnderlinePaintSample{
		input:                 request.input.clone()
		steps:                 [
			UnderlinePaintStep{ native_record_id: 81, callback: UnderlineCallback{ range: RowRange{0, 1}, origin: PixelPoint{0, 9}, width: 4, style: ordinary } },
			UnderlinePaintStep{ native_record_id: 82, callback: UnderlineCallback{ range: RowRange{1, 2}, origin: PixelPoint{4, 9}, width: 4, style: warning } },
		]
		tail_native_record_id: 83
		// The third glyph failed before its current underline was flushed.
		failure:               'native glyph c failed'
	}
	cx.text.underline_bounds_samples << [
		UnderlineBoundsSample{ origin: PixelPoint{0, 9}, width: 4, style: ordinary, bounds: Bounds{ origin: PixelPoint{0, 9}, size: PixelSize{4, 1} } },
		UnderlineBoundsSample{ origin: PixelPoint{4, 9}, width: 4, style: warning, bounds: Bounds{ origin: PixelPoint{4, 9}, size: PixelSize{4, 1} } },
		UnderlineBoundsSample{ origin: PixelPoint{8, 9}, width: 3, style: error_style, bounds: Bounds{ origin: PixelPoint{8, 9}, size: PixelSize{3, 1} } },
	]
	cx.text.incomplete = false
	cx.effects.clear()
	line.draw(&input, 0, PixelPoint{}, .none, []PointRange{}, mut cx)
	assert !cx.text.incomplete
	assert cx.text.paint_pending.len == 0
	assert cx.text.underline_paint_requests.len == 1
	assert cx.paint_commands.map(it.kind) == ['layer.begin', 'text_handler_segment', 'underline',
		'text_handler_segment', 'text_handler_segment', 'layer.end', 'underline', 'underline']
	segments := cx.text.paint_requests.filter(it.kind == 'text_handler_segment')
	assert segments.map(it.native_record_id) == [u64(81), 82, 83]
	underlines := cx.text.paint_requests.filter(it.kind == 'underline')
	assert underlines.len == 3
	assert underlines[0].origin == PixelPoint{0, 9}
	assert underlines[1].origin == PixelPoint{4, 9}
	// The uninvoked third range contributes no span; the point still paints.
	assert underlines[2].origin == PixelPoint{8, 9}
	assert underlines[2].width == 3
	assert cx.effects.len == 1
	assert cx.effects[0].kind == 'log.error'
	assert cx.effects[0].text == 'native glyph c failed'
	assert segments.last().request_id < cx.effects[0].id
	assert cx.effects[0].id < underlines[1].request_id
	assert cx.text.underline_paint_samples.len == 1
}
