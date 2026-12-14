// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/editor/src/element/header.rs.
module editorheader

import sync.arc

fn subtract_rows(value u32, amount u32) u32 {
	return if value > amount { value - amount } else { 0 }
}

fn scroll_row(value f64) u32 {
	return if value <= 0 {
		0
	} else if value >= f64(max_u32) {
		max_u32
	} else {
		u32(value)
	}
}

pub fn (editor &EditorElement) sticky_headers(snapshot &Snapshot, mut host Host) []StickyHeader {
	mut ends := []u32{}
	mut rows := []StickyHeader{}
	for item in snapshot.sticky_items {
		selection := host.point_for_anchor(snapshot, item.selection_start, item.selection_start.buffer_id)
		source := host.point_for_anchor(snapshot, item.source_text_start, item.source_text_start.buffer_id)
		start := TextPoint{
			row:    selection.row
			column: if source.row == selection.row {
				source.column
			} else {
				0
			}
		}
		end := host.point_for_anchor(snapshot, item.range_end, item.range_end.buffer_id)
		row := host.display_row(snapshot, start)
		if rows.len > 0 && rows[rows.len - 1].sticky_row == row { continue }
		end_row := host.display_row(snapshot, end)
		max_row := subtract_rows(end_row, 1)
		if max_row <= row { continue }
		for ends.len > 0 && ends[ends.len - 1] <= row { ends.pop() }
		depth := ends.len
		adjusted := snapshot.scroll_top + f64(depth)
		if f64(row) >= adjusted || f64(end_row) <= adjusted { continue }
		max_offset := f64(max_row) - snapshot.scroll_top
		offset := if f64(depth) < max_offset { f64(depth) } else { max_offset }
		ends << end_row
		rows << StickyHeader{ sticky_row: row, start_point: start, offset: offset }
	}
	return rows
}

pub fn (editor &EditorElement) should_show_buffer_headers() bool {
	return editor.split_side == none
}

pub fn (editor &EditorElement) layout_sticky_buffer_header(excerpt &Excerpt, scroll_position Point,
	line_height f64, right_margin f64, snapshot &Snapshot, hitbox Hitbox,
	selected_buffer_ids []u64, blocks []BlockLayout, latest_selection_anchors map[u64]Anchor,
	mut host Host) BufferHeaderLayout {
	mut config := host.configuration()
	defer { config.drop() }
	theme := host.theme()
	jump := header_jump_data(snapshot, scroll_row(scroll_position.y), config.file_header_height + config.excerpt_header_height, excerpt, latest_selection_anchors, mut host)
	available := hitbox.bounds.size.width - right_margin
	header := Node{
		kind:       .v_flex
		properties: {
			'width':    'full'
			'position': 'relative'
		}
		children:   [
			Node{
				kind:       .gradient
				properties: {
					'width':    available.str()
					'height':   (f64(config.file_header_height) * line_height).str()
					'position': 'absolute'
					'top':      '0'
				}
				gradient:   [Gradient{ angle: 0, start_color: theme.editor_background.with_opacity(0), start_offset: 0, end_color: theme.editor_background.clone(), end_offset: 0.6 }]
			},
			render_buffer_header(&editor.editor, excerpt, false, excerpt.buffer_id in selected_buffer_ids, true, jump, mut host),
		]
	}
	mut origin := hitbox.bounds.origin
	// Move floating header up to avoid colliding with the next buffer header.
	for block in blocks {
		if !block.is_buffer_header { continue }
		display_row := block.row or { continue }
		if display_row <= scroll_row(scroll_position.y) { continue }
		max_row := subtract_rows(display_row, config.file_header_height)
		offset := scroll_position.y - f64(max_row)
		if offset > 0 { origin = Point{ x: origin.x, y: origin.y - offset * line_height } }
		break
	}
	host.prepaint_root(&header, origin, available, true)
	return BufferHeaderLayout{ root: header, origin: origin, available_width: available }
}

pub fn (editor &EditorElement) layout_sticky_headers(snapshot &Snapshot, options LayoutOptions,
	wrapping &WrapLookup, mut host Host) ?StickyHeaders {
	mut config := host.configuration()
	defer { config.drop() }
	show_numbers := snapshot.show_line_numbers or { config.default_line_numbers }
	rows := editor.sticky_headers(snapshot, mut host)
	mut lines := []StickyHeaderLine{}
	for index := rows.len - 1; index >= 0; index-- {
		row := &rows[index]
		line := host.layout_line(editor, row.sticky_row, snapshot, options.editor_width, wrapping)
		mut number := []ShapedLine{}
		if show_numbers {
			start_row := host.display_row(snapshot, row.start_point)
			mut value := row.start_point.row + 1
			if base := options.relative_to {
				if options.relative_line_numbers != .disabled {
					delta := host.relative_line_delta(snapshot, base, start_row, options.relative_line_numbers == .wrapped)
					if delta != 0 {
						value = u32(if delta < 0 { u64(-(delta + 1)) + 1 } else { u64(delta) })
					}
				}
			}
			theme := host.theme()
			number << host.shape_line_number(value.str(), theme.editor_line_number.clone())
		}
		host.populate_point_diagnostics(snapshot, row.sticky_row, row.sticky_row + 1, &line)
		lines << new_sticky_header_line(row.sticky_row, options.line_height * row.offset, line, number,
			options.line_height, editor.style.text_align, options.scroll_pixel_position, options.content_origin,
			options.gutter_hitbox, options.text_hitbox, mut host)
	}
	lines.reverse_in_place()
	if lines.len == 0 { return none }
	theme := host.theme()
	return StickyHeaders{ lines: lines, gutter_background: theme.editor_gutter_background.clone(), content_background: editor.style.background.clone(), gutter_right_padding: options.gutter_dimensions.right_padding }
}

pub fn (mut editor EditorElement) paint_sticky_headers(mut layout EditorLayout, mut host Host) {
	if layout.sticky_headers.len == 0 { return }
	mut headers := layout.sticky_headers.pop()
	if headers.lines.len == 0 {
		layout.sticky_headers << headers
		return
	}
	last_offset := headers.lines[headers.lines.len - 1].offset
	whitespace := host.whitespace_setting(&editor.editor)
	headers.paint(&layout, whitespace, mut host)
	mut hitboxes := []Hitbox{}
	mut hovered := ?u64(none)
	for index in 0 .. headers.lines.len {
		hitbox := headers.lines[index].hitbox
		hitboxes << hitbox
		if hovered == none && host.hovered(hitbox) { hovered = hitbox.id }
	}
	host.register_mouse_move(StickyHoverHandler{ hitboxes: hitboxes, hovered: hovered })
	for index in 0 .. headers.lines.len {
		line := &headers.lines[index]
		host.register_mouse_down(StickyClickHandler{
			editor:       editor.editor.clone()
			hitbox:       line.hitbox
			row:          line.row
			line:         line.line.clone()
			position_map: layout.position_map.native.clone()
			line_index:   uint(index)
		})
	}
	bounds := layout.position_map.text_hitbox.bounds
	top := bounds.origin.y + last_offset + layout.position_map.line_height
	border := host.pixel_snap_bounds(Bounds{
		origin: Point{ x: layout.gutter_hitbox.bounds.origin.x, y: top }
		size:   Size{ width: bounds.right() - layout.gutter_hitbox.bounds.origin.x, height: 1 }
	})
	theme := host.theme()
	host.paint_quad(border, theme.border_variant.clone())
	layout.sticky_headers << headers
}

pub fn (mut headers StickyHeaders) paint(layout &EditorLayout, whitespace Whitespace, mut host Host) {
	height := layout.position_map.line_height
	for index := headers.lines.len - 1; index >= 0; index-- {
		offset := headers.lines[index].offset
		available := headers.lines[index].available_text_width
		hitbox := headers.lines[index].hitbox
		host.begin_layer()
		gutter := Bounds{ origin: Point{ x: layout.gutter_hitbox.bounds.origin.x, y: layout.gutter_hitbox.bounds.origin.y + offset }, size: Size{ width: layout.gutter_hitbox.bounds.size.width, height: height } }
		text_bounds := Bounds{ origin: Point{ x: layout.position_map.text_hitbox.bounds.origin.x, y: layout.position_map.text_hitbox.bounds.origin.y + offset }, size: Size{ width: available, height: height } }
		host.paint_quad(gutter, headers.gutter_background.clone())
		host.paint_quad(text_bounds, headers.content_background.clone())
		if host.hovered(hitbox) {
			theme := host.theme()
			host.paint_quad(gutter, theme.panel_overlay_hover.clone())
			host.paint_quad(text_bounds, theme.panel_overlay_hover.clone())
		}
		headers.lines[index].paint(layout, headers.gutter_right_padding, available, layout.content_origin, height, whitespace, mut host)
		host.end_layer()
		host.set_ibeam(hitbox)
	}
}

pub fn new_sticky_header_line(row u32, offset f64, line LineData, number []ShapedLine, height f64,
	align TextAlign, scroll Point, origin Point, gutter Hitbox, text_box Hitbox, mut host Host) StickyHeaderLine {
	elements := host.prepaint_line(&line, height, scroll, origin, offset, align, text_box.bounds.size.width)
	bounds := Bounds{ origin: Point{ x: gutter.bounds.origin.x, y: gutter.bounds.origin.y + offset }, size: Size{ width: text_box.bounds.right() - gutter.bounds.origin.x, height: height } }
	available := bounds.size.width - gutter.bounds.size.width
	hitbox := host.insert_hitbox(bounds, true)
	return StickyHeaderLine{
		row:                  row
		offset:               offset
		line:                 arc.new(line)
		line_number:          number
		elements:             elements
		available_text_width: if available > 0 { available } else { 0 }
		hitbox:               hitbox
	}
}

pub fn (mut line StickyHeaderLine) paint(layout &EditorLayout, right_padding f64, available f64, origin Point,
	height f64, whitespace Whitespace, mut host Host) {
	host.push_mask(Bounds{ origin: Point{ x: layout.position_map.text_hitbox.bounds.origin.x, y: layout.position_map.text_hitbox.bounds.origin.y + line.offset }, size: Size{ width: available, height: height } })
	host.draw_line(line.line.get(), layout, line.row, origin, line.offset, whitespace, true)
	for index in 0 .. line.elements.len { host.paint_element(&line.elements[index]) }
	host.pop_mask()
	if line.line_number.len > 0 {
		number := &line.line_number[0]
		number_origin := Point{ x: layout.gutter_hitbox.bounds.origin.x + layout.gutter_hitbox.bounds.size.width - right_padding - number.width, y: layout.gutter_hitbox.bounds.origin.y + line.offset }
		host.paint_line_number(number, number_origin, height, .left) or { host.log_error(err.msg()) }
	}
}

pub fn header_jump_data(snapshot &Snapshot, block_row u32, height u32, excerpt &Excerpt,
	latest map[u64]Anchor, mut host Host) JumpData {
	mut anchor := excerpt.primary_start
	mut buffer := excerpt.buffer_id
	mut start := excerpt.context_start
	if latest_anchor := latest[excerpt.buffer_id] {
		if resolved := host.buffer_anchor(snapshot, latest_anchor) {
			anchor = resolved.anchor
			buffer = resolved.buffer_id
			offset := host.anchor_offset(snapshot, anchor, buffer)
			for candidate in snapshot.excerpts {
				if candidate.buffer_id != anchor.buffer_id { continue }
				start_offset := host.anchor_offset(snapshot, candidate.context_start, buffer)
				end_offset := host.anchor_offset(snapshot, candidate.context_end, buffer)
				if start_offset <= offset && offset <= end_offset {
					start = candidate.context_start
					break
				}
			}
		}
	}
	position := host.point_for_anchor(snapshot, anchor, buffer)
	distance := if anchor == start {
		u32(0)
	} else {
		subtract_rows(position.row, host.point_for_anchor(snapshot, start, buffer).row)
	}
	return JumpData{ anchor: anchor, position: position, line_offset_from_top: subtract_rows(block_row + height + distance, scroll_row(snapshot.scroll_anchor_top)) }
}

pub fn (handler &StickyHoverHandler) handle(event MouseEvent, mut host Host) {
	if !event.bubble { return }
	mut current := ?u64(none)
	for box in handler.hitboxes {
		if host.hovered(box) {
			current = box.id
			break
		}
	}
	if handler.hovered != current { host.refresh() }
}

pub fn (handler &StickyClickHandler) handle(event MouseEvent, mut host Host) {
	if !event.bubble || !event.left || !host.hovered(handler.hitbox) { return }
	point := host.nearest_valid_point(&handler.position_map, event.position, handler.row, handler.line.get())
	anchor := host.display_point_anchor(&handler.editor, point)
	host.change_selection(&handler.editor, SelectionChange{ anchor: anchor, top_relative: f64(handler.line_index) })
	host.stop_propagation()
}
