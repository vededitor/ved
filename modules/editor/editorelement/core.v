// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

// Rust L369/L377. The external entity handle retains its stable identity;
// the element owns its style and optional split-side value.
pub fn EditorElement.new(editor_id u64, style EditorStyle) EditorElement {
	$if !ownership ? {
		$compile_error('Build editorelement with V -ownership')
	}
	return EditorElement{ editor_id: editor_id, style: style }
}

pub fn (mut e EditorElement) set_split_side(side SplitSide) { e.split_side = side }

// Rust L8403: UI controls scale with buffer text only in full/minimap modes.
pub fn (e &EditorElement) rem_size(cx &ElementContext) ?f32 {
	if cx.editor.mode == .minimap || (cx.editor.mode == .full && cx.editor.scale_ui_elements_with_buffer_font_size) {
		if e.style.text.font_size_is_rem { return e.style.text.font_size * 16 }
		// The default 14px UI text on a 16px base is 0.875rem. Add its
		// remaining fraction to one rem to obtain the UI scaling factor.
		return e.style.text.font_size * (1 + (1 - f32(14) / 16))
	}
	return none
}

pub fn (e &EditorElement) editor_with_selections(cx &ElementContext) ?u64 {
	if cx.editor.mode == .minimap {
		if !cx.editor.parent_editor_alive { return none }
		return cx.editor.parent_editor_id
	}
	if !cx.editor.alive { return none }
	return e.editor_id
}

// Rust L8469/L8477/L8487: explicitly scoped guards replace Rc<Cell<usize>>.
// The caller defers drop until its prepaint attempt (including recursion) ends.
pub fn (mut state EditorRequestLayoutState) increment_prepaint_depth() EditorPrepaintGuard {
	state.prepaint_depth++
	return EditorPrepaintGuard{ depth: state.prepaint_depth }
}

pub fn (state &EditorRequestLayoutState) has_remaining_prepaint_depth() bool {
	return state.prepaint_depth < state.max_prepaint_depth
}

pub fn (mut guard EditorPrepaintGuard) drop(mut state EditorRequestLayoutState) {
	if guard.released { return }
	guard.released = true
	if state.prepaint_depth > 0 { state.prepaint_depth-- }
}

pub fn (e &EditorElement) id() ?string { return none }

pub fn (e &EditorElement) source_location() ?string { return none }

fn editor_font_size(style &EditorTextStyle, rem_size f32) f32 {
	return if style.font_size_is_rem { style.font_size * rem_size } else { style.font_size }
}

fn (state &EditorState) style_snapshot() ?EditorStyle {
	if style := state.style { return style.clone() }
	return none
}

// An external DisplayMap mutation can synchronously supply a fresh snapshot.
// Without that adapter result the frame stays pending and cannot be painted.
fn consume_snapshot_update(kind string, mut cx ElementContext) bool {
	for i in 0 .. cx.frame.updates.len {
		if cx.frame.updates[i].kind != kind { continue }
		update := cx.frame.updates[i].clone()
		cx.frame.updates.delete(i)
		cx.frame.snapshot = update.snapshot.clone()
		if layout := update.layout { cx.layout = layout.clone() }
		if chunks := update.visible_chunks { cx.frame.visible_chunks = chunks.clone() }
		if chunks := update.longest_line_chunks { cx.frame.longest_line_chunks = chunks.clone() }
		return true
	}
	cx.frame.request_pending = true
	return false
}

fn set_editor_wrap_width(width ?f32, mut cx ElementContext) bool {
	if cx.editor.wrap_width == width { return false }
	cx.editor.wrap_width = width
	cx.emit(HostEffect{
		kind:      'editor.set_wrap_width'
		editor_id: cx.editor.id
		flag:      width != none
		values:    [f64(width or { 0 })]
	})
	consume_snapshot_update('wrap_width', mut cx)
	return true
}

// Rust L8505: native layout IDs are opaque request handles. Auto-height
// requests retain a measured callback whose implementation is below.
pub fn (mut e EditorElement) request_layout(mut cx ElementContext) LayoutRequest {
	cx.editor.style = e.style.clone()
	cx.emit(HostEffect{ kind: 'editor.set_style', editor_id: e.editor_id, style: e.style.clone() })
	mut request := LayoutRequest{}
	match cx.editor.mode {
		.single_line { request.height = e.style.text.line_height }
		.auto_height { request.measured = true }
		.minimap { request.height_relative = true }
		.full {
			if cx.editor.sizing_behavior == .size_by_content {
				request.height = f32(cx.frame.snapshot.max_point.row + 1) * e.style.text.line_height
			} else {
				request.height_relative = true
			}
		}
	}
	request.id = cx.emit(HostEffect{
		kind:      if request.measured {
			'window.request_measured_layout'
		} else {
			'window.request_layout'
		}
		editor_id: e.editor_id
		data:      {
			'width_relative':  request.width_relative.str()
			'height_relative': request.height_relative.str()
		}
		values:    [f64(request.width or { -1 }), f64(request.height or { -1 })]
	})
	return request
}

// Rust L11369: full and auto-height editors share exactly the same wrap rule.
pub fn calculate_wrap_width(soft_wrap SoftWrap, editor_width f32, em_width f32) ?f32 {
	match soft_wrap.kind {
		.git_diff { return none }
		.none { return f32(math.ceil(f32(1024 / 2) * em_width)) }
		.editor_width { return editor_width }
		.bounded {
			return f32(math.min(editor_width, f32(math.ceil(f32(soft_wrap.column) * em_width))))
		}
	}
}

// Rust L11386. A measured layout has no result until a definite width exists.
pub fn compute_auto_height_layout(min_lines int, max_lines ?int, known KnownDimensions, available_width ?f32, mut cx ElementContext) ?PixelSize {
	width := known.width or { available_width or { return none } }
	if height := known.height { return PixelSize{width, height} }
	if !cx.metrics.available {
		cx.frame.request_pending = true
		cx.emit(HostEffect{ kind: 'text.font_metrics', editor_id: cx.editor.id })
		return none
	}
	style := cx.editor.style_snapshot() or { return none }
	line_height := style.text.line_height
	em_width := cx.metrics.em_width
	cx.editor.gutter_dimensions = cx.frame.gutter
	text_width := width - cx.frame.gutter.width
	editor_width := text_width - cx.frame.gutter.margin - em_width - em_width
	mut wrap_width := calculate_wrap_width(cx.editor.soft_wrap, editor_width, em_width)
	if wrap := wrap_width {
		wrap_width = f32(math.min(wrap, editor_width))
		set_editor_wrap_width(wrap_width, mut cx)
	}
	if cx.frame.request_pending { return none }
	scroll_height := f32(cx.frame.snapshot.max_point.row + 1) * line_height
	mut height := f32(math.max(scroll_height, line_height * min_lines))
	if limit := max_lines { height = f32(math.min(height, line_height * limit)) }
	return PixelSize{width, height}
}

pub fn gutter_bounds(editor_bounds Bounds, dimensions LayoutGutterDimensions) Bounds {
	return Bounds{ origin: editor_bounds.origin, size: PixelSize{dimensions.width, editor_bounds.size.height} }
}

pub fn (layout &EditorLayout) line_end_overshoot() f32 {
	return 0.15 * layout.position_map.line_height
}
