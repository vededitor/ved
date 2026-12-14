module editorelement

fn layout_test_frame() LayoutFrame {
	return LayoutFrame{ editor_width: 180, visible_rows: RowRange{ start: 0, end: 10 }, line_height: 20, em_width: 8, em_advance: 8, text_bounds: Bounds{ size: PixelSize{ width: 200, height: 200 } }, editor_bounds: Bounds{ size: PixelSize{ width: 220, height: 200 } }, gutter_bounds: Bounds{ size: PixelSize{ width: 20, height: 200 } }, viewport_bounds: Bounds{ size: PixelSize{ width: 400, height: 300 } }, gutter: LayoutGutterDimensions{ width: 20, left_padding: 10, right_padding: 3, fold_area_width: 6 }, line_layouts: []LineWithInvisibles{len: 10, init: LineWithInvisibles{ len: 1, width: 80, font_size: 14 }}, scroll_width: 200 }
}

fn test_selection_contiguous_inlay_boundary_and_visual_cursor_offset() {
	input := SelectionInput{ id: 1, range: PointRange{ start: DisplayPoint{ row: 0, column: 1 }, end: DisplayPoint{ row: 0, column: 7 } }, head: DisplayPoint{ row: 0, column: 7 }, contiguous_range: PointRange{ start: DisplayPoint{ row: 0, column: 2 }, end: DisplayPoint{ row: 0, column: 5 } }, active_rows: RowRange{ start: 0, end: 0 } }
	map_snapshot := PositionSnapshot{ line_lengths: [12] }
	forward := SelectionLayout.new(input.clone(), false, false, .bar, &map_snapshot, true, true, none)
	assert forward.head == DisplayPoint{ row: 0, column: 5 }
	mut reversed := input.clone()
	reversed.reversed = true
	backward := SelectionLayout.new(reversed, false, false, .bar, &map_snapshot, false, true, none)
	assert backward.head == DisplayPoint{ row: 0, column: 2 }
	visual := SelectionLayout.new(input, false, true, .block, &map_snapshot, true, true, none)
	assert visual.head == DisplayPoint{ row: 0, column: 4 }
	assert visual.range.end == DisplayPoint{ row: 0, column: 5 }
}

fn test_line_number_style_precedence() {
	assert LineNumberStyle.new(true, true, DiffHunkStatus{ kind: .added }) == .breakpoint
	assert LineNumberStyle.new(true, false, DiffHunkStatus{ kind: .deleted }) == .active
	assert LineNumberStyle.new(false, false, DiffHunkStatus{ kind: .added }) == .diff_added
	assert LineNumberStyle.new(false, false, none) == .inactive
}

fn test_selection_following_does_not_duplicate_leader_and_keeps_remote_names() {
	editor := EditorElement{}
	frame := layout_test_frame()
	host := SelectionHost{
		newest_id:         1
		leader_id:         'leader'
		leader_color:      PlayerColor{ cursor: Color{ h: 0.2 } }
		collaboration:     true
		show_cursor_names: true
		map:               PositionSnapshot{ line_lengths: [10] }
		local:             [SelectionInput{ id: 1, range: PointRange{ start: DisplayPoint{}, end: DisplayPoint{ column: 2 } }, head: DisplayPoint{ column: 2 }, active_rows: RowRange{ start: 0, end: 0 } }]
		remote:            [
			SelectionInput{ id: 2, collaborator_id: 'leader', replica_id: 1 },
			SelectionInput{ id: 3, collaborator_id: 'peer', replica_id: 2, user_name: 'Ada' },
		]
	}
	result := editor.layout_selections(&frame, &host)
	assert result.groups.len == 2
	assert result.groups[0].color.cursor.h == f32(0.2)
	assert !result.groups[0].selections[0].is_local
	assert result.groups[1].selections[0].user_name == ?string('Ada')
	assert result.active_rows[0].selection
	assert result.newest_head == ?DisplayPoint(DisplayPoint{ column: 2 })
}

fn test_gutter_filters_expansion_deleted_and_folded_rows() {
	mut cx := ElementContext{}
	gutter := Gutter{
		line_height: 20
		range:       RowRange{ start: 3, end: 6 }
		bounds:      Bounds{ origin: PixelPoint{ x: 10, y: 20 } }
		dimensions:  LayoutGutterDimensions{ blame_width: 5 }
		strip_width: 3
		folded_rows: {
			5: true
		}
		row_infos:   [LayoutRowInfo{ expand: ExpandSnapshot{} },
			LayoutRowInfo{ diff_status: DiffHunkStatus{ kind: .deleted } },
			LayoutRowInfo{ display_to_buffer_row: 5 }]
	}
	button := UiElement{ id: 'button', kind: 'button', measured_size: PixelSize{ width: 10, height: 8 } }
	assert gutter.layout_item(3, button.clone(), mut cx) == none
	assert gutter.layout_item(4, button.clone(), mut cx) == none
	assert gutter.layout_item_skipping_folds(5, button.clone(), mut cx) == none
	positioned := gutter.layout_item(5, button, mut cx) or { panic('run indicator should bypass folds') }
	assert positioned.bounds.origin == PixelPoint{ x: 20, y: 126 }
}

fn test_indent_guide_extends_through_diagnostics_and_stops_at_excerpt_header() {
	guide := IndentGuideSnapshot{
		start_row:     5
		end_row:       8
		following_row: 10
		before:        [IndentGuideBlock{ height: 2 }]
		after:         [
			IndentGuideBlock{ height: 1 },
			IndentGuideBlock{ height: 2, excerpt_boundary: true },
		]
	}
	result := EditorElement.calculate_indent_guide_bounds(&guide, 20)
	assert result.offset_y == 60
	assert result.length == 80
	assert result.rows == RowRange{ start: 3, end: 8 }
	protected := IndentGuideSnapshot{
		start_row:     5
		end_row:       8
		following_row: 8
		before:        [
			IndentGuideBlock{ height: 2 },
			IndentGuideBlock{ height: 1, buffer_header: true },
		]
	}
	unchanged := EditorElement.calculate_indent_guide_bounds(&protected, 20)
	assert unchanged.offset_y == 100
	assert unchanged.length == 80
}

fn test_near_block_moves_inline_and_preserves_zero_height_resize() {
	editor := EditorElement{}
	mut cx := ElementContext{}
	mut frame := layout_test_frame()
	frame.editor_bounds.size.width = 400
	frame.editor_width = 380
	block := BlockSnapshot{ id: 7, row: 5, kind: .custom, style: .flex, height: 1, place_near: true, start: DisplayPoint{ row: 4 }, end: DisplayPoint{ row: 4, column: 1 }, align_to: DisplayPoint{ row: 4 }, element: UiElement{ id: 'diagnostic', kind: 'diagnostic', measured_size: PixelSize{ width: 40, height: 20 } } }
	host := LayoutHost{ blocks: BlockHost{ blocks: [block] } }
	output := editor.render_blocks(&frame, &host, []IndentGuideLayout{}, mut cx)
	assert output.resized_blocks[7] == 0
	assert output.row_block_types[4] == false
	assert output.non_spacer_blocks.len == 1
	assert output.non_spacer_blocks[0].row == ?int(4)
	assert output.non_spacer_blocks[0].x_offset == 116
}

fn test_spacer_period_is_an_even_divisor_of_line_height() {
	for height in [f32(12), 18, 20, 24, 48, 73] {
		period := EditorElement.spacer_pattern_period(height, 16)
		factor := height / (2 * period)
		assert factor >= 1
		assert factor - f32(int(factor)) < 0.0001
	}
	assert EditorElement.spacer_pattern_period(20, 16) == 10
}

fn test_flipped_popover_order_and_right_edge_clamp() {
	editor := EditorElement{}
	mut cx := ElementContext{}
	settings := LayoutSettings{ menu_gap: 4 }
	bounds := Bounds{ size: PixelSize{ width: 200, height: 200 } }
	output := editor.layout_popovers_above_or_below_line(PixelPoint{ x: 180, y: 170 }, 20, 60, 100, .automatic, bounds, bounds, [
		SizedPopover{ kind: .edit_prediction, element: UiElement{ kind: 'prediction', measured_size: PixelSize{ width: 80, height: 30 } }, size: PixelSize{ width: 80, height: 30 } },
		SizedPopover{ kind: .code_context_menu, element: UiElement{ kind: 'menu', measured_size: PixelSize{ width: 100, height: 20 } }, size: PixelSize{ width: 100, height: 20 } },
	], &settings, mut cx) or { panic('expected popovers') }
	assert output.y_flipped
	assert output.height == 100
	assert output.items[0].kind == .code_context_menu
	assert output.items[0].bounds.origin == PixelPoint{ x: 100, y: 96 }
	assert output.items[1].bounds.origin == PixelPoint{ x: 100, y: 120 }
	assert cx.paint_commands.len == 2
	assert cx.paint_commands[0].kind == 'deferred_element'
}

fn test_popover_minimum_height_falls_back_to_window_and_forced_placement() {
	text := Bounds{ origin: PixelPoint{ y: 100 }, size: PixelSize{ width: 100, height: 40 } }
	viewport := Bounds{ size: PixelSize{ width: 300, height: 400 } }
	automatic := layout_popover_sizing(PixelPoint{ y: 125 }, 20, 60, 100, .automatic, text, viewport)
	assert !automatic.y_flipped
	assert automatic.height == 60
	forced := layout_popover_sizing(PixelPoint{ y: 125 }, 20, 60, 100, .above, text, viewport)
	assert forced.y_flipped
	assert forced.height == 60
}

fn test_debugger_hover_retains_then_clamps_stable_origin() {
	editor := EditorElement{}
	mut frame := layout_test_frame()
	frame.editor_bounds = Bounds{ size: PixelSize{ width: 200, height: 200 } }
	host := LayoutHost{ popovers: PopoverHost{ single_debugger_hover: true, hover_point: DisplayPoint{}, stable_debugger_origin: PixelPoint{ x: 190, y: 190 }, hover_elements: [UiElement{ id: 'debugger', kind: 'debugger_hover', measured_size: PixelSize{ width: 80, height: 50 } }] } }
	mut cx := ElementContext{}
	editor.layout_hover_popovers(&frame, &host, none, mut cx)
	effect := cx.effects.filter(it.kind == 'editor.set_stable_debugger_hover_origin')
	assert effect.len == 1
	assert effect[0].position == PixelPoint{ x: 120, y: 150 }
	assert host.popovers.stable_debugger_origin == ?PixelPoint(PixelPoint{ x: 190, y: 190 })
}

fn test_word_diff_conversion_order_and_visible_intersection() {
	hunks := [HunkLayout{
		hunk: DisplayDiffHunk{
			status:     DiffHunkStatus{ kind: .modified }
			word_diffs: [
				WordDiff{ start: 80, end: 90, display_ranges: [PointRange{ start: DisplayPoint{ row: 1, column: 2 }, end: DisplayPoint{ row: 1, column: 4 } }] },
				WordDiff{ start: 5, end: 10 },
				WordDiff{ start: 30, end: 40, display_ranges: [PointRange{ start: DisplayPoint{ row: 0, column: 1 }, end: DisplayPoint{ row: 0, column: 3 } }] },
			]
		}
	}]
	host := LayoutHost{
		visible_offset_range: RowRange{ start: 20, end: 100 }
		rows:                 [
			LayoutRowInfo{ diff_status: DiffHunkStatus{ kind: .added } },
			LayoutRowInfo{ diff_status: DiffHunkStatus{ kind: .deleted } },
		]
		theme:                LayoutTheme{ version_control_word_added: Color{ h: 0.2 }, version_control_word_deleted: Color{ h: 0.4 } }
	}
	result := EditorElement.layout_word_diff_highlights(hunks, &host, 0)
	assert result.len == 2
	assert result[0].range.start.row == 0
	assert result[0].color.h == f32(0.2)
	assert result[1].range.start.row == 1
}

fn test_breadcrumb_truncation_dirty_filename_and_weak_callback() {
	mut segments := []HighlightedSegment{}
	for index in 0 .. 20 { segments << HighlightedSegment{ text: 'segment-${index}' } }
	input := BreadcrumbInput{ segments: segments, editor_id: 7, has_project_path: true, outline_callback_available: true, target_abs_path: '/tmp/file.v' }
	element := render_breadcrumb_text(&input, &LayoutTheme{})
	stack := element.children[0].children[0]
	assert stack.children.len == 25 // Thirteen entries, including ellipsis, plus separators.
	assert stack.children[12].text == '⋯'
	styled := apply_dirty_filename_style(&HighlightedSegment{ text: 'dir/é.v' }, none, &LayoutTheme{}, false) or { panic('filename') }
	assert styled.children[0].data['start'] == '4'
	mut cx := ElementContext{}
	dispatch_breadcrumb_action('breadcrumb.copy_path', &input, mut cx)
	assert cx.effects[0].text == '/tmp/file.v'
	mut released := input.clone()
	released.editor_alive = false
	dispatch_breadcrumb_action('breadcrumb.toggle_outline', &released, mut cx)
	assert cx.effects.len == 1
}

fn test_line_numbers_group_wrapped_segments_and_repeat_without_consuming_maps() {
	editor := EditorElement{}
	mut cx := ElementContext{}
	for text in ['0', '1', '2'] {
		runs := [TextRun{ len: 1, font_id: 0, color: Color{} }]
		cx.text.shaping_samples << ShapingSample{ text: text.clone(), font_size: 14, runs: runs.clone(), line: ShapedLine{ text: text.clone(), len: 1, width: 8, font_size: 14, runs: runs.clone() } }
	}
	gutter := Gutter{
		line_height:     20
		range:           RowRange{ start: 10, end: 13 }
		scroll_position: ScrollPoint{ y: 10.5 }
		bounds:          Bounds{ origin: PixelPoint{ x: 5, y: 15 }, size: PixelSize{ width: 20, height: 100 } }
		dimensions:      LayoutGutterDimensions{ right_padding: 3 }
		row_infos:       [
			LayoutRowInfo{ buffer_row: 0, display_to_buffer_row: 0 },
			LayoutRowInfo{ wrapped_buffer_row: 0, display_to_buffer_row: 0 },
			LayoutRowInfo{ buffer_row: 1, display_to_buffer_row: 1, diff_status: DiffHunkStatus{ kind: .deleted } },
		]
	}
	host := LayoutHost{
		settings:      LayoutSettings{ relative_numbers: true, relative_wrapped: true, number_deleted_lines: false }
		relative_rows: {
			10: 0
			11: 1
			12: 2
		}
	}
	for _ in 0 .. 2 {
		result := editor.layout_line_numbers(&gutter, map[int]LineHighlightSpec{}, 10, &host, mut cx)
		assert result.len == 2
		assert result[0].segments.len == 2
		assert result[1].segments.len == 1 // Relative numbering retains deleted rows.
		assert result[0].segments[0].bounds.origin == PixelPoint{ x: 14, y: 5 }
		assert result[0].segments[0].hitbox != none
	}
	assert host.relative_rows.len == 3
	assert cx.text.shaping_samples.len == 3
}

fn test_blame_rows_preserve_missing_row_spacing_and_alternate_colliding_colors() {
	editor := EditorElement{}
	frame := layout_test_frame()
	entry_a := BlameEntry{ sha: 'a', color_index: 0, buffer_id: 1, repository_id: 9, element: UiElement{ id: 'a', kind: 'blame', measured_size: PixelSize{ width: 40, height: 20 } } }
	entry_b := BlameEntry{ sha: 'b', color_index: 0, buffer_id: 1, repository_id: 9, element: UiElement{ id: 'b', kind: 'blame', measured_size: PixelSize{ width: 40, height: 20 } } }
	host := LayoutHost{
		inline: InlineHost{
			blame_gutter_enabled: true
			workspace_available:  true
			participant_colors:   [
				Color{ h: 0.1 },
				Color{ h: 0.7 },
			]
			blame_rows:           [BlameRow{ entry: entry_a }, BlameRow{}, BlameRow{ entry: entry_b }]
		}
	}
	mut cx := ElementContext{}
	result := editor.layout_blame_entries(&frame, &host, none, mut cx)
	assert result.len == 2
	assert result[0].bounds.origin.y == 0
	assert result[1].bounds.origin.y == 40
	assert result[0].styles['sha_color'] != result[1].styles['sha_color']
}

fn test_single_hover_popover_keeps_source_gap_occluder() {
	mut cx := ElementContext{}
	place_popovers_above(PixelPoint{ x: 10, y: 100 }, [MeasuredHoverPopover{ element: UiElement{ kind: 'hover', measured_size: PixelSize{ width: 40, height: 20 } }, size: PixelSize{ width: 40, height: 20 } }], 10, mut cx)
	assert cx.paint_commands.len == 2
	first := cx.paint_commands[0].element or { panic('hover') }
	gap := cx.paint_commands[1].element or { panic('gap') }
	assert first.bounds.origin == PixelPoint{ x: 10, y: 80 }
	assert gap.kind == 'hover_occluder'
	assert gap.bounds.origin == PixelPoint{ x: 10, y: 70 }
}

fn test_hunk_controls_stick_within_hunk_and_skip_conflicts() {
	editor := EditorElement{}
	mut frame := layout_test_frame()
	frame.visible_rows = RowRange{ start: 2, end: 10 }
	frame.scroll_pixels.y = 40
	frame.sticky_header_height = 30
	hunk := DisplayDiffHunk{ rows: RowRange{ start: 0, end: 4 }, status: DiffHunkStatus{ kind: .modified }, controls: UiElement{ id: 'controls', kind: 'controls', measured_size: PixelSize{ width: 40, height: 20 } } }
	host := LayoutHost{ rows: [LayoutRowInfo{ diff_status: DiffHunkStatus{ kind: .added } }], hovered_diff_hunk_row: 2, hunks: [hunk] }
	mut cx := ElementContext{}
	output := editor.layout_diff_hunk_controls(&frame, &host, none, mut cx)
	assert output.elements.len == 1
	assert output.bounds[0].bounds.origin.y == 20 // End of the hunk limits the sticky top.
	mut conflicted := host.clone()
	conflicted.conflict_rows[0] = true
	hidden := editor.layout_diff_hunk_controls(&frame, &conflicted, none, mut cx)
	assert hidden.elements.len == 0
}

fn test_quantized_block_measurement_preserves_element_identity_and_pending_state() {
	editor := EditorElement{}
	frame := layout_test_frame()
	block := BlockSnapshot{ id: 42, row: 3, kind: .custom, style: .fixed, height: 1, align_to: DisplayPoint{ row: 3 }, element: UiElement{ id: 'stable-block', kind: 'custom', measured_size: PixelSize{ width: 50, height: 18 } } }
	host := LayoutHost{}
	mut cx := ElementContext{}
	mut output := RenderBlocksOutput{}
	assert editor.render_block(&block, -1, &frame, &host, []IndentGuideLayout{}, mut output, mut cx) == none
	assert cx.missing_measurements
	requests := cx.effects.filter(it.kind == 'element.measure')
	assert requests.len == 1
	assert requests[0].text == 'stable-block'
	assert requests[0].values[1] == 20
	mut ready := block.clone()
	ready.quantized_size = PixelSize{ width: 50, height: 20 }
	rendered := editor.render_block(&ready, -1, &frame, &host, []IndentGuideLayout{}, mut output, mut cx) or { panic('quantized result') }
	assert rendered.element.id == 'stable-block'
	assert rendered.size.height == 20
}

fn test_indent_padding_uses_native_visible_width_clamp_and_coloring() {
	disabled := IndentGuideSettings{ coloring: .disabled, width: 7 }
	assert disabled.visible_line_width(false) == none
	settings := IndentGuideSettings{ coloring: .fixed, enabled: false, width: 0, active_width: 50 }
	assert settings.visible_line_width(false) == ?f32(f32(1))
	assert settings.visible_line_width(true) == ?f32(f32(10))
	guide := IndentGuideLayout{ depth: 0, active: true, display_row_range: RowRange{ start: 2, end: 5 }, settings: settings }
	assert EditorElement.depth_zero_indent_guide_padding_for_row([guide], 3) == 20
}

fn test_large_display_rows_keep_subpixel_scroll_geometry() {
	editor := EditorElement{}
	row := 16777217 // f32 no longer represents every integer beyond this row.
	mut frame := layout_test_frame()
	frame.visible_rows = RowRange{ start: row, end: row + 2 }
	frame.scroll_position.y = f64(row) + 0.5
	frame.scroll_pixels.y = frame.scroll_position.y * f64(frame.line_height)
	host := LayoutHost{ indent_guides: [IndentGuideSnapshot{ start_row: row, end_row: row + 1, preceding_row: row - 1, following_row: row + 2 }] }
	guides := editor.layout_indent_guides(&frame, &host)
	assert guides.len == 1
	assert guides[0].origin.y == -10
	mut cx := ElementContext{}
	mut menu_host := LayoutHost{}
	menu_host.popovers.menu_visible = true
	menu_host.popovers.menu_gutter_row = row
	menu_host.popovers.menu = UiElement{ id: 'large-row-menu', kind: 'menu', measured_size: PixelSize{ width: 40, height: 20 } }
	editor.layout_gutter_menu(&frame, &menu_host, mut cx)
	menus := cx.paint_commands.filter(it.kind == 'deferred_element')
	assert menus.len == 1
	menu := menus[0].element or { panic('deferred menu') }
	assert menu.bounds.origin.y == 10
}
