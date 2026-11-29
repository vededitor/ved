// SPDX-License-Identifier: GPL-3.0-or-later
module markdownview

pub struct IndexHit {
pub:
	index int
	exact bool
}

pub struct PositionAndHeight {
pub:
	position    Point
	line_height f64
}

pub struct TextRangeResult implements IClone {
pub:
	text           string
	adjusted_range ?SourceRange
}

pub struct RenderedLine implements IClone {
pub mut:
	layout              NativeTextLayout
	visible_bounds      ?Bounds
	visible_bounds_cell u64
	source_mappings     []SourceMapping
	source_end          int
	language            ?Language
	text_align          TextAlign
	highlights          []ColoredRange
	code_chips          []ColoredRange
	runs                []TextRun
	invisible_anchor    bool
}

pub struct RenderedText implements IClone {
pub mut:
	lines         []RenderedLine
	links         []RenderedLink
	image_links   []RenderedImageLink
	footnote_refs []RenderedFootnoteRef
}

pub struct RenderedMarkdown implements Owned {
pub mut:
	frame_id           u64
	element            Node
	text               RenderedText
	layout_id          u64
	markdown           Markdown
	retained_actions   []Markdown
	retained_scrolls   []u64
	image_bounds_cells []u64
	released           bool
}

pub struct WrappedLineSegment implements IClone {
pub:
	start   int
	end     int
	row_top f64
	layout  WrappedLineLayout
}

pub struct RenderedLineElement {
pub:
	line_index int
}

pub fn (e RenderedLineElement) id() ?string { return none }

pub fn (e RenderedLineElement) source_location() ?string { return none }

pub fn (e RenderedLineElement) request_layout(text RenderedText) !LineRequest {
	if e.line_index < 0 || e.line_index >= text.lines.len { return error('missing rendered line') }
	line := text.lines[e.line_index].clone()
	return LineRequest{ text: line.layout.text.clone(), runs: line.runs.clone(), invisible_anchor: line.invisible_anchor }
}

pub fn (e RenderedLineElement) prepaint(bounds Bounds, mask Bounds, mut text RenderedText, mut rt MarkdownRuntime) ! {
	if e.line_index < 0 || e.line_index >= text.lines.len { return error('missing rendered line') }
	text.lines[e.line_index].visible_bounds = bounds.intersect(mask)
	rt.visible_bounds[text.lines[e.line_index].visible_bounds_cell] = bounds.intersect(mask)
	rt.effects << Effect{ kind: .native_prepaint, id: u64(e.line_index), bounds: bounds }
}

pub fn (e RenderedLineElement) paint(text RenderedText, mut rt MarkdownRuntime) ! {
	if e.line_index < 0 || e.line_index >= text.lines.len { return error('missing rendered line') }
	line := text.lines[e.line_index].clone()
	// Chips, text backgrounds, highlights, then glyphs: preserve opacity ordering.
	line.paint_code_chips(mut rt)
	rt.effects << Effect{ kind: .text_background, id: line.layout.native_id }
	line.paint_highlights(mut rt)
	rt.effects << Effect{ kind: .text_foreground, id: line.layout.native_id }
}

pub fn (line &RenderedLine) paint_code_chips(mut rt MarkdownRuntime) {
	if line.code_chips.len == 0 { return }
	segments := line.wrapped_line_segments()
	if segments.len == 0 { return }
	for chip in line.code_chips {
		for b in line.for_each_bounds_in_rendered_range(segments, chip.range) {
			inset := b.size.height * 0.1
			rt.effects << Effect{ kind: .paint_quad, id: line.layout.native_id, bounds: Bounds{ origin: Point{b.origin.x - 1, b.origin.y + inset}, size: Size{b.size.width + 2, b.size.height - inset * 2} }, color: chip.color, radius: 4 }
		}
	}
}

pub fn (line &RenderedLine) paint_highlights(mut rt MarkdownRuntime) {
	if line.highlights.len == 0 { return }
	segments := line.wrapped_line_segments()
	if segments.len == 0 { return }
	for highlight in line.highlights {
		for b in line.for_each_bounds_in_source_range(segments, highlight.range) {
			rt.effects << Effect{ kind: .paint_quad, id: line.layout.native_id, bounds: b, color: highlight.color }
		}
	}
}

pub fn (line &RenderedLine) wrapped_line_segments() []WrappedLineSegment {
	mut result := []WrappedLineSegment{}
	mut row_top := line.layout.bounds.origin.y
	mut start := 0
	for wrapped in line.layout.line_layouts {
		end := start + wrapped.len
		result << WrappedLineSegment{ start: start, end: end, row_top: row_top, layout: wrapped.clone() }
		row_top += wrapped.height
		start = end + 1
	}
	return result
}

pub fn (line &RenderedLine) for_each_bounds_in_source_range(segments []WrappedLineSegment, range SourceRange) []Bounds {
	if range.start >= range.end { return []Bounds{} }
	return line.for_each_bounds_in_rendered_range(segments, SourceRange{line.rendered_index_for_source_index(range.start), line.rendered_index_for_source_index(range.end)})
}

pub fn (line &RenderedLine) for_each_bounds_in_rendered_range(segments []WrappedLineSegment, range SourceRange) []Bounds {
	mut out := []Bounds{}
	for segment in segments {
		if segment.start >= range.end { break }
		if segment.end <= range.start { continue }
		mut row_top := segment.row_top
		mut row_start := segment.start
		mut start_x := f64(0)
		mut ends := segment.layout.wrap_boundaries.clone()
		ends << WrapBoundary{ index: segment.layout.len, x: segment.layout.width }
		for boundary in ends {
			row_end := segment.start + boundary.index
			end_x := boundary.x
			start := int_max(range.start, row_start)
			end := int_min(range.end, row_end)
			if start < end {
				offset := line.alignment_offset_for_segment(line.layout.bounds.size.width, start_x, end_x)
				left := line.layout.bounds.origin.x + offset + segment.layout.x_for_index(start - segment.start) - start_x
				right := line.layout.bounds.origin.x + offset + segment.layout.x_for_index(end - segment.start) - start_x
				out << Bounds{ origin: Point{left, row_top}, size: Size{right - left, line.layout.line_height} }
			}
			row_start = row_end
			start_x = end_x
			row_top += line.layout.line_height
		}
	}
	return out
}

pub fn (line &RenderedLine) rendered_index_for_source_index(index int) int {
	if index >= line.source_end { return line.layout.text.len }
	mut mapping_index := 0
	for i, m in line.source_mappings {
		if m.source_index > index { break }
		mapping_index = i
	}
	if mapping_index >= line.source_mappings.len { return 0 }
	m := line.source_mappings[mapping_index]
	end := if mapping_index + 1 < line.source_mappings.len {
		line.source_mappings[mapping_index + 1].rendered_index
	} else {
		line.layout.text.len
	}
	return int_min(m.rendered_index + int_max(0, index - m.source_index), end)
}

pub fn (line &RenderedLine) source_index_for_rendered_index(index int) int {
	if index >= line.layout.text.len { return line.source_end }
	mut ix := 0
	for i, m in line.source_mappings {
		if m.rendered_index > index { break }
		ix = i
	}
	if line.source_mappings.len == 0 { return 0 }
	m := line.source_mappings[ix]
	end := if ix + 1 < line.source_mappings.len {
		line.source_mappings[ix + 1].source_index
	} else {
		line.source_end
	}
	return int_min(m.source_index + index - m.rendered_index, end)
}

pub fn (line &RenderedLine) source_index_for_exclusive_rendered_end(index int) int {
	if index >= line.layout.text.len { return line.source_end }
	for i, m in line.source_mappings {
		if m.rendered_index == index {
			if i > 0 {
				prev := line.source_mappings[i - 1]
				previous_end := prev.source_index + m.rendered_index - prev.rendered_index
				if previous_end < m.source_index { return previous_end }
			}
			return m.source_index
		}
	}
	return line.source_index_for_rendered_index(index)
}

pub fn (line &RenderedLine) alignment_offset_for_segment(width f64, start_x f64, end_x f64) f64 {
	return match line.text_align {
		.left { 0 }
		.center { maxf(0, (width - (end_x - start_x)) / 2) }
		.right { maxf(0, width - (end_x - start_x)) }
	}
}

pub fn (line &RenderedLine) source_index_for_position(position Point) IndexHit {
	mut adjusted := position
	if line.text_align != .left && line.layout.line_layouts.len > 0 && line.layout.line_height > 0 {
		wrapped := line.layout.line_layouts[0].clone()
		row := int(maxf(0, position.y - line.layout.bounds.origin.y) / line.layout.line_height)
		start_x := if row > 0 && row - 1 < wrapped.wrap_boundaries.len {
			wrapped.wrap_boundaries[row - 1].x
		} else {
			0.0
		}
		end_x := if row < wrapped.wrap_boundaries.len {
			wrapped.wrap_boundaries[row].x
		} else {
			wrapped.width
		}
		offset := line.alignment_offset_for_segment(line.layout.bounds.size.width, start_x, end_x)
		adjusted = Point{position.x - offset, position.y}
	}
	hit := line.layout.index_for_position(adjusted)
	return IndexHit{ index: line.source_index_for_rendered_index(hit.index), exact: hit.exact }
}

// These synchronous callbacks preserve GPUI bidi, cluster, clipping, and caret semantics.
// Source-local alignment adjustments happen before hit_test; source mapping happens after it.
pub fn (l &NativeTextLayout) index_for_position(position Point) IndexHit {
	return l.hit_test(l.native_id, position)
}

pub fn (l &NativeTextLayout) position_for_index(index int) ?Point {
	return l.caret_position(l.native_id, index)
}

pub fn source_index_for_rendered(mappings []SourceMapping, index int) ?int {
	mut found := ?SourceMapping(none)
	for m in mappings { if m.rendered_index <= index { found = m } else { break } }
	if m := found { return m.source_index + index - m.rendered_index }
	return none
}

pub fn source_range_for_rendered(mappings []SourceMapping, range SourceRange) ?SourceRange {
	if range.start >= range.end { return none }
	start := source_index_for_rendered(mappings, range.start) or { return none }
	end := source_index_for_rendered(mappings, range.end - 1) or { return none }
	return SourceRange{start, end + 1}
}

pub fn (text &RenderedText) bounds_for_source_range(range SourceRange) []Bounds {
	mut out := []Bounds{}
	for line in text.lines {
		if line.source_mappings.len == 0 { continue }
		start := line.source_mappings[0].source_index
		if range.end <= start { break }
		if range.start >= line.source_end { continue }
		out << line.for_each_bounds_in_source_range(line.wrapped_line_segments(), SourceRange{int_max(range.start, start), int_min(range.end, line.source_end)})
	}
	return out
}

fn utf16_len(s string) int {
	mut n := 0
	for c in s.runes() { n += if u32(c) > 0xffff { 2 } else { 1 } }
	return n
}

fn utf16_clip(s string, index int, right bool) (int, int) {
	mut units := 0
	mut bytes := 0
	target := int_max(0, index)
	for c in s.runes() {
		width := if u32(c) > 0xffff { 2 } else { 1 }
		if units + width > target {
			if right && units < target { return bytes + c.str().len, units + width }
			return bytes, units
		}
		units += width
		bytes += c.str().len
		if units == target { return bytes, units }
	}
	return bytes, units
}

pub fn (text &RenderedText) utf16_index_for_source_index(index int) int {
	return utf16_len(text.text_for_range(SourceRange{0, index}))
}

pub fn (text &RenderedText) utf16_range_for_source_range(range SourceRange) SourceRange {
	return SourceRange{text.utf16_index_for_source_index(range.start), text.utf16_index_for_source_index(range.end)}
}

pub fn (text &RenderedText) source_index_for_utf16_index(index int) int {
	mut start := 0
	mut last := 0
	for i, line in text.lines {
		len := utf16_len(line.layout.text)
		end := start + len
		last = line.source_end
		if index <= end {
			offset, _ := utf16_clip(line.layout.text, int_max(0, index - start), false)
			return line.source_index_for_rendered_index(offset)
		}
		start = end
		if i + 1 < text.lines.len { start++ }
	}
	return last
}

pub fn (text &RenderedText) source_range_for_utf16_range(range SourceRange) SourceRange {
	return SourceRange{text.source_index_for_utf16_index(range.start), text.source_index_for_utf16_index(range.end)}
}

pub fn (text &RenderedText) text_for_utf16_range(range SourceRange) TextRangeResult {
	mut parts := []string{}
	for line in text.lines { parts << line.layout.text.clone() }
	rendered := parts.join('\n')
	start, us := utf16_clip(rendered.clone(), range.start, false)
	end, ue := utf16_clip(rendered.clone(), range.end, true)
	mut adjusted := ?SourceRange(none)
	if us != range.start || ue != range.end { adjusted = SourceRange{us, ue} }
	return TextRangeResult{ text: rendered[int_min(start, end)..end].clone(), adjusted_range: adjusted }
}

pub fn (text &RenderedText) source_index_for_position(position Point) IndexHit {
	mut fallback := -1
	mut gap := ?int(none)
	for i, line in text.lines {
		b := line.layout.bounds
		if b.contains(position) { return line.source_index_for_position(position) }
		if position.y <= b.bottom() && fallback < 0 { fallback = i }
		if position.y > b.bottom() && i + 1 < text.lines.len && position.y < text.lines[i + 1].layout.bounds.origin.y && gap == none {
			gap = line.source_end
		}
	}
	if index := gap { return IndexHit{ index: index } }
	if fallback >= 0 { return text.lines[fallback].source_index_for_position(position) }
	return IndexHit{ index: if text.lines.len > 0 { text.lines.last().source_end } else { 0 } }
}

pub fn (text &RenderedText) source_index_for_visible_position(position Point, rt &MarkdownRuntime) ?int {
	for line in text.lines {
		if b := rt.visible_bounds[line.visible_bounds_cell] {
			if b.contains(position) {
				hit := line.source_index_for_position(position)
				if hit.exact { return hit.index }
			}
		}
	}
	return none
}

pub fn (text &RenderedText) position_for_source_index(index int) ?PositionAndHeight {
	for line in text.lines {
		if index > line.source_end { continue }
		if line.source_mappings.len == 0 { continue }
		start := line.source_mappings[0].source_index
		rendered := line.rendered_index_for_source_index(int_max(index, start))
		position := line.layout.position_for_index(rendered) or { return none }
		return PositionAndHeight{ position: position, line_height: line.layout.line_height }
	}
	return none
}

pub fn (text &RenderedText) surrounding_word_range(index int, adapters NativeAdapters) !SourceRange {
	for line in text.lines {
		if index > line.source_end || line.source_mappings.len == 0 { continue }
		base := line.source_mappings[0].rendered_index
		s := line.layout.text.clone()
		rendered := floor_boundary(s.clone(), line.rendered_index_for_source_index(index) - base)
		before := s[..rendered].runes()
		after := s[rendered..].runes()
		language := line.language or { Language{} }
		mut kind := -1
		if before.len > 0 { kind = adapters.classify(language.clone(), before.last())! }
		if after.len > 0 { kind = int_max(kind, adapters.classify(language.clone(), after[0])!) }
		mut start := rendered
		mut end := rendered
		for i := before.len - 1; i >= 0; i-- {
			c := before[i]
			if adapters.classify(language.clone(), c)! != kind { break }
			start -= c.str().len
		}
		for c in after {
			if adapters.classify(language.clone(), c)! != kind { break }
			end += c.str().len
		}
		return SourceRange{line.source_index_for_rendered_index(base + start), line.source_index_for_exclusive_rendered_end(base + end)}
	}
	return SourceRange{index, index}
}

pub fn (text &RenderedText) surrounding_line_range(index int) SourceRange {
	for line in text.lines {
		if index > line.source_end { continue }
		s := line.layout.text.clone()
		rendered := floor_boundary(s.clone(), line.rendered_index_for_source_index(index))
		start := if newline := s[..rendered].last_index('\n') { newline + 1 } else { 0 }
		end := if newline := s[rendered..].index('\n') { rendered + newline } else { s.len }
		return SourceRange{line.source_index_for_rendered_index(start), line.source_index_for_exclusive_rendered_end(end)}
	}
	return SourceRange{index, index}
}

pub fn (text &RenderedText) text_for_range(range SourceRange) string {
	mut out := ''
	for line in text.lines {
		if range.start > line.source_end || line.source_mappings.len == 0 { continue }
		first := line.source_mappings[0].source_index
		if range.end < first { break }
		s := line.layout.text.clone()
		start := if range.start < first {
			0
		} else {
			line.rendered_index_for_source_index(range.start)
		}
		end := floor_boundary(s.clone(), line.rendered_index_for_source_index(int_min(range.end, line.source_end)))
		begin := int_min(end, floor_boundary(s.clone(), start))
		out += s[begin..end] + '\n'
	}
	if out.len > 0 { return out[..out.len - 1].clone() }
	return out
}

pub fn (text &RenderedText) link_for_source_index(index int) ?RenderedLink {
	for l in text.links { if l.source_range.contains(index) { return l.clone() } }
	return none
}

pub fn (text &RenderedText) image_link_for_position(position Point, rt &MarkdownRuntime) ?RenderedImageLink {
	for l in text.image_links {
		if b := rt.image_link_bounds(l.bounds_cell) {
			if b.contains(position) { return l.clone() }
		}
	}
	return none
}

pub fn (text &RenderedText) footnote_ref_for_source_index(index int) ?RenderedFootnoteRef {
	for r in text.footnote_refs { if r.source_range.contains(index) { return r.clone() } }
	return none
}
