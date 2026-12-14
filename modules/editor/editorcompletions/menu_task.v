// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

pub struct MenuJob implements Owned {
pub:
	api                 Api
	editor              WeakEditor
	buffer              Entity
	id                  u64
	requested_source    ?MenuSource
	position            Anchor
	buffer_position     Anchor
	query               ?string
	word_replace_range  AnchorRange
	word_to_exclude     ?string
	completion_settings CompletionSettings
	providers           []Provider
	load_provider       bool
	sort_completions    bool
	filter_completions  bool
	show_documentation  bool
	language            ?string
	snippet_sort_order  int
pub mut:
	provider_responses Operation
	words              Operation
	snippets           Operation
}

fn retain_newer_tasks(mut state EditorState, id u64) {
	mut retained := []CompletionTask{}
	state.completion_tasks.reverse_in_place()
	for state.completion_tasks.len > 0 {
		mut item := state.completion_tasks.pop()
		if item.id >= id { retained << item } else { item.task.drop() }
	}
	state.completion_tasks = retained
}

pub fn (mut job MenuJob) run() ! {
	mut start_editor := job.editor.upgrade() or { return }
	mut start_guard := write_recover(&start_editor.cell)
	mut start_state := unsafe { start_guard.get() }
	retain_newer_tasks(mut start_state, job.id)
	start_guard.drop()
	start_editor.drop()

	// TODO: Ideally completions from different sources would be selectively re-queried, so
	// that having one source with `is_incomplete: true` doesn't cause all to be re-queried.
	mut completions := []Completion{}
	mut is_incomplete := false
	mut display_options := ?DisplayOptions(none)
	mut responses := job.provider_responses.wait() or {
		message := err.msg().clone()
		job.api.borrow().log_error(&message)
		drop_owned(message)
		drop_owned(err)
		OperationOutput{}
	}
	defer { drop_owned(responses) }
	if responses.responses.len > 0 {
		responses.responses.reverse_in_place()
		for responses.responses.len > 0 {
			mut response := responses.responses.pop()
			response.completions.reverse_in_place()
			for response.completions.len > 0 { completions << response.completions.pop() }
			is_incomplete = is_incomplete || response.is_incomplete
			if mut options := display_options {
				options.merge(&response.display_options)
				display_options = options
			} else {
				display_options = response.display_options
			}
		}
		if job.completion_settings.words == .fallback {
			job.words = ready_operation(OperationOutput{})
		}
	}
	options := display_options or { DisplayOptions{} }
	mut word_output := job.words.wait()!
	defer { drop_owned(word_output) }
	// The imported words service represents a BTreeMap: retain lexicographic order.
	word_output.words.sort(a.text < b.text)
	for word in word_output.words {
		if excluded := job.word_to_exclude {
			if word.text == excluded { continue }
		}
		mut duplicate := false
		for completion_index in 0 .. completions.len {
			if word.text == completions[completion_index].new_text {
				duplicate = true
				break
			}
		}
		if duplicate { continue }
		completions << Completion{
			replace_range:    job.word_replace_range
			new_text:         word.text.clone()
			label:            SnippetCodeLabel{ text: word.text.clone(), filter_range: SnippetByteRange{0, word.text.len} }
			source:           CompletionSource{ kind: .buffer_word, word_range: word.range, resolved: false }
			insert_text_mode: 1
		}
	}
	mut snippet_output := job.snippets.wait() or {
		drop_owned(err)
		OperationOutput{}
	}
	defer { drop_owned(snippet_output) }
	snippet_output.responses.reverse_in_place()
	for snippet_output.responses.len > 0 {
		mut response := snippet_output.responses.pop()
		defer { drop_owned(response) }
		response.completions.reverse_in_place()
		for response.completions.len > 0 { completions << response.completions.pop() }
	}
	mut menus := []Menu{}
	defer { drop_owned(menus) }
	if completions.len > 0 {
		mut build_editor := job.editor.upgrade() or { return }
		mut build_guard := read_recover(&build_editor.cell)
		state := build_guard.get()
		mut previous_scroll := []Entity{}
		if state.completion_menu.len > 0 {
			previous_scroll << job.api.borrow().menu_scroll_handle(&state.completion_menu[0])
		} else if state.code_actions.len > 0 {
			previous_scroll << job.api.borrow().code_action_scroll_handle(&state.code_actions[0])
		}
		mut list := completion_list(completions)
		defer { list.drop() }
		source := job.requested_source or { MenuSource{ kind: if job.load_provider {
			.normal
		} else {
			.snippets_only
		} } }
		init := MenuInit{
			id:                 job.id
			source:             source
			sort_completions:   job.sort_completions
			show_documentation: job.show_documentation
			position:           job.position
			query:              job.query
			is_incomplete:      is_incomplete
			buffer:             job.buffer.clone()
			completions:        list.clone()
			previous_scroll:    previous_scroll
			display_options:    options
			snippet_sort_order: job.snippet_sort_order
			languages:          job.api.borrow().workspace_languages(&state.context)
			language:           job.language
		}
		defer { drop_owned(init) }
		mut menu := Menu{ id: job.id, source: source, initial_position: job.position, initial_query: job.query, is_incomplete: is_incomplete, buffer: job.buffer.clone(), completions: list.clone(), native: job.api.borrow().create_menu(&init) }
		defer { drop_owned(menu) }
		query := if job.filter_completions { job.query or { '' } } else { '' }
		mut filtering := job.api.borrow().async_filter(&menu, query, job.buffer_position, job.buffer.clone())
		defer { filtering.drop() }
		build_guard.drop()
		build_editor.drop()
		matches := filtering.wait()!
		defer { drop_owned(matches) }

		mut result_editor := job.editor.upgrade() or { return }
		mut result_guard := write_recover(&result_editor.cell)
		mut result_state := unsafe { result_guard.get() }
		// Newer menu already set, so exit.
		if result_state.completion_menu.len > 0 && result_state.completion_menu[0].id > job.id {
			result_guard.drop()
			result_editor.drop()
			return
		}
		// Only valid to take prev_menu because either the new menu is immediately set
		// below, or the menu is hidden.
		if result_state.completion_menu.len > 0 {
			previous := result_state.completion_menu.pop()
			defer { drop_owned(previous) }
			mut position_matches := previous.initial_position == menu.initial_position
			if !position_matches {
				mut current := job.api.borrow().multi_snapshot(&result_state.context)
				position_matches = current.borrow().offset(previous.initial_position) == current.borrow().offset(menu.initial_position)
				current.drop()
			}
			if position_matches {
				// Preserve markdown cache before `set_filter_results` because it will
				// try to populate the documentation cache.
				job.api.borrow().preserve_markdown_cache(&menu, &previous)
			}
		}
		result_state.code_actions = []Entity{}
		installed := job.api.borrow().set_filter_results(&menu, &matches.entries, clone_providers(&job.providers))
		defer { drop_owned(installed) }
		menu.entries = installed.entries.clone()
		menu.selected_item = installed.selected_item
		menu.visible = installed.visible
		result_guard.drop()
		result_editor.drop()
		if menu.visible { menus << menu.clone() }
	}

	mut final_editor := job.editor.upgrade() or { return }
	defer { final_editor.drop() }
	mut final_guard := write_recover(&final_editor.cell)
	defer { final_guard.drop() }
	mut final_state := unsafe { final_guard.get() }
	if job.api.borrow().is_focused(&final_state.context) && menus.len > 0 {
		final_state.completion_menu = [menus[0].clone()]
		menus = []Menu{}
		final_state.code_actions = []Entity{}
		job.api.borrow().effect(&final_state.context, Effect{ kind: .hide_hover })
		if final_state.show_predictions_in_menu {
			job.api.borrow().effect(&final_state.context, Effect{ kind: .update_edit_prediction })
		} else {
			job.api.borrow().effect(&final_state.context, Effect{ kind: .discard_prediction_ignored })
		}
		job.api.borrow().effect(&final_state.context, Effect{ kind: .notify })
		return
	}
	if final_state.completion_tasks.len <= 1 {
		// If there are no more completion tasks and the last menu was empty, we should hide it.
		was_hidden := !hide_menu(mut final_state)
		// If it was already hidden and we don't show edit predictions in the menu,
		// we should also show the edit prediction when available.
		if was_hidden && final_state.show_predictions_in_menu {
			job.api.borrow().effect(&final_state.context, Effect{ kind: .update_edit_prediction })
		}
	}
}
