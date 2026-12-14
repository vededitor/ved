// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

pub fn (state &SearchState) completion() ?SearchCompletion {
	return match state.kind {
		.idle { none }
		.running { state.previous_completion }
		.completed { state.completed }
	}
}

pub fn (state &SearchState) no_results_so_far() bool {
	if completion := state.completion() { return completion.kind == .no_results }
	return false
}

pub fn (state &SearchState) limit_reached() bool {
	if completion := state.completion() {
		return completion.kind == .results && completion.limit_reached
	}
	return false
}

pub fn new_project_search(project_id u64, workspace_id u64, mut cx SearchContext) !ProjectSearch {
	project := cx.project(project_id) or { return error('Project has been released') }
	id := cx.allocate_id()
	excerpts_id := cx.allocate_id()
	cx.retain(project_id)
	cx.strong_refs[id] = 1
	cx.strong_refs[excerpts_id] = 1
	cx.excerpt_buffers[excerpts_id] = []u64{}
	model := ProjectSearch{ id: id }
	mut subscriptions := [model.subscribe_to_excerpts(excerpts_id, mut cx)]
	if subscription := model.subscribe_to_workspace(workspace_id, mut cx) {
		subscriptions << subscription
	}
	cx.models[id] = ModelState{
		id:            id
		project_id:    project_id
		workspace_id:  workspace_id
		excerpts:      MultiBufferState{ id: excerpts_id, capability: project.capability }
		subscriptions: subscriptions
	}
	return model
}

pub fn (model ProjectSearch) clone_model(mut cx SearchContext) !ProjectSearch {
	old := cx.model(model.id) or { return error('Project search has been released') }
	cloned := new_project_search(old.project_id, old.workspace_id, mut cx)!
	mut state := cx.model(cloned.id) or { return error('New project search is unavailable') }
	state.excerpts.paths = old.excerpts.paths.clone()
	for path in old.excerpts.paths { cx.retain(path.buffer_id) }
	for buffer in old.query_buffer_ids() { cx.retain(buffer) }
	cx.record_excerpt_leases(&state.excerpts)
	state.match_ranges = old.match_ranges.clone()
	state.active_query = old.active_query
	state.last_search_query_text = old.last_search_query_text
	state.search_id = old.search_id
	if old.pending_search == none { state.search_state = old.search_state.clone() }
	state.phase = if old.phase == .confirmed { .confirmed } else { .idle }
	state.query_cursor = old.query_cursor.clone()
	state.include_cursor = old.include_cursor.clone()
	state.exclude_cursor = old.exclude_cursor.clone()
	cx.emit(NativeEffect{ kind: 'multibuffer.clone', entity_id: state.excerpts.id, other_id: old.excerpts.id })
	cx.models[cloned.id] = state
	return cloned
}

pub fn (model ProjectSearch) subscribe_to_excerpts(excerpts_id u64, mut cx SearchContext) u64 {
	return cx.subscribe(.excerpts, excerpts_id, model.id)
}

pub fn (model ProjectSearch) subscribe_to_workspace(workspace_id u64, mut cx SearchContext) ?u64 {
	if cx.workspace(workspace_id) == none { return none }
	return cx.subscribe(.workspace, workspace_id, model.id)
}

pub fn (model ProjectSearch) remove_deleted_buffers(mut cx SearchContext) {
	model.remove_stale_buffers(none, mut cx)
}

pub fn (model ProjectSearch) remove_closed_untitled_buffers(mut cx SearchContext) {
	state := cx.model(model.id) or { return }
	workspace := cx.workspace(state.workspace_id)
	model.remove_stale_buffers(workspace, mut cx)
}

pub fn (model ProjectSearch) remove_stale_buffers(workspace ?WorkspaceState, mut cx SearchContext) {
	mut state := cx.model(model.id) or { return }
	mut stale := []u64{}
	workspace_id := if current := workspace { current.id } else { u64(0) }
	for path in state.excerpts.paths {
		if is_buffer_stale(state.project_id, cx.workspace(workspace_id), path.buffer_id, cx) {
			stale << path.buffer_id
		}
	}
	if stale.len == 0 { return }
	mut paths := []ExcerptPath{}
	for path in state.excerpts.paths {
		if path.buffer_id in stale {
			cx.release(path.buffer_id)
			cx.emit(NativeEffect{ kind: 'multibuffer.remove_buffer', entity_id: state.excerpts.id, other_id: path.buffer_id })
		} else {
			paths << path.clone()
		}
	}
	state.excerpts.paths = paths
	cx.record_excerpt_leases(&state.excerpts)
	if state.pending_search == none {
		state.match_ranges = state.match_ranges.filter(it.start.buffer_id !in stale)
	}
	cx.models[model.id] = state
	cx.notify_model(model.id)
}

pub fn (model ProjectSearch) cursor(kind SearchInputKind, cx &SearchContext) SearchHistoryCursor {
	state := cx.model(model.id) or { return SearchHistoryCursor{} }
	return match kind {
		.query { state.query_cursor.clone() }
		.include { state.include_cursor.clone() }
		.exclude { state.exclude_cursor.clone() }
	}
}

// Rust cursor_mut returns a borrow into its model. The V mutation closure is
// expressed as an explicit write to that same canonical cursor cell.
pub fn (model ProjectSearch) cursor_mut(kind SearchInputKind, cursor SearchHistoryCursor, mut cx SearchContext) {
	mut state := cx.model(model.id) or { return }
	match kind {
		.query { state.query_cursor = cursor }
		.include { state.include_cursor = cursor }
		.exclude { state.exclude_cursor = cursor }
	}
	cx.models[model.id] = state
}

pub fn (model ProjectSearch) search(query SearchQuery, mode SearchMode, retains_verdict bool, mut cx SearchContext) {
	mut state := cx.model(model.id) or { return }
	query_buffers := query.buffer_ids()
	for buffer in query_buffers { cx.retain(buffer) }
	for buffer in state.query_buffer_ids() { cx.release(buffer) }
	if pending := state.pending_search { cx.cancel_stream(pending) }
	state.last_search_query_text = query.text.clone()
	state.search_id++
	state.active_query = query.clone()
	match mode {
		.manual { state.phase = .confirmed }
		.refresh {
			if state.phase != .confirmed { state.phase = .typing }
		}
		.on_type { state.phase = .typing }
	}
	state.reuses_excerpts = true
	state.results_refreshed = false
	previous := if retains_verdict {
		state.search_state.completion()
	} else {
		?SearchCompletion(none)
	}
	state.search_state = SearchState{ kind: .running, activity: .searching, previous_completion: previous }
	id := cx.allocate_id()
	state.pending_search = id
	reuse := new_reused_results(&state)
	mut request_retained := [state.project_id]
	request_retained << query_buffers
	cx.streams[id] = StreamTask{ id: id, weak_model: model.id, search_id: state.search_id, reuse: reuse }
	cx.request(NativeRequest{
		id:          id
		kind:        .search_stream
		stream_id:   id
		weak_target: model.id
		model_id:    model.id
		project_id:  state.project_id
		search_id:   state.search_id
		query:       query.clone()
		retained:    request_retained
	})
	cx.models[model.id] = state
	if mode == .manual { model.record_search_history(mut cx) }
	cx.notify_model(model.id)
}

pub fn (model ProjectSearch) clear(mut cx SearchContext) {
	mut state := cx.model(model.id) or { return }
	if pending := state.pending_search { cx.cancel_stream(pending) }
	state.pending_search = none
	state.match_ranges.clear()
	for path in state.excerpts.paths { cx.release(path.buffer_id) }
	state.excerpts.paths.clear()
	cx.record_excerpt_leases(&state.excerpts)
	state.search_state = SearchState{}
	state.phase = .idle
	state.reuses_excerpts = false
	state.results_refreshed = true
	for buffer in state.query_buffer_ids() { cx.release(buffer) }
	state.active_query = none
	state.last_search_query_text = none
	cx.emit(NativeEffect{ kind: 'multibuffer.clear', entity_id: state.excerpts.id })
	cx.models[model.id] = state
	cx.notify_model(model.id)
}

pub fn (model ProjectSearch) record_search_history(mut cx SearchContext) {
	mut state := cx.model(model.id) or { return }
	query := state.active_query or { return }
	if result := cx.history_operation(state.project_id, .query, .add, state.query_cursor, query.text) {
		state.query_cursor = result.cursor.clone()
	} else {
		cx.logs << err.msg()
	}
	included := query.included.sources.join(',')
	if included != '' {
		if result := cx.history_operation(state.project_id, .include, .add, state.include_cursor, included) {
			state.include_cursor = result.cursor.clone()
		} else {
			cx.logs << err.msg()
		}
	}
	excluded := query.excluded.sources.join(',')
	if excluded != '' {
		if result := cx.history_operation(state.project_id, .exclude, .add, state.exclude_cursor, excluded) {
			state.exclude_cursor = result.cursor.clone()
		} else {
			cx.logs << err.msg()
		}
	}
	cx.models[model.id] = state
}

// The multibuffer already contains the text finder's transferred results.
// The receiver remains the same stream identity, including unread chunks.
pub fn (model ProjectSearch) hook_up_ongoing_search(stream_id u64, mut cx SearchContext) ! {
	mut state := cx.model(model.id) or { return error('Project search has been released') }
	mut task := cx.stream(stream_id) or { return error('Search result receiver is unavailable') }
	if !task.transferred { return error('Search result receiver has not been transferred') }
	if task.weak_model != model.id {
		if mut previous_owner := cx.model(task.weak_model) {
			if previous_owner.pending_search == ?u64(stream_id) {
				previous_owner.pending_search = none
				cx.models[task.weak_model] = previous_owner
			}
		}
	}
	if previous := state.pending_search {
		if previous != stream_id { cx.cancel_stream(previous) }
	}
	state.reuses_excerpts = false
	state.results_refreshed = true
	state.pending_search = stream_id
	task.weak_model = model.id
	task.search_id = state.search_id
	task.reuse = none
	task.transferred = false
	task.status = .pending
	if task.closed && task.chunks.len == 0 { task.chunks << SearchChunk{ end: true } }
	cx.streams[stream_id] = task
	cx.models[model.id] = state
	cx.notify_model(model.id)
}

pub fn is_buffer_stale(project_id u64, workspace ?WorkspaceState, buffer_id u64, cx &SearchContext) bool {
	buffer := cx.buffer(buffer_id) or { return true }
	if buffer.has_file { return buffer.deleted }
	if workspace_state := workspace {
		for item in workspace_state.items {
			if item.singleton && buffer_id in item.model_ids { return false }
		}
		// is_shared belongs to this project; use that buffer store's remote-ID
		// membership snapshot instead of a global per-buffer sharing flag.
		project := cx.project(project_id) or { return true }
		return buffer.remote_id !in project.shared_remote_buffer_ids
	}
	return false
}

pub fn new_reused_results(model &ModelState) ReusedResults {
	mut groups := []PreviousGroup{}
	mut start := 0
	for start < model.match_ranges.len {
		path := model.match_ranges[start].start.path.clone()
		mut end := start + 1
		for end < model.match_ranges.len && model.match_ranges[end].start.path.order == path.order {
			end++
		}
		groups << PreviousGroup{ path: path, start: start, end: end }
		start = end
	}
	return ReusedResults{ previous_ranges: model.match_ranges.clone(), previous_groups: groups }
}

pub fn (mut reused ReusedResults) prune_stale_paths_before(path ?PathKey, mut model ModelState, mut cx SearchContext) bool {
	mut stale := []PathKey{}
	has_limit := path != none
	limit_order := if limit := path { limit.order.clone() } else { '' }
	for reused.group_index < reused.previous_groups.len {
		group := reused.previous_groups[reused.group_index].clone()
		if has_limit && group.path.order >= limit_order { break }
		stale << group.path.clone()
		reused.suffix_start = group.end
		reused.group_index++
	}
	if stale.len == 0 { return false }
	remove_excerpt_paths(mut model, stale, mut cx)
	return true
}

pub fn (mut reused ReusedResults) previous_ranges_for(path &PathKey) ?BufferRange {
	if reused.group_index >= reused.previous_groups.len { return none }
	group := reused.previous_groups[reused.group_index].clone()
	if group.path.order != path.order { return none }
	reused.group_index++
	reused.suffix_start = group.end
	return BufferRange{ start: group.start, end: group.end }
}

pub fn (reused &ReusedResults) current_match_ranges() []AnchorRange {
	mut ranges := reused.confirmed_ranges.clone()
	if reused.suffix_start >= 0 && reused.suffix_start <= reused.previous_ranges.len {
		ranges << reused.previous_ranges[reused.suffix_start..].clone()
	}
	return ranges
}

pub fn (mut reused ReusedResults) finish(mut model ModelState, mut cx SearchContext) {
	reused.prune_stale_paths_before(none, mut model, mut cx)
	model.match_ranges = reused.confirmed_ranges.clone()
}

fn remove_excerpt_paths(mut model ModelState, paths []PathKey, mut cx SearchContext) {
	mut retained := []ExcerptPath{}
	for existing in model.excerpts.paths {
		if paths.any(it.order == existing.path.order) {
			cx.release(existing.buffer_id)
		} else {
			retained << existing.clone()
		}
	}
	model.excerpts.paths = retained
	cx.record_excerpt_leases(&model.excerpts)
	cx.emit(NativeEffect{ kind: 'multibuffer.remove_paths', entity_id: model.excerpts.id, paths: paths })
}

fn set_excerpt_path(mut model ModelState, prepared &PreparedBuffer, anchors []AnchorRange, mut cx SearchContext) {
	mut paths := []ExcerptPath{}
	mut existed := false
	for old in model.excerpts.paths {
		if old.path.order == prepared.buffer.path.order {
			existed = old.buffer_id == prepared.buffer.id
			if !existed { cx.release(old.buffer_id) }
		} else {
			paths << old.clone()
		}
	}
	if !existed { cx.retain(prepared.buffer.id) }
	paths << ExcerptPath{
		path:           prepared.buffer.path.clone()
		buffer_id:      prepared.buffer.id
		excerpt_ranges: prepared.excerpt_ranges.clone()
		match_ranges:   anchors
	}
	paths.sort(a.path.order < b.path.order)
	model.excerpts.paths = paths
	cx.record_excerpt_leases(&model.excerpts)
}

fn (query &SearchQuery) buffer_ids() []u64 {
	if buffers := query.open_buffers { return buffers.clone() }
	return []u64{}
}

fn (model &ModelState) query_buffer_ids() []u64 {
	if query := model.active_query { return query.buffer_ids() }
	return []u64{}
}
