// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import math

// editor.rs:1941-2010
pub fn (mut editor Editor) refresh_sticky_headers(display_snapshot DisplaySnapshot, mut cx EditorContext) {
	if editor.mode.kind != .full || !display_snapshot.buffer.singleton { return }
	anchor := display_snapshot.buffer.state_underlying_anchor(editor.scroll.anchor) or { return }
	position := display_snapshot.buffer.offset_to_point(anchor.offset)
	max_row := display_snapshot.buffer.max_point().row
	start_row := int_min(position.row, max_row)
	end_row := int_min(position.row + 10, max_row)
	if editor.state.sticky_headers_task != 0 {
		cx.cancelled_tasks << editor.state.sticky_headers_task
	}
	editor.state.sticky_headers_snapshot = display_snapshot.buffer.snapshot()
	editor.state.sticky_headers_task = cx.request(EditorRequest{
		editor_id:     editor.id
		buffer_id:     anchor.buffer_id
		kind:          'buffer.outline_items_containing'
		offset_ranges: [OffsetRange{ start: display_snapshot.buffer.point_to_offset(Point{ row: start_row }), end: display_snapshot.buffer.point_to_offset(Point{ row: end_row }) }]
		payload:       {
			'include_hidden': 'true'
			'syntax':         'editor_style'
			'completion':     'state_complete_sticky_headers'
		}
	})
}

pub fn (mut editor Editor) state_complete_sticky_headers(task_id u64, items []StateOutlineItem, mut cx EditorContext) {
	if editor.state.sticky_headers_task != task_id || task_id in cx.cancelled_tasks { return }
	snapshot := editor.state.sticky_headers_snapshot or { return }
	mut mapped := []StateOutlineItem{}
	for item in items {
		range := snapshot.state_map_range(item.range) or { continue }
		selection_range := snapshot.state_map_range(item.selection_range) or { continue }
		source_range := snapshot.state_map_range(item.source_range_for_text) or { continue }
		mut body_range := ?AnchorRange(none)
		mut annotation_range := ?AnchorRange(none)
		if body := item.body_range { body_range = snapshot.state_map_range(body) }
		if annotation := item.annotation_range {
			annotation_range = snapshot.state_map_range(annotation)
		}
		mapped << StateOutlineItem{ ...item, range: range, selection_range: selection_range, source_range_for_text: source_range, body_range: body_range, annotation_range: annotation_range }
	}
	if previous := editor.state.sticky_headers {
		if previous == mapped { return }
	}
	editor.state.sticky_headers = mapped
	cx.notify(editor.id)
}

// editor.rs:3756-3853. Word discovery belongs to the language crate; both
// surrounding-word results re-enter this continuation before the LSP request.
pub fn (mut editor Editor) refresh_document_highlights(mut cx EditorContext) ?u64 {
	if editor.editing.pending_rename != none || editor.state.semantics_provider_id == none {
		return none
	}
	selection := editor.state_newest_selection()
	head := editor.buffer.state_underlying_anchor(selection.head()) or { return none }
	tail := editor.buffer.state_underlying_anchor(selection.tail()) or { return none }
	if head.buffer_id != tail.buffer_id { return none }
	if previous := editor.state.document_highlights_task { cx.cancelled_tasks << previous.id }
	id := cx.request(EditorRequest{
		editor_id:     editor.id
		buffer_id:     head.buffer_id
		kind:          'buffer.surrounding_words'
		offset_ranges: [OffsetRange{ start: head.offset, end: tail.offset }]
		payload:       {
			'completion': 'state_complete_document_words'
			'background': 'true'
		}
	})
	editor.state.document_highlights_task = StateDocumentTask{ id: id, cursor: selection.head(), buffer_id: head.buffer_id, position: head.offset }
	return id
}

pub fn (mut editor Editor) state_complete_document_words(task_id u64, head_word OffsetRange, tail_word OffsetRange, mut cx EditorContext) {
	mut task := editor.state.document_highlights_task or { return }
	if task.id != task_id || task_id in cx.cancelled_tasks { return }
	if head_word != tail_word {
		editor.state.document_highlights_task = none
		editor.clear_background_highlights('DocumentHighlightRead', mut cx)
		editor.clear_background_highlights('DocumentHighlightWrite', mut cx)
		return
	}
	task.head_word = head_word
	task.tail_word = tail_word
	editor.state.document_highlights_task = task
	cx.request(EditorRequest{
		editor_id:     editor.id
		buffer_id:     task.buffer_id
		task_id:       task_id
		kind:          'semantics.document_highlights'
		delay_ms:      cx.state_host.settings.lsp_debounce_ms
		offset_ranges: [OffsetRange{ start: task.position, end: task.position }]
		payload:       {
			'provider_id': (editor.state.semantics_provider_id or { 0 }).str()
			'completion':  'state_complete_document_highlights'
		}
	})
}

pub fn (mut editor Editor) state_complete_document_highlights(task_id u64, highlights ?[]StateDocumentHighlight, error_text ?string, mut cx EditorContext) {
	if message := error_text { cx.errors << message }
	values := highlights or { return }
	task := editor.state.document_highlights_task or { return }
	if task.id != task_id || task_id in cx.cancelled_tasks || editor.editing.pending_rename != none {
		return
	}
	cursor := editor.buffer.state_underlying_anchor(task.cursor) or { return }
	if cursor.buffer_id != task.buffer_id { return }
	mut write_ranges := []AnchorRange{}
	mut read_ranges := []AnchorRange{}
	for highlight in values {
		for range in editor.buffer.state_map_all_ranges(highlight.range) {
			if highlight.write { write_ranges << range } else { read_ranges << range }
		}
	}
	editor.highlight_background('DocumentHighlightRead', read_ranges, EventColorFetcher{ theme_key: 'editor_document_highlight_read_background' }, mut cx)
	editor.highlight_background('DocumentHighlightWrite', write_ranges, EventColorFetcher{ theme_key: 'editor_document_highlight_write_background' }, mut cx)
}

// editor.rs:3855-3880
pub fn (mut editor Editor) refresh_document_highlights_for_server(server_id ?u64, mut cx EditorContext) {
	if id := server_id {
		if editor.project_id == none { return }
		anchor := editor.buffer.state_underlying_anchor(editor.state_newest_selection().head()) or { return }
		if id !in cx.state_host.relevant_servers[anchor.buffer_id] { return }
	}
	editor.refresh_document_highlights(mut cx)
}

pub struct StateHighlightQuery implements IClone {
pub:
	text  string
	range AnchorRange
}

// editor.rs:3882-3924
pub fn (editor &Editor) prepare_highlight_query_from_selection(snapshot &DisplaySnapshot, cx &EditorContext) ?StateHighlightQuery {
	if editor.mode.kind == .single_line || !editor.state.use_selection_highlight || !cx.state_host.settings.selection_highlight {
		return none
	}
	if editor.state.last_selection_from_search && editor.has_background_highlights('BufferSearchHighlights') {
		return none
	}
	if editor.selections.len != 1 || editor.state.line_mode { return none }
	selection := editor.state_newest_selection()
	range := selection.offsets(&snapshot.buffer)
	start := snapshot.buffer.offset_to_point(range.start)
	end := snapshot.buffer.offset_to_point(range.end)
	if start.row != end.row || start.column == end.column { return none }
	query := snapshot.buffer.slice(range)
	if query.trim_space() == '' { return none }
	return StateHighlightQuery{ text: query, range: AnchorRange{ start: snapshot.buffer.anchor_after(range.start), end: snapshot.buffer.anchor_before(range.end) } }
}

// editor.rs:3926-4011. The task retains the exact owned MultiBuffer snapshot.
pub fn (mut editor Editor) update_selection_occurrence_highlights(snapshot BufferSnapshot, query_text string, query_range AnchorRange, range_to_query PointRange, use_debounce bool, mut window EditorWindow, mut cx EditorContext) StateHighlightTask {
	id := cx.request(EditorRequest{
		editor_id: editor.id
		kind:      'editor.selection_occurrence_task'
		delay_ms:  if use_debounce {
			100
		} else {
			0
		}
		payload:   {
			'completion': 'state_complete_selection_highlight'
		}
		text:      query_text
	})
	return StateHighlightTask{ id: id, snapshot: snapshot, query: query_text, query_range: query_range, search_range: range_to_query, debounced: use_debounce }
}

pub fn (mut editor Editor) state_complete_selection_highlight(task_id u64, mut cx EditorContext) {
	mut task := StateHighlightTask{}
	mut found := false
	if quick := editor.state.quick_selection_highlight_task {
		if quick.id == task_id {
			task = quick
			found = true
		}
	}
	if delayed := editor.state.debounced_selection_highlight_task {
		if delayed.id == task_id {
			task = delayed
			found = true
		}
	}
	if !found || task_id in cx.cancelled_tasks { return }
	search_start := task.snapshot.point_to_offset(task.search_range.start)
	search_end := task.snapshot.point_to_offset(task.search_range.end)
	mut windows := []OffsetRange{}
	if task.snapshot.singleton {
		windows << OffsetRange{ start: search_start, end: search_end }
	} else {
		for excerpt in task.snapshot.excerpts {
			start := int_max(search_start, excerpt.range.start)
			end := int_min(search_end, excerpt.range.end)
			if start < end { windows << OffsetRange{ start: start, end: end } }
		}
	}
	mut ascii := true
	for byte in task.query {
		if byte >= 128 {
			ascii = false
			break
		}
	}
	if !ascii {
		// SearchQuery's non-ASCII branch uses the regex crate's Unicode folding.
		// Retain that external boundary instead of replacing it with lowercasing.
		cx.state_host.unicode_searches[task_id] = StateUnicodeSearch{ task: task.clone(), windows: windows.clone() }
		cx.request(EditorRequest{
			editor_id:     editor.id
			task_id:       task_id
			kind:          'search.literal_unicode'
			text:          task.snapshot.text.clone()
			offset_ranges: windows
			payload:       {
				'query':            task.query
				'whole_word':       'false'
				'case_sensitive':   'false'
				'include_ignored':  'false'
				'match_full_paths': 'false'
				'completion':       'state_complete_unicode_occurrences'
			}
		})
		return
	}
	mut matches := []OffsetRange{}
	for range in windows {
		if range.start >= range.end { continue }
		for occurrence in state_literal_occurrences(task.snapshot.slice(range), task.query) {
			matches << OffsetRange{ start: range.start + occurrence.start, end: range.start + occurrence.end }
		}
	}
	editor.state_apply_occurrence_matches(task, matches, mut cx)
}

pub fn (mut editor Editor) state_complete_unicode_occurrences(task_id u64, matches []OffsetRange, mut cx EditorContext) {
	request := cx.state_host.unicode_searches[task_id] or { return }
	cx.state_host.unicode_searches.delete(task_id)
	if task_id in cx.cancelled_tasks { return }
	mut valid := []OffsetRange{}
	for match_range in matches {
		for window in request.windows {
			if match_range.start >= window.start && match_range.end <= window.end && match_range.start < match_range.end {
				valid << match_range
				break
			}
		}
	}
	editor.state_apply_occurrence_matches(request.task, valid, mut cx)
}

fn (mut editor Editor) state_apply_occurrence_matches(task StateHighlightTask, offsets []OffsetRange, mut cx EditorContext) {
	query_start := task.snapshot.resolve_anchor(task.query_range.start)
	query_end := task.snapshot.resolve_anchor(task.query_range.end)
	mut matches := []AnchorRange{}
	for range in offsets {
		if range.start == query_start && range.end == query_end { continue }
		matches << AnchorRange{ start: task.snapshot.anchor_after(range.start), end: task.snapshot.anchor_before(range.end) }
	}
	if task.debounced {
		editor.clear_background_highlights('SelectedTextHighlight', mut cx)
		editor.state.debounced_selection_highlight_complete = true
	} else if editor.state.debounced_selection_highlight_complete {
		return
	}
	if matches.len > 0 {
		editor.highlight_background('SelectedTextHighlight', matches, EventColorFetcher{ theme_key: 'editor_document_highlight_bracket_background' }, mut cx)
	}
}

fn state_ascii_fold(byte u8) u8 { return if byte >= `A` && byte <= `Z` { byte + 32 } else { byte } }

fn state_literal_occurrences(text string, query_text string) []OffsetRange {
	query := query_text.replace('\r\n', '\n')
	if query.len == 0 { return []OffsetRange{} }
	mut matches := []OffsetRange{}
	mut offset := 0
	for offset + query.len <= text.len {
		mut same := true
		for index in 0 .. query.len {
			if state_ascii_fold(text[offset + index]) != state_ascii_fold(query[index]) {
				same = false
				break
			}
		}
		if same {
			matches << OffsetRange{ start: offset, end: offset + query.len }
			offset += query.len
		} else {
			offset++
		}
	}
	return matches
}

// editor.rs:4013-4042
pub fn (mut editor Editor) refresh_outline_symbols_at_cursor(mut cx EditorContext) {
	if !editor.lsp_data_enabled() { return }
	cursor := editor.state_newest_selection().head()
	if cx.state_host.uses_lsp_document_symbols {
		editor.state.outline_symbols_at_cursor = cx.state_host.lsp_symbols_at_cursor
		cx.emit(EditorEvent{ editor_id: editor.id, kind: 'outline_symbols_changed' })
		cx.notify(editor.id)
	} else {
		if editor.state.outline_symbols_task != 0 {
			cx.cancelled_tasks << editor.state.outline_symbols_task
		}
		editor.state.outline_symbols_task = cx.request(EditorRequest{
			editor_id: editor.id
			kind:      'multibuffer.symbols_containing'
			ranges:    [AnchorRange{ start: cursor, end: cursor }]
			payload:   {
				'syntax':     'theme'
				'completion': 'state_complete_outline_symbols'
			}
		})
	}
}

pub fn (mut editor Editor) state_complete_outline_symbols(task_id u64, symbols ?[]StateOutlineItem, mut cx EditorContext) {
	if task_id != editor.state.outline_symbols_task || task_id in cx.cancelled_tasks { return }
	editor.state.outline_symbols_at_cursor = symbols
	cx.emit(EditorEvent{ editor_id: editor.id, kind: 'outline_symbols_changed' })
	cx.notify(editor.id)
}

// editor.rs:4044-4109
pub fn (mut editor Editor) refresh_selected_text_highlights(snapshot DisplaySnapshot, on_buffer_edit bool, mut window EditorWindow, mut cx EditorContext) {
	query := editor.prepare_highlight_query_from_selection(snapshot, cx) or {
		editor.clear_background_highlights('SelectedTextHighlight', mut cx)
		if quick := editor.state.quick_selection_highlight_task { cx.cancelled_tasks << quick.id }
		if delayed := editor.state.debounced_selection_highlight_task {
			cx.cancelled_tasks << delayed.id
		}
		editor.state.quick_selection_highlight_task = none
		editor.state.debounced_selection_highlight_task = none
		editor.state.debounced_selection_highlight_complete = false
		return
	}
	mut query_changed := true
	if previous := editor.state.quick_selection_highlight_task {
		query_changed = previous.query_range != query.range
	}
	if query_changed { editor.state.debounced_selection_highlight_complete = false }
	if on_buffer_edit || query_changed {
		if previous := editor.state.quick_selection_highlight_task {
			cx.cancelled_tasks << previous.id
		}
		visible := editor.multi_buffer_visible_range(editor.display_snapshot(mut cx), cx)
		editor.state.quick_selection_highlight_task = editor.update_selection_occurrence_highlights(snapshot.buffer.snapshot(), query.text.clone(), query.range, visible, false, mut window, mut cx)
	}
	mut delayed_changed := true
	if previous := editor.state.debounced_selection_highlight_task {
		delayed_changed = previous.query_range != query.range
	}
	if on_buffer_edit || delayed_changed {
		if previous := editor.state.debounced_selection_highlight_task {
			cx.cancelled_tasks << previous.id
		}
		range := PointRange{ start: Point{}, end: editor.buffer.max_point() }
		editor.state.debounced_selection_highlight_task = editor.update_selection_occurrence_highlights(snapshot.buffer.snapshot(), query.text.clone(), query.range, range, true, mut window, mut cx)
	}
}

// editor.rs:4111-4130
pub fn (editor &Editor) multi_buffer_visible_range(snapshot DisplaySnapshot, cx &EditorContext) PointRange {
	start := snapshot.buffer.offset_to_point(snapshot.buffer.resolve_anchor(editor.scroll.anchor))
	display_start := snapshot.to_display_point(start, .left)
	count := cx.state_host.visible_line_count or { editor.scroll.visible_line_count }
	end := DisplayPoint{ row: display_start.row + int(math.ceil(count)), column: display_start.column }
	return PointRange{ start: start, end: snapshot.to_point(end, .right) }
}
