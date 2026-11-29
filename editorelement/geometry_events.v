// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

fn geometry_scrollbar_callbacks(host &GeometryHost) ?ScrollbarMouseCallbacks {
	if callbacks := host.scrollbar_callbacks { return callbacks.clone() }
	return none
}

fn geometry_minimap_callbacks(host &GeometryHost) ?MinimapMouseCallbacks {
	if callbacks := host.minimap_callbacks { return callbacks.clone() }
	return none
}

fn geometry_bar_on_axis(bars &EditorScrollbars, axis Axis) ?ScrollbarLayout {
	for item in bars.iter_scrollbars() { if item.axis == axis { return item.layout.clone() } }
	return none
}

fn geometry_stop(mut cx ElementContext) { cx.emit(HostEffect{ kind: 'event.stop_propagation' }) }

fn (e &EditorElement) geometry_show_scrollbars(mut cx ElementContext) {
	cx.geometry.scrollbars_visible = true
	cx.emit(HostEffect{ kind: 'scroll_manager.show_scrollbars', editor_id: e.editor_id })
}

fn (e &EditorElement) geometry_scroll(position ScrollPoint, mut cx ElementContext) {
	cx.geometry.current_scroll = position
	cx.emit(HostEffect{
		kind:      'editor.set_scroll_position'
		editor_id: e.editor_id
		values:    [
			position.x,
			position.y,
		]
	})
}

fn (e &EditorElement) geometry_set_scrollbar(state ?ActiveScrollbarState, mut cx ElementContext) {
	cx.geometry.active_scrollbar_state = state
	if value := state {
		cx.emit(HostEffect{
			kind:      'scroll_manager.set_scrollbar_state'
			editor_id: e.editor_id
			data:      {
				'axis':  value.axis.str()
				'state': value.thumb_state.str()
			}
		})
	} else {
		cx.emit(HostEffect{ kind: 'scroll_manager.reset_scrollbar_state', editor_id: e.editor_id })
	}
}

fn (e &EditorElement) geometry_set_minimap(state ?ScrollbarThumbState, mut cx ElementContext) {
	cx.geometry.minimap_thumb_state = state
	if value := state {
		cx.emit(HostEffect{
			kind:      'scroll_manager.set_minimap_thumb_state'
			editor_id: e.editor_id
			data:      {
				'state': value.str()
			}
		})
	} else {
		cx.emit(HostEffect{ kind: 'scroll_manager.hide_minimap_thumb', editor_id: e.editor_id })
	}
}

// Retained closures from Rust paint_scrollbars (L6180). The native host updates
// geometry.hovered_hitboxes for the event before dispatch; captured hitboxes
// retain geometry and identity, while native occlusion remains authoritative.
pub fn (e &EditorElement) handle_scrollbar_mouse(event GeometryMouseEvent, mut cx ElementContext) {
	if event.capture { return }
	mut callbacks := geometry_scrollbar_callbacks(&cx.geometry) or { return }
	if event.kind == 'move' {
		mut dragged := false
		if event.left_pressed {
			if axis := geometry_dragging_axis(&cx.geometry) {
				if bar := geometry_bar_on_axis(&callbacks.layout, axis) {
					dragged = true
					old := geometry_axis_point(callbacks.mouse_position, axis)
					new := geometry_axis_point(event.position, axis)
					start := geometry_axis_point(bar.hitbox.bounds.origin, axis)
					end := geometry_axis_point(bar.hitbox.bounds.bottom_right(), axis)
					if start <= old && old < end {
						position := geometry_maxd(geometry_axis_scroll(cx.geometry.current_scroll, axis) + f64((new - old) / bar.text_unit_size), 0)
						e.geometry_scroll(geometry_scroll_with_axis(cx.geometry.current_scroll, axis, position), mut cx)
					}
					e.geometry_show_scrollbars(mut cx)
					geometry_stop(mut cx)
				}
			}
		}
		if !dragged {
			mut hovered := false
			if !event.dragging {
				if item := callbacks.layout.get_hovered_axis(&cx) {
					hovered = true
					if item.layout.thumb_hovered(event.position) {
						e.geometry_set_scrollbar(ActiveScrollbarState{ axis: item.axis, thumb_state: .hovered }, mut cx)
					} else {
						e.geometry_set_scrollbar(none, mut cx)
					}
					e.geometry_show_scrollbars(mut cx)
				}
			}
			if !hovered { e.geometry_set_scrollbar(none, mut cx) }
		}
		callbacks.mouse_position = event.position
		cx.geometry.scrollbar_callbacks = callbacks
	} else if event.kind == 'up' && callbacks.installed_while_dragging {
		if item := callbacks.layout.get_hovered_axis(&cx) {
			e.geometry_set_scrollbar(ActiveScrollbarState{ axis: item.axis, thumb_state: .hovered }, mut cx)
		} else {
			e.geometry_set_scrollbar(none, mut cx)
		}
		geometry_stop(mut cx)
	} else if event.kind == 'down' && !callbacks.installed_while_dragging {
		item := callbacks.layout.get_hovered_axis(&cx) or { return }
		thumb := item.layout.thumb_bounds or { return }
		e.geometry_set_scrollbar(ActiveScrollbarState{ axis: item.axis, thumb_state: .dragging }, mut cx)
		position := geometry_axis_point(event.position, item.axis)
		if position < geometry_axis_point(thumb.origin, item.axis) || geometry_axis_point(thumb.bottom_right(), item.axis) < position {
			center := int(geometry_maxd(math.round(f64((position - geometry_axis_point(item.layout.hitbox.bounds.origin, item.axis)) / item.layout.text_unit_size)), 0))
			half_page := int(item.layout.visible_range.end - item.layout.visible_range.start) / 2
			start := if center > half_page { center - half_page } else { 0 }
			e.geometry_scroll(geometry_scroll_with_axis(cx.geometry.current_scroll, item.axis, f64(start)), mut cx)
		} else {
			e.geometry_show_scrollbars(mut cx)
		}
		geometry_stop(mut cx)
	}
}

// Retained closures from Rust paint_minimap (L6729). The drag conversion uses
// the *visible* thumb movement, which differs from the oversized track scale.
pub fn (e &EditorElement) handle_minimap_mouse(event GeometryMouseEvent, mut cx ElementContext) {
	if event.capture { return }
	mut callbacks := geometry_minimap_callbacks(&cx.geometry) or { return }
	hitbox := callbacks.layout.thumb_layout.hitbox
	hovered := hitbox.id in cx.geometry.hovered_hitboxes
	if event.kind == 'move' {
		if event.left_pressed && geometry_is_minimap_dragging(&cx.geometry) {
			if pixels := callbacks.layout.thumb_pixels_per_editor_line {
				old := callbacks.mouse_position.y
				if hitbox.bounds.top() <= old && old < hitbox.bounds.bottom() {
					position := geometry_maxd(cx.geometry.current_scroll.y + f64((event.position.y - old) / pixels), 0)
					e.geometry_scroll(ScrollPoint{ x: cx.geometry.current_scroll.x, y: position }, mut cx)
				}
			}
			geometry_stop(mut cx)
		} else if hovered {
			is_thumb_hovered := !event.dragging && callbacks.layout.thumb_layout.thumb_hovered(event.position)
			e.geometry_set_minimap(if is_thumb_hovered {
				ScrollbarThumbState.hovered
			} else {
				ScrollbarThumbState.idle
			}, mut cx)
			// Hover cannot leak into the underlying editor, but a drag can.
			if !event.dragging { geometry_stop(mut cx) }
		} else {
			e.geometry_set_minimap(none, mut cx)
		}
		callbacks.mouse_position = event.position
		cx.geometry.minimap_callbacks = callbacks
	} else if event.kind == 'up' && callbacks.installed_while_dragging {
		if hovered {
			e.geometry_set_minimap(if callbacks.layout.thumb_layout.thumb_hovered(event.position) {
				ScrollbarThumbState.hovered
			} else {
				ScrollbarThumbState.idle
			}, mut cx)
		} else {
			e.geometry_set_minimap(none, mut cx)
		}
		geometry_stop(mut cx)
	} else if event.kind == 'down' && !callbacks.installed_while_dragging && hovered {
		thumb := callbacks.layout.thumb_layout.thumb_bounds or { return }
		if !thumb.contains(event.position) {
			click := event.position.y - hitbox.bounds.top()
			top := geometry_maxf(click - thumb.size.height / 2, 0)
			offset := geometry_mind(callbacks.layout.minimap_scroll_top + f64(top / callbacks.layout.minimap_line_height), callbacks.layout.max_scroll_top)
			e.geometry_scroll(ScrollPoint{ x: cx.geometry.current_scroll.x, y: offset }, mut cx)
		}
		e.geometry_set_minimap(.dragging, mut cx)
		geometry_stop(mut cx)
	}
}
