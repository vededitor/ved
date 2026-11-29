// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

pub fn init(mut cx SearchContext) {
	cx.initialized = true
	cx.active_settings.clear()
	for workspace_id in cx.workspaces.keys() { cx.register_workspace(workspace_id) }
}

pub fn register_workspace_action(workspace_id u64, action Action, mut cx SearchContext) {
	mut workspace := cx.workspace(workspace_id) or { return }
	workspace.registered_actions << WorkspaceAction{ action: action, requires_search: true, bar_callback: true }
	cx.workspaces[workspace_id] = workspace
}

pub fn register_workspace_action_for_present_search(workspace_id u64, action Action, mut cx SearchContext) {
	mut workspace := cx.workspace(workspace_id) or { return }
	workspace.registered_actions << WorkspaceAction{ action: action, requires_search: true }
	cx.workspaces[workspace_id] = workspace
}

fn (mut cx SearchContext) register_workspace(workspace_id u64) {
	mut workspace := cx.workspace(workspace_id) or { return }
	workspace.registered_actions.clear()
	cx.workspaces[workspace_id] = workspace
	for action in [Action.deploy, .focus_search, .toggle_filters, .toggle_case_sensitive,
		.toggle_whole_word, .toggle_regex, .toggle_replace, .select_previous_match, .select_next_match] {
		register_workspace_action(workspace_id, action, mut cx)
	}
	for action in [Action.search_in_new, .toggle_all_search_results, .cancel] {
		register_workspace_action_for_present_search(workspace_id, action, mut cx)
	}
	mut current := cx.workspace(workspace_id) or { return }
	for action in [Action.deploy_search, .new_search, .new_search_in_directory] {
		current.registered_actions << WorkspaceAction{ action: action }
	}
	cx.workspaces[workspace_id] = current
}

pub fn (mut cx SearchContext) dispatch_workspace_action(workspace_id u64, action Action, deployment DeploySearch, directory string) bool {
	mut workspace := cx.workspace(workspace_id) or { return false }
	mut registration := ?WorkspaceAction(none)
	for candidate in workspace.registered_actions {
		if candidate.action == action {
			registration = candidate
			break
		}
	}
	route := registration or { return false }
	if action != .new_search_in_directory && workspace.modal_active {
		if !workspace.can_hide_modal {
			cx.propagate()
			return true
		}
		workspace.modal_active = false
		cx.workspaces[workspace_id] = workspace.clone()
		cx.emit(NativeEffect{ kind: 'workspace.hide_modal', entity_id: workspace_id })
	}
	if route.requires_search {
		bar_id := workspace.bar_id or {
			if !route.bar_callback { cx.propagate() }
			return true
		}
		bar := cx.bar(bar_id) or {
			cx.propagate()
			return true
		}
		if bar.active_project_search == none {
			cx.propagate()
			return true
		}
		if route.bar_callback {
			ProjectSearchBar{ id: bar_id }.dispatch(action, mut cx)
			cx.notify(bar_id)
		} else {
			match action {
				.search_in_new { search_in_new(workspace_id, mut cx) }
				.toggle_all_search_results {
					if active := active_search(workspace_id, cx) {
						active.toggle_all_search_results(mut cx)
					}
				}
				.cancel {
					view_id := bar.active_project_search or { return true }
					view := cx.view(view_id) or { return true }
					if cx.focused_id == view.query_editor {
						ProjectSearchBar{ id: bar_id }.move_focus_to_results(mut cx)
					} else {
						ProjectSearchBar{ id: bar_id }.focus_search(mut cx)
					}
				}
				else {}
			}
			cx.notify(workspace_id)
		}
		return true
	}
	match action {
		.deploy_search { deploy_search(workspace_id, deployment, mut cx) }
		.new_search { new_search(workspace_id, mut cx) }
		.new_search_in_directory { new_search_with_filter(workspace_id, directory, mut cx) }
		else { return false }
	}
	cx.notify(workspace_id)
	return true
}

fn active_search(workspace_id u64, cx &SearchContext) ?ProjectSearchView {
	workspace := cx.workspace(workspace_id) or { return none }
	active := workspace.active_item or { return none }
	for item in workspace.items {
		if item.id == active {
			if view_id := item.view_id {
				if cx.view(view_id) != none {
					return ProjectSearchView{ id: item.view_id or { 0 } }
				}
			}
		}
	}
	return none
}

pub fn (mut cx SearchContext) add_search_to_workspace(workspace_id u64, view ProjectSearchView) ! {
	mut workspace := cx.workspace(workspace_id) or { return error('Workspace has been released') }
	if !cx.retain(view.id) { return error('Project search view has been released') }
	workspace.items << WorkspaceItem{ id: view.id, view_id: view.id, pane_id: workspace.active_pane_id }
	workspace.active_item = view.id
	cx.workspaces[workspace_id] = workspace
	view.added_to_workspace(workspace_id, mut cx)
	cx.activate_workspace_item(workspace_id, view.id)
}

pub fn (mut cx SearchContext) activate_workspace_item(workspace_id u64, item_id u64) {
	mut workspace := cx.workspace(workspace_id) or { return }
	workspace.active_item = item_id
	bar_id := workspace.bar_id
	cx.workspaces[workspace_id] = workspace
	if bar := bar_id { ProjectSearchBar{ id: bar }.set_active_pane_item(item_id, mut cx) }
	cx.emit(NativeEffect{ kind: 'workspace.activate_item', entity_id: workspace_id, other_id: item_id, flag: true })
}

pub fn new_search_with_filter(workspace_id u64, filter string, mut cx SearchContext) {
	workspace := cx.workspace(workspace_id) or { return }
	model := new_project_search(workspace.project_id, workspace_id, mut cx) or {
		cx.logs << err.msg()
		return
	}
	view := new_project_search_view(workspace_id, model, none, mut cx) or {
		cx.release(model.id)
		cx.logs << err.msg()
		return
	}
	cx.release(model.id)
	cx.add_search_to_workspace(workspace_id, view) or {
		cx.logs << err.msg()
		cx.release(view.id)
		return
	}
	mut state := cx.view(view.id) or { return }
	cx.set_editor_text(state.include_editor, filter)
	state.filters_enabled = true
	cx.views[view.id] = state
	view.focus_query_editor(mut cx)
	cx.release(view.id)
}

// Reactivate the first search in the active pane, creating one if absent.
pub fn deploy_search(workspace_id u64, action DeploySearch, mut cx SearchContext) {
	workspace := cx.workspace(workspace_id) or { return }
	mut existing := ?u64(none)
	for item in workspace.items {
		if item.pane_id != workspace.active_pane_id { continue }
		if view := item.view_id {
			existing = view
			break
		}
	}
	existing_or_new_search(workspace_id, existing, action, mut cx)
}

pub fn search_in_new(workspace_id u64, mut cx SearchContext) {
	workspace := cx.workspace(workspace_id) or { return }
	old_view := active_search(workspace_id, cx) or { return }
	state := cx.view(old_view.id) or { return }
	buffers := if state.included_opened_only {
		?[]u64(old_view.open_buffers(&workspace, cx))
	} else {
		?[]u64(none)
	}
	query := old_view.build_search_query(buffers, mut cx) or { return }
	old_model := cx.model(state.model_id) or { return }
	if previous := old_model.active_query {
		cx.set_editor_text(state.query_editor, previous.text.clone())
		mut current := cx.view(old_view.id) or { return }
		current.search_options = previous.options
		cx.views[old_view.id] = current
		old_view.adjust_query_regex_language(mut cx)
	}
	model := new_project_search(workspace.project_id, workspace_id, mut cx) or {
		cx.logs << err.msg()
		return
	}
	model.search(query, .manual, false, mut cx)
	view := new_project_search_view(workspace_id, model, none, mut cx) or {
		cx.release(model.id)
		cx.logs << err.msg()
		return
	}
	cx.release(model.id)
	cx.add_search_to_workspace(workspace_id, view) or { cx.logs << err.msg() }
	cx.release(view.id)
}

pub fn new_search(workspace_id u64, mut cx SearchContext) {
	existing_or_new_search(workspace_id, none, DeploySearch{}, mut cx)
}

pub fn existing_or_new_search(workspace_id u64, existing ?u64, action DeploySearch, mut cx SearchContext) {
	workspace := cx.workspace(workspace_id) or { return }
	mut seed := ?QuerySeed(none)
	if workspace.active_item != none {
		if seed_text := buffer_search_query(workspace_id, cx) {
			seed = QuerySeed{ query_syntax: true, text: seed_text.clone() }
		} else if workspace.query_suggestion != '' {
			seed = QuerySeed{ text: workspace.query_suggestion.clone() }
		}
	}
	mut created := false
	mut view_id := u64(0)
	existing_id := existing or { 0 }
	if existing_id != 0 {
		if cx.view(existing_id) == none { return }
		cx.activate_workspace_item(workspace_id, existing_id)
		view_id = existing_id
	} else {
		settings := cx.settings_for(workspace.project_id)
		model := new_project_search(workspace.project_id, workspace_id, mut cx) or {
			cx.logs << err.msg()
			return
		}
		view := new_project_search_view(workspace_id, model, settings, mut cx) or {
			cx.release(model.id)
			cx.logs << err.msg()
			return
		}
		cx.release(model.id)
		cx.add_search_to_workspace(workspace_id, view) or {
			cx.release(view.id)
			cx.logs << err.msg()
			return
		}
		view_id = view.id
		created = true
	}
	view := ProjectSearchView{ id: view_id }
	mut state := cx.view(view_id) or { return }
	state.replace_enabled = state.replace_enabled || action.replace_enabled
	cx.views[view_id] = state
	if enabled := action.regex { view.set_search_option_enabled(.regex, enabled, mut cx) }
	if enabled := action.case_sensitive {
		view.set_search_option_enabled(.case_sensitive, enabled, mut cx)
	}
	if enabled := action.whole_word { view.set_search_option_enabled(.whole_word, enabled, mut cx) }
	if enabled := action.include_ignored {
		view.set_search_option_enabled(.include_ignored, enabled, mut cx)
	}
	explicit := action.query or { '' }
	if explicit != '' {
		view.set_query(explicit, mut cx)
	} else if query_seed := seed {
		latest := cx.view(view_id) or { return }
		view.set_query(query_seed.into_query(latest.search_options), mut cx)
	}
	if included := action.included_files {
		view.set_search_editor(.include, included, mut cx)
		mut latest := cx.view(view_id) or { return }
		latest.filters_enabled = true
		cx.views[view_id] = latest
	}
	if excluded := action.excluded_files {
		view.set_search_editor(.exclude, excluded, mut cx)
		mut latest := cx.view(view_id) or { return }
		latest.filters_enabled = true
		cx.views[view_id] = latest
	}
	view.focus_query_editor(mut cx)
	if created { cx.release(view_id) }
}

pub fn buffer_search_query(workspace_id u64, cx &SearchContext) ?string {
	workspace := cx.workspace(workspace_id) or { return none }
	if workspace.buffer_search_focused && workspace.buffer_search_query != '' {
		return workspace.buffer_search_query.clone()
	}
	return none
}
