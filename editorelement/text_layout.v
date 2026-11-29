// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

import math

struct TextLineBuilder implements IClone {
mut:
	line                 string
	fragments            []LineFragment
	invisibles           []Invisible
	diagnostic_ranges    []DiagnosticSeverityRange
	styles               []TextRun
	width                f32
	len                  int
	byte_offset          int
	row                  int
	non_whitespace_added bool
	exceeded             bool
	pending              bool
}

fn (mut builder TextLineBuilder) flush_fragment(input &LineBuildInput, mut cx ElementContext) {
	segments := if builder.row < input.bg_segments_per_row.len {
		input.bg_segments_per_row[builder.row].clone()
	} else {
		[]ColoredPointRange{}
	}
	runs := if segments.len == 0 {
		builder.styles.clone()
	} else {
		LineWithInvisibles.split_runs_by_bg_segments(builder.styles.clone(), segments, input.minimum_contrast, builder.len, mut cx)
	}
	line := shape_text_line(builder.line.clone(), input.style.font_size, runs, mut cx)
	builder.width += line.width
	builder.len += line.len
	builder.pending = builder.pending || line.pending
	builder.fragments << LineFragment{ kind: .text, line: line }
	builder.line = ''
	builder.styles = []TextRun{}
}

fn (mut builder TextLineBuilder) finish_line(input &LineBuildInput, mut cx ElementContext) LineWithInvisibles {
	builder.flush_fragment(input, mut cx)
	result := LineWithInvisibles{ width: builder.width, len: builder.len, fragments: builder.fragments.clone(), invisibles: builder.invisibles.clone(), diagnostic_underline_severity_ranges: builder.diagnostic_ranges.clone(), font_size: input.style.font_size, pending: builder.pending }
	builder.line = ''
	builder.fragments = []LineFragment{}
	builder.invisibles = []Invisible{}
	builder.diagnostic_ranges = []DiagnosticSeverityRange{}
	builder.styles = []TextRun{}
	builder.width = 0
	builder.len = 0
	builder.byte_offset = 0
	builder.non_whitespace_added = false
	builder.exceeded = false
	builder.pending = false
	builder.row++
	return result.clone()
}

// Rust L7453: preserve the distinction between shaped text and native elements
// without attempting to serialize the external element's runtime state.
pub fn (fragment &LineFragment) debug_string() string {
	if fragment.kind == .text { return 'Text(${fragment.line})' }
	return 'Element { size: ${fragment.size}, len: ${fragment.len} }'
}

// Rust L7466. `byte_offset` is the logical line offset; it survives flushing a
// text fragment before an inlay/replacement. This is separate from the current
// shape buffer so invisible markers keep their UTF-8 positions.
pub fn LineWithInvisibles.from_chunks(chunks []HighlightedChunk, raw_input LineBuildInput, mut cx ElementContext) []LineWithInvisibles {
	mut input := raw_input.clone()
	input.style.font_size = editor_font_size(&raw_input.style, cx.rem_size)
	input.style.font_size_is_rem = false
	if input.max_line_count <= 0 { return []LineWithInvisibles{} }
	mut layouts := []LineWithInvisibles{}
	mut builder := TextLineBuilder{}
	mut all_chunks := chunks.clone()
	all_chunks << HighlightedChunk{ text: '\n' }
	for chunk in all_chunks {
		if chunk.replacement != .none {
			if builder.exceeded { continue }
			if builder.len + builder.line.len + chunk.text.len > input.max_line_len {
				builder.exceeded = true
				continue
			}
			if builder.line.len > 0 { builder.flush_fragment(&input, mut cx) }
			if chunk.replacement == .renderer {
				mut available_width := ?f32(none)
				if chunk.constrain_width {
					shape := shape_text_line(chunk.text.clone(), input.style.font_size, [text_style_run(&input.style, chunk.text.len)], mut cx)
					available_width = shape.width
					builder.pending = builder.pending || shape.pending
				}
				rendered := text_render_chunk(chunk.renderer_id, input.text_width, available_width, input.style.line_height, mut cx)
				builder.width += rendered.size.width
				builder.len += chunk.text.len
				builder.byte_offset += chunk.text.len
				builder.fragments << LineFragment{ kind: .element, id: chunk.renderer_id, element: rendered.element.clone(), size: rendered.size, len: chunk.text.len }
			} else {
				style := text_chunk_style(&chunk, &input.style)
				mut shape := shape_text_line(chunk.replacement_text.clone(), input.style.font_size, [text_style_run(&style, chunk.replacement_text.len)], mut cx)
				shape.len = chunk.text.len
				if severity := chunk.diagnostic_underline_severity {
					builder.diagnostic_ranges << DiagnosticSeverityRange{RowRange{builder.byte_offset, builder.byte_offset + chunk.text.len}, severity}
				}
				builder.width += shape.width
				builder.len += chunk.text.len
				builder.byte_offset += chunk.text.len
				builder.pending = builder.pending || shape.pending
				builder.fragments << LineFragment{ kind: .text, line: shape }
			}
			continue
		}
		for ix, part in chunk.text.split('\n') {
			if ix > 0 {
				layouts << builder.finish_line(&input, mut cx)
				if builder.row == input.max_line_count { return layouts }
			}
			if part.len == 0 || builder.exceeded { continue }
			mut line_chunk := part.clone()
			style := text_chunk_style(&chunk, &input.style)
			current_len := builder.len + builder.line.len
			if current_len + line_chunk.len > input.max_line_len {
				mut length := if input.max_line_len > current_len {
					input.max_line_len - current_len
				} else {
					0
				}
				for length > 0 && !text_char_boundary(&line_chunk, length) { length-- }
				line_chunk = line_chunk[..length].clone()
				builder.exceeded = true
			}
			if line_chunk.len == 0 { continue }
			builder.styles << text_style_run(&style, line_chunk.len)
			if severity := chunk.diagnostic_underline_severity {
				builder.diagnostic_ranges << DiagnosticSeverityRange{RowRange{builder.byte_offset, builder.byte_offset + line_chunk.len}, severity}
			}
			if input.full_mode && !chunk.is_inlay {
				// Soft wrapping inserts fake leading whitespace; suppress its markers.
				soft_wrapped := if builder.row < input.soft_wrapped_rows.len {
					input.soft_wrapped_rows[builder.row]
				} else {
					input.missing_rows_are_soft_wrapped
				}
				if chunk.is_tab {
					if builder.non_whitespace_added || !soft_wrapped {
						builder.invisibles << Invisible{.tab, builder.byte_offset, builder.byte_offset + line_chunk.len}
					}
				} else {
					mut index := 0
					for c in line_chunk.runes() {
						whitespace := text_is_whitespace(c)
						builder.non_whitespace_added = builder.non_whitespace_added || !whitespace
						bytes := c.str().len
						if whitespace && (builder.non_whitespace_added || !soft_wrapped) {
							builder.invisibles << Invisible{.whitespace, builder.byte_offset + index, builder.byte_offset + index + bytes}
						}
						index += bytes
					}
				}
			}
			builder.line += line_chunk
			builder.byte_offset += line_chunk.len
		}
	}
	return layouts
}

// Rust L7734: each column has one point diagnostic; the most severe wins.
pub fn (mut line LineWithInvisibles) add_point_diagnostic(diagnostic PointDiagnostic) {
	for i in 0 .. line.point_diagnostics.len {
		if line.point_diagnostics[i].column == diagnostic.column {
			if diagnostic.severity < line.point_diagnostics[i].severity {
				line.point_diagnostics[i] = diagnostic
			}
			return
		}
	}
	line.point_diagnostics << diagnostic
}

// Rust L3213. Placeholder lines use the native shaper but never create invisible
// markers. Highlighted-chunk retrieval is an explicit display-map input.
pub fn EditorElement.layout_lines(input TextLayoutInput, mut cx ElementContext) []LineWithInvisibles {
	if input.rows.is_empty() { return []LineWithInvisibles{} }
	if input.empty {
		font_size := editor_font_size(&input.build.style, cx.rem_size)
		placeholder := input.placeholder or { '' }
		parts := if input.placeholder != none { placeholder.split('\n') } else { []string{} }
		count := if parts.len > input.rows.len() { parts.len } else { input.rows.len() }
		mut lines := []LineWithInvisibles{}
		for i in 0 .. count {
			ix := input.rows.start + i
			text := if ix < parts.len { parts[ix].clone() } else { '' }
			mut run := text_style_run(&input.build.style, text.len)
			run.color = input.placeholder_color
			// Source placeholder run retains font and color, with no decorations.
			run.background_color = none
			run.underline = none
			run.strikethrough = none
			line := shape_text_line(text, font_size, [run], mut cx)
			lines << LineWithInvisibles{ len: line.len, width: line.width, font_size: font_size, pending: line.pending, fragments: [LineFragment{ kind: .text, line: line }] }
		}
		return lines
	}
	// This metadata carries the exact choice to the external highlighted-chunk
	// adapter; the provided chunks must be for these flags and this row interval.
	cx.emit(HostEffect{
		kind: 'display.highlighted_chunks'
		data: {
			'start':       input.rows.start.str()
			'end':         input.rows.end.str()
			'tree_sitter': (!input.semantic_tokens_enabled || input.use_tree_sitter).str()
			'diagnostics': input.diagnostics_visible.str()
		}
	})
	mut build := input.build.clone()
	build.max_line_count = input.rows.len()
	return LineWithInvisibles.from_chunks(input.chunks.clone(), build, mut cx)
}

// Rust L10967: one row follows the same syntax/diagnostic decision as a range.
pub fn layout_line(input TextLayoutInput, mut cx ElementContext) LineWithInvisibles {
	mut one := input.clone()
	one.rows.end = one.rows.start + 1
	one.build.max_line_count = 1
	one.empty = false
	one.build.bg_segments_per_row = [][]ColoredPointRange{}
	lines := EditorElement.layout_lines(one, mut cx)
	return if lines.len > 0 { lines.last().clone() } else { LineWithInvisibles{} }
}

// Rust L3292 and L7824: rows are offset from the fractional scroll position.
pub fn (e &EditorElement) prepaint_lines(start_row int, mut lines []LineWithInvisibles, line_height f32, scroll_position ScrollPoint, scroll_pixel_position ScrollPoint, content_origin PixelPoint, content_width f32, mut cx ElementContext) []UiElement {
	mut elements := []UiElement{}
	for i in 0 .. lines.len {
		lines[i].prepaint(line_height, scroll_position, scroll_pixel_position, start_row + i, content_origin, e.style.text.text_align, content_width, mut elements, mut cx)
	}
	return elements
}

pub fn (mut line LineWithInvisibles) prepaint(line_height f32, scroll_position ScrollPoint, scroll_pixel_position ScrollPoint, row int, content_origin PixelPoint, text_align TextAlign, content_width f32, mut elements []UiElement, mut cx ElementContext) {
	line.prepaint_with_custom_offset(line_height, scroll_pixel_position, content_origin, line_height * f32(f64(row) - scroll_position.y), text_align, content_width, mut elements, mut cx)
}

fn (fragment &LineFragment) element_snapshot() ?UiElement {
	if element := fragment.element { return element.clone() }
	return none
}

// Rust L7851. Taking the element is intentional: prepainting a replacement
// twice violates the ownership contract, just as Option::take does in Rust.
pub fn (mut line LineWithInvisibles) prepaint_with_custom_offset(line_height f32, scroll_pixel_position ScrollPoint, content_origin PixelPoint, line_y f32, text_align TextAlign, content_width f32, mut elements []UiElement, mut cx ElementContext) {
	mut origin := content_origin.add(PixelPoint{line.alignment_offset(text_align, content_width) - f32(scroll_pixel_position.x), line_y})
	for i in 0 .. line.fragments.len {
		if line.fragments[i].kind == .text {
			origin.x += line.fragments[i].line.width
			continue
		}
		mut element := line.fragments[i].element_snapshot() or { panic("you can't prepaint LineWithInvisibles twice") }
		line.fragments[i].element = none
		// Center the replacement vertically in this line.
		element.bounds.size = line.fragments[i].size
		cx.prepaint_element(mut element, origin.add(PixelPoint{0, (line_height - line.fragments[i].size.height) / 2}))
		elements << element
		origin.x += line.fragments[i].size.width
	}
}

pub fn (line &LineWithInvisibles) x_for_index(index int) f32 {
	mut x := f32(0)
	mut start := 0
	for fragment in line.fragments {
		if fragment.kind == .text {
			end := start + fragment.line.len
			if index < end { return x + fragment.line.x_for_index(index - start) }
			x += fragment.line.width
			start = end
		} else {
			end := start + fragment.len
			if index < end { return x }
			x += fragment.size.width
			start = end
		}
	}
	return x
}

pub fn (line &LineWithInvisibles) index_for_x(x f32) ?int {
	mut origin := f32(0)
	mut index := 0
	for fragment in line.fragments {
		if fragment.kind == .text {
			end := origin + fragment.line.width
			if x < end { return index + fragment.line.index_for_x(x - origin)? }
			origin = end
			index += fragment.line.len
		} else {
			end := origin + fragment.size.width
			if x < end { return index }
			origin = end
			index += fragment.len
		}
	}
	return none
}

pub fn (line &LineWithInvisibles) font_id_for_index(index int) ?int {
	mut start := 0
	for fragment in line.fragments {
		if fragment.kind == .text {
			end := start + fragment.line.len
			if index < end { return fragment.line.font_id_for_index(index - start) }
			start = end
		} else {
			start += fragment.len
			if index < start { return none }
		}
	}
	return none
}

pub fn (line &LineWithInvisibles) alignment_offset(align TextAlign, content_width f32) f32 {
	return match align {
		.left { 0 }
		.center { (content_width - line.width) / 2 }
		.right { content_width - line.width }
	}
}

// Rust L1933: choose a primary diagnostic if present, preserving source sort
// order and avoiding diagnostics already exposed by an active group or block.
pub fn (e &EditorElement) layout_inline_diagnostics(input InlineDiagnosticInput, mut cx ElementContext) map[int]UiElement {
	mut result := map[int]UiElement{}
	if !input.enabled { return map[int]UiElement{} }
	maximum := input.max_severity or { return map[int]UiElement{} }
	mut grouped := map[int][]InlineDiagnostic{}
	for diagnostic in input.diagnostics {
		if diagnostic.severity > maximum || !input.rows.contains(diagnostic.point.row) || diagnostic.point.row in input.blocked_rows {
			continue
		}
		if group := input.active_group {
			if group == diagnostic.group_id { continue }
		}
		grouped[diagnostic.point.row] << diagnostic.clone()
	}
	for row, original in grouped {
		mut diagnostics := original.clone()
		diagnostics.sort_with_compare(fn (a &InlineDiagnostic, b &InlineDiagnostic) int {
			if a.severity != b.severity { return a.severity - b.severity }
			if a.is_primary != b.is_primary { return if a.is_primary { -1 } else { 1 } }
			if a.start.before(b.start) { return -1 }
			if b.start.before(a.start) { return 1 }
			return 0
		})
		if diagnostics.len == 0 { continue }
		mut chosen := 0
		for i, diagnostic in diagnostics {
			if diagnostic.is_primary {
				chosen = i
				break
			}
		}
		diagnostic := diagnostics[chosen].clone()
		ix := row - input.rows.start
		if ix < 0 || ix >= input.lines.len { continue }
		y := input.content_origin.y + input.line_height * f32(f64(row) - f64(input.scroll_position.y))
		line_end := if trailer := input.trailer_bounds[row] {
			trailer.right()
		} else {
			f32(f64(input.content_origin.x + input.lines[ix].width) - input.scroll_pixel_position.x)
		}
		minimum_start := f32(f64(input.content_origin.x + input.minimum_column_width) - input.scroll_pixel_position.x)
		x := f32(math.max(line_end + input.padding_columns * input.em_width, minimum_start))
		mut opacity := f32(1)
		if popover := input.edit_prediction_popover_origin {
			if popover.y >= y && popover.y < y + input.line_height { opacity = 0.5 }
		}
		color := input.severity_colors[diagnostic.severity] or { input.severity_colors[1] }
		mut element := UiElement{
			id:     'diagnostic-${row}'
			kind:   'inline_diagnostic'
			text:   diagnostic.message.clone()
			styles: {
				'height':     input.line_height.str()
				'width':      'full'
				'padding_x':  '1'
				'rounded':    'xs'
				'opacity':    opacity.str()
				'background': color.opacity(0.05).str()
				'color':      color.str()
				'text_size':  'small'
				'font_id':    input.font_id.str()
			}
		}
		measured := cx.measure_element(&element, PixelSize{})
		element.bounds.size = PixelSize{measured.width, input.line_height}
		cx.prepaint_element(mut element, PixelPoint{x, y})
		result[row] = element
	}
	return result.clone()
}
