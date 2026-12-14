// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

fn layout_popover_sizing(target PixelPoint, line_height f32, min_height f32, max_height f32, placement ContextMenuPlacement, text Bounds, viewport Bounds) PopoverSizing {
	bottom_flipped := target.y - line_height
	above := bottom_flipped - text.origin.y
	below := layout_bottom(text) - target.y
	mut flipped := match placement {
		.above { true }
		.below { false }
		.automatic { max_height > below && above > below }
	}
	mut height := layout_min(max_height, if flipped { above } else { below })
	// If the editor area is too short, use the window to satisfy the minimum.
	if height < min_height {
		window_above := bottom_flipped
		window_below := layout_bottom(viewport) - target.y
		match placement {
			.above {
				flipped = true
				height = layout_min(window_above, min_height)
			}
			.below {
				flipped = false
				height = layout_min(window_below, min_height)
			}
			.automatic {
				if window_below > min_height {
					flipped = false
					height = min_height
				} else if window_above > min_height {
					flipped = true
					height = min_height
				} else if window_above > window_below {
					flipped = true
					height = window_above
				} else {
					flipped = false
					height = window_below
				}
			}
		}
	}
	return PopoverSizing{ y_flipped: flipped, height: height, max_width_for_stable_x: layout_right(viewport) - target.x }
}

pub fn (e &EditorElement) layout_popovers_above_or_below_line(target PixelPoint, line_height f32, min_height f32, max_height f32, placement ContextMenuPlacement, text_bounds Bounds, viewport Bounds, popovers []SizedPopover, settings &LayoutSettings, mut cx ElementContext) ?PopoverPlacement {
	sizing := layout_popover_sizing(target, line_height, min_height, max_height, placement, text_bounds, viewport)
	if popovers.len == 0 { return none }
	mut max_width := f32(0)
	for item in popovers { max_width = layout_max(max_width, item.size.width) }
	mut position := PixelPoint{
		x: layout_min(target.x, layout_max(layout_right(viewport) - max_width, 0))
		y: if sizing.y_flipped {
			target.y - line_height
		} else {
			target.y
		}
	}
	mut result := PopoverPlacement{ y_flipped: sizing.y_flipped, height: sizing.height, max_width_for_stable_x: sizing.max_width_for_stable_x }
	// Snap overflowing right edges while preserving the popover's source order.
	for item in popovers {
		if sizing.y_flipped { position.y -= item.size.height }
		mut element := item.element.clone()
		element.bounds.size = item.size
		layout_defer(mut element, position, 1, mut cx)
		result.items << PositionedPopover{ kind: item.kind, bounds: Bounds{ origin: position, size: item.size } }
		position.y += if sizing.y_flipped {
			-settings.menu_gap
		} else {
			item.size.height + settings.menu_gap
		}
	}
	if sizing.y_flipped { result.items.reverse_in_place() }
	return result
}

pub fn (e &EditorElement) render_context_menu(line_height f32, height f32, host &LayoutHost, mut cx ElementContext) ?UiElement {
	if line_height <= 0 { return none }
	max_lines := layout_max_int(int(math.floor((height - host.settings.popover_y_padding) / line_height)), 0)
	layout_effect('editor.render_context_menu', {
		'max_height_in_lines': max_lines.str()
	}, mut cx)
	mut element := host.popovers.menu or { return none }
	element = element.clone()
	element.styles['max_height_in_lines'] = max_lines.str()
	return element
}

pub fn (e &EditorElement) render_context_menu_aside(max_size PixelSize, host &LayoutHost, mut cx ElementContext) ?UiElement {
	if max_size.width < 100 || max_size.height < 12 { return none }
	layout_effect('editor.render_context_menu_aside', {
		'max_width':  max_size.width.str()
		'max_height': max_size.height.str()
	}, mut cx)
	mut element := host.popovers.aside or { return none }
	element = element.clone()
	element.styles['max_width'] = max_size.width.str()
	element.styles['max_height'] = max_size.height.str()
	return element
}

fn layout_fit_aside(flipped bool, available_top f32, available_bottom f32, wanted f32, top PixelPoint, bottom PixelPoint) ?PixelPoint {
	if !flipped && wanted < available_bottom { return bottom }
	if !flipped && wanted < available_top { return top }
	if flipped && wanted < available_top { return top }
	if flipped && wanted < available_bottom { return bottom }
	return none
}

pub fn (e &EditorElement) layout_context_menu_aside(flipped bool, menu Bounds, target Bounds, max_target Bounds, max_height f32, must_vertical bool, text Bounds, viewport Bounds, host &LayoutHost, mut cx ElementContext) ?Bounds {
	right := layout_right(viewport) - layout_right(target)
	top := target.origin.y - viewport.origin.y
	bottom := layout_bottom(viewport) - layout_bottom(target)
	if right >= host.settings.menu_aside_min_width && !must_vertical {
		max_size := PixelSize{ width: layout_min(right - 1, host.settings.menu_aside_max_width), height: max_height - host.settings.popover_y_padding }
		mut aside := e.render_context_menu_aside(max_size, host, mut cx) or { return none }
		size := layout_measure(mut aside, PixelSize{}, mut cx)
		position := PixelPoint{ x: layout_right(target), y: menu.origin.y }
		layout_defer(mut aside, position, 2, mut cx)
		return Bounds{ origin: position, size: size }
	}
	max_size := PixelSize{ width: layout_min(layout_max(menu.size.width - 2, host.settings.menu_aside_min_width), layout_right(viewport)), height: layout_min(max_height, layout_max(top, bottom)) - host.settings.popover_y_padding }
	mut aside := e.render_context_menu_aside(max_size, host, mut cx) or { return none }
	size := layout_measure(mut aside, PixelSize{}, mut cx)
	top_position := PixelPoint{ x: menu.origin.x, y: target.origin.y - size.height }
	bottom_position := PixelPoint{ x: menu.origin.x, y: layout_bottom(target) }
	// Prefer maximum dimensions for stability; relax to actual size only last.
	mut chosen := layout_fit_aside(flipped, max_target.origin.y - text.origin.y, layout_bottom(text) - layout_bottom(max_target), max_height, top_position, bottom_position)
	if chosen == none {
		chosen = layout_fit_aside(flipped, max_target.origin.y - viewport.origin.y, layout_bottom(viewport) - layout_bottom(max_target), max_height, top_position, bottom_position)
	}
	if chosen == none {
		chosen = layout_fit_aside(flipped, top, bottom, size.height, top_position, bottom_position)
	}
	position := chosen or { return none }
	layout_defer(mut aside, position, 2, mut cx)
	return Bounds{ origin: position, size: size }
}

fn layout_menu_viewport(frame &LayoutFrame, settings &LayoutSettings) Bounds {
	mut viewport := frame.viewport_bounds
	viewport.size.width -= frame.right_margin + settings.menu_gap
	return viewport
}

pub fn (e &EditorElement) layout_cursor_popovers(frame &LayoutFrame, host &LayoutHost, mut cx ElementContext) ?ContextMenuLayout {
	prediction_visible := host.popovers.edit_prediction_visible
	menu_visible := host.popovers.menu_visible && host.popovers.menu_from_cursor
	if !prediction_visible && !menu_visible { return none }
	cursor := frame.newest_head or { return none }
	index := cursor.row - frame.visible_rows.start
	if index < 0 || index >= frame.line_layouts.len { return none }
	line := &frame.line_layouts[index]
	target := PixelPoint{ x: frame.content_origin.x + layout_max(f32(f64(line.x_for_index(cursor.column)) - frame.scroll_pixels.x), 0), y: frame.content_origin.y + layout_max(f32(f64(cursor.row + 1) * f64(frame.line_height) - frame.scroll_pixels.y), 0) }
	above_height := if prediction_visible {
		host.popovers.edit_prediction_height + host.settings.popover_y_padding
	} else {
		f32(0)
	}
	min_menu := if menu_visible {
		frame.line_height * f32(host.popovers.menu_min_entries) + host.settings.popover_y_padding
	} else {
		f32(0)
	}
	max_menu := if menu_visible {
		frame.line_height * f32(host.popovers.menu_max_entries) + host.settings.popover_y_padding
	} else {
		f32(0)
	}
	min_height := above_height + min_menu
	max_height := above_height + max_menu
	viewport := layout_menu_viewport(frame, &host.settings)
	sizing := layout_popover_sizing(target, frame.line_height, min_height, max_height, host.popovers.menu_placement, frame.text_bounds, viewport)
	mut menu := ?SizedPopover(none)
	mut menu_width := f32(0)
	if menu_visible {
		height := if sizing.y_flipped { sizing.height } else { sizing.height - above_height }
		if supplied := e.render_context_menu(frame.line_height, height, host, mut cx) {
			mut element := supplied.clone()
			size := layout_measure(mut element, PixelSize{}, mut cx)
			menu_width = size.width
			menu = SizedPopover{ kind: .code_context_menu, element: element, size: size }
		}
	}
	mut popovers := []SizedPopover{}
	if prediction_visible {
		if supplied := host.popovers.edit_prediction {
			mut element := supplied.clone()
			max_width := layout_max(sizing.max_width_for_stable_x, menu_width)
			layout_effect('editor.render_edit_prediction_cursor_popover', {
				'min_width': menu_width.str()
				'max_width': max_width.str()
				'row':       cursor.row.str()
				'column':    cursor.column.str()
			}, mut cx)
			element.styles['min_width'] = menu_width.str()
			element.styles['max_width'] = max_width.str()
			size := layout_measure(mut element, PixelSize{}, mut cx)
			popovers << SizedPopover{ kind: .edit_prediction, element: element, size: size }
		}
	}
	if item := menu { popovers << item.clone() }
	placed := e.layout_popovers_above_or_below_line(target, frame.line_height, min_height, max_height, host.popovers.menu_placement, frame.text_bounds, viewport, popovers, &host.settings, mut cx) or { return none }
	mut menu_index := -1
	for i, item in placed.items {
		if item.kind == .code_context_menu {
			menu_index = i
			break
		}
	}
	if menu_index < 0 { return none }
	menu_bounds := placed.items[menu_index].bounds
	first := placed.items[0].bounds
	last := placed.items[placed.items.len - 1].bounds
	mut target_bounds := Bounds{ origin: first.origin, size: PixelSize{ width: menu_bounds.size.width, height: layout_bottom(last) - first.origin.y } }
	mut maximum := target_bounds
	maximum.size.height = max_height
	if placed.y_flipped { maximum.origin.y -= max_height - target_bounds.size.height }
	// Expand around the complete stack, leaving a line-height gap on its cursor side.
	top_padding := if placed.y_flipped { host.settings.menu_gap } else { frame.line_height }
	bottom_padding := if placed.y_flipped { frame.line_height } else { host.settings.menu_gap }
	for _ in 0 .. 1 {
		target_bounds.origin.x -= host.settings.menu_gap
		target_bounds.origin.y -= top_padding
		target_bounds.size.width += host.settings.menu_gap * 2
		target_bounds.size.height += top_padding + bottom_padding
		maximum.origin.x -= host.settings.menu_gap
		maximum.origin.y -= top_padding
		maximum.size.width += host.settings.menu_gap * 2
		maximum.size.height += top_padding + bottom_padding
	}
	mut must_vertical := false
	if placed.y_flipped && menu_index < placed.items.len - 1 && menu_bounds.size.height < max_menu {
		for item in placed.items[menu_index + 1..] {
			if item.bounds.size.width > menu_bounds.size.width {
				must_vertical = true
				break
			}
		}
	}
	aside := e.layout_context_menu_aside(placed.y_flipped, menu_bounds, target_bounds, maximum, max_menu, must_vertical, frame.text_bounds, viewport, host, mut cx)
	bounds := if value := aside { layout_union(menu_bounds, value) } else { menu_bounds }
	return ContextMenuLayout{ y_flipped: placed.y_flipped, bounds: bounds }
}

pub fn (e &EditorElement) layout_gutter_menu(frame &LayoutFrame, host &LayoutHost, mut cx ElementContext) {
	if !host.popovers.menu_visible { return }
	row := host.popovers.menu_gutter_row or { return }
	target := PixelPoint{ x: frame.content_origin.x - (frame.gutter.width - frame.gutter.left_padding), y: frame.content_origin.y + f32(f64(row + 1) * f64(frame.line_height) - frame.scroll_pixels.y) }
	minimum := frame.line_height * f32(host.popovers.menu_min_entries) + host.settings.popover_y_padding
	maximum := frame.line_height * f32(host.popovers.menu_max_entries) + host.settings.popover_y_padding
	viewport := layout_menu_viewport(frame, &host.settings)
	sizing := layout_popover_sizing(target, frame.line_height, minimum, maximum, host.popovers.menu_placement, frame.text_bounds, viewport)
	mut element := e.render_context_menu(frame.line_height, sizing.height, host, mut cx) or { return }
	size := layout_measure(mut element, PixelSize{}, mut cx)
	e.layout_popovers_above_or_below_line(target, frame.line_height, minimum, maximum, host.popovers.menu_placement, frame.text_bounds, viewport, [SizedPopover{ kind: .code_context_menu, element: element, size: size }], &host.settings, mut cx) or { return }
}
