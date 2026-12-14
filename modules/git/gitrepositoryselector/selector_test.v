// vtest vflags: -ownership
module gitrepositoryselector

__global (
	repository_release_count int
)

fn count_repository_release(_ u64) { repository_release_count++ }

struct TestHost {
mut:
	snapshots map[u64]RepositorySnapshot
	names map[u64]string
	order []u64
	active ?u64
	selected ?u64
	dismissed []u64
	notified int
	registered string
	modal_project u64
	modal_width f32
	release_callback fn (u64) = release_test
}
fn release_test(_ u64) {}
fn (mut host TestHost) register_action(_ u64, action &string) { host.registered = action.clone() }
fn (_ &TestHost) workspace_project(id u64) u64 { return id + 100 }
fn (mut host TestHost) toggle_modal(_ u64, factory ModalFactory) { host.modal_project = factory.project_id; host.modal_width = factory.width_rems }
fn (host &TestHost) repositories(_ u64) []RepositoryHandle {
	mut result := []RepositoryHandle{}
	for id in host.order { result << repository_handle(id, host.release_callback) }
	return result
}
fn (host &TestHost) display_names(_ u64) map[u64]string { return host.names.clone() }
fn (host &TestHost) active_repository(_ u64) ?u64 { return host.active }
fn (host &TestHost) read_repository(repo &RepositoryHandle) RepositorySnapshot {
	snapshot := host.snapshots[repo.id()] or { panic('missing snapshot') }
	return RepositorySnapshot{display_name: snapshot.display_name.clone(), summary: snapshot.summary}
}
fn (_ &TestHost) new_selector_id() u64 { return 19 }
fn (_ &TestHost) picker_focus_handle(id u64) u64 { return id + 1000 }
fn (mut host TestHost) notify() { host.notified++ }
fn (mut host TestHost) set_active(repo &RepositoryHandle) { host.selected = repo.id() }
fn (mut host TestHost) emit_dismiss(id u64) { host.dismissed << id }
fn fixture_host() TestHost {
	return TestHost{order: [u64(1), 2, 3, 4], active: u64(2), names: {u64(3): 'Alpha'}, snapshots: {
		u64(1): RepositorySnapshot{display_name: 'zebra'},
		u64(2): RepositorySnapshot{display_name: 'İSTANBUL'},
		u64(3): RepositorySnapshot{display_name: 'hidden name'},
		u64(4): RepositorySnapshot{display_name: 'ΟΣ'}
	}}
}

fn test_workspace_registration_initial_sort_and_focus() {
	mut host := fixture_host()
	register(8, mut host)
	open(8, mut host)
	assert host.registered == 'git::SelectRepo'
	assert host.modal_project == 108 && host.modal_width == 34
	selector := new_selector(1, 34, mut host)
	assert selector.width_rems == 34 && selector.show_scrollbar
	assert selector.focus_handle() == 1019
	assert selector.render().key_context == 'GitRepositorySelector'
	assert selector.delegate.match_count() == 4
	assert selector.delegate.selected_index() == 1
	first := selector.delegate.render_match(0, false, mut host) or { panic('row') }
	assert first.label == 'Alpha'
	active := selector.delegate.render_match(1, true, mut host) or { panic('row') }
	assert active.active_check && active.selected
	assert active.status == none
}

fn test_async_match_task_unicode_query_active_reset_and_empty_selection() {
	mut host := fixture_host()
	mut selector := new_selector(1, 34, mut host)
	query := 'i\u0307stanbul'.to_owned()
	task := selector.delegate.update_matches(query, mut host)
	assert selector.delegate.match_count() == 4
	result := task.compute()
	assert selector.delegate.apply_matches(result, mut host)
	assert selector.delegate.match_count() == 1 && selector.delegate.selected_index() == 0
	selector.delegate.confirm(false, mut host)
	assert host.selected == ?u64(2)
	assert host.dismissed == [u64(19)]
	greek := selector.delegate.update_matches('ος', mut host).compute()
	assert selector.delegate.apply_matches(greek, mut host)
	assert selector.delegate.match_count() == 1
	row := selector.delegate.render_match(0, false, mut host) or { panic('Greek row') }
	assert row.label == 'ΟΣ'
	empty := selector.delegate.update_matches('absent', mut host).compute()
	assert selector.delegate.apply_matches(empty, mut host)
	selector.delegate.set_selected_index(50, mut host)
	assert selector.delegate.selected_index() == 0
	selector.delegate.confirm(false, mut host)
	assert host.dismissed.len == 1
	assert selector.delegate.render_match(0, false, mut host) == none
	all := selector.delegate.update_matches('', mut host).compute()
	assert selector.delegate.apply_matches(all, mut host)
	assert selector.delegate.selected_index() == 1
	selector.delegate.set_selected_index(500, mut host)
	assert selector.delegate.selected_index() == 3
}

fn test_status_icon_precedence_and_live_snapshots() {
	mut host := TestHost{order: [u64(1)], snapshots: {u64(1): RepositorySnapshot{display_name: 'repo'}}}
	selector := new_selector(1, 34, mut host)
	for summary in [
		StatusSummary{count: 1, conflict: 1, worktree: Changes{deleted: 1, modified: 1}},
		StatusSummary{count: 1, index: Changes{deleted: 1, modified: 1}},
		StatusSummary{count: 1, worktree: Changes{modified: 1}},
		StatusSummary{count: 1}
	] {
		host.snapshots[1] = RepositorySnapshot{display_name: 'renamed', summary: summary}
		item := selector.delegate.render_match(0, true, mut host) or { panic('row') }
		assert item.label == 'renamed'
		status := item.status or { panic('status') }
		if summary.conflict > 0 {
			assert status.kind == .unmerged && status.first_head == .updated && status.second_head == .updated
		} else {
			assert status.kind == .tracked && status.worktree_status == .unmodified
			assert status.index_status == if summary.index.deleted > 0 { StatusCode.deleted } else if summary.worktree.modified > 0 { StatusCode.modified } else { StatusCode.added }
		}
	}
}

fn orphan_result(mut host Host) MatchResult {
	selector := new_selector(1, 34, mut host)
	return selector.delegate.update_matches('', mut host).compute()
}
fn test_results_from_expired_selector_are_discarded() {
	mut host := fixture_host()
	orphan := orphan_result(mut host)
	mut live := new_selector(1, 34, mut host)
	assert !live.delegate.apply_matches(orphan, mut host)
	assert host.notified == 0
}

fn retained_match_result_scope(mut host Host) {
	result := orphan_result(mut host)
	assert result.repositories.len == 4
	// The selector is gone, but the task result still owns every repository.
	assert repository_release_count == 0
}
fn applied_match_result_scope(mut host Host) {
	mut selector := new_selector(1, 34, mut host)
	assert selector.delegate.entries[0].strong_count() == 2
	assert selector.lifetime.strong_count() == 1
	task := selector.delegate.update_matches('', mut host)
	assert selector.delegate.entries[0].strong_count() == 4
	result := task.compute()
	assert selector.delegate.entries[0].strong_count() == 3
	assert selector.delegate.apply_matches(result, mut host)
	assert selector.delegate.entries[0].strong_count() == 2
	assert selector.lifetime.strong_count() == 1
	selector.delegate.dismissed(mut host)
	assert selector.lifetime.strong_count() == 1
	empty := selector.delegate.update_matches('absent', mut host).compute()
	assert selector.delegate.apply_matches(empty, mut host)
	assert selector.delegate.entries[0].strong_count() == 1
}
fn test_final_repository_release_after_selector_and_task_owners() {
	repository_release_count = 0
	mut host := fixture_host()
	host.release_callback = count_repository_release
	retained_match_result_scope(mut host)
	assert repository_release_count == 4
	repository_release_count = 0
	applied_match_result_scope(mut host)
	assert repository_release_count == 4
}
