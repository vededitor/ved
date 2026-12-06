module sidebarrecentprojects

import sync.arc

struct TestFs {}

fn (_ &TestFs) native_name() string { return 'fs' }

struct TestApplication {}

fn (_ &TestApplication) native_name() string { return 'complete app' }

struct TestDb {}

fn (_ &TestDb) native_name() string { return 'db' }

struct TestGroup implements Owned {
	id i64
}

fn (key &TestGroup) matches_identity(other &GroupIdentity) bool {
	if other is TestGroup { return key.id == other.id }
	return false
}

struct TestRemote {
	host   string
	ssh    bool
	filled bool
}

fn (value &TestRemote) display_name() string {
	return if value.filled { '${value.host}:settings' } else { value.host.clone() }
}

fn (value &TestRemote) is_ssh() bool { return value.ssh }

struct TestHighlight {
	text string
}

fn (value &TestHighlight) plain_text() string { return value.text.clone() }

struct Cancellation {
	count arc.Atomic[int]
}

fn (mut lease Cancellation) cancel() { lease.count.add(1) }

struct TestState implements Drop {
	database  arc.Arc[WorkspaceDb]
	window    arc.Arc[MultiWorkspaceWindow]
	cancelled arc.Atomic[int]
mut:
	listeners          []PickerDismissBinding
	loads              []LoadTask
	local_tasks        []LocalOpenTask
	remote_tasks       []RemoteOpenTask
	recent             []RecentWorkspace
	prompts            []string
	opened_paths       []string
	connections        []string
	requesting         []u64
	actions            []OpenAction
	events             []string
	fuzzy_queries      []string
	fuzzy_candidates   []string
	highlight_offsets  []uint
	fuzzy_max          uint
	queries            int
	updates            int
	focuses            []u64
	dismissals         int
	popover_dismissals int
	fills              int
	opened_local       int
	db_error           bool
	has_window         bool = true
	initial_query      string
}

fn (mut state TestState) drop() {
	state.database.drop()
	state.window.drop()
	state.cancelled.drop()
	for state.listeners.len > 0 { drop_owned(state.listeners.pop()) }
	for state.loads.len > 0 { drop_owned(state.loads.pop()) }
	for state.local_tasks.len > 0 { drop_owned(state.local_tasks.pop()) }
	for state.remote_tasks.len > 0 { drop_owned(state.remote_tasks.pop()) }
	for state.recent.len > 0 { drop_owned(state.recent.pop()) }
	unsafe {
		state.listeners.free()
		state.loads.free()
		state.local_tasks.free()
		state.remote_tasks.free()
		state.recent.free()
		state.prompts.free()
		state.opened_paths.free()
		state.connections.free()
		state.requesting.free()
		state.actions.free()
		state.events.free()
		state.fuzzy_queries.free()
		state.fuzzy_candidates.free()
		state.highlight_offsets.free()
		state.focuses.free()
	}
}

struct TestHost {
	state arc.Arc[TestState]
}

fn new_host() TestHost {
	return TestHost{ state: arc.new(TestState{ database: arc.new(WorkspaceDb(TestDb{})), window: arc.new(MultiWorkspaceWindow{ id: 55 }), cancelled: arc.new_atomic(0) }) }
}

fn sample_workspace(id ?i64) arc.Arc[Workspace] {
	return arc.new(Workspace{ database_id: id, app_state: arc.new(AppState{ fs: arc.new(Fs(TestFs{})), values: [arc.new(AppStateValue(TestApplication{}))] }) })
}

fn sample_recent(id i64, identity []string, location Location) RecentWorkspace {
	mut identities := []Path{}
	for i in 0 .. identity.len { identities << path(identity[i].clone()) }
	return RecentWorkspace{ workspace_id: id, identity_paths: identities, paths: [path('/open/${id}')], location: location, group_key: arc.new(GroupIdentity(TestGroup{ id: id })) }
}

fn delegate_for(owner &arc.Arc[Workspace]) SidebarRecentProjectsDelegate {
	return new_delegate(owner.downgrade(), []arc.Arc[GroupIdentity]{}, arc.new(FocusHandle{ id: 7 }))
}

fn sample_remote(host string, ssh bool) Location {
	return remote_location(remote_connection(TestRemote{ host: host, ssh: ssh }))
}

fn (_ &TestHost) new_focus_handle() !arc.Arc[FocusHandle] { return arc.new(FocusHandle{ id: 1 }) }

fn (host &TestHost) new_picker(delegate SidebarRecentProjectsDelegate, configuration PickerConfig) !arc.Arc[Picker] {
	return arc.new(Picker{ delegate: delegate, focus: arc.new(FocusHandle{ id: 2 }), configuration: configuration, query: host.state.get().initial_query.clone() })
}

fn (host &TestHost) subscribe_picker(_ &arc.Arc[Picker], listener PickerDismissBinding) !Subscription {
	mut state := unsafe { host.state.get() }
	state.listeners << listener
	return subscription(Cancellation{ count: state.cancelled.clone() })
}

fn (host &TestHost) global_database() !arc.Arc[WorkspaceDb] {
	return host.state.get().database.clone()
}

fn (host &TestHost) schedule_load(task LoadTask) ! {
	mut state := unsafe { host.state.get() }
	state.loads << task
}

fn (host &TestHost) recent_projects(_ &arc.Arc[WorkspaceDb], fs &arc.Arc[Fs]) ![]RecentWorkspace {
	assert fs.get().native_name() == 'fs'
	mut state := unsafe { host.state.get() }
	state.queries++
	if state.db_error { return error('query failed') }
	mut results := []RecentWorkspace{}
	for state.recent.len > 0 { results << state.recent.pop_left() }
	return results
}

fn (host &TestHost) log_error(message string) ! {
	mut state := unsafe { host.state.get() }
	state.events << message
}

fn (host &TestHost) update_picker_matches(picker &arc.Arc[Picker], query string) ! {
	mut state := unsafe { host.state.get() }
	state.updates++
	picker.get().delegate.update_matches(query, host)!
}

fn (host &TestHost) focus(handle &arc.Arc[FocusHandle]) ! {
	mut state := unsafe { host.state.get() }
	state.focuses << handle.get().id
}

fn (host &TestHost) dismiss_popover(_ &arc.Arc[SidebarRecentProjects]) ! {
	mut state := unsafe { host.state.get() }
	state.popover_dismissals++
}

fn (host &TestHost) dismiss_picker(_ &arc.Arc[DelegateState]) ! {
	mut state := unsafe { host.state.get() }
	state.dismissals++
	state.events << 'dismiss'
}

fn (_ &TestHost) compact_path(value &Path) !Path { return value.clone() }

fn (_ &TestHost) lossy_path_text(value &Path) !string { return value.bytes.bytestr() }

fn (host &TestHost) fuzzy_match(candidates &[]Candidate, query string, max_results uint) ![]StringMatch {
	mut state := unsafe { host.state.get() }
	state.fuzzy_queries << query
	state.fuzzy_max = max_results
	mut matches := []StringMatch{}
	for i in 0 .. (*candidates).len { state.fuzzy_candidates << (*candidates)[i].string.clone() }
	for n in 0 .. (*candidates).len {
		i := (*candidates).len - 1 - n
		matches << StringMatch{ candidate_id: (*candidates)[i].id, score: 5, positions: [uint(0)], string: (*candidates)[i].string.clone() }
	}
	return matches
}

fn (host &TestHost) multi_workspace_window() !WindowOption {
	if !host.state.get().has_window { return WindowOption{} }
	return WindowOption{ values: [host.state.get().window.clone()] }
}

fn (host &TestHost) defer_local_open(task LocalOpenTask) ! {
	mut state := unsafe { host.state.get() }
	state.local_tasks << task
}

fn (host &TestHost) open_local_and_detach_log(window &arc.Arc[MultiWorkspaceWindow], paths []Path, mode OpenMode) ! {
	assert window.get().id == 55 && mode == .activate
	mut state := unsafe { host.state.get() }
	state.opened_local++
	for i in 0 .. paths.len { state.opened_paths << paths[i].bytes.bytestr() }
}

fn (host &TestHost) fill_ssh_settings(connection RemoteConnection) !RemoteConnection {
	mut state := unsafe { host.state.get() }
	state.fills++
	mut original := connection
	defer { original.drop() }
	return remote_connection(TestRemote{ host: original.display_name(), ssh: true, filled: true })
}

fn (host &TestHost) spawn_remote(task RemoteOpenTask, error_prompt string) ! {
	mut state := unsafe { host.state.get() }
	state.remote_tasks << task
	state.prompts << error_prompt
}

fn (host &TestHost) open_remote(connection RemoteConnection, paths []Path, app_state arc.Arc[AppState], options OpenOptions) ! {
	mut state := unsafe { host.state.get() }
	mut conn := connection
	defer { conn.drop() }
	mut app := app_state
	defer { app.drop() }
	mut opts := options
	defer { opts.drop() }
	assert app.get().fs.get().native_name() == 'fs'
	assert app.get().values[0].get().native_name() == 'complete app'
	state.connections << conn.display_name()
	for i in 0 .. paths.len { state.opened_paths << paths[i].bytes.bytestr() }
	state.requesting << if opts.requesting_window.len > 0 {
		opts.requesting_window[0].get().id
	} else {
		u64(0)
	}
}

fn (host &TestHost) highlights_for_path(value &Path, _ PathStyle, _ &[]uint, path_start_offset uint) !HighlightResult {
	mut state := unsafe { host.state.get() }
	state.highlight_offsets << path_start_offset
	text := value.bytes.bytestr()
	return HighlightResult{ label: arc.new(HighlightValue(TestHighlight{ text: text.clone() })), matched_text: text }
}

struct LabelBatch implements Drop {
mut:
	labels []arc.Arc[HighlightValue]
}

fn (mut batch LabelBatch) drop() {
	for batch.labels.len > 0 {
		mut label := batch.labels.pop()
		label.drop()
	}
	unsafe { batch.labels.free() }
}

fn (_ &TestHost) join_highlights(labels []arc.Arc[HighlightValue], separator string) !arc.Arc[HighlightValue] {
	mut batch := LabelBatch{ labels: labels }
	defer { batch.drop() }
	mut strings := []string{}
	for i in 0 .. batch.labels.len { strings << batch.labels[i].get().plain_text() }
	return arc.new(HighlightValue(TestHighlight{ text: strings.join(separator) }))
}

fn (_ &TestHost) icon_for_connection(location &Location) !string {
	return if location.kind == .remote { 'remote' } else { 'folder' }
}

fn (host &TestHost) dispatch_action(action OpenAction) ! {
	mut state := unsafe { host.state.get() }
	state.actions << action
	state.events << 'dispatch'
}

fn (_ &TestHost) render(_ PopoverRender) ! {}

fn run_load(host &TestHost) {
	mut state := unsafe { host.state.get() }
	task := state.loads.pop()
	task.run(host) or { panic(err) }
}

fn test_empty_query_filters_current_and_existing_identity_without_reordering() {
	host := new_host()
	workspace_owner_1 := sample_workspace(i64(1))
	delegate := new_delegate(workspace_owner_1.downgrade(), [arc.new(GroupIdentity(TestGroup{ id: 2 }))], arc.new(FocusHandle{ id: 7 }))
	assert name() == 'sidebar recent projects'
	assert *delegate.placeholder_text().get() == 'Search projects…'
	assert (delegate.no_matches_text() or { panic('missing') }) == 'Recently opened projects will show up here'
	delegate.set_workspaces([sample_recent(1, ['current'], local_location()),
		sample_recent(2, ['open'], local_location()),
		sample_recent(3, ['/a', '/b'], sample_remote('host', true)),
		sample_recent(4, ['last'], local_location())])
	delegate.set_selected_index(9)
	ready := delegate.update_matches(' \t ', &host) or { panic(err) }
	assert ready.complete && delegate.selected_index() == 0 && delegate.match_count() == 2
	assert (*delegate.matches())[0].candidate_id == 2 && (*delegate.matches())[0].score == 0 && (*delegate.matches())[0].positions.len == 0
	assert (*delegate.matches())[0].string == '/a/b' && (*delegate.matches())[1].candidate_id == 3
	assert host.state.get().fuzzy_queries.len == 0
	assert (delegate.no_matches_text() or { panic('missing') }) == 'No matches'
}

fn test_fuzzy_query_trims_only_leading_unicode_whitespace_and_passes_limit() {
	host := new_host()
	workspace_owner_2 := sample_workspace(none)
	delegate := delegate_for(&workspace_owner_2)
	delegate.set_workspaces([sample_recent(1, ['one'], local_location()),
		sample_recent(2, ['two'], local_location())])
	delegate.set_selected_index(100)
	delegate.update_matches('\u2003\tquery ', &host) or { panic(err) }
	assert host.state.get().fuzzy_queries == ['query '] && host.state.get().fuzzy_max == 100
	assert host.state.get().fuzzy_candidates == ['one', 'two']
	assert delegate.selected_index() == 0 && (*delegate.matches())[0].candidate_id == 1
}

fn test_render_match_tooltips_unicode_offsets_prefixes_and_global_icon_column() {
	host := new_host()
	workspace_owner_3 := sample_workspace(none)
	delegate := delegate_for(&workspace_owner_3)
	delegate.set_workspaces([
		sample_recent(1, ['é', '/b'], sample_remote('machine', true)),
		sample_recent(2, ['local'], local_location()),
		sample_recent(3, ['solo'], sample_remote('other', false)),
	])
	delegate.update_matches('', &host) or { panic(err) }
	mut row := delegate.render_match(0, true, &host) or { panic(err) }
	assert row.values.len == 1 && row.values[0].selected && row.values[0].show_icon && row.values[0].icon == 'remote'
	assert *row.values[0].prefix[0].get() == 'machine'
	assert *row.values[0].tooltip_path.get() == 'é\n/b\n(machine)'
	assert row.values[0].highlighted.get().plain_text() == 'é, /b'
	assert host.state.get().highlight_offsets == [uint(0), 2]
	weak_label := row.values[0].highlighted.downgrade()
	row.drop()
	assert weak_label.upgrade() == none
	local_row := delegate.render_match(1, false, &host) or { panic(err) }
	assert local_row.values[0].show_icon && local_row.values[0].icon == 'folder' && local_row.values[0].prefix.len == 0
	one := delegate.render_match(2, false, &host) or { panic(err) }
	assert *one.values[0].tooltip_path.get() == 'solo (other)'
	assert (delegate.render_match(99, false, &host) or { panic(err) }).values.len == 0
}

fn test_confirm_local_defers_actual_paths_and_preserves_dismiss_rules() {
	host := new_host()
	workspace_owner_4 := sample_workspace(none)
	delegate := delegate_for(&workspace_owner_4)
	delegate.set_workspaces([sample_recent(7, ['identity'], local_location())])
	delegate.update_matches('', &host) or { panic(err) }
	assert delegate.confirm(false, &host) or { panic(err) }
	assert host.state.get().dismissals == 1 && host.state.get().local_tasks.len == 1 && host.state.get().opened_local == 0
	mut state := unsafe { host.state.get() }
	task := state.local_tasks.pop()
	task.run(&host) or { panic(err) }
	assert state.opened_paths == ['/open/7'] && state.opened_local == 1
	state.has_window = false
	assert delegate.confirm(true, &host) or { panic(err) }
	assert state.dismissals == 2 && state.local_tasks.len == 0
	delegate.set_selected_index(3)
	assert !(delegate.confirm(false, &host) or { panic(err) }) && state.dismissals == 2
	delegate.set_selected_index(0)
	drop_owned(workspace_owner_4)
	assert !(delegate.confirm(false, &host) or { panic(err) }) && state.dismissals == 2
}

fn test_confirm_remote_resolves_ssh_captures_app_and_passes_window_prompt() {
	host := new_host()
	workspace_owner_5 := sample_workspace(none)
	app_weak := workspace_owner_5.get().app_state.downgrade()
	payload_weak := workspace_owner_5.get().app_state.get().values[0].downgrade()
	delegate := delegate_for(&workspace_owner_5)
	delegate.set_workspaces([
		sample_recent(8, ['identity'], sample_remote('host', true)),
		sample_recent(9, ['other'], sample_remote('direct', false)),
	])
	delegate.update_matches('', &host) or { panic(err) }
	assert delegate.confirm(false, &host) or { panic(err) }
	assert host.state.get().fills == 1 && host.state.get().prompts == ['Failed to open project'] && host.state.get().dismissals == 1
	assert delegate.core.get().workspaces[0].location.connections[0].display_name() == 'host'
	delegate.set_selected_index(1)
	mut state := unsafe { host.state.get() }
	state.has_window = false
	assert delegate.confirm(false, &host) or { panic(err) }
	assert state.fills == 1
	drop_owned(workspace_owner_5)
	mut retained := app_weak.upgrade() or { panic('tasks must own app state') }
	retained.drop()
	first := state.remote_tasks.pop_left()
	first.run(&host) or { panic(err) }
	second := state.remote_tasks.pop()
	second.run(&host) or { panic(err) }
	assert state.connections == ['host:settings', 'direct'] && state.opened_paths == [
		'/open/8',
		'/open/9',
	] && state.requesting == [u64(55), 0]
	assert app_weak.upgrade() == none
	assert payload_weak.upgrade() == none
}

fn test_footer_dispatch_then_dismiss_and_weak_callback_expiry() {
	host := new_host()
	workspace_owner_6 := sample_workspace(none)
	delegate := delegate_for(&workspace_owner_6)
	footer := delegate.render_footer()
	assert footer.buttons.len == 2 && footer.buttons[0].id == 'open_local_folder' && footer.buttons[1].id == 'open_remote_folder'
	assert footer.buttons[0].keybinding_focus[0].get().id == 7 && footer.buttons[1].keybinding_focus.len == 0
	assert footer.buttons[0].binding.invoke(&host) or { panic(err) }
	assert footer.buttons[1].binding.invoke(&host) or { panic(err) }
	assert host.state.get().events == ['dispatch', 'dismiss', 'dispatch', 'dismiss']
	assert host.state.get().actions[0].kind == .open_local && (host.state.get().actions[0].create_new_window or { true }) == false
	assert host.state.get().actions[1].kind == .open_remote && !host.state.get().actions[1].from_existing_connection
	delegate.dismissed()
	drop_owned(delegate)
	assert !(footer.buttons[0].binding.invoke(&host) or { panic(err) })
}

fn test_popover_loads_async_reuses_current_query_focus_and_picker_events() {
	host := new_host()
	workspace_owner_7 := sample_workspace(none)
	mut state := unsafe { host.state.get() }
	state.recent << sample_recent(1, ['loaded'], local_location())
	ignored := arc.new(FocusHandle{ id: 99 })
	ignored_weak := ignored.downgrade()
	pop := popover(workspace_owner_7.downgrade(), []arc.Arc[GroupIdentity]{}, ignored, &host) or { panic(err) }
	assert ignored_weak.upgrade() == none
	assert pop.get().focus_handle().get().id == 2 && pop.get().picker.get().delegate.core.get().focus.get().id == 2
	assert state.focuses == [u64(2)] && state.queries == 0
	config := &pop.get().picker.get().configuration
	assert config.list && config.measure_all && config.scrollbar && config.initial_width_rem == 18 && config.popover
	mut picker := unsafe { pop.get().picker.get() }
	picker.query = ' late'
	run_load(&host)
	assert state.queries == 1 && state.updates == 1 && state.fuzzy_queries == ['late'] && pop.get().picker.get().delegate.match_count() == 1
	assert state.listeners[0].invoke(&host) or { panic(err) }
	assert state.popover_dismissals == 1
	rendered := pop.get().render()
	assert rendered.key_context == 'SidebarRecentProjects' && rendered.width_rem == 18
}

fn test_load_error_no_filesystem_and_expired_popover_release_results() {
	host := new_host()
	workspace_owner_8 := sample_workspace(none)
	mut state := unsafe { host.state.get() }
	state.db_error = true
	pop := popover(workspace_owner_8.downgrade(), []arc.Arc[GroupIdentity]{}, arc.new(FocusHandle{}), &host) or { panic(err) }
	run_load(&host)
	assert state.events == ['query failed'] && state.updates == 1 && pop.get().picker.get().delegate.match_count() == 0
	dead := workspace_owner_8.downgrade()
	drop_owned(workspace_owner_8)
	no_workspace := popover(dead, []arc.Arc[GroupIdentity]{}, arc.new(FocusHandle{}), &host) or { panic(err) }
	run_load(&host)
	assert state.queries == 1 && no_workspace.get().picker.get().delegate.match_count() == 0
	living := sample_workspace(none)
	expired_pop := popover(living.downgrade(), []arc.Arc[GroupIdentity]{}, arc.new(FocusHandle{}), &host) or { panic(err) }
	group := arc.new(GroupIdentity(TestGroup{ id: 6 }))
	weak := group.downgrade()
	state.recent << RecentWorkspace{ workspace_id: 6, group_key: group, location: local_location() }
	state.db_error = false
	drop_owned(expired_pop)
	run_load(&host)
	assert state.queries == 2 && state.updates == 1 && weak.upgrade() == none
}

fn test_popover_subscription_cleanup_and_render_retains_picker() {
	host := new_host()
	workspace_owner_9 := sample_workspace(none)
	pop := popover(workspace_owner_9.downgrade(), []arc.Arc[GroupIdentity]{}, arc.new(FocusHandle{}), &host) or { panic(err) }
	picker_weak := pop.get().picker.downgrade()
	mut rendered := pop.get().render()
	drop_owned(pop)
	assert host.state.get().cancelled.load() == 1
	assert !(host.state.get().listeners[0].invoke(&host) or { panic(err) })
	assert rendered.picker.get().focus.get().id == 2
	rendered.drop()
	assert picker_weak.upgrade() == none
}

fn test_missing_host_reports_explicit_unavailable_error() {
	host := MissingHost{}
	workspace_owner_10 := sample_workspace(none)
	group := arc.new(GroupIdentity(TestGroup{ id: 99 }))
	weak_group := group.downgrade()
	if _ := popover(workspace_owner_10.downgrade(), [group], arc.new(FocusHandle{}), &host) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
	assert weak_group.upgrade() == none
}
