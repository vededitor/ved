// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

pub fn new_project_search_bar(mut cx SearchContext) ProjectSearchBar {
	id := cx.allocate_id()
	cx.strong_refs[id] = 1
	cx.bars[id] = BarState{ id: id }
	return ProjectSearchBar{ id: id }
}

pub fn default_project_search_bar(mut cx SearchContext) ProjectSearchBar {
	return new_project_search_bar(mut cx)
}

fn (bar ProjectSearchBar) active_view(cx &SearchContext) ?ProjectSearchView {
	state := cx.bar(bar.id) or { return none }
	id := state.active_project_search or { return none }
	if cx.view(id) == none { return none }
	return ProjectSearchView{ id: id }
}

pub fn (bar ProjectSearchBar) confirm(mut cx SearchContext) {
	view := bar.active_view(cx) or { return }
	state := cx.view(view.id) or { return }
	if cx.focused_id == state.replacement_editor { return }
	cx.stop_propagation()
	if cx.settings.search_on_type {
		if view.search_query_text(cx) == '' { return }
		mut current := cx.view(view.id) or { return }
		current.debounced_search = none
		cx.views[view.id] = current
		if view.is_dirty(cx) {
			view.prompt_to_save_if_dirty_then_search(mut cx)
		} else {
			view.search(.manual, mut cx)
		}
	} else {
		view.prompt_to_save_if_dirty_then_search(mut cx)
	}
}

pub fn (bar ProjectSearchBar) tab(mut cx SearchContext) { bar.cycle_field(.next, mut cx) }

pub fn (bar ProjectSearchBar) backtab(mut cx SearchContext) { bar.cycle_field(.prev, mut cx) }

pub fn (bar ProjectSearchBar) focus_search(mut cx SearchContext) {
	if view := bar.active_view(cx) { view.focus_query_editor(mut cx) }
}

pub fn (bar ProjectSearchBar) cycle_field(direction Direction, mut cx SearchContext) {
	view := bar.active_view(cx) or { return }
	state := cx.view(view.id) or { return }
	mut fields := [state.query_editor]
	if state.replace_enabled { fields << state.replacement_editor }
	if state.filters_enabled { fields << [state.include_editor, state.exclude_editor] }
	index := fields.index(cx.focused_id)
	if index < 0 { return }
	next := if direction == .next {
		(index + 1) % fields.len
	} else if index == 0 {
		fields.len - 1
	} else {
		(index - 1) % fields.len
	}
	cx.focus(fields[next])
	cx.stop_propagation()
}

pub fn (bar ProjectSearchBar) toggle_search_option(option SearchOptions, mut cx SearchContext) bool {
	if bar.active_view(cx) == none { return false }
	cx.bar_actions << DeferredBarAction{ id: cx.allocate_id(), weak_bar: bar.id, option: option }
	return true
}

pub fn (bar ProjectSearchBar) toggle_opened_only(mut cx SearchContext) bool {
	if bar.active_view(cx) == none { return false }
	cx.bar_actions << DeferredBarAction{ id: cx.allocate_id(), weak_bar: bar.id, opened_only: true }
	return true
}

fn (bar ProjectSearchBar) run_toggle(action &DeferredBarAction, mut cx SearchContext) {
	if !cx.alive(bar.id) { return }
	view := bar.active_view(cx) or {
		cx.notify(bar.id)
		return
	}
	if action.opened_only {
		view.toggle_opened_only(mut cx)
	} else {
		view.toggle_search_option(action.option, mut cx)
	}
	state := cx.view(view.id) or { return }
	model := cx.model(state.model_id) or { return }
	if model.active_query != none {
		if cx.settings.search_on_type && !view.is_dirty(cx) {
			view.search(.refresh, mut cx)
		} else if task := view.prompt_to_save_if_dirty_then_search(mut cx) {
			mut operation := cx.operation(task) or { return }
			operation.notify_bar = bar.id
			cx.operations[task] = operation
			return
		}
	}
	cx.notify(bar.id)
}

pub fn (bar ProjectSearchBar) toggle_replace(mut cx SearchContext) {
	if view := bar.active_view(cx) { view.toggle_replace(mut cx) }
}

pub fn (bar ProjectSearchBar) replace_next(mut cx SearchContext) {
	if view := bar.active_view(cx) { view.replace_next(mut cx) }
}

pub fn (bar ProjectSearchBar) replace_all(mut cx SearchContext) {
	if view := bar.active_view(cx) { view.replace_all(mut cx) }
}

pub fn (bar ProjectSearchBar) toggle_filters(mut cx SearchContext) bool {
	if view := bar.active_view(cx) {
		view.toggle_filters_ui(mut cx)
		cx.notify(bar.id)
		return true
	}
	return false
}

pub fn (bar ProjectSearchBar) is_opened_only_enabled(cx &SearchContext) bool {
	view := bar.active_view(cx) or { return false }
	state := cx.view(view.id) or { return false }
	return state.included_opened_only
}

pub fn (bar ProjectSearchBar) move_focus_to_results(mut cx SearchContext) {
	if view := bar.active_view(cx) {
		view.move_focus_to_results(mut cx)
		cx.notify(bar.id)
	}
}

pub fn (bar ProjectSearchBar) next_history_query(mut cx SearchContext) {
	bar.navigate_history(false, mut cx)
}

pub fn (bar ProjectSearchBar) previous_history_query(mut cx SearchContext) {
	bar.navigate_history(true, mut cx)
}

fn (bar ProjectSearchBar) navigate_history(previous bool, mut cx SearchContext) {
	view := bar.active_view(cx) or { return }
	state := cx.view(view.id) or { return }
	model := cx.model(state.model_id) or { return }
	editors := [state.query_editor, state.include_editor, state.exclude_editor]
	kinds := [SearchInputKind.query, .include, .exclude]
	for index, editor_id in editors {
		if cx.focused_id != editor_id { continue }
		editor := cx.editor(editor_id) or { return }
		if (previous && !editor.history_can_previous) || (!previous && !editor.history_can_next) {
			cx.propagate()
			return
		}
		kind := kinds[index]
		model_handle := ProjectSearch{ id: state.model_id }
		cursor := model_handle.cursor(kind, cx)
		if previous && editor.text == '' {
			current := cx.history_operation(model.project_id, kind, .current, cursor.clone(), '') or {
				cx.logs << err.msg()
				return
			}
			if text := current.text {
				view.set_search_editor(kind, text, mut cx)
				return
			}
		}
		result := cx.history_operation(model.project_id, kind, if previous {
			.previous
		} else {
			.next
		}, cursor, editor.text) or {
			cx.logs << err.msg()
			return
		}
		mut next_cursor := result.cursor.clone()
		mut query := result.text
		if !previous && query == none {
			if draft := next_cursor.draft { query = draft.clone() }
			next_cursor.draft = none
		}
		model_handle.cursor_mut(kind, next_cursor, mut cx)
		if text := query { view.set_search_editor(kind, text, mut cx) }
	}
}

fn (mut cx SearchContext) history_operation(project_id u64, kind SearchInputKind, action HistoryAction, cursor SearchHistoryCursor, text string) !HistoryReply {
	mut project := cx.project(project_id) or { return error('Project has been released') }
	entries := match kind {
		.query { project.query_history.clone() }
		.include { project.include_history.clone() }
		.exclude { project.exclude_history.clone() }
	}
	response := cx.host.history(&HistoryRequest{
		project_id: project_id
		kind:       kind
		action:     action
		entries:    entries
		cursor:     cursor
		text:       text
	})!
	match kind {
		.query { project.query_history = response.entries.clone() }
		.include { project.include_history = response.entries.clone() }
		.exclude { project.exclude_history = response.entries.clone() }
	}
	cx.projects[project_id] = project
	return response
}

pub fn (bar ProjectSearchBar) select_next_match(mut cx SearchContext) {
	if view := bar.active_view(cx) { view.select_match(.next, mut cx) }
}

pub fn (bar ProjectSearchBar) select_prev_match(mut cx SearchContext) {
	if view := bar.active_view(cx) { view.select_match(.prev, mut cx) }
}

pub fn (bar ProjectSearchBar) open_text_finder(mut cx SearchContext) {
	view := bar.active_view(cx) or {
		cx.logs << 'active_project_search was none'
		return
	}
	view.open_text_finder(mut cx)
}

pub fn (bar ProjectSearchBar) set_active_pane_item(item_id ?u64, mut cx SearchContext) ToolbarItemLocation {
	mut state := cx.bar(bar.id) or { return .hidden }
	cx.notify(bar.id)
	if subscription := state.subscription { cx.subscriptions.delete(subscription) }
	if previous := state.active_project_search { cx.release(previous) }
	state.subscription = none
	state.active_project_search = none
	mut location := ToolbarItemLocation.hidden
	if id := item_id {
		if cx.view(id) != none && cx.retain(id) {
			state.active_project_search = id
			state.subscription = cx.subscribe(.toolbar, id, bar.id)
			location = .primary_left
		}
	}
	cx.bars[bar.id] = state
	return location
}

pub fn (bar ProjectSearchBar) dispatch(action Action, mut cx SearchContext) bool {
	match action {
		.confirm { bar.confirm(mut cx) }
		.tab { bar.tab(mut cx) }
		.backtab { bar.backtab(mut cx) }
		.deploy, .focus_search { bar.focus_search(mut cx) }
		.toggle_focus { bar.move_focus_to_results(mut cx) }
		.toggle_filters { bar.toggle_filters(mut cx) }
		.toggle_case_sensitive { bar.toggle_search_option(.case_sensitive, mut cx) }
		.toggle_whole_word { bar.toggle_search_option(.whole_word, mut cx) }
		.toggle_regex { bar.toggle_search_option(.regex, mut cx) }
		.toggle_include_ignored { bar.toggle_search_option(.include_ignored, mut cx) }
		.toggle_opened_only { bar.toggle_opened_only(mut cx) }
		.toggle_replace { bar.toggle_replace(mut cx) }
		.replace_next { bar.replace_next(mut cx) }
		.replace_all { bar.replace_all(mut cx) }
		.select_previous_match { bar.select_prev_match(mut cx) }
		.select_next_match { bar.select_next_match(mut cx) }
		.next_history_query { bar.next_history_query(mut cx) }
		.previous_history_query { bar.previous_history_query(mut cx) }
		.open_text_finder { bar.open_text_finder(mut cx) }
		.toggle_all_search_results {
			if view := bar.active_view(cx) { view.toggle_all_search_results(mut cx) }
		}
		else { return false }
	}
	return true
}

fn missing_history(_ &HistoryRequest) !HistoryReply {
	return error('Native SearchHistory adapter is unavailable')
}
