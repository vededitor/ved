// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import json2

pub fn (mut editor Editor) open_excerpts_in_split(mut window EditorWindow, mut cx EditorContext) {
	editor.open_excerpts_common(none, true, mut window, mut cx)
}

pub fn (mut editor Editor) open_excerpts(mut window EditorWindow, mut cx EditorContext) {
	editor.open_excerpts_common(none, false, mut window, mut cx)
}

fn event_append_location(mut locations []EventBufferLocation, buffer_id u64, range OffsetRange, offset ?f32) {
	for mut location in locations {
		if location.buffer_id == buffer_id {
			location.ranges << range
			return
		}
	}
	locations << EventBufferLocation{ buffer_id: buffer_id, ranges: [range], line_offset_from_top: offset }
}

pub fn (mut editor Editor) open_excerpts_common(jump_data ?EventJumpData, split bool, mut window EditorWindow, mut cx EditorContext) {
	if editor.buffer.singleton {
		editor.event_propagate(mut cx)
		return
	}
	mut locations := []EventBufferLocation{}
	if jump := jump_data {
		if jump.kind == .point {
			if info := editor.event_buffer_info(jump.anchor.buffer_id) {
				snapshot := if current := cx.buffers[info.id] {
					current.clone()
				} else {
					BufferSnapshot{ id: info.id, text: info.text.clone(), version: info.version }
				}
				can_resolve := event_can_resolve_anchor(&snapshot, jump.anchor)
				offset := if can_resolve {
					snapshot.resolve_anchor(jump.anchor)
				} else {
					snapshot.point_to_offset(jump.position)
				}
				event_append_location(mut locations, info.id, OffsetRange{ start: offset, end: offset }, jump.line_offset_from_top)
			}
		} else {
			offset := editor.buffer.point_to_offset(Point{ row: jump.row, column: 0 })
			mapped := editor.event_buffer_ranges(OffsetRange{ start: offset, end: offset })
			if mapped.len > 0 {
				event_append_location(mut locations, mapped[0].buffer_id, mapped[0].range, jump.line_offset_from_top)
			}
		}
	} else {
		for selection in editor.selections {
			range := selection.offsets(&editor.buffer)
			mut mapped := editor.event_buffer_ranges(range)
			// Deleted diff hunks retain their original buffer anchors. The
			// multibuffer host supplies these mappings alongside normal excerpts.
			for deleted in cx.events_host.deleted_hunk_ranges {
				if deleted.source.end < range.start || deleted.source.start > range.end { continue }
				mapped = mapped.filter(it.source != deleted.source)
				mapped << deleted
			}
			for location in mapped {
				if deleted := location.deleted_anchor {
					if info := editor.event_buffer_info(deleted.buffer_id) {
						snapshot := BufferSnapshot{ id: info.id, text: info.text.clone(), version: info.version }
						offset := snapshot.resolve_anchor(deleted)
						event_append_location(mut locations, info.id, OffsetRange{ start: offset, end: offset }, none)
					}
				} else if editor.event_buffer_info(location.buffer_id) != none {
					event_append_location(mut locations, location.buffer_id, location.range, none)
				}
			}
		}
	}
	if editor.state.delegate_open_excerpts {
		if locations.len > 0 {
			editor.events.open_excerpts_events << EventOpenExcerpts{ selections: locations.clone(), split: split }
			mut selections_by_buffer := map[u64]EventBufferSelectionRanges{}
			for location in locations {
				offset := if value := location.line_offset_from_top {
					?int(int(value))
				} else {
					none
				}
				selections_by_buffer[location.buffer_id] = EventBufferSelectionRanges{ ranges: location.ranges.clone(), line_offset: offset }
			}
			cx.emit(EditorEvent{ editor_id: editor.id, kind: 'open_excerpts_requested', selections_by_buffer: selections_by_buffer, split: split })
		}
		return
	}
	workspace_id := editor.workspace_id or {
		editor.event_propagate(mut cx)
		return
	}
	mut allowed := []EventBufferLocation{}
	for location in locations {
		info := editor.event_buffer_info(location.buffer_id) or { continue }
		if info.file == none || (cx.events_host.file_can_open[location.buffer_id] or { true }) {
			allowed << location.clone()
		}
	}
	if allowed.len == 0 { return }
	editor.open_buffers_in_workspace(workspace_id, allowed, split, mut cx)
	_ = window
}

// Pane interaction is deferred: activating a workspace item re-enters its
// editor, which must happen after the current Editor borrow has ended.
pub fn (mut editor Editor) open_buffers_in_workspace(workspace_id u64, locations []EventBufferLocation, split bool, mut cx EditorContext) {
	mut request := EventHostRequest{ operation: .open_workspace_deferred, workspace_id: workspace_id, flag: split }
	id := editor.event_request(mut request, mut cx)
	cx.events_host.open_workspace_requests[id] = EventOpenWorkspaceRequest{
		id:           id
		workspace_id: workspace_id
		selections:   locations.clone()
		split:        split
	}
}

pub fn (mut editor Editor) complete_open_workspace_deferred(request_id u64, pane_id u64, mut cx EditorContext) {
	pending := cx.events_host.open_workspace_requests[request_id] or { return }
	cx.events_host.open_workspace_requests.delete(request_id)
	if !cx.events_host.workspace_alive { return }
	for location in pending.selections {
		info := editor.event_buffer_info(location.buffer_id) or { continue }
		has_file := info.file != none
		is_project_file := has_file && (cx.events_host.file_is_project[info.id] or { true })
		mut existing := ?EventPaneItem(none)
		mut item_index := 0
		if !has_file || !is_project_file {
			for index, item in cx.events_host.pane_items[pane_id] {
				if item.singleton && item.buffer_id == info.id {
					existing = item
					item_index = index
					break
				}
			}
		}
		mut operation := EventExternalOperation.open_project_item
		mut properties := {
			'pane_id':           pane_id.str()
			'split':             pending.split.str()
			'activate_pane':     'true'
			'focus_item':        'true'
			'keep_old_preview':  cx.events_host.settings.keep_old_preview.str()
			'allow_new_preview': cx.events_host.settings.preview_from_multibuffer.str()
		}
		if item := existing {
			operation = .activate_pane_item
			properties['item_id'] = item.item_id.str()
			properties['editor_id'] = item.editor_id.str()
			properties['index'] = item_index.str()
		}
		mut request := EventHostRequest{
			operation:     operation
			buffer_id:     info.id
			workspace_id:  pending.workspace_id
			offset_ranges: location.ranges.clone()
			properties:    properties
		}
		id := editor.event_request(mut request, mut cx)
		cx.events_host.open_buffer_requests[id] = EventOpenBufferRequest{
			id:                   id
			workspace_id:         pending.workspace_id
			pane_id:              pane_id
			buffer_id:            info.id
			ranges:               location.ranges.clone()
			line_offset_from_top: location.line_offset_from_top
			read_only:            has_file && !is_project_file
			split:                pending.split
		}
		if item := existing {
			if !cx.events_host.settings.preview_from_multibuffer {
				mut unpreview := EventHostRequest{
					operation:    .unpreview_pane_item
					workspace_id: pending.workspace_id
					properties:   {
						'pane_id': pane_id.str()
						'item_id': item.item_id.str()
					}
				}
				editor.event_request(mut unpreview, mut cx)
			}
		}
	}
}

// Called by the workspace adapter once either an existing editor is activated
// or open_project_item returns its editor entity.
pub fn (mut editor Editor) complete_opened_buffer(request_id u64, mut cx EditorContext) {
	request := cx.events_host.open_buffer_requests[request_id] or { return }
	cx.events_host.open_buffer_requests.delete(request_id)
	if request.read_only { editor.read_only = true }
	old_history := editor.events.navigation_history_enabled
	editor.events.navigation_history_enabled = false
	// The original early return also leaves navigation history absent.
	if !editor.buffer.singleton { return }
	mut selections := []AnchorRange{cap: request.ranges.len}
	for range in request.ranges {
		selections << AnchorRange{ start: editor.buffer.anchor_before(range.start), end: editor.buffer.anchor_after(range.end) }
	}
	editor.state_select_ranges(selections, mut cx)
	if offset := request.line_offset_from_top {
		editor.scroll.request = Autoscroll{ kind: 'top_relative', offset: offset }
	} else {
		editor.scroll.request = Autoscroll{ kind: 'newest' }
	}
	editor.events.navigation_history_enabled = old_history
}

pub fn (editor &Editor) selection_replacement_ranges(range OffsetRange) []OffsetRange {
	mut selections := []EventUtf16Selection{cap: editor.selections.len}
	for selection in editor.selections {
		offsets := selection.offsets(&editor.buffer)
		selections << EventUtf16Selection{
			id:    selection.id
			start: event_utf16_length(editor.buffer.text[..offsets.start])
			end:   event_utf16_length(editor.buffer.text[..offsets.end])
		}
	}
	replaced := event_selection_replacement_ranges(editor.buffer.text, EventOffsetRange{ start: range.start, end: range.end }, selections)
	return replaced.map(OffsetRange{ start: it.start, end: it.end })
}

pub fn (mut editor Editor) report_editor_event(event EventReport, file_extension ?string, mut cx EditorContext) {
	project_id := editor.project_id or { return }
	mut extension := file_extension
	if extension == none && editor.buffer.singleton {
		if file := editor.buffer.file {
			name := event_file_name(file)
			if dot := name.last_index('.') {
				if dot > 0 && dot + 1 < name.len { extension = name[dot + 1..].clone() }
			}
		}
	}
	settings := cx.events_host.settings.clone()
	provider := settings.edit_prediction_provider.clone()
	name := if event.name.len > 0 {
		event.name.clone()
	} else {
		match event.kind {
			.opened { 'Editor Opened' }
			.saved { 'Editor Saved' }
			.closed { 'Editor Closed' }
			.other { 'Editor Event' }
		}
	}
	mut telemetry := EventTelemetry{
		name:                         name.clone()
		file_extension:               extension
		vim_mode:                     settings.vim_mode
		copilot_enabled:              provider == 'copilot'
		copilot_enabled_for_language: editor.buffer.settings.show_edit_predictions
		edit_prediction_provider:     provider.clone()
		is_remote:                    cx.events_host.project_remote
	}
	if event.kind == .saved {
		telemetry.save_type = if event.autosave { 'autosave' } else { 'manual' }
	}
	cx.events_host.telemetry << telemetry.clone()
	mut properties := {
		'vim_mode':                     telemetry.vim_mode.str()
		'copilot_enabled':              telemetry.copilot_enabled.str()
		'copilot_enabled_for_language': telemetry.copilot_enabled_for_language.str()
		'edit_predictions_provider':    provider.clone()
		'is_via_ssh':                   telemetry.is_remote.str()
	}
	if value := telemetry.file_extension { properties['file_extension'] = value.clone() }
	if value := telemetry.save_type { properties['type'] = value.clone() }
	mut request := EventHostRequest{ operation: .report_editor_event, project_id: project_id, text: name.clone(), properties: properties }
	editor.event_request(mut request, mut cx)
}

pub fn event_highlight_json(chunks []EventHighlightChunk) string {
	mut lines := [][]EventHighlightToken{}
	mut line := []EventHighlightToken{}
	for chunk in chunks {
		parts := chunk.text.split('\n')
		for part_index, text in parts {
			if line.len > 0 && line[line.len - 1].highlight == chunk.highlight {
				line[line.len - 1].text += text
			} else {
				line << EventHighlightToken{ text: text.clone(), highlight: chunk.highlight }
			}
			if part_index + 1 < parts.len {
				if line.len > 1 && line[0].text.len == 0 { line.delete(0) }
				if line.len > 1 && line[line.len - 1].text.len == 0 { line.delete(line.len - 1) }
				lines << line.clone()
				line = []EventHighlightToken{}
			}
		}
	}
	if line.any(it.text.len > 0) { lines << line.clone() }
	// Emit explicit null for absent captures, matching serde's Option output.
	mut rendered_lines := []string{}
	for tokens in lines {
		mut rendered_tokens := []string{}
		for token in tokens {
			highlight := if value := token.highlight { json2.encode(value) } else { 'null' }
			rendered_tokens << '    {\n      "text": ${json2.encode(token.text)},\n      "highlight": ${highlight}\n    }'
		}
		rendered_lines << '  [\n' + rendered_tokens.join(',\n') + '\n  ]'
	}
	if rendered_lines.len == 0 { return '[]' }
	return '[\n' + rendered_lines.join(',\n') + '\n]'
}

pub fn (mut editor Editor) copy_highlight_json(mut cx EditorContext) {
	selection := editor.event_latest_selection() or { return }
	points := selection.points(&editor.buffer)
	mut range := selection.offsets(&editor.buffer)
	if editor.state.line_mode {
		range.start = editor.buffer.point_to_offset(Point{ row: points.start.row })
		range.end = editor.buffer.point_to_offset(Point{ row: points.end.row + 1 })
	} else if range.start == range.end {
		range = OffsetRange{ start: 0, end: editor.buffer.text.len }
	}
	mut request := EventHostRequest{
		operation:     .styled_chunks
		offset_ranges: [range]
		properties:    {
			'tree_sitter': 'true'
			'diagnostics': 'true'
		}
	}
	id := editor.event_request(mut request, mut cx)
	cx.events_host.pending_highlight_json_request = id
	if editor.style == none {
		cx.events_host.pending_highlight_json_request = none
		return
	}
	if cx.events_host.styled_chunks_ready {
		chunks := cx.events_host.styled_chunks.clone()
		editor.complete_highlight_json(id, chunks, none, mut cx)
	}
}

pub fn (mut editor Editor) complete_highlight_json(request_id u64, chunks []EventHighlightChunk, failure ?string, mut cx EditorContext) {
	if (cx.events_host.pending_highlight_json_request or { 0 }) != request_id { return }
	cx.events_host.pending_highlight_json_request = none
	if message := failure {
		cx.errors << message.clone()
		return
	}
	if editor.style == none { return }
	editor.event_clipboard(event_highlight_json(chunks), mut cx)
}

pub fn (mut editor Editor) open_context_menu(mut window EditorWindow, mut cx EditorContext) {
	editor.scroll.request = Autoscroll{ kind: 'newest' }
	selection := editor.event_latest_selection() or { return }
	point := editor.event_point(selection.start)
	mut request := EventHostRequest{
		operation:  .deploy_context_menu
		properties: {
			'row':       point.row.str()
			'column':    point.column.str()
			'window_id': window.id.str()
		}
	}
	editor.event_request(mut request, mut cx)
}
