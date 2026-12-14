module gitstashpicker

import sync.arc

fn entry(index int, message string) StashEntry {
	return StashEntry{ index: index, oid: 'oid-' + index.str(), message: message, branch: 'main', timestamp: 42 }
}

fn fake_date(timestamp i64, style &string) string { return *style + ':' + timestamp.str() }

fn fixture(repo &arc.Arc[Repository], workspace &arc.Arc[Workspace], mut runtime Runtime) StashList {
	return new_list(repo.clone(), workspace.downgrade(), 34, arc.new(ListToken{ id: 10 }), arc.new(PickerToken{ id: 20 }), arc.new(FocusToken{ id: 30 }), mut runtime)
}

fn drain_initial(mut list StashList, mut runtime Runtime) {
	initial := runtime.initial_loads.pop_left()
	assert initial.complete(mut list, mut runtime)
	for runtime.match_tasks.len > 0 {
		task := runtime.match_tasks.pop_left()
		assert task.complete(mut list, mut runtime)
	}
}

fn test_initial_load_selection_and_fuzzy_snapshot() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{
		cached: [CachedStash{
			repository_id: 1
			entries:       [
				entry(2, 'feature'),
				entry(7, 'bug fix'),
				entry(9, 'docs'),
			]
		}]
	}
	mut list := fixture(&repo, &workspace, mut runtime)
	assert list.delegate.all_stash_entries == none
	assert list.delegate.placeholder_text() == 'Select a stash…' && name() == 'stash picker'
	drain_initial(mut list, mut runtime)
	assert list.delegate.match_count() == 3 && list.delegate.selected_index() == 0
	list.delegate.set_selected_index(2)
	search := list.delegate.update_matches('#7')
	assert search.complete(mut list, mut runtime)
	assert list.delegate.match_count() == 1 && list.delegate.matches[0].entry.index == 7
	assert list.delegate.selected_index() == 0 && list.delegate.matches[0].positions == [
		0,
		1,
	]
	assert list.delegate.last_query == '#7'
	empty := list.delegate.update_matches('no matching entry')
	assert empty.complete(mut list, mut runtime)
	assert list.delegate.match_count() == 0 && list.delegate.selected_index() == 0
	list.delegate.all_stash_entries = [entry(0, 'same'), entry(1, 'same'), entry(2, 'same')]
	tied := list.delegate.update_matches('same')
	assert tied.complete(mut list, mut runtime)
	assert list.delegate.matches.len == 3 && list.delegate.matches[0].entry.index == 2 && list.delegate.matches[2].entry.index == 0
	original_order := list.delegate.update_matches('')
	assert original_order.complete(mut list, mut runtime)
	assert list.delegate.matches[0].entry.index == 0 && list.delegate.matches[2].entry.index == 2
	assert repo.strong_count() == 2 && workspace.strong_count() == 1
}

fn test_missing_repository_ready_search_and_show_dismissal() {
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{}
	mut list := new_list(none, workspace.downgrade(), 34, arc.new(ListToken{ id: 10 }), arc.new(PickerToken{ id: 20 }), arc.new(FocusToken{ id: 30 }), mut runtime)
	ready := list.delegate.update_matches('pending')
	assert ready.complete(mut list, mut runtime)
	assert list.delegate.last_query == ''
	drain_initial(mut list, mut runtime)
	assert list.delegate.match_count() == 0
	list.handle_show_stash(mut runtime)
	assert runtime.dismiss_events == [u64(10)]
	assert runtime.operation_tasks.len == 0
}

fn test_drop_show_apply_pop_and_nested_error_boundaries() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{
		cached: [CachedStash{
			repository_id: 1
			entries:       [
				entry(5, 'first'),
				entry(8, 'second'),
			]
		}]
	}
	mut list := fixture(&repo, &workspace, mut runtime)
	drain_initial(mut list, mut runtime)
	list.delegate.drop_stash_at(-1, mut runtime)
	list.delegate.show_stash_at(99, mut runtime)
	assert runtime.operation_tasks.len == 0 && runtime.open_stashes.len == 0
	list.handle_drop_stash(mut runtime)
	assert runtime.notifications == 1 && runtime.operation_tasks[0].stash_index == 5
	drop_task := runtime.operation_tasks.pop_left()
	drop_task.complete(OperationResult{ inner_error: 'git failure' }, mut runtime)
	assert runtime.errors[0].title == 'Failed to drop stash'
	list.delegate.set_selected_index(1)
	list.handle_show_stash(mut runtime)
	assert runtime.open_stashes[0].oid == 'oid-8' && runtime.open_stashes[0].stash_index == 8
	assert runtime.dismiss_events.last() == 10
	list.delegate.confirm(true, mut runtime)
	assert runtime.operation_tasks[0].operation == .pop
	pop := runtime.operation_tasks.pop_left()
	pop.complete(OperationResult{ outer_error: 'pop failure' }, mut runtime)
	assert runtime.errors.last().title == 'Failed to pop stash'
	list.delegate.confirm(false, mut runtime)
	apply := runtime.operation_tasks.pop_left()
	apply.complete(OperationResult{ outer_error: 'apply failure' }, mut runtime)
	assert runtime.errors.last().title == 'Failed to apply stash'
	assert repo.strong_count() == 2 && workspace.strong_count() == 1
}

fn test_render_row_actions_use_captured_and_selected_indices() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{
		format_date:      fake_date
		format_timestamp: fake_date
		cached:           [CachedStash{
			repository_id: 1
			entries:       [
				entry(5, 'first'),
				entry(8, 'second'),
			]
		}]
	}
	mut list := fixture(&repo, &workspace, mut runtime)
	drain_initial(mut list, mut runtime)
	row := list.delegate.render_match(1, false, &runtime) or { panic('missing row') }
	assert row.id == 'stash-1' && row.label == '#8: second' && row.date == 'Relative:42'
	assert row.tooltip_date == 'EnhancedAbsolute:42' && row.buttons.len == 3
	assert row.click(0, mut list, mut runtime)
	assert runtime.open_stashes.last().stash_index == 8
	assert row.click(1, mut list, mut runtime)
	assert runtime.operation_tasks.last().stash_index == 5
	assert row.click(2, mut list, mut runtime)
	assert runtime.operation_tasks.last().stash_index == 8
	footer := list.delegate.render_footer() or { panic('missing footer') }
	assert footer.buttons.len == 4 && footer.buttons[3].label == 'Apply'
	before := runtime.dismiss_events.len
	assert footer.click(1, mut list, mut runtime)
	assert runtime.propagation_stops == 1 && runtime.dismiss_events.len == before
	list.handle_modifiers_changed(Modifiers{ shift: true, alt: true })
	assert list.delegate.modifiers.shift && list.delegate.modifiers.alt
	view := list.render()
	assert view.width_rems == 34 && view.key_context == 'StashList'
}

fn test_repository_refresh_subscription_and_embedded_footer() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{ cached: [CachedStash{ repository_id: 1, entries: [entry(1, 'old')] }] }
	mut list := new_embedded(repo.clone(), workspace.downgrade(), 19, false, arc.new(ListToken{ id: 10 }), arc.new(PickerToken{ id: 20 }), arc.new(FocusToken{ id: 30 }), mut runtime)
	drain_initial(mut list, mut runtime)
	assert list.embedded && list.show_scrollbar && list.delegate.render_footer() == none
	runtime.cached = [CachedStash{ repository_id: 1, entries: [entry(3, 'new')] }]
	binding := runtime.bindings.pop_left()
	assert binding.kind == .repository
	assert binding.dispatch(.other, mut list, mut runtime)
	assert runtime.match_tasks.len == 0
	assert binding.dispatch(.stash_entries_changed, mut list, mut runtime)
	search := runtime.match_tasks.pop_left()
	assert search.complete(mut list, mut runtime)
	assert list.delegate.matches[0].entry.index == 3
	list.delegate.show_footer = true
	assert list.delegate.render_footer() != none
	dismiss := runtime.bindings.pop_left()
	assert dismiss.dispatch(.other, mut list, mut runtime)
	assert runtime.dismiss_events.last() == 10
}

fn build_and_drop(repo &arc.Arc[Repository], workspace &arc.Arc[Workspace], mut runtime Runtime) {
	list := fixture(repo, workspace, mut runtime)
	assert list.width_rems == 34
}

fn stale_search(repo &arc.Arc[Repository], workspace &arc.Arc[Workspace], mut runtime Runtime) MatchTask {
	mut list := fixture(repo, workspace, mut runtime)
	list.delegate.all_stash_entries = [entry(1, 'same')]
	task := list.delegate.update_matches('same')
	drop_owned(list)
	return task
}

fn test_subscription_and_async_weak_lifetimes() {
	repo := arc.new(Repository{ id: 1 })
	workspace := arc.new(Workspace{ id: 2 })
	mut runtime := Runtime{}
	build_and_drop(&repo, &workspace, mut runtime)
	assert repo.strong_count() == 1 && workspace.strong_count() == 1
	binding := runtime.bindings.pop_left()
	assert binding.owner.upgrade() == none && binding.lease.upgrade() == none
	initial := runtime.initial_loads.pop_left()
	mut other := fixture(&repo, &workspace, mut runtime)
	assert !initial.complete(mut other, mut runtime)
	assert runtime.logs.last() == 'stash list dropped during initial load'
	assert !binding.dispatch(.stash_entries_changed, mut other, mut runtime)
	stale := stale_search(&repo, &workspace, mut runtime)
	assert !stale.complete(mut other, mut runtime)
	assert runtime.logs.last() == 'stash picker dropped during matching'
	assert repo.strong_count() == 2 && other.delegate.matches.len == 0
}
