module gitbranchmode

import sync.arc

struct ListRecord {
	owner arc.Arc[Identity]
mut:
	snapshot ListSnapshot
}

struct TabRecord {
	owner arc.Arc[Identity]
	list  arc.Arc[Identity]
mut:
	snapshot TabSnapshot
}

struct LookupJob {
	id       u64
	marker   arc.Weak[Identity]
	callback LookupCallback
}

struct WaitJob {
	id      u64
	marker  arc.Weak[Identity]
	request WaitRequest
}

struct SubscriptionRecord {
	id     u64
	marker arc.Weak[Identity]
	list   arc.Weak[Identity]
	panel  arc.Weak[Identity]
	kind   ListSubscription
}

struct MockHost {
mut:
	next_id       u64 = 100
	events        []string
	lists         []ListRecord
	tabs          []TabRecord
	active_tab    ?u64
	display_list  ?u64
	setting       GitDiffSetting = .default_branch
	lookups       []LookupJob
	waits         []WaitJob
	subscriptions []SubscriptionRecord
	deferred      []DeferredPicker
	modals        []PickerRequest
	embedded      []PickerRequest
	dismissals    []DismissCallback
	deployments   []DeployRequest
	moved         []StatusEntry
	protect_wait  bool
}

fn (mut host MockHost) next() u64 {
	host.next_id++
	return host.next_id
}

fn (host &MockHost) repository_id(entity_id u64) u64 { return entity_id + 1000 }

fn (host &MockHost) list_snapshot(id u64) ListSnapshot {
	for i in 0 .. host.lists.len {
		if host.lists[i].owner.get().id == id { return host.lists[i].snapshot.clone() }
	}
	panic('unknown list ${id}')
}

fn (host &MockHost) active_branch_diff(_ u64) ?arc.Arc[Identity] {
	id := host.active_tab or { return none }
	for i in 0 .. host.tabs.len {
		if host.tabs[i].owner.get().id == id { return host.tabs[i].owner.clone() }
	}
	return none
}

fn (host &MockHost) branch_diff_items(_ u64) []arc.Arc[Identity] {
	mut result := []arc.Arc[Identity]{}
	for i in 0 .. host.tabs.len { result << host.tabs[i].owner.clone() }
	return result
}

fn (host &MockHost) branch_diff_list(id u64) arc.Arc[Identity] {
	for i in 0 .. host.tabs.len {
		if host.tabs[i].owner.get().id == id { return host.tabs[i].list.clone() }
	}
	panic('unknown tab ${id}')
}

fn (host &MockHost) tab_snapshot(id u64) TabSnapshot {
	for i in 0 .. host.tabs.len {
		if host.tabs[i].owner.get().id == id { return host.tabs[i].snapshot.clone() }
	}
	panic('unknown tab ${id}')
}

fn (host &MockHost) project_path_to_repo_path(_ u64, path &ProjectPath) ?string {
	if path.worktree_id != 1 || !path.path.starts_with('root/') { return none }
	return path.path[5..]
}

fn (host &MockHost) git_diff_setting(_ u64) GitDiffSetting { return host.setting }

fn (host &MockHost) display_diff_for_repo(_ u64, _ u64) ?arc.Arc[Identity] {
	id := host.display_list or { return none }
	for i in 0 .. host.lists.len {
		if host.lists[i].owner.get().id == id { return host.lists[i].owner.clone() }
	}
	return none
}

fn (host &MockHost) status_staging(status FileStatus) Staging {
	if status.index_code == 0 { return .unstaged }
	if status.worktree_code == 0 { return .staged }
	return .partially_staged
}

fn (host &MockHost) entry_menu_titles(count int) EntryMenuTitles {
	return EntryMenuTitles{
		view_file:          'View ${count} Files'
		copy_path:          'Copy ${count} Paths'
		copy_relative_path: 'Copy ${count} Relative Paths'
		view_file_history:  'History of ${count} Files'
	}
}

fn (mut host MockHost) set_changes_tab(id u64) { host.events << 'tab:${id}' }

fn (mut host MockHost) update_visible_entries(id u64) { host.events << 'update:${id}' }

fn (mut host MockHost) schedule_visible_entries_update(id u64) { host.events << 'schedule:${id}' }

fn (mut host MockHost) notify(id u64) { host.events << 'notify:${id}' }

fn (mut host MockHost) start_default_branch(repo u64, force bool, callback LookupCallback) Lease {
	assert force
	id := host.next()
	result := lease(id)
	host.events << 'lookup:${repo}'
	host.lookups << LookupJob{ id: id, marker: result.marker.downgrade(), callback: callback }
	return result
}

fn fail_if_canceled(_ u64) { panic('the running wait was canceled instead of detached') }

fn (mut host MockHost) start_lookup_wait(request WaitRequest) Lease {
	id := host.next()
	result := Lease{
		id:      id
		marker:  identity(id)
		release: if host.protect_wait {
			fail_if_canceled
		} else {
			no_release
		}
	}
	host.waits << WaitJob{ id: id, marker: result.marker.downgrade(), request: request }
	host.events << 'wait:${id}'
	return result
}

fn (mut host MockHost) defer_base_picker(request DeferredPicker) {
	host.events << 'defer'
	host.deferred << request
}

fn (mut host MockHost) toggle_branch_picker(workspace u64, request PickerRequest) {
	host.events << 'modal:${workspace}'
	host.modals << request
}

fn (mut host MockHost) create_diff_list(base DiffBase, store arc.Arc[Identity], repo arc.Arc[Identity]) arc.Arc[Identity] {
	assert store.get().id == 3
	id := host.next()
	owner := identity(id)
	host.lists << ListRecord{ owner: owner.clone(), snapshot: ListSnapshot{ diff_base: base, repository_id: repo.get().id + 1000 } }
	host.events << 'list:${id}'
	return owner
}

fn (mut host MockHost) set_list_repository(id u64, repo arc.Arc[Identity]) {
	for i in 0 .. host.lists.len {
		if host.lists[i].owner.get().id == id {
			old := host.lists[i].snapshot.clone()
			host.lists[i].snapshot = ListSnapshot{ ...old, repository_id: repo.get().id + 1000 }
			host.events << 'repo:${id}'
			return
		}
	}
	panic('unknown list')
}

fn (mut host MockHost) set_list_diff_base(id u64, base DiffBase) {
	for i in 0 .. host.lists.len {
		if host.lists[i].owner.get().id == id {
			old := host.lists[i].snapshot.clone()
			host.lists[i].snapshot = ListSnapshot{ ...old, diff_base: base }
			host.events << 'base:${id}'
			return
		}
	}
	panic('unknown list')
}

fn (mut host MockHost) subscribe_list(list arc.Weak[Identity], panel arc.Weak[Identity], kind ListSubscription) Lease {
	id := host.next()
	result := lease(id)
	host.subscriptions << SubscriptionRecord{ id: id, marker: result.marker.downgrade(), list: list, panel: panel, kind: kind }
	return result
}

fn (mut host MockHost) deploy_branch_diff(request DeployRequest) {
	host.events << 'deploy'
	host.deployments << request
}

fn (mut host MockHost) move_diff_to_entry(tab u64, entry StatusEntry) {
	host.events << 'move:${tab}'
	host.moved << entry
}

fn (mut host MockHost) create_menu() arc.Arc[Identity] { return identity(host.next()) }

fn (mut host MockHost) create_embedded_picker(request PickerRequest) NativePicker {
	host.embedded << request
	return NativePicker{ view: identity(host.next()), focus: identity(host.next()) }
}

fn (mut host MockHost) subscribe_picker_dismiss(_ &arc.Arc[Identity], callback DismissCallback) Lease {
	host.dismissals << callback
	return lease(host.next())
}

fn (mut host MockHost) hide_menu(id u64) { host.events << 'hide:${id}' }

fn (mut host MockHost) select_submenu_parent(id u64) { host.events << 'parent:${id}' }

fn (mut host MockHost) log_error(message string) { host.events << 'error:${message}' }

fn sample_panel(workspace &arc.Arc[Identity]) Panel {
	mut panel := new_panel(1, workspace, identity(2), identity(3), identity(4), identity(5))
	panel.active_repository << identity(30)
	return panel
}

fn (mut host MockHost) add_tab(tab_id u64, list_id u64, repo u64, base string, path ?ProjectPath) {
	list := identity(list_id)
	host.lists << ListRecord{ owner: list.clone(), snapshot: ListSnapshot{ diff_base: DiffBase{ kind: .merge, base_ref: base.clone() }, repository_id: repo, statuses: []StatusPath{} } }
	host.tabs << TabRecord{ owner: identity(tab_id), list: list, snapshot: TabSnapshot{ diff_base: DiffBase{ kind: .merge, base_ref: base }, repository_id: repo, active_project_path: path } }
}

fn default_is(base &BranchBase, kind DefaultKind, name string) bool {
	return base.default_branch.kind == kind && base.default_branch.name == name
}

fn lookup_alive(host &MockHost, index int) bool {
	owner := host.lookups[index].marker.upgrade() or { return false }
	return owner.get().id == host.lookups[index].id
}

fn wait_alive(host &MockHost, index int) bool {
	owner := host.waits[index].marker.upgrade() or { return false }
	return owner.get().id == host.waits[index].id
}

fn finish_default(index int, result LookupResult, mut panel Panel, mut host MockHost) {
	callback := host.lookups[index].callback.clone()
	complete_default_lookup(&callback, result, mut panel, mut host)
}

fn finish_wait(index int, mut panel Panel, mut host MockHost) {
	callback := host.waits[index].request.clone()
	id := host.waits[index].id
	complete_lookup_wait(&callback, id, mut panel, mut host)
}

fn empty_text(panel &Panel, host &MockHost) string {
	node := panel.render_no_branch_changes_ui(host)
	assert node.padding_x == 4 && node.children[0].color == 'Muted'
	return node.children[0].label.clone()
}

fn test_default_predicates_and_picked_precedence() {
	for kind in [DefaultKind.not_loaded, .loading, .found, .missing] {
		for stale in [false, true] {
			mut base := new_branch_base()
			base.default_branch = DefaultBranch{
				kind: kind
				name: if kind == .found {
					'main'
				} else {
					''
				}
			}
			base.default_is_stale = stale
			assert base.is_resolving() == (kind in [.not_loaded, .loading])
			assert base.is_unavailable() == (kind == .missing)
			assert base.needs_lookup_to_decide() == (kind in [.not_loaded, .loading] || (kind == .missing && stale))
			assert base.needs_lookup() == (kind == .not_loaded || (kind in [.found, .missing] && stale))
			if kind == .found {
				assert base.effective() == ?string('main')
			} else {
				assert base.effective() == none
			}
			base.picked = 'chosen'.to_owned()
			assert base.effective() == ?string('chosen')
			assert !base.is_resolving() && !base.is_unavailable()
			assert !base.needs_lookup_to_decide() && !base.needs_lookup()
		}
	}
}

fn test_mode_transitions_cancel_wait_before_early_return_and_release_ui_resources() {
	workspace := identity(10)
	mut panel := sample_panel(&workspace)
	mut host := MockHost{}
	panel.show_branch_changes(mut host)
	assert !panel.is_branch_mode() && host.lookups.len == 1 && host.waits.len == 1
	assert lookup_alive(&host, 0) && wait_alive(&host, 0)
	panel.branch_base.picked = 'adopted'.to_owned()
	panel.enter_uncommitted_mode(mut host)
	assert panel.branch_base.pending_show.len == 0 && panel.branch_base.picked == none
	assert lookup_alive(&host, 0) && !wait_alive(&host, 0)
	assert host.events.filter(it == 'update:1').len == 0
	panel.marks = ['src/a']
	panel.bulk_staging << lease(88)
	staging := panel.bulk_staging[0].marker.downgrade()
	panel.context_menu << identity(89)
	context := panel.context_menu[0].downgrade()
	panel.selected_entry = 0
	panel.show_branch_changes_since('feature', mut host)
	assert panel.is_branch_mode() && panel.branch_lists.len == 1
	assert panel.marks.len == 0 && panel.bulk_staging.len == 0 && panel.context_menu.len == 0 && panel.selected_entry == none
	assert staging.upgrade() == none && context.upgrade() == none
	count := host.events.len
	panel.enter_branch_mode(mut host)
	assert host.events.len == count
	panel.enter_uncommitted_mode(mut host)
	assert panel.branch_lists.len == 0 && panel.branch_base.picked == none
	assert panel.branch_base.default_branch.kind == .loading
	assert host.subscriptions[0].marker.upgrade() == none
}

fn test_lookup_generations_rebinding_refresh_and_error_layers() {
	workspace := identity(10)
	mut panel := sample_panel(&workspace)
	mut host := MockHost{}
	panel.show_branch_changes(mut host)
	assert panel.branch_base.default_lookup.strong_count() == 2
	old_generation := panel.branch_base.default_lookup_count
	panel.resolve_default_branch(mut host)
	assert host.lookups.len == 2 && host.waits.len == 2
	assert !lookup_alive(&host, 0) && !wait_alive(&host, 0)
	assert panel.branch_base.default_lookup_count == old_generation + 1
	finish_default(0, LookupResult{ kind: .found, name: 'outdated' }, mut panel, mut host)
	finish_wait(0, mut panel, mut host)
	assert default_is(&panel.branch_base, .loading, '') && panel.branch_base.pending_show.len == 1
	finish_default(1, LookupResult{ kind: .found, name: 'main' }, mut panel, mut host)
	host.protect_wait = true
	panel.show_after_lookup(ShowRequest{}, mut host)
	finish_wait(2, mut panel, mut host)
	host.protect_wait = false
	assert panel.is_branch_mode() && default_is(&panel.branch_base, .found, 'main')
	assert panel.branch_base.pending_show.len == 0 && panel.branch_base.default_lookup.strong_count() == 1
	panel.default_branch_may_have_changed(mut host)
	assert host.lookups.len == 3 && default_is(&panel.branch_base, .found, 'main')
	assert !panel.branch_base.is_resolving()
	previous_updates := host.events.filter(it == 'update:1').len
	finish_default(2, LookupResult{ kind: .found, name: 'release' }, mut panel, mut host)
	assert panel.branch_base.effective() == ?string('release')
	assert host.events.filter(it == 'update:1').len == previous_updates + 1
	panel.resolve_default_branch(mut host)
	finish_default(3, LookupResult{ kind: .repository_error, error_message: 'remote failure' }, mut panel, mut host)
	assert default_is(&panel.branch_base, .missing, '') && 'error:remote failure' in host.events
	panel.resolve_default_branch(mut host)
	errors := host.events.filter(it.starts_with('error:')).len
	finish_default(4, LookupResult{ kind: .task_error, error_message: 'canceled' }, mut panel, mut host)
	assert host.events.filter(it.starts_with('error:')).len == errors
	panel.active_repository = []arc.Arc[Identity]{}
	count := host.lookups.len
	panel.resolve_default_branch(mut host)
	assert host.lookups.len == count && !panel.branch_base.default_is_stale
}

fn test_request_replacement_adoption_empty_button_and_manual_picker_order() {
	workspace := identity(10)
	mut panel := sample_panel(&workspace)
	mut host := MockHost{}
	host.add_tab(40, 50, 1030, 'topic', none)
	host.active_tab = 40
	panel.follow_active_branch_diff(mut host)
	assert panel.branch_base.picked == none
	panel.show_branch_changes_and_open_diff(mut host)
	assert !panel.is_branch_mode() && host.waits.len == 1
	panel.show_branch_changes(mut host)
	assert panel.branch_base.picked == ?string('topic') && host.waits.len == 2
	assert !wait_alive(&host, 0) && !panel.is_branch_mode()
	finish_default(0, LookupResult{ kind: .found, name: 'main' }, mut panel, mut host)
	finish_wait(1, mut panel, mut host)
	assert panel.is_branch_mode() && panel.branch_base.effective() == ?string('topic') && host.deployments.len == 0
	panel.enter_uncommitted_mode(mut host)
	panel.show_branch_changes_and_open_diff(mut host)
	assert panel.branch_base.effective() == ?string('main') && host.deployments.len == 1
	assert host.deployments[0].base_ref == 'main'
	panel.enter_uncommitted_mode(mut host)
	panel.branch_base.default_branch = DefaultBranch{ kind: .missing }
	panel.choose_branch_base(mut host)
	assert host.deferred.len == 1 && host.modals.len == 0
	deferred := host.deferred.pop()
	run_deferred_picker(deferred, mut host)
	assert host.modals.len == 1 && host.modals[0].repository.len == 1
	callback := host.modals[0].on_select.clone()
	apply_base_picked(&callback, 'picked', mut panel, mut host)
	assert panel.is_branch_mode() && panel.branch_base.effective() == ?string('picked')
	panel.enter_uncommitted_mode(mut host)
	panel.branch_base.default_branch = DefaultBranch{ kind: .not_loaded }
	panel.show_branch_changes(mut host)
	panel.choose_branch_base(mut host)
	assert panel.branch_base.pending_show.len == 0
	finish_wait(host.waits.len - 1, mut panel, mut host)
	assert host.deferred.len == 1
}

fn test_branch_list_reuse_repository_switch_events_and_failed_reload_hiding() {
	workspace := identity(10)
	mut panel := sample_panel(&workspace)
	mut host := MockHost{}
	panel.sync_branch_list(mut host)
	assert host.lists.len == 0
	panel.show_branch_changes_since('main', mut host)
	list_id := panel.branch_lists[0].list.get().id
	assert host.lists.len == 1
	host.lists[0].snapshot = ListSnapshot{
		diff_base:     DiffBase{ kind: .merge, base_ref: 'main' }
		repository_id: 1030
		statuses:      [
			StatusPath{ repo_path: 'a', status: FileStatus{ index_code: 1 } },
			StatusPath{ repo_path: 'b', status: FileStatus{ index_code: 1, worktree_code: 2 } },
		]
	}
	entries := panel.branch_status_entries(&host)
	assert entries.len == 2 && entries[0].staging == .staged && entries[1].staging == .partially_staged
	assert entries[0].diff_stat == none && entries[0].repo_path == 'a'
	panel.sync_branch_list(mut host)
	assert host.lists.len == 1 && host.events.filter(it.starts_with('base:')).len == 0
	panel.active_repository = [identity(31)]
	panel.show_branch_changes_since('next', mut host)
	assert panel.branch_lists[0].list.get().id == list_id
	assert host.lists[0].snapshot.repository_id == ?u64(1031)
	assert host.lists[0].snapshot.diff_base.base_ref == 'next'
	old := host.lists[0].snapshot.clone()
	host.lists[0].snapshot = ListSnapshot{ ...old, tree_diff_error: 'bad revision' }
	assert panel.branch_status_entries(&host).len == 0
	assert empty_text(&panel, &host) == "Couldn't load branch changes"
	list := panel.branch_lists[0].list.clone()
	token := panel.identity.downgrade()
	previous := host.events.filter(it == 'schedule:1').len
	on_list_event(&token, &list, .displayed, .file_list_changed, mut panel, mut host)
	on_list_event(&token, &list, .displayed, .diff_base_changed, mut panel, mut host)
	assert host.events.filter(it == 'schedule:1').len == previous + 2
	panel.active_repository = []arc.Arc[Identity]{}
	panel.sync_branch_list(mut host)
	assert panel.branch_lists.len == 0 && host.subscriptions[0].marker.upgrade() == none
}

fn test_followed_tabs_adopt_only_merge_bases_of_active_repository_and_reset() {
	workspace := identity(10)
	mut panel := sample_panel(&workspace)
	mut host := MockHost{}
	host.add_tab(40, 50, 1031, 'topic', none)
	host.active_tab = 40
	panel.follow_active_branch_diff(mut host)
	assert panel.branch_base.picked == none && host.subscriptions.len == 1
	panel.follow_active_branch_diff(mut host)
	assert host.subscriptions.len == 1
	panel.adopt_followed_branch_diff_base(mut host)
	assert panel.branch_base.picked == none
	panel.active_repository = [identity(31)]
	panel.reset_branch_state(mut host)
	assert panel.branch_base.default_lookup_count == 1 && panel.branch_base.followed.len == 1
	assert panel.branch_base.picked == none
	panel.show_branch_changes(mut host)
	assert panel.branch_base.effective() == ?string('topic') && host.lookups.len == 0
	list := host.tabs[0].list.clone()
	token := panel.identity.downgrade()
	host.set_list_diff_base(50, DiffBase{ kind: .merge, base_ref: 'new-topic' })
	previous := host.events.filter(it == 'update:1').len
	on_list_event(&token, &list, .followed, .file_list_changed, mut panel, mut host)
	assert panel.branch_base.effective() == ?string('topic')
	on_list_event(&token, &list, .followed, .diff_base_changed, mut panel, mut host)
	assert panel.branch_base.effective() == ?string('new-topic')
	assert host.events.filter(it == 'update:1').len == previous + 1
	host.set_list_diff_base(50, DiffBase{ kind: .head })
	on_list_event(&token, &list, .followed, .diff_base_changed, mut panel, mut host)
	assert panel.branch_base.effective() == ?string('new-topic')
	panel.enter_uncommitted_mode(mut host)
	host.set_list_diff_base(50, DiffBase{ kind: .merge, base_ref: 'ignored' })
	on_list_event(&token, &list, .followed, .diff_base_changed, mut panel, mut host)
	assert panel.branch_base.picked == none
	host.active_tab = none
	panel.follow_active_branch_diff(mut host)
	assert panel.branch_base.followed.len == 0
}

fn test_existing_tabs_display_diff_setting_and_selected_entry_navigation() {
	workspace := identity(10)
	mut panel := sample_panel(&workspace)
	mut host := MockHost{}
	panel.branch_base.picked = 'main'.to_owned()
	host.add_tab(40, 50, 1030, 'main', ProjectPath{ worktree_id: 1, path: 'root/src/a' })
	host.add_tab(41, 51, 1030, 'other', none)
	host.display_list = 51
	host.active_tab = 40
	panel.open_branch_diff(StatusEntry{ repo_path: 'src/a' }, mut host)
	assert host.deployments[0].list[0].get().id == 50
	assert host.deployments[0].project.get().id == 2 && host.deployments[0].repository.get().id == 30
	entry := StatusEntry{ repo_path: 'src/a' }
	active := panel.branch_diff_showing(&entry, &host) or { panic('expected active diff') }
	assert active.get().id == 40
	wrong := StatusEntry{ repo_path: 'src/b' }
	assert panel.branch_diff_showing(&wrong, &host) == none
	panel.entries = [Entry{}, Entry{ status: entry.clone() }]
	panel.selected_entry = 0
	panel.move_branch_diff_to_entry(mut host)
	assert host.moved.len == 0
	panel.selected_entry = 1
	panel.move_branch_diff_to_entry(mut host)
	assert host.moved.len == 1 && host.moved[0].repo_path == 'src/a'
	host.tabs = []TabRecord{}
	host.display_list = 50
	panel.open_branch_diff(none, mut host)
	assert host.deployments[1].list[0].get().id == 50
	host.setting = .head
	panel.open_branch_diff(none, mut host)
	assert host.deployments[2].list.len == 0
	host.setting = .default_branch
	host.display_list = 51
	panel.open_branch_diff(none, mut host)
	assert host.deployments[3].list.len == 0
	assert host.events.filter(it.starts_with('list:')).len == 0
	assert host.events.filter(it.starts_with('base:')).len == 0
}

fn test_menu_layout_submenu_cancel_selection_and_dismiss_behavior() {
	workspace := identity(10)
	mut panel := sample_panel(&workspace)
	mut host := MockHost{}
	trigger := panel.render_changes_mode_menu()
	assert trigger.id == 'git-panel-changes-mode' && trigger.anchor == 'TopLeft'
	assert trigger.children[0].label == 'Uncommitted' && trigger.children[0].icon_size == 'XSmall'
	assert trigger.children[0].tooltip == 'Choose Which Changes to Show'
	token := panel.identity.downgrade()
	menu := changes_mode_menu(&token, &panel, mut host)
	assert menu.nodes[0].checked && menu.nodes[0].check_position == 'End'
	assert menu.nodes[1].label == 'Compare Against Base'
	panel.show_branch_changes(mut host)
	mut embedded := compare_against_base_submenu(menu, &token, mut panel, mut host)
	assert panel.branch_base.pending_show.len == 0 && host.embedded.len == 1
	assert embedded.embedded.len == 1 && embedded.focus.len == 1
	assert embedded.embedded[0].strong_count() == 1 && embedded.focus[0].strong_count() == 1
	dismiss := host.dismissals[0].clone()
	dismiss_embedded_picker(&dismiss, mut host)
	assert host.events.last() == 'parent:${embedded.identity.get().id}'
	selection_callback := host.embedded[0].on_select.clone()
	apply_base_picked(&selection_callback, 'topic', mut panel, mut host)
	dismiss_embedded_picker(&dismiss, mut host)
	assert host.events.last() == 'hide:5'
	assert panel.render_changes_mode_menu().children[0].label == 'Since topic'
	branch_menu := changes_mode_menu(&token, &panel, mut host)
	assert !branch_menu.nodes[0].checked
	activate_uncommitted(&token, mut panel, mut host)
	assert !panel.is_branch_mode()
	panel.changes_mode = .branch
	panel.branch_base.default_branch = DefaultBranch{ kind: .missing }
	assert panel.render_changes_mode_menu().children[0].label == 'Branch Changes'
	embedded.nodes = []Node{}
}

fn test_empty_state_precedence_and_context_menu_matrix() {
	workspace := identity(10)
	mut panel := sample_panel(&workspace)
	mut host := MockHost{}
	assert empty_text(&panel, &host) == 'Loading branch changes…'
	panel.branch_base.default_branch = DefaultBranch{ kind: .missing }
	assert empty_text(&panel, &host) == 'No default branch found. Pick a base branch.'
	panel.show_branch_changes_since('main', mut host)
	assert empty_text(&panel, &host) == 'Loading branch changes…'
	old := host.lists[0].snapshot.clone()
	host.lists[0].snapshot = ListSnapshot{ ...old, statuses: []StatusPath{} }
	assert empty_text(&panel, &host) == 'No changes since main'
	panel.branch_base.default_is_stale = true
	assert empty_text(&panel, &host) == 'No changes since main'
	for target in [TargetKind.file, .directory, .bulk] {
		for history in [false, true] {
			menu := panel.build_branch_context_menu(3, target, history, mut host)
			assert menu.focus[0].get().id == 4
			if target == .directory {
				assert menu.nodes.len == 2 && menu.nodes[0].action == .copy_path
			} else {
				assert menu.nodes.len == if history { 7 } else { 5 }
				assert menu.nodes[0].action == .confirm && menu.nodes[1].label == 'View 3 Files'
				if history {
					assert menu.nodes[6].action == .file_history
				}
			}
		}
	}
}

fn retained_handles(workspace &arc.Arc[Identity], mut host MockHost) (arc.Arc[Identity], arc.Weak[Identity], arc.Weak[Identity]) {
	mut panel := sample_panel(workspace)
	panel.show_branch_changes(mut host)
	weak_panel := panel.identity.downgrade()
	weak_lookup := panel.branch_base.default_lookup.get().marker.downgrade()
	panel.cancel_pending_branch_changes()
	assert panel.branch_base.default_lookup.strong_count() == 1
	panel.show_branch_changes_since('main', mut host)
	list := panel.branch_list() or { panic('missing list') }
	return list, weak_panel, weak_lookup
}

fn gone_picker(mut host MockHost) DeferredPicker {
	workspace := identity(20)
	mut panel := sample_panel(&workspace)
	panel.choose_branch_base(mut host)
	return host.deferred.pop()
}

fn test_retained_public_list_handles_weak_callbacks_and_resource_release() {
	workspace := identity(10)
	mut host := MockHost{}
	list, weak_panel, weak_lookup := retained_handles(&workspace, mut host)
	assert weak_panel.upgrade() == none && weak_lookup.upgrade() == none
	assert host.subscriptions[0].marker.upgrade() == none
	assert list.strong_count() == 2
	host.lists = []ListRecord{}
	assert list.strong_count() == 1
	mut other := sample_panel(&workspace)
	callback := on_base_picked(weak_panel.clone(), ShowRequest{})
	apply_base_picked(&callback, 'stale', mut other, mut host)
	assert other.branch_base.picked == none
	dead_menu := changes_mode_menu(&weak_panel, &other, mut host)
	assert dead_menu.nodes[0].checked
	request := gone_picker(mut host)
	run_deferred_picker(request, mut host)
	assert host.modals.len == 0
}
