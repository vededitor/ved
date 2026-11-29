// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// editor.rs:9316. Insert by anchor order, then coalesce touching ranges. The
// newest insertion controls the merged highlight's precedence and appearance.
pub fn (mut editor Editor) highlight_rows(type_id string, range AnchorRange, color EventColorFetcher, options EventHighlightOptions) {
	mut highlights := (editor.events.row_highlights[type_id] or { []EventRowHighlight{} }).clone()
	mut low := 0
	mut high := highlights.len
	for low < high {
		mid := low + (high - low) / 2
		comparison := event_range_compare(highlights[mid].range, range, &editor.buffer)
		if comparison == 0 { return }
		if comparison < 0 { low = mid + 1 } else { high = mid }
	}
	mut index := low
	order := editor.events.highlight_order
	editor.events.highlight_order++
	if index > 0 && event_anchor_compare(highlights[index - 1].range.end, range.start, &editor.buffer) >= 0 {
		index--
		if event_anchor_compare(range.end, highlights[index].range.end, &editor.buffer) > 0 {
			highlights[index].range.end = range.end
		}
		highlights[index].index = order
		highlights[index].color = color.clone()
		highlights[index].options = options
	} else {
		highlights.insert(index, EventRowHighlight{ range: range, index: order, color: color.clone(), options: options, type_id: type_id.clone() })
	}
	for index + 1 < highlights.len {
		if event_anchor_compare(highlights[index + 1].range.start, highlights[index].range.end, &editor.buffer) > 0 {
			break
		}
		if event_anchor_compare(highlights[index + 1].range.end, highlights[index].range.end, &editor.buffer) > 0 {
			highlights[index].range.end = highlights[index + 1].range.end
		}
		highlights.delete(index + 1)
	}
	if type_id !in editor.events.row_highlights {
		editor.events.row_highlight_keys << type_id.clone()
	}
	editor.events.row_highlights[type_id] = highlights
}

pub fn (mut editor Editor) remove_highlighted_rows(type_id string, ranges_to_remove []AnchorRange) {
	mut highlights := (editor.events.row_highlights[type_id] or { []EventRowHighlight{} }).clone()
	mut index := 0
	for remove in ranges_to_remove {
		for index < highlights.len {
			highlight := highlights[index].clone()
			if event_anchor_compare(remove.end, highlight.range.start, &editor.buffer) <= 0 {
				break
			}
			if event_anchor_compare(remove.start, highlight.range.end, &editor.buffer) <= 0 {
				highlights.delete(index)
			} else {
				index++
			}
		}
	}
	if type_id !in editor.events.row_highlights {
		editor.events.row_highlight_keys << type_id.clone()
	}
	editor.events.row_highlights[type_id] = highlights
}

pub fn (mut editor Editor) clear_row_highlights(type_id string) {
	editor.events.row_highlights.delete(type_id)
	editor.events.row_highlight_keys = editor.events.row_highlight_keys.filter(it != type_id)
}

pub fn (editor &Editor) highlighted_rows(type_id string, cx &EditorContext) []EventColoredAnchorRange {
	mut result := []EventColoredAnchorRange{}
	for highlight in editor.events.row_highlights[type_id] {
		result << EventColoredAnchorRange{ range: highlight.range, color: highlight.color.get(0, &cx.theme) }
	}
	return result
}

pub fn (editor &Editor) highlighted_display_rows(cx &EditorContext) map[int]EventLineHighlight {
	return editor.highlighted_display_rows_in_range(AnchorRange{ start: Anchor{ kind: .min }, end: Anchor{ kind: .max } },
		RowRange{ start: 0, end: editor.display.max_point().row + 1 }, cx)
}

pub fn (editor &Editor) highlighted_display_rows_in_range(anchor_range AnchorRange, display_range RowRange, cx &EditorContext) map[int]EventLineHighlight {
	mut result := map[int]EventLineHighlight{}
	if display_range.start >= display_range.end { return map[int]EventLineHighlight{} }
	mut orders := map[int]u64{}
	for key in editor.events.row_highlight_keys {
		highlights := editor.events.row_highlights[key]
		// Compute the upper partition first so anchors that have drifted across
		// one another cannot form an inverted slice.
		mut end_index := 0
		for end_index < highlights.len && event_anchor_compare(highlights[end_index].range.start, anchor_range.end, &editor.buffer) <= 0 {
			end_index++
		}
		mut start_index := 0
		for start_index < end_index && event_anchor_compare(highlights[start_index].range.end, anchor_range.start, &editor.buffer) < 0 {
			start_index++
		}
		for index in start_index .. end_index {
			highlight := highlights[index].clone()
			if event_anchor_compare(highlight.range.end, anchor_range.start, &editor.buffer) < 0
				|| event_anchor_compare(highlight.range.start, anchor_range.end, &editor.buffer) > 0 {
				continue
			}
			start_point := editor.event_point(highlight.range.start)
			end_point := editor.event_point(highlight.range.end)
			start_row := if start_point.row > display_range.start {
				start_point.row
			} else {
				display_range.start
			}
			mut end_row := end_point.row
			if highlight.range.end.kind != .max && end_point.column == 0 {
				end_row = if end_row > 0 { end_row - 1 } else { 0 }
			}
			if end_row > display_range.end - 1 { end_row = display_range.end - 1 }
			if start_row > end_row { continue }
			for row in start_row .. end_row + 1 {
				mut header := row >= 0 && row < editor.display.rows.len && editor.display.rows[row].header
				for _, block in editor.events.blocks {
					if block.header && row >= block.display_row && row < block.display_row + block.height {
						header = true
						break
					}
				}
				if header { continue }
				if row in orders && orders[row] > highlight.index { continue }
				orders[row] = highlight.index
				result[row] = EventLineHighlight{
					include_gutter:   highlight.options.include_gutter
					background_color: highlight.color.get(0, &cx.theme)
					type_id:          highlight.type_id.clone()
				}
			}
		}
	}
	return result.clone()
}

pub fn (editor &Editor) highlighted_display_row_for_autoscroll() ?int {
	mut result := ?int(none)
	for key in editor.events.row_highlight_keys {
		for highlight in editor.events.row_highlights[key] {
			if !highlight.options.autoscroll { continue }
			row := editor.event_point(highlight.range.start).row
			if previous := result {
				if row < previous { result = row }
			} else {
				result = row
			}
		}
	}
	return result
}

pub fn (mut editor Editor) set_search_within_ranges(ranges []AnchorRange, mut cx EditorContext) {
	editor.highlight_background('search_within_range', ranges, EventColorFetcher{ theme_key: 'editor_document_highlight_read_background' }, mut cx)
}

pub fn (mut editor Editor) set_breadcrumb_header(header string) {
	editor.events.breadcrumb_header = header.clone()
}

pub fn (mut editor Editor) clear_search_within_ranges(mut cx EditorContext) {
	editor.clear_background_highlights('search_within_range', mut cx)
}

pub fn (mut editor Editor) highlight_background(type_id string, ranges []AnchorRange, color EventColorFetcher, mut cx EditorContext) {
	if type_id !in editor.events.background_highlights {
		editor.events.background_highlight_keys << type_id.clone()
	}
	editor.events.background_highlights[type_id] = EventRangeHighlights{ color: color.clone(), ranges: ranges.clone() }
	editor.events.scrollbar_markers_dirty = true
	cx.notify(editor.id)
}

pub fn (mut editor Editor) clear_background_highlights(type_id string, mut cx EditorContext) ?EventRangeHighlights {
	value := editor.events.background_highlights[type_id] or { return none }
	editor.events.background_highlights.delete(type_id)
	editor.events.background_highlight_keys = editor.events.background_highlight_keys.filter(it != type_id)
	if value.ranges.len > 0 {
		editor.events.scrollbar_markers_dirty = true
		cx.notify(editor.id)
	}
	return value
}

pub fn (mut editor Editor) highlight_gutter(type_id string, ranges []AnchorRange, color EventColorFetcher, mut cx EditorContext) {
	if type_id !in editor.events.gutter_highlights {
		editor.events.gutter_highlight_keys << type_id.clone()
	}
	editor.events.gutter_highlights[type_id] = EventRangeHighlights{ color: color.clone(), ranges: ranges.clone() }
	cx.notify(editor.id)
}

pub fn (mut editor Editor) clear_gutter_highlights(type_id string, mut cx EditorContext) ?EventRangeHighlights {
	cx.notify(editor.id)
	value := editor.events.gutter_highlights[type_id] or { return none }
	editor.events.gutter_highlights.delete(type_id)
	editor.events.gutter_highlight_keys = editor.events.gutter_highlight_keys.filter(it != type_id)
	return value
}

pub fn (mut editor Editor) insert_gutter_highlight(type_id string, range AnchorRange, color EventColorFetcher) {
	old := editor.events.gutter_highlights[type_id] or { EventRangeHighlights{} }
	mut ranges := old.ranges.clone()
	mut low := 0
	mut high := ranges.len
	mut found := false
	for low < high {
		mid := low + (high - low) / 2
		comparison := event_range_compare(ranges[mid], range, &editor.buffer)
		if comparison == 0 {
			found = true
			break
		}
		if comparison < 0 { low = mid + 1 } else { high = mid }
	}
	if !found { ranges.insert(low, range) }
	if type_id !in editor.events.gutter_highlights {
		editor.events.gutter_highlight_keys << type_id.clone()
	}
	editor.events.gutter_highlights[type_id] = EventRangeHighlights{ color: color.clone(), ranges: ranges }
}

pub fn (mut editor Editor) remove_gutter_highlights(type_id string, ranges_to_remove []AnchorRange) {
	value := editor.events.gutter_highlights[type_id] or { return }
	mut ranges := value.ranges.clone()
	mut index := 0
	for remove in ranges_to_remove {
		for index < ranges.len {
			if event_anchor_compare(remove.end, ranges[index].start, &editor.buffer) <= 0 { break }
			if event_anchor_compare(remove.start, ranges[index].end, &editor.buffer) <= 0 {
				ranges.delete(index)
			} else {
				index++
			}
		}
	}
	editor.events.gutter_highlights[type_id] = EventRangeHighlights{ color: value.color.clone(), ranges: ranges }
}

pub fn (editor &Editor) has_background_highlights(type_id string) bool {
	value := editor.events.background_highlights[type_id] or { return false }
	return value.ranges.len > 0
}

pub fn (editor &Editor) background_highlights_in_range(range AnchorRange, cx &EditorContext) []EventColoredDisplayRange {
	mut result := []EventColoredDisplayRange{}
	for key in editor.events.background_highlight_keys {
		value := editor.events.background_highlights[key]
		mut start := 0
		for start < value.ranges.len && event_anchor_compare(value.ranges[start].end, range.start, &editor.buffer) <= 0 {
			start++
		}
		for index in start .. value.ranges.len {
			current := value.ranges[index]
			if event_anchor_compare(current.start, range.end, &editor.buffer) >= 0 { break }
			result << EventColoredDisplayRange{
				range: DisplayRange{ start: editor.event_point(current.start), end: editor.event_point(current.end) }
				color: value.color.get(index, &cx.theme)
			}
		}
	}
	return result
}

pub fn (editor &Editor) gutter_highlights_in_range(range AnchorRange, cx &EditorContext) []EventColoredDisplayRange {
	mut result := []EventColoredDisplayRange{}
	for key in editor.events.gutter_highlight_keys {
		value := editor.events.gutter_highlights[key]
		color := value.color.get(0, &cx.theme)
		mut start := 0
		for start < value.ranges.len && event_anchor_compare(value.ranges[start].end, range.start, &editor.buffer) <= 0 {
			start++
		}
		for index in start .. value.ranges.len {
			current := value.ranges[index]
			if event_anchor_compare(current.start, range.end, &editor.buffer) >= 0 { break }
			result << EventColoredDisplayRange{ range: DisplayRange{ start: editor.event_point(current.start), end: editor.event_point(current.end) }, color: color }
		}
	}
	return result
}

fn (editor &Editor) event_global_anchor(buffer_id u64, offset int, bias Bias) ?Anchor {
	if editor.buffer.singleton && (buffer_id == editor.buffer.id || buffer_id == 0) {
		return if bias == .left {
			editor.buffer.anchor_before(offset)
		} else {
			editor.buffer.anchor_after(offset)
		}
	}
	for excerpt in editor.buffer.excerpts {
		if excerpt.buffer_id == buffer_id && offset >= excerpt.buffer_range.start && offset <= excerpt.buffer_range.end {
			global := excerpt.range.start + offset - excerpt.buffer_range.start
			mut anchor := if bias == .left {
				editor.buffer.anchor_before(global)
			} else {
				editor.buffer.anchor_after(global)
			}
			anchor.buffer_id = buffer_id
			anchor.excerpt_id = excerpt.id
			return anchor
		}
	}
	return none
}

pub fn (editor &Editor) redacted_ranges(range AnchorRange, cx &EditorContext) []DisplayRange {
	mut result := []DisplayRange{}
	for buffer_id, ranges in cx.events_host.redacted_ranges {
		info := editor.event_buffer_info(buffer_id) or { continue }
		file := info.file or { continue }
		if !file.private || !(cx.events_host.settings.redact_private_values[buffer_id] or { false }) {
			continue
		}
		for redacted in ranges {
			start := editor.event_global_anchor(buffer_id, redacted.start, .left) or { continue }
			end := editor.event_global_anchor(buffer_id, redacted.end, .right) or { continue }
			if event_anchor_compare(end, range.start, &editor.buffer) <= 0 || event_anchor_compare(start, range.end, &editor.buffer) >= 0 {
				continue
			}
			result << DisplayRange{ start: editor.event_point(start), end: editor.event_point(end) }
		}
	}
	return result
}

pub fn (mut editor Editor) highlight_text_key(key string, ranges []AnchorRange, style HighlightStyle, merge bool, mut cx EditorContext) {
	mut stored := ranges.clone()
	mut applied_style := style.clone()
	if merge {
		if old := editor.events.text_highlights[key] {
			if old.shared {
				stored << old.ranges
			} else {
				stored = old.ranges.clone()
				stored << ranges
				applied_style = old.style.clone()
			}
		}
	}
	// The display map keeps start-anchor order, including for replacements.
	for i in 1 .. stored.len {
		mut j := i
		for j > 0 && event_anchor_compare(stored[j - 1].start, stored[j].start, &editor.buffer) > 0 {
			temporary := event_copy_range(stored[j - 1])
			stored[j - 1] = event_copy_range(stored[j])
			stored[j] = temporary
			j--
		}
	}
	editor.events.text_highlights[key] = EventTextHighlights{ style: applied_style, ranges: stored, merge: merge }
	mut request := EventHostRequest{
		operation:       .highlight_text
		text:            key.clone()
		ranges:          ranges.clone()
		highlight_style: style.clone()
		flag:            merge
	}
	editor.event_request(mut request, mut cx)
	cx.notify(editor.id)
}

pub fn (mut editor Editor) highlight_text(type_id string, ranges []AnchorRange, style HighlightStyle, mut cx EditorContext) {
	editor.highlight_text_key(type_id, ranges, style, false, mut cx)
}

pub fn (editor &Editor) text_highlights(type_id string) ?EventTextHighlights {
	return editor.events.text_highlights[type_id] or { return none }
}

pub fn (mut editor Editor) set_navigation_overlays(key string, overlays []EventNavigationOverlay, mut cx EditorContext) {
	mut covered := []AnchorRange{}
	for overlay in overlays { if range := overlay.covered_text_range { covered << range } }
	for i in 1 .. covered.len {
		mut j := i
		for j > 0 && event_range_compare(covered[j - 1], covered[j], &editor.buffer) > 0 {
			temporary := event_copy_range(covered[j - 1])
			covered[j - 1] = event_copy_range(covered[j])
			covered[j] = temporary
			j--
		}
	}
	highlight_key := 'navigation_overlay:${key}'
	editor.events.text_highlights.delete(highlight_key)
	mut clear_request := EventHostRequest{ operation: .clear_text_highlights, text: highlight_key.clone() }
	editor.event_request(mut clear_request, mut cx)
	if covered.len > 0 {
		editor.events.text_highlights[highlight_key] = EventTextHighlights{ style: HighlightStyle{ fade_out: f32(1) }, ranges: covered.clone() }
		mut request := EventHostRequest{ operation: .highlight_text, text: highlight_key.clone(), ranges: covered.clone(), highlight_style: HighlightStyle{ fade_out: f32(1) } }
		editor.event_request(mut request, mut cx)
	}
	if overlays.len == 0 {
		editor.events.navigation_overlays.delete(key)
	} else {
		editor.events.navigation_overlays[key] = overlays.clone()
	}
	cx.notify(editor.id)
}

pub fn (mut editor Editor) clear_navigation_overlays(key string, mut cx EditorContext) {
	highlight_key := 'navigation_overlay:${key}'
	changed := key in editor.events.navigation_overlays || highlight_key in editor.events.text_highlights
	editor.events.navigation_overlays.delete(key)
	editor.events.text_highlights.delete(highlight_key.clone())
	mut request := EventHostRequest{ operation: .clear_text_highlights, text: highlight_key.clone() }
	editor.event_request(mut request, mut cx)
	if changed { cx.notify(editor.id) }
}

pub fn (editor &Editor) navigation_overlay_sets() map[string][]EventNavigationOverlay {
	return editor.events.navigation_overlays.clone()
}

pub fn (mut editor Editor) clear_highlights(type_id string, mut cx EditorContext) {
	if type_id in editor.events.text_highlights {
		editor.events.text_highlights.delete(type_id)
		mut request := EventHostRequest{ operation: .clear_text_highlights, text: type_id.clone() }
		editor.event_request(mut request, mut cx)
		cx.notify(editor.id)
	}
}

pub fn (mut editor Editor) clear_highlights_with(predicate fn (string) bool, mut cx EditorContext) {
	mut removed := false
	for key in editor.events.text_highlights.keys() {
		if predicate(key.clone()) {
			editor.events.text_highlights.delete(key.clone())
			mut request := EventHostRequest{ operation: .clear_text_highlights, text: key.clone() }
			editor.event_request(mut request, mut cx)
			removed = true
		}
	}
	if removed { cx.notify(editor.id) }
}

pub fn (editor &Editor) show_local_cursors(window &EditorWindow) bool {
	return (editor.read_only || editor.state.cursor_visible) && (window.focused_handle or { 0 }) == editor.focus_handle
}

pub fn (mut editor Editor) set_show_cursor_when_unfocused(show bool, mut cx EditorContext) {
	editor.events.show_cursor_when_unfocused = show
	cx.notify(editor.id)
}

pub fn (editor &Editor) on_buffer_changed(mut cx EditorContext) { cx.notify(editor.id) }

fn event_copy_range(range &AnchorRange) AnchorRange {
	return AnchorRange{ start: range.start, end: range.end }
}
