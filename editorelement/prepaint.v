// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

// Rust L8580. Every pass owns its snapshots. Reflow retries happen before
// final cursor/popover geometry, and the scoped guard bounds recursion at five.
pub fn (mut e EditorElement) prepaint(bounds Bounds, mut request EditorRequestLayoutState, mut cx ElementContext) EditorLayout {
	mut guard := request.increment_prepaint_depth()
	defer { guard.drop(mut request) }
	if guard.depth == 1 {
		cx.frame.request_pending = false
		cx.text.incomplete = false
		cx.missing_measurements = false
	}
	old_rem := cx.rem_size
	old_mask := cx.content_mask
	if rem := e.rem_size(cx) { cx.rem_size = rem }
	cx.content_mask = old_mask.intersect(bounds)
	defer {
		cx.rem_size = old_rem
		cx.content_mask = old_mask
	}
	mut result := EditorLayout{ mode: cx.editor.mode, hitbox: Hitbox{ bounds: bounds }, text_align: e.style.text.text_align }
	paint_start := cx.paint_commands.len
	mut paint_complete := false
	defer {
		if !paint_complete { cx.paint_commands = cx.paint_commands[..paint_start].clone() }
	}
	if !cx.editor.alive || !cx.metrics.available || e.style.text.line_height <= 0 || cx.metrics.em_advance <= 0 || cx.metrics.em_layout_width <= 0 {
		cx.emit(HostEffect{ kind: 'text.font_metrics', editor_id: e.editor_id, values: [f64(editor_font_size(&e.style.text, cx.rem_size))] })
		cx.frame.request_pending = true
		return result
	}
	minimap := cx.editor.mode == .minimap
	if !minimap {
		cx.emit(HostEffect{ kind: 'window.set_view_id', editor_id: e.editor_id })
		cx.emit(HostEffect{ kind: 'window.set_focus_handle', entity_id: cx.editor.focus_handle })
	}
	cx.geometry.mode = cx.editor.mode
	cx.geometry.is_singleton = cx.editor.singleton
	cx.layout.settings.minimap = minimap
	cx.layout.settings.full_mode = cx.editor.mode == .full
	cx.layout.settings.singleton = cx.editor.singleton
	cx.layout.settings.rem_size = cx.rem_size
	line_height := e.style.text.line_height
	em_width := cx.metrics.em_width
	em_advance := cx.metrics.em_advance
	em_layout_width := cx.metrics.em_layout_width
	font_size := editor_font_size(&e.style.text, cx.rem_size)
	gutter := cx.frame.gutter
	text_width := bounds.size.width - gutter.width
	scrollbars_shown := cx.geometry.settings.show != .never
	vertical_width := if scrollbars_shown && cx.geometry.settings.axes.vertical && cx.geometry.show_scrollbars.vertical {
		e.style.scrollbar_width
	} else {
		f32(0)
	}
	minimap_width := e.get_minimap_width(&cx.geometry.minimap_settings, scrollbars_shown, text_width, em_width, font_size, cx.rem_size, cx) or { 0 }
	right_margin := minimap_width + vertical_width
	extended_right := 2 * em_width + right_margin
	editor_width := text_width - gutter.margin - extended_right
	cx.editor.last_bounds = bounds
	cx.editor.gutter_dimensions = gutter
	cx.editor.visible_line_count = f64(bounds.size.height / line_height)
	cx.editor.visible_column_count = f64(editor_width / em_advance)
	cx.emit(HostEffect{ kind: 'editor.set_visible_counts', editor_id: e.editor_id, values: [
		cx.editor.visible_line_count,
		cx.editor.visible_column_count,
	] })
	if cx.editor.mode !in [.auto_height, .minimap] {
		set_editor_wrap_width(calculate_wrap_width(cx.editor.soft_wrap, editor_width, em_layout_width), mut cx)
	}
	if cx.frame.request_pending { return result }
	mut snapshot := cx.frame.snapshot.clone()
	result.hitbox = cx.insert_hitbox(bounds)
	result.gutter_hitbox = cx.insert_hitbox(gutter_bounds(bounds, gutter))
	text_hitbox := cx.insert_hitbox(Bounds{ origin: result.gutter_hitbox.bounds.top_right(), size: PixelSize{text_width, bounds.size.height} })
	content_offset := PixelPoint{gutter.margin, 0}
	content_origin := text_hitbox.bounds.origin.add(content_offset)
	result.content_origin = content_origin
	result.content_width = text_hitbox.bounds.size.width
	height_in_lines := f64(bounds.size.height / line_height)
	max_row := snapshot.max_point.row
	max_scroll_top := match cx.frame.scroll_beyond_last_line {
		.one_page { f64(max_row) }
		.off { math.max(0, f64(max_row) - height_in_lines + 1) }
		.vertical_scroll_margin {
			math.max(0, f64(max_row) - height_in_lines + 1 + f64(cx.frame.vertical_scroll_margin))
		}
	}
	// Parent clipping changes the rendered row interval, not scroll_position:
	// the containing list already controls the editor's physical placement.
	visible_top := f32(math.max(bounds.top(), cx.content_mask.top()))
	visible_bottom := f32(math.min(bounds.bottom(), cx.content_mask.bottom()))
	clipped_top := f32(math.max(0, visible_top - bounds.top()))
	visible_height := f32(math.max(0, visible_bottom - visible_top))
	autoscroll := cx.editor.autoscroll_request
	cx.editor.autoscroll_request = none
	autoscroll_container := autoscroll != none || cx.editor.has_pending_selection
	cx.emit(HostEffect{ kind: 'editor.autoscroll_vertically', editor_id: e.editor_id, bounds: bounds, values: [
		f64(line_height),
		max_scroll_top,
	], text: autoscroll or { '' } })
	if cx.frame.vertical_autoscroll_scrolled {
		if !consume_snapshot_update('vertical_autoscroll', mut cx) { return result }
		snapshot = cx.frame.snapshot.clone()
	}
	mut scroll := ScrollPoint{ x: snapshot.scroll_position.x, y: snapshot.scroll_position.y }
	scroll.y = math.round(scroll.y * f64(line_height) * f64(cx.scale_factor)) / f64(cx.scale_factor) / f64(line_height)
	start_row := int(math.min(math.max(0, math.floor(scroll.y + f64(clipped_top / line_height))), f64(snapshot.max_point.row)))
	end_row := int(math.min(math.max(0, math.ceil(scroll.y + f64(clipped_top / line_height) + f64(visible_height / line_height))), f64(snapshot.max_point.row + 1)))
	rows := RowRange{start_row, end_row}
	result.visible_display_row_range = rows
	cx.layout.rows = frame_rows(&snapshot, rows)
	cx.layout.selection.map = snapshot.position.clone()
	cx.layout.selection.editor_available = e.editor_with_selections(cx) != none
	cx.layout.blocks.sticky_header_buffer = if cx.frame.buffer_headers_enabled {
		cx.frame.sticky_header_excerpt_id
	} else {
		?u64(none)
	}
	if cx.layout.selection.editor_available {
		update_selection_buffer_inputs(&snapshot, mut cx)
	} else {
		cx.layout.blocks.selected_buffer_ids.clear()
		cx.layout.blocks.latest_selection_anchors.clear()
	}
	result.highlighted_rows = e.frame_highlighted_rows(&snapshot, rows, mut cx)
	result.highlighted_gutter_ranges = snapshot.highlighted_gutter_ranges.clone()
	result.document_colors = snapshot.document_color_snapshot()
	result.show_git_diff_gutter = snapshot.show_git_diff_gutter or { cx.frame.tracked_files_gutter }
	result.all_diff_hunks_expanded = snapshot.all_diff_hunks_expanded
	mut frame := LayoutFrame{
		visible_rows:             rows
		content_origin:           content_origin
		text_origin:              text_hitbox.bounds.origin
		scroll_position:          scroll
		scroll_pixels:            ScrollPoint{ x: scroll.x * f64(em_layout_width), y: scroll.y * f64(line_height) }
		line_height:              line_height
		em_width:                 em_width
		em_advance:               em_advance
		text_bounds:              text_hitbox.bounds
		gutter_bounds:            result.gutter_hitbox.bounds
		editor_bounds:            bounds
		editor_width:             editor_width
		viewport_bounds:          cx.window_bounds
		gutter:                   gutter
		right_margin:             right_margin
		extended_right_margin:    extended_right
		gutter_strip_width:       EditorElement.gutter_strip_width(line_height, cx)
		vertical_scrollbar_width: vertical_width
		text_align:               e.style.text.text_align
		redacted_ranges:          snapshot.redacted_ranges.clone()
	}
	mut host := cx.layout.clone()
	mut selections := e.layout_selections(&frame, &host.selection)
	for item in host.breakpoints {
		if (cx.frame.breakpoint_enabled[item.row] or { true }) && (cx.frame.breakpoint_verified[item.row] or { true }) {
			mut row := selections.active_rows[item.row] or { LineHighlightSpec{} }
			row.breakpoint = true
			selections.active_rows[item.row] = row
		}
	}
	result.ui.selections = selections.groups.clone()
	result.ui.active_rows = selections.active_rows.clone()
	result.ui.newest_head = selections.newest_head
	frame.newest_head = selections.newest_head
	if cx.frame.debug_assertions && cx.layout.selection.editor_available {
		EditorElement.layout_debug_ranges(mut result.ui.selections, snapshot.debug_ranges.clone(), snapshot.debug_excerpts.clone(), snapshot.debug_projections.clone(), mut cx)
	}
	gutter_layout := layout_gutter(&frame, &host)
	result.ui.line_numbers = e.layout_line_numbers(&gutter_layout, result.ui.active_rows.clone(), snapshot.current_selection_head, &host, mut cx)
	result.ui.expand_toggles = e.layout_expand_toggles(&frame, &host, mut cx)
	result.ui.crease_toggles = e.layout_crease_toggles(&frame, result.ui.active_rows.clone(), &host, mut cx)
	trailers := e.layout_crease_trailers(&host, mut cx)
	result.ui.hunks = e.layout_gutter_diff_hunks(&frame, &host, cx.frame.tracked_files_gutter, mut cx)
	mut highlights := snapshot.highlighted_ranges.clone()
	if !cx.layout.selection.editor_available { highlights.clear() }
	result.ui.word_diff_highlights = EditorElement.layout_word_diff_highlights(result.ui.hunks.clone(), &host, start_row)
	highlights << result.ui.word_diff_highlights.clone()
	mut backgrounds := highlights.clone()
	if colors := snapshot.document_color_snapshot() { backgrounds << colors.ranges.clone() }
	text_selections := frame_text_selections(result.ui.selections.clone())
	bg_segments := EditorElement.bg_segments_per_row(rows, text_selections.clone(), backgrounds, e.style.background)
	soft_wrapped := cx.layout.rows.map(it.buffer_row == none)
	text_input := TextLayoutInput{
		rows:                    rows
		chunks:                  cx.frame.visible_chunks.clone()
		empty:                   cx.frame.empty
		placeholder:             cx.frame.placeholder
		placeholder_color:       cx.color('text_placeholder')
		semantic_tokens_enabled: cx.frame.semantic_tokens_enabled
		use_tree_sitter:         cx.frame.use_tree_sitter
		diagnostics_visible:     cx.frame.diagnostics_visible
		build:                   LineBuildInput{
			style:                         e.style.text.clone()
			max_line_len:                  cx.frame.max_line_len
			max_line_count:                rows.len()
			full_mode:                     cx.editor.mode == .full
			text_width:                    editor_width
			soft_wrapped_rows:             soft_wrapped
			missing_rows_are_soft_wrapped: true
			bg_segments_per_row:           bg_segments
			minimum_contrast:              cx.frame.min_contrast
		}
	}
	mut lines := EditorElement.layout_lines(text_input.clone(), mut cx)
	// Unknown native replacement sizes must not be written back as zero-width
	// renderer measurements; retry after the actual shaping/renderer result.
	if cx.text.incomplete || cx.missing_measurements { return result }
	if !minimap && request.has_remaining_prepaint_depth() && update_renderer_widths(lines.clone(), mut cx) {
		if cx.frame.request_pending { return result }
		result = e.prepaint(bounds, mut request, mut cx)
		paint_complete = result.ready
		return result.clone()
	}
	mut longest_input := text_input.clone()
	longest_input.rows = RowRange{snapshot.longest_row, snapshot.longest_row + 1}
	longest_input.chunks = cx.frame.longest_line_chunks.clone()
	longest_input.use_tree_sitter = cx.frame.longest_use_tree_sitter
	longest_line := layout_line(longest_input, mut cx)
	blame_width := e.longest_blame_width(mut cx)
	if cx.text.incomplete || cx.missing_measurements { return result }
	info := ScrollbarLayoutInformation.new(text_hitbox.bounds, PixelSize{em_advance, line_height}, PixelSize{longest_line.width, f32(f64(snapshot.max_point.row) * f64(line_height))}, blame_width, cx.frame.vertical_scroll_margin, cx.frame.scroll_beyond_last_line)
	frame.scroll_width = info.scroll_range.width
	frame.line_layouts = lines.clone()
	result.ui.indent_guides = e.layout_indent_guides(&frame, &host)
	if !minimap {
		result.ui.blocks = e.render_blocks(&frame, &host, result.ui.indent_guides.clone(), mut cx)
		frame.scroll_width = result.ui.blocks.scroll_width
	}
	if result.ui.blocks.resized_blocks.len > 0 {
		if request.has_remaining_prepaint_depth() {
			cx.emit(HostEffect{ kind: 'editor.resize_blocks', editor_id: e.editor_id, heights: result.ui.blocks.resized_blocks.clone(), text: autoscroll or { '' } })
			if !consume_snapshot_update('block_heights', mut cx) { return result }
			result = e.prepaint(bounds, mut request, mut cx)
			paint_complete = result.ready
			return result.clone()
		}
		cx.emit(HostEffect{ kind: 'debug.error', text: 'dropping block resize because prepaint depth limit was reached' })
	}
	if host.blocks.show_buffer_headers && host.blocks.sticky_header_buffer != none {
		result.sticky_buffer_header = cx.frame.sticky_buffer_snapshot()
		cx.emit(HostEffect{ kind: 'header.layout_sticky_buffer_header', editor_id: e.editor_id, bounds: bounds, values: [
			scroll.x,
			scroll.y,
			f64(line_height),
			f64(right_margin),
		] })
	}
	scroll_max := ScrollPoint{ x: math.max(0, f64((frame.scroll_width - editor_width) / em_layout_width)), y: max_scroll_top }
	if cx.frame.clamp_scroll_left { scroll.x = math.min(scroll.x, scroll_max.x) }
	if cx.frame.needs_horizontal_autoscroll {
		cx.emit(HostEffect{ kind: 'editor.autoscroll_horizontally', editor_id: e.editor_id, values: [
			f64(start_row),
			f64(editor_width),
			f64(frame.scroll_width),
			f64(em_advance),
		], text: autoscroll or { '' } })
		if next := cx.frame.horizontal_autoscroll { scroll.x = next.x }
	}
	scroll.x = math.round(scroll.x * f64(em_layout_width) * f64(cx.scale_factor)) / f64(cx.scale_factor) / f64(em_layout_width)
	final_pixels := ScrollPoint{ x: scroll.x * f64(em_layout_width), y: scroll.y * f64(line_height) }
	if frame.scroll_pixels != final_pixels {
		frame.scroll_pixels = final_pixels
		result.ui.indent_guides = e.layout_indent_guides(&frame, &host)
	}
	frame.scroll_position = scroll
	cx.geometry.current_scroll = scroll
	if !minimap && cx.editor.singleton && cx.frame.sticky_scroll_enabled {
		cx.emit(HostEffect{ kind: 'header.layout_sticky_headers', editor_id: e.editor_id, bounds: bounds })
		result.sticky_headers = cx.frame.sticky_headers_snapshot()
	}
	result.ui.crease_trailers = e.prepaint_crease_trailers(trailers, &frame, mut cx)
	result.edit_prediction_popover = cx.frame.prediction_snapshot()
	mut diagnostics := cx.frame.inline_diagnostic_config.clone()
	diagnostics.diagnostics = cx.frame.inline_diagnostics.clone()
	diagnostics.rows = rows
	diagnostics.lines = lines.clone()
	diagnostics.content_origin = content_origin
	diagnostics.scroll_position = scroll
	diagnostics.scroll_pixel_position = final_pixels
	diagnostics.line_height = line_height
	diagnostics.em_width = em_width
	diagnostics.edit_prediction_popover_origin = cx.frame.edit_prediction_origin
	diagnostics.blocked_rows = result.ui.blocks.row_block_types.keys()
	for item in result.ui.crease_trailers {
		diagnostics.trailer_bounds[(item.element.data['line_index'] or { '-1' }).int() + start_row] = item.bounds
	}
	result.inline_diagnostics = e.layout_inline_diagnostics(diagnostics, mut cx)
	if head := selections.newest_head {
		if rows.contains(head.row) && head.row !in result.ui.blocks.row_block_types {
			result.ui.inline_code_actions = e.layout_inline_code_actions(&frame, &host, mut cx)
			index := head.row - start_row
			if index >= 0 && index < lines.len && index < host.rows.len {
				mut trailer := ?CreaseTrailerLayout(none)
				for item in result.ui.crease_trailers {
					if (item.element.data['line_index'] or { '-1' }).int() == index {
						trailer = item.clone()
						break
					}
				}
				line_for_blame := lines[index].clone()
				result.ui.inline_blame = e.layout_inline_blame(head.row, &line_for_blame, trailer, &frame, &host, mut cx)
				if result.ui.inline_blame != none { result.inline_diagnostics.delete(head.row) }
			} else {
				cx.emit(HostEffect{ kind: 'log.error', text: 'inline blame line index is outside row/line layouts' })
			}
		}
	}
	result.ui.blamed_rows = e.layout_blame_entries(&frame, &host, if gutter.blame_width > 0 {
		?f32(gutter.blame_width)
	} else {
		?f32(none)
	}, mut cx)
	line_elements := e.prepaint_lines(start_row, mut lines, line_height, scroll, final_pixels, content_origin, text_hitbox.bounds.size.width, mut cx)
	e.layout_blocks(mut result.ui.blocks.non_spacer_blocks, &frame, mut cx)
	e.layout_blocks(mut result.ui.blocks.spacer_blocks, &frame, mut cx)
	frame.line_layouts = lines.clone()
	host.cursors.autoscroll_containing_element = autoscroll_container
	result.ui.cursors = e.layout_visible_cursors(&frame, result.ui.selections.clone(), result.ui.blocks.row_block_types.clone(), &host, mut cx)
	result.ui.navigation = e.layout_navigation_overlays(&frame, &host, mut cx)
	mut effective_info := info
	mut effective_width := editor_width
	if cx.frame.search_results_hold {
		if settled := cx.frame.frozen_snapshot() {
			effective_info.scroll_range = settled.range
			effective_width = settled.editor_width
		}
	}
	result.scrollbars_layout = e.layout_scrollbars(&effective_info, content_offset, scroll, rows, right_margin, effective_width, mut cx)
	result.ui.context_menu = e.layout_cursor_popovers(&frame, &host, mut cx)
	e.layout_gutter_menu(&frame, &host, mut cx)
	e.layout_frame_gutter_controls(&frame, &snapshot, mut result, mut cx)
	e.layout_signature_help(&frame, &host, result.ui.context_menu, mut cx)
	if !cx.geometry.active_drag {
		e.layout_hover_popovers(&frame, &host, result.ui.context_menu, mut cx)
		e.layout_blame_popover(&frame, &host, mut cx)
	}
	result.mouse_context_menu = cx.frame.mouse_menu_snapshot()
	cx.emit(HostEffect{ kind: 'mouse.layout_context_menu', editor_id: e.editor_id, bounds: bounds })
	e.prepaint_crease_toggles(mut result.ui.crease_toggles, &frame, mut cx)
	e.prepaint_expand_toggles(mut result.ui.expand_toggles, mut cx)
	if bars := (&result).scrollbars_layout { frame.scrollbars_visible = bars.visible }
	result.ui.wrap_guides = e.layout_wrap_guides(&frame, &host)
	result.minimap = e.layout_minimap(minimap_width, scroll, &effective_info, result.scrollbar_snapshot(), mut cx)
	tab := cx.frame.tab_symbol.clone()
	space := cx.frame.space_symbol.clone()
	tab_shape := shape_text_line(tab.clone(), font_size / 2, [TextRun{ len: tab.len, font_id: e.style.text.font_id, font_features: e.style.text.font_features.clone(), color: cx.color('editor_invisible') }], mut cx)
	space_shape := shape_text_line(space.clone(), font_size / 2, [TextRun{ len: space.len, font_id: e.style.text.font_id, font_features: e.style.text.font_features.clone(), color: cx.color('editor_invisible') }], mut cx)
	frame.sticky_header_height = sticky_header_height(&result, &frame, cx)
	if !cx.editor.read_only || cx.frame.show_diff_hunk_renderer {
		result.ui.diff_controls = e.layout_diff_hunk_controls(&frame, &host, snapshot.current_selection_head, mut cx)
	}
	mut point_diagnostics := cx.frame.point_diagnostics.clone()
	point_diagnostics.visible_rows = rows
	e.populate_point_diagnostics(point_diagnostics, mut lines)
	result.position_map = PositionMap{
		size:                     bounds.size
		visible_row_range:        rows
		scroll_position:          scroll
		scroll_pixel_position:    final_pixels
		scroll_max:               scroll_max
		line_layouts:             lines
		line_height:              line_height
		em_advance:               em_advance
		em_layout_width:          em_layout_width
		snapshot:                 snapshot.position.clone()
		text_align:               e.style.text.text_align
		content_width:            text_hitbox.bounds.size.width
		content_origin:           content_origin
		text_hitbox:              text_hitbox
		gutter_hitbox:            result.gutter_hitbox
		display_hunks:            result.ui.hunks.clone()
		diff_hunk_control_bounds: result.ui.diff_controls.bounds.clone()
	}
	if blame := (&result.ui).inline_blame {
		result.position_map.inline_blame_bounds = InlineBlameBounds{ bounds: blame.bounds, buffer_id: blame.buffer_id, entry: blame.entry.clone() }
	}
	result.text = cx.frame.text_paint_state.clone()
	result.text.line_elements = line_elements
	result.text.highlighted_ranges = highlights
	result.text.selections = text_selections
	result.text.redacted_ranges = snapshot.redacted_ranges.clone()
	result.text.tab_invisible = tab_shape
	result.text.space_invisible = space_shape
	result.text.whitespace_setting = cx.frame.whitespace
	result.text.rounded_selection = cx.frame.rounded_selection
	result.text.underline_offset = text_underline_offset(line_height, cx.metrics.ascent, cx.metrics.descent)
	result.text.bounds = text_hitbox.bounds
	result.text.crease_trailers = result.ui.crease_trailers.map(it.element.clone())
	result.frame = frame.clone()
	result.ready = !cx.frame.request_pending && !cx.text.incomplete && !cx.missing_measurements
	paint_complete = result.ready
	if result.ready {
		cx.editor.last_position_map = result.position_map.clone()
		cx.editor.last_right_margin = right_margin
		cx.editor.last_horizontal_scrollbar_visible = if bars := (&result).scrollbars_layout {
			bars.visible && bars.horizontal != none
		} else {
			false
		}
	}
	return result.clone()
}
