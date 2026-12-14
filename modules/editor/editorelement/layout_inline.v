// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

pub fn (e &EditorElement) layout_gutter_diff_hunks(frame &LayoutFrame, host &LayoutHost, tracked_files bool, mut cx ElementContext) []HunkLayout {
	mut result := []HunkLayout{}
	for hunk in host.hunks {
		mut hitbox := ?Hitbox(none)
		if tracked_files && !hunk.folded {
			bounds := e.diff_hunk_bounds(frame, &hunk, &cx)
			id := cx.emit(HostEffect{
				kind:   'window.insert_hitbox'
				bounds: bounds
				data:   {
					'behavior': 'block_mouse'
				}
			})
			hitbox = Hitbox{ id: id, bounds: bounds }
		}
		result << HunkLayout{ hunk: hunk.clone(), hitbox: hitbox }
	}
	return result
}

pub fn (e &EditorElement) layout_inline_code_actions(frame &LayoutFrame, host &LayoutHost, mut cx ElementContext) ?UiElement {
	if e.split_side != none { return none }
	if !(host.inline.show_code_actions or { host.settings.inline_code_actions }) || !host.inline.available_code_actions {
		return none
	}
	row := host.inline.code_action_row or { return none }
	mut button := layout_external_element('editor.render_inline_code_actions', 'inline-code-actions', {
		'row':    row.str()
		'active': (host.code_menu_kind == .code_actions && host.code_action_source == .indicator).str()
	}, &host.inline.code_action_element, mut cx)
	x := f32(f64(frame.content_origin.x) - frame.scroll_pixels.x + f64(host.settings.rem_size * 0.1))
	y := frame.content_origin.y + f32(f64(row) - frame.scroll_position.y) * frame.line_height + frame.line_height / 2 - host.settings.icon_size / 2
	layout_measure(mut button, PixelSize{}, mut cx)
	layout_place(mut button, PixelPoint{ x: x, y: y }, mut cx)
	return button
}

pub fn render_inline_blame_entry(entry BlameEntry, mut cx ElementContext) ?UiElement {
	// The registered BlameRenderer lives in another module; it supplies its element.
	layout_effect('blame_renderer.render_inline_entry', {
		'sha':       entry.sha.clone()
		'buffer_id': entry.buffer_id.str()
	}, mut cx)
	if entry.element.kind == '' { return none }
	return entry.element.clone()
}

pub fn render_blame_entry_popover(entry BlameEntry, markdown_parsing bool, workspace_available bool, mut cx ElementContext) ?UiElement {
	if markdown_parsing || !workspace_available { return none }
	repository := entry.repository_id or { return none }
	layout_effect('blame_renderer.render_popover', {
		'sha':           entry.sha.clone()
		'buffer_id':     entry.buffer_id.str()
		'repository_id': repository.str()
		'tags':          entry.tags.join(',')
	}, mut cx)
	if entry.popover.kind == '' { return none }
	return entry.popover.clone()
}

fn layout_participant_color(index u32, colors []Color) Color {
	if colors.len == 0 { return Color{} }
	return colors[int(index % u32(colors.len))]
}

pub fn render_blame_entry(index int, entry BlameEntry, colors []Color, mut last []BlameColor, mut cx ElementContext) ?UiElement {
	mut color := layout_participant_color(entry.color_index, colors)
	// Avoid adjacent different commits sharing the same player color.
	if last.len > 0 && last[0].sha != entry.sha && last[0].color == color {
		color = layout_participant_color(entry.color_index + 1, colors)
	}
	last.clear()
	last << BlameColor{ color: color, sha: entry.sha.clone() }
	repository := entry.repository_id or { return none }
	layout_effect('blame_renderer.render_entry', {
		'index':         index.str()
		'sha':           entry.sha.clone()
		'buffer_id':     entry.buffer_id.str()
		'repository_id': repository.str()
		'details':       entry.details.clone()
		'tags':          entry.tags.join(',')
		'sha_color':     layout_color(color)
	}, mut cx)
	if entry.element.kind == '' { return none }
	mut element := entry.element.clone()
	element.styles['sha_color'] = layout_color(color)
	return element
}

pub fn (e &EditorElement) layout_inline_blame(row int, line &LineWithInvisibles, trailer ?CreaseTrailerLayout, frame &LayoutFrame, host &LayoutHost, mut cx ElementContext) ?InlineBlameLayout {
	if !host.inline.blame_inline_enabled { return none }
	entry := host.inline.inline_blame or { return none }
	mut element := render_inline_blame_entry(entry.clone(), mut cx) or { return none }
	padding := (host.settings.inline_blame_padding + (if host.inline.active_tab_accept_prediction {
		f32(14)
	} else {
		f32(0)
	})) * frame.em_width
	line_end := if trailing := trailer {
		layout_right(trailing.bounds)
	} else {
		f32(f64(frame.content_origin.x + line.width) - frame.scroll_pixels.x)
	}
	min_start := f32(f64(frame.content_origin.x + host.settings.inline_blame_min_column_pixels) - frame.scroll_pixels.x)
	origin := PixelPoint{ x: layout_max(line_end + padding, min_start), y: frame.content_origin.y + f32(f64(row) - frame.scroll_position.y) * frame.line_height }
	size := layout_measure(mut element, PixelSize{}, mut cx)
	layout_place(mut element, origin, mut cx)
	return InlineBlameLayout{ element: element, bounds: Bounds{ origin: origin, size: size }, buffer_id: entry.buffer_id, entry: entry.clone() }
}

pub fn (e &EditorElement) layout_blame_popover(frame &LayoutFrame, host &LayoutHost, mut cx ElementContext) {
	if !host.inline.blame_popover_visible { return }
	entry := host.inline.blame_popover_entry or { return }
	mut element := render_blame_entry_popover(entry.clone(), host.inline.markdown_parsing, host.inline.workspace_available, mut cx) or { return }
	size := layout_measure(mut element, PixelSize{}, mut cx)
	target := host.inline.blame_popover_target
	y := if target.y > size.height + host.settings.hover_gap {
		target.y - size.height
	} else {
		target.y + frame.line_height + host.settings.hover_gap
	}
	x := target.x + layout_min(layout_right(frame.text_bounds) - host.settings.popover_right_offset - (target.x + size.width), 0)
	bounds := Bounds{ origin: PixelPoint{ x: x, y: y }, size: size }
	cx.emit(HostEffect{ kind: 'editor.set_inline_blame_popover_bounds', bounds: bounds })
	layout_defer(mut element, bounds.origin, 2, mut cx)
}

pub fn (e &EditorElement) layout_blame_entries(frame &LayoutFrame, host &LayoutHost, max_width ?f32, mut cx ElementContext) []UiElement {
	if !host.inline.blame_gutter_enabled || !host.inline.workspace_available {
		return []UiElement{}
	}
	mut result := []UiElement{}
	mut last := []BlameColor{}
	for index, blame_row in host.inline.blame_rows {
		entry := blame_row.entry or { continue }
		mut element := render_blame_entry(index, entry.clone(), host.inline.participant_colors.clone(), mut last, mut cx) or { continue }
		origin := PixelPoint{ x: frame.gutter_bounds.origin.x + frame.em_width, y: frame.gutter_bounds.origin.y + frame.line_height * f32(f64(frame.visible_rows.start + index) - frame.scroll_position.y) }
		layout_measure(mut element, PixelSize{ width: max_width or { f32(-1) } }, mut cx)
		layout_place(mut element, origin, mut cx)
		result << element
	}
	return result
}

pub fn EditorElement.layout_word_diff_highlights(hunks []HunkLayout, host &LayoutHost, start_row int) []ColoredPointRange {
	mut visible := []WordDiff{}
	for item in hunks {
		if item.hunk.folded || item.hunk.status.kind != .modified { continue }
		for diff in item.hunk.word_diffs {
			if diff.start < host.visible_offset_range.end && diff.end > host.visible_offset_range.start {
				visible << diff.clone()
			}
		}
	}
	// The display-map converter is forward-only; input offsets must be monotonic.
	visible.sort_with_compare(fn (a &WordDiff, b &WordDiff) int {
		if a.start < b.start { return -1 }
		if a.start > b.start { return 1 }
		if a.end < b.end { return -1 }
		if a.end > b.end { return 1 }
		return 0
	})
	mut result := []ColoredPointRange{}
	for diff in visible {
		for range in diff.display_ranges {
			index := layout_max_int(range.start.row - start_row, 0)
			if index >= host.rows.len { continue }
			status := host.rows[index].diff_status or { continue }
			color := match status.kind {
				.added { host.theme.version_control_word_added }
				.deleted { host.theme.version_control_word_deleted }
				.modified { continue }
			}
			result << ColoredPointRange{ range: range, color: color }
		}
	}
	return result
}

pub fn (e &EditorElement) layout_diff_hunk_controls(frame &LayoutFrame, host &LayoutHost, newest_row ?int, mut cx ElementContext) DiffControlsOutput {
	mut result := DiffControlsOutput{}
	sticky_top := frame.text_bounds.origin.y + frame.sticky_header_height
	for hunk in host.hunks {
		if hunk.folded || hunk.rows.start >= frame.visible_rows.end || hunk.rows.end <= frame.visible_rows.start {
			continue
		}
		index := layout_max_int(hunk.rows.start - frame.visible_rows.start, 0)
		if index >= host.rows.len || host.rows[index].diff_status == none || (host.conflict_rows[hunk.rows.start] or { false }) {
			continue
		}
		mut active := false
		for row in [host.hovered_diff_hunk_row or { -1 }, newest_row or { -1 }] {
			if row >= hunk.rows.start && row < hunk.rows.end { active = true }
		}
		if !active { continue }
		start_y := f32(f64(hunk.rows.start) * f64(frame.line_height) + f64(frame.text_bounds.origin.y) - frame.scroll_pixels.y)
		y := if start_y >= sticky_top {
			start_y
		} else {
			layout_min(sticky_top, start_y + f32(hunk.rows.end - hunk.rows.start - 1) * frame.line_height)
		}
		mut element := layout_external_element('diff_hunk_renderer.render_controls', 'diff-controls-${hunk.rows.start}', {
			'row':          hunk.rows.start.str()
			'status':       hunk.status.kind.str()
			'created_file': hunk.created_file.str()
			'buffer_start': hunk.buffer_range.start.str()
			'buffer_end':   hunk.buffer_range.end.str()
		}, &hunk.controls, mut cx)
		size := layout_measure(mut element, PixelSize{ width: 100, height: frame.line_height }, mut cx)
		x := layout_right(frame.text_bounds) - frame.right_margin - 10 - size.width
		if x < frame.text_bounds.origin.x { continue }
		bounds := Bounds{ origin: PixelPoint{ x: x, y: y }, size: size }
		layout_place(mut element, bounds.origin, mut cx)
		result.bounds << HunkControlBounds{ row: hunk.rows.start, bounds: bounds }
		result.elements << element
	}
	return result.clone()
}
