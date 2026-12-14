// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// These three readers mirror GPUI LineLayout methods at the pinned revision.
// Their glyph positions/font identities are supplied by the native shaper.
pub fn (line &ShapedLine) x_for_index(index int) f32 {
	for glyph in line.glyphs { if glyph.index >= index { return glyph.x } }
	return line.width
}

pub fn (line &ShapedLine) index_for_x(x f32) ?int {
	if x >= line.width { return none }
	for i := line.glyphs.len - 1; i >= 0; i-- {
		if line.glyphs[i].x <= x { return line.glyphs[i].index }
	}
	return 0
}

pub fn (line &ShapedLine) font_id_for_index(index int) ?int {
	for glyph in line.glyphs { if glyph.index >= index { return glyph.font_id } }
	return none
}

fn (host &TextHost) shaped_sample(text string, font_size f32, runs []TextRun) ?ShapedLine {
	for sample in host.shaping_samples {
		if sample.text == text && sample.font_size == font_size && sample.runs == runs {
			return sample.line.clone()
		}
	}
	return none
}

pub fn shape_text_line(text string, font_size f32, runs []TextRun, mut cx ElementContext) ShapedLine {
	if line := cx.text.shaped_sample(text, font_size, runs.clone()) { return line }
	if text.len == 0 { return ShapedLine{ font_size: font_size, runs: runs.clone() } }
	request_id := cx.emit(HostEffect{ kind: 'text.shape_line', text: text.clone(), values: [f64(font_size)] })
	cx.text.shape_requests << ShapeRequest{ request_id: request_id, text: text.clone(), font_size: font_size, runs: runs.clone() }
	cx.text.incomplete = true
	return ShapedLine{ text: text, len: text.len, font_size: font_size, runs: runs.clone(), pending: true }
}

fn (host &TextHost) underline_bounds_sample(origin PixelPoint, width f32, style UnderlineStyle) ?Bounds {
	for sample in host.underline_bounds_samples {
		if sample.origin == origin && sample.width == width && sample.style == style {
			return sample.bounds
		}
	}
	return none
}

fn text_underline_bounds(origin PixelPoint, width f32, style UnderlineStyle, mut cx ElementContext) Bounds {
	if bounds := cx.text.underline_bounds_sample(origin, width, style) { return bounds }
	request_id := cx.emit(HostEffect{ kind: 'text.underline_bounds', position: origin, values: [f64(width)] })
	cx.text.underline_bounds_requests << UnderlineBoundsRequest{ request_id: request_id, origin: origin, width: width, style: style }
	cx.text.incomplete = true
	return Bounds{}
}

fn (host &TextHost) contrast_sample(foreground Color, background Color, minimum f32) ?Color {
	for sample in host.contrast_samples {
		if sample.foreground == foreground && sample.background == background && sample.minimum == minimum {
			return sample.result
		}
	}
	return none
}

fn text_minimum_contrast(foreground Color, background Color, minimum f32, mut cx ElementContext) Color {
	if minimum <= 0 { return foreground }
	if color := cx.text.contrast_sample(foreground, background, minimum) { return color }
	request_id := cx.emit(HostEffect{ kind: 'text.ensure_minimum_contrast', values: [f64(minimum)] })
	cx.text.contrast_requests << ContrastRequest{ request_id: request_id, foreground: foreground, background: background, minimum: minimum }
	cx.text.incomplete = true
	return foreground
}

fn (host &TextHost) renderer_sample(id u64, max_width f32, available_width ?f32, line_height f32) ?ChunkRendererSample {
	for sample in host.chunk_renderers {
		if sample.id == id && sample.max_width == max_width && sample.available_width == available_width && sample.line_height == line_height {
			return sample.clone()
		}
	}
	return none
}

fn text_render_chunk(id u64, max_width f32, available_width ?f32, line_height f32, mut cx ElementContext) ChunkRendererSample {
	if sample := cx.text.renderer_sample(id, max_width, available_width, line_height) {
		return sample
	}
	cx.emit(HostEffect{
		kind:      'text.render_chunk'
		entity_id: id
		values:    [
			f64(max_width),
			f64(available_width or { -1 }),
			f64(line_height),
		]
	})
	cx.text.incomplete = true
	return ChunkRendererSample{ id: id, element: UiElement{ id: 'missing-chunk-${id}', kind: 'external', visible: false } }
}

fn text_native_paint(kind string, line &ShapedLine, origin PixelPoint, line_height f32, mut cx ElementContext) {
	if line.pending {
		cx.text.incomplete = true
		return
	}
	id := cx.allocate_id()
	cx.text.paint_requests << NativeTextPaint{ request_id: id, kind: kind.clone(), origin: origin, line_height: line_height, line: line.clone() }
	cx.text.paint_pending[id] = true
	cx.paint(PaintCommand{ request_id: id, kind: kind, bounds: Bounds{ origin: origin, size: PixelSize{line.width, line_height} }, text: line.text.clone(), font_size: line.font_size, line_height: line_height })
}

fn (host &TextHost) underline_paint_sample(input &UnderlinePaintInput) ?UnderlinePaintSample {
	for sample in host.underline_paint_samples {
		if sample.input == *input { return sample.clone() }
	}
	return none
}

// The callback list depends on the actual native Result: a glyph error can
// return before later callbacks run. Request the performed operation's record,
// never a predicted list derived from shaping or a second rasterization.
fn text_prepare_underline_paint(line &ShapedLine, origin PixelPoint, line_height f32, mut cx ElementContext) ?UnderlinePaintSample {
	if line.pending {
		cx.text.incomplete = true
		return none
	}
	input := UnderlinePaintInput{ line: line.clone(), origin: origin, line_height: line_height, mask: cx.content_mask, scale_factor: cx.scale_factor }
	if sample := cx.text.underline_paint_sample(&input) { return sample }
	// GPUI's empty glyph walk emits neither drawing nor underline callbacks.
	if line.glyphs.len == 0 { return UnderlinePaintSample{ input: input } }
	id := cx.emit(HostEffect{ kind: 'text.paint_with_underline_handler', position: origin, bounds: cx.content_mask, values: [
		f64(line_height),
		f64(cx.scale_factor),
	] })
	cx.text.underline_paint_requests << UnderlinePaintRequest{ request_id: id, input: input }
	cx.text.incomplete = true
	return none
}

fn text_replay_underline_segment(native_record_id u64, input &UnderlinePaintInput, mut cx ElementContext) {
	if native_record_id == 0 { return }
	id := cx.allocate_id()
	cx.text.paint_requests << NativeTextPaint{ request_id: id, kind: 'text_handler_segment', native_record_id: native_record_id, origin: input.origin, line_height: input.line_height, line: input.line.clone() }
	cx.paint(PaintCommand{ request_id: id, kind: 'text_handler_segment', bounds: Bounds{ origin: input.origin, size: PixelSize{input.line.width, input.line_height} } })
}

pub fn (line &ShapedLine) paint(origin PixelPoint, line_height f32, mut cx ElementContext) {
	text_native_paint('text', line, origin, line_height, mut cx)
}

// GPUI text/background painting returns Result. Consume the native completion
// once to preserve each source log_err call. Line-number painting also has a
// success-only cursor-style continuation, which remains owned by EditorElement.
// A new or discarded frame clears pending IDs, so stale native replies do not
// apply effects to a later frame. Underline rasterization has no Result.
pub fn (e &EditorElement) complete_text_paint(request_id u64, failure ?string, mut cx ElementContext) {
	if !(cx.text.paint_pending[request_id] or { false }) { return }
	cx.text.paint_pending.delete(request_id)
	if request_id in cx.line_number_paints {
		e.complete_line_number_paint(request_id, failure, mut cx)
		return
	}
	if message := failure { cx.emit(HostEffect{ kind: 'log.error', text: message.clone() }) }
}

fn text_paint_underline(origin PixelPoint, width f32, style UnderlineStyle, exclusions []PixelRange, mut cx ElementContext) {
	id := cx.allocate_id()
	cx.text.paint_requests << NativeTextPaint{ request_id: id, kind: 'underline', origin: origin, width: width, style: style, exclusions: exclusions.clone() }
	cx.paint(PaintCommand{ request_id: id, kind: 'underline', bounds: Bounds{ origin: origin, size: PixelSize{width, style.thickness} }, color: style.color })
}

// Exact GPUI helper: padding above the glyph + ascent + 0.618 * descent.
fn text_underline_offset(line_height f32, ascent f32, descent f32) f32 {
	return (line_height - ascent - descent) / 2 + ascent + descent * f32(0.618)
}

fn text_style_run(style &EditorTextStyle, len int) TextRun {
	return TextRun{ len: len, font_id: style.font_id, font_features: style.font_features.clone(), color: style.color, background_color: style.background_color, underline: style.underline, strikethrough: style.strikethrough }
}

fn text_chunk_style(chunk &HighlightedChunk, base &EditorTextStyle) EditorTextStyle {
	if style := chunk.style { return style.clone() }
	return base.clone()
}

// Native string indices are UTF-8 byte indices, never rune counts.
fn text_char_boundary(text &string, index int) bool {
	return index == 0 || index == text.len || (index > 0 && index < text.len && ((*text)[index] & u8(0xc0)) != u8(0x80))
}

fn text_is_whitespace(c rune) bool {
	return c in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680), rune(0x2028),
		rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (c >= rune(0x2000) && c <= rune(0x200a))
}
