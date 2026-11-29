// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Rust L1097. A followed collaborator suppresses local selections. Resolve
// out-of-view status even beyond the 100-marker drawing limit.
pub fn (e &EditorElement) collect_scrollbar_cursors(visible_rows RowRange, cx &ElementContext) ScrollbarCursors {
	mut skip_local := false
	mut markers := []CursorMarker{}
	for remote in cx.geometry.remote_cursors {
		markers << CursorMarker{ position: remote.head, color: remote.color }
		if leader := cx.geometry.leader_id {
			if leader == remote.collaborator_id { skip_local = true }
		}
	}
	if !skip_local {
		for head in cx.geometry.local_heads {
			markers << CursorMarker{ position: head, color: cx.geometry.local_cursor_color }
		}
		if head := cx.geometry.pending_head {
			markers << CursorMarker{ position: head, color: cx.geometry.local_cursor_color }
		}
	}
	mut non_visible := false
	for marker in markers {
		if !geometry_row_in(marker.position.row, visible_rows) {
			non_visible = true
			break
		}
	}
	if markers.len > 100 { return ScrollbarCursors{ any_non_visible: non_visible } }
	return ScrollbarCursors{ markers: markers, any_non_visible: non_visible }
}

fn geometry_has_highlight(host &GeometryHost, kind MarkerHighlightKind) bool {
	for group in host.background_highlights {
		if group.kind == kind && group.ranges.len > 0 { return true }
	}
	return false
}

// Rust L1514. Cursor inspection stays lazy until the cheaper visibility
// predicates have failed; the result is shared with cursor-marker collection.
pub fn (e &EditorElement) layout_scrollbars(info &ScrollbarLayoutInformation, content_offset PixelPoint, scroll_position ScrollPoint, visible_rows RowRange, right_margin f32, editor_width f32, mut cx ElementContext) ?EditorScrollbars {
	if (!cx.geometry.show_scrollbars.horizontal && !cx.geometry.show_scrollbars.vertical) || e.style.scrollbar_width == 0 {
		return none
	}
	if cx.geometry.active_drag {
		cx.geometry.active_scrollbar_state = none
		cx.emit(HostEffect{ kind: 'scroll_manager.reset_scrollbar_state', editor_id: e.editor_id })
	}
	settings := cx.geometry.settings
	mut collected := ?ScrollbarCursors(none)
	mut visible := false
	match settings.show {
		.auto {
			singleton := cx.geometry.is_singleton
			git_supported := singleton || cx.geometry.allow_git_diff_markers
			visible = (git_supported && settings.git_diff && cx.geometry.has_diff_hunks)
				|| (singleton && settings.search_results && geometry_has_highlight(&cx.geometry, .search))
				|| (singleton && settings.selected_text && geometry_has_highlight(&cx.geometry, .selected_text))
				|| (singleton && settings.selected_symbol && (geometry_has_highlight(&cx.geometry, .symbol_read) || geometry_has_highlight(&cx.geometry, .symbol_write)))
				|| (singleton && settings.diagnostics != .none && cx.geometry.has_diagnostics)
				|| cx.geometry.scrollbars_visible
			if !visible {
				cursors := e.collect_scrollbar_cursors(visible_rows, &cx)
				visible = cursors.any_non_visible
				collected = cursors
			}
		}
		.system { visible = cx.geometry.scrollbars_visible }
		.always { visible = true }
		.never { return none }
	}
	// No indent guides means no horizontal content offset.
	mut offset := content_offset
	if show := geometry_indent_guides(&cx.geometry) {
		if !show { offset = PixelPoint{} }
	}
	axes := ScrollbarAxes{ horizontal: settings.axes.horizontal && cx.geometry.show_scrollbars.horizontal, vertical: settings.axes.vertical && cx.geometry.show_scrollbars.vertical }
	active := geometry_scrollbar_state(&cx.geometry)
	mut bars := EditorScrollbars.from_scrollbar_axes(axes, info, offset, scroll_position, e.style.scrollbar_width, right_margin, editor_width, visible, active, mut cx)
	if settings.cursors && bars.visible && geometry_has_vertical(&bars) {
		if cursors := collected {
			bars.cursor_markers = cursors.markers.clone()
		} else {
			bars.cursor_markers = e.collect_scrollbar_cursors(visible_rows, &cx).markers.clone()
		}
	}
	return bars
}

fn geometry_indent_guides(host &GeometryHost) ?bool { return host.show_indent_guides }

fn geometry_scrollbar_state(host &GeometryHost) ?ActiveScrollbarState {
	return host.active_scrollbar_state
}

fn geometry_has_vertical(bars &EditorScrollbars) bool {
	if _ := bars.vertical { return true }
	return false
}

fn geometry_minimap_editor(host &GeometryHost) ?u64 { return host.minimap_editor_id }

fn geometry_minimap_thumb(host &GeometryHost) ?ScrollbarThumbState {
	return host.minimap_thumb_state
}

// Rust L1613.
pub fn (e &EditorElement) layout_minimap(minimap_width f32, scroll_position ScrollPoint, info &ScrollbarLayoutInformation, bars ?EditorScrollbars, mut cx ElementContext) ?MinimapLayout {
	minimap_id := geometry_minimap_editor(&cx.geometry) or { return none }
	settings := cx.geometry.minimap_settings
	if settings.on_active_editor {
		if active := cx.geometry.active_editor_id {
			if active != e.editor_id { return none }
		}
	}
	mut scrollbars_visible := false
	mut anchor := info.editor_bounds.top_right()
	if scrollbars := bars {
		scrollbars_visible = scrollbars.visible
		if vertical := scrollbars.vertical { anchor = vertical.hitbox.bounds.origin }
	}
	if cx.geometry.mode != .full || minimap_width == 0 || (settings.show == .auto && !scrollbars_visible) {
		return none
	}
	thumb_state := geometry_minimap_thumb(&cx.geometry)
	mut show_thumb := settings.thumb == .always
	if _ := thumb_state { show_thumb = true }
	bounds := Bounds{ origin: PixelPoint{ x: anchor.x - minimap_width, y: anchor.y }, size: PixelSize{ width: minimap_width, height: info.editor_bounds.size.height } }
	effective_rem := e.rem_size(&cx) or { cx.rem_size }
	font_size := cx.geometry.minimap_font_size * if cx.geometry.minimap_font_size_is_rem {
		effective_rem
	} else {
		f32(1)
	}
	line_height := e.get_minimap_line_height(font_size, &cx)
	visible_lines := f64(info.editor_bounds.size.height / info.glyph_grid_cell.height)
	total_lines := f64(info.scroll_range.height / info.glyph_grid_cell.height)
	minimap_lines := f64(bounds.size.height / line_height)
	top := MinimapLayout.calculate_minimap_top_offset(total_lines, visible_lines, minimap_lines, scroll_position.y)
	id := cx.emit(HostEffect{ kind: 'window.insert_hitbox', bounds: bounds })
	thumb := ScrollbarLayout.for_minimap(Hitbox{ id: id, bounds: bounds }, visible_lines, total_lines, line_height, scroll_position.y, top, show_thumb).with_thumb_state(thumb_state)
	pixels_per_line := MinimapLayout.thumb_pixels_per_editor_line(&thumb, total_lines, line_height)
	cx.emit(HostEffect{
		kind:      'editor.set_scroll_position'
		entity_id: minimap_id
		values:    [
			f64(0),
			top,
		]
	})
	// Four pixels on each side allow the drop shadow to be visible.
	extended := Bounds{ origin: PixelPoint{ x: bounds.origin.x - 4, y: bounds.origin.y }, size: PixelSize{ width: bounds.size.width + 8, height: bounds.size.height } }
	mut element := UiElement{
		id:            'minimap_${minimap_id}'
		kind:          'minimap'
		bounds:        extended
		measured_size: extended.size
		styles:        {
			'size':      'full'
			'shadow':    'xs'
			'padding_x': '4'
		}
		data:          {
			'editor_id': minimap_id.str()
		}
	}
	cx.emit(HostEffect{ kind: 'element.layout_as_root', text: element.id.clone(), bounds: extended })
	cx.prepaint_element(mut element, extended.origin)
	return MinimapLayout{ minimap: element, thumb_layout: thumb, minimap_scroll_top: top, minimap_line_height: line_height, thumb_border_style: settings.thumb_border, max_scroll_top: total_lines, thumb_pixels_per_editor_line: pixels_per_line }
}

// Rust L1755. The external text-style snapshot preserves whether line height is
// a relative font multiplier or an absolute pixel value.
pub fn (e &EditorElement) get_minimap_line_height(font_size f32, cx &ElementContext) f32 {
	if cx.geometry.line_height_is_relative {
		rem := e.rem_size(cx) or { cx.rem_size }
		base_font := editor_font_size(&e.style.text, rem)
		return e.style.text.line_height * font_size / base_font
	}
	return e.style.text.line_height
}

// Rust L1767. Width is capped in columns and hidden below twenty columns.
pub fn (e &EditorElement) get_minimap_width(settings &MinimapSettings, scrollbars_shown bool, text_width f32, em_width f32, font_size f32, rem_size f32, cx &ElementContext) ?f32 {
	if settings.show == .auto && !scrollbars_shown { return none }
	_ := geometry_minimap_editor(&cx.geometry) or { return none }
	minimap_font := cx.geometry.minimap_font_size * if cx.geometry.minimap_font_size_is_rem {
		rem_size
	} else {
		f32(1)
	}
	minimap_em := em_width * (minimap_font / font_size)
	width := geometry_minf(text_width * 0.15, minimap_em * f32(settings.max_width_columns))
	if width >= minimap_em * 20 { return width }
	return none
}
