// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

pub fn new_project_search_view(workspace_id u64, model ProjectSearch, settings ?ProjectSearchSettings, mut cx SearchContext) !ProjectSearchView {
	model_state := cx.model(model.id) or { return error('Project search has been released') }
	id := cx.allocate_id()
	view := ProjectSearchView{ id: id }
	mut options := cx.settings.search_options
	mut filters_enabled := false
	if configured := settings {
		options = configured.search_options
		filters_enabled = configured.filters_enabled
	}
	mut query_text := ''
	mut replacement_text := ''
	if query := model_state.active_query {
		query_text = query.text.clone()
		replacement_text = query.replacement or { '' }
		options = query.options
	}
	// Query and replacement auto-height editors align with single-line filters.
	query_editor := cx.add_editor(EditorState{
		text:                    query_text
		placeholder:             'Search all files…'
		use_autoclose:           false
		use_selection_highlight: false
	})
	replacement_editor := cx.add_editor(EditorState{ text: replacement_text, placeholder: replace_placeholder })
	results_editor := cx.add_editor(EditorState{
		multibuffer_id:    model_state.excerpts.id
		project_id:        model_state.project_id
		searchable:        false
		in_project_search: true
	})
	include_editor := cx.add_editor(EditorState{ single_line: true, max_lines: 1, placeholder: include_placeholder })
	exclude_editor := cx.add_editor(EditorState{ single_line: true, max_lines: 1, placeholder: exclude_placeholder })
	cx.retain(model.id)
	cx.strong_refs[id] = 1
	mut subscriptions := []u64{}
	for kind, source in {
		SubscriptionKind.model: model.id
		.query_editor:          query_editor
		.results_editor:        results_editor
		.results_observe:       results_editor
		.results_focus:         results_editor
		.results_search:        results_editor
		.include_editor:        include_editor
		.exclude_editor:        exclude_editor
		.view_focus:            id
	} {
		subscriptions << cx.subscribe(kind, source, id)
	}
	cx.views[id] = ViewState{
		id:                 id
		workspace_id:       workspace_id
		model_id:           model.id
		query_editor:       query_editor
		replacement_editor: replacement_editor
		results_editor:     results_editor
		include_editor:     include_editor
		exclude_editor:     exclude_editor
		search_options:     options
		filters_enabled:    filters_enabled
		search_id:          model_state.search_id
		subscriptions:      subscriptions
	}
	// Loading regex syntax is detached and weak: failure is logged and release
	// makes the eventual callback inert, just as GPUI's weak entity update does.
	cx.start_operation(id, NativeRequest{
		kind:        .load_regex_language
		weak_target: id
		view_id:     id
		project_id:  model_state.project_id
		message:     'regex'
		retained:    [model_state.project_id]
	}, false)
	view.entity_changed(mut cx)
	return view
}

pub fn (view ProjectSearchView) get_matches(cx &SearchContext) []AnchorRange {
	state := cx.view(view.id) or { return []AnchorRange{} }
	model := cx.model(state.model_id) or { return []AnchorRange{} }
	return model.match_ranges.clone()
}

pub fn (view ProjectSearchView) open_text_finder(mut cx SearchContext) ?u64 {
	state := cx.view(view.id) or { return none }
	return cx.start_operation(view.id, NativeRequest{
		kind:        .open_text_finder
		weak_target: view.id
		view_id:     view.id
		model_id:    state.model_id
		retained:    [view.id]
	}, false)
}

pub fn (view ProjectSearchView) current_settings(cx &SearchContext) ProjectSearchSettings {
	state := cx.view(view.id) or { return ProjectSearchSettings{} }
	return ProjectSearchSettings{ search_options: state.search_options, filters_enabled: state.filters_enabled }
}

fn (view ProjectSearchView) save_active_settings(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	model := cx.model(state.model_id) or { return }
	cx.active_settings[model.project_id] = view.current_settings(cx)
}

pub fn (view ProjectSearchView) toggle_filters(mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	state.filters_enabled = !state.filters_enabled
	cx.views[view.id] = state
	view.save_active_settings(mut cx)
}

pub fn (view ProjectSearchView) set_search_option_enabled(option SearchOptions, enabled bool, mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	if state.search_options.has(option) != enabled { view.toggle_search_option(option, mut cx) }
}

pub fn (view ProjectSearchView) toggle_search_option(option SearchOptions, mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	state.search_options.toggle(option)
	cx.views[view.id] = state
	view.save_active_settings(mut cx)
	view.adjust_query_regex_language(mut cx)
}

pub fn (view ProjectSearchView) toggle_replace(mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	state.replace_enabled = !state.replace_enabled
	focus_id := if state.replace_enabled { state.replacement_editor } else { state.query_editor }
	cx.views[view.id] = state
	cx.focus(focus_id)
	cx.notify_view(view.id)
}

pub fn (view ProjectSearchView) toggle_filters_ui(mut cx SearchContext) {
	view.toggle_filters(mut cx)
	state := cx.view(view.id) or { return }
	cx.notify(state.include_editor)
	cx.notify(state.exclude_editor)
	model := cx.model(state.model_id) or { return }
	if cx.settings.search_on_type && model.active_query != none && !view.is_dirty(cx) {
		view.search(.refresh, mut cx)
	}
	cx.window_refreshes++
	cx.notify_view(view.id)
}

pub fn (view ProjectSearchView) toggle_search_option_ui(option SearchOptions, mut cx SearchContext) {
	view.toggle_search_option(option, mut cx)
	cx.notify_view(view.id)
}

pub fn (view ProjectSearchView) toggle_opened_only(mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	state.included_opened_only = !state.included_opened_only
	cx.views[view.id] = state
}

pub fn (view ProjectSearchView) replacement(cx &SearchContext) string {
	state := cx.view(view.id) or { return '' }
	editor := cx.editor(state.replacement_editor) or { return '' }
	return editor.text.clone()
}

pub fn (view ProjectSearchView) replace_next(mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	model := cx.model(state.model_id) or { return }
	if model.pending_search != none {
		state.pending_replace_next = model.phase == .confirmed
		cx.views[view.id] = state
		return
	}
	state.pending_replace_next = false
	cx.views[view.id] = state.clone()
	if last := model.last_search_query_text {
		if view.search_query_text(cx) != last {
			// The text changed; restart searching and leave replacement for a
			// subsequent command, exactly as the source's early return does.
			view.search(.manual, mut cx)
			return
		}
	}
	if model.match_ranges.len == 0 { return }
	index := state.active_match_index or { return }
	mut query := model.active_query or { return }
	view.confirm_active_search(mut cx)
	query.replacement = view.replacement(cx)
	if index >= 0 && index < model.match_ranges.len {
		response := cx.host.editor_operation(&EditorOperation{
			kind:       .replace_one
			editor_id:  state.results_editor
			project_id: model.project_id
			query:      query
			ranges:     [model.match_ranges[index].clone()]
		}) or {
			cx.logs << err.msg()
			return
		}
		cx.apply_editor_reply(state.results_editor, &response)
	}
	view.select_match(.next, mut cx)
}

pub fn (view ProjectSearchView) replace_all(mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	mut model := cx.model(state.model_id) or { return }
	if model.pending_search != none {
		state.pending_replace_all = model.phase == .confirmed
		cx.views[view.id] = state
		return
	}
	query_text := view.search_query_text(cx)
	if model.last_search_query_text != ?string(query_text) {
		view.search(.manual, mut cx)
		latest_model := cx.model(state.model_id) or { return }
		mut latest := cx.view(view.id) or { return }
		latest.pending_replace_all = latest_model.pending_search != none
		cx.views[view.id] = latest
		return
	}
	state.pending_replace_all = false
	cx.views[view.id] = state.clone()
	if state.active_match_index == none { return }
	mut query := model.active_query or { return }
	query.replacement = view.replacement(cx)
	view.confirm_active_search(mut cx)
	// Temporarily take the canonical match vector while the synchronous
	// editor transaction runs. Restore it even if the external adapter fails.
	ranges := model.match_ranges.clone()
	model.match_ranges.clear()
	cx.models[model.id] = model.clone()
	if ranges.len == 0 { return }
	response := cx.host.editor_operation(&EditorOperation{
		kind:       .replace_all
		editor_id:  state.results_editor
		project_id: model.project_id
		query:      query
		ranges:     ranges.clone()
	}) or {
		model.match_ranges = ranges.clone()
		cx.models[model.id] = model
		cx.logs << err.msg()
		return
	}
	cx.apply_editor_reply(state.results_editor, &response)
	mut latest_model := cx.model(state.model_id) or { return }
	latest_model.match_ranges = ranges
	cx.models[state.model_id] = latest_model
}

fn (mut cx SearchContext) apply_editor_reply(editor_id u64, response &EditorReply) {
	mut editor := cx.editor(editor_id) or { return }
	editor.dirty = response.dirty
	editor.conflict = response.conflict
	if selection := response.selection { editor.selection = selection.clone() }
	if head := response.selection_head { editor.selection_head = head.clone() }
	cx.editors[editor_id] = editor
	for buffer in response.buffers {
		if cx.alive(buffer.id) { cx.buffers[buffer.id] = buffer.clone() }
	}
}

pub fn (view ProjectSearchView) toggle_all_search_results(mut cx SearchContext) {
	view.update_results_visibility(mut cx)
}

pub fn (view ProjectSearchView) update_results_visibility(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	mut editor := cx.editor(state.results_editor) or { return }
	editor.folded = !editor.folded
	cx.emit(NativeEffect{ kind: if editor.folded { 'editor.fold_all' } else { 'editor.unfold_all' }, entity_id: editor.id })
	cx.editors[state.results_editor] = editor
	cx.notify_view(view.id)
}

pub fn (view ProjectSearchView) prompt_to_save_if_dirty_then_search(mut cx SearchContext) ?u64 {
	state := cx.view(view.id) or { return none }
	editor := cx.editor(state.results_editor) or { return none }
	will_autosave := editor.can_autosave && editor.autosave_on_close
	skip := if cx.workspace(state.workspace_id) != none { editor.skip_save_on_close } else { false }
	if !skip && !will_autosave && editor.dirty {
		return cx.start_operation(view.id, NativeRequest{
			kind:        .prompt
			weak_target: view.id
			view_id:     view.id
			message:     'Project search buffer contains unsaved edits. Do you want to save it?'
			choices:     ['Save', "Don't Save", 'Cancel']
		}, true)
	}
	view.search(.manual, mut cx)
	return none
}

pub fn (view ProjectSearchView) search(mode SearchMode, mut cx SearchContext) {
	buffers := view.open_buffers_for_search(cx)
	signature := view.search_signature_for(view.open_buffers_for_search(cx), cx)
	view.search_with_signature(mode, signature, buffers, mut cx)
}

pub fn (view ProjectSearchView) search_with_signature(mode SearchMode, signature SearchSignature, open_buffers ?[]u64, mut cx SearchContext) {
	query := view.build_search_query(open_buffers, mut cx) or { return }
	mut state := cx.view(view.id) or { return }
	state.debounced_search = none
	same_inputs := signature_equal(state.last_search_signature, &signature)
	if !same_inputs {
		state.pending_replace_next = false
		state.pending_replace_all = false
	}
	state.last_search_signature = signature.clone()
	model_id := state.model_id
	cx.views[view.id] = state
	ProjectSearch{ id: model_id }.search(query, mode, same_inputs, mut cx)
}

pub fn (view ProjectSearchView) confirm_active_search(mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	mut model := cx.model(state.model_id) or { return }
	if model.phase == .typing {
		state.search_id = model.search_id
		model.phase = .confirmed
		cx.models[model.id] = model
		model_id := state.model_id
		cx.views[view.id] = state
		ProjectSearch{ id: model_id }.record_search_history(mut cx)
		view.sync_search_results_status(mut cx)
	}
}

pub fn (view ProjectSearchView) sync_search_results_status(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	model := cx.model(state.model_id) or { return }
	mut editor := cx.editor(state.results_editor) or { return }
	pending := model.pending_search != none
	editor.status = SearchResultsStatus{
		pending:         pending
		results_stale:   pending && !model.results_refreshed
		query_confirmed: model.phase == .confirmed
	}
	cx.editors[state.results_editor] = editor
}

// Signatures describe inputs, not project contents. Revisiting the same input
// retains old results; Enter still requests an unconditional manual refresh.
pub fn (view ProjectSearchView) schedule_search_on_type(mut cx SearchContext) {
	if view.is_dirty(cx) { return }
	mut state := cx.view(view.id) or { return }
	state.debounced_search = DebouncedSearch{ id: cx.allocate_id(), due_ms: cx.now_ms + search_on_type_debounce }
	cx.views[view.id] = state
}

pub fn (view ProjectSearchView) search_signature(cx &SearchContext) SearchSignature {
	return view.search_signature_for(view.open_buffers_for_search(cx), cx)
}

pub fn (view ProjectSearchView) open_buffers_for_search(cx &SearchContext) ?[]u64 {
	state := cx.view(view.id) or { return none }
	if !state.included_opened_only { return none }
	workspace := cx.workspace(state.workspace_id) or { return []u64{} }
	return view.open_buffers(&workspace, cx)
}

pub fn (view ProjectSearchView) search_signature_for(open_buffers ?[]u64, cx &SearchContext) SearchSignature {
	state := cx.view(view.id) or { return SearchSignature{} }
	include := cx.editor(state.include_editor) or { EditorState{} }
	exclude := cx.editor(state.exclude_editor) or { EditorState{} }
	mut ids := ?[]u64(none)
	if state.included_opened_only {
		mut sorted := open_buffers or { []u64{} }
		sorted.sort()
		mut unique := []u64{}
		for id in sorted { if unique.len == 0 || unique.last() != id { unique << id } }
		ids = unique
	}
	return SearchSignature{
		query:                view.search_query_text(cx)
		included_files:       if state.filters_enabled { include.text.clone() } else { '' }
		excluded_files:       if state.filters_enabled { exclude.text.clone() } else { '' }
		options:              state.search_options
		filters_enabled:      state.filters_enabled
		included_opened_only: state.included_opened_only
		opened_buffers:       ids
	}
}

fn signature_equal(previous ?SearchSignature, current &SearchSignature) bool {
	old := previous or { return false }
	return old == *current
}

pub fn (view ProjectSearchView) schedule_search_on_type_for_filter_edit(event EditorEventKind, mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	if event == .edited && cx.settings.search_on_type && state.filters_enabled && view.search_query_text(cx) != '' {
		view.schedule_search_on_type(mut cx)
	}
}

pub fn (view ProjectSearchView) search_query_text(cx &SearchContext) string {
	state := cx.view(view.id) or { return '' }
	editor := cx.editor(state.query_editor) or { return '' }
	return editor.text.clone()
}

pub fn (view ProjectSearchView) build_search_query(open_buffers ?[]u64, mut cx SearchContext) ?SearchQuery {
	mut state := cx.view(view.id) or { return none }
	model := cx.model(state.model_id) or { return none }
	project := cx.project(model.project_id) or { return none }
	text := view.search_query_text(cx)
	mut included := PathMatcher{}
	mut excluded := PathMatcher{}
	// Do not return early: every enabled input panel must receive its error.
	if state.filters_enabled {
		include_editor := cx.editor(state.include_editor) or { return none }
		exclude_editor := cx.editor(state.exclude_editor) or { return none }
		if matcher := view.parse_path_matches(include_editor.text, cx) {
			included = matcher
			clear_panel_error(mut state, .include, mut cx)
		} else {
			mark_panel_error(mut state, .include, err.msg(), mut cx)
		}
		if matcher := view.parse_path_matches(exclude_editor.text, cx) {
			excluded = matcher
			clear_panel_error(mut state, .exclude, mut cx)
		} else {
			mark_panel_error(mut state, .exclude, err.msg(), mut cx)
		}
	}
	// Multiple visible worktrees use full paths for disambiguation; a single
	// worktree uses relative paths. The native compiler receives this decision.
	mut query := SearchQuery{
		text:             text
		included:         included
		excluded:         excluded
		options:          state.search_options
		match_full_paths: project.visible_worktrees > 1
		open_buffers:     open_buffers
	}
	mut valid := true
	if native_id := cx.host.compile_query(&query) {
		query.native_id = native_id
		clear_panel_error(mut state, .query, mut cx)
	} else {
		valid = false
		mark_panel_error(mut state, .query, err.msg(), mut cx)
	}
	has_errors := state.panels_with_errors.len > 0
	cx.views[view.id] = state
	if has_errors || !valid || query.text == '' { return none }
	return query
}

fn clear_panel_error(mut state ViewState, panel InputPanel, mut cx SearchContext) {
	if panel in state.panels_with_errors {
		state.panels_with_errors.delete(panel)
		cx.notify_view(state.id)
	}
}

fn mark_panel_error(mut state ViewState, panel InputPanel, message string, mut cx SearchContext) {
	was_missing := panel !in state.panels_with_errors
	state.panels_with_errors[panel] = message
	if was_missing { cx.notify_view(state.id) }
}

pub fn (view ProjectSearchView) open_buffers(workspace &WorkspaceState, cx &SearchContext) []u64 {
	mut buffers := []u64{}
	for item in workspace.items {
		if editor_id := item.editor_id {
			editor := cx.editor(editor_id) or { continue }
			if buffer := editor.singleton_buffer_id { buffers << buffer }
		}
	}
	return buffers
}

// Read-only path filters for the text finder. Invalid globs fall back to the
// default matcher without changing the view's recorded input errors.
pub fn (view ProjectSearchView) file_path_filters(cx &SearchContext) (PathMatcher, PathMatcher) {
	state := cx.view(view.id) or { return PathMatcher{}, PathMatcher{} }
	if !state.filters_enabled { return PathMatcher{}, PathMatcher{} }
	include := cx.editor(state.include_editor) or { EditorState{} }
	exclude := cx.editor(state.exclude_editor) or { EditorState{} }
	return view.parse_path_matches(include.text, cx) or { PathMatcher{} }, view.parse_path_matches(exclude.text, cx) or { PathMatcher{} }
}

pub fn (view ProjectSearchView) parse_path_matches(text string, cx &SearchContext) !PathMatcher {
	state := cx.view(view.id) or { return error('Project search view has been released') }
	model := cx.model(state.model_id) or { return error('Project search has been released') }
	project := cx.project(model.project_id) or { return error('Project has been released') }
	mut sources := []string{}
	for source in split_glob_patterns(text) {
		trimmed := trim_unicode_whitespace(source)
		if trimmed != '' { sources << trimmed }
	}
	return cx.host.compile_paths(&PathCompileRequest{ sources: sources, path_style: project.path_style })
}

pub fn split_glob_patterns(text string) []string {
	mut patterns := []string{}
	mut start := 0
	mut depth := 0
	mut escaped := false
	// Syntax bytes are ASCII; scanning UTF-8 bytes preserves Rust char_indices
	// slice boundaries because a multibyte continuation cannot equal them.
	for index, character in text.bytes() {
		if escaped {
			escaped = false
			continue
		}
		match character {
			`\\` { escaped = true }
			`{` { depth++ }
			`}` {
				if depth > 0 { depth-- }
			}
			`,` {
				if depth == 0 {
					patterns << text[start..index].clone()
					start = index + 1
				}
			}
			else {}
		}
	}
	patterns << text[start..].clone()
	return patterns
}

pub fn (seed QuerySeed) into_query(options SearchOptions) string {
	if seed.query_syntax || !options.has(.regex) { return seed.text.clone() }
	return escape_regex(seed.text)
}

pub fn escape_regex(text string) string {
	mut result := ''
	for character in text.runes() {
		if character in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`,
			`#`, `&`, `-`, `~`] {
			result += '\\'
		}
		result += character.str()
	}
	return result
}

pub fn (view ProjectSearchView) select_match(direction Direction, mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	index := state.active_match_index or { return }
	ranges := view.get_matches(cx)
	if ranges.len == 0 { return }
	if !cx.settings.search_wrap && ((direction == .next && index + 1 >= ranges.len) || (direction == .prev && index == 0)) {
		cx.emit(NativeEffect{ kind: 'search.no_more_matches', entity_id: view.id })
		return
	}
	response := cx.host.match_index(&MatchNavigation{
		editor_id:     state.results_editor
		ranges:        ranges.clone()
		current_index: index
		direction:     direction
	}) or {
		cx.logs << err.msg()
		return
	}
	new_index := response.index or { return }
	if new_index < 0 || new_index >= ranges.len {
		cx.logs << 'Native match index is outside the search result vector'
		return
	}
	range := ranges[new_index].clone()
	cx.emit(NativeEffect{ kind: 'editor.unfold_ranges', entity_id: state.results_editor, ranges: [range.clone()], flag: true })
	scroll := if cx.settings.center_on_match { ScrollKind.center } else { ScrollKind.fit }
	cx.select_range(state.results_editor, range, scroll, true)
	view.highlight_matches(ranges, new_index, mut cx)
}

pub fn (view ProjectSearchView) focus_query_editor(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	mut editor := cx.editor(state.query_editor) or { return }
	editor.text_selection = BufferRange{ end: editor.text.len }
	editor.text_selection_reversed = false
	cx.editors[state.query_editor] = editor
	cx.focus(state.query_editor)
}

pub fn (view ProjectSearchView) adopt_text_finder_state(options SearchOptions, active_query ?SearchQuery, mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	state.search_options = options
	model_id := state.model_id
	cx.views[view.id] = state
	view.adjust_query_regex_language(mut cx)
	if query := active_query {
		mut model := cx.model(model_id) or { return }
		for buffer in query.buffer_ids() { cx.retain(buffer) }
		for buffer in model.query_buffer_ids() { cx.release(buffer) }
		model.active_query = query.clone()
		model.last_search_query_text = query.text.clone()
		model.phase = .confirmed
		// Text finder searched Project directly, so force the view to select
		// the first result by advancing the model's otherwise unchanged ID.
		model.search_id++
		cx.models[model_id] = model
		view.set_search_editor(.query, query.text, mut cx)
		mut latest := cx.view(view.id) or { return }
		latest.last_search_signature = view.search_signature(cx)
		cx.views[view.id] = latest
		view.focus_results_editor(mut cx)
	} else {
		view.focus_query_editor(mut cx)
	}
	view.entity_changed(mut cx)
}

pub fn (view ProjectSearchView) set_query(query string, mut cx SearchContext) {
	view.set_search_editor(.query, query.clone(), mut cx)
	state := cx.view(view.id) or { return }
	if cx.settings.use_smartcase_search && query != '' && state.search_options.has(.case_sensitive) != contains_uppercase(query) {
		view.toggle_search_option(.case_sensitive, mut cx)
	}
}

pub fn (view ProjectSearchView) set_search_editor(kind SearchInputKind, text string, mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	editor_id := match kind {
		.query { state.query_editor }
		.include { state.include_editor }
		.exclude { state.exclude_editor }
	}
	cx.set_editor_text(editor_id, text)
	cx.scroll_editor(editor_id, .fit)
}

pub fn (view ProjectSearchView) focus_results_editor(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	mut editor := cx.editor(state.query_editor) or { return }
	head := if editor.text_selection_reversed {
		editor.text_selection.start
	} else {
		editor.text_selection.end
	}
	editor.text_selection = BufferRange{ start: head, end: head }
	editor.text_selection_reversed = false
	editor.scroll = .none
	cx.editors[state.query_editor] = editor
	cx.focus(state.results_editor)
}

pub fn (view ProjectSearchView) entity_changed(mut cx SearchContext) {
	mut state := cx.view(view.id) or { return }
	model := cx.model(state.model_id) or { return }
	phase := model.phase
	concluded_no_results := model.search_state.no_results_so_far()
	results_stale := model.pending_search != none && !model.results_refreshed
	preserve_view := phase == .typing || results_stale
	ranges := model.match_ranges.clone()
	view.sync_search_results_status(mut cx)
	if phase == .typing && ranges.len > 0 {
		editor := cx.editor(state.results_editor) or { return }
		if editor.selection != ?AnchorRange(ranges[0]) {
			cx.select_range(state.results_editor, ranges[0].clone(), .none, false)
		}
	}
	if ranges.len == 0 {
		state.active_match_index = none
		if !results_stale {
			mut editor := cx.editor(state.results_editor) or { return }
			editor.highlights.clear()
			cx.editors[state.results_editor] = editor
			cx.emit(NativeEffect{ kind: 'editor.clear_project_search_highlights', entity_id: state.results_editor })
			if concluded_no_results { cx.scroll_editor(state.results_editor, .top) }
		}
		cx.views[view.id] = state.clone()
	} else {
		state.active_match_index = 0
		cx.views[view.id] = state.clone()
		view.update_match_index(mut cx)
		// While typing, keep the old view search_id. Premature advancement
		// would suppress first-match selection after a confirmed replacement.
		if !preserve_view {
			is_new := state.search_id != model.search_id
			mut latest := cx.view(view.id) or { return }
			latest.search_id = model.search_id
			cx.views[view.id] = latest
			if is_new {
				cx.select_range(state.results_editor, ranges[0].clone(), .none, true)
				cx.scroll_editor(state.results_editor, .top)
				if phase == .confirmed && cx.focused_id == state.query_editor {
					view.focus_results_editor(mut cx)
				}
			}
		}
	}
	cx.emit_view(view.id, .update_tab, .other)
	cx.notify_view(view.id)
	latest_model := cx.model(state.model_id) or { return }
	latest_view := cx.view(view.id) or { return }
	if latest_model.pending_search == none {
		if latest_view.pending_replace_all {
			view.replace_all(mut cx)
		} else if latest_view.pending_replace_next {
			view.replace_next(mut cx)
		}
	}
}

pub fn (view ProjectSearchView) update_match_index(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	editor := cx.editor(state.results_editor) or { return }
	model := cx.model(state.model_id) or { return }
	head := if explicit_head := editor.selection_head {
		?Anchor(explicit_head.clone())
	} else if selection := editor.selection {
		?Anchor(selection.end.clone())
	} else {
		?Anchor(none)
	}
	mut index := ?int(none)
	if model.match_ranges.len > 0 {
		response := cx.host.match_index(&MatchNavigation{
			editor_id: state.results_editor
			ranges:    model.match_ranges.clone()
			head:      head
		}) or {
			cx.logs << err.msg()
			return
		}
		index = response.index
		if value := index {
			if value < 0 || value >= model.match_ranges.len {
				cx.logs << 'Native active match index is invalid'
				return
			}
		}
	}
	view.highlight_matches(model.match_ranges.clone(), index, mut cx)
	if state.active_match_index != index {
		mut latest := cx.view(view.id) or { return }
		latest.active_match_index = index
		cx.views[view.id] = latest
		cx.notify_view(view.id)
	}
}

pub fn (view ProjectSearchView) highlight_matches(ranges []AnchorRange, active_index ?int, mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	mut editor := cx.editor(state.results_editor) or { return }
	mut highlights := []Highlight{}
	for index, range in ranges {
		highlights << Highlight{ range: range.clone(), active: active_index == ?int(index) }
	}
	editor.highlights = highlights
	cx.editors[state.results_editor] = editor
}

pub fn (view ProjectSearchView) has_matches(cx &SearchContext) bool {
	state := cx.view(view.id) or { return false }
	return state.active_match_index != none
}

pub fn (view ProjectSearchView) border_color_for(panel InputPanel, cx &SearchContext) string {
	state := cx.view(view.id) or { return 'border' }
	return if panel in state.panels_with_errors { 'error' } else { 'border' }
}

pub fn (view ProjectSearchView) move_focus_to_results(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	if cx.focused_id != state.results_editor && view.get_matches(cx).len > 0 {
		cx.stop_propagation()
		view.focus_results_editor(mut cx)
	}
}

pub fn (view ProjectSearchView) adjust_query_regex_language(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	mut editor := cx.editor(state.query_editor) or { return }
	if state.search_options.has(.regex) {
		if language := state.regex_language { editor.language = language }
	} else {
		editor.language = none
	}
	cx.editors[state.query_editor] = editor
}

fn missing_match_index(_ &MatchNavigation) !MatchIndexReply {
	return error('Native Editor match navigation adapter is unavailable')
}
