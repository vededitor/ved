// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module branchpicker

struct WeakRecord implements IClone {
	kind       EntityKind
	id         u64
	generation int
}

struct TestFixture {
mut:
	refs                  map[string]int
	generation            map[string]int
	weak                  map[u64]WeakRecord
	tasks                 map[u64]Operation
	defer_detached        bool
	fail_detach           bool
	next_id               u64 = 5000
	branches              []Branch
	active                []Branch
	notices               []Notice
	filter                BranchFilter
	retains               int
	releases              int
	weak_releases         int
	subscriptions         int
	subscription_releases int
	zero_ticket           bool
	tasks_started         int
	tasks_waited          int
	tasks_cancelled       int
	tasks_released        int
	tasks_detached        int
	delete_attempts       int
	delete_failures       int
	delete_error          string = 'branch is not fully merged'
	prompt_answer         int
	prompts               int
	selected              []Branch
	clock_reads           int
	formatted_timestamp   i64
	host_releases         int
	hover                 HoverState
}

__global (
	fixture                TestFixture
	detached_task_captures = map[u64]DetachedTaskCaptures{}
)

fn fixture_retain(_ u64, kind EntityKind, id u64) ! {
	key := '${kind}:${id}'
	if fixture.refs[key] == 0 { fixture.generation[key]++ }
	fixture.refs[key]++
	fixture.retains++
}

fn fixture_release(_ u64, kind EntityKind, id u64) {
	key := '${kind}:${id}'
	assert fixture.refs[key] > 0
	fixture.refs[key]--
	fixture.releases++
}

fn fixture_downgrade(_ u64, kind EntityKind, id u64) !u64 {
	fixture.next_id++
	key := '${kind}:${id}'
	assert fixture.refs[key] > 0
	fixture.weak[fixture.next_id] = WeakRecord{ kind: kind, id: id, generation: fixture.generation[key] }
	return fixture.next_id
}

fn fixture_upgrade(_ u64, kind EntityKind, token u64) ?u64 {
	record := fixture.weak[token] or { return none }
	key := '${record.kind}:${record.id}'
	if record.kind != kind || fixture.refs[key] == 0 || fixture.generation[key] != record.generation {
		return none
	}
	fixture_retain(0, kind, record.id) or { panic(err) }
	return record.id
}

fn fixture_release_weak(_ u64, token u64) {
	fixture.weak.delete(token)
	fixture.weak_releases++
}

fn fixture_release_host(_ u64) { fixture.host_releases++ }

fn fixture_snapshot(_ u64, _ u64) !RepositorySnapshot {
	return RepositorySnapshot{ branches: fixture.branches.clone(), active: fixture.active.clone() }
}

fn fixture_picker(_ u64, id u64, width f32, _ bool) !PickerIdentity {
	assert width > 0
	fixture_retain(0, .picker, id)!
	fixture_retain(0, .focus, id + 1000)!
	return PickerIdentity{ picker: id, focus: id + 1000 }
}

fn fixture_subscribe(_ u64, _ u64, _ u64, _ SubscriptionKind) !u64 {
	fixture.subscriptions++
	fixture.next_id++
	return fixture.next_id
}

fn fixture_release_subscription(_ u64, _ u64) { fixture.subscription_releases++ }

fn fixture_notice(_ u64, _ u64, value &Notice) ! { fixture.notices << value.clone() }

fn fixture_global_filter(_ u64) !BranchFilter { return fixture.filter }

fn fixture_set_filter(_ u64, filter BranchFilter) ! { fixture.filter = filter }

fn fixture_start(_ u64, operation &Operation) !u64 {
	fixture.next_id++
	fixture.tasks_started++
	ticket := if fixture.zero_ticket { u64(0) } else { fixture.next_id }
	fixture.zero_ticket = false
	fixture.tasks[ticket] = operation.clone()
	// Entity.update borrows a live repository while starting the native request.
	// The returned test receiver owns its operation data, not the GPUI entity.
	assert fixture.refs['repository:${operation.repository}'] > 0
	return ticket
}

fn fixture_await(_ u64, ticket u64) !OperationReply {
	if ticket !in fixture.tasks { return error('missing test task') }
	operation := fixture.tasks[ticket].clone()
	if operation.kind in [.create_branch, .change_branch, .delete_branch] {
		assert fixture.refs['repository:${operation.repository}'] > 0
	}
	fixture.tasks_waited++
	match operation.kind {
		.default_branch { return OperationReply{ default_branch: some_text('main') } }
		.remote_urls {
			return OperationReply{
				remote_urls: {
					'origin': 'https://example.com/project.git'
				}
			}
		}
		.delete_branch {
			fixture.delete_attempts++
			if fixture.delete_attempts <= fixture.delete_failures {
				return OperationReply{ error_text: some_text(fixture.delete_error.clone()) }
			}
			return OperationReply{}
		}
		else { return OperationReply{} }
	}
}

fn fixture_cancel(_ u64, _ u64) { fixture.tasks_cancelled++ }

fn fixture_release_task(_ u64, ticket u64) {
	if ticket !in fixture.tasks { panic('task released twice') }
	fixture.tasks.delete(ticket)
	fixture.tasks_released++
}

fn fixture_finish_detached(ticket u64) {
	assert ticket in detached_task_captures
	fixture_release_task(0, ticket)
	detached_task_captures.delete(ticket)
}

fn fixture_detach(_ u64, ticket u64, captures DetachedTaskCaptures, title &string, _ bool) ! {
	assert title.len > 0
	if fixture.fail_detach {
		mut rejected := captures
		defer { rejected.drop() }
		return error('detached executor unavailable')
	}
	fixture.tasks_detached++
	detached_task_captures[ticket] = captures
	// Most fixtures finish immediately; the lifetime fixture delays completion.
	if !fixture.defer_detached { fixture_finish_detached(ticket) }
}

fn fixture_prompt(_ u64, message &string, buttons &[]string) !int {
	assert message.contains('not fully merged')
	assert buttons[0] == 'Force Delete' && buttons[1] == 'Cancel'
	fixture.prompts++
	return fixture.prompt_answer
}

fn fixture_select(_ u64, _ u64, branch Branch) ! { fixture.selected << branch }

fn fixture_normalize(_ u64, value &string) !string { return value.trim_space().replace(' ', '-') }

fn fixture_url(_ u64, value &string) !bool {
	return value.starts_with('https://') || value.starts_with('ssh://')
}

fn fixture_fuzzy(_ u64, candidates &[]Candidate, query &string, limit int) ![]FuzzyMatch {
	assert limit == 10_000
	mut result := []FuzzyMatch{}
	for candidate in candidates {
		if offset := candidate.text.index(*query) {
			result << FuzzyMatch{ candidate_id: candidate.id, positions: [offset] }
		}
	}
	return result
}

fn fixture_registry(_ u64) !bool { return true }

fn fixture_provider(_ u64, url &string) !Text {
	return if url.starts_with('https://example.com/') {
		some_text('fixture_provider')
	} else {
		Text{}
	}
}

fn fixture_date(_ u64, timestamp i64, _ &string) !DateStrings {
	fixture.formatted_timestamp = timestamp
	return DateStrings{ relative: 'yesterday', absolute: '2026-12-02 12:00 UTC' }
}

fn fixture_hover(_ u64, _ u64) !HoverState { return fixture.hover }

fn fixture_api() NativeApi {
	return NativeApi{ retain_entity: fixture_retain, release_entity: fixture_release, downgrade_entity: fixture_downgrade, upgrade_entity: fixture_upgrade, release_weak: fixture_release_weak, release_host: fixture_release_host, repository_snapshot: fixture_snapshot, create_picker: fixture_picker, subscribe: fixture_subscribe, release_subscription: fixture_release_subscription, notify: fixture_notice, global_filter: fixture_global_filter, set_global_filter: fixture_set_filter, start_operation: fixture_start, await_operation: fixture_await, cancel_task: fixture_cancel, release_task: fixture_release_task, detach_task: fixture_detach, prompt: fixture_prompt, select_branch: fixture_select, fuzzy_match: fixture_fuzzy, normalize_branch_name: fixture_normalize, valid_url: fixture_url, provider_registry_available: fixture_registry, provider_icon: fixture_provider, timestamp_from_unix: fixture_timestamp, now_utc: fixture_now, format_date: fixture_date, picker_hover: fixture_hover }
}

fn make_branch(name string, head bool, timestamp i64) Branch {
	return Branch{ ref_name: name, is_head: head, commit: [Commit{ timestamp: timestamp, author: 'Ada', subject: 'subject' }] }
}

fn branch_names(branches &[]Branch) []string {
	mut names := []string{}
	for branch in branches { names << branch.name() }
	return names
}

fn entry_names(entries &[]Entry) []string {
	mut names := []string{}
	for entry in entries { names << entry.name() }
	return names
}

fn test_sorting_and_tracked_upstreams() {
	branches := [
		Branch{ ref_name: 'refs/heads/feature', is_head: true, upstream: some_text('refs/remotes/origin/feature'), commit: [Commit{ timestamp: 1200 }] },
		Branch{ ref_name: 'refs/heads/main', upstream: some_text('refs/remotes/origin/main'), commit: [Commit{ timestamp: 1100 }] },
		make_branch('refs/remotes/origin/main', false, 1000),
		make_branch('refs/remotes/origin/feature', false, 900),
		make_branch('refs/remotes/origin/topic', false, 850),
		make_branch('refs/remotes/fork/main', false, 800),
		Branch{ ref_name: 'refs/heads/no-commit' },
	]
	collapsed := process_branches(&branches, true)
	assert branch_names(&collapsed) == ['feature', 'no-commit', 'main', 'origin/topic', 'fork/main']
	all := process_branches(&branches, false)
	assert all.len == branches.len
	mut entries := []Entry{}
	for branch in all { entries << Entry{ branch: branch.clone() } }
	context := [selection_context(some_text('origin/main'), &[branches[0].clone()])]
	sort_branch_entries(mut entries, &context)
	assert entry_names(&entries) == ['origin/main', 'origin/topic', 'fork/main', 'origin/feature',
		'main', 'no-commit', 'feature']
	ties := [make_branch('refs/heads/b', false, 1), make_branch('refs/heads/a', false, 1)]
	ordered_ties := process_branches(&ties, false)
	assert branch_names(&ordered_ties) == ['b', 'a']
	println('branchpicker: stable sort, optional timestamps, tracked upstream collapse and selected-remote priority passed')
}

fn run_matching() {
	host := new_host(0, fixture_api())
	mut delegate := new_delegate(.modal, checkout_behavior(), .all)
	delegate.all_branches = [make_branch('refs/heads/main', true, 3),
		make_branch('refs/heads/feature-auth', false, 2),
		make_branch('refs/heads/feature-ui', false, 1)]
	delegate.update_matches(&host, 'feature', &[]Branch{}) or { panic(err) }
	assert entry_names(&delegate.matches) == ['feature-auth', 'feature-ui', 'feature']
	assert delegate.state == .list
	delegate.branch_filter = .remote
	delegate.update_matches(&host, 'feature-ui', &[]Branch{}) or { panic(err) }
	assert delegate.matches.len == 0
	delegate.update_matches(&host, ' feature-new ', &[]Branch{}) or { panic(err) }
	assert delegate.state == .new_branch && delegate.matches[0].text == 'feature-new'
	delegate.branch_filter = .all
	delegate.update_matches(&host, 'https://example.com/repo.git', &[]Branch{}) or { panic(err) }
	assert delegate.state == .new_remote && delegate.matches[0].kind == .new_url
	delegate.state = .create_remote
	delegate.remote_url = delegate.matches[0].text.clone()
	delegate.update_matches(&host, '  ', &[]Branch{}) or { panic(err) }
	assert delegate.matches.len == 0 && delegate.last_query == ''
	delegate.update_matches(&host, ' upstream ', &[]Branch{}) or { panic(err) }
	assert delegate.matches[0].kind == .new_remote_name && delegate.matches[0].url == 'https://example.com/repo.git'
	assert delegate.last_query == 'upstream'
	delegate.state = .list
	job := delegate.begin_update('', &[]Branch{})
	delegate.all_branches = []Branch{}
	result := job.evaluate(&host) or { panic(err) }
	delegate.finish_update(&host, result) or { panic(err) }
	assert delegate.matches.len == 3
}

fn branch_snapshot_after_entry_scope() Branch {
	entry := Entry{
		branch: Branch{
			ref_name: 'refs/heads/survives'.to_owned()
			upstream: some_text('origin/survives'.to_owned())
			commit:   [Commit{ timestamp: 42, author: 'Ada'.to_owned(), subject: 'Owned snapshot'.to_owned() }]
		}
	}
	snapshot := entry.as_branch() or { panic('missing branch') }
	assert entry.name() == 'survives'
	return snapshot
}

fn test_matching_and_owning_snapshot() {
	fixture = TestFixture{}
	run_matching()
	assert fixture.host_releases == 1
	snapshot := branch_snapshot_after_entry_scope()
	assert snapshot.name() == 'survives' && snapshot.upstream.value == 'origin/survives'
	assert snapshot.commit[0].author == 'Ada' && snapshot.commit[0].subject == 'Owned snapshot'
	println('branchpicker: fuzzy boundary, exact hidden refs, normalization, remote naming and owned async snapshots passed')
}

fn new_test_list(host &Host, id u64) BranchList {
	mut workspace := retain_entity(host, .workspace, 10) or { panic(err) }
	defer { workspace.drop() }
	mut repository := retain_entity(host, .repository, 20) or { panic(err) }
	defer { repository.drop() }
	return new_list(host, id, workspace.downgrade() or { panic(err) }, [repository.clone()], .modal, 34) or { panic(err) }
}

fn run_deletion() {
	host := new_host(1, fixture_api())
	// Keep the workspace alive so a failed deletion can show a toast.
	workspace := retain_entity(&host, .workspace, 10) or { panic(err) }
	mut list := new_test_list(&host, 30)
	list.finish_loader(0) or { panic(err) }
	list.finish_loader(1) or { panic(err) }
	assert list.delegate.default_branch.value == 'main'
	assert list.delegate.remote_icons['origin'] == 'fixture_provider'
	list.update_matches('') or { panic(err) }
	list.delete_at(0, false) or { panic(err) }
	assert fixture.delete_attempts == 0
	fixture.delete_failures = 1
	fixture.prompt_answer = 1
	list.delete_at(1, false) or { panic(err) }
	assert fixture.prompts == 1 && list.delegate.matches.len == 3
	fixture.delete_failures = 2
	fixture.prompt_answer = 0
	list.delegate.selected = 2
	list.delegate.hovered_delete_index = 1
	list.delete_at(1, false) or { panic(err) }
	assert fixture.delete_attempts == 3 && list.delegate.matches.len == 2
	assert list.delegate.selected == 1 && list.delegate.hovered_delete_index == -1
	fixture.delete_failures = 100
	fixture.delete_error = 'permission denied'
	list.delete_at(1, true) or { panic(err) }
	assert fixture.notices.last().kind == .error_toast
	assert fixture.notices.last().title == 'branch -D feature-ui'
	assert list.delegate.matches.len == 2
	assert workspace.id() == 10
}

fn test_delete_retry_cancel_toast_and_resource_balance() {
	fixture = TestFixture{
		branches: [make_branch('refs/heads/main', true, 3),
			make_branch('refs/heads/feature-auth', false, 2),
			make_branch('refs/heads/feature-ui', false, 1)]
	}
	run_deletion()
	assert fixture.retains == fixture.releases, 'retains=${fixture.retains}, releases=${fixture.releases}, refs=${fixture.refs}, tasks=${fixture.tasks.len}, subscriptions=${fixture.subscriptions}/${fixture.subscription_releases}'
	assert fixture.tasks_started == fixture.tasks_released
	assert fixture.subscriptions == fixture.subscription_releases
	assert fixture.host_releases == 1 && fixture.weak.len == 0
	println('branchpicker: guarded deletion, cancelled prompt, force retry, toast, selection clamping and balanced native leases passed')
}

fn run_one_shot_tasks() {
	host := new_host(1, fixture_api())
	repository := retain_entity(&host, .repository, 20) or { panic(err) }
	mut task := start_task(&host, &repository, Operation{ repository: 20 }) or { panic(err) }
	task.wait() or { panic(err) }
	mut rejected := false
	task.wait() or {
		rejected = true
		OperationReply{}
	}
	assert rejected && fixture.tasks_waited == 1
	title := 'task title'
	rejected = false
	task.detach(&title, true) or { rejected = true }
	assert rejected && fixture.tasks_detached == 0
	mut detached := start_task(&host, &repository, Operation{ repository: 20 }) or { panic(err) }
	detached.detach(&title, true) or { panic(err) }
	rejected = false
	detached.detach(&title, true) or { rejected = true }
	assert rejected && fixture.tasks_detached == 1
	rejected = false
	detached.wait() or {
		rejected = true
		OperationReply{}
	}
	assert rejected && fixture.tasks_waited == 1
	unjoined := start_task(&host, &repository, Operation{ repository: 20 }) or { panic(err) }
	assert unjoined.ticket != 0
	fixture.zero_ticket = true
	zero := start_task(&host, &repository, Operation{ repository: 20 }) or { panic(err) }
	assert zero.ticket == 0
}

fn test_one_shot_tasks_and_cancellation() {
	fixture = TestFixture{}
	run_one_shot_tasks()
	assert fixture.tasks_started == 4 && fixture.tasks_released == 4 && fixture.tasks_cancelled == 2
	assert fixture.retains == fixture.releases && fixture.host_releases == 1
	println('branchpicker: repeated join/detach rejected, unjoined work cancelled, detached task transferred exactly once passed')
}

fn task_after_repository_scope(kind OperationKind, id u64) Task {
	mut host := new_host(1, fixture_api())
	defer { host.drop() }
	mut repository := retain_entity(&host, .repository, id) or { panic(err) }
	defer { repository.drop() }
	return start_task(&host, &repository, Operation{ kind: kind, repository: id }) or { panic(err) }
}

fn test_task_repository_capture_boundaries() {
	assert detached_task_captures.len == 0
	fixture = TestFixture{}
	mut id := u64(100)
	for kind in [OperationKind.default_branch, .remote_urls, .create_remote] {
		id++
		mut task := task_after_repository_scope(kind, id)
		assert fixture.refs['repository:${id}'] == 0
		assert task.repository_captures.len == 0
		task.wait() or { panic(err) }
		task.drop()
	}
	for kind in [OperationKind.create_branch, .change_branch, .delete_branch] {
		id++
		mut task := task_after_repository_scope(kind, id)
		assert fixture.refs['repository:${id}'] == 1
		assert task.repository_captures.len == 1
		task.wait() or { panic(err) }
		assert fixture.refs['repository:${id}'] == 0
		task.drop()
	}
	fixture.defer_detached = true
	for kind in [OperationKind.create_remote, .create_branch] {
		id++
		mut task := task_after_repository_scope(kind, id)
		ticket := task.ticket
		host_releases := fixture.host_releases
		expected_captures := if kind == .create_branch { 1 } else { 0 }
		title := 'retained source captures'
		task.detach(&title, false) or { panic(err) }
		task.drop()
		assert fixture.refs['repository:${id}'] == expected_captures
		assert detached_task_captures[ticket].repositories.len == expected_captures
		assert fixture.host_releases == host_releases
		fixture_finish_detached(ticket)
		assert fixture.refs['repository:${id}'] == 0
		assert fixture.host_releases == host_releases + 1
	}
	fixture.fail_detach = true
	id++
	mut task := task_after_repository_scope(.create_branch, id)
	title := 'failed transfer preserves task'
	mut rejected := false
	task.detach(&title, false) or {
		assert err.msg() == 'detached executor unavailable'
		rejected = true
	}
	assert rejected && !task.detached && fixture.refs['repository:${id}'] == 1
	assert detached_task_captures.len == 0
	task.drop()
	assert fixture.refs['repository:${id}'] == 0
	assert fixture.tasks_started == 9 && fixture.tasks_released == 9
	assert fixture.tasks_waited == 6 && fixture.tasks_cancelled == 1
	assert fixture.retains == fixture.releases && fixture.host_releases == 9
	println('branchpicker: receiver-only tasks release initiating repositories, source captures and hosts survive detachment, failed transfer cancels safely passed')
}

fn run_confirm_and_render() {
	host := new_host(1, fixture_api())
	mut list := new_test_list(&host, 30)
	list.finish_loader(0) or { panic(err) }
	list.finish_loader(1) or { panic(err) }
	list.update_matches('https://example.com/repo.git') or { panic(err) }
	before := fixture.notices.len
	list.confirm(false) or { panic(err) }
	assert list.delegate.state == .create_remote
	assert fixture.notices.len == before + 3
	for index in before .. fixture.notices.len {
		assert fixture.notices[index].kind != .dismiss
	}
	list.update_matches('  ') or { panic(err) }
	mut footer := list.render_footer()
	defer { footer.drop() }
	assert footer.nodes[0].children[0].disabled

	list.update_matches('origin2') or { panic(err) }
	list.confirm(false) or { panic(err) }
	assert fixture.tasks_detached == 1
	list.dismissed() or { panic(err) }
	list.update_matches('') or { panic(err) }
	list.delegate.selected = 1
	list.delegate.hovered_delete_index = 1
	list.delegate.modifiers = Modifiers{ alt: true }
	settings := RenderSettings{ show_author_name: false }
	mut row := list.render_match(1, true, &settings) or { panic(err) }
	defer { row.drop() }
	assert row.nodes.len == 1
	assert row.nodes[0].children[0].kind == 'list_item'

	assert fixture.clock_reads == 0
	list.delegate.matches[1] = Entry{ branch: make_branch('refs/heads/invalid-time', false, i64(9_223_372_036_854_775_807)) }
	mut invalid_row := list.render_match(1, true, &settings) or { panic(err) }
	defer { invalid_row.drop() }
	assert invalid_row.nodes.len == 1 && fixture.clock_reads == 1 && fixture.formatted_timestamp == 42

	list.delegate.filter_menu_open = true
	before_click := fixture.notices.len
	list.mouse_down_out() or { panic(err) }
	list.on_picker_dismiss() or { panic(err) }
	assert fixture.notices.len == before_click
	list.delegate.filter_menu_open = false
	list.mouse_down_out() or { panic(err) }
	assert fixture.notices.last().kind == .cancel_picker
	tooltip := new_delete_tooltip(&host, 40, &list.picker, list.focus.clone(), 1, false) or { panic(err) }
	fixture.hover = HoverState{ alt: true, hovered_index: 1 }
	alt := 'Alt'
	mut force_tip := tooltip.render(&alt)
	defer { force_tip.drop() }
	assert force_tip.text == 'Force Delete Branch'
	remote_tip := new_delete_tooltip(&host, 41, &list.picker, list.focus.clone(), 1, true) or { panic(err) }
	mut remote_plan := remote_tip.render(&alt)
	defer { remote_plan.drop() }
	assert remote_plan.text == 'Delete Local Tracking Branch'
}

fn test_confirm_render_and_deferred_filter_dismissal() {
	fixture = TestFixture{
		branches: [make_branch('refs/heads/main', true, 3),
			make_branch('refs/heads/feature', false, 2)]
	}
	run_confirm_and_render()
	assert fixture.retains == fixture.releases && fixture.subscriptions == fixture.subscription_releases, 'retains=${fixture.retains}, releases=${fixture.releases}, refs=${fixture.refs}, subscriptions=${fixture.subscriptions}/${fixture.subscription_releases}'
	assert fixture.host_releases == 1 && fixture.weak.len == 0
	println('branchpicker: remote confirmation keeps modal, footer/render decisions, observed tooltip and deferred-popover dismissal passed')
}

fn make_expired_weak(host &Host) WeakEntity {
	entity := retain_entity(host, .workspace, 99) or { panic(err) }
	return entity.downgrade() or { panic(err) }
}

fn run_arc_and_weak() {
	host := new_host(1, fixture_api())
	entity := retain_entity(&host, .repository, 20) or { panic(err) }
	copy := entity.clone()
	assert entity.strong_count() == 2 && copy.id() == entity.id()
	weak := make_expired_weak(&host)
	assert weak.upgrade() == none
	reused := retain_entity(&host, .workspace, 99) or { panic(err) }
	assert reused.id() == 99 && weak.upgrade() == none
}

fn test_shared_identity_and_generation_safe_weak() {
	fixture = TestFixture{}
	run_arc_and_weak()
	assert fixture.retains == fixture.releases && fixture.host_releases == 1
	println('branchpicker: shared Arc identity and expired weak tokens remain safe across native id reuse passed')
}

fn fixture_timestamp(_ u64, timestamp i64) !i64 {
	if timestamp == i64(9_223_372_036_854_775_807) { return error('out-of-range Unix timestamp') }
	return timestamp
}

fn fixture_now(_ u64) i64 {
	fixture.clock_reads++
	return 42
}
