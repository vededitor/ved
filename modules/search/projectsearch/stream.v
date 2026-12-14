// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

// TextFinder starts project searches outside this source file. Register that
// real native receiver before attaching it with hook_up_ongoing_search. The
// adapter binds the two identities; it does not manufacture search results.
pub fn (mut cx SearchContext) register_native_search_results(project_id u64, native_receiver_id u64) !u64 {
	if cx.project(project_id) == none || native_receiver_id == 0 {
		return error('A live project and native search receiver are required')
	}
	id := cx.allocate_id()
	cx.streams[id] = StreamTask{ id: id, transferred: true, status: .ready }
	cx.request(NativeRequest{
		id:                 id
		kind:               .attach_search_stream
		stream_id:          id
		project_id:         project_id
		native_receiver_id: native_receiver_id
		retained:           [project_id]
	})
	return id
}

// This is the mpsc receiver adapter. A closed receiver is distinct from an
// empty currently-ready batch. Delivery after cancellation is rejected.
pub fn (mut cx SearchContext) push_search_results(task_id u64, results []SearchResult, closed bool) ! {
	mut task := cx.stream(task_id) or { return error('Unknown search result receiver') }
	if task.status != .pending && !task.transferred {
		return error('Search result receiver is closed')
	}
	if task.closed { return error('Search result receiver was already closed') }
	// Validate the complete batch before acquiring any strong buffer leases.
	for result in results {
		if result.kind == .buffer && !cx.alive(result.buffer_id) {
			return error('Search result references a released buffer')
		}
	}

	for result in results {
		if result.kind == .buffer {
			cx.retain(result.buffer_id)
			task.retained << result.buffer_id
		}
	}
	mut offset := 0
	for offset < results.len {
		end := if offset + result_chunk_size < results.len {
			offset + result_chunk_size
		} else {
			results.len
		}
		task.chunks << SearchChunk{ results: results[offset..end].clone(), end: closed && end == results.len }
		offset = end
	}
	if results.len == 0 && closed { task.chunks << SearchChunk{ end: true } }
	task.closed = closed
	cx.streams[task_id] = task
}

pub fn (model ProjectSearch) request_stream_handoff(mut cx SearchContext) {
	mut state := cx.model(model.id) or { return }
	state.turning_into_text_finder = true
	cx.models[model.id] = state
}

pub fn (model ProjectSearch) transferred_stream(cx &SearchContext) ?u64 {
	state := cx.model(model.id) or { return none }
	if id := state.pending_search {
		task := cx.stream(id) or { return none }
		if task.transferred { return state.pending_search }
	}
	return none
}

fn task_is_current(task &StreamTask, cx &SearchContext) bool {
	model := cx.model(task.weak_model) or { return false }
	return model.pending_search == ?u64(task.id) && model.search_id == task.search_id
}

fn fail_stream(mut task StreamTask, message string, mut cx SearchContext) {
	if waiting := task.waiting { cx.cancel_request(waiting) }
	for waiting in task.ordered_requests { cx.cancel_request(waiting) }
	cx.cancel_request(task.id)
	task.status = .failed
	task.failure = message.clone()
	cx.logs << message
	for buffer_id in task.retained { cx.release(buffer_id) }
	task.retained.clear()
	task.chunks.clear()
	task.current.clear()
	task.prepared.clear()
	task.reuse = none
	task.ordered_requests.clear()
	task.ordered_buffers.clear()
	task.waiting = none
	if mut model := cx.model(task.weak_model) {
		if model.pending_search == ?u64(task.id) {
			model.pending_search = none
			// A failed native boundary must not be reported as an empty search.
			model.search_state = SearchState{ kind: .idle }
			cx.models[task.weak_model] = model
			cx.notify_model(task.weak_model)
		}
	}
}

// Drain a search stream into the model's multibuffer. Previous results remain
// grouped by PathKey while ordered replacement chunks arrive. The headless
// scheduler returns after each source yield instead of blocking its caller.
pub fn consume_search_stream(task_id u64, mut cx SearchContext) {
	mut task := cx.stream(task_id) or { return }
	if task.status != .pending || task.transferred { return }
	if !task_is_current(&task, cx) {
		cx.cancel_stream(task_id)
		return
	}
	mut model := cx.model(task.weak_model) or { return }
	if !task.chunk_active {
		if task.chunks.len == 0 { return }
		chunk := task.chunks[0].clone()
		task.chunks.delete(0)
		task.chunk_active = true
		task.chunk_ends = chunk.end
		task.current.clear()
		mut activity := ?SearchActivity(none)
		for result in chunk.results {
			match result.kind {
				.buffer { task.current << result.clone() }
				.limit_reached { task.limit_reached = true }
				.waiting_for_scan { activity = .waiting_for_scan }
				.searching { activity = .searching }
			}
		}
		if next_activity := activity {
			model.search_state = SearchState{
				kind:                .running
				activity:            next_activity
				previous_completion: model.search_state.completion()
			}
			cx.models[model.id] = model.clone()
			cx.notify_model(model.id)
		}
		if task.reuse != none {
			task.current = task.current.filter(it.ranges.len > 0)
			if task.current.len > 0 {
				mut buffers := []BufferState{}
				for result in task.current {
					buffer := cx.buffer(result.buffer_id) or {
						fail_stream(mut task, 'Buffer snapshot unavailable while preparing search excerpts', mut cx)
						cx.streams[task_id] = task
						return
					}
					buffers << buffer
				}
				task.waiting = cx.request(NativeRequest{
					kind:          .prepare_excerpt_chunk
					weak_target:   model.id
					model_id:      model.id
					stream_id:     task.id
					search_id:     task.search_id
					results:       task.current.clone()
					buffers:       buffers
					context_lines: cx.settings.context_lines
				})
			}
		} else {
			for result in task.current {
				buffer := cx.buffer(result.buffer_id) or {
					fail_stream(mut task, 'Buffer snapshot unavailable while anchoring search excerpts', mut cx)
					cx.streams[task_id] = task
					return
				}
				waiting := cx.request(NativeRequest{
					kind:          .anchored_excerpts
					weak_target:   model.id
					model_id:      model.id
					stream_id:     task.id
					search_id:     task.search_id
					results:       [result.clone()]
					buffers:       [buffer]
					context_lines: cx.settings.context_lines
				})
				task.ordered_requests << waiting
				task.ordered_buffers << result.buffer_id
			}
		}
		cx.streams[task_id] = task.clone()
	}
	if task.reuse != none {
		if waiting := task.waiting {
			response := cx.take_reply(waiting) or { return }
			task.waiting = none
			if response.cancelled || response.failure != none {
				fail_stream(mut task, response.failure or { 'Search excerpt preparation cancelled' }, mut cx)
				cx.streams[task_id] = task
				return
			}
			if response.prepared.len != task.current.len {
				fail_stream(mut task, 'Excerpt preparation returned an incomplete chunk', mut cx)
				cx.streams[task_id] = task
				return
			}
			for index, prepared in response.prepared {
				if prepared.buffer.id != task.current[index].buffer_id || prepared.ranges != task.current[index].ranges {
					fail_stream(mut task, 'Excerpt preparation changed search result order or ranges', mut cx)
					cx.streams[task_id] = task
					return
				}
			}
			task.prepared = response.prepared.clone()
			task.prepared_index = 0
			task.chunk_changed = false
		}
		if task.prepared_index < task.prepared.len {
			apply_reused_chunk(mut task, mut cx) or {
				fail_stream(mut task, err.msg(), mut cx)
				cx.streams[task_id] = task
				return
			}
			cx.streams[task_id] = task.clone()
			// Matches the source's yield_now after each foreground batch.
			cx.emit(NativeEffect{ kind: 'scheduler.yield', entity_id: task.weak_model })
			if task.prepared_index < task.prepared.len { return }
			mut refreshed := cx.model(task.weak_model) or { return }
			newly_refreshed := !refreshed.results_refreshed
			refreshed.results_refreshed = true
			cx.models[task.weak_model] = refreshed
			if task.chunk_changed || newly_refreshed { cx.notify_model(task.weak_model) }
		}
	} else if task.ordered_index < task.ordered_requests.len {
		waiting := task.ordered_requests[task.ordered_index]
		response := cx.take_reply(waiting) or { return }
		if response.cancelled || response.failure != none {
			fail_stream(mut task, response.failure or { 'Search excerpt anchoring cancelled' }, mut cx)
			cx.streams[task_id] = task
			return
		}
		buffer_id := task.ordered_buffers[task.ordered_index]
		buffer := cx.buffer(buffer_id) or {
			fail_stream(mut task, 'Anchored search buffer was released', mut cx)
			cx.streams[task_id] = task
			return
		}
		mut current_model := cx.model(task.weak_model) or { return }
		workspace := cx.workspace(current_model.workspace_id)
		if !is_buffer_stale(current_model.project_id, workspace, buffer_id, cx) {
			for range in response.anchors {
				if range.start.buffer_id != buffer_id || range.end.buffer_id != buffer_id {
					fail_stream(mut task, 'Anchored excerpt response refers to another buffer', mut cx)
					cx.streams[task_id] = task
					return
				}
			}
			current_model.match_ranges << response.anchors.clone()
			prepared := PreparedBuffer{ buffer: buffer.clone(), ranges: task.current[task.ordered_index].ranges.clone() }
			set_excerpt_path(mut current_model, &prepared, response.anchors.clone(), mut cx)
		} else {
			remove_excerpt_paths(mut current_model, [buffer.path.clone()], mut cx)
		}
		cx.models[task.weak_model] = current_model
		cx.notify_model(task.weak_model)
		task.ordered_index++
		cx.emit(NativeEffect{ kind: 'scheduler.yield', entity_id: task.weak_model })
		if task.ordered_index < task.ordered_requests.len {
			cx.streams[task_id] = task
			return
		}
	}
	// Do not surrender a receiver until every result removed from its current
	// mpsc chunk has reached the multibuffer, including ordered anchor futures.
	finish_chunk(mut task, mut cx)
	cx.streams[task_id] = task
}

pub fn apply_reused_chunk(mut task StreamTask, mut cx SearchContext) ! {
	if !task_is_current(&task, cx) { return error('Search generation was superseded') }
	mut model := cx.model(task.weak_model) or { return error('Project search has been released') }
	mut reused := task.reuse or { return error('Excerpt reuse state is missing') }
	end := if task.prepared_index + foreground_batch_size < task.prepared.len {
		task.prepared_index + foreground_batch_size
	} else {
		task.prepared.len
	}
	mut batch_changed := false
	for index in task.prepared_index .. end {
		prepared := task.prepared[index].clone()
		path := prepared.buffer.path.clone()
		in_order := !reused.has_seen_path || reused.last_seen_order < path.order
		if in_order {
			reused.has_seen_path = true
			reused.last_seen_order = path.order.clone()
			batch_changed = reused.prune_stale_paths_before(path.clone(), mut model, mut cx) || batch_changed
		} else if !reused.reported_out_of_order {
			reused.reported_out_of_order = true
			cx.logs << 'search results should arrive PathKey-sorted, one result per buffer; updating ${path.display} without reusing its excerpts'
		}
		previous_span := if in_order {
			reused.previous_ranges_for(&path)
		} else {
			?BufferRange(none)
		}
		if is_buffer_stale(model.project_id, cx.workspace(model.workspace_id), prepared.buffer.id, cx) {
			remove_excerpt_paths(mut model, [path], mut cx)
			batch_changed = previous_span != none || batch_changed
			continue
		}
		anchors := cx.host.apply_excerpts(&ExcerptApply{ multibuffer_id: model.excerpts.id, prepared: prepared.clone() })!
		for range in anchors {
			if range.start.buffer_id != prepared.buffer.id || range.end.buffer_id != prepared.buffer.id {
				return error('Native excerpt application returned another buffer')
			}
		}
		set_excerpt_path(mut model, &prepared, anchors.clone(), mut cx)
		changed := if span := previous_span {
			span.start < 0 || span.end > reused.previous_ranges.len
				|| !anchor_ranges_equal(reused.previous_ranges[span.start..span.end], anchors)
		} else {
			true
		}
		batch_changed = changed || batch_changed
		if in_order {
			reused.confirmed_ranges << anchors.clone()
		} else if anchors.len > 0 {
			buffer_id := anchors[0].start.buffer_id
			reused.confirmed_ranges = reused.confirmed_ranges.filter(it.start.buffer_id != buffer_id)
			mut insert_at := 0
			for insert_at < reused.confirmed_ranges.len {
				comparison := cx.host.compare_anchors(&AnchorCompare{
					multibuffer_id: model.excerpts.id
					left:           reused.confirmed_ranges[insert_at].start.clone()
					right:          anchors[0].start.clone()
				})!
				if comparison >= 0 { break }
				insert_at++
			}
			reused.confirmed_ranges.insert(insert_at, anchors)
		}
	}
	if batch_changed {
		model.match_ranges = reused.current_match_ranges()
		cx.notify_model(model.id)
	}
	task.prepared_index = end
	task.chunk_changed = task.chunk_changed || batch_changed
	task.reuse = reused
	cx.models[model.id] = model
}

fn finish_chunk(mut task StreamTask, mut cx SearchContext) {
	mut model := cx.model(task.weak_model) or { return }
	for result in task.current {
		index := task.retained.index(result.buffer_id)
		if index >= 0 {
			task.retained.delete(index)
			cx.release(result.buffer_id)
		}
	}
	task.current.clear()
	task.prepared.clear()
	task.prepared_index = 0
	task.ordered_requests.clear()
	task.ordered_buffers.clear()
	task.ordered_index = 0
	task.chunk_active = false
	if model.turning_into_text_finder {
		model.turning_into_text_finder = false // reset the shared atomic flag
		if mut reused := task.reuse {
			reused.finish(mut model, mut cx)
		}
		task.reuse = none
		task.transferred = true
		task.status = .ready
		cx.models[model.id] = model
		cx.notify_model(task.weak_model)
		return
	}
	if task.chunk_ends {
		if mut reused := task.reuse {
			reused.finish(mut model, mut cx)
		}
		task.reuse = none
		completion := SearchCompletion{
			kind:          if model.match_ranges.len == 0 {
				.no_results
			} else {
				.results
			}
			limit_reached: task.limit_reached
		}
		model.search_state = SearchState{ kind: .completed, completed: completion }
		model.pending_search = none
		task.status = .ready
		for entity in task.retained { cx.release(entity) }
		task.retained.clear()
		cx.finish_request(task.id)
		cx.models[model.id] = model
		cx.notify_model(task.weak_model)
	}
}

fn anchor_ranges_equal(left []AnchorRange, right []AnchorRange) bool {
	if left.len != right.len { return false }
	for index, range in left {
		if !anchor_equal(&range.start, &right[index].start) || !anchor_equal(&range.end, &right[index].end) {
			return false
		}
	}
	return true
}

fn anchor_equal(left &Anchor, right &Anchor) bool {
	if left.native_id != 0 || right.native_id != 0 {
		return left.native_id == right.native_id && left.buffer_id == right.buffer_id && left.excerpt_id == right.excerpt_id
	}
	return *left == *right
}

fn missing_compare_anchors(_ &AnchorCompare) !int {
	return error('Native MultiBuffer anchor comparison adapter is unavailable')
}
