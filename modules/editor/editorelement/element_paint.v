// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

// Rust L10101: the ordering of these phases is observable. Backgrounds and
// spacers precede native block elements; sticky headers, minimap, scrollbars and
// floating menus paint afterwards. Deferred elements retain native priorities.
pub fn (mut e EditorElement) paint(mut layout EditorLayout, mut cx ElementContext) {
	if !layout.ready {
		cx.emit(HostEffect{ kind: 'element.frame_pending', editor_id: e.editor_id })
		return
	}
	paint_start := cx.paint_commands.len
	cx.line_number_paints.clear()
	cx.text.paint_pending.clear()
	cx.editor.bindings.clear()
	cx.editor.key_callbacks.clear()
	if layout.mode != .minimap {
		cx.emit(HostEffect{ kind: 'window.set_key_context', editor_id: e.editor_id, text: cx.editor.key_context.clone() })
		cx.emit(HostEffect{ kind: 'window.handle_input', editor_id: e.editor_id, entity_id: cx.editor.focus_handle, bounds: layout.hitbox.bounds })
		// GPUI action/key listeners are scoped to this rendered frame.
		e.register_actions(mut cx)
		e.register_key_listeners(&layout, mut cx)
	}
	old_rem := cx.rem_size
	old_mask := cx.content_mask
	if rem := e.rem_size(cx) { cx.rem_size = rem }
	cx.content_mask = old_mask.intersect(layout.hitbox.bounds)
	defer {
		cx.rem_size = old_rem
		cx.content_mask = old_mask
	}
	// mouse.rs and header.rs are sibling modules outside the requested source.
	// Their callbacks receive the retained PositionMap, including blame/hunk IDs.
	cx.emit(HostEffect{ kind: 'mouse.paint_listeners', editor_id: e.editor_id, bounds: layout.hitbox.bounds })
	content_mask := cx.content_mask
	if headers := (&layout).sticky_headers {
		if headers.lines.len > 0 {
			last := headers.lines.last()
			offset := last.offset + layout.position_map.line_height
			below := Bounds{ origin: layout.hitbox.bounds.origin.add(PixelPoint{0, offset}), size: PixelSize{layout.hitbox.bounds.size.width, f32(math.max(0, layout.hitbox.bounds.size.height - offset))} }
			cx.content_mask = content_mask.intersect(below)
		}
	}
	e.paint_background(mut layout, mut cx)
	e.paint_indent_guides(mut layout, mut cx)
	if layout.gutter_hitbox.bounds.size.width > 0 {
		e.paint_blamed_display_rows(mut layout, mut cx)
		e.paint_line_numbers(mut layout, mut cx)
	}
	e.paint_text(mut layout, mut cx)
	if layout.ui.blocks.spacer_blocks.len > 0 { e.paint_spacer_blocks(mut layout, mut cx) }
	if layout.gutter_hitbox.bounds.size.width > 0 {
		e.paint_gutter_highlights(mut layout, mut cx)
		e.paint_gutter_indicators(mut layout, mut cx)
	}
	if layout.ui.blocks.non_spacer_blocks.len > 0 { e.paint_non_spacer_blocks(mut layout, mut cx) }
	cx.content_mask = content_mask
	if header := layout.sticky_buffer_header { cx.paint_element(&header) }
	layout.sticky_buffer_header = none
	if headers := (&layout).sticky_headers {
		cx.emit(HostEffect{ kind: 'header.paint_sticky_headers', editor_id: e.editor_id })
		for line in headers.lines { cx.paint_element(&line.element) }
	}
	e.paint_minimap(mut layout, mut cx)
	e.paint_scrollbars(mut layout, mut cx)
	e.paint_edit_prediction_popover(mut layout, mut cx)
	e.paint_mouse_context_menu(mut layout, mut cx)
	// An adapter can discover an additional native shape/underline query during
	// paint. Do not publish a partially guessed frame; retain its requests.
	if cx.text.incomplete || cx.frame.request_pending || cx.missing_measurements {
		cx.paint_commands = cx.paint_commands[..paint_start].clone()
		cx.line_number_paints.clear()
		cx.text.paint_pending.clear()
		layout.ready = false
		cx.emit(HostEffect{ kind: 'element.frame_pending', editor_id: e.editor_id })
	}
}
