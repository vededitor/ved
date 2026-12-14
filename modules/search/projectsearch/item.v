// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

pub enum EntityType {
	project_search_view
	editor
	other
}

pub struct EntityRef implements IClone {
pub:
	id   u64
	kind EntityType
}

pub fn (view ProjectSearchView) focus_handle() u64 { return view.id }

pub fn (view ProjectSearchView) tab_tooltip_text(cx &SearchContext) string {
	query := view.search_query_text(cx)
	return if query == '' { 'Project Search' } else { query }
}

pub fn (view ProjectSearchView) act_as_type(kind EntityType, mut cx SearchContext) ?EntityRef {
	state := cx.view(view.id) or { return none }
	id := match kind {
		.project_search_view { view.id }
		.editor { state.results_editor }
		.other { return none }
	}
	if !cx.retain(id) { return none }
	return EntityRef{ id: id, kind: kind }
}

pub fn (view ProjectSearchView) as_searchable(mut cx SearchContext) ?EntityRef {
	return view.act_as_type(.editor, mut cx)
}

pub fn (view ProjectSearchView) deactivated(mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	cx.emit(NativeEffect{ kind: 'editor.deactivated', entity_id: state.results_editor })
	cx.editor_event(state.results_editor, .deactivated)
}

pub fn (view ProjectSearchView) tab_icon() string { return 'magnifying_glass' }

pub fn (view ProjectSearchView) tab_content_text(cx &SearchContext) string {
	state := cx.view(view.id) or { return 'Project Search' }
	model := cx.model(state.model_id) or { return 'Project Search' }
	query := model.last_search_query_text or { return 'Project Search' }
	text := query.replace('\n', '')
	if text == '' { return 'Project Search' }
	characters := text.runes()
	max := max_tab_title_len
	if max > 0 && characters.len > max { return characters[..max].string() + '…' }
	return text
}

pub fn (view ProjectSearchView) telemetry_event_text() string { return 'Project Search Opened' }

// Caller callbacks receive stable external model IDs, as Item::for_each_project_item does.
pub fn (view ProjectSearchView) for_each_project_item(cx &SearchContext, callback fn (u64, &ProjectItemRef)) {
	state := cx.view(view.id) or { return }
	model := cx.model(state.model_id) or { return }
	mut seen := []u64{}
	for path in model.excerpts.paths {
		if path.buffer_id !in seen {
			seen << path.buffer_id
			buffer := cx.buffer(path.buffer_id) or { continue }
			callback(path.buffer_id, &ProjectItemRef{ id: path.buffer_id, native_type: 'language.Buffer', project_path: buffer.project_path })
		}
	}
}

pub fn (view ProjectSearchView) active_project_path(cx &SearchContext) ?ProjectPath {
	state := cx.view(view.id) or { return none }
	editor := cx.editor(state.results_editor) or { return none }
	return editor.active_path
}

pub fn (view ProjectSearchView) can_save() bool { return true }

pub fn (view ProjectSearchView) is_dirty(cx &SearchContext) bool {
	state := cx.view(view.id) or { return false }
	editor := cx.editor(state.results_editor) or { return false }
	return editor.dirty
}

pub fn (view ProjectSearchView) has_conflict(cx &SearchContext) bool {
	state := cx.view(view.id) or { return false }
	editor := cx.editor(state.results_editor) or { return false }
	return editor.conflict
}

pub fn (view ProjectSearchView) save(format bool, force_format bool, autosave bool, project_id u64, mut cx SearchContext) !u64 {
	state := cx.view(view.id) or { return error('Project search view has been released') }
	return cx.start_operation(view.id, NativeRequest{
		kind:         .save
		weak_target:  view.id
		view_id:      view.id
		project_id:   project_id
		editor_id:    state.results_editor
		format:       format
		force_format: force_format
		autosave:     autosave
		retained:     [state.results_editor, project_id]
	}, false)
}

pub fn (view ProjectSearchView) save_as() !u64 {
	return error('save_as should not have been called')
}

pub fn (view ProjectSearchView) reload(project_id u64, mut cx SearchContext) !u64 {
	state := cx.view(view.id) or { return error('Project search view has been released') }
	return cx.start_operation(view.id, NativeRequest{
		kind:        .reload
		weak_target: view.id
		view_id:     view.id
		project_id:  project_id
		editor_id:   state.results_editor
		retained:    [state.results_editor, project_id]
	}, false)
}

pub fn (view ProjectSearchView) can_split() bool { return true }

pub fn (view ProjectSearchView) clone_on_split(mut cx SearchContext) !ProjectSearchView {
	state := cx.view(view.id) or { return error('Project search view has been released') }
	model := ProjectSearch{ id: state.model_id }.clone_model(mut cx)!
	cloned := new_project_search_view(state.workspace_id, model, none, mut cx)!
	cx.release(model.id)
	return cloned
}

pub fn (view ProjectSearchView) added_to_workspace(workspace_id u64, mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	cx.emit(NativeEffect{ kind: 'editor.added_to_workspace', entity_id: state.results_editor, other_id: workspace_id })
}

pub fn (view ProjectSearchView) set_nav_history(history_id u64, mut cx SearchContext) {
	state := cx.view(view.id) or { return }
	mut editor := cx.editor(state.results_editor) or { return }
	editor.nav_history = history_id
	cx.editors[state.results_editor] = editor
}

pub fn (view ProjectSearchView) navigate(data NavigationData, mut cx SearchContext) bool {
	state := cx.view(view.id) or { return false }
	response := cx.host.editor_operation(&EditorOperation{
		kind:            .navigate
		editor_id:       state.results_editor
		navigation_data: data
	}) or {
		cx.logs << err.msg()
		return false
	}
	cx.apply_editor_reply(state.results_editor, &response)
	return response.navigated
}

pub fn to_item_events(event &ViewEvent) []ItemEvent {
	return match event.kind {
		.update_tab { [ItemEvent{ kind: .update_breadcrumbs }, ItemEvent{ kind: .update_tab }] }
		.editor_event { [ItemEvent{ kind: .editor_event, editor_event: event.editor_event }] }
		.dismiss { [ItemEvent{ kind: .close_item }] }
		.activate { []ItemEvent{} }
	}
}
