// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

pub fn to_db(mode MarkdownPreviewMode) i64 { return if mode == .follow { i64(1) } else { i64(0) } }

pub fn from_db(value i64) MarkdownPreviewMode {
	return if value == 1 { .follow } else { .independent }
}

pub fn new_preview(resources CreateResources, mode MarkdownPreviewMode, editor EditorSnapshot,
	workspace WeakHandle, settings Settings, host Host) MarkdownPreviewView {
	$if !ownership ? {
		$compile_error('markdownpreview requires V -ownership')
	}
	mut view := MarkdownPreviewView{
		identity:              resources.identity.clone()
		focus:                 resources.focus.clone()
		markdown:              resources.markdown.clone()
		image_cache:           resources.image_cache.clone()
		markdown_subscription: resources.markdown_subscription.clone()
		workspace:             workspace
		mode:                  mode
		settings:              settings
		host:                  host
	}
	emit(mut view, Effect{ kind: .observe_markdown, target: view.markdown.id, owners: [view.markdown.clone()], weak_owners: [view.identity.downgrade()] })
	set_editor(mut view, editor)
	if view.workspace.is_alive() {
		// Independent previews rebind only on ItemAdded/ItemRemoved. Ordinary
		// workspace notifications also run on cursor motion and are too frequent.
		kind := if mode == .follow {
			EffectKind.observe_workspace
		} else {
			EffectKind.subscribe_workspace
		}
		emit(mut view, Effect{
			kind:        kind
			target:      view.workspace.id
			weak_owners: [
				view.workspace.clone(),
				view.identity.downgrade(),
			]
		})
	} else if mode == .follow {
		view.errors << 'Failed to listen to workspace updates'
	}
	return view
}

pub fn is_previewing(view &MarkdownPreviewView, buffer_id u64) bool {
	return view.active_editor.len == 1 && view.active_editor[0].singleton && view.active_editor[0].buffer.id == buffer_id
}

pub fn is_markdown_file(editor &EditorSnapshot) bool {
	return editor.singleton && editor.language_name == 'Markdown'
}

pub fn is_markdown_editor(workspace &WorkspaceState, editor &EditorSnapshot) bool {
	if !editor.singleton { return false }
	if editor.language_name.len > 0 { return editor.language_name == 'Markdown' }
	if !editor.file_exists { return false }
	markdown_id := workspace.project.markdown_language_id or { return false }
	language_id := editor.language_for_file or { return false }
	return language_id == markdown_id
}

pub fn is_markdown_path(path &string, project &ProjectSnapshot, host &Host) bool {
	markdown_id := project.markdown_language_id or { return false }
	language_id := host.language_for_path(path) or { return false }
	return language_id == markdown_id
}

pub fn set_editor(mut view MarkdownPreviewView, editor EditorSnapshot) {
	if view.active_editor.len == 1 && view.active_editor[0].handle.id == editor.handle.id { return }
	had_active := view.active_editor.len != 0
	weak_view := view.identity.downgrade()
	view.editor_subscriptions.clear()
	if subscription := view.host.subscribe_editor(&editor.handle, &weak_view) {
		view.editor_subscriptions << subscription
	} else {
		view.errors << err.msg()
	}
	view.base_directory = get_folder_for_active_editor(&editor)
	view.has_hovered_url = false
	view.hovered_url = ''
	view.active_editor.clear()
	view.active_editor << editor
	receivers := update_markdown_from_active_editor(mut view, false, true)
	_ = receivers.len
	if had_active {
		emit(mut view, Effect{ kind: .source_editor_changed, target: view.identity.id })
	}
}

pub fn attach_editor_subscription(mut view MarkdownPreviewView, editor_id u64, subscription NativeHandle) bool {
	if view.active_editor.len != 1 || view.active_editor[0].handle.id != editor_id { return false }
	view.editor_subscriptions << subscription
	return true
}

pub fn workspace_updated(mut view MarkdownPreviewView, active_item_id u64, editor EditorInput) {
	// Consume the source Option<Entity<Editor>> through an explicit owner.
	// Pop transfers its payload and leaves cleanup to the owning container.
	mut candidates := editor
	assert candidates.items.len <= 1
	if candidates.items.len == 0 { return }
	candidate := candidates.items.pop()
	if active_item_id == view.identity.id || !is_markdown_file(&candidate) { return }
	set_editor(mut view, candidate)
}

pub fn find_canonical_editor(view &MarkdownPreviewView, workspace &WorkspaceState) []EditorSnapshot {
	if view.active_editor.len != 1 || !view.active_editor[0].singleton { return []EditorSnapshot{} }
	buffer_id := view.active_editor[0].buffer.id
	current_id := view.active_editor[0].handle.id
	mut fallback := -1
	for i in 0 .. workspace.editors.len {
		if !workspace.editors[i].singleton || workspace.editors[i].buffer.id != buffer_id {
			continue
		}
		if workspace.editors[i].handle.id == current_id { return [view.active_editor[0].clone()] }
		if fallback == -1 { fallback = i }
	}
	if fallback >= 0 { return [workspace.editors[fallback].clone()] }
	return []EditorSnapshot{}
}

pub fn on_workspace_event(mut view MarkdownPreviewView, workspace &WorkspaceState, event WorkspaceEvent) {
	if event !in [.item_added, .item_removed] { return }
	mut candidates := find_canonical_editor(&view, workspace)
	if candidates.len == 0 { return }
	candidate := candidates.pop()
	if view.active_editor.len == 0 || view.active_editor[0].handle.id != candidate.handle.id {
		set_editor(mut view, candidate)
	}
}

pub fn on_editor_event(mut view MarkdownPreviewView, editor EditorSnapshot, event EditorEvent, preview_focused bool) {
	if view.active_editor.len != 1 || view.active_editor[0].handle.id != editor.handle.id { return }
	view.active_editor[0] = editor.clone()
	match event {
		.edited, .buffer_edited, .dirty_changed, .buffers_edited {
			receivers := update_markdown_from_active_editor(mut view, true, false)
			_ = receivers.len
		}
		.file_handle_changed {
			view.base_directory = get_folder_for_active_editor(&editor)
			receivers := update_markdown_from_active_editor(mut view, false, false)
			_ = receivers.len
			emit(mut view, Effect{ kind: .source_file_handle_changed, target: view.identity.id })
		}
		.selections_changed {
			if offset := selected_source_index(&editor) {
				sync_preview_to_source_index(mut view, offset, editor.focused || preview_focused)
				notify(mut view)
			}
		}
		.other {}
	}
}

pub fn update_markdown_from_active_editor(mut view MarkdownPreviewView, wait_for_debounce bool, reveal bool) []CompletionReceiver {
	if view.active_editor.len == 0 { return []CompletionReceiver{} }
	// A queued debounce reads the latest source when it fires; further edits
	// do not postpone it. A high-priority update replaces the pending task.
	if wait_for_debounce && view.pending_update.len > 0 { return []CompletionReceiver{} }
	editor := view.active_editor[0].handle.clone()
	return [schedule_markdown_update(mut view, wait_for_debounce, reveal, editor)]
}

pub fn schedule_markdown_update(mut view MarkdownPreviewView, wait_for_debounce bool, reveal bool, editor NativeHandle) CompletionReceiver {
	if view.pending_update.len > 0 {
		view.pending_update[0].signal.cancel()
		emit(mut view, Effect{ kind: .cancel_update, target: view.identity.id, index: int(view.pending_update[0].id) })
		view.pending_update.clear()
	}
	id := view.next_request_id
	view.next_request_id++
	sender, receiver := completion_pair()
	view.pending_update << PendingUpdate{ id: id, editor: editor.clone(), reveal: reveal, signal: sender }
	view.requests << Request{
		id:        id
		kind:      .markdown_update
		view:      [view.identity.downgrade()]
		owners:    [editor]
		editor_id: view.pending_update[0].editor.id
		delay_ms:  if wait_for_debounce {
			reparse_debounce_ms
		} else {
			0
		}
		reveal:    reveal
	}
	return receiver
}

// The scheduler supplies the editor snapshot after the 200 ms timer, exactly
// where the Rust future reads its buffer. Stale completions cannot clear a
// replacement task or install text from a previously followed editor.
pub fn complete_markdown_update(mut view MarkdownPreviewView, request_id u64, editor &EditorSnapshot, parser_started bool) bool {
	if view.pending_update.len != 1 || view.pending_update[0].id != request_id { return false }
	mut pending := view.pending_update.pop()
	if view.active_editor.len == 1 && view.active_editor[0].handle.id == editor.handle.id && pending.editor.id == editor.handle.id && editor.singleton {
		if offset := selected_source_index(editor) {
			view.has_hovered_url = false
			view.hovered_url = ''
			view.parsed.source = editor.text.clone()
			view.parsed.is_parsing = parser_started
			view.markdown_parse_pending = parser_started
			emit(mut view, Effect{ kind: .reset_markdown, target: view.markdown.id, text: editor.text.clone(), owners: [view.markdown.clone()] })
			sync_preview_to_source_index(mut view, offset, pending.reveal)
			emit(mut view, Effect{ kind: .matches_invalidated, target: view.identity.id })
		}
	}
	pending.signal.complete()
	notify(mut view)
	return true
}

pub fn fail_markdown_update(mut view MarkdownPreviewView, request_id u64, message &string) {
	if view.pending_update.len == 0 || view.pending_update[0].id != request_id { return }
	view.pending_update[0].signal.cancel()
	view.pending_update.clear()
	view.errors << message.clone()
}

pub fn markdown_observed(mut view MarkdownPreviewView, snapshot MarkdownSnapshot) {
	view.parsed = snapshot
	sync_active_root_block(mut view)
	if view.markdown_parse_pending && !view.parsed.is_parsing {
		emit(mut view, Effect{ kind: .matches_invalidated, target: view.identity.id })
	}
	view.markdown_parse_pending = view.parsed.is_parsing
}

pub fn selected_source_index(editor &EditorSnapshot) ?int {
	if !editor.singleton { return none }
	index := editor.selection_start or { return none }
	buffer_id := editor.selection_buffer_id or { return none }
	if buffer_id != editor.buffer_remote_id { return none }
	return index
}

pub fn sync_preview_to_source_index(mut view MarkdownPreviewView, index int, reveal bool) {
	view.active_source_index = index
	sync_active_root_block(mut view)
	if reveal {
		emit(mut view, Effect{ kind: .autoscroll, target: view.markdown.id, index: index, owners: [view.markdown.clone()] })
	}
}

pub fn sync_active_root_block(mut view MarkdownPreviewView) {
	emit(mut view, Effect{ kind: .active_root, target: view.markdown.id, active_index: view.active_source_index, owners: [view.markdown.clone()] })
}

pub fn navigate_to_link_target(mut view MarkdownPreviewView, target &LinkTarget) {
	match target.kind {
		.none {}
		.heading {
			emit(mut view, Effect{ kind: .heading_when_parsed, target: view.markdown.id, text: target.slug.clone(), owners: [view.markdown.clone()] })
		}
		.position {
			if view.active_editor.len != 1 || !view.active_editor[0].singleton { return }
			offset := view.host.source_index_from_position(&view.active_editor[0], target.row, target.column) or {
				view.errors << err.msg()
				return
			}
			change_selection_to_source_index(mut view, offset, false)
			sync_preview_to_source_index(mut view, offset, true)
		}
	}
}

pub fn change_selection_to_source_index(mut view MarkdownPreviewView, index int, move_focus bool) {
	if view.active_editor.len == 0 { return }
	emit(mut view, Effect{ kind: .select_source, target: view.active_editor[0].handle.id, index: index, ranges: [SourceRange{ start: index, end: index }], text: 'center', owners: [view.active_editor[0].handle.clone()] })
	if move_focus {
		emit(mut view, Effect{ kind: .focus_editor, target: view.active_editor[0].handle.id, owners: [view.active_editor[0].handle.clone()] })
	}
}

pub fn get_folder_for_active_editor(editor &EditorSnapshot) string {
	if !editor.file_exists { return '' }
	path := if editor.absolute_path.len > 0 {
		editor.absolute_path.clone()
	} else {
		editor.local_path.clone()
	}
	return parent_path(&path, editor.local_path_style)
}

pub fn project_path_for_active_editor(editor &EditorSnapshot) []ProjectPath {
	if !editor.file_exists { return []ProjectPath{} }
	return editor.file_path.clone()
}
