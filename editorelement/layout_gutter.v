// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

fn layout_external_element(kind string, id string, data map[string]string, supplied &UiElement, mut cx ElementContext) UiElement {
	cx.emit(HostEffect{ kind: kind, text: id.clone(), data: data.clone() })
	mut element := supplied.clone()
	if element.id == '' { element.id = id }
	if element.kind == '' {
		element.kind = 'external'
		element.data = data.clone()
		element.data['adapter'] = kind
	}
	return element
}

fn layout_gutter(frame &LayoutFrame, host &LayoutHost) Gutter {
	return Gutter{ line_height: frame.line_height, range: frame.visible_rows, scroll_position: frame.scroll_position, dimensions: frame.gutter, bounds: frame.gutter_bounds, row_infos: host.rows.clone(), folded_rows: host.folded_rows.clone(), strip_width: frame.gutter_strip_width }
}

// Rust L7066-L7142. Expanded-excerpt rows and deleted diff rows do not receive
// gutter buttons. Most indicators also skip folded buffer lines; run indicators
// deliberately use layout_item directly.
pub fn (g &Gutter) layout_item_skipping_folds(row int, element UiElement, mut cx ElementContext) ?UiElement {
	index := row - g.range.start
	buffer_row := if index >= 0 && index < g.row_infos.len {
		g.row_infos[index].display_to_buffer_row
	} else {
		row
	}
	if g.folded_rows[buffer_row] or { false } { return none }
	return g.layout_item(row, element, mut cx)
}

pub fn (g &Gutter) layout_item(row int, element UiElement, mut cx ElementContext) ?UiElement {
	if row < g.range.start || row >= g.range.end { return none }
	index := row - g.range.start
	if index >= 0 && index < g.row_infos.len {
		info := &g.row_infos[index]
		if info.expand != none { return none }
		if status := info.diff_status {
			if status.kind == .deleted { return none }
		}
	}
	return g.prepaint_button(element, row, mut cx)
}

pub fn (g &Gutter) prepaint_button(element UiElement, row int, mut cx ElementContext) UiElement {
	mut button := element
	size := layout_measure(mut button, PixelSize{ height: g.line_height }, mut cx)
	x := g.strip_width + g.dimensions.blame_width + 2
	y := f32((f64(row) - g.scroll_position.y) * f64(g.line_height)) + (g.line_height - size.height) / 2
	layout_place(mut button, PixelPoint{ x: g.bounds.origin.x + x, y: g.bounds.origin.y + y }, mut cx)
	return button
}

pub fn (e &EditorElement) layout_bookmarks(gutter &Gutter, host &LayoutHost, mut cx ElementContext) []UiElement {
	if side := e.split_side {
		if side == .left { return []UiElement{} }
	}
	mut result := []UiElement{}
	for item in host.bookmarks {
		if element := gutter.layout_item_skipping_folds(item.row, item.element.clone(), mut cx) {
			layout_effect('editor.render_bookmark', {
				'row': item.row.str()
			}, mut cx)
			result << element
		}
	}
	return result
}

pub fn (e &EditorElement) layout_gutter_hover_button(gutter &Gutter, item GutterItemSnapshot, mut cx ElementContext) ?UiElement {
	if side := e.split_side {
		if side == .left { return none }
	}
	element := gutter.layout_item_skipping_folds(item.row, item.element.clone(), mut cx) or { return none }
	layout_effect('editor.render_gutter_hover_button', {
		'row':    item.row.str()
		'anchor': item.anchor.clone()
	}, mut cx)
	return element
}

pub fn (e &EditorElement) layout_breakpoints(gutter &Gutter, host &LayoutHost, mut cx ElementContext) []UiElement {
	if side := e.split_side {
		if side == .left { return []UiElement{} }
	}
	mut result := []UiElement{}
	for item in host.breakpoints {
		if element := gutter.layout_item_skipping_folds(item.row, item.element.clone(), mut cx) {
			layout_effect('editor.render_breakpoint', {
				'row':           item.row.str()
				'anchor':        item.anchor.clone()
				'session_state': item.status.clone()
			}, mut cx)
			result << element
		}
	}
	return result
}

pub fn (e &EditorElement) should_render_diff_review_button(frame &LayoutFrame, host &LayoutHost) ?DiffReviewPosition {
	if !host.settings.diff_review_enabled || !host.diff_review_visible { return none }
	indicator := host.diff_review_indicator or { return none }
	if !indicator.active { return none }
	index := layout_max_int(indicator.row - frame.visible_rows.start, 0)
	if index >= host.rows.len { return none }
	info := &host.rows[index]
	if info.expand != none { return none }
	buffer_id := info.buffer_id or { return none }
	if host.folded_buffers[buffer_id] or { false } { return none }
	return DiffReviewPosition{ row: indicator.row, buffer_row: info.buffer_row }
}

pub fn (e &EditorElement) layout_run_indicators(gutter &Gutter, host &LayoutHost, mut cx ElementContext) []UiElement {
	if side := e.split_side {
		if side == .left { return []UiElement{} }
	}
	// Task positions take priority over the row that deployed the menu.
	active := if host.code_menu_kind == .code_actions {
		host.task_menu_row or {
			if host.code_action_source == .indicator {
				host.task_indicator_row or { -1 }
			} else {
				-1
			}
		}
	} else {
		-1
	}
	mut result := []UiElement{}
	for item in host.run_indicators {
		if element := gutter.layout_item(item.row, item.element.clone(), mut cx) {
			mut anchor := ''
			for breakpoint in host.breakpoints {
				if breakpoint.row == item.row {
					anchor = breakpoint.anchor.clone()
					break
				}
			}
			layout_effect('editor.render_run_indicator', {
				'row':               item.row.str()
				'active':            (item.row == active).str()
				'breakpoint_anchor': anchor
				'task_status':       item.status.clone()
			}, mut cx)
			result << element
		}
	}
	return result
}

fn layout_decimal_digits(number int) int {
	mut n := layout_max_int(number, 1)
	mut digits := 1
	for n >= 10 {
		digits++
		n /= 10
	}
	return digits
}

pub fn (e &EditorElement) layout_expand_toggles(frame &LayoutFrame, host &LayoutHost, mut cx ElementContext) []PositionedElement {
	if host.settings.disable_expand_buttons { return []PositionedElement{} }
	mut result := []PositionedElement{}
	digits := layout_decimal_digits(host.settings.widest_line_number)
	git_width := frame.gutter_strip_width + frame.gutter.blame_width
	available_width := frame.gutter.left_padding - git_width
	for index, info in host.rows {
		expansion := info.expand or { continue }
		icon := match expansion.direction {
			.up { 'ExpandUp' }
			.down { 'ExpandDown' }
			.up_and_down { 'ExpandVertical' }
		}
		row_number := info.buffer_row or { -1 }
		wide := (digits >= host.settings.min_line_number_digits && row_number >= 0 && layout_decimal_digits(row_number + 1) == digits) || frame.gutter.right_padding == 0
		width := available_width + (if wide { f32(0) } else { frame.em_width }) - 5
		mut button := UiElement{
			id:     'expand-${index}'
			kind:   'icon_button'
			icon:   icon
			action: 'editor.expand_excerpt'
			data:   {
				'anchor':    expansion.anchor.clone()
				'direction': expansion.direction.str()
				'tooltip':   'Expand Excerpt'
			}
			styles: {
				'width':     width.str()
				'icon_size': (editor_font_size(&e.style.text, cx.rem_size) * 1.2).str()
				'color':     layout_color(host.theme.editor_line_number)
			}
		}
		origin := PixelPoint{ x: frame.gutter_bounds.origin.x + git_width + 1, y: frame.gutter_bounds.origin.y + frame.line_height * f32(f64(frame.visible_rows.start + index) - frame.scroll_position.y) + 1 }
		button.bounds.origin = origin
		result << PositionedElement{ element: button, origin: origin }
	}
	return result
}

pub fn (e &EditorElement) prepaint_expand_toggles(mut toggles []PositionedElement, mut cx ElementContext) {
	for mut toggle in toggles {
		layout_measure(mut toggle.element, PixelSize{}, mut cx)
		layout_place(mut toggle.element, toggle.origin, mut cx)
	}
}

pub fn (e &EditorElement) layout_line_numbers(gutter &Gutter, active_rows map[int]LineHighlightSpec, current_selection_head ?int, host &LayoutHost, mut cx ElementContext) map[int]LineNumberLayout {
	mut line_number_output := map[int]LineNumberLayout{}
	if !(host.show_line_numbers or { host.settings.line_numbers }) {
		return map[int]LineNumberLayout{}
	}
	relative := host.settings.relative_numbers && current_selection_head != none
	for index, info in gutter.row_infos {
		row := gutter.range.start + index
		buffer_row := if host.settings.relative_wrapped {
			info.buffer_row or { info.wrapped_buffer_row or { continue } }
		} else {
			info.buffer_row or { continue }
		}
		mut number := buffer_row + 1
		mut has_relative := false
		if relative {
			if relative_number := host.relative_rows[row] {
				number = relative_number
				has_relative = true
			}
		}
		if !has_relative && !host.settings.number_deleted_lines {
			if status := info.diff_status {
				if status.kind == .deleted { continue }
			}
		}
		spec := active_rows[row] or { LineHighlightSpec{} }
		color := LineNumberStyle.new(row in active_rows, spec.breakpoint, info.diff_status).color(&host.theme)
		shaped := e.shape_line_number(number.str(), color, mut cx)
		remainder := if gutter.line_height > 0 {
			f32(math.fmod(gutter.scroll_position.y * f64(gutter.line_height), f64(gutter.line_height)))
		} else {
			f32(0)
		}
		origin := PixelPoint{ x: gutter.bounds.origin.x + gutter.bounds.size.width - shaped.width - gutter.dimensions.right_padding, y: gutter.bounds.origin.y + f32(index) * gutter.line_height - remainder }
		bounds := Bounds{ origin: origin, size: PixelSize{ width: shaped.width, height: gutter.line_height } }
		hitbox_id := cx.emit(HostEffect{
			kind:   'window.insert_hitbox'
			bounds: bounds
			data:   {
				'behavior':    'normal'
				'line_number': number.str()
			}
		})
		segment := LineNumberSegment{ shaped_line: shaped, bounds: bounds, hitbox: Hitbox{ id: hitbox_id, bounds: bounds } }
		key := info.display_to_buffer_row
		mut entry := line_number_output[key] or { LineNumberLayout{} }
		entry.segments << segment
		line_number_output[key] = entry
	}
	return line_number_output.clone()
}

pub fn (e &EditorElement) layout_crease_toggles(frame &LayoutFrame, active_rows map[int]LineHighlightSpec, host &LayoutHost, mut cx ElementContext) []UiElement {
	if !host.settings.folds || !host.settings.full_mode || host.settings.companion || !host.settings.singleton {
		return []UiElement{}
	}
	mut result := []UiElement{}
	for index, info in host.rows {
		if info.expand != none { continue }
		row := info.multibuffer_row or { continue }
		element := host.crease_toggles[row] or { continue }
		display_row := frame.visible_rows.start + index
		mut toggle := element.clone()
		toggle.data['display_row'] = display_row.str()
		toggle.data['active'] = (display_row in active_rows).str()
		layout_effect('snapshot.render_crease_toggle', {
			'row':    row.str()
			'active': (display_row in active_rows).str()
		}, mut cx)
		result << toggle
	}
	return result
}

pub fn (e &EditorElement) prepaint_crease_toggles(mut toggles []UiElement, frame &LayoutFrame, mut cx ElementContext) {
	for mut toggle in toggles {
		row := (toggle.data['display_row'] or { frame.visible_rows.start.str() }).int()
		size := layout_measure(mut toggle, PixelSize{ height: frame.line_height * 0.55 }, mut cx)
		origin := PixelPoint{ x: frame.gutter_bounds.origin.x + frame.gutter.width - frame.gutter.right_padding + (frame.gutter.fold_area_width - size.width) / 2, y: frame.gutter_bounds.origin.y + frame.line_height * f32(f64(row) - frame.scroll_position.y) + (frame.line_height - size.height) / 2 }
		layout_place(mut toggle, origin, mut cx)
	}
}

pub fn (e &EditorElement) layout_crease_trailers(host &LayoutHost, mut cx ElementContext) []UiElement {
	mut result := []UiElement{}
	for index, info in host.rows {
		if info.expand != none { continue }
		row := info.multibuffer_row or { continue }
		if element := host.crease_trailers[row] {
			mut trailer := element.clone()
			trailer.data['line_index'] = index.str()
			layout_effect('snapshot.render_crease_trailer', {
				'row': row.str()
			}, mut cx)
			result << trailer
		}
	}
	return result
}

pub fn (e &EditorElement) prepaint_crease_trailers(trailers []UiElement, frame &LayoutFrame, mut cx ElementContext) []CreaseTrailerLayout {
	mut result := []CreaseTrailerLayout{}
	for supplied in trailers {
		mut element := supplied.clone()
		index := (element.data['line_index'] or { '-1' }).int()
		if index < 0 || index >= frame.line_layouts.len { continue }
		size := layout_measure(mut element, PixelSize{ height: frame.line_height }, mut cx)
		line := &frame.line_layouts[index]
		padding := if line.width == 0 { f32(0) } else { 4 * frame.em_width }
		// Source uses + scroll_pixel_position here, unlike the inline-blame offset.
		origin := PixelPoint{ x: frame.content_origin.x + f32(frame.scroll_pixels.x) + line.width + padding, y: frame.content_origin.y + frame.line_height * f32(f64(frame.visible_rows.start + index) - frame.scroll_position.y) + (frame.line_height - size.height) / 2 }
		layout_place(mut element, origin, mut cx)
		result << CreaseTrailerLayout{ element: element, bounds: Bounds{ origin: origin, size: size } }
	}
	return result
}

pub fn EditorElement.calculate_indent_guide_bounds(guide &IndentGuideSnapshot, line_height f32) IndentGuideBounds {
	mut rows := RowRange{ start: guide.start_row, end: guide.end_row }
	mut offset := f64(rows.start) * f64(line_height)
	mut length := f32(layout_max_int(guide.following_row - rows.start, 0)) * line_height
	if rows.end == guide.following_row { length += line_height }
	mut block_height := 0
	mut excerpt := false
	for block in guide.before {
		if block.excerpt_boundary || block.buffer_header {
			excerpt = true
			break
		}
		block_height += block.height
	}
	// Extend through preceding diagnostic blocks, but never through an excerpt header.
	if !excerpt {
		offset -= f64(block_height) * f64(line_height)
		length += f32(block_height) * line_height
		rows.start = layout_max_int(rows.start - block_height, 0)
	}
	block_height = 0
	excerpt = false
	for block in guide.after {
		if block.excerpt_boundary || block.buffer_header { excerpt = true }
		block_height += block.height
	}
	if excerpt { length -= f32(block_height) * line_height } else { rows.end = guide.following_row }
	return IndentGuideBounds{ offset_y: offset, length: length, rows: rows }
}

pub fn (e &EditorElement) layout_indent_guides(frame &LayoutFrame, host &LayoutHost) []IndentGuideLayout {
	guides := host.indent_guides or { return []IndentGuideLayout{} }
	mut result := []IndentGuideLayout{}
	for guide in guides {
		single_width := guide.column_width
		x := f32(f64(frame.content_origin.x + single_width * f32(guide.depth)) - frame.scroll_pixels.x)
		if x < frame.text_origin.x { continue }
		dimensions := EditorElement.calculate_indent_guide_bounds(&guide, frame.line_height)
		result << IndentGuideLayout{ origin: PixelPoint{ x: x, y: f32(f64(frame.content_origin.y) + dimensions.offset_y - frame.scroll_pixels.y) }, length: dimensions.length, single_indent_width: single_width, display_row_range: dimensions.rows, depth: guide.depth, active: guide.active, settings: guide.settings }
	}
	return result
}

// The imported language settings helper hides disabled coloring and clamps the
// selected width to the native 1..10 pixel range. Guide generation applies the
// separate enabled setting before these already-visible guides reach layout.
pub fn (settings IndentGuideSettings) visible_line_width(active bool) ?f32 {
	if settings.coloring == .disabled { return none }
	width := if active { settings.active_width } else { settings.width }
	return f32(math.min(f32(10), math.max(f32(1), width)))
}

pub fn EditorElement.depth_zero_indent_guide_padding_for_row(guides []IndentGuideLayout, row int) f32 {
	for guide in guides {
		if guide.depth != 0 || row < guide.display_row_range.start || row >= guide.display_row_range.end {
			continue
		}
		return 2 * (guide.settings.visible_line_width(guide.active) or { return 0 })
	}
	return 0
}

pub fn (e &EditorElement) layout_wrap_guides(frame &LayoutFrame, host &LayoutHost) []WrapGuideLayout {
	offset := frame.content_origin.x - f32(frame.scroll_position.x) * frame.em_advance
	scrollbar := if frame.scrollbars_visible { frame.vertical_scrollbar_width } else { f32(0) }
	mut result := []WrapGuideLayout{}
	for guide in host.wrap_guides {
		x := guide.column_width + offset
		if x >= frame.content_origin.x && x <= layout_right(frame.editor_bounds) - scrollbar {
			result << WrapGuideLayout{ x: x, active: guide.active }
		}
	}
	return result
}
