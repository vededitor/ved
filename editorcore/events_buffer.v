// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub fn (mut editor Editor) on_debug_session_event(event EventDebugEvent, mut cx EditorContext) {
	if event == .invalidate_inline_value { editor.refresh_inline_values(mut cx) }
}

fn (mut editor Editor) event_splice_inlays(remove []u64, insert []EventInlay, mut cx EditorContext) {
	for id in remove { editor.events.inlays.delete(id) }
	for inlay in insert { editor.events.inlays[inlay.id] = inlay.clone() }
	mut request := EventHostRequest{ operation: .splice_inlays, ids: remove.clone(), inlays: insert.clone() }
	editor.event_request(mut request, mut cx)
}

// editor.rs:10033. Replacing the task cancels its previous continuation, just
// as assigning Rust's owned Task drops the old task handle.
pub fn (mut editor Editor) refresh_inline_values(mut cx EditorContext) {
	if editor.state.semantics_provider_id == none { return }
	if !editor.events.inline_values_enabled {
		old := editor.events.inline_value_ids.clone()
		editor.events.inline_value_ids = []u64{}
		editor.event_splice_inlays(old, []EventInlay{}, mut cx)
		return
	}
	event_cancel(editor.events.inline_refresh.task_id, mut cx)
	editor.events.inline_refresh.generation++
	generation := editor.events.inline_refresh.generation
	editor.events.inline_refresh.active = true
	highlights := editor.events.row_highlights['active_debug_line'] or { []EventRowHighlight{} }
	if highlights.len == 0 {
		editor.complete_inline_values(generation, []EventInlineHint{}, none, mut cx)
		return
	}
	position := highlights[highlights.len - 1].range.end
	buffer_id := if position.buffer_id != 0 {
		position.buffer_id
	} else {
		editor.event_active_buffer_id()
	}
	info := editor.event_buffer_info(buffer_id) or {
		editor.events.inline_refresh.active = false
		return
	}
	if !cx.events_host.inline_values_supported {
		editor.events.inline_refresh.active = false
		return
	}
	mut local_offset := editor.buffer.resolve_anchor(position)
	if !editor.buffer.singleton {
		mut found := false
		for excerpt in editor.buffer.excerpts {
			if excerpt.buffer_id == buffer_id && local_offset >= excerpt.range.start && local_offset <= excerpt.range.end {
				local_offset = excerpt.buffer_range.start + local_offset - excerpt.range.start
				found = true
				break
			}
		}
		if !found {
			editor.events.inline_refresh.active = false
			return
		}
	}
	editor.events.inline_refresh.buffer_id = buffer_id
	editor.events.inline_refresh.version = info.version
	mut request := EventHostRequest{
		operation:  .refresh_inline_values
		buffer_id:  buffer_id
		generation: generation
		ranges:     [AnchorRange{
			start: Anchor{ buffer_id: buffer_id, version: info.version, bias: .left }
			end:   Anchor{ buffer_id: buffer_id, version: info.version, offset: local_offset, bias: position.bias }
		}]
	}
	editor.events.inline_refresh.task_id = editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) complete_inline_values(generation u64, hints []EventInlineHint, failure ?string, mut cx EditorContext) {
	if !editor.events.inline_refresh.active || generation != editor.events.inline_refresh.generation {
		return
	}
	editor.events.inline_refresh.active = false
	if message := failure {
		cx.errors << 'refreshing debugger inlays: ${message}'
		return
	}
	mut by_buffer := map[u64][]EventInlineHint{}
	mut order := []u64{}
	for hint in hints {
		if hint.position.buffer_id !in by_buffer { order << hint.position.buffer_id }
		by_buffer[hint.position.buffer_id] << hint.clone()
	}
	mut inlays := []EventInlay{}
	for buffer_id in order {
		for hint in by_buffer[buffer_id] {
			offset := editor.event_resolve_buffer_anchor(hint.position, cx) or { continue }
			anchor := editor.event_global_anchor(buffer_id, offset, hint.position.bias) or { continue }
			id := editor.events.next_inlay_id
			editor.events.next_inlay_id++
			// Allocate before filtering; invalid multiline hints consume an id in Rust.
			if hint.text.contains('\n') { continue }
			inlays << EventInlay{ id: id, position: anchor, text: hint.text.clone(), kind: 'debugger' }
		}
	}
	old := editor.events.inline_value_ids.clone()
	editor.events.inline_value_ids = inlays.map(it.id)
	editor.event_splice_inlays(old, inlays, mut cx)
}

fn (mut editor Editor) event_refresh_inlay(reason string, buffer_id u64, mut cx EditorContext) {
	mut request := EventHostRequest{
		operation:  .refresh_inlay_hints
		buffer_id:  buffer_id
		properties: {
			'reason': reason
		}
	}
	editor.event_request(mut request, mut cx)
}

fn (mut editor Editor) event_colorize(force bool, mut cx EditorContext) {
	mut request := EventHostRequest{ operation: .colorize_brackets, flag: force }
	editor.event_request(mut request, mut cx)
}

fn (mut editor Editor) event_unfold_buffers(ids []u64, mut cx EditorContext) {
	editor.display.folded_buffers = editor.display.folded_buffers.filter(it !in ids)
	mut request := EventHostRequest{ operation: .unfold_buffers, ids: ids.clone() }
	editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) on_buffer_event(event EventBufferEvent, mut window EditorWindow, mut cx EditorContext) {
	match event.kind {
		.edited {
			editor.events.scrollbar_markers_dirty = true
			editor.events.active_indent_guides_dirty = true
			editor.fit_gutter_line_number_width(false, mut cx)
			editor.event_external(.refresh_active_diagnostics, 0, mut cx)
			editor.event_external(.refresh_code_actions, 0, mut cx)
			editor.event_external(.refresh_single_line_folds, 0, mut cx)
			editor.event_external(.highlight_matching_brackets, 0, mut cx)
			editor.refresh_outline_symbols_at_cursor(mut cx)
			editor.refresh_sticky_headers(editor.display.clone(), mut cx)
			if event.local && editor.state.active_edit_prediction {
				editor.event_external(.update_visible_prediction, 0, mut cx)
			}
			editor.event_external(.cleanup_review_comments, 0, mut cx)
			if event.buffer_id != 0 {
				if info := editor.event_buffer_info(event.buffer_id) {
					if info.file == none {
						editor.event_emit('title_changed', event.buffer_id, mut cx)
					}
				}
				if editor.project_id != none {
					editor.register_buffer(event.buffer_id, mut cx)
					editor.update_lsp_data(event.buffer_id, mut cx)
					editor.event_refresh_inlay('buffer_edited', event.buffer_id, mut cx)
				}
				editor.detect_buffer_language(event.buffer_id, mut cx)
			}
			editor.event_external(.inlay_visibility_changed, 0, mut cx)
			cx.emit(EditorEvent{ editor_id: editor.id, buffer_id: event.buffer_id, kind: 'buffer_edited', local: event.local, transaction_id: event.transaction_id })
			editor.event_emit('search_matches_invalidated', 0, mut cx)
			if project_id := editor.project_id {
				mut request := EventHostRequest{
					operation:  .telemetry_edit
					project_id: project_id
					properties: {
						'name':   'editor'
						'remote': cx.events_host.project_remote.str()
					}
				}
				editor.event_request(mut request, mut cx)
			}
		}
		.buffer_ranges_updated {
			editor.event_external(.refresh_jsx, event.buffer_id, mut cx)
			editor.events.hovered_link_symbol_range = none
			editor.refresh_document_highlights(mut cx)
			editor.remove_invalid_lsp_data([event.buffer_id], false, mut cx)
			if !event.has_diff && editor.project_id != none {
				editor.event_external(.update_uncommitted_diff, event.buffer_id, mut cx)
			}
			editor.register_visible_buffers(mut cx)
			editor.update_lsp_data(event.buffer_id, mut cx)
			editor.event_refresh_inlay('new_lines_shown', 0, mut cx)
			editor.event_external(.inlay_visibility_changed, 0, mut cx)
			editor.event_external(.refresh_runnables, 0, mut cx)
			editor.events.bracket_highlights = editor.events.bracket_highlights.filter(it.start.buffer_id != event.buffer_id)
			editor.event_colorize(false, mut cx)
			editor.refresh_selected_text_highlights(editor.display.clone(), true, mut window, mut cx)
			editor.event_external(.invalidate_semantic_buffer, event.buffer_id, mut cx)
			cx.emit(EditorEvent{
				editor_id: editor.id
				buffer_id: event.buffer_id
				kind:      'buffer_ranges_updated'
				ranges:    event.ranges.clone()
				payload:   {
					'path_key': event.path_key.clone()
				}
				path_key:  event.path_key.clone()
			})
		}
		.buffers_removed {
			editor.remove_invalid_lsp_data(event.buffer_ids, true, mut cx)
			for id in event.buffer_ids { editor.events.inlay_chunks.delete(id) }
			mut refresh := EventHostRequest{
				operation:  .refresh_inlay_hints
				ids:        event.buffer_ids.clone()
				properties: {
					'reason': 'buffers_removed'
				}
			}
			editor.event_request(mut refresh, mut cx)
			for id in event.buffer_ids {
				editor.events.jsx_tag_autoclose_enabled.delete(id)
				editor.event_unregister_buffer(id, mut cx)
				editor.events.runnables.delete(id)
				editor.event_external(.invalidate_semantic_buffer, id, mut cx)
				editor.events.document_symbols.delete(id)
				editor.events.document_links.delete(id)
			}
			editor.event_external(.invalidate_display_semantics, 0, mut cx)
			editor.event_external(.clear_lsp_folding, 0, mut cx)
			editor.event_unfold_buffers(event.buffer_ids, mut cx)
			editor.event_external(.inlay_visibility_changed, 0, mut cx)
			cx.emit(EditorEvent{ editor_id: editor.id, kind: 'buffers_removed', buffer_ids: event.buffer_ids.clone() })
		}
		.buffers_edited {
			editor.event_unfold_buffers(event.buffer_ids, mut cx)
			editor.event_external(.inlay_visibility_changed, 0, mut cx)
			cx.emit(EditorEvent{ editor_id: editor.id, kind: 'buffers_edited', buffer_ids: event.buffer_ids.clone() })
		}
		.reparsed {
			editor.event_external(.refresh_runnables, event.buffer_id, mut cx)
			editor.refresh_selected_text_highlights(editor.display.clone(), true, mut window, mut cx)
			editor.event_colorize(true, mut cx)
			if editor.event_buffer_info(event.buffer_id) != none {
				editor.event_external(.refresh_jsx, event.buffer_id, mut cx)
			}
			editor.event_emit('reparsed', event.buffer_id, mut cx)
		}
		.diff_hunks_toggled { editor.event_external(.refresh_runnables, 0, mut cx) }
		.language_changed {
			if !event.is_fresh_registration {
				editor.event_unregister_buffer(event.buffer_id, mut cx)
			}
			if editor.project_id != none {
				editor.register_buffer(event.buffer_id, mut cx)
				editor.event_external(.invalidate_semantic_buffer, event.buffer_id, mut cx)
				editor.update_lsp_data(event.buffer_id, mut cx)
				editor.event_refresh_inlay('server_removed', 0, mut cx)
				editor.refresh_document_highlights(mut cx)
			}
			if editor.event_buffer_info(event.buffer_id) != none {
				editor.event_external(.refresh_jsx, event.buffer_id, mut cx)
			}
			editor.event_emit('reparsed', event.buffer_id, mut cx)
			editor.event_external(.update_prediction_settings, 0, mut cx)
			cx.notify(editor.id)
		}
		.settings_changed {
			if editor.event_buffer_info(event.buffer_id) != none {
				editor.event_external(.refresh_jsx, event.buffer_id, mut cx)
			}
			settings := editor.fetch_applicable_language_settings()
			if settings != editor.events.applicable_language_settings {
				editor.events.applicable_language_settings = settings.clone()
				cx.notify(editor.id)
			}
		}
		.dirty_changed { editor.event_emit('dirty_changed', 0, mut cx) }
		.saved { editor.event_emit('saved', event.buffer_id, mut cx) }
		.file_handle_changed {
			if editor.event_buffer_info(event.buffer_id) != none {
				editor.event_external(.refresh_jsx, event.buffer_id, mut cx)
			}
			editor.event_emit('title_changed', 0, mut cx)
			editor.event_emit('file_handle_changed', event.buffer_id, mut cx)
		}
		.capability_changed {
			editor.event_emit('capability_changed', 0, mut cx)
			cx.notify(editor.id)
		}
		.reloaded, .buffer_diff_changed { editor.event_emit('title_changed', 0, mut cx) }
		.diagnostics_updated { editor.event_external(.refresh_diagnostics, 0, mut cx) }
		.other {}
	}
	_ = window
}

pub fn (mut editor Editor) on_display_map_changed(mut cx EditorContext) {
	editor.event_external(.inlay_visibility_changed, 0, mut cx)
	cx.notify(editor.id)
}

pub fn (editor &Editor) fetch_accent_data(cx &EditorContext) EventAccentData {
	if editor.mode.kind != .full { return EventAccentData{} }
	mut overrides := []string{}
	for value in cx.events_host.theme_accent_overrides[cx.theme.name] {
		if value.len > 0 { overrides << value.clone() }
	}
	for value in cx.events_host.accent_overrides { if value.len > 0 { overrides << value.clone() } }
	return EventAccentData{ colors: cx.events_host.accent_colors.clone(), overrides: overrides }
}

pub fn (editor &Editor) fetch_applicable_language_settings() map[string]LanguageSettings {
	mut result := map[string]LanguageSettings{}
	if editor.mode.kind != .full { return result }
	for id in editor.event_buffer_ids() {
		buffer := editor.event_buffer_info(id) or { continue }
		if buffer.language !in result { result[buffer.language] = buffer.settings.clone() }
	}
	return result
}

pub fn (mut editor Editor) settings_changed(mut window EditorWindow, mut cx EditorContext) {
	editor.event_external(.refresh_jsx, 0, mut cx)
	language_settings := editor.fetch_applicable_language_settings()
	language_changed := language_settings != editor.events.applicable_language_settings
	editor.events.applicable_language_settings = language_settings.clone()
	accents := editor.fetch_accent_data(cx)
	accents_changed := accents != editor.events.accent_data
	editor.events.accent_data = accents.clone()
	settings := cx.events_host.settings.clone()
	if editor.events.diagnostics_enabled {
		editor.state.diagnostics_max_severity = settings.diagnostics_max_severity.clone()
		editor.event_external(.refresh_diagnostics, 0, mut cx)
	}
	editor.event_external(.refresh_runnables, 0, mut cx)
	editor.event_external(.update_prediction_settings, 0, mut cx)
	mut prediction := EventHostRequest{
		operation:  .refresh_edit_prediction
		flag:       true
		properties: {
			'reason':   'settings_changed'
			'debounce': 'false'
		}
	}
	editor.event_request(mut prediction, mut cx)
	editor.events.inline_values_enabled = settings.inline_values_enabled
	editor.refresh_inline_values(mut cx)
	old_cursor := editor.state.cursor_shape
	old_breadcrumbs := editor.state.breadcrumbs_visibility.visible()
	editor.events.vertical_scroll_margin = settings.vertical_scroll_margin
	if editor.state.breadcrumbs_visibility.settings_visibility() != cx.settings.breadcrumbs {
		editor.state.breadcrumbs_visibility = BreadcrumbsVisibility.new_visibility(cx.settings.breadcrumbs)
	}
	editor.state.cursor_shape = settings.cursor_shape
	if old_cursor != editor.state.cursor_shape {
		editor.event_emit('cursor_shape_changed', 0, mut cx)
	}
	if old_breadcrumbs != editor.state.breadcrumbs_visibility.visible() {
		editor.event_emit('breadcrumbs_changed', 0, mut cx)
	}
	editor.state.buffer_serialization = if editor.should_serialize_buffer() {
		?StateSerialization(StateSerialization{ restore_unsaved_buffers: settings.restore_unsaved_buffers })
	} else {
		none
	}
	if editor.mode.kind == .full {
		if editor.state.show_inline_diagnostics != settings.inline_diagnostics {
			editor.state.show_inline_diagnostics = settings.inline_diagnostics
			editor.event_external(.refresh_inline_diagnostics, 0, mut cx)
		}
		if editor.state.git_blame_inline_enabled != settings.inline_blame {
			editor.state.git_blame_inline_enabled = settings.inline_blame
			editor.event_external(.toggle_git_blame, 0, mut cx)
		}
		if !editor.events.minimap_visibility.disabled() {
			if editor.events.minimap_visibility.settings_visibility() != cx.settings.minimap_enabled {
				editor.events.minimap_visibility = MinimapVisibility.for_mode(&editor.mode, cx)
				if cx.settings.minimap_enabled {
					editor.create_minimap(mut window, mut cx)
				} else {
					editor.events.minimap = none
				}
			} else if editor.events.minimap != none {
				editor.update_minimap_configuration(cx)
			}
		}
		if language_changed || accents_changed { editor.event_colorize(true, mut cx) }
		if language_changed {
			editor.events.disabled_lsp_folding_buffers.clear()
			editor.event_external(.clear_lsp_folding, 0, mut cx)
			editor.event_external(.refresh_document_symbols, 0, mut cx)
			editor.refresh_outline_symbols_at_cursor(mut cx)
		}
		if editor.events.colors_enabled && settings.color_mode_changed {
			if settings.color_inlays_to_remove.len > 0 || settings.color_inlays_to_insert.len > 0 {
				editor.event_splice_inlays(settings.color_inlays_to_remove, settings.color_inlays_to_insert, mut cx)
			}
			editor.event_external(.refresh_document_colors, 0, mut cx)
		}
		inline := editor.events.enable_code_lens && settings.code_lens_inline
		if inline != editor.events.code_lens_inline {
			editor.events.code_lens_inline = inline
			if inline {
				editor.event_external(.refresh_code_lens, 0, mut cx)
			} else {
				editor.event_external(.clear_code_lens, 0, mut cx)
			}
		}
		if settings.document_links != editor.events.document_links_enabled {
			editor.events.document_links_enabled = settings.document_links
			if settings.document_links {
				editor.event_external(.refresh_document_links, 0, mut cx)
			} else {
				editor.events.document_links.clear()
				editor.clear_lsp_data_tasks(.document_links, mut cx)
			}
		}
		editor.event_refresh_inlay('settings_change', editor.event_active_buffer_id(), mut cx)
		rules_changed := settings.semantic_token_rules != editor.events.semantic_token_rules
		editor.events.semantic_token_rules = settings.semantic_token_rules.clone()
		if language_changed || rules_changed {
			editor.event_external(.invalidate_semantic_all, 0, mut cx)
			editor.event_external(.refresh_semantic_tokens, 0, mut cx)
		}
	}
	cx.notify(editor.id)
	_ = window
}

pub fn (mut editor Editor) theme_changed(mut cx EditorContext) {
	if editor.mode.kind != .full { return }
	accents := editor.fetch_accent_data(cx)
	if accents != editor.events.accent_data {
		editor.events.accent_data = accents.clone()
		editor.event_colorize(true, mut cx)
	}
	editor.event_external(.invalidate_semantic_all, 0, mut cx)
	editor.event_external(.refresh_semantic_tokens, 0, mut cx)
	editor.refresh_outline_symbols_at_cursor(mut cx)
}

pub fn (mut editor Editor) set_searchable(searchable bool) { editor.state.searchable = searchable }

pub fn (editor &Editor) searchable() bool { return editor.state.searchable }
