// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

fn layout_menu_intersection(bounds Bounds, menu ?ContextMenuLayout) bool {
	if value := menu { return layout_intersects(bounds, value.bounds) }
	return false
}

fn layout_popover_maximum(frame &LayoutFrame, settings &LayoutSettings) PixelSize {
	return PixelSize{ width: layout_max(layout_min(120 * frame.em_width, frame.editor_bounds.size.width / 2), settings.minimum_popover_characters * frame.em_width), height: layout_max(layout_min(16 * frame.line_height, frame.editor_bounds.size.height / 2), settings.minimum_popover_lines * frame.line_height) }
}

pub fn draw_occluder(width f32, origin PixelPoint, gap f32, mut cx ElementContext) {
	mut element := UiElement{
		kind:          'hover_occluder'
		action:        'stop_mouse_move_propagation'
		bounds:        Bounds{ origin: origin, size: PixelSize{ width: width, height: gap } }
		measured_size: PixelSize{ width: width, height: gap }
		styles:        {
			'occlude':         'true'
			'stop_mouse_move': 'true'
		}
	}
	layout_defer(mut element, origin, 2, mut cx)
}

pub fn place_popovers_above(point PixelPoint, popovers []MeasuredHoverPopover, gap f32, mut cx ElementContext) {
	mut y := point.y
	for index, popover in popovers {
		origin := PixelPoint{ x: point.x + popover.horizontal_offset, y: y - popover.size.height }
		mut element := popover.element.clone()
		layout_defer(mut element, origin, 2, mut cx)
		if popovers.len == 1 || index < popovers.len - 1 {
			draw_occluder(popover.size.width, PixelPoint{ x: origin.x, y: origin.y - gap }, gap, mut cx)
		}
		y = origin.y - gap
	}
}

pub fn place_popovers_below(point PixelPoint, popovers []MeasuredHoverPopover, line_height f32, gap f32, mut cx ElementContext) {
	mut y := point.y + line_height
	for index, popover in popovers {
		origin := PixelPoint{ x: point.x + popover.horizontal_offset, y: y }
		mut element := popover.element.clone()
		layout_defer(mut element, origin, 2, mut cx)
		if popovers.len == 1 || index < popovers.len - 1 {
			draw_occluder(popover.size.width, PixelPoint{ x: origin.x, y: origin.y + popover.size.height }, gap, mut cx)
		}
		y = origin.y + popover.size.height + gap
	}
}

fn layout_can_place_hover(point PixelPoint, popovers []MeasuredHoverPopover, line_height f32, gap f32, above bool, hitbox Bounds, menu ?ContextMenuLayout) bool {
	mut y := point.y + (if above { f32(0) } else { line_height })
	for popover in popovers {
		origin := PixelPoint{
			x: point.x + popover.horizontal_offset
			y: if above {
				y - popover.size.height
			} else {
				y
			}
		}
		bounds := Bounds{ origin: origin, size: popover.size }
		if !layout_inside(bounds, hitbox) || layout_menu_intersection(bounds, menu) { return false }
		y = if above { origin.y - gap } else { origin.y + popover.size.height + gap }
	}
	return true
}

fn layout_surrounding_menu(menu ContextMenuLayout, size PixelSize, hitbox Bounds, gap f32) ?PixelPoint {
	y := if menu.y_flipped {
		layout_bottom(menu.bounds) - size.height
	} else {
		menu.bounds.origin.y
	}
	candidates := [
		PixelPoint{ x: menu.bounds.origin.x - size.width - gap, y: y },
		PixelPoint{ x: layout_right(menu.bounds) + gap, y: y },
		PixelPoint{ x: menu.bounds.origin.x, y: menu.bounds.origin.y - size.height - gap },
		PixelPoint{ x: menu.bounds.origin.x, y: layout_bottom(menu.bounds) + gap },
	]
	for candidate in candidates {
		if layout_inside(Bounds{ origin: candidate, size: size }, hitbox) { return candidate }
	}
	return none
}

pub fn (e &EditorElement) layout_hover_popovers(frame &LayoutFrame, host &LayoutHost, menu ?ContextMenuLayout, mut cx ElementContext) {
	mut maximum := layout_popover_maximum(frame, &host.settings)
	if host.popovers.single_debugger_hover {
		mut available := frame.editor_bounds.size.height
		if origin := host.popovers.stable_debugger_origin {
			available = layout_max(layout_bottom(frame.editor_bounds) - origin.y, frame.line_height + 10)
		}
		available = layout_min(available, frame.editor_bounds.size.height)
		// Native content limits exclude the popover's one-pixel border.
		maximum.width = layout_min(maximum.width, layout_max(frame.editor_bounds.size.width - 2, 0))
		maximum.height = layout_min(maximum.height, layout_max(available - 2, 0))
	}
	if host.popovers.mouse_menu_visible { return }
	position := host.popovers.hover_point or { return }
	index := position.row - frame.visible_rows.start
	if index < 0 || index >= frame.line_layouts.len { return }
	layout_effect('hover_state.render', {
		'max_width':  maximum.width.str()
		'max_height': maximum.height.str()
		'start_row':  frame.visible_rows.start.str()
		'end_row':    frame.visible_rows.end.str()
	}, mut cx)
	if host.popovers.hover_elements.len == 0 { return }
	line := &frame.line_layouts[index]
	hovered := PixelPoint{ x: frame.content_origin.x + line.x_for_index(position.column) - f32(frame.scroll_pixels.x), y: frame.content_origin.y + f32(f64(position.row) * f64(frame.line_height) - frame.scroll_pixels.y) }
	mut measured := []MeasuredHoverPopover{}
	mut height := f32(0)
	mut width := f32(0)
	for i, supplied in host.popovers.hover_elements {
		mut element := supplied.clone()
		element.styles['max_width'] = maximum.width.str()
		element.styles['max_height'] = maximum.height.str()
		size := layout_measure(mut element, PixelSize{}, mut cx)
		offset := layout_min(layout_right(frame.editor_bounds) - host.settings.popover_right_offset - (hovered.x + size.width), 0)
		if i > 0 { height += host.settings.hover_gap }
		height += size.height
		width = layout_max(width, size.width)
		measured << MeasuredHoverPopover{ element: element, size: size, horizontal_offset: offset }
	}
	above := layout_can_place_hover(hovered, measured.clone(), frame.line_height, host.settings.hover_gap, true, frame.editor_bounds, menu)
	below := layout_can_place_hover(hovered, measured.clone(), frame.line_height, host.settings.hover_gap, false, frame.editor_bounds, menu)
	if host.popovers.single_debugger_hover && measured.len == 1 {
		popover := measured[0].clone()
		mut origin := host.popovers.stable_debugger_origin or {
			PixelPoint{
				x: hovered.x + popover.horizontal_offset
				y: if below {
					hovered.y + frame.line_height
				} else {
					hovered.y - popover.size.height
				}
			}
		}
		// Keep a stable debugger origin while clamping expanded content into reach.
		origin.x = layout_max(frame.editor_bounds.origin.x, layout_min(origin.x, layout_max(layout_right(frame.editor_bounds) - popover.size.width, frame.editor_bounds.origin.x)))
		origin.y = layout_max(frame.editor_bounds.origin.y, layout_min(origin.y, layout_max(layout_bottom(frame.editor_bounds) - popover.size.height, frame.editor_bounds.origin.y)))
		mut element := popover.element.clone()
		layout_defer(mut element, origin, 2, mut cx)
		cx.emit(HostEffect{ kind: 'editor.set_stable_debugger_hover_origin', position: origin })
		return
	}
	if above {
		place_popovers_above(hovered, measured, host.settings.hover_gap, mut cx)
		return
	}
	if below {
		place_popovers_below(hovered, measured, frame.line_height, host.settings.hover_gap, mut cx)
		return
	}
	if context := menu {
		if origin := layout_surrounding_menu(context, PixelSize{ width: width, height: height }, frame.editor_bounds, host.settings.hover_gap) {
			mut y := origin.y
			for index, popover in measured {
				location := PixelPoint{ x: origin.x, y: y }
				mut element := popover.element.clone()
				layout_defer(mut element, location, 2, mut cx)
				if measured.len == 1 || index < measured.len - 1 {
					draw_occluder(popover.size.width, PixelPoint{ x: origin.x, y: y + popover.size.height }, host.settings.hover_gap, mut cx)
				}
				y += popover.size.height + host.settings.hover_gap
			}
			return
		}
	}
	// A very small viewport may still overflow; preserve the source fallback.
	place_popovers_below(hovered, measured, frame.line_height, host.settings.hover_gap, mut cx)
}

pub fn (e &EditorElement) layout_signature_help(frame &LayoutFrame, host &LayoutHost, menu ?ContextMenuLayout, mut cx ElementContext) {
	if !host.popovers.focused { return }
	point := frame.newest_head or { return }
	supplied := host.popovers.signature_help or { return }
	index := point.row - frame.visible_rows.start
	if index < 0 || index >= frame.line_layouts.len { return }
	maximum := layout_popover_maximum(frame, &host.settings)
	layout_effect('signature_help.render', {
		'max_width':  maximum.width.str()
		'max_height': maximum.height.str()
	}, mut cx)
	mut element := supplied.clone()
	element.styles['max_width'] = maximum.width.str()
	element.styles['max_height'] = maximum.height.str()
	line := &frame.line_layouts[index]
	target := PixelPoint{ x: frame.content_origin.x + line.x_for_index(point.column) - f32(frame.scroll_pixels.x), y: frame.content_origin.y + f32(f64(point.row) * f64(frame.line_height) - frame.scroll_pixels.y) }
	size := layout_measure(mut element, PixelSize{}, mut cx)
	x := target.x + layout_min(layout_right(frame.editor_bounds) - host.settings.popover_right_offset - (target.x + size.width), 0)
	above := Bounds{ origin: PixelPoint{ x: x, y: target.y - size.height }, size: size }
	below := Bounds{ origin: PixelPoint{ x: x, y: target.y + frame.line_height + host.settings.hover_gap }, size: size }
	mut chosen := ?PixelPoint(none)
	if layout_inside(above, frame.editor_bounds) && !layout_menu_intersection(above, menu) {
		chosen = above.origin
	} else if layout_inside(below, frame.editor_bounds) && !layout_menu_intersection(below, menu) {
		chosen = below.origin
	} else if context := menu {
		chosen = layout_surrounding_menu(context, size, frame.editor_bounds, host.settings.hover_gap)
	}
	origin := chosen or {
		if layout_inside(above, frame.editor_bounds) {
			above.origin
		} else {
			below.origin
		}
	}
	layout_defer(mut element, origin, 2, mut cx)
}
