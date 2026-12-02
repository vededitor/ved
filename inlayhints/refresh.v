// SPDX-License-Identifier: GPL-3.0-or-later
module inlayhints

pub fn inlay_hint_settings(location Anchor, snapshot &Snapshot, host &Host) InlayHintSettings {
	c := host.core.get()
	return c.api.settings_at(c.id, snapshot, location)
}

pub fn (e &Editor) supports_inlay_hints() bool {
	s := e.host.snapshot(e.id)
	if !s.semantics_provider_present { return false }
	c := e.host.core.get()
	mut supported := false
	for b in s.buffers { supported = c.api.supports_inlay_hints(c.id, b.id) || supported }
	return supported
}

pub fn (mut e Editor) toggle_inline_values() {
	e.inline_values_enabled = !e.inline_values_enabled
	c := e.host.core.get()
	c.api.refresh_inline_values(c.id, e.id, e.inline_values_enabled)
}

pub fn (mut e Editor) toggle_inlay_hints() {
	e.refresh_inlay_hints(InlayHintRefreshReason{ kind: .toggle, enabled: !e.inlay_hints_enabled() })
}

pub fn (e &Editor) inlay_hints_enabled() bool { return e.has_cache && e.cache.enabled }

pub fn (mut e Editor) clear_inlay_hints() {
	s := e.host.snapshot(e.id)
	mut ids := []u64{}
	for h in s.inlays { if h.is_hint { ids << h.id } }
	e.splice_inlays(&ids, &[]Inlay{})
}

fn (mut e Editor) splice_inlays(remove &[]u64, insert &[]Inlay) {
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	c.api.splice_inlays(c.id, e.id, remove, insert)
	if e.has_cache {
		for id in remove { e.cache.remove_inlay(id) }
	}
}

pub fn (mut e Editor) refresh_editor_data(reason &InlayHintRefreshReason) ?InvalidationStrategy {
	if !e.has_cache { return none }
	mut invalidation := InvalidationStrategy{}
	match reason.kind {
		.modifiers_changed {
			changed := e.cache.modifiers_override(reason.enabled) or { return none }
			if !changed {
				e.clear_inlay_hints()
				return none
			}
		}
		.toggle {
			if !e.cache.toggle(reason.enabled) { return none }
			if !reason.enabled {
				e.clear_inlay_hints()
				return none
			}
		}
		.settings_change {
			s := e.host.snapshot(e.id)
			visible := Editor.visible_inlay_hints(&s)
			update := e.cache.update_settings(&reason.settings, &visible)
			if update.splice.to_remove.len > 0 || update.splice.to_insert.len > 0 {
				e.splice_inlays(&update.splice.to_remove, &update.splice.to_insert)
			}
			if !update.continue_refresh { return none }
		}
		.buffers_removed {
			s := e.host.snapshot(e.id)
			mut remove := []u64{}
			for h in s.inlays {
				if h.position.buffer_id in reason.buffers_removed { remove << h.id }
			}
			e.splice_inlays(&remove, &[]Inlay{})
			return none
		}
		.server_removed, .buffer_edited { invalidation = InvalidationStrategy{ kind: .buffer_edited } }
		.refresh_requested {
			invalidation = InvalidationStrategy{ kind: .refresh_requested, server_id: reason.server_id }
		}
		.new_lines_shown, .language_server_registered {}
	}
	if !e.has_cache || !e.cache.should_refresh() { return none }
	return invalidation
}

// Update hints for the visible ranges of each buffer: invalidate old data when
// necessary, otherwise append missing chunks. Versioned chunk bookkeeping keeps
// edit and scroll requests from suppressing one another.
// inlay_hints.rs adapted L796-L797
// Update inlay hints for visible ranges in the editor buffers.
// The refresh reason selects invalidation of existing data or appending missing chunks.
// end inlay_hints.rs adapted
pub fn (mut e Editor) refresh_inlay_hints(reason InlayHintRefreshReason) {
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	initial := host.snapshot(e.id)
	if !initial.lsp_data_enabled || !e.has_cache || !initial.semantics_provider_present { return }
	invalidation := e.refresh_editor_data(&reason) or { return }
	debounce := if reason.kind in [.settings_change, .toggle, .buffers_removed, .modifiers_changed] {
		?u64(none)
	} else if invalidation.should_invalidate() {
		e.cache.invalidate_debounce
	} else {
		e.cache.append_debounce
	}
	s := host.snapshot(e.id)
	mut invalidate_buffers := []u64{}
	mut affected_language := ?u64(none)
	ignore_previous_fetches := reason.kind in [.modifiers_changed, .toggle, .settings_change,
		.server_removed, .language_server_registered, .refresh_requested]
	if reason.kind == .buffer_edited {
		buffer := s.buffer(reason.buffer_id) or { return }
		language := buffer.language_id or { return }
		affected_language = language
		for b in s.buffers {
			if id := b.language_id {
				if id == language { invalidate_buffers << b.id }
			}
		}
		c.api.invalidate_inlay_hints(c.id, &invalidate_buffers)
	}
	if invalidation.should_invalidate() && reason.kind != .refresh_requested {
		if invalidate_buffers.len == 0 {
			e.cache.clear()
		} else {
			visible := Editor.visible_inlay_hints(&s)
			e.cache.clear_for_buffers(&invalidate_buffers, &visible, &s, &host)
		}
	}
	for id in invalidate_buffers { push_unique(mut e.cache.invalidate_hints_for_buffers, id) }
	mut grouped := []VisibleExcerpts{}
	for range in s.visible_ranges {
		b := s.buffer(range.buffer_id) or { continue }
		if !b.registered || !b.lsp_relevant { continue }
		if language := affected_language {
			if b.language_id != ?u64(language) { continue }
		}
		anchors := AnchorRange{ start: c.api.anchor_at(c.id, &s, b.id, range.start, .left), end: c.api.anchor_at(c.id, &s, b.id, range.end, .right) }
		mut index := -1
		for i, item in grouped {
			if item.buffer_id == b.id {
				index = i
				break
			}
		}
		if index < 0 {
			grouped << VisibleExcerpts{ buffer_id: b.id, buffer_version: b.version.clone(), ranges: [anchors] }
		} else {
			grouped[index].buffer_version = b.version.clone()
			grouped[index].ranges << anchors
		}
	}
	for group in grouped {
		mut index := e.cache.chunk_index(group.buffer_id)
		if index < 0 {
			e.cache.hint_chunk_fetching << ChunkTracking{ buffer_id: group.buffer_id }
			index = e.cache.hint_chunk_fetching.len - 1
		}
		if group.buffer_version.changed_since(&e.cache.hint_chunk_fetching[index].version) {
			e.cache.hint_chunk_fetching[index].version = group.buffer_version.clone()
			e.cache.hint_chunk_fetching[index].chunks.clear()
			e.cache.drop_refreshes(group.buffer_id)
		}
		mut known := ?KnownChunks(none)
		if !ignore_previous_fetches {
			known = KnownChunks{ version: e.cache.hint_chunk_fetching[index].version.clone(), chunks: e.cache.hint_chunk_fetching[index].chunks.clone() }
		}
		all_chunks := c.api.applicable_chunks(c.id, group.buffer_id, &group.ranges)
		mut applicable := []RowRange{}
		for chunk in all_chunks {
			if !chunks_contain(&e.cache.hint_chunk_fetching[index].chunks, chunk) {
				e.cache.hint_chunk_fetching[index].chunks << chunk
				applicable << chunk
			}
		}
		if applicable.len == 0 && !ignore_previous_fetches { continue }
		e.cache.hint_refresh_tasks << spawn_editor_hints_refresh(&host, group.buffer_id, invalidation, debounce, group.clone(), known, applicable)
	}
}

pub fn Editor.visible_inlay_hints(snapshot &Snapshot) []Inlay {
	mut visible := []Inlay{}
	for hint in snapshot.inlays { if hint.is_hint { visible << hint.clone() } }
	return visible
}

fn (e &Editor) inlay_hints_for_buffer(invalidation InvalidationStrategy, excerpts VisibleExcerpts, known ?KnownChunks) []ChunkTask {
	s := e.host.snapshot(e.id)
	if !s.semantics_provider_present { return []ChunkTask{} }
	c := e.host.core.get()
	request := QueryRequest{ invalidation: invalidation, excerpts: excerpts, known_chunks: known }
	native := c.api.query_hints(c.id, &request)
	mut result := []ChunkTask{}
	for order, item in native {
		result << ChunkTask{ range: item.range, order: order, task: task_lease(&e.host, item.task) }
	}
	return result
}

fn spawn_editor_hints_refresh(host &Host, buffer_id u64, invalidation InvalidationStrategy, debounce ?u64, excerpts VisibleExcerpts, known ?KnownChunks, applicable []RowRange) HintRefreshTask {
	mut timers := []TaskLease{}
	if ms := debounce {
		c := host.core.get()
		timers << task_lease(host, c.api.start_timer(c.id, ms))
	}
	return HintRefreshTask{ finished: new_sender(), buffer_id: buffer_id, invalidation: invalidation, query_version: excerpts.buffer_version.clone(), excerpts: excerpts, known_chunks: known, applicable_chunks: applicable, timer: timers }
}

// Invoke on the editor's foreground executor whenever a native future or timer
// wakes. Every continuation remains in V and rechecks the current editor state.
// Taking one work item gives the continuation unique ownership; putting it back
// retains it for the next wake. Dropping it cancels native waits and closes the
// oneshot sender unless the success path explicitly sends completion.
pub fn (mut e Editor) poll_tasks() {
	if !e.has_cache { return }
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	count := e.cache.hint_refresh_tasks.len
	for _ in 0 .. count {
		mut work := e.cache.hint_refresh_tasks.pop_left()
		if work.timer.len > 0 {
			if !c.api.task_ready(c.id, work.timer[0].native.id) {
				e.cache.hint_refresh_tasks << work
				continue
			}
			work.timer[0].complete = true
			work.timer.clear()
		}
		if !work.started {
			work.started = true
			mut known := ?KnownChunks(none)
			if item := work.known_chunks { known = item.clone() }
			work.queries = e.inlay_hints_for_buffer(work.invalidation, work.excerpts.clone(), known)
			if work.queries.len == 0 {
				index := e.cache.chunk_index(work.buffer_id)
				if index >= 0 {
					for chunk in work.applicable_chunks {
						remove_chunk(mut e.cache.hint_chunk_fetching[index].chunks, chunk)
					}
				}
				work.close()
				continue
			}
		}
		mut pending := []ChunkTask{}
		for work.queries.len > 0 {
			mut query := work.queries.pop_left()
			answer := c.api.poll_chunk(c.id, query.task.native.id)
			if !answer.ready {
				pending << query
				continue
			}
			query.task.complete = true
			// Preserve the request's range even if the transport reports a
			// differently shaped response. Rust joins (row_range, task.await).
			work.results << ChunkResult{ range: query.range, order: query.order, failed: answer.result.failed, error_message: answer.result.error_message.clone(), servers: answer.result.servers.clone() }
			query.task.drop()
		}
		work.queries = pending
		if work.queries.len > 0 {
			e.cache.hint_refresh_tasks << work
			continue
		}
		work.results.sort(a.order < b.order)
		e.apply_fetched_hints(work.buffer_id, &work.query_version, work.invalidation, &work.results)
		work.finished.completion.state.store(1)
		work.close()
	}
	e.poll_pending_edit()
	e.poll_refresh_acceptance()
	e.poll_hover()
}
