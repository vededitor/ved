// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

import sync.arc

pub fn (mut editor Editor) set_completion_provider(providers []Provider) {
	assert providers.len <= 1
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.provider = providers
}

pub fn (mut editor Editor) set_show_completions_on_input(value ?bool) {
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.show_completions_on_input_override = value
}

pub fn (editor &Editor) text_layout_details() TextLayoutDetails {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	state := guard.get()
	api := state.api.borrow()
	style := if state.style.len > 0 {
		state.style[0].clone()
	} else {
		api.create_style(&state.context)
	}
	return TextLayoutDetails{
		text_system:            api.text_system(&state.context)
		editor_style:           style
		rem_size:               api.rem_size(&state.context)
		scroll_anchor:          api.shared_scroll_anchor(&state.context)
		visible_rows:           api.visible_rows(&state.context)
		vertical_scroll_margin: api.vertical_scroll_margin(&state.context)
	}
}

pub fn (mut editor Editor) show_word_completions() {
	editor.open_or_update_completions_menu(MenuSource{ kind: .words, ignore_threshold: true }, none, false)
}

pub fn (mut editor Editor) show_completions() {
	editor.open_or_update_completions_menu(none, none, false)
}

fn (editor &Editor) read_only() bool {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	return guard.get().read_only
}

pub fn (mut editor Editor) confirm_completion(item_index ?int) ?Task {
	if editor.read_only() { return none }
	return editor.do_completion(item_index, .complete)
}

pub fn (mut editor Editor) confirm_completion_insert() ?Task {
	if editor.read_only() { return none }
	return editor.do_completion(none, .complete_with_insert)
}

pub fn (mut editor Editor) confirm_completion_replace() ?Task {
	if editor.read_only() { return none }
	return editor.do_completion(none, .complete_with_replace)
}

pub fn (mut editor Editor) compose_completion(item_index ?int) ?Task {
	return editor.do_completion(item_index, .compose)
}

pub fn (editor &Editor) has_visible_completions_menu() bool {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	state := guard.get()
	return !state.edit_prediction_preview_active && state.completion_menu.len > 0 && state.completion_menu[0].visible
}

pub fn (mut editor Editor) trigger_completion_on_input(text &string, trigger_in_words bool) {
	mut guard := read_recover(&editor.cell)
	state := guard.get()
	words := state.completion_menu.len > 0 && state.completion_menu[0].source.kind == .words
	guard.drop()
	if words {
		editor.open_or_update_completions_menu(MenuSource{ kind: .words, ignore_threshold: false }, none, trigger_in_words)
	} else {
		trigger := if text.len > 0 { ?string(text.clone()) } else { ?string(none) }
		editor.open_or_update_completions_menu(none, trigger, trigger_in_words)
	}
}

pub fn (editor &Editor) is_lsp_relevant(file ?BufferFile) bool {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	state := guard.get()
	if state.project.len == 0 { return false }
	buffer_file := file or { return false }
	if !buffer_file.project_file { return false }
	entry_id := buffer_file.entry_id or { return false }
	mut worktree := state.api.borrow().worktree_for_id(&state.project[0], buffer_file.worktree_id) or { return false }
	defer { worktree.drop() }
	entry := state.api.borrow().entry_for_id(&worktree, entry_id) or { return false }
	return !entry.ignored
}

pub fn (editor &Editor) visible_buffers() []Entity {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	state := guard.get()
	mut snapshot := state.api.borrow().multi_snapshot(&state.context)
	defer { snapshot.drop() }
	range := state.api.borrow().visible_range(&state.context, &snapshot)
	ranges := snapshot.borrow().range_to_buffer_ranges(range)
	defer { drop_owned(ranges) }
	mut result := []Entity{}
	for item_index in 0 .. ranges.len {
		item := &ranges[item_index]
		if item.offset_range.start == item.offset_range.end { continue }
		if value := state.api.borrow().buffer_for_id(&state.context, item.snapshot.borrow().remote_id()) {
			result << value
		}
	}
	return result
}

pub fn (editor &Editor) visible_buffer_ranges() []VisibleRange {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	state := guard.get()
	mut snapshot := state.api.borrow().multi_snapshot(&state.context)
	defer { snapshot.drop() }
	range := state.api.borrow().visible_range(&state.context, &snapshot)
	ranges := snapshot.borrow().range_to_buffer_ranges(range)
	defer { drop_owned(ranges) }
	mut result := []VisibleRange{}
	for item_index in 0 .. ranges.len {
		item := &ranges[item_index]
		if item.offset_range.start == item.offset_range.end { continue }
		result << VisibleRange{ snapshot: item.snapshot.clone(), offset_range: item.offset_range, excerpt_range: item.excerpt_range }
	}
	return result
}

pub fn (editor &Editor) with_completions_menu_matching_id[R](id u64, callback MenuCallback[R]) R {
	// Rust FnOnce consumes its callback and releases captured owners after the call.
	mut owned_callback := callback
	defer { drop_owned(owned_callback) }
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.completion_menu.len == 0 || state.completion_menu[0].id != id {
		return owned_callback.without_menu()
	}
	return owned_callback.with_menu(mut state.completion_menu[0])
}

pub fn completion_query(snapshot &Snapshot, position Anchor) ?string {
	offset := snapshot.borrow().offset(position)
	word := snapshot.borrow().surrounding_word(position, true)
	if offset > word.range.start && word.is_word {
		return snapshot.borrow().text(ByteRange{word.range.start, offset})
	}
	return none
}

fn clone_providers(values &[]Provider) []Provider {
	mut result := []Provider{}
	for index in 0 .. values.len { result << (*values)[index].clone() }
	return result
}

fn hide_menu(mut state EditorState) bool {
	was_open := state.completion_menu.len > 0 || state.code_actions.len > 0
	state.completion_menu = []Menu{}
	state.code_actions = []Entity{}
	state.api.borrow().effect(&state.context, Effect{ kind: .hide_context_menu })
	return was_open
}

pub fn (mut editor Editor) open_or_update_completions_menu(requested_source ?MenuSource, trigger ?string, trigger_in_words bool) {
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.pending_rename { return }
	mut completions_source := ?MenuSource(none)
	if state.completion_menu.len > 0 { completions_source = state.completion_menu[0].source }
	mut multi := state.api.borrow().multi_snapshot(&state.context)
	defer { multi.drop() }
	is_choices := if source := completions_source { source.kind == .snippet_choices } else { false }
	selection := state.newest_selection() or { return }
	// Typically `start` == `end`, but with snippet tabstop choices the default choice is
	// inserted and selected. To handle that case, the start of the selection is used so that
	// the menu starts with all choices.
	position := multi.borrow().bias_right(if is_choices {
		selection.start
	} else {
		selection.head()
	})
	if position.diff_base { return }
	multi_position := multi.borrow().anchor_before(position)
	mapped := multi.borrow().map_anchor(multi_position) or { return }
	defer { drop_owned(mapped) }
	buffer_position := mapped.anchor
	mut buffer := state.api.borrow().buffer_for_id(&state.context, buffer_position.buffer_id) or { return }
	defer { buffer.drop() }
	mut buffer_snapshot := state.api.borrow().buffer_snapshot(&buffer)
	defer { buffer_snapshot.drop() }
	menu_is_open := state.completion_menu.len > 0
	language := buffer_snapshot.borrow().language_at(buffer_position)
	language_settings := multi.borrow().settings_at(multi_position)
	completion_settings := language_settings.completions
	show_on_input := state.show_completions_on_input_override or { language_settings.show_completions_on_input }
	if !menu_is_open && trigger != none && !show_on_input { return }
	query := completion_query(&multi, multi_position)
	multi.drop()
	// Hide the current completions menu when query is empty. Without this, cached
	// completions from before the trigger char may be reused (#32774).
	if query == none && menu_is_open && !is_choices { hide_menu(mut state) }
	mut ignore_threshold := false
	mut providers := []Provider{}
	defer { drop_owned(providers) }
	if source := requested_source {
		match source.kind {
			.normal { providers = clone_providers(&state.provider) }
			.words { ignore_threshold = source.ignore_threshold }
			.snippet_choices, .snippets_only {
				message := 'bug: SnippetChoices requested_source is not handled'
				state.api.borrow().log_error(&message)
			}
		}
	} else {
		providers = clone_providers(&state.provider)
	}
	sort_completions := providers.len > 0 && providers[0].borrow().sort_completions()
	filter_completions := providers.len == 0 || providers[0].borrow().filter_completions()
	was_snippets_only := if source := completions_source {
		source.kind == .snippets_only
	} else {
		false
	}
	if state.completion_menu.len > 0 {
		if filter_completions {
			pending := state.api.borrow().filter_existing_menu(&state.completion_menu[0], query or { '' }, buffer_position, &buffer, clone_providers(&providers))
			filter_job := FilterJob{ api: state.api.clone(), editor: editor.downgrade(), id: state.completion_menu[0].id, providers: clone_providers(&providers), pending: pending }
			filter_task := state.api.borrow().spawn(filter_job)
			state.completion_menu[0].filter_tasks = [arc.new(filter_task)]
		}
		menu := &state.completion_menu[0]
		// When `is_incomplete` is false, no need to re-query completions when the current query
		// is a suffix of the initial query.
		if !menu.is_incomplete && !was_snippets_only {
			// If the new query is a suffix of the old query (typing more characters) and
			// the previous result was complete, the existing completions can be filtered.
			//
			// Note that snippet completions are always complete.
			query_matches := if initial := menu.initial_query {
				if current := query { current.starts_with(initial) } else { false }
			} else {
				true
			}
			if query_matches {
				mut positions_match := menu.initial_position == position
				if !positions_match {
					mut current := state.api.borrow().multi_snapshot(&state.context)
					positions_match = current.borrow().offset(menu.initial_position) == current.borrow().offset(position)
					current.drop()
				}
				if positions_match {
					state.completion_tasks = []CompletionTask{}
					return
				}
			}
		}
	}
	word := buffer_snapshot.borrow().surrounding_word(buffer_position, false)
	mut word_replace_range := AnchorRange{buffer_position, buffer_position}
	mut word_to_exclude := ?string(none)
	if word.is_word {
		word_to_exclude = buffer_snapshot.borrow().text(word.range)
		word_replace_range = AnchorRange{buffer_snapshot.borrow().anchor_at(word.range.start, .left), buffer_snapshot.borrow().anchor_at(buffer_snapshot.borrow().offset(buffer_position), .right)}
	}
	show_documentation := buffer_snapshot.borrow().settings_at(buffer_position).show_completion_documentation
	// The document can be large, so stay in reasonable bounds when searching for words,
	// otherwise completion pop-up might be slow to appear.
	buffer_row := buffer_snapshot.borrow().point_at(buffer_position).row
	min_row := if buffer_row > 5000 { buffer_row - 5000 } else { u32(0) }
	min_search := buffer_snapshot.borrow().clip_point(Point{min_row, 0}, .left)
	mut max_point := Point{buffer_row + 5000, 0}
	buffer_max := buffer_snapshot.borrow().max_point()
	if max_point.row > buffer_max.row || (max_point.row == buffer_max.row && max_point.column > buffer_max.column) {
		max_point = buffer_max
	}
	max_search := buffer_snapshot.borrow().clip_point(max_point, .right)
	word_search_range := ByteRange{buffer_snapshot.borrow().point_to_offset(min_search), buffer_snapshot.borrow().point_to_offset(max_search)}
	mut skip_digits := true
	if value := query {
		for character in value.runes() {
			if character >= `0` && character <= `9` {
				skip_digits = false
				break
			}
		}
	}
	load_provider := providers.len > 0 && if value := trigger {
		providers[0].is_completion_trigger(&buffer, buffer_position, &value, trigger_in_words)
	} else {
		true
	}
	mut provider_responses := ready_operation(OperationOutput{})
	if providers.len > 0 && load_provider {
		mut trigger_character := ?string(none)
		if value := trigger {
			triggers := buffer_snapshot.borrow().completion_triggers()
			if value in triggers { trigger_character = value.clone() }
		}
		context := CompletionContext{ trigger_kind: if trigger_character != none {
			.trigger_character
		} else {
			.invoked
		}, trigger_character: trigger_character }
		provider_responses = providers[0].completions(&buffer, buffer_position, context, &state.context)
	}
	force_words := if source := requested_source {
		source.kind == .words && source.ignore_threshold
	} else {
		false
	}
	// check whether word has at least `words_min_length` characters
	query_length := if value := query { value.runes().len } else { 0 }
	load_words := state.word_completions_enabled && (force_words || (load_provider && completion_settings.words != .disabled && (ignore_threshold || query_length >= completion_settings.words_min_length)))
	mut words := ready_operation(OperationOutput{})
	if load_words {
		words = state.api.borrow().words(buffer_snapshot.clone(), word_search_range, skip_digits)
	}
	mut snippets := ready_operation(OperationOutput{})
	if providers.len > 0 && providers[0].borrow().show_snippets() && state.project.len > 0 {
		work := state.api.borrow().snippet_work(&state.project[0], &buffer, buffer_position)
		mut word_trigger := false
		if value := trigger {
			word_trigger = value.len > 0
			for character in value.runes() {
				if !work.classifier.is_word(character) {
					word_trigger = false
					break
				}
			}
		}
		requires_strong_match := !menu_is_open && !trigger_in_words && word_trigger
		load_snippets := !requires_strong_match || if value := query {
			has_strong_snippet_prefix_match(&work.scopes, &work.classifier, &work.unicode, &value)
		} else {
			false
		}
		if load_snippets {
			snippets = state.api.borrow().background_snippets(SnippetJob{ work: work })
		} else {
			drop_owned(work)
		}
	}
	id := state.next_completion_id
	state.next_completion_id++
	job := MenuJob{
		api:                 state.api.clone()
		editor:              editor.downgrade()
		buffer:              buffer.clone()
		id:                  id
		requested_source:    requested_source
		position:            position
		buffer_position:     buffer_position
		query:               query
		word_replace_range:  word_replace_range
		word_to_exclude:     word_to_exclude
		completion_settings: completion_settings
		providers:           clone_providers(&providers)
		provider_responses:  provider_responses
		words:               words
		snippets:            snippets
		load_provider:       load_provider
		sort_completions:    sort_completions
		filter_completions:  filter_completions
		show_documentation:  show_documentation
		language:            language
		snippet_sort_order:  state.api.borrow().editor_settings().snippet_sort_order
	}
	spawned := state.api.borrow().spawn(job)
	state.completion_tasks << CompletionTask{ id: id, task: spawned }
}
