// SPDX-License-Identifier: GPL-3.0-or-later
module semantictokens

fn collection_order(host &Host, input OrderInput) Ids {
	if input.expected.len == 0 { return Ids{} }
	reply := call(host, Request{ op: .collection_order, text: input.kind.clone(), ids: input.ids.clone(), operations: input.operations.clone(), capacity_hint: input.capacity_hint })
	if reply.ids.len != input.expected.len {
		panic('native collection order changed the key count')
	}
	mut seen := []u64{}
	for id in reply.ids {
		if id !in input.expected || id in seen {
			panic('native collection order changed the key set')
		}
		seen << id
	}
	return Ids{ values: reply.ids.clone() }
}

fn fetched_order(state &TokenState, host &Host) Ids {
	mut expected := []u64{}
	for value in state.fetched { expected << value.buffer_id }
	return collection_order(host, OrderInput{ kind: 'fetched_hash_map', ids: state.fetched_ids.clone(), operations: state.fetched_operations.clone(), expected: expected })
}

fn highlight_order(value &HighlightMap, host &Host) Ids {
	core := value.core.get()
	mut history := []u64{}
	mut operations := []int{}
	mut expected := []u64{}
	rlock core.data {
		history = core.data.history.clone()
		operations = core.data.operations.clone()
		for entry in core.data.entries { expected << entry.buffer_id }
	}
	return collection_order(host, OrderInput{ kind: 'highlights_hash_map', ids: history, operations: operations, expected: expected })
}

fn lookup_buffer(editor &Editor, id u64) Buffers {
	reply := call(&editor.host, Request{ op: .lookup_buffer, handles: [clone_native(&editor.owner)], buffer_id: id })
	if reply.buffers.len > 1 { panic('buffer lookup must return zero or one owned buffer') }
	return Buffers{ values: reply.buffers.clone() }
}

fn read_buffer_info(host &Host, buffer &Buffer) BufferInfo {
	reply := call(host, Request{ op: .buffer_info, handles: [clone_native(&buffer.owner)], buffer_id: buffer.id })
	return reply.info.clone()
}

fn collect_query_buffers(editor &Editor, explicit_id ?u64) Buffers {
	visible := call(&editor.host, Request{ op: .visible_buffers, handles: [clone_native(&editor.owner)] })
	mut candidates := []Buffer{}
	for buffer in visible.buffers {
		info := read_buffer_info(&editor.host, &buffer)
		if info.relevant { candidates << buffer.clone() }
	}
	if id := explicit_id {
		lookup := lookup_buffer(editor, id)
		for buffer in lookup.values { candidates << buffer.clone() }
	}
	mut values := []Buffer{}
	mut inserted := []u64{}
	mut operations := []int{}
	mut expected := []u64{}
	for buffer in candidates {
		info := read_buffer_info(&editor.host, &buffer)
		if !info.registered || !info.enabled { continue }
		inserted << buffer.id
		operations << 0
		mut replaced := false
		for i := 0; i < values.len; i++ {
			if values[i].id == buffer.id {
				values[i] = buffer.clone()
				replaced = true
				break
			}
		}
		if !replaced {
			values << buffer.clone()
			expected << buffer.id
		}
	}
	order := collection_order(&editor.host, OrderInput{ kind: 'query_hash_map_collect', ids: inserted, operations: operations, expected: expected })
	mut ordered := []Buffer{}
	for id in order.values {
		for buffer in values {
			if buffer.id == id {
				ordered << buffer.clone()
				break
			}
		}
	}
	return Buffers{ values: ordered }
}

fn contains_buffer(buffers &Buffers, id u64) bool {
	for buffer in buffers.values { if buffer.id == id { return true } }
	return false
}

fn notify_editor(editor &Editor) {
	call(&editor.host, Request{ op: .notify, handles: [clone_native(&editor.owner)] })
}

pub fn refresh_semantic_tokens(mut editor Editor, buffer_id ?u64, server_refreshed bool) {
	if !editor.lsp_data_enabled || !state_enabled(&editor.state) {
		invalidate_semantic_tokens(mut editor, none)
		clear_highlights(mut editor.highlights)
		editor.state.tasks.clear()
		notify_editor(&editor)
		return
	}
	mut invalidate_ids := []u64{}
	if server_refreshed {
		drained := fetched_order(&editor.state, &editor.host)
		clear_fetched(mut editor.state)
		order := collection_order(&editor.host, OrderInput{ kind: 'invalidation_hash_set_extend_exact', ids: drained.values.clone(), operations: []int{len: drained.values.len}, expected: drained.values.clone(), capacity_hint: u64(drained.values.len) })
		invalidate_ids = order.values.clone()
	}
	if editor.providers.len == 0 || editor.projects.len == 0 { return }
	buffers := collect_query_buffers(&editor, buffer_id)
	existing := highlight_order(&editor.highlights, &editor.host)
	mut disabled := []u64{}
	for id in existing.values {
		if contains_buffer(&buffers, id) { continue }
		lookup := lookup_buffer(&editor, id)
		mut enabled := false
		if lookup.values.len > 0 {
			info := read_buffer_info(&editor.host, &lookup.values[0])
			enabled = info.enabled
		}
		if !enabled { disabled << id }
	}
	for id in disabled {
		invalidate_buffer(mut editor.state, id)
		invalidate_highlights(mut editor.highlights, id)
	}
	task := RefreshTask{ phase: .created, editor: downgrade_native(&editor.owner), project: downgrade_native(&editor.projects[0]), provider: clone_native(&editor.providers[0]), host: editor.host.clone(), buffers: buffers.values.clone(), invalidate_ids: invalidate_ids }
	editor.state.tasks.clear()
	editor.state.tasks << task
}

fn begin_update(task &RefreshTask, editor &Editor) bool {
	target := upgrade_native(&task.editor)
	if target.values.len == 0 { return false }
	reply := call(&task.host, Request{
		op:      .begin_editor_update
		handles: [clone_native(&target.values[0])]
		text:    if task.phase == .launch {
			'launch'
		} else {
			'apply'
		}
	})
	return reply.bool_value && target.values[0].id == editor.owner.id
}

fn launch_queries(mut task RefreshTask, editor &Editor) {
	for buffer in task.buffers {
		known := cached_version(&editor.state, buffer.id)
		current := call(&task.host, Request{ op: .buffer_version, handles: [clone_native(&buffer.owner)], buffer_id: buffer.id })
		if known.values.len > 0 && !version_changed_since(&current.version, &known.values[0]) {
			continue
		}
		query := call(&task.host, Request{
			op:        .semantic_tokens
			handles:   [
				clone_native(&task.provider),
				clone_native(&buffer.owner),
			]
			buffer_id: buffer.id
		})
		if !query.available { continue }
		receiver := one_handle(&query)
		task.fetches << Fetch{ buffer_id: buffer.id, version: current.version.clone(), receivers: [receiver] }
	}
	task.buffers.clear()
}

fn poll_queries(mut task RefreshTask) bool {
	mut ready := true
	for i := 0; i < task.fetches.len; i++ {
		if task.fetches[i].ready { continue }
		reply := call(&task.host, Request{ op: .poll_tokens, handles: [clone_native(&task.fetches[i].receivers[0])], buffer_id: task.fetches[i].buffer_id })
		if reply.state == .pending {
			ready = false
			continue
		}
		task.fetches[i].tokens = reply.tokens.clone()
		task.fetches[i].failed = reply.failed
		task.fetches[i].error_text = reply.error_text.clone()
		task.fetches[i].ready = true
		task.fetches[i].receivers.clear()
	}
	return ready
}

fn current_language(editor &Editor, buffer_id u64) Text {
	buffer := lookup_buffer(editor, buffer_id)
	if buffer.values.len == 0 { return Text{} }
	reply := call(&editor.host, Request{ op: .buffer_language, handles: [clone_native(&buffer.values[0].owner)], buffer_id: buffer_id })
	return reply.text.clone()
}

fn apply_buffer_tokens(mut editor Editor, project &Native, buffer_id u64, language &Text, tokens &Tokens, snapshot &Native) {
	precedences := server_precedences(project, language, tokens, &editor.host)
	created := call(&editor.host, Request{ op: .new_interner })
	interner := one_handle(&created)
	mut highlights := []Highlight{}
	for server in tokens.servers {
		styling := call(&editor.host, Request{ op: .get_stylizer, handles: [clone_native(project)], server_id: server.server_id, language: language.clone() })
		if styling.stylizers.len == 0 { continue }
		if styling.stylizers.len != 1 { panic('stylizer lookup must return zero or one owner') }
		theme := call(&editor.host, Request{ op: .syntax_theme })
		converted := buffer_into_editor_highlights(&server.tokens, &styling.stylizers[0], precedence_for(&precedences, server.server_id), snapshot, &interner, &theme.theme, &editor.host)
		highlights << converted.values
	}
	ordered := stable_sort_highlights(&highlights, snapshot, &editor.host)
	insert_highlights(mut editor.highlights, buffer_id, ordered, clone_native(&interner))
}

fn apply_results(task &RefreshTask, mut editor Editor) {
	for id in task.invalidate_ids {
		invalidate_highlights(mut editor.highlights, id)
		invalidate_buffer(mut editor.state, id)
	}
	if task.fetches.len == 0 { return }
	reply := call(&task.host, Request{ op: .multi_buffer_snapshot, handles: [clone_native(&editor.owner)] })
	snapshot := one_handle(&reply)
	for fetched in task.fetches {
		if fetched.failed {
			call(&task.host, Request{ op: .log_fetch_error, buffer_id: fetched.buffer_id, text: fetched.error_text.clone() })
			continue
		}
		if !fetched.tokens.present {
			invalidate_highlights(mut editor.highlights, fetched.buffer_id)
			continue
		}
		known := cached_version(&editor.state, fetched.buffer_id)
		if known.values.len > 0 && !version_changed_since(&fetched.version, &known.values[0]) {
			continue
		}
		cache_version(mut editor.state, fetched.buffer_id, fetched.version.clone())
		language := current_language(&editor, fetched.buffer_id)
		project := upgrade_native(&task.project)
		if project.values.len == 0 { return }
		apply_buffer_tokens(mut editor, &project.values[0], fetched.buffer_id, &language, &fetched.tokens, &snapshot)
	}
	notify_editor(&editor)
}

fn poll_task(mut task RefreshTask, mut editor Editor) bool {
	if task.phase == .created {
		reply := call(&task.host, Request{ op: .start_timer, duration_ms: 50 })
		task.timers << one_handle(&reply)
		task.phase = .timer
	}
	if task.phase == .timer {
		reply := call(&task.host, Request{ op: .poll_timer, handles: [clone_native(&task.timers[0])] })
		if reply.state == .pending { return false }
		task.timers.clear()
		task.phase = .launch
	}
	if task.phase == .launch {
		if !begin_update(&task, &editor) {
			task.phase = .done
			return true
		}
		launch_queries(mut task, &editor)
		task.phase = .queries
	}
	if task.phase == .queries {
		if !poll_queries(mut task) { return false }
		task.phase = .apply
	}
	if task.phase == .apply {
		if begin_update(&task, &editor) { apply_results(&task, mut editor) }
		task.phase = .done
	}
	return true
}

pub fn poll_update(mut editor Editor) bool {
	if editor.state.tasks.len == 0 { return true }
	mut task := editor.state.tasks.pop()
	ready := poll_task(mut task, mut editor)
	if ready { consume_task(task) } else { editor.state.tasks << task }
	return ready
}
