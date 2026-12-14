module editorelement

fn geometry_test_bar() ScrollbarLayout {
	return ScrollbarLayout.new(Hitbox{ id: 9, bounds: Bounds{ origin: PixelPoint{ x: 90 }, size: PixelSize{ width: 10, height: 100 } } }, 100, 1000, 10, 0, 0, true, .vertical)
}

fn test_scrollbar_cursor_limit_keeps_visibility_and_following_suppresses_local() {
	e := EditorElement{}
	mut cx := ElementContext{}
	for i in 0 .. 101 { cx.geometry.local_heads << DisplayPoint{ row: i + 20 } }
	too_many := e.collect_scrollbar_cursors(RowRange{ start: 20, end: 121 }, &cx)
	assert too_many.markers.len == 0
	assert !too_many.any_non_visible
	assert e.collect_scrollbar_cursors(RowRange{ start: 20, end: 120 }, &cx).any_non_visible
	cx.geometry.remote_cursors = [RemoteScrollbarCursor{ head: DisplayPoint{ row: 33 }, collaborator_id: 42 }]
	cx.geometry.leader_id = 42
	cx.geometry.pending_head = DisplayPoint{ row: 999 }
	for _ in 0 .. 2 {
		followed := e.collect_scrollbar_cursors(RowRange{ start: 30, end: 40 }, &cx)
		assert followed.markers.len == 1
		assert !followed.any_non_visible
		assert cx.geometry.leader_id == ?u64(42)
		assert cx.geometry.pending_head == ?DisplayPoint(DisplayPoint{ row: 999 })
	}
}

fn test_scrollbar_auto_visibility_does_not_depend_on_marker_drawing_setting() {
	e := EditorElement{}
	mut cx := ElementContext{}
	cx.geometry.settings.cursors = false
	cx.geometry.local_heads = [DisplayPoint{ row: 50 }]
	info := ScrollbarLayoutInformation{ editor_bounds: Bounds{ size: PixelSize{ width: 100, height: 100 } }, scroll_range: PixelSize{ width: 100, height: 1000 }, glyph_grid_cell: PixelSize{ width: 10, height: 10 } }
	bars := e.layout_scrollbars(&info, PixelPoint{}, ScrollPoint{}, RowRange{ end: 10 }, 0, 100, mut cx) or { panic('missing layout') }
	assert bars.visible
	assert bars.cursor_markers.len == 0
	assert bars.horizontal == none
	assert bars.vertical != none
	cx.geometry.local_heads = [DisplayPoint{ row: 2 }]
	hidden := e.layout_scrollbars(&info, PixelPoint{}, ScrollPoint{}, RowRange{ end: 10 }, 0, 100, mut cx) or { panic('missing track') }
	assert !hidden.visible
	vertical := hidden.vertical or { panic('diagnostic track must remain') }
	assert vertical.thumb_bounds == none
}

fn test_minimap_drag_scale_matches_visible_thumb_motion_with_minimum_size() {
	for total in [f64(75), f64(1700)] {
		for scroll in [f64(0), f64(25)] {
			hitbox := Hitbox{ bounds: Bounds{ size: PixelSize{ width: 30, height: 200 } } }
			top := MinimapLayout.calculate_minimap_top_offset(total, 8, 100, scroll)
			bar := ScrollbarLayout.for_minimap(hitbox, 8, total, 2, scroll, top, true)
			pixels := MinimapLayout.thumb_pixels_per_editor_line(&bar, total, 2) or { panic('thumb must move') }
			before := bar.thumb_bounds or { panic('missing thumb') }
			assert before.size.height >= 25
			after_scroll := scroll + f64(3 / pixels)
			after_top := MinimapLayout.calculate_minimap_top_offset(total, 8, 100, after_scroll)
			after_bar := ScrollbarLayout.for_minimap(hitbox, 8, total, 2, after_scroll, after_top, true)
			after := after_bar.thumb_bounds or { panic('missing thumb') }
			assert geometry_maxf(after.origin.y - before.origin.y - 3, before.origin.y + 3 - after.origin.y) < 0.001
		}
	}
	full := ScrollbarLayout.for_minimap(Hitbox{ bounds: Bounds{ size: PixelSize{ width: 30, height: 200 } } }, 5, 10, 2, 0, 0, true)
	assert MinimapLayout.thumb_pixels_per_editor_line(&full, 10, 2) == none
}

fn test_marker_coalescing_respects_color_gaps_and_column_width() {
	bar := ScrollbarLayout{ hitbox: Hitbox{ bounds: Bounds{ size: PixelSize{ width: 13, height: 100 } } }, text_unit_size: 1 }
	red := Color{ h: 0, a: 1 }
	blue := Color{ h: 0.6, a: 1 }
	quads := bar.marker_quads_for_ranges([
		ColoredRowRange{ start: 1, end: 1, color: red },
		ColoredRowRange{ start: 6, end: 6, color: red },
		ColoredRowRange{ start: 6, end: 7, color: blue },
		ColoredRowRange{ start: 20, end: 20, color: red },
	], 1)
	assert quads.len == 3
	assert quads[0].bounds == Bounds{ origin: PixelPoint{ x: 5, y: 1 }, size: PixelSize{ width: 4, height: 10 } }
	assert quads[1].color == blue
	assert quads[2].bounds.origin.y == 20
}

fn geometry_test_line() LineWithInvisibles {
	return LineWithInvisibles{
		len:       4
		width:     40
		fragments: [LineFragment{
			kind: .text
			line: ShapedLine{
				text:   'abcd'
				len:    4
				width:  40
				glyphs: [TextGlyph{ index: 0, x: 0, advance: 10 },
					TextGlyph{ index: 1, x: 10, advance: 10 },
					TextGlyph{ index: 2, x: 20, advance: 10 },
					TextGlyph{ index: 3, x: 30, advance: 10 }]
			}
		}]
	}
}

fn test_position_map_preserves_inlay_bias_alignment_and_visual_overshoot() {
	positions := PositionMap{
		size:              PixelSize{ width: 100, height: 20 }
		line_height:       20
		em_layout_width:   10
		scroll_position:   ScrollPoint{ x: 1, y: 7 }
		visible_row_range: RowRange{ start: 7, end: 8 }
		line_layouts:      [geometry_test_line()]
		text_align:        .center
		content_width:     100
		content_origin:    PixelPoint{ x: 20 }
		text_hitbox:       Hitbox{ bounds: Bounds{ origin: PixelPoint{ x: 20 }, size: PixelSize{ width: 100, height: 20 } } }
		snapshot:          PositionSnapshot{ line_lengths: [4, 4, 4, 4, 4, 4, 4, 4], clips: [PointClip{ point: DisplayPoint{ row: 7, column: 1 }, left: DisplayPoint{ row: 7 }, right: DisplayPoint{ row: 7, column: 2 }, bias: .left }], inlay_spans: [PointRange{ start: DisplayPoint{ row: 7, column: 1 }, end: DisplayPoint{ row: 7, column: 2 } }] }
	}
	for _ in 0 .. 2 {
		point := positions.point_for_position(PixelPoint{ x: 50, y: 5 })
		assert point.previous_valid == DisplayPoint{ row: 7 }
		assert point.nearest_valid == DisplayPoint{ row: 7, column: 2 }
		assert point.as_valid() == none
		assert positions.inlay_hint_glyph_for_position(PixelPoint{ x: 50, y: 5 }) == ?DisplayPoint(DisplayPoint{ row: 7, column: 1 })
		past := positions.point_for_position(PixelPoint{ x: 120, y: 5 })
		assert past.nearest_valid == DisplayPoint{ row: 7, column: 4 }
		assert past.exact_unclipped == DisplayPoint{ row: 7, column: 8 }
	}
	valid := PointForPosition{ previous_valid: DisplayPoint{ row: 8 }, next_valid: DisplayPoint{ row: 8 }, exact_unclipped: DisplayPoint{ row: 8 } }
	assert !valid.intersects_selection(PointRange{ start: DisplayPoint{ row: 7 }, end: DisplayPoint{ row: 8 } })
}

fn test_cursor_paint_keeps_owned_name_text_and_animation_across_frames() {
	mut cx := ElementContext{}
	mut cursor := CursorLayout.new(PixelPoint{ x: 10, y: 10 }, 8, 20, Color{ a: 1 }, .block, ShapedLine{ text: 'x', len: 1, width: 8 })
	cursor.cursor_name = UiElement{ id: 'name', kind: 'cursor_name', text: 'Peer' }
	cursor.animated_corners = [PixelPoint{ x: 10, y: 10 }, PixelPoint{ x: 18, y: 10 },
		PixelPoint{ x: 18, y: 30 }, PixelPoint{ x: 10, y: 30 }]!
	for _ in 0 .. 2 {
		cursor.paint(PixelPoint{}, mut cx)
		assert geometry_cursor_name(&cursor) != none
		assert geometry_cursor_text(&cursor) != none
		assert geometry_cursor_corners(&cursor) != none
	}
	assert cx.paint_commands.filter(it.kind == 'polygon').len == 2
	assert cx.paint_commands.filter(it.kind == 'element').len == 2
	mut underline := CursorLayout.new(PixelPoint{ x: 3, y: 4 }, 9, 18, Color{}, .underline, none)
	assert underline.bounds(PixelPoint{ x: 10, y: 20 }) == Bounds{ origin: PixelPoint{ x: 13, y: 40 }, size: PixelSize{ width: 9, height: 2 } }
	mut fractional := CursorLayout.new(PixelPoint{ x: 0.4, y: 0.4 }, 8.4, 19.4, Color{}, .block, none)
	fractional.paint(PixelPoint{}, mut cx)
	assert cx.paint_commands.last().bounds == Bounds{ size: PixelSize{ width: 8, height: 19 } }
}

fn test_highlight_disjoint_first_line_produces_separate_closed_paths() {
	mut cx := ElementContext{}
	range := HighlightedRange{
		start_y:       10
		line_height:   20
		corner_radius: 3
		lines:         [
			HighlightedRangeLine{ start_x: 90, end_x: 100 },
			HighlightedRangeLine{ start_x: 10, end_x: 50 },
		]
	}
	range.paint(true, Bounds{}, mut cx)
	assert cx.paint_commands.len == 2
	for command in cx.paint_commands {
		assert command.kind == 'path_fill'
		assert command.path[0].kind == 'move'
		assert command.path[0].position == command.path[command.path.len - 1].position
	}
	assert cx.paint_commands[0].path[0].position.y == 10
	assert cx.paint_commands[1].path[0].position.y == 30
}

fn test_marker_refresh_retains_snapshot_orders_severity_and_cancels_stale_work() {
	e := EditorElement{ editor_id: 1 }
	mut cx := ElementContext{}
	cx.geometry.palette.error = Color{ h: 0.1, a: 1 }
	cx.geometry.palette.warning = Color{ h: 0.2, a: 1 }
	cx.geometry.diagnostics = [
		GeometryDiagnostic{ range: PointRange{ start: DisplayPoint{ row: 3 }, end: DisplayPoint{ row: 3 } }, severity: 1 },
		GeometryDiagnostic{ range: PointRange{ start: DisplayPoint{ row: 3 }, end: DisplayPoint{ row: 3 } }, severity: 2 },
	]
	bar := geometry_test_bar()
	e.refresh_slow_scrollbar_markers(&EditorLayout{}, &bar, mut cx)
	id := cx.geometry.marker_state.pending_refresh
	assert id != 0
	e.refresh_slow_scrollbar_markers(&EditorLayout{}, &bar, mut cx)
	assert cx.geometry.marker_state.pending_refresh == id
	cx.geometry.palette.error = Color{ h: 0.9, a: 1 }
	e.complete_slow_scrollbar_markers(id, mut cx)
	assert cx.geometry.marker_state.markers.len == 2
	assert cx.geometry.marker_state.markers[0].color.h == f32(0.2)
	assert cx.geometry.marker_state.markers[1].color.h == f32(0.1)
	cx.geometry.marker_state.dirty = true
	e.refresh_slow_scrollbar_markers(&EditorLayout{}, &bar, mut cx)
	stale := cx.geometry.marker_state.pending_refresh
	cx.geometry.is_singleton = false
	cx.geometry.allow_git_diff_markers = false
	e.refresh_slow_scrollbar_markers(&EditorLayout{}, &bar, mut cx)
	e.complete_slow_scrollbar_markers(stale, mut cx)
	assert cx.geometry.marker_state.markers.len == 0
	assert cx.geometry.marker_state.pending_refresh == 0
	assert stale !in cx.geometry.marker_refreshes
}

fn test_scrollbar_and_minimap_callbacks_follow_native_hover_and_capture_phase() {
	mut e := EditorElement{ editor_id: 2 }
	mut cx := ElementContext{}
	cx.geometry.settings.diagnostics = .none
	bar := geometry_test_bar()
	mut frame := EditorLayout{ scrollbars_layout: EditorScrollbars{ vertical: bar.clone(), visible: true } }
	e.paint_scrollbars(mut frame, mut cx)
	assert frame.scrollbars_layout == none
	e.handle_scrollbar_mouse(GeometryMouseEvent{ kind: 'down', position: PixelPoint{ x: 95, y: 80 } }, mut cx)
	assert cx.geometry.current_scroll.y == 0 // Geometry alone cannot override native occlusion.
	cx.geometry.hovered_hitboxes = [u64(9)]
	e.handle_scrollbar_mouse(GeometryMouseEvent{ kind: 'down', position: PixelPoint{ x: 95, y: 80 }, capture: true }, mut cx)
	assert cx.geometry.current_scroll.y == 0
	e.handle_scrollbar_mouse(GeometryMouseEvent{ kind: 'down', position: PixelPoint{ x: 95, y: 80 } }, mut cx)
	assert cx.geometry.current_scroll.y > 0
	assert geometry_dragging_axis(&cx.geometry) == ?Axis(.vertical)
	minimap := MinimapLayout{ thumb_layout: ScrollbarLayout{ hitbox: Hitbox{ id: 12, bounds: Bounds{ size: PixelSize{ width: 30, height: 100 } } }, thumb_bounds: Bounds{ size: PixelSize{ width: 30, height: 25 } } }, minimap_line_height: 2, max_scroll_top: 100, minimap_scroll_top: 10, thumb_pixels_per_editor_line: 0.5 }
	mut mini_frame := EditorLayout{ minimap: minimap }
	e.paint_minimap(mut mini_frame, mut cx)
	cx.geometry.hovered_hitboxes = [u64(12)]
	e.handle_minimap_mouse(GeometryMouseEvent{ kind: 'down', position: PixelPoint{ x: 10, y: 80 } }, mut cx)
	assert geometry_is_minimap_dragging(&cx.geometry)
	assert cx.geometry.current_scroll.y == f64(43.75)
	mut empty_frame := EditorLayout{}
	e.paint_scrollbars(mut empty_frame, mut cx)
	e.paint_minimap(mut empty_frame, mut cx)
	assert geometry_scrollbar_callbacks(&cx.geometry) == none
	assert geometry_minimap_callbacks(&cx.geometry) == none
}

fn test_minimap_native_default_font_and_minimum_column_threshold() {
	e := EditorElement{}
	mut cx := ElementContext{}
	cx.geometry.minimap_editor_id = 18
	settings := MinimapSettings{ show: .always, max_width_columns: 80 }
	assert cx.geometry.minimap_font_size == 2
	for _ in 0 .. 2 {
		wide := e.get_minimap_width(&settings, true, 1000, 7, 14, 16, &cx) or { panic('minimap must fit') }
		assert wide == 80
		assert e.get_minimap_width(&settings, true, 100, 7, 14, 16, &cx) == none
		assert cx.geometry.minimap_editor_id == ?u64(18)
	}
	line_height := e.get_minimap_line_height(2, &cx)
	assert line_height > 2.85 && line_height < 2.86
	cx.geometry.line_height_is_relative = false
	assert e.get_minimap_line_height(2, &cx) == 20
}

fn test_highlight_endpoints_keep_scroll_pixel_precision_before_narrowing() {
	// A replacement chunk can place glyphs far along a line. The native
	// coordinate calculation cancels f64 scrolling before narrowing to pixels.
	e := EditorElement{}
	mut cx := ElementContext{}
	line := LineWithInvisibles{
		len:       3
		width:     1000000256
		fragments: [LineFragment{
			kind: .text
			line: ShapedLine{
				text:   'abc'
				len:    3
				width:  1000000256
				glyphs: [TextGlyph{ index: 0, x: 0 }, TextGlyph{ index: 1, x: 1000000000 },
					TextGlyph{ index: 2, x: 1000000128 }]
			}
		}]
	}
	layout := EditorLayout{
		visible_display_row_range: RowRange{ end: 1 }
		content_origin:            PixelPoint{ x: 100 }
		position_map:              PositionMap{
			line_height:           20
			scroll_pixel_position: ScrollPoint{ x: 1000000003.5 }
			line_layouts:          [line]
		}
	}
	e.paint_highlighted_range(PointRange{ start: DisplayPoint{ column: 1 }, end: DisplayPoint{ column: 2 } }, true, Color{}, 0, 5, &layout, mut cx)
	assert cx.paint_commands.len == 1
	assert cx.paint_commands[0].path[0].position.x == f32(224.5)
	assert cx.paint_commands[0].path.any(it.position.x == f32(96.5))
	cx.paint_commands.clear()
	e.paint_highlighted_range(PointRange{ start: DisplayPoint{ column: 1 }, end: DisplayPoint{ row: 1 } }, true, Color{}, 0, 5, &layout, mut cx)
	assert cx.paint_commands.len == 1
	assert cx.paint_commands[0].path[0].position.x == f32(380.5)
	assert cx.paint_commands[0].path.any(it.position.x == f32(96.5))
}
