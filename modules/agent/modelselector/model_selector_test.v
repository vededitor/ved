// vtest vflags: -ownership
module modelselector

import sync.arc

struct TestHost {
mut:
	favorites  []string
	events     []string
	queries    []string
	candidates []SearchCandidate
	footer     bool = true
	next       u64
}

fn cancel_test_task(_ u64) {}

fn (mut host TestHost) task() TaskLease {
	host.next++
	return TaskLease{ id: host.next, cancel: cancel_test_task }
}

fn (mut host TestHost) watch(_ &Selector) ?TaskLease {
	host.events << 'watch'
	return host.task()
}

fn (mut host TestHost) list_models(_ &Selector) TaskLease {
	host.events << 'list'
	return host.task()
}

fn (mut host TestHost) selected_model(_ &Selector) TaskLease {
	host.events << 'selected'
	return host.task()
}

fn (mut host TestHost) observe_settings(_ &Selector) TaskLease { return host.task() }

fn (mut host TestHost) favorite_model_ids(_ &Selector) []string { return host.favorites.clone() }

fn (mut host TestHost) select_model(_ &Selector, id string) { host.events << 'select:${id}' }

fn (mut host TestHost) mark_thread_only(_ &Selector) { host.events << 'thread-only' }

fn (mut host TestHost) toggle_favorite_model(_ &Selector, id string, favorite bool) {
	host.events << 'favorite:${id}:${favorite}'
}

fn (mut host TestHost) should_render_footer(_ &Selector) bool { return host.footer }

fn (mut host TestHost) search(models []AgentModelInfo, candidates []SearchCandidate, query &string) []AgentModelInfo {
	host.queries << query.clone()
	host.candidates = candidates.clone()
	mut result := []AgentModelInfo{}
	for i, model in models {
		if candidates[i].name_with_group.to_lower().contains(query.to_lower()) {
			result << model.clone()
		}
	}
	return result
}

fn (mut host TestHost) notify() { host.events << 'notify' }

fn (mut host TestHost) refresh_picker() { host.events << 'refresh' }

fn (mut host TestHost) set_picker_index(index int, down bool, scroll bool) {
	host.events << 'index:${index}:${down}:${scroll}'
}

fn (mut host TestHost) emit_dismiss() { host.events << 'dismiss' }

fn (mut host TestHost) defer_clear_query() { host.events << 'clear-query' }

fn fixture_model(id string) AgentModelInfo { return AgentModelInfo{ id: id.clone(), name: id } }

fn picker(mut host TestHost) ModelPickerDelegate {
	return new_delegate(arc.new(Selector{ id: 17 }), 8, mut host)
}

fn test_favorites_preserve_group_order_and_deduplicate_ids() {
	models := AgentModelList{
		grouped: true
		groups:  [
			ModelGroup{ name: 'A', models: [fixture_model('one'), fixture_model('two')] },
			ModelGroup{ name: 'B', models: [fixture_model('one'), fixture_model('three')] },
		]
	}
	entries := info_list_to_picker_entries(models, &['one'])
	assert entries.len == 8
	assert entries[0].title == 'Favorite'
	assert entries[1].model.id == 'one' && entries[1].is_favorite
	assert entries[2].title == 'A' && entries[5].title == 'B'
	assert entries[6].model.id == 'one' && entries[6].is_favorite
}

fn test_flat_favorites_and_empty_groups() {
	entries := info_list_to_picker_entries(AgentModelList{
		models: [
			fixture_model('x'),
			fixture_model('y'),
		]
	}, &['y'])
	assert entries.len == 5 && entries[2].title == 'All'
	assert entries[1].model.id == 'y' && entries[3].model.id == 'x'
	assert info_list_to_picker_entries(AgentModelList{}, &[]string{}).len == 0
}

fn test_fuzzy_search_builds_both_candidates_and_removes_empty_groups() {
	mut host := TestHost{}
	result := fuzzy_search(AgentModelList{
		grouped: true
		groups:  [
			ModelGroup{ name: 'Anthropic', models: [fixture_model('Claude')] },
			ModelGroup{ name: 'Google', models: [fixture_model('Gemini')] },
		]
	}, 'google', mut host)
	assert result.groups.len == 1 && result.groups[0].name == 'Google'
	assert host.candidates[0].name == 'Gemini'
	assert host.candidates[0].name_with_group == 'Gemini Google'
}

fn test_refresh_selection_cancels_stale_completion_and_scrolls_highlight() {
	mut host := TestHost{}
	mut state := picker(mut host)
	state.refresh(AgentModelList{ models: [fixture_model('a'), fixture_model('b')] }, fixture_model('a'), mut host)
	state.update_matches('', mut host)
	old := state.refresh_selected_model(mut host)
	new := state.refresh_selected_model(mut host)
	state.finish_selected_model(new, fixture_model('b'), mut host)
	state.finish_selected_model(old, fixture_model('a'), mut host)
	assert state.active_model() or { panic('missing') }.get().id == 'b'
	assert state.selected_index() == 1
	assert 'index:1:false:true' in host.events
}

fn test_confirm_disabled_separator_and_secondary_order() {
	mut host := TestHost{ favorites: ['a'] }
	mut state := picker(mut host)
	state.refresh(AgentModelList{
		models: [fixture_model('a'), AgentModelInfo{ id: 'disabled', disabled: 'Unavailable' }]
	}, none, mut host)
	state.update_matches('', mut host)
	state.set_selected_index(0, mut host)
	assert !state.can_select(0)
	state.confirm(true, mut host)
	assert 'dismiss' !in host.events
	state.set_selected_index(4, mut host)
	state.confirm(false, mut host)
	assert 'dismiss' !in host.events
	state.set_selected_index(1, mut host)
	host.events.clear()
	state.confirm(true, mut host)
	assert host.events == ['thread-only', 'select:a', 'notify', 'dismiss']
}

fn test_cycle_favorites_and_settings_comparison() {
	mut host := TestHost{ favorites: ['b', 'a'] }
	mut state := picker(mut host)
	state.refresh(AgentModelList{ models: [fixture_model('a'), fixture_model('b'), fixture_model('a')] }, none, mut host)
	state.update_matches('', mut host)
	state.cycle_favorite_models(mut host)
	assert state.active_model() or { panic('missing') }.get().id == 'a'
	state.cycle_favorite_models(mut host)
	assert state.active_model() or { panic('missing') }.get().id == 'b'
	state.cycle_favorite_models(mut host)
	assert state.active_model() or { panic('missing') }.get().id == 'a'
	host.events.clear()
	host.favorites = ['a', 'b']
	state.settings_changed(mut host)
	assert host.events.len == 0
	host.favorites = ['a']
	state.settings_changed(mut host)
	assert host.events == ['refresh']
}

fn test_render_hover_footer_and_captured_favorite_owner() {
	mut host := TestHost{}
	mut state := picker(mut host)
	state.refresh(AgentModelList{ models: [AgentModelInfo{ id: 'a', name: 'A', description: 'Details', icon_kind: .named, icon: 'sparkles', cost: '1', is_latest: true }] }, none, mut host)
	state.update_matches('', mut host)
	state.hover_match(0, true, mut host)
	assert state.documentation_aside() or { panic('missing') }.text == 'Details'
	assert state.documentation_aside_index() or { -1 } == 0
	view := state.render_match(0, true) or { panic('missing') }
	assert view.focused && view.entry.model.is_latest
	action := state.favorite_action(0) or { panic('missing') }
	assert state.selector.strong_count() == 2
	action.invoke(mut host)
	assert 'favorite:a:true' in host.events
	state.hover_match(0, false, mut host)
	assert state.documentation_aside() == none
	assert state.render_footer(mut host) or { panic('missing') }.focus_handle == 8
	host.footer = false
	assert state.render_footer(mut host) == none
	state.dismissed(mut host)
	assert host.events.last() == 'clear-query'
}

fn test_selection_clamping_and_picker_configuration() {
	mut host := TestHost{}
	mut value := acp_model_selector(arc.new(Selector{}), 9, mut host)
	assert value.show_scrollbar && value.initial_width_rems == 20
	value.delegate.set_selected_index(99, mut host)
	assert value.delegate.selected_index() == 0
	assert value.delegate.match_count() == 0
	assert name() == 'model selector' && placeholder_text() == 'Select a model…'
}

fn retained_view(mut host TestHost) ModelView {
	mut state := picker(mut host)
	state.refresh(none, fixture_model('retained'), mut host)
	return state.active_model() or { panic('missing') }
}

fn test_active_model_view_retains_storage_after_picker_drop() {
	mut host := TestHost{}
	view := retained_view(mut host)
	assert view.get().id == 'retained'
	assert view.get().name == 'retained'
}
