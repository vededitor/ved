// SPDX-License-Identifier: Apache-2.0
module gpuitext

import math
import sync.arc
import strings
import modules.gpui.gpuistyle

fn same_shared(a &SharedString, b &SharedString) bool { return *a.text() == *b.text() }

fn same_font(a &gpuistyle.Font, b &gpuistyle.Font) bool {
	if !same_shared(&a.family, &b.family) || a.features != b.features || a.has_fallbacks != b.has_fallbacks || a.weight != b.weight || a.style != b.style || a.fallbacks.len != b.fallbacks.len {
		return false
	}
	for i in 0 .. a.fallbacks.len {
		if !same_shared(&a.fallbacks[i], &b.fallbacks[i]) { return false }
	}
	return true
}

fn same_runs(a &[]TextRun, b &[]TextRun) bool {
	if a.len != b.len { return false }
	for i in 0 .. a.len {
		if a[i].len != b[i].len || !same_font(&a[i].font, &b[i].font) || a[i].color != b[i].color || a[i].background_color != b[i].background_color || a[i].underline != b[i].underline || a[i].strikethrough != b[i].strikethrough {
			return false
		}
	}
	return true
}

fn same_style(a &TextStyle, b &TextStyle) bool {
	if a.color != b.color || a.font_size != b.font_size || a.line_height != b.line_height || a.background_color != b.background_color || a.underline != b.underline || a.strikethrough != b.strikethrough || a.white_space != b.white_space || a.text_align != b.text_align || a.line_clamp != b.line_clamp || a.text_overflow.len != b.text_overflow.len {
		return false
	}
	af := a.font()
	bf := b.font()
	if !same_font(&af, &bf) { return false }
	for i in 0 .. a.text_overflow.len {
		if a.text_overflow[i].kind != b.text_overflow[i].kind || !same_shared(&a.text_overflow[i].text, &b.text_overflow[i].text) {
			return false
		}
	}
	return true
}

pub fn (inner &TextLayoutInner) clone_measurement() TextLayoutInner {
	mut lines := []WrappedLine{cap: inner.lines.len}
	for i in 0 .. inner.lines.len { lines << inner.lines[i].clone() }
	return TextLayoutInner{ len: inner.len, lines: lines, line_height: inner.line_height, wrap_width: inner.wrap_width, truncate_width: inner.truncate_width, size: inner.size, bounds: none }
}

fn (layout &TextLayout) take_measurement() []TextLayoutInner {
	layout.enter_write()
	defer { layout.leave_write() }
	core := layout.cell.get()
	lock core.state {
		if core.state.values.len == 0 { return []TextLayoutInner{} }
		return [core.state.values.pop()]
	}
}

fn (layout &TextLayout) copy_measurement() []TextLayoutInner {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		if core.state.values.len == 0 { return []TextLayoutInner{} }
		return [core.state.values[0].clone_measurement()]
	}
}

fn (layout &TextLayout) replace_measurement(value TextLayoutInner, final bool) {
	layout.enter_write()
	defer { layout.leave_write() }
	core := layout.cell.get()
	lock core.state {
		if final || core.state.values.len == 0 {
			core.state.values.clear()
			core.state.values << value
		} else {
			discard_measurement(value)
		}
	}
}

fn discard_measurement(value TextLayoutInner) { drop_owned(value) }

pub fn (mut measure TextMeasure) reuse_measurement(mut previous TextMeasure) bool {
	if !same_shared(&measure.text, &previous.text) || measure.font_size != previous.font_size || measure.line_height != previous.line_height || measure.scale_factor != previous.scale_factor || measure.font_generation != previous.font_generation || !same_runs(&measure.runs, &previous.runs) || !same_style(&measure.text_style, &previous.text_style) {
		return false
	}
	mut measured := if previous.element_state.strong_count() == 1 {
		previous.element_state.take_measurement()
	} else {
		previous.element_state.copy_measurement()
	}
	if measured.len == 0 { return false }
	mut inner := measured.pop()
	inner.bounds = none
	measure.element_state.replace_measurement(inner, true)
	return true
}

fn (layout &TextLayout) cached_size(wrap ?f32, truncate ?f32) ?Size {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		if core.state.values.len > 0 {
			inner := &core.state.values[0]
			if inner.wrap_width == wrap && inner.truncate_width == truncate {
				if size := inner.size { return Size{size.width, size.height} }
				return none
			}
		}
	}
	return none
}

fn shape_final(text SharedString, font_size f32, runs &[]TextRun, wrap_width ?f32, line_clamp ?int, mut host TextHost) ([]WrappedLine, int) {
	len := text.len()
	lines := host.shape_text(text, font_size, runs, wrap_width, line_clamp) or {
		host.log_error(err.msg())
		return []WrappedLine{}, 0
	}
	return lines, len
}

pub fn (measure &TextMeasure) measure(known KnownSize, available AvailableSize, final_layout bool, mut host TextHost) Size {
	wrap_width := if measure.text_style.white_space == .normal {
		if width := known.width {
			?f32(width)
		} else if available.width.kind == .definite {
			?f32(available.width.value)
		} else {
			none
		}
	} else {
		none
	}
	mut truncate_width := ?f32(none)
	mut from := TruncateFrom.end
	mut affix := gpuistyle.shared_string(''.to_owned())
	if measure.text_style.text_overflow.len > 0 {
		overflow := &measure.text_style.text_overflow[0]
		affix = overflow.text.clone()
		from = match overflow.kind {
			.truncate { .end }
			.truncate_start { .start }
			.truncate_middle { .middle }
		}
		truncate_width = if width := known.width {
			?f32(width)
		} else if available.width.kind == .definite {
			if max_lines := measure.text_style.line_clamp {
				?f32(available.width.value * f32(max_lines))
			} else {
				?f32(available.width.value)
			}
		} else {
			none
		}
	}
	if cached := measure.element_state.cached_size(wrap_width, truncate_width) { return cached }
	mut truncated := []TruncatedText{}
	if width := truncate_width {
		mut wrapped := false
		if max_lines := measure.text_style.line_clamp {
			if wrap := wrap_width {
				truncated << host.truncate_wrapped_line(measure.text.clone(), measure.text_style.font(), measure.font_size, wrap, max_lines, &affix, &measure.runs, from)
				wrapped = true
			}
		}
		if !wrapped {
			mut honestly_fits := false
			if unclipped := host.shape_text(measure.text.clone(), measure.font_size, &measure.runs, none, none) {
				honestly_fits = true
				for index in 0 .. unclipped.len {
					line := &unclipped[index]
					if line.size(measure.line_height).width > width {
						honestly_fits = false
						break
					}
				}
				drop_owned(unclipped)
			} else {
				host.log_error(err.msg())
			}
			if !honestly_fits {
				truncated << host.truncate_line(measure.text.clone(), measure.text_style.font(), measure.font_size, width, &affix, &measure.runs, from)
			}
		}
	}
	lines, len := if truncated.len > 0 {
		value := truncated.pop()
		shape_final(value.text, measure.font_size, &value.runs, wrap_width, measure.text_style.line_clamp, mut host)
	} else {
		shape_final(measure.text.clone(), measure.font_size, &measure.runs, wrap_width, measure.text_style.line_clamp, mut host)
	}
	mut width := f32(0)
	mut height := f32(0)
	for index in 0 .. lines.len {
		line := &lines[index]
		size := line.size(measure.line_height)
		height += size.height
		width = f32(math.ceil(math.max(width, size.width)))
	}
	size := Size{width, height}
	measure.element_state.replace_measurement(TextLayoutInner{ len: len, lines: lines, line_height: measure.line_height, wrap_width: wrap_width, truncate_width: truncate_width, size: size }, final_layout)
	return size
}

pub fn (layout &TextLayout) layout(text SharedString, runs []RunList, mut host TextHost) LayoutId {
	return host.request_keyed_measure(layout.measurement(text, runs, &host))
}

pub fn (layout &TextLayout) measurement(text SharedString, runs []RunList, host &TextHost) TextMeasure {
	style := host.text_style()
	font_size := style.font_size.to_pixels(0, host.rem_size())
	line_height := host.pixel_snap(style.line_height.to_pixels(font_size, host.rem_size()))
	mut provided := runs
	actual := if provided.len > 0 { provided.pop().values } else { [style.to_run(text.len())] }
	return TextMeasure{ text: text, runs: actual, text_style: style, font_size: font_size, line_height: line_height, scale_factor: host.scale_factor(), font_generation: host.font_generation(), element_state: layout.clone() }
}

pub fn (layout &TextLayout) prepaint(bounds Bounds, text &string) {
	layout.enter_write()
	defer { layout.leave_write() }
	core := layout.cell.get()
	lock core.state {
		assert core.state.values.len > 0, 'measurement has not been performed on ${text}'
		core.state.values[0].bounds = bounds
	}
}

pub fn (layout &TextLayout) paint(text &string, mut host TextHost) {
	layout.paint_lines(.all, mut host) or { panic('failed to paint ${text}: ${err}') }
}

pub fn (layout &TextLayout) paint_background(mut host TextHost) ! {
	layout.paint_lines(.background, mut host)!
}

pub fn (layout &TextLayout) paint_foreground(mut host TextHost) ! {
	layout.paint_lines(.foreground, mut host)!
}

pub fn (layout &TextLayout) paint_lines(pass TextPaintPass, mut host TextHost) ! {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		if core.state.values.len == 0 { return error('measurement has not been performed') }
		inner := &core.state.values[0]
		bounds := inner.bounds or { return error('prepaint has not been performed') }
		mut origin := Point{bounds.x, bounds.y}
		style := host.text_style()
		for i in 0 .. inner.lines.len {
			line := &inner.lines[i]
			if pass in [.all, .background] {
				host.paint_line(line, origin, inner.line_height, style.text_align, bounds, .background) or { host.log_error(err.msg()) }
			}
			if pass in [.all, .foreground] {
				host.paint_line(line, origin, inner.line_height, style.text_align, bounds, .foreground) or { host.log_error(err.msg()) }
			}
			origin = Point{origin.x, origin.y + line.size(inner.line_height).height}
		}
	}
}

pub fn (layout &TextLayout) index_for_position(position Point) TextIndex {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0, 'measurement has not been performed'
		inner := &core.state.values[0]
		bounds := inner.bounds or { panic('prepaint has not been performed') }
		if position.y < bounds.y { return TextIndex{0, false} }
		mut origin := Point{bounds.x, bounds.y}
		mut start := 0
		for line_index in 0 .. inner.lines.len {
			line := &inner.lines[line_index]
			bottom := origin.y + line.size(inner.line_height).height
			if position.y > bottom {
				origin = Point{origin.x, bottom}
				start += line.len() + 1
			} else {
				local := line.index_for_position(Point{position.x - origin.x, position.y - origin.y}, inner.line_height)
				return TextIndex{start + local.index, local.inside}
			}
		}
		return TextIndex{if start > 0 { start - 1 } else { 0 }, false}
	}
}

pub fn (layout &TextLayout) position_for_index(index int) ?Point {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0, 'measurement has not been performed'
		inner := &core.state.values[0]
		bounds := inner.bounds or { panic('prepaint has not been performed') }
		mut origin := Point{bounds.x, bounds.y}
		mut start := 0
		for line_index in 0 .. inner.lines.len {
			line := &inner.lines[line_index]
			end := start + line.len()
			if index < start {
				break
			} else if index > end {
				origin = Point{origin.x, origin.y + line.size(inner.line_height).height}
				start = end + 1
				continue
			} else {
				position := line.position_for_index(index - start, inner.line_height) or { return none }
				return Point{origin.x + position.x, origin.y + position.y}
			}
		}
	}
	return none
}

pub fn (layout &TextLayout) line_layout_for_index(index int) ?arc.Arc[WrappedLineLayout] {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0, 'measurement has not been performed'
		inner := &core.state.values[0]
		mut start := 0
		for i in 0 .. inner.lines.len {
			line := &inner.lines[i]
			end := start + line.len()
			if index < start {
				break
			} else if index > end {
				start = end + 1
				continue
			} else {
				return line.layout.clone()
			}
		}
	}
	return none
}

pub fn (layout &TextLayout) line_layouts() []arc.Arc[WrappedLineLayout] {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0, 'measurement has not been performed'
		mut result := []arc.Arc[WrappedLineLayout]{}
		for i in 0 .. core.state.values[0].lines.len {
			result << core.state.values[0].lines[i].layout.clone()
		}
		return result
	}
}

pub fn (layout &TextLayout) bounds() Bounds {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0
		return core.state.values[0].bounds or { panic('prepaint has not been performed') }
	}
}

pub fn (layout &TextLayout) line_height() f32 {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0
		return core.state.values[0].line_height
	}
}

pub fn (layout &TextLayout) len() int {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0
		return core.state.values[0].len
	}
}

pub fn (layout &TextLayout) text() string {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0
		mut result := strings.new_builder(128)
		for i in 0 .. core.state.values[0].lines.len {
			if i > 0 { result.write_u8(`\n`) }
			result.write_string(*core.state.values[0].lines[i].text.text())
		}
		return result.str()
	}
}

pub fn (layout &TextLayout) wrapped_text() string {
	layout.enter_read()
	defer { layout.leave_read() }
	core := layout.cell.get()
	rlock core.state {
		assert core.state.values.len > 0
		mut result := strings.new_builder(128)
		for i in 0 .. core.state.values[0].lines.len {
			line := &core.state.values[0].lines[i]
			text := line.text.text()
			mut seen := 0
			for index in line.layout.get().wrap_boundaries {
				result.write_string((*text)[seen..index])
				result.write_u8(`\n`)
				seen = index
			}
			result.write_string((*text)[seen..])
			result.write_u8(`\n`)
		}
		if result.len > 0 { result.trim(result.len - 1) }
		return result.str()
	}
}
