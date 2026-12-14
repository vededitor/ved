// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

// Rust L3594: an even divisor makes consecutive spacer patterns contiguous.
pub fn EditorElement.spacer_pattern_period(line_height f32, target_height f32) f32 {
	if line_height <= 0 || target_height <= 0 { return 0 }
	approximate := line_height / (2 * target_height)
	lower := layout_max_int(int(math.floor(approximate)), 1)
	upper := layout_max_int(int(math.ceil(approximate)), 1)
	floor_size := line_height / f32(2 * lower)
	ceil_size := line_height / f32(2 * upper)
	return if math.abs(floor_size - target_height) <= math.abs(ceil_size - target_height) {
		floor_size
	} else {
		ceil_size
	}
}

pub fn EditorElement.render_spacer_block(id u64, height int, line_height f32, padding f32, mut cx ElementContext) UiElement {
	period := EditorElement.spacer_pattern_period(line_height * cx.scale_factor, 16 * cx.scale_factor)
	return UiElement{
		id:       'block-${id}'
		kind:     'spacer_block'
		styles:   {
			'cursor':    'arrow'
			'width':     'full'
			'height':    (f32(height) * line_height).str()
			'display':   'flex'
			'direction': 'row'
		}
		children: [
			UiElement{
				kind:   'spacer_padding'
				styles: {
					'width':  padding.str()
					'height': 'full'
					'shrink': '0'
				}
			},
			UiElement{
				kind:     'spacer_pattern_container'
				styles:   {
					'flex':       '1'
					'height':     'full'
					'position':   'relative'
					'overflow_x': 'hidden'
				}
				children: [UiElement{
					kind:   'slash_pattern'
					styles: {
						'position':     'absolute'
						'top':          '0'
						'bottom':       '0'
						'right':        '0'
						'left':         (-padding).str()
						'foreground':   layout_color(cx.layout.theme.panel_background)
						'stroke_width': '2'
						'gap':          (period - 2).str()
					}
				}]
			},
		]
	}
}

fn layout_block_native_element(block &BlockSnapshot, frame &LayoutFrame, host &LayoutHost, guides []IndentGuideLayout, scroll_width f32, anchor_x f32, selected bool, mut cx ElementContext) UiElement {
	mut element := block.element.clone()
	match block.kind {
		.custom {
			data := {
				'anchor_x':             anchor_x.str()
				'line_height':          frame.line_height.str()
				'em_width':             frame.em_width.str()
				'block_id':             block.id.str()
				'height':               layout_max_int(block.height, 1).str()
				'selected':             selected.str()
				'max_width':            layout_max(frame.text_bounds.size.width, scroll_width).str()
				'indent_guide_padding': EditorElement.depth_zero_indent_guide_padding_for_row(guides, block.row).str()
			}
			element = layout_external_element('custom_block.render', 'block-${block.id}', data, &block.element, mut cx)
		}
		.folded_buffer, .buffer_header {
			buffer_selected := block.buffer_id in host.blocks.selected_buffer_ids
			sticky := host.blocks.sticky_header_buffer or { u64(0) }
			show := host.blocks.show_buffer_headers && (block.kind == .folded_buffer || sticky != block.buffer_id)
			if show {
				data := {
					'buffer_id':               block.buffer_id.str()
					'folded':                  (block.kind == .folded_buffer).str()
					'selected':                buffer_selected.str()
					'sticky':                  'false'
					'start_row':               block.row.str()
					'height':                  block.height.str()
					'latest_selection_anchor': host.blocks.latest_selection_anchors[block.buffer_id] or { '' }
				}
				element = layout_external_element('header.render_buffer_header', 'block-${block.id}', data, &block.element, mut cx)
				element.styles['right_padding'] = frame.right_margin.str()
			} else {
				element = UiElement{
					id:            'block-${block.id}'
					kind:          'buffer_header_placeholder'
					styles:        {
						'width':  'full'
						'height': (host.settings.file_header_height * frame.line_height).str()
					}
					measured_size: block.element.measured_size
				}
			}
		}
		.excerpt_boundary {
			element = UiElement{
				id:            'block-${block.id}'
				kind:          'excerpt_boundary'
				styles:        {
					'width': 'full'
				}
				children:      [UiElement{
					kind:   'separator'
					styles: {
						'position':   'absolute'
						'top':        (frame.line_height / 2).str()
						'height':     '1'
						'width':      'full'
						'background': layout_color(host.theme.border_variant)
					}
				}]
				measured_size: block.element.measured_size
			}
		}
		.spacer {
			element = EditorElement.render_spacer_block(block.id, block.height, frame.line_height, EditorElement.depth_zero_indent_guide_padding_for_row(guides, block.row), mut cx)
			element.measured_size = block.element.measured_size
		}
	}
	return element
}

pub fn (e &EditorElement) render_block(block &BlockSnapshot, available_width f32, frame &LayoutFrame, host &LayoutHost, guides []IndentGuideLayout, mut output RenderBlocksOutput, mut cx ElementContext) ?RenderedBlock {
	if frame.line_height <= 0 { return none }
	if block.kind == .custom && block.place_near && block.line_folded { return none }
	mut anchor_x := f32(0)
	mut line_width := f32(0)
	mut has_x := false
	if block.kind == .custom {
		index := block.align_to.row - frame.visible_rows.start
		mut line := LineWithInvisibles{}
		if index >= 0 && index < frame.line_layouts.len {
			line = frame.line_layouts[index].clone()
		} else if fallback := block.fallback_input {
			mut line_input := fallback.clone()
			line_input.rows = RowRange{ start: block.align_to.row, end: block.align_to.row + 1 }
			line_input.build.style = e.style.text.clone()
			line_input.build.text_width = frame.editor_width
			line_input.build.max_line_len = 1024
			line = layout_line(line_input, mut cx)
		} else {
			// Chunk retrieval belongs to DisplaySnapshot; the shaping/layout itself
			// resumes through the translated local layout_line above.
			layout_effect('display.highlighted_chunks', {
				'start':   block.align_to.row.str()
				'end':     (block.align_to.row + 1).str()
				'purpose': 'block_anchor'
			}, mut cx)
			cx.text.incomplete = true
			cx.missing_measurements = true
			return none
		}
		anchor_x = frame.gutter.width + frame.gutter.margin + line.x_for_index(block.align_to.column)
		line_width = frame.gutter.width + frame.gutter.margin + line.width
		has_x = true
	}
	mut selected := false
	for selection in host.blocks.selections {
		if !layout_point_le(selection.end, block.start) && !layout_point_le(block.end, selection.start) {
			selected = true
			break
		}
	}
	mut element := layout_block_native_element(block, frame, host, guides, output.scroll_width, anchor_x, selected, mut cx)
	preliminary := layout_measure(mut element, PixelSize{ width: available_width, height: -1 }, mut cx)
	quantized := f32(math.ceil(preliminary.height / frame.line_height)) * frame.line_height
	mut size := preliminary
	if preliminary.height != quantized {
		// A second native layout is required when the intrinsic height is not an
		// integral number of editor lines. Its supplied result is separate.
		if measured := block.quantized_size {
			element.measured_size = measured
			size = layout_measure(mut element, PixelSize{ width: available_width, height: quantized }, mut cx)
		} else {
			cx.missing_measurements = true
			cx.emit(HostEffect{
				kind:   'element.measure'
				text:   element.id.clone()
				data:   {
					'phase': 'quantized_block'
				}
				values: [f64(available_width), f64(quantized)]
			})
			return none
		}
	}
	mut height := layout_max_int(int(math.ceil(size.height / frame.line_height)), 1)
	mut row := layout_max_int(block.row + output.block_resize_offset, 0)
	mut x_offset := f32(0)
	mut is_block := true
	if block.kind == .custom && block.has_height {
		if block.place_near && has_x {
			margin := frame.em_width * 2
			gutter_width := frame.gutter.width + frame.gutter.margin
			if line_width + size.width + margin < frame.editor_width + gutter_width && (row - 1 !in output.row_block_types) && height == 1 && row > 0 {
				// A small diagnostic may occupy the end of its preceding text line.
				x_offset = line_width + margin
				row--
				is_block = false
				height = 0
				output.row_block_types[row] = false
			} else {
				max_offset := frame.editor_width + gutter_width - size.width
				min_offset := layout_max(anchor_x + frame.em_width - size.width, gutter_width)
				x_offset = layout_max(layout_min(anchor_x, max_offset), min_offset)
			}
		}
		if height != block.height {
			output.block_resize_offset += height - block.height
			output.resized_blocks[block.id] = height
		}
	}
	for offset in 0 .. height { output.row_block_types[row + offset] = is_block }
	return RenderedBlock{ element: element, size: size, row: row, x_offset: x_offset }
}

fn layout_block_width(block &BlockSnapshot, frame &LayoutFrame, fixed_width f32, scroll_width f32, focus_only bool) f32 {
	if !focus_only && block.place_near { return -1 }
	return match block.style {
		.fixed { f32(-1) }
		.sticky { frame.editor_bounds.size.width }
		.flex {
			layout_max(layout_max(frame.editor_bounds.size.width, fixed_width), frame.gutter.width + scroll_width + frame.extended_right_margin)
		}
		.spacer {
			layout_max(layout_max(frame.editor_bounds.size.width, fixed_width), scroll_width + frame.extended_right_margin)
		}
	}
}

pub fn (e &EditorElement) render_blocks(frame &LayoutFrame, host &LayoutHost, guides []IndentGuideLayout, mut cx ElementContext) RenderBlocksOutput {
	mut rendered_blocks := RenderBlocksOutput{ scroll_width: frame.scroll_width }
	mut fixed_width := f32(0)
	mut focus_seen := false
	focused_id := if focused := host.blocks.focused { focused.id } else { u64(0) }
	for block in host.blocks.blocks {
		if block.style != .fixed { continue }
		if block.id == focused_id { focus_seen = true }
		rendered := e.render_block(&block, -1, frame, host, guides.clone(), mut rendered_blocks, mut cx) or { continue }
		fixed_width = layout_max(fixed_width, rendered.size.width + frame.em_width)
		rendered_blocks.non_spacer_blocks << BlockLayout{
			id:               block.id
			x_offset:         rendered.x_offset
			row:              rendered.row
			element:          rendered.element
			available_space:  PixelSize{ width: -1, height: rendered.size.height }
			style:            .fixed
			overlaps_gutter:  true
			is_buffer_header: block.kind in [
				.buffer_header,
				.folded_buffer,
			]
			focus_handle:     block.focus_handle
		}
	}
	for block in host.blocks.blocks {
		if block.style == .fixed { continue }
		if block.id == focused_id { focus_seen = true }
		width := layout_block_width(&block, frame, fixed_width, rendered_blocks.scroll_width, false)
		rendered := e.render_block(&block, width, frame, host, guides.clone(), mut rendered_blocks, mut cx) or { continue }
		item := BlockLayout{
			id:               block.id
			x_offset:         rendered.x_offset
			row:              rendered.row
			element:          rendered.element
			available_space:  PixelSize{ width: width, height: rendered.size.height }
			style:            block.style
			overlaps_gutter:  !block.place_near && block.style != .spacer
			is_buffer_header: block.kind in [
				.buffer_header,
				.folded_buffer,
			]
			focus_handle:     block.focus_handle
		}
		if block.style == .spacer {
			rendered_blocks.spacer_blocks << item
		} else {
			rendered_blocks.non_spacer_blocks << item
		}
	}
	// Focused off-screen blocks must remain in the element tree to retain focus.
	if !focus_seen && host.blocks.focused_alive && host.blocks.focused_is_focused {
		if focused := host.blocks.focused {
			mut block := focused.clone()
			block.row = frame.visible_rows.end
			width := layout_block_width(&block, frame, fixed_width, rendered_blocks.scroll_width, true)
			if rendered := e.render_block(&block, width, frame, host, guides.clone(), mut rendered_blocks, mut cx) {
				rendered_blocks.non_spacer_blocks << BlockLayout{
					id:               block.id
					x_offset:         rendered.x_offset
					row:              none
					element:          rendered.element
					available_space:  PixelSize{ width: width, height: rendered.size.height }
					style:            block.style
					overlaps_gutter:  true
					is_buffer_header: block.kind in [
						.buffer_header,
						.folded_buffer,
					]
					focus_handle:     block.focus_handle
				}
			}
		}
	}
	if rendered_blocks.resized_blocks.len == 0 {
		rendered_blocks.scroll_width = layout_max(rendered_blocks.scroll_width, fixed_width - frame.gutter.width)
	}
	return rendered_blocks.clone()
}

pub fn (e &EditorElement) layout_blocks(mut blocks []BlockLayout, frame &LayoutFrame, mut cx ElementContext) {
	for mut block in blocks {
		mut origin := if row := block.row {
			PixelPoint{ x: frame.editor_bounds.origin.x + block.x_offset, y: frame.editor_bounds.origin.y + f32((f64(row) - frame.scroll_position.y) * f64(frame.line_height)) }
		} else {
			PixelPoint{ x: frame.editor_bounds.origin.x, y: layout_bottom(frame.editor_bounds) }
		}
		if block.style == .spacer {
			origin.x += frame.gutter_bounds.size.width + frame.gutter.margin
		}
		if block.style != .sticky { origin.x -= f32(frame.scroll_pixels.x) }
		layout_place(mut block.element, origin, mut cx)
		if focus := block.focus_handle {
			layout_effect('editor.set_focused_block', {
				'block_id':     block.id.str()
				'focus_handle': focus.str()
			}, mut cx)
		}
	}
}
