// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub fn (mut editor Editor) read_metadata_from_db(item_id u64, workspace_id u64, mut cx EditorContext) {
	event_cancel(editor.events.metadata.task_id, mut cx)
	editor.events.metadata.generation++
	editor.events.metadata.workspace_id = workspace_id
	editor.events.metadata.item_id = item_id
	editor.events.metadata.path = none
	editor.events.metadata.needs_migration = false
	if !editor.buffer.singleton || editor.mode.kind == .minimap || cx.events_host.settings.restore_on_startup == 'empty_tab' {
		editor.events.metadata.stage = .complete
		editor.event_read_scroll(workspace_id, mut cx)
		return
	}
	if info := editor.event_buffer_info(editor.buffer.id) {
		if file := info.file {
			if cx.events_host.file_is_project[info.id] or { true } {
				editor.events.metadata.path = file.absolute_path.clone()
			}
		}
	}
	if path := event_metadata_path(&editor.events.metadata) {
		editor.events.metadata.stage = .file_folds
		mut request := EventHostRequest{
			operation:    .query_file_folds
			workspace_id: workspace_id
			generation:   editor.events.metadata.generation
			text:         path.clone()
		}
		editor.events.metadata.task_id = editor.event_request(mut request, mut cx)
	} else {
		editor.event_query_editor_folds(mut cx)
	}
}

fn (mut editor Editor) event_read_scroll(workspace_id u64, mut cx EditorContext) {
	mut request := EventHostRequest{ operation: .read_scroll_position, workspace_id: workspace_id, properties: {
		'item_id': editor.events.metadata.item_id.str()
	} }
	editor.event_request(mut request, mut cx)
}

fn (mut editor Editor) event_query_editor_folds(mut cx EditorContext) {
	editor.events.metadata.stage = .editor_folds
	mut request := EventHostRequest{
		operation:    .query_editor_folds
		properties:   {
			'item_id': editor.events.metadata.item_id.str()
		}
		workspace_id: editor.events.metadata.workspace_id
		generation:   editor.events.metadata.generation
	}
	editor.events.metadata.task_id = editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) complete_file_folds(generation u64, folds []StoredFold, failure ?string, mut cx EditorContext) {
	if generation != editor.events.metadata.generation || editor.events.metadata.stage != .file_folds {
		return
	}
	if message := failure { cx.errors << message.clone() }
	if failure == none && folds.len > 0 {
		editor.event_restore_metadata_folds(folds, false, mut cx)
	} else {
		editor.events.metadata.needs_migration = true
		editor.event_query_editor_folds(mut cx)
	}
}

pub fn (mut editor Editor) complete_editor_folds(generation u64, folds []StoredFold, failure ?string, mut cx EditorContext) {
	if generation != editor.events.metadata.generation || editor.events.metadata.stage != .editor_folds {
		return
	}
	if message := failure { cx.errors << message.clone() }
	values := if failure == none { folds.clone() } else { []StoredFold{} }
	editor.event_restore_metadata_folds(values, editor.events.metadata.needs_migration, mut cx)
}

fn (mut editor Editor) event_restore_metadata_folds(stored []StoredFold, needs_migration bool, mut cx EditorContext) {
	if stored.len > 0 {
		restored := restore_stored_folds(editor.buffer.text, stored, needs_migration)
		if restored.folds.len > 0 {
			mut ranges := []AnchorRange{cap: restored.folds.len}
			for fold in restored.folds {
				ranges << AnchorRange{ start: editor.buffer.anchor_before(fold.start), end: editor.buffer.anchor_after(fold.end) }
			}
			editor.display.folded_ranges << ranges
			mut request := EventHostRequest{ operation: .apply_folds, ranges: ranges.clone(), flag: false }
			editor.event_request(mut request, mut cx)
		}
		if needs_migration && restored.folds.len > 0 {
			if path := event_metadata_path(&editor.events.metadata) {
				mut request := EventHostRequest{
					operation:    .save_file_folds
					workspace_id: editor.events.metadata.workspace_id
					text:         path.clone()
					folds:        restored.migration.clone()
				}
				editor.event_request(mut request, mut cx)
			}
		}
	}
	editor.events.metadata.stage = .selections
	mut request := EventHostRequest{
		operation:    .query_editor_selections
		properties:   {
			'item_id': editor.events.metadata.item_id.str()
		}
		workspace_id: editor.events.metadata.workspace_id
		generation:   editor.events.metadata.generation
	}
	editor.events.metadata.task_id = editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) complete_metadata_selections(generation u64, selections []EventStoredSelection, failure ?string, mut cx EditorContext) {
	if generation != editor.events.metadata.generation || editor.events.metadata.stage != .selections {
		return
	}
	if message := failure { cx.errors << message.clone() }
	if failure == none && selections.len > 0 {
		editor.selection_history.mode = .skipping
		mut restored := []AnchorRange{cap: selections.len}
		for selection in selections {
			restored << AnchorRange{
				start: editor.buffer.anchor_before(editor.buffer.clip_offset(selection.start, .left))
				end:   editor.buffer.anchor_after(editor.buffer.clip_offset(selection.end, .right))
			}
		}
		editor.state_select_ranges(restored, mut cx)
		editor.selection_history.mode = .normal
	}
	editor.events.metadata.stage = .complete
	editor.event_read_scroll(editor.events.metadata.workspace_id, mut cx)
}

pub fn (editor &Editor) lsp_data_enabled() bool {
	return editor.events.enable_lsp_data && editor.mode.kind == .full
}

pub fn (mut editor Editor) update_lsp_data(for_buffer ?u64, mut cx EditorContext) {
	if !editor.lsp_data_enabled() { return }
	buffer_id := for_buffer or { 0 }
	if for_buffer != none { editor.event_external(.pull_diagnostics, buffer_id, mut cx) }
	editor.event_external(.refresh_semantic_tokens, buffer_id, mut cx)
	editor.event_external(.refresh_document_colors, buffer_id, mut cx)
	editor.event_external(.refresh_document_links, buffer_id, mut cx)
	editor.event_external(.refresh_folding_ranges, buffer_id, mut cx)
	editor.event_external(.refresh_code_lens, buffer_id, mut cx)
	editor.event_external(.refresh_document_symbols, buffer_id, mut cx)
}

fn (editor &Editor) event_is_lsp_relevant(buffer_id u64, cx &EditorContext) bool {
	return editor.project_id != none && (cx.events_host.lsp_relevant_buffers[buffer_id] or { false })
}

pub fn (editor &Editor) lsp_data_buffers(for_buffer ?u64, cx &EditorContext) []u64 {
	mut candidates := []u64{}
	for id in cx.events_host.visible_buffer_ids {
		info := editor.event_buffer_info(id) or { continue }
		if editor.event_is_lsp_relevant(info.id, cx) { candidates << id }
	}
	if id := for_buffer {
		if editor.event_buffer_info(id) != none { candidates << id }
	}
	mut result := []u64{}
	for id in candidates {
		if requested := for_buffer {
			if id != requested { continue }
		}
		if id in editor.events.registered_buffers && id !in result { result << id }
	}
	return result
}

pub fn (editor &Editor) is_buffer_visible(buffer_id u64, cx &EditorContext) bool {
	return editor.buffer.singleton || buffer_id in cx.events_host.visible_buffer_ids
}

pub fn (mut editor Editor) spawn_lsp_data_tasks(kind EventLspDataKind, for_buffer ?u64, buffers []u64,
	spawn_task fn (u64, mut EditorContext) u64, mut cx EditorContext) {
	editor.events.lsp_generation++
	generation := editor.events.lsp_generation
	key := kind.str()
	if requested := for_buffer {
		if mut tasks := editor.events.lsp_tasks[requested] {
			if old := tasks.tasks[key] { event_cancel(old.id, mut cx) }
			tasks.tasks.delete(key)
			editor.events.lsp_tasks[requested] = tasks
		}
		if task := editor.events.lsp_offscreen_tasks[key] {
			if task.buffer_id == requested {
				event_cancel(task.task.id, mut cx)
				editor.events.lsp_offscreen_tasks.delete(key)
			}
		}
		visible := editor.is_buffer_visible(requested, cx)
		for buffer_id in buffers {
			task := EventLspTask{ id: spawn_task(buffer_id, mut cx), generation: generation }
			if visible {
				editor.insert_lsp_data_task(requested, kind, task, mut cx)
			} else {
				if old := editor.events.lsp_offscreen_tasks[key] {
					event_cancel(old.task.id, mut cx)
				}
				editor.events.lsp_offscreen_tasks[key] = EventOffscreenTask{ buffer_id: requested, task: task }
			}
		}
	} else {
		editor.clear_lsp_data_tasks(kind, mut cx)
		for buffer_id in buffers {
			task := EventLspTask{ id: spawn_task(buffer_id, mut cx), generation: generation }
			editor.insert_lsp_data_task(buffer_id, kind, task, mut cx)
		}
	}
}

pub fn (mut editor Editor) insert_lsp_data_task(buffer_id u64, kind EventLspDataKind, task EventLspTask, mut cx EditorContext) {
	mut tasks := (editor.events.lsp_tasks[buffer_id] or { EventLspTaskSet{} }).clone()
	if old := tasks.tasks[kind.str()] { event_cancel(old.id, mut cx) }
	tasks.tasks[kind.str()] = task
	editor.events.lsp_tasks[buffer_id] = tasks
}

pub fn (mut editor Editor) clear_lsp_data_tasks(kind EventLspDataKind, mut cx EditorContext) {
	key := kind.str()
	for buffer_id in editor.events.lsp_tasks.keys() {
		mut tasks := editor.events.lsp_tasks[buffer_id].clone()
		if old := tasks.tasks[key] { event_cancel(old.id, mut cx) }
		tasks.tasks.delete(key)
		editor.events.lsp_tasks[buffer_id] = tasks
	}
	if old := editor.events.lsp_offscreen_tasks[key] { event_cancel(old.task.id, mut cx) }
	editor.events.lsp_offscreen_tasks.delete(key)
}

// Adapter completions must check the exact generation and task identity before
// installing LSP results. A stale response cannot resurrect an overwritten task.
pub fn (editor &Editor) accepts_lsp_completion(buffer_id u64, kind EventLspDataKind, task EventLspTask) bool {
	if tasks := editor.events.lsp_tasks[buffer_id] {
		if current := tasks.tasks[kind.str()] {
			if current == task { return true }
		}
	}
	if current := editor.events.lsp_offscreen_tasks[kind.str()] {
		return current.buffer_id == buffer_id && current.task == task
	}
	return false
}

pub fn (mut editor Editor) remove_invalid_lsp_data(buffer_ids []u64, buffers_removed bool, mut cx EditorContext) {
	for buffer_id in buffer_ids {
		if editor.event_buffer_info(buffer_id) != none { continue }
		if tasks := editor.events.lsp_tasks[buffer_id] {
			for _, task in tasks.tasks { event_cancel(task.id, mut cx) }
		}
		editor.events.lsp_tasks.delete(buffer_id)
		for key in editor.events.lsp_offscreen_tasks.keys() {
			if editor.events.lsp_offscreen_tasks[key].buffer_id == buffer_id {
				event_cancel(editor.events.lsp_offscreen_tasks[key].task.id, mut cx)
				editor.events.lsp_offscreen_tasks.delete(key)
			}
		}
	}
	for operation in [EventExternalOperation.clear_code_lens, .clear_inline_diagnostics,
		.clear_document_colors] {
		mut request := EventHostRequest{
			operation:  operation
			ids:        buffer_ids.clone()
			flag:       buffers_removed
			properties: {
				'remove_invalid_only': 'true'
			}
		}
		editor.event_request(mut request, mut cx)
	}
}

pub fn editor_is_eligible_for_language_detection(buffer &BufferInfo, cx &EditorContext) bool {
	return buffer.file == none && buffer.content_language_detection_enabled && buffer.text.len >= min_language_detection_len
}

pub fn (mut editor Editor) detect_buffer_language(buffer_id u64, mut cx EditorContext) {
	event_cancel(editor.events.language_detection.task_id, mut cx)
	editor.events.language_detection.generation++
	editor.events.language_detection.task_id = 0
	editor.events.language_detection.active = false
	if !cx.events_host.settings.language_detection_enabled { return }
	buffer := editor.event_buffer_info(buffer_id) or { return }
	if !editor_is_eligible_for_language_detection(buffer, cx) { return }
	editor.events.language_detection.buffer_id = buffer_id
	editor.events.language_detection.active = true
	editor.events.language_detection.waiting_for_timer = true
	mut request := EventHostRequest{
		operation:  .language_detection_timer
		buffer_id:  buffer_id
		generation: editor.events.language_detection.generation
		delay_ms:   language_detection_debounce_timeout_ms
	}
	editor.events.language_detection.task_id = editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) complete_language_detection_timer(generation u64, mut cx EditorContext) {
	if !editor.events.language_detection.active || !editor.events.language_detection.waiting_for_timer || generation != editor.events.language_detection.generation {
		return
	}
	editor.events.language_detection.waiting_for_timer = false
	if !cx.events_host.settings.language_detection_enabled || !cx.events_host.language_registry_available {
		editor.events.language_detection.active = false
		return
	}
	buffer_id := editor.events.language_detection.buffer_id
	buffer := editor.event_buffer_info(buffer_id) or {
		editor.events.language_detection.active = false
		return
	}
	if !editor_is_eligible_for_language_detection(buffer, cx) {
		editor.events.language_detection.active = false
		return
	}
	editor.events.language_detection.version = buffer.version
	mut request := EventHostRequest{
		operation:  .detect_language
		buffer_id:  buffer_id
		generation: generation
		text:       buffer.text.clone()
		properties: {
			'version': buffer.version.str()
		}
	}
	editor.events.language_detection.task_id = editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) complete_language_detection(generation u64, language ?string, mut cx EditorContext) {
	if !editor.events.language_detection.active || editor.events.language_detection.waiting_for_timer || generation != editor.events.language_detection.generation {
		return
	}
	editor.events.language_detection.active = false
	name := language or { return }
	buffer_id := editor.events.language_detection.buffer_id
	buffer := editor.event_buffer_info(buffer_id) or { return }
	if buffer.version != editor.events.language_detection.version || !editor_is_eligible_for_language_detection(buffer, cx) {
		return
	}
	if buffer_id in editor.buffer.buffers {
		editor.buffer.buffers[buffer_id].language = name.clone()
	}
	if editor.buffer.singleton && editor.buffer.id == buffer_id {
		editor.buffer.language = name.clone()
	}
	editor.display.buffer = editor.buffer.clone()
}

pub fn (mut editor Editor) register_visible_buffers(mut cx EditorContext) {
	if !editor.lsp_data_enabled() { return }
	for id in cx.events_host.visible_buffer_ids.clone() {
		info := editor.event_buffer_info(id) or { continue }
		if editor.event_is_lsp_relevant(info.id, cx) { editor.register_buffer(id, mut cx) }
	}
}

pub fn (mut editor Editor) register_buffer(buffer_id u64, mut cx EditorContext) {
	if !editor.lsp_data_enabled() || buffer_id in editor.events.registered_buffers { return }
	project_id := editor.project_id or { return }
	if editor.event_buffer_info(buffer_id) == none {
		editor.events.registered_buffers.delete(buffer_id)
		return
	}
	mut request := EventHostRequest{ operation: .register_language_servers, buffer_id: buffer_id, project_id: project_id }
	handle := editor.event_request(mut request, mut cx)
	editor.events.registered_buffers[buffer_id] = handle
}

pub fn (mut editor Editor) complete_buffer_registration(buffer_id u64, request_id u64, handle_id u64) {
	if (editor.events.registered_buffers[buffer_id] or { 0 }) == request_id {
		editor.events.registered_buffers[buffer_id] = handle_id
	}
}

fn (mut editor Editor) event_unregister_buffer(buffer_id u64, mut cx EditorContext) {
	if handle := editor.events.registered_buffers[buffer_id] {
		mut request := EventHostRequest{ operation: .release_language_registration, buffer_id: buffer_id, ids: [handle] }
		editor.event_request(mut request, mut cx)
	}
	editor.events.registered_buffers.delete(buffer_id)
}

pub fn (mut editor Editor) disable_lsp_data() { editor.events.enable_lsp_data = false }

pub fn (mut editor Editor) disable_runnables() { editor.events.enable_runnables = false }

pub fn (mut editor Editor) disable_code_lens(mut cx EditorContext) {
	editor.events.enable_code_lens = false
	editor.events.code_lens_inline = false
	editor.event_external(.clear_code_lens, 0, mut cx)
}

pub fn (mut editor Editor) disable_mouse_wheel_zoom() {
	editor.events.enable_mouse_wheel_zoom = false
}

pub fn (mut editor Editor) update_data_on_scroll(debounce bool, mut cx EditorContext) {
	event_cancel(editor.events.post_scroll_refresh.task_id, mut cx)
	editor.events.post_scroll_refresh.generation++
	editor.events.post_scroll_refresh.task_id = 0
	editor.events.post_scroll_refresh.active = debounce
	if debounce {
		mut request := EventHostRequest{ operation: .scroll_timer, generation: editor.events.post_scroll_refresh.generation, delay_ms: 50 }
		editor.events.post_scroll_refresh.task_id = editor.event_request(mut request, mut cx)
	} else {
		editor.do_update_data_on_scroll(mut cx)
	}
}

pub fn (mut editor Editor) complete_scroll_timer(generation u64, mut cx EditorContext) {
	if !editor.events.post_scroll_refresh.active || generation != editor.events.post_scroll_refresh.generation {
		return
	}
	editor.events.post_scroll_refresh.active = false
	editor.do_update_data_on_scroll(mut cx)
}

pub fn (mut editor Editor) do_update_data_on_scroll(mut cx EditorContext) {
	editor.register_visible_buffers(mut cx)
	editor.event_colorize(false, mut cx)
	editor.event_refresh_inlay('new_lines_shown', 0, mut cx)
	editor.event_external(.resolve_visible_code_lens, 0, mut cx)
	if !editor.buffer.singleton || editor.events.needs_initial_lsp_refresh {
		editor.events.needs_initial_lsp_refresh = false
		editor.update_lsp_data(none, mut cx)
		editor.event_external(.refresh_runnables, 0, mut cx)
	}
}

pub fn (editor &Editor) cursor_top_offset() ?f64 {
	if editor.scroll.visible_line_count <= 0 { return none }
	selection := editor.event_latest_selection() or { return none }
	row := editor.event_point(selection.head()).row
	offset := f64(row) - editor.scroll.y
	if offset < 0 || offset >= editor.scroll.visible_line_count { return none }
	return offset
}

fn event_metadata_path(metadata &EventMetadataState) ?string {
	if path := metadata.path { return path.clone() }
	return none
}

// The detached migration task logs its database failure without changing editor state.
pub fn complete_fold_migration(failure ?string, mut cx EditorContext) {
	if message := failure { cx.errors << message.clone() }
}
