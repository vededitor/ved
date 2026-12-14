// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

fn geometry_bars_snapshot(layout &EditorLayout) ?EditorScrollbars {
	if bars := layout.scrollbars_layout { return bars.clone() }
	return none
}

fn geometry_minimap_snapshot(layout &EditorLayout) ?MinimapLayout {
	if minimap := layout.minimap { return minimap.clone() }
	return none
}

fn geometry_dragging_axis(host &GeometryHost) ?Axis {
	if state := host.active_scrollbar_state {
		if state.thumb_state == .dragging { return state.axis }
	}
	return none
}

fn geometry_is_minimap_dragging(host &GeometryHost) bool {
	if state := host.minimap_thumb_state { return state == .dragging }
	return false
}

// Rust L6180. Drawing consumes the frame's scrollbar layout, while mouse
// callbacks retain their own owning snapshot without the marker arrays.
pub fn (mut e EditorElement) paint_scrollbars(mut layout EditorLayout, mut cx ElementContext) {
	// GPUI listeners belong to the new frame, including frames without a track.
	cx.geometry.scrollbar_callbacks = none
	mut painted_scrollbars := geometry_bars_snapshot(&layout) or { return }
	layout.scrollbars_layout = none
	cursor_markers := painted_scrollbars.cursor_markers.clone()
	painted_scrollbars.cursor_markers.clear()
	mut dragging := false
	if _ := geometry_dragging_axis(&cx.geometry) { dragging = true }
	palette := cx.geometry.palette
	for item in painted_scrollbars.iter_scrollbars() {
		bar := &item.layout
		if !painted_scrollbars.visible { continue }
		border_left := if item.axis == .vertical { f32(1) } else { f32(0) }
		cx.paint(PaintCommand{ kind: 'quad', bounds: bar.hitbox.bounds, color: palette.track_background, border_color: palette.track_border, border_left: border_left })
		if item.axis == .vertical {
			fast := e.collect_fast_scrollbar_markers(cursor_markers.clone(), bar)
			e.refresh_slow_scrollbar_markers(&layout, bar, mut cx)
			// Keep drawing the previous slow cache while its replacement computes.
			cached := cx.geometry.marker_state.markers.clone()
			for original in cached {
				mut marker := original.clone()
				marker.bounds.origin = geometry_add(marker.bounds.origin, bar.hitbox.bounds.origin)
				cx.paint(marker)
			}
			for original in fast {
				mut marker := original.clone()
				marker.bounds.origin = geometry_add(marker.bounds.origin, bar.hitbox.bounds.origin)
				cx.paint(marker)
			}
		}
		if thumb := bar.thumb_bounds {
			color := match bar.thumb_state {
				.dragging { palette.thumb_active_background }
				.hovered { palette.thumb_hover_background }
				.idle { palette.thumb_background }
			}
			cx.paint(PaintCommand{ kind: 'quad', bounds: thumb, color: color, border_color: palette.thumb_border, border_left: border_left })
			cx.emit(HostEffect{
				kind:      if dragging {
					'window.set_window_cursor_style'
				} else {
					'window.set_cursor_style'
				}
				action:    'arrow'
				entity_id: bar.hitbox.id
			})
		}
	}
	cx.geometry.scrollbar_callbacks = ScrollbarMouseCallbacks{ layout: painted_scrollbars, mouse_position: cx.mouse_position, installed_while_dragging: dragging }
	cx.emit(HostEffect{
		kind:      'window.register_mouse_callbacks'
		editor_id: e.editor_id
		action:    'scrollbar'
		data:      {
			'events': if dragging { 'move,up' } else { 'move,down' }
		}
	})
}

// Rust L6405. Cursor markers span the track rather than a diagnostic column.
pub fn (e &EditorElement) collect_fast_scrollbar_markers(markers []CursorMarker, bar &ScrollbarLayout) []PaintCommand {
	mut ranges := []ColoredRowRange{}
	for marker in markers {
		ranges << ColoredRowRange{ start: marker.position.row, end: marker.position.row, color: marker.color }
	}
	return bar.marker_quads_for_ranges(ranges, none)
}

// Small external support predicate verified against pinned editor.rs.
fn (state &ScrollbarMarkerState) should_refresh(size PixelSize) bool {
	return state.pending_refresh == 0 && (state.scrollbar_size != size || state.dirty)
}

// Rust L6421. Only scheduling crosses the host boundary; marker selection,
// severity order, range conversion and quad construction execute in V.
pub fn (e &EditorElement) refresh_slow_scrollbar_markers(_layout &EditorLayout, bar &ScrollbarLayout, mut cx ElementContext) {
	singleton := cx.geometry.is_singleton
	show_git := cx.geometry.settings.git_diff && (singleton || cx.geometry.allow_git_diff_markers)
	if !singleton && !show_git {
		old := cx.geometry.marker_state.pending_refresh
		cx.geometry.marker_state.dirty = true
		cx.geometry.marker_state.markers.clear()
		cx.geometry.marker_state.pending_refresh = 0
		if old != 0 {
			cx.geometry.marker_refreshes.delete(old)
			cx.emit(HostEffect{
				kind: 'task.cancel'
				data: {
					'request_id': old.str()
				}
			})
		}
		return
	}
	if !cx.geometry.marker_state.should_refresh(bar.hitbox.bounds.size) { return }
	request := ScrollbarMarkerRefresh{
		scrollbar:     bar.clone()
		settings:      cx.geometry.settings
		palette:       cx.geometry.palette
		is_singleton:  singleton
		show_git_diff: show_git
		hunks:         cx.geometry.hunks.clone()
		highlights:    cx.geometry.background_highlights.clone()
		diagnostics:   cx.geometry.diagnostics.clone()
	}
	cx.geometry.marker_state.dirty = false
	id := cx.emit(HostEffect{ kind: 'background.scrollbar_markers', editor_id: e.editor_id, bounds: bar.hitbox.bounds })
	cx.geometry.marker_state.pending_refresh = id
	cx.geometry.marker_refreshes[id] = request
}

fn geometry_marker_refresh(host &GeometryHost, id u64) ?ScrollbarMarkerRefresh {
	if request := host.marker_refreshes[id] { return request.clone() }
	return none
}

pub fn (e &EditorElement) complete_slow_scrollbar_markers(request_id u64, mut cx ElementContext) {
	if request_id == 0 || cx.geometry.marker_state.pending_refresh != request_id { return }
	request := geometry_marker_refresh(&cx.geometry, request_id) or { return }
	cx.geometry.marker_refreshes.delete(request_id)
	if !cx.editor.alive {
		cx.geometry.marker_state.pending_refresh = 0
		return
	}
	mut markers := []PaintCommand{}
	if request.show_git_diff {
		mut ranges := []ColoredRowRange{}
		for hunk in request.hunks {
			mut end := hunk.range.end
			if end != hunk.range.start { end-- }
			color := match hunk.kind {
				.added { request.palette.diff_added }
				.modified { request.palette.diff_modified }
				.deleted { request.palette.diff_deleted }
			}
			ranges << ColoredRowRange{ start: hunk.range.start, end: end, color: color }
		}
		markers << request.scrollbar.marker_quads_for_ranges(ranges, 0)
	}
	if request.is_singleton {
		for group in request.highlights {
			symbol := group.kind == .symbol_read || group.kind == .symbol_write
			if !((group.kind == .search && request.settings.search_results) || (group.kind == .selected_text && request.settings.selected_text) || (symbol && request.settings.selected_symbol)) {
				continue
			}
			color := if symbol { request.palette.info.opacity(0.5) } else { request.palette.info }
			mut ranges := []ColoredRowRange{}
			for range in group.ranges {
				ranges << ColoredRowRange{ start: range.start.row, end: range.end.row, color: color }
			}
			markers << request.scrollbar.marker_quads_for_ranges(ranges, 1)
		}
		if request.settings.diagnostics != .none {
			mut diagnostics := []GeometryDiagnostic{}
			for diagnostic in request.diagnostics {
				allowed := match request.settings.diagnostics {
					.all { true }
					.error { diagnostic.severity == 1 }
					.warning { diagnostic.severity == 1 || diagnostic.severity == 2 }
					.information { diagnostic.severity >= 1 && diagnostic.severity <= 3 }
					.none { false }
				}
				if allowed { diagnostics << diagnostic }
			}
			// Most severe diagnostics paint last, on top of lower priorities.
			diagnostics.sort(a.severity > b.severity)
			mut ranges := []ColoredRowRange{}
			for diagnostic in diagnostics {
				color := match diagnostic.severity {
					1 { request.palette.error }
					2 { request.palette.warning }
					3 { request.palette.info }
					else { request.palette.hint }
				}
				ranges << ColoredRowRange{ start: diagnostic.range.start.row, end: diagnostic.range.end.row, color: color }
			}
			markers << request.scrollbar.marker_quads_for_ranges(ranges, 2)
		}
	}
	cx.geometry.marker_state.markers = markers
	cx.geometry.marker_state.scrollbar_size = request.scrollbar.hitbox.bounds.size
	cx.geometry.marker_state.pending_refresh = 0
	cx.emit(HostEffect{ kind: 'context.notify', editor_id: e.editor_id })
}

// Rust L6729. The minimap and native mouse callbacks retain the same layout.
pub fn (mut e EditorElement) paint_minimap(mut layout EditorLayout, mut cx ElementContext) {
	// A hidden minimap must not retain the previous frame's mouse listeners.
	cx.geometry.minimap_callbacks = none
	minimap := geometry_minimap_snapshot(&layout) or { return }
	layout.minimap = none
	hitbox := minimap.thumb_layout.hitbox
	dragging := geometry_is_minimap_dragging(&cx.geometry)
	cx.paint_element(&minimap.minimap)
	if thumb := minimap.thumb_layout.thumb_bounds {
		palette := cx.geometry.palette
		color := match minimap.thumb_layout.thumb_state {
			.idle { palette.minimap_thumb_background }
			.hovered { palette.minimap_thumb_hover_background }
			.dragging { palette.minimap_thumb_active_background }
		}
		mut command := PaintCommand{ kind: 'quad', bounds: thumb, color: color, border_color: palette.minimap_thumb_border }
		match minimap.thumb_border_style {
			.full {
				command.border_top = 1
				command.border_right = 1
				command.border_bottom = 1
				command.border_left = 1
			}
			.left_only { command.border_left = 1 }
			.left_open {
				command.border_top = 1
				command.border_right = 1
				command.border_bottom = 1
			}
			.right_open {
				command.border_top = 1
				command.border_bottom = 1
				command.border_left = 1
			}
			.none {}
		}
		cx.paint(command)
	}
	cx.emit(HostEffect{
		kind:      if dragging {
			'window.set_window_cursor_style'
		} else {
			'window.set_cursor_style'
		}
		action:    'arrow'
		entity_id: hitbox.id
	})
	cx.geometry.minimap_callbacks = MinimapMouseCallbacks{ layout: minimap, mouse_position: cx.mouse_position, installed_while_dragging: dragging }
	cx.emit(HostEffect{
		kind:      'window.register_mouse_callbacks'
		editor_id: e.editor_id
		action:    'minimap'
		data:      {
			'events': if dragging { 'move,up' } else { 'move,down' }
		}
	})
}
