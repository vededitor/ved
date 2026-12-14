// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

// These deterministic native fixtures are test-only implementations of sibling
// APIs. Production defaults return unavailable errors or await real replies.
fn fixture_context() SearchContext {
	return SearchContext{
		host: NativeHost{
			compile_query:    fixture_compile_query
			compile_paths:    fixture_compile_paths
			apply_excerpts:   fixture_apply_excerpts
			editor_operation: fixture_editor_operation
			match_index:      fixture_match_index
			history:          fixture_history
			input_width:      fixture_input_width
			compare_anchors:  fixture_compare_anchors
		}
	}
}

fn fixture_compile_query(query &SearchQuery) !u64 {
	if query.options.has(.regex) && query.text == '[' { return error('invalid regex') }
	return 7
}

fn fixture_compile_paths(request &PathCompileRequest) !PathMatcher {
	for pattern in request.sources { if pattern == '[' { return error('invalid glob') } }
	return PathMatcher{ sources: request.sources.clone(), path_style: request.path_style, native_id: 9 }
}

fn fixture_apply_excerpts(request &ExcerptApply) ![]AnchorRange {
	return fixture_anchors(&request.prepared.buffer, request.prepared.ranges.clone())
}

fn fixture_anchors(buffer &BufferState, ranges []BufferRange) []AnchorRange {
	mut anchors := []AnchorRange{}
	for range in ranges {
		anchors << AnchorRange{
			start: Anchor{ buffer_id: buffer.id, excerpt_id: buffer.id, offset: range.start, path: buffer.path.clone() }
			end:   Anchor{ buffer_id: buffer.id, excerpt_id: buffer.id, offset: range.end, path: buffer.path.clone() }
		}
	}
	return anchors
}

fn fixture_editor_operation(request &EditorOperation) !EditorReply {
	if request.kind == .navigate {
		return EditorReply{ navigated: request.navigation_data.payload == 'valid' }
	}
	query := request.query or { return error('Fixture requires replacement query') }
	replacement := query.replacement or { return error('Fixture requires replacement text') }
	if request.ranges.len == 0 { return error('Fixture requires replacement ranges') }
	mut text := 'hello hello'
	mut ranges := request.ranges.clone()
	ranges.sort(a.start.offset > b.start.offset)
	for range in ranges {
		if range.start.offset < 0 || range.end.offset > text.len {
			return error('Invalid fixture range')
		}
		text = text[..range.start.offset] + replacement + text[range.end.offset..]
	}
	return EditorReply{
		dirty:     true
		selection: request.ranges[0].clone()
		buffers:   [BufferState{
			id:        request.ranges[0].start.buffer_id
			remote_id: request.ranges[0].start.buffer_id
			path:      request.ranges[0].start.path.clone()
			text:      text
			has_file:  true
		}]
	}
}

fn fixture_match_index(request &MatchNavigation) !MatchIndexReply {
	if request.ranges.len == 0 { return MatchIndexReply{} }
	if current := request.current_index {
		return MatchIndexReply{
			index: if request.direction == .next {
				(current + 1) % request.ranges.len
			} else if current == 0 {
				request.ranges.len - 1
			} else {
				current - 1
			}
		}
	}
	if head := request.head {
		for index, range in request.ranges {
			if range.start.buffer_id == head.buffer_id && range.start.offset <= head.offset && head.offset <= range.end.offset {
				return MatchIndexReply{ index: index }
			}
			if anchor_less(&head, &range.start) { return MatchIndexReply{ index: index } }
		}
	}
	return MatchIndexReply{ index: 0 }
}

fn fixture_history(request &HistoryRequest) !HistoryReply {
	mut entries := request.entries.clone()
	mut cursor := request.cursor.clone()
	mut text := ?string(none)
	match request.action {
		.add {
			entries = entries.filter(it != request.text)
			entries << request.text.clone()
			cursor.index = entries.len - 1
			cursor.draft = none
		}
		.current {
			index := cursor.index or { entries.len }
			if index >= 0 && index < entries.len { text = entries[index].clone() }
		}
		.previous {
			if cursor.draft == none { cursor.draft = request.text.clone() }
			mut index := cursor.index or { entries.len }
			if index > 0 { index-- }
			if index >= 0 && index < entries.len {
				cursor.index = index
				text = entries[index].clone()
			}
		}
		.next {
			index := (cursor.index or { entries.len }) + 1
			if index < entries.len {
				cursor.index = index
				text = entries[index].clone()
			} else {
				cursor.index = none
			}
		}
	}
	return HistoryReply{ entries: entries, cursor: cursor, text: text }
}

fn fixture_input_width(width f32) !f32 { return width / 2 }

fn fixture_setup(mut cx SearchContext) (u64, u64, ProjectSearch, ProjectSearchView, ProjectSearchBar) {
	init(mut cx)
	project := cx.add_project(ProjectState{ capability: 'read_write' })
	workspace := cx.add_workspace(project) or { panic(err) }
	model := new_project_search(project, workspace, mut cx) or { panic(err) }
	view := new_project_search_view(workspace, model, none, mut cx) or { panic(err) }
	bar := new_project_search_bar(mut cx)
	mut state := cx.workspace(workspace) or { panic('workspace') }
	state.bar_id = bar.id
	cx.retain(bar.id)
	cx.workspaces[workspace] = state.clone()
	cx.add_search_to_workspace(workspace, view) or { panic(err) }
	return project, workspace, model, view, bar
}

fn fixture_buffer(path string, mut cx SearchContext) u64 {
	return cx.add_buffer(BufferState{ path: PathKey{ order: path.clone(), display: path }, text: 'hello hello', has_file: true })
}

fn fixture_result(buffer_id u64, start int, end int) SearchResult {
	return SearchResult{ kind: .buffer, buffer_id: buffer_id, ranges: [BufferRange{ start: start, end: end }] }
}

fn fixture_task(model ProjectSearch, cx &SearchContext) u64 {
	state := cx.model(model.id) or { panic('missing model') }
	return state.pending_search or { panic('missing task') }
}

fn fixture_prepare_replies(mut cx SearchContext) {
	for request in cx.requests.clone() {
		if cx.reply(request.id) != none { continue }
		match request.kind {
			.prepare_excerpt_chunk {
				mut prepared := []PreparedBuffer{}
				for index, result in request.results {
					prepared << PreparedBuffer{
						buffer:         request.buffers[index].clone()
						ranges:         result.ranges.clone()
						excerpt_ranges: [ExcerptRange{ context: BufferRange{ end: request.buffers[index].text.len } }]
					}
				}
				cx.complete_request(request.id, NativeReply{ prepared: prepared }) or { panic(err) }
			}
			.load_regex_language {
				cx.complete_request(request.id, NativeReply{ language: 'regex' }) or { panic(err) }
			}
			.next_frame { cx.complete_request(request.id, NativeReply{}) or { panic(err) } }
			else {}
		}
	}
}

fn fixture_complete_stream(model ProjectSearch, results []SearchResult, mut cx SearchContext) {
	task := fixture_task(model, cx)
	cx.push_search_results(task, results, true) or { panic(err) }
	for _ in 0 .. 100 {
		cx.advance(cx.now_ms)
		fixture_prepare_replies(mut cx)
		state := cx.model(model.id) or { panic('model') }
		if state.pending_search == none { return }
	}
	assert false, 'stream did not finish'
}

fn fixture_seed(model ProjectSearch, buffers []u64, mut cx SearchContext) {
	mut state := cx.model(model.id) or { panic('model') }
	for id in buffers {
		buffer := cx.buffer(id) or { panic('buffer') }
		prepared := PreparedBuffer{ buffer: buffer.clone(), ranges: [BufferRange{ start: 0, end: 5 }] }
		anchors := fixture_anchors(&buffer, prepared.ranges.clone())
		set_excerpt_path(mut state, &prepared, anchors.clone(), mut cx)
		state.match_ranges << anchors
	}
	state.search_state = SearchState{ kind: .completed, completed: SearchCompletion{ kind: .results } }
	cx.models[model.id] = state.clone()
}

fn test_glob_splitting_and_unicode_properties() {
	assert split_glob_patterns('') == ['']
	assert split_glob_patterns('a,{b,{c,d}},e\\,f,,') == ['a', '{b,{c,d}}', 'e\\,f', '', '']
	assert split_glob_patterns('é,中,},last') == ['é', '中', '}', 'last']
	assert contains_uppercase('ΑБA')
	assert contains_uppercase('Ⅳ')
	assert contains_uppercase('Ⓐ')
	assert contains_uppercase('𝔘')
	assert !contains_uppercase('αбabcǅ')
	assert trim_unicode_whitespace('\u00a0\u2003src/**\u2003\u00a0') == 'src/**'
	assert trim_unicode_whitespace('\u200bkeep\u200b') == '\u200bkeep\u200b'
	assert QuerySeed{ query_syntax: true, text: 'a\\.b' }.into_query(.regex) == 'a\\.b'
	assert QuerySeed{ text: 'a.b[0]' }.into_query(.regex) == 'a\\.b\\[0\\]'
}

fn test_query_errors_are_aggregated_and_whitespace_filters_are_preserved() {
	mut cx := fixture_context()
	_, _, _, view, _ := fixture_setup(mut cx)
	view.toggle_filters(mut cx)
	view.toggle_search_option(.regex, mut cx)
	view.set_query('[', mut cx)
	view.set_search_editor(.include, '[', mut cx)
	view.set_search_editor(.exclude, '[', mut cx)
	assert view.build_search_query(none, mut cx) == none
	errors := cx.view(view.id) or { panic('view') }
	assert errors.panels_with_errors.len == 3
	view.set_query('hello', mut cx)
	view.set_search_editor(.include, '\u00a0src/{a,b}\u2003,\u2003test/**\u00a0', mut cx)
	view.set_search_editor(.exclude, 'vendor/**', mut cx)
	query := view.build_search_query(none, mut cx) or { panic('query') }
	assert query.included.sources == ['src/{a,b}', 'test/**']
	assert query.excluded.sources == ['vendor/**']
	assert (cx.view(view.id) or { panic('view') }).panels_with_errors.len == 0
	view.set_search_editor(.include, '[', mut cx)
	include, exclude := view.file_path_filters(cx)
	assert include.sources.len == 0
	assert exclude.sources == ['vendor/**']
	assert (cx.view(view.id) or { panic('view') }).panels_with_errors.len == 0
}

fn test_signature_sorts_open_buffers_and_captures_full_path_policy() {
	mut cx := fixture_context()
	project_id, _, _, view, _ := fixture_setup(mut cx)
	mut project := cx.project(project_id) or { panic('project') }
	project.visible_worktrees = 2
	cx.projects[project_id] = project.clone()
	view.set_query('hello', mut cx)
	view.toggle_opened_only(mut cx)
	signature := view.search_signature_for([u64(9), 3, 9, 1], cx)
	assert signature.opened_buffers == ?[]u64([u64(1), 3, 9])
	query := view.build_search_query([u64(9), 3], mut cx) or { panic('query') }
	assert query.match_full_paths
	assert query.open_buffers == ?[]u64([u64(9), 3])
}

fn test_debounce_smartcase_same_signature_and_empty_query_clear() {
	mut cx := fixture_context()
	_, _, model, view, bar := fixture_setup(mut cx)
	cx.settings.search_on_type = true
	cx.settings.use_smartcase_search = true
	view.set_query('Hello', mut cx)
	assert (cx.view(view.id) or { panic('view') }).search_options.has(.case_sensitive)
	cx.advance(249)
	assert (cx.model(model.id) or { panic('model') }).pending_search == none
	cx.advance(250)
	assert (cx.model(model.id) or { panic('model') }).phase == .typing
	first := fixture_task(model, cx)
	view.schedule_search_on_type(mut cx)
	cx.advance(500)
	assert fixture_task(model, cx) == first
	bar.confirm(mut cx)
	assert fixture_task(model, cx) != first
	assert (cx.stream(first) or { panic('task') }).status == .cancelled
	view.set_query('', mut cx)
	cx.advance(750)
	state := cx.model(model.id) or { panic('model') }
	assert state.pending_search == none
	assert state.phase == .idle
	assert state.active_query == none
	assert (cx.view(view.id) or { panic('view') }).last_search_signature == none
}

fn test_dirty_editor_blocks_debounce_and_prompt_cancellation_preserves_search() {
	mut cx := fixture_context()
	_, _, model, view, bar := fixture_setup(mut cx)
	cx.settings.search_on_type = true
	state := cx.view(view.id) or { panic('view') }
	mut editor := cx.editor(state.results_editor) or { panic('editor') }
	editor.dirty = true
	cx.editors[state.results_editor] = editor.clone()
	view.set_query('hello', mut cx)
	cx.advance(1000)
	assert (cx.model(model.id) or { panic('model') }).pending_search == none
	bar.confirm(mut cx)
	mut prompt := u64(0)
	for request in cx.requests { if request.kind == .prompt { prompt = request.id } }
	assert prompt != 0
	cx.complete_request(prompt, NativeReply{ choice: 2 }) or { panic(err) }
	cx.advance(1001)
	assert (cx.model(model.id) or { panic('model') }).pending_search == none
}

fn test_save_before_search_waits_for_save_completion_and_logs_failure() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	state := cx.view(view.id) or { panic('view') }
	mut editor := cx.editor(state.results_editor) or { panic('editor') }
	editor.dirty = true
	cx.editors[state.results_editor] = editor.clone()
	view.set_query('hello', mut cx)
	op := view.prompt_to_save_if_dirty_then_search(mut cx) or { panic('prompt') }
	operation := cx.operation(op) or { panic('operation') }
	cx.complete_request(operation.request_id, NativeReply{ choice: 0 }) or { panic(err) }
	cx.advance(0)
	assert (cx.model(model.id) or { panic('model') }).pending_search == none
	saving := cx.operation(op) or { panic('operation') }
	assert saving.kind == .save
	assert saving.status == .pending
	cx.complete_request(saving.request_id, NativeReply{ failure: 'disk write failed' }) or { panic(err) }
	cx.advance(1)
	assert (cx.model(model.id) or { panic('model') }).pending_search != none
	assert 'disk write failed' in cx.logs
	assert (cx.operation(op) or { panic('operation') }).status == .ready
}

fn test_stream_reuse_keeps_suffix_until_finish_and_preserves_unchanged_anchors() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	a := fixture_buffer('a', mut cx)
	c := fixture_buffer('c', mut cx)
	d := fixture_buffer('d', mut cx)
	e := fixture_buffer('e', mut cx)
	fixture_seed(model, [a, c, e], mut cx)
	old := view.get_matches(cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	task := fixture_task(model, cx)
	assert view.get_matches(cx) == old
	cx.push_search_results(task, [fixture_result(c, 0, 5), fixture_result(d, 0, 5)], false) or { panic(err) }
	cx.advance(0)
	fixture_prepare_replies(mut cx)
	cx.advance(1)
	ranges := view.get_matches(cx)
	assert ranges.len == 3
	assert ranges[0] == old[1]
	assert ranges[1].start.buffer_id == d
	assert ranges[2].start.buffer_id == e
	assert (cx.model(model.id) or { panic('model') }).results_refreshed
	cx.push_search_results(task, [], true) or { panic(err) }
	cx.advance(2)
	assert view.get_matches(cx).len == 2
	completed := cx.stream(task) or { panic('task') }
	assert completed.status == .ready
	assert completed.reuse == none
	assert completed.retained.len == 0
	assert (cx.model(model.id) or { panic('model') }).pending_search == none
}

fn test_out_of_order_duplicate_buffer_replaces_its_confirmed_ranges_once() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	a := fixture_buffer('a', mut cx)
	b := fixture_buffer('b', mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	fixture_complete_stream(model, [fixture_result(b, 0, 5), fixture_result(a, 0, 5),
		fixture_result(b, 6, 11)], mut cx)
	ranges := view.get_matches(cx)
	assert ranges.len == 2
	assert ranges[0].start.buffer_id == a
	assert ranges[1].start.buffer_id == b
	assert ranges[1].start.offset == 6
	assert cx.logs.filter(it.contains('PathKey-sorted')).len == 1
}

fn test_stream_activity_limit_and_empty_completion_are_distinct() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	task := fixture_task(model, cx)
	cx.push_search_results(task, [SearchResult{ kind: .waiting_for_scan }], false) or { panic(err) }
	cx.advance(0)
	assert (cx.model(model.id) or { panic('model') }).search_state.activity == .waiting_for_scan
	assert element_has_label(view.render(cx), 'Loading project…')
	cx.push_search_results(task, [SearchResult{ kind: .searching },
		SearchResult{ kind: .limit_reached }], true) or { panic(err) }
	cx.advance(1)
	completion := cx.model(model.id) or { panic('model') }
	assert completion.search_state.no_results_so_far()
	assert !completion.search_state.limit_reached()
	assert element_has_label(view.render(cx), 'No Results')
}

fn test_foreground_reuse_batches_stop_at_sixty_four_buffers() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	mut results := []SearchResult{}
	for index in 0 .. 65 {
		buffer := fixture_buffer('${index:03}', mut cx)
		results << fixture_result(buffer, 0, 5)
	}
	task := fixture_task(model, cx)
	cx.push_search_results(task, results, true) or { panic(err) }
	cx.advance(0)
	fixture_prepare_replies(mut cx)
	cx.advance(1)
	assert view.get_matches(cx).len == 64
	assert (cx.model(model.id) or { panic('model') }).pending_search != none
	cx.advance(2)
	assert view.get_matches(cx).len == 65
	assert (cx.model(model.id) or { panic('model') }).pending_search == none
}

fn test_ingress_invalid_later_buffer_does_not_leak_earlier_lease() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	buffer := fixture_buffer('a', mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	count := cx.ref_count(buffer)
	task := fixture_task(model, cx)
	mut rejected := false
	cx.push_search_results(task, [fixture_result(buffer, 0, 5), fixture_result(999999, 0, 5)], false) or { rejected = true }
	assert rejected
	assert cx.ref_count(buffer) == count
	assert (cx.stream(task) or { panic('stream') }).retained.len == 0
}

fn test_cancelled_generation_rejects_late_reply_and_drops_payloads() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	buffer := fixture_buffer('a', mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	task := fixture_task(model, cx)
	cx.push_search_results(task, [fixture_result(buffer, 0, 5)], false) or { panic(err) }
	cx.advance(0)
	waiting := (cx.stream(task) or { panic('task') }).waiting or { panic('waiting') }
	view.set_query('new', mut cx)
	view.search(.manual, mut cx)
	mut rejected := false
	cx.complete_request(waiting, NativeReply{}) or { rejected = true }
	assert rejected
	old := cx.stream(task) or { panic('task') }
	assert old.status == .cancelled
	assert old.current.len == 0 && old.chunks.len == 0 && old.prepared.len == 0
	assert old.reuse == none && old.retained.len == 0
	assert cx.ref_count(buffer) == 1
}

fn test_stale_buffers_distinguish_deleted_untitled_open_and_shared() {
	mut cx := fixture_context()
	project, workspace, model, _, _ := fixture_setup(mut cx)
	file := fixture_buffer('file', mut cx)
	untitled := cx.add_buffer(BufferState{ path: PathKey{ order: 'untitled' } })
	shared := cx.add_buffer(BufferState{ path: PathKey{ order: 'shared' } })
	mut sharing_project := cx.project(project) or { panic('project') }
	sharing_project.shared_remote_buffer_ids << shared
	cx.projects[project] = sharing_project
	mut deleted := cx.buffer(file) or { panic('file') }
	deleted.deleted = true
	cx.update_buffer(deleted) or { panic(err) }
	assert is_buffer_stale(project, cx.workspace(workspace), file, cx)
	assert is_buffer_stale(project, cx.workspace(workspace), untitled, cx)
	assert !is_buffer_stale(project, cx.workspace(workspace), shared, cx)
	assert !is_buffer_stale(project, none, untitled, cx)
	fixture_seed(model, [file, untitled, shared], mut cx)
	model.remove_deleted_buffers(mut cx)
	assert (cx.model(model.id) or { panic('model') }).match_ranges.len == 2
	model.remove_closed_untitled_buffers(mut cx)
	assert (cx.model(model.id) or { panic('model') }).match_ranges.len == 1
}

fn test_clone_has_independent_model_excerpts_and_no_live_search_task() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	a := fixture_buffer('a', mut cx)
	fixture_seed(model, [a], mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	cloned := model.clone_model(mut cx) or { panic(err) }
	copy_state := cx.model(cloned.id) or { panic('clone') }
	original := cx.model(model.id) or { panic('model') }
	assert copy_state.excerpts.id != original.excerpts.id
	assert copy_state.pending_search == none
	assert copy_state.search_state.kind == .idle
	assert copy_state.phase == .confirmed
	model.clear(mut cx)
	assert (cx.model(cloned.id) or { panic('clone') }).match_ranges.len == 1
	assert (cx.model(model.id) or { panic('model') }).match_ranges.len == 0
}

fn test_replace_all_applies_real_native_transaction_and_next_wrap_guard() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	a := fixture_buffer('a', mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	fixture_complete_stream(model, [SearchResult{
		kind:      .buffer
		buffer_id: a
		ranges:    [
			BufferRange{ start: 0, end: 5 },
			BufferRange{ start: 6, end: 11 },
		]
	}], mut cx)
	state := cx.view(view.id) or { panic('view') }
	cx.set_editor_text(state.replacement_editor, 'bye')
	view.replace_all(mut cx)
	assert (cx.buffer(a) or { panic('buffer') }).text == 'bye bye'
	assert view.is_dirty(cx)
	assert view.get_matches(cx).len == 2
	cx.settings.search_wrap = false
	mut last := cx.view(view.id) or { panic('view') }
	last.active_match_index = 1
	cx.views[view.id] = last.clone()
	view.select_match(.next, mut cx)
	assert cx.effects.any(it.kind == 'search.no_more_matches')
}

fn test_replace_wait_flags_differ_for_typing_and_confirmed_search() {
	mut cx := fixture_context()
	_, _, _, view, _ := fixture_setup(mut cx)
	view.set_query('hello', mut cx)
	view.search(.on_type, mut cx)
	view.replace_next(mut cx)
	assert !(cx.view(view.id) or { panic('view') }).pending_replace_next
	view.confirm_active_search(mut cx)
	view.replace_next(mut cx)
	assert (cx.view(view.id) or { panic('view') }).pending_replace_next
	view.replace_all(mut cx)
	assert (cx.view(view.id) or { panic('view') }).pending_replace_all
	view.set_query('different', mut cx)
	view.search(.manual, mut cx)
	assert !(cx.view(view.id) or { panic('view') }).pending_replace_all
}

fn test_history_draft_restore_and_editor_navigation_guard() {
	mut cx := fixture_context()
	project, _, model, view, bar := fixture_setup(mut cx)
	mut state := cx.project(project) or { panic('project') }
	state.query_history = ['first', 'second']
	cx.projects[project] = state.clone()
	view.set_query('draft', mut cx)
	view.focus_query_editor(mut cx)
	bar.previous_history_query(mut cx)
	assert view.search_query_text(cx) == 'second'
	bar.next_history_query(mut cx)
	assert view.search_query_text(cx) == 'draft'
	assert model.cursor(.query, cx).draft == none
	view_state := cx.view(view.id) or { panic('view') }
	mut editor := cx.editor(view_state.query_editor) or { panic('editor') }
	editor.history_can_previous = false
	cx.editors[view_state.query_editor] = editor.clone()
	bar.previous_history_query(mut cx)
	assert cx.propagated
	assert view.search_query_text(cx) == 'draft'
}

fn test_toolbar_focus_cycle_and_render_callbacks_use_live_entity_identity() {
	mut cx := fixture_context()
	_, _, _, view, bar := fixture_setup(mut cx)
	view.toggle_filters(mut cx)
	view.toggle_replace(mut cx)
	view.focus_query_editor(mut cx)
	state := cx.view(view.id) or { panic('view') }
	bar.tab(mut cx)
	assert cx.focused_id == state.replacement_editor
	bar.tab(mut cx)
	assert cx.focused_id == state.include_editor
	bar.backtab(mut cx)
	assert cx.focused_id == state.replacement_editor
	tree := bar.render(cx) or { panic(err) }
	assert 'in_replace' in tree.key_context
	button := find_element(&tree, 'project-search-opened-only') or { panic('button') }
	assert cx.activate_element(&button)
	assert !bar.is_opened_only_enabled(cx)
	cx.advance(0)
	assert bar.is_opened_only_enabled(cx)
	landing := view.landing_text_minor(cx)
	regex_button := find_element(&landing, 'regex') or { panic('regex') }
	assert cx.activate_element(&regex_button)
	assert (cx.view(view.id) or { panic('view') }).search_options.has(.regex)
}

fn test_modal_actions_propagate_and_deploy_respects_active_pane() {
	mut cx := fixture_context()
	_, workspace_id, _, old_view, _ := fixture_setup(mut cx)
	mut workspace := cx.workspace(workspace_id) or { panic('workspace') }
	workspace.modal_active = true
	workspace.can_hide_modal = false
	cx.workspaces[workspace_id] = workspace.clone()
	assert cx.dispatch_workspace_action(workspace_id, .new_search, DeploySearch{}, '')
	assert cx.propagated
	assert (cx.workspace(workspace_id) or { panic('workspace') }).items.len == 1
	mut second_pane := cx.workspace(workspace_id) or { panic('workspace') }
	second_pane.modal_active = false
	second_pane.active_pane_id = 2
	cx.workspaces[workspace_id] = second_pane.clone()
	deploy_search(workspace_id, DeploySearch{ query: 'new pane query' }, mut cx)
	after := cx.workspace(workspace_id) or { panic('workspace') }
	assert after.items.len == 2
	assert after.active_item != ?u64(old_view.id)
	assert after.items[1].pane_id == 2
}

fn element_has_label(element Element, label string) bool {
	if element.label == label { return true }
	for child in element.children { if element_has_label(child, label) { return true } }
	return false
}

fn find_element(element &Element, id string) ?Element {
	if element.id == id { return element.clone() }
	for child in element.children { if found := find_element(&child, id) { return found } }
	return none
}

fn test_standalone_smoke_and_unavailable_native_adapters() {
	self_test() or { panic(err) }
}

fn test_handoff_waits_for_full_chunk_and_nonreuse_anchors_complete_in_order() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	a := fixture_buffer('a', mut cx)
	b := fixture_buffer('b', mut cx)
	c := fixture_buffer('c', mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	task := fixture_task(model, cx)
	model.request_stream_handoff(mut cx)
	cx.push_search_results(task, [fixture_result(a, 0, 5)], false) or { panic(err) }
	cx.advance(0)
	assert model.transferred_stream(cx) == none
	fixture_prepare_replies(mut cx)
	cx.advance(1)
	assert model.transferred_stream(cx) == ?u64(task)
	assert view.get_matches(cx).len == 1
	model.hook_up_ongoing_search(task, mut cx) or { panic(err) }
	cx.push_search_results(task, [fixture_result(b, 0, 5), fixture_result(c, 0, 5)], true) or { panic(err) }
	cx.advance(2)
	stream := cx.stream(task) or { panic('stream') }
	assert stream.ordered_requests.len == 2
	buffer_c := cx.buffer(c) or { panic('buffer') }
	buffer_b := cx.buffer(b) or { panic('buffer') }
	cx.complete_request(stream.ordered_requests[1], NativeReply{ anchors: fixture_anchors(&buffer_c, [BufferRange{ end: 5 }]) }) or { panic(err) }
	cx.advance(3)
	assert view.get_matches(cx).len == 1
	cx.complete_request(stream.ordered_requests[0], NativeReply{ anchors: fixture_anchors(&buffer_b, [BufferRange{ end: 5 }]) }) or { panic(err) }
	cx.advance(4)
	assert view.get_matches(cx).len == 2
	assert view.get_matches(cx)[1].start.buffer_id == b
	cx.advance(5)
	ranges := view.get_matches(cx)
	assert ranges.len == 3
	assert ranges[2].start.buffer_id == c
	assert (cx.model(model.id) or { panic('model') }).pending_search == none
}

fn test_handoff_of_already_closed_receiver_finishes_on_reattach() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	task := fixture_task(model, cx)
	model.request_stream_handoff(mut cx)
	cx.push_search_results(task, [], true) or { panic(err) }
	cx.advance(0)
	assert model.transferred_stream(cx) == ?u64(task)
	model.hook_up_ongoing_search(task, mut cx) or { panic(err) }
	cx.advance(1)
	state := cx.model(model.id) or { panic('model') }
	assert state.pending_search == none
	assert state.search_state.no_results_so_far()
}

fn test_released_view_callbacks_are_inert_and_weak_language_load_is_cancelled() {
	mut cx := fixture_context()
	_, workspace_id, _, view, bar := fixture_setup(mut cx)
	landing := view.landing_text_minor(cx)
	button := find_element(&landing, 'regex') or { panic('button') }
	mut language_request := u64(0)
	for request in cx.requests {
		if request.kind == .load_regex_language { language_request = request.id }
	}
	bar.set_active_pane_item(none, mut cx)
	cx.workspace_item_removed(workspace_id, view.id)
	cx.release(view.id)
	assert !cx.alive(view.id)
	assert !cx.activate_element(&button)
	mut rejected := false
	cx.complete_request(language_request, NativeReply{ language: 'regex' }) or { rejected = true }
	assert rejected
}

fn test_draining_native_queue_does_not_drop_or_leak_strong_captures() {
	mut cx := fixture_context()
	project_id, _, model, view, _ := fixture_setup(mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	count := cx.ref_count(project_id)
	requests := cx.take_requests()
	assert requests.len >= 2
	assert cx.requests.len == 0
	for request in requests {
		if request.kind == .load_regex_language {
			cx.complete_request(request.id, NativeReply{ language: 'regex' }) or { panic(err) }
		}
	}
	cx.advance(0)
	assert cx.ref_count(project_id) == count - 1
	model.clear(mut cx)
	assert cx.ref_count(project_id) == count - 2
}

fn test_failed_native_preparation_preserves_previous_results_and_records_failure() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	a := fixture_buffer('a', mut cx)
	fixture_seed(model, [a], mut cx)
	view.set_query('hello', mut cx)
	view.search(.manual, mut cx)
	task := fixture_task(model, cx)
	cx.push_search_results(task, [fixture_result(a, 0, 5)], true) or { panic(err) }
	cx.advance(0)
	waiting := (cx.stream(task) or { panic('stream') }).waiting or { panic('waiting') }
	cx.complete_request(waiting, NativeReply{ failure: 'native snapshot unavailable' }) or { panic(err) }
	cx.advance(1)
	state := cx.model(model.id) or { panic('model') }
	assert state.match_ranges.len == 1
	assert state.search_state.kind == .idle
	assert !state.search_state.no_results_so_far()
	failed := cx.stream(task) or { panic('stream') }
	assert failed.status == .failed
	assert failed.failure == ?string('native snapshot unavailable')
	assert failed.reuse == none && failed.current.len == 0 && failed.prepared.len == 0
}

fn test_active_queries_retain_open_buffer_entities_until_query_drop() {
	mut cx := fixture_context()
	_, _, model, _, _ := fixture_setup(mut cx)
	buffer := fixture_buffer('held', mut cx)
	model.search(SearchQuery{ text: 'hello', open_buffers: [buffer] }, .manual, false, mut cx)
	assert cx.ref_count(buffer) == 3
	cx.release(buffer)
	task := fixture_task(model, cx)
	cx.push_search_results(task, [], true) or { panic(err) }
	cx.advance(0)
	assert cx.ref_count(buffer) == 1
	assert (cx.model(model.id) or { panic('model') }).active_query != none
	cloned := model.clone_model(mut cx) or { panic(err) }
	assert cx.ref_count(buffer) == 2
	model.clear(mut cx)
	assert cx.ref_count(buffer) == 1
	cx.release(cloned.id)
	assert !cx.alive(buffer)
}

fn test_retained_editor_keeps_native_multibuffer_and_its_buffers_alive() {
	mut cx := fixture_context()
	_, workspace_id, model, view, bar := fixture_setup(mut cx)
	buffer := fixture_buffer('held', mut cx)
	fixture_seed(model, [buffer], mut cx)
	editor_handle := view.act_as_type(.editor, mut cx) or { panic('editor handle') }
	excerpts_id := (cx.model(model.id) or { panic('model') }).excerpts.id
	bar.set_active_pane_item(none, mut cx)
	cx.workspace_item_removed(workspace_id, view.id)
	cx.release(view.id)
	cx.release(model.id)
	cx.release(buffer)
	assert cx.alive(editor_handle.id)
	assert cx.alive(excerpts_id)
	assert cx.alive(buffer)
	cx.release(editor_handle.id)
	assert !cx.alive(excerpts_id)
	assert !cx.alive(buffer)
}

fn test_unclaimed_transferred_receiver_can_be_cancelled_without_leases() {
	mut cx := fixture_context()
	project_id, _, _, _, _ := fixture_setup(mut cx)
	before := cx.ref_count(project_id)
	receiver := cx.register_native_search_results(project_id, 7001) or { panic(err) }
	assert cx.ref_count(project_id) == before + 1
	cx.cancel_stream(receiver)
	assert cx.ref_count(project_id) == before
	assert (cx.stream(receiver) or { panic('receiver') }).status == .cancelled
}

fn fixture_compare_anchors(request &AnchorCompare) !int {
	if anchor_less(&request.left, &request.right) { return -1 }
	if anchor_less(&request.right, &request.left) { return 1 }
	return 0
}

fn test_pinned_placeholders_and_unicode_tab_title_truncation() {
	mut cx := fixture_context()
	_, _, model, view, _ := fixture_setup(mut cx)
	state := cx.view(view.id) or { panic('view') }
	assert (cx.editor(state.replacement_editor) or { panic('editor') }).placeholder == 'Replace in project…'
	assert (cx.editor(state.include_editor) or { panic('editor') }).placeholder == 'Include: e.g. src/**/*.rs'
	assert (cx.editor(state.exclude_editor) or { panic('editor') }).placeholder == 'Exclude: e.g. vendor/*, *.lock'
	model.search(SearchQuery{ text: '中'.repeat(25) + '\nend' }, .manual, false, mut cx)
	assert view.tab_content_text(cx) == '中'.repeat(24) + '…'
	model.search(SearchQuery{ text: '中'.repeat(24) }, .manual, false, mut cx)
	assert view.tab_content_text(cx) == '中'.repeat(24)
}

fn anchor_less(a &Anchor, b &Anchor) bool {
	if a.path.order != b.path.order { return a.path.order < b.path.order }
	if a.excerpt_id != b.excerpt_id { return a.excerpt_id < b.excerpt_id }
	return a.offset < b.offset
}

fn test_option_button_preserves_query_focus() {
	mut cx := fixture_context()
	_, _, _, view, bar := fixture_setup(mut cx)
	view.focus_query_editor(mut cx)
	initial := cx.focused_id
	state := cx.view(view.id) or { panic('view') }
	control := option_button(bar, .include_ignored, state.search_options, view.id)
	assert control.id == 'Also search files ignored by configuration:2'
	assert cx.activate_element(&control)
	assert cx.focused_id == initial
	cx.advance(0)
	assert cx.focused_id == initial
	assert (cx.view(view.id) or { panic('view') }).search_options.has(.include_ignored) != control.toggled
}
