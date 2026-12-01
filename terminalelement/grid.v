// SPDX-License-Identifier: GPL-3.0-or-later
module terminalelement

import time

pub fn batched_text_run_new(point LayoutPoint, character rune, style TextRun, font_size AbsoluteLength) BatchedTextRun {
	return BatchedTextRun{ start_point: point, text: character.str(), cell_count: 1, style: style.clone(), font_size: font_size }
}

fn font_equal(a &Font, b &Font) bool {
	if a.family != b.family || a.has_fallbacks != b.has_fallbacks || a.weight != b.weight || a.style != b.style || a.features.len != b.features.len {
		return false
	}
	if a.has_fallbacks && a.fallbacks != b.fallbacks { return false }
	for i, feature in a.features {
		if feature.tag != b.features[i].tag || feature.value != b.features[i].value { return false }
	}
	return true
}

pub fn batched_can_append(batch &BatchedTextRun, style &TextRun) bool {
	return font_equal(&batch.style.font, &style.font) && hsla_equal(batch.style.color, style.color) && optional_color_equal(batch.style.background, style.background) && decoration_equal(batch.style.underline, style.underline) && decoration_equal(batch.style.strikethrough, style.strikethrough)
}

pub fn batched_append_char(mut batch BatchedTextRun, character rune) {
	batched_append_char_internal(mut batch, character, true)
}

pub fn batched_append_zero_width(mut batch BatchedTextRun, characters &[]rune) {
	for c in characters { batched_append_char_internal(mut batch, c, false) }
}

pub fn batched_append_char_internal(mut batch BatchedTextRun, character rune, counts_as_cell bool) {
	text := character.str()
	batch.text += text
	if counts_as_cell { batch.cell_count++ }
	batch.style.len += u64(text.len)
}

pub fn batched_paint(batch &BatchedTextRun, origin Point, dimensions TerminalBounds, host &Host) {
	window := snapshot(host, .window, 0, 0, 0)
	position := Point{ x: origin.x + f32(batch.start_point.column) * dimensions.cell_width, y: origin.y + f32(batch.start_point.line) * dimensions.line_height }
	line := shape_line(host, ShapeRequest{ text: batch.text.clone(), font_size: length_pixels(batch.font_size, window.window.rem_size), style: batch.style.clone(), cell_width: dimensions.cell_width })
	paint_shaped(host, &line, position, dimensions.line_height)
}

fn paint_shaped(host &Host, line &ShapedLine, position Point, line_height f32) {
	command := Command{ op: .paint_shaped, target: line.owner.id, position: position, line_height: line_height }
	host.call(host.owner.id, &command) or {
		call(host, Command{ op: .log_error, text: err.msg() })
		return
	}
}

fn contrast_color(mut cache ContrastCache, fg Hsla, bg Hsla, minimum f32, host &Host) Hsla {
	for entry in cache.values {
		if hsla_equal(entry.fg, fg) && hsla_equal(entry.bg, bg) { return entry.value }
	}
	value := host.contrast(host.owner.id, fg, bg, minimum) or { panic(err) }
	cache.values << ContrastEntry{ fg: fg, bg: bg, value: value }
	return value
}

pub fn cell_style(point GridPoint, cell &Cell, fg Color, bg Color, text_style &TextStyle, hover ?HoverHighlight, minimum_contrast f32, theme Theme, mut cache ContrastCache, host &Host) TextRun {
	skip_contrast := is_app_chosen_exact_color(fg)
	mut foreground := convert_color(fg, theme, host)
	background := convert_color(bg, theme, host)
	if minimum_contrast > 0 && !skip_contrast && !is_decorative_character(cell.character) {
		foreground = contrast_color(mut cache, foreground, background, minimum_contrast, host)
	}
	if cell.dim { foreground.a *= 0.7 }
	mut underline := ?Decoration(none)
	if cell.underline || cell.hyperlink_present {
		underline = Decoration{ color: foreground, thickness: 1, wavy: cell.undercurl }
	}
	mut strike := ?Decoration(none)
	if cell.strikeout { strike = Decoration{ color: foreground, thickness: 1 } }
	mut font := text_style.font.clone()
	font.weight = if cell.bold { 700 } else { text_style.font.weight }
	font.style = if cell.italic { FontStyle.italic } else { FontStyle.normal }
	character := cell.character.str()
	mut result := TextRun{ len: u64(character.len), font: font, color: foreground, underline: underline, strikethrough: strike }
	if highlight := hover {
		if range_contains(highlight.range, point) {
			if decoration := highlight.style.underline { result.underline = decoration }
			if color := highlight.style.color { result.color = color }
		}
	}
	return result
}

fn flush_batch(mut current GridLayout, mut output GridLayout) {
	if current.text_runs.len > 0 {
		output.text_runs << current.text_runs[0].clone()
		current.text_runs.clear()
	}
}

pub fn layout_grid(grid &Cells, start_line_offset int, text_style &TextStyle, hover ?HoverHighlight, minimum_contrast f32, theme Theme, host &Host) GridLayout {
	started := time.sys_mono_now()
	mut cache := ContrastCache{}
	mut output := GridLayout{ text_runs: []BatchedTextRun{cap: grid.values.len / 10}, rects: []LayoutRect{cap: grid.values.len / 20} }
	mut current := GridLayout{}
	mut backgrounds := Regions{ values: []BackgroundRegion{cap: grid.values.len / 20} }
	mut blocks := Regions{}
	mut line_index := -1
	mut previous_source_line := 0
	mut previous_cell_had_extras := false
	mut cell_count := u64(0)
	for index, indexed in grid.values {
		if index == 0 || indexed.point.line != previous_source_line {
			flush_batch(mut current, mut output)
			line_index++
			previous_source_line = indexed.point.line
			previous_cell_had_extras = false
		}
		display_line := start_line_offset + line_index
		cell := &indexed.cell
		mut fg := copy_color(&cell.fg)
		mut bg := copy_color(&cell.bg)
		if cell.inverse {
			fg = copy_color(&cell.bg)
			bg = copy_color(&cell.fg)
		}
		if !is_default_background_color(bg) {
			background := convert_color(bg, theme, host)
			column := int(u32(indexed.point.column))
			mut extended := false
			if backgrounds.values.len > 0 {
				last := backgrounds.values.last()
				if hsla_equal(last.color, background) && last.start_line == display_line && last.end_line == display_line && last.end_col + 1 == column {
					backgrounds.values[backgrounds.values.len - 1].end_col = column
					extended = true
				}
			}
			if !extended {
				backgrounds.values << background_region_new(display_line, column, background)
			}
		}
		if cell.wide_spacer { continue }
		character := if cell.character == `\t` { ` ` } else { cell.character }
		if character == ` ` && previous_cell_had_extras {
			previous_cell_had_extras = false
			continue
		}
		previous_cell_had_extras = cell.zero_width.len > 0
		if is_blank(cell) { continue }
		cell_count++
		style := cell_style(indexed.point, cell, fg, bg, text_style, hover, minimum_contrast, theme, mut cache, host)
		point := layout_point_new(display_line, int(u32(indexed.point.column)))
		if collect_block_element_regions(mut blocks, point, character, style.color) {
			flush_batch(mut current, mut output)
			continue
		}
		if current.text_runs.len > 0 && batched_can_append(&current.text_runs[0], &style) && current.text_runs[0].start_point.line == point.line && current.text_runs[0].start_point.column + int(u32(current.text_runs[0].cell_count)) == point.column {
			batched_append_char(mut current.text_runs[0], character)
			batched_append_zero_width(mut current.text_runs[0], &cell.zero_width)
		} else {
			flush_batch(mut current, mut output)
			mut batch := batched_text_run_new(point, character, style.clone(), text_style.font_size)
			batched_append_zero_width(mut batch, &cell.zero_width)
			current.text_runs << batch
		}
	}
	flush_batch(mut current, mut output)
	original_background_count := backgrounds.values.len
	original_block_count := blocks.values.len
	merged := merge_background_regions(backgrounds)
	for region in merged.values {
		for line := region.start_line; line <= region.end_line; line++ {
			output.rects << layout_rect_new(layout_point_new(line, region.start_col), u64(region.end_col - region.start_col + 1), region.color)
		}
	}
	block_layout := block_element_regions_to_rects(blocks)
	output.block_rects = block_layout.block_rects.clone()
	call(host, Command{ op: .log_grid, text: 'Terminal layout_grid: {} cells processed, {} batched runs created, {} block element rects (from {} regions), {} rects (from {} merged regions), layout took {:?}', count_a: cell_count, count_b: u64(output.text_runs.len), count_c: u64(output.block_rects.len), count_d: u64(original_block_count), count_e: u64(original_background_count), third: u64(output.rects.len), duration_ns: time.sys_mono_now() - started })
	return output
}

// Generic Rust TerminalLayoutCell iterators can enter through the real V interface.
// The retained snapshot is the ownership-safe lowering of borrowed iterator cells.
pub fn layout_cells_from_interfaces(values &[]TerminalLayoutCell) Cells {
	mut cells := []IndexedCell{cap: values.len}
	for i := 0; i < values.len; i++ {
		point := values[i].point()
		cell := values[i].cell()
		cells << IndexedCell{ point: point, cell: cell.clone() }
	}
	return Cells{ values: cells }
}

pub fn layout_grid_from_interfaces(values &[]TerminalLayoutCell, start_line_offset int, text_style &TextStyle, hover ?HoverHighlight, minimum_contrast f32, theme Theme, host &Host) GridLayout {
	cells := layout_cells_from_interfaces(values)
	return layout_grid(&cells, start_line_offset, text_style, hover, minimum_contrast, theme, host)
}

pub fn debug_batched_text_run(batch &BatchedTextRun, host &Host) string {
	point := debug_layout_point(batch.start_point)
	text := native_debug(host, DebugRequest{ kind: .string, text: batch.text.clone() })
	style := native_debug(host, DebugRequest{ kind: .text_run, style: batch.style.clone() })
	size := native_debug(host, DebugRequest{ kind: .absolute_length, length: batch.font_size })
	return 'BatchedTextRun { start_point: ${point}, text: ${text}, cell_count: ${batch.cell_count}, style: ${style}, font_size: ${size} }'
}
