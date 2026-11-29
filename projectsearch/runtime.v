// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

pub fn (mut cx SearchContext) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (cx &SearchContext) model(id u64) ?ModelState {
	if value := cx.models[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) view(id u64) ?ViewState {
	if value := cx.views[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) bar(id u64) ?BarState {
	if value := cx.bars[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) editor(id u64) ?EditorState {
	if value := cx.editors[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) project(id u64) ?ProjectState {
	if value := cx.projects[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) workspace(id u64) ?WorkspaceState {
	if value := cx.workspaces[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) buffer(id u64) ?BufferState {
	if value := cx.buffers[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) stream(id u64) ?StreamTask {
	if value := cx.streams[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) operation(id u64) ?SearchOperation {
	if value := cx.operations[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) reply(id u64) ?NativeReply {
	if value := cx.replies[id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) settings_for(project_id u64) ?ProjectSearchSettings {
	if value := cx.active_settings[project_id] { return value.clone() }
	return none
}

pub fn (cx &SearchContext) ref_count(id u64) int {
	return cx.strong_refs[id] or { 0 }
}

pub fn (cx &SearchContext) alive(id u64) bool { return cx.ref_count(id) > 0 }

pub fn (mut cx SearchContext) retain(id u64) bool {
	count := cx.ref_count(id)
	if count == 0 { return false }
	cx.strong_refs[id] = count + 1
	return true
}

// Explicit leases replace Entity::clone/drop. Subscriptions and task targets
// are weak. Native requests retain only the entities captured strongly in Rust.
pub fn (mut cx SearchContext) release(id u64) {
	count := cx.ref_count(id)
	if count == 0 { return }
	if count > 1 {
		cx.strong_refs[id] = count - 1
		return
	}
	cx.strong_refs.delete(id)
	if state := cx.view(id) {
		cx.views.delete(id)
		for subscription in state.subscriptions { cx.subscriptions.delete(subscription) }
		cx.release(state.model_id)
		for editor in [state.query_editor, state.replacement_editor, state.results_editor,
			state.include_editor, state.exclude_editor] {
			cx.release(editor)
		}
		for operation_id in cx.operations.keys() {
			operation := cx.operation(operation_id) or { continue }
			if operation.weak_view == id { cx.cancel_operation(operation_id) }
		}
	} else if state := cx.model(id) {
		cx.models.delete(id)
		if task := state.pending_search {
			if stream := cx.stream(task) {
				if stream.weak_model == id { cx.cancel_stream(stream.id) }
			}
		}
		for subscription in state.subscriptions { cx.subscriptions.delete(subscription) }
		cx.release(state.project_id)
		for buffer in state.query_buffer_ids() { cx.release(buffer) }
		cx.release(state.excerpts.id)
	} else if state := cx.editor(id) {
		cx.editors.delete(id)
		cx.release(state.project_id)
		cx.release(state.multibuffer_id)
		if buffer := state.singleton_buffer_id { cx.release(buffer) }
	} else if state := cx.bar(id) {
		cx.bars.delete(id)
		if subscription := state.subscription { cx.subscriptions.delete(subscription) }
		if view := state.active_project_search { cx.release(view) }
	} else if state := cx.workspace(id) {
		cx.workspaces.delete(id)
		cx.release(state.project_id)
		for item in state.items {
			if view := item.view_id { cx.release(view) }
			if editor := item.editor_id { cx.release(editor) }
		}
		if bar := state.bar_id { cx.release(bar) }
	} else {
		buffers := cx.buffers_for_excerpts(id)
		cx.excerpt_buffers.delete(id)
		for buffer in buffers { cx.release(buffer) }
		cx.projects.delete(id)
		cx.buffers.delete(id)
		cx.active_settings.delete(id)
	}
	cx.emit(NativeEffect{ kind: 'entity.release', entity_id: id })
}

fn (cx &SearchContext) buffers_for_excerpts(id u64) []u64 {
	if buffers := cx.excerpt_buffers[id] { return buffers.clone() }
	return []u64{}
}

fn (mut cx SearchContext) record_excerpt_leases(excerpts &MultiBufferState) {
	cx.excerpt_buffers[excerpts.id] = excerpts.paths.map(it.buffer_id)
}

pub fn (mut cx SearchContext) add_project(input ProjectState) u64 {
	mut value := input.clone()
	value.id = cx.allocate_id()
	id := value.id
	cx.strong_refs[id] = 1
	cx.projects[id] = value
	return id
}

pub fn (mut cx SearchContext) add_workspace(project_id u64) !u64 {
	if !cx.retain(project_id) { return error('Project has been released') }
	id := cx.allocate_id()
	cx.strong_refs[id] = 1
	cx.workspaces[id] = WorkspaceState{ id: id, project_id: project_id }
	if cx.initialized { cx.register_workspace(id) }
	return id
}

pub fn (mut cx SearchContext) add_buffer(input BufferState) u64 {
	mut value := input.clone()
	value.id = cx.allocate_id()
	if value.remote_id == 0 { value.remote_id = value.id }
	id := value.id
	cx.strong_refs[id] = 1
	cx.buffers[id] = value
	return id
}

pub fn (mut cx SearchContext) update_buffer(input BufferState) ! {
	if !cx.alive(input.id) { return error('Buffer has been released') }
	cx.buffers[input.id] = input.clone()
}

pub fn (mut cx SearchContext) add_editor(input EditorState) u64 {
	mut value := input.clone()
	cx.retain(value.project_id)
	cx.retain(value.multibuffer_id)
	if buffer := value.singleton_buffer_id { cx.retain(buffer) }
	value.id = cx.allocate_id()
	id := value.id
	cx.strong_refs[id] = 1
	cx.editors[id] = value
	return id
}

pub fn (mut cx SearchContext) subscribe(kind SubscriptionKind, source_id u64, weak_target u64) u64 {
	id := cx.allocate_id()
	cx.subscriptions[id] = Subscription{
		id:          id
		kind:        kind
		source_id:   source_id
		weak_target: weak_target
	}
	return id
}

pub fn (mut cx SearchContext) notify_model(id u64) {
	cx.notifications << id
	if id !in cx.model_notifications { cx.model_notifications << id }
}

pub fn (mut cx SearchContext) notify_view(id u64) {
	cx.notifications << id
	if id !in cx.view_notifications { cx.view_notifications << id }
}

pub fn (mut cx SearchContext) notify(id u64) { cx.notifications << id }

pub fn (mut cx SearchContext) emit(effect NativeEffect) { cx.effects << effect }

pub fn (mut cx SearchContext) emit_view(view_id u64, kind ViewEventKind, event EditorEventKind) {
	cx.events << ViewEvent{ view_id: view_id, kind: kind, editor_event: event }
}

pub fn (mut cx SearchContext) stop_propagation() {
	cx.stopped = true
	cx.propagated = false
}

pub fn (mut cx SearchContext) propagate() {
	cx.propagated = true
	cx.stopped = false
}

pub fn (mut cx SearchContext) request(input NativeRequest) u64 {
	id := if input.id == 0 { cx.allocate_id() } else { input.id }
	for entity in input.retained { cx.retain(entity) }
	cx.request_retained[id] = input.retained.clone()
	mut request := input.clone()
	request.id = id
	cx.requests << request
	cx.request_live[id] = true
	return id
}

fn (cx &SearchContext) request_is_live(id u64) bool {
	return cx.request_live[id] or { false }
}

pub fn (mut cx SearchContext) complete_request(id u64, response NativeReply) ! {
	if !cx.request_is_live(id) || id in cx.replies {
		return error('Unknown, cancelled, or already completed native request')
	}
	cx.replies[id] = response
}

fn (mut cx SearchContext) finish_request(id u64) {
	if !cx.request_is_live(id) { return }
	cx.request_live[id] = false
	retained := cx.retained_for_request(id)
	cx.request_retained.delete(id)
	cx.requests = cx.requests.filter(it.id != id)
	for entity in retained { cx.release(entity) }
}

fn (cx &SearchContext) retained_for_request(id u64) []u64 {
	if retained := cx.request_retained[id] { return retained.clone() }
	return []u64{}
}

pub fn (mut cx SearchContext) take_requests() []NativeRequest {
	requests := cx.requests.clone()
	cx.requests.clear()
	return requests
}

fn (mut cx SearchContext) take_reply(id u64) ?NativeReply {
	response := cx.reply(id) or { return none }
	cx.replies.delete(id)
	cx.finish_request(id)
	return response
}

pub fn (mut cx SearchContext) cancel_request(id u64) {
	if !cx.request_is_live(id) { return }
	cx.cancelled_requests << id
	cx.replies.delete(id)
	cx.finish_request(id)
}

pub fn (mut cx SearchContext) cancel_operation(id u64) {
	mut operation := cx.operation(id) or { return }
	if operation.status != .pending { return }
	cx.cancel_request(operation.request_id)
	for entity in operation.retained { cx.release(entity) }
	operation.retained.clear()
	operation.status = .cancelled
	cx.operations[id] = operation
}

pub fn (mut cx SearchContext) cancel_stream(id u64) {
	mut task := cx.stream(id) or { return }
	if task.status != .pending && !task.transferred { return }
	if waiting := task.waiting { cx.cancel_request(waiting) }
	for waiting in task.ordered_requests { cx.cancel_request(waiting) }
	cx.cancel_request(id)
	for entity in task.retained { cx.release(entity) }
	task.retained.clear()
	task.chunks.clear()
	task.current.clear()
	task.prepared.clear()
	task.reuse = none
	task.ordered_requests.clear()
	task.ordered_buffers.clear()
	task.waiting = none
	task.status = .cancelled
	task.transferred = false
	cx.streams[id] = task
}

fn (mut cx SearchContext) start_operation(view_id u64, request NativeRequest, continue_search bool) u64 {
	id := cx.allocate_id()
	kind := request.kind
	waiting := cx.request(request)
	cx.operations[id] = SearchOperation{
		id:              id
		weak_view:       view_id
		request_id:      waiting
		kind:            kind
		continue_search: continue_search
	}
	return id
}

pub fn (mut cx SearchContext) focus(id u64) {
	if !cx.alive(id) { return }
	cx.focused_id = id
	cx.emit(NativeEffect{ kind: 'window.focus', entity_id: id })
	for view_id in cx.views.keys() {
		view := cx.view(view_id) or { continue }
		if view.results_editor == id {
			ProjectSearchView{ id: view_id }.confirm_active_search(mut cx)
		} else if view_id == id {
			cx.start_operation(view_id, NativeRequest{ kind: .next_frame, weak_target: view_id }, false)
		}
	}
}

pub fn (mut cx SearchContext) set_editor_text(id u64, text string) {
	mut editor := cx.editor(id) or { return }
	changed := editor.text != text
	editor.text = text
	editor.text_selection = BufferRange{ start: editor.text.len, end: editor.text.len }
	editor.text_selection_reversed = false
	cx.editors[id] = editor
	if changed { cx.editor_event(id, .edited) }
}

pub fn (mut cx SearchContext) editor_event(editor_id u64, kind EditorEventKind) {
	for view_id in cx.views.keys() {
		state := cx.view(view_id) or { continue }
		view := ProjectSearchView{ id: view_id }
		if editor_id == state.query_editor {
			if kind == .edited {
				query := view.search_query_text(cx)
				if cx.settings.use_smartcase_search && query != ''
					&& state.search_options.has(.case_sensitive) != contains_uppercase(query) {
					view.toggle_search_option(.case_sensitive, mut cx)
				}
				if cx.settings.search_on_type && !view.is_dirty(cx) {
					if query == '' {
						mut next := cx.view(view_id) or { continue }
						next.debounced_search = DebouncedSearch{ id: cx.allocate_id(), due_ms: cx.now_ms + search_on_type_debounce, clear_empty: true }
						cx.views[view_id] = next
					} else {
						view.schedule_search_on_type(mut cx)
					}
				}
			}
			cx.emit_view(view_id, .editor_event, kind)
		} else if editor_id == state.include_editor || editor_id == state.exclude_editor {
			view.schedule_search_on_type_for_filter_edit(kind, mut cx)
			cx.emit_view(view_id, .editor_event, kind)
		} else if editor_id == state.results_editor {
			if kind == .selections_changed { view.update_match_index(mut cx) }
			cx.emit_view(view_id, .editor_event, kind)
			cx.emit_view(view_id, .update_tab, .other)
			cx.notify_view(view_id)
		}
	}
}

pub fn (mut cx SearchContext) excerpts_file_handle_changed(model_id u64) {
	ProjectSearch{ id: model_id }.remove_deleted_buffers(mut cx)
}

// Native editor notifications without an EditorEvent still update the tab.
pub fn (mut cx SearchContext) editor_observed(editor_id u64) {
	for view_id in cx.views.keys() {
		state := cx.view(view_id) or { continue }
		if state.results_editor == editor_id { cx.emit_view(view_id, .update_tab, .other) }
	}
}

// SearchEvent is a separate native event stream from EditorEvent.
pub fn (mut cx SearchContext) search_event(editor_id u64) {
	for view_id in cx.views.keys() {
		state := cx.view(view_id) or { continue }
		if state.results_editor == editor_id { cx.notify_view(view_id) }
	}
}

pub fn (mut cx SearchContext) workspace_item_removed(workspace_id u64, item_id u64) {
	mut workspace := cx.workspace(workspace_id) or { return }
	mut removed := []WorkspaceItem{}
	mut kept := []WorkspaceItem{}
	for item in workspace.items {
		if item.id == item_id { removed << item.clone() } else { kept << item.clone() }
	}
	workspace.items = kept
	cx.workspaces[workspace_id] = workspace
	for item in removed {
		if view := item.view_id { cx.release(view) }
		if editor := item.editor_id { cx.release(editor) }
	}
	for model_id in cx.models.keys() {
		model := cx.model(model_id) or { continue }
		if model.workspace_id == workspace_id {
			ProjectSearch{ id: model_id }.remove_closed_untitled_buffers(mut cx)
		}
	}
}

// One call is one foreground scheduling turn. Excerpt reuse processes at most
// 64 buffers per task and returns to the host, preserving the explicit yield.
pub fn (mut cx SearchContext) advance(now_ms i64) {
	cx.now_ms = now_ms
	bar_actions := cx.bar_actions.clone()
	cx.bar_actions.clear()
	for action in bar_actions {
		ProjectSearchBar{ id: action.weak_bar }.run_toggle(&action, mut cx)
	}
	for view_id in cx.views.keys() {
		state := cx.view(view_id) or { continue }
		timer := state.debounced_search or { continue }
		if timer.due_ms > now_ms { continue }
		view := ProjectSearchView{ id: view_id }
		mut current := cx.view(view_id) or { continue }
		current.debounced_search = none
		cx.views[view_id] = current
		if view.is_dirty(cx) { continue }
		if timer.clear_empty {
			if view.search_query_text(cx) == '' {
				mut cleared := cx.view(view_id) or { continue }
				cleared.last_search_signature = none
				cleared.pending_replace_next = false
				cleared.pending_replace_all = false
				if InputPanel.query in cleared.panels_with_errors {
					cleared.panels_with_errors.delete(.query)
					cx.notify_view(view_id)
				}
				model_id := cleared.model_id
				results_editor := cleared.results_editor
				cx.views[view_id] = cleared
				ProjectSearch{ id: model_id }.clear(mut cx)
				cx.scroll_editor(results_editor, .top)
			}
		} else {
			buffers := view.open_buffers_for_search(cx)
			signature := view.search_signature_for(view.open_buffers_for_search(cx), cx)
			latest := cx.view(view_id) or { continue }
			if !signature_equal(latest.last_search_signature, &signature) {
				view.search_with_signature(.on_type, signature, buffers, mut cx)
			}
		}
	}
	for id in cx.operations.keys() { cx.advance_operation(id) }
	for id in cx.streams.keys() { consume_search_stream(id, mut cx) }
	cx.flush_observers()
}

pub fn (mut cx SearchContext) flush_observers() {
	for cx.model_notifications.len > 0 {
		ids := cx.model_notifications.clone()
		cx.model_notifications.clear()
		for model_id in ids {
			for view_id in cx.views.keys() {
				state := cx.view(view_id) or { continue }
				if state.model_id == model_id {
					ProjectSearchView{ id: view_id }.entity_changed(mut cx)
				}
			}
		}
	}
	view_ids := cx.view_notifications.clone()
	cx.view_notifications.clear()
	for bar_id in cx.bars.keys() {
		bar := cx.bar(bar_id) or { continue }
		if active := bar.active_project_search {
			if active in view_ids { cx.notify(bar_id) }
		}
	}
}

fn (mut cx SearchContext) advance_operation(id u64) {
	mut operation := cx.operation(id) or { return }
	if operation.status != .pending { return }
	if cx.view(operation.weak_view) == none {
		cx.cancel_operation(id)
		return
	}
	response := cx.take_reply(operation.request_id) or { return }
	view := ProjectSearchView{ id: operation.weak_view }
	state := cx.view(view.id) or { return }
	if response.cancelled {
		operation.status = .cancelled
		cx.operations[id] = operation
		return
	}
	if failure := response.failure {
		cx.logs << failure
		if operation.kind == .save && operation.continue_search {
			// Rust logs a save error, then still searches and resolves this
			// outer task successfully; toolbar continuations must also resume.
			view.search(.manual, mut cx)
			operation.status = .ready
			if cx.alive(operation.notify_bar) { cx.notify(operation.notify_bar) }
		} else {
			operation.failure = response.failure
			operation.status = .failed
		}
		cx.operations[id] = operation
		return
	}
	match operation.kind {
		.load_regex_language {
			if language := response.language {
				mut updated := state.clone()
				updated.regex_language = language
				cx.views[view.id] = updated
				view.adjust_query_regex_language(mut cx)
			} else {
				operation.failure = 'Regex language adapter returned no language'
				operation.status = .failed
			}
		}
		.prompt {
			choice := response.choice or {
				operation.failure = 'Save prompt adapter returned no choice'
				operation.status = .failed
				cx.operations[id] = operation
				return
			}
			if choice == 0 {
				model := cx.model(state.model_id) or { return }
				operation.kind = .save
				operation.continue_search = true
				operation.request_id = cx.request(NativeRequest{
					kind:        .save
					weak_target: view.id
					view_id:     view.id
					editor_id:   state.results_editor
					project_id:  model.project_id
					format:      true
					retained:    [state.results_editor, model.project_id]
				})
				cx.operations[id] = operation
				return
			} else if choice != 2 {
				view.search(.manual, mut cx)
			}
		}
		.save, .reload {
			if editor_response := response.editor {
				cx.apply_editor_reply(state.results_editor, &editor_response)
			}
			if operation.continue_search { view.search(.manual, mut cx) }
		}
		.next_frame {
			if cx.focused_id == view.id {
				if view.has_matches(cx) {
					cx.focus(state.results_editor)
				} else {
					cx.focus(state.query_editor)
				}
			}
		}
		.open_text_finder {}
		else {
			operation.failure = 'Unexpected project search operation completion'
			operation.status = .failed
		}
	}
	if operation.status == .pending { operation.status = .ready }
	if operation.status == .ready && cx.alive(operation.notify_bar) {
		cx.notify(operation.notify_bar)
	}
	cx.operations[id] = operation
}

fn (mut cx SearchContext) scroll_editor(id u64, kind ScrollKind) {
	mut state := cx.editor(id) or { return }
	state.scroll = kind
	cx.editors[id] = state
	cx.emit(NativeEffect{ kind: 'editor.scroll', entity_id: id, message: kind.str() })
}

fn (mut cx SearchContext) select_range(editor_id u64, range AnchorRange, scroll ScrollKind, nav_history bool) {
	mut editor := cx.editor(editor_id) or { return }
	editor.selection = range.clone()
	editor.selection_head = range.end.clone()
	editor.scroll = scroll
	editor.nav_history_recorded = nav_history
	cx.editors[editor_id] = editor
	cx.emit(NativeEffect{
		kind:      'editor.select_ranges'
		entity_id: editor_id
		ranges:    [range]
		message:   scroll.str()
		flag:      nav_history
	})
	cx.editor_event(editor_id, .selections_changed)
}

fn missing_compile_query(_ &SearchQuery) !u64 {
	return error('Native SearchOptions.build_query adapter is unavailable')
}

fn missing_compile_paths(_ &PathCompileRequest) !PathMatcher {
	return error('Native PathMatcher::new adapter is unavailable')
}

fn missing_apply_excerpts(_ &ExcerptApply) ![]AnchorRange {
	return error('Native MultiBuffer excerpt adapter is unavailable')
}

fn missing_editor_operation(_ &EditorOperation) !EditorReply {
	return error('Native Editor operation adapter is unavailable')
}
