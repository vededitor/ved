// vtest vflags: -ownership -enable-globals
module titlebar

import sync.arc

struct Fixture {
mut:
	entities        []arc.Arc[titlebar.Resource]
	project         ProjectSnapshot
	settings        Settings
	users           UserSnapshot
	rendered        []Element
	jobs            []NativeJob
	sign_ins        []SignInJob
	calls           []string
	releases        map[u64]int
	next_id         u64
	platform        Platform
	status          ClientStatus
	update          UpdateStatus
	creation        CreationSnapshot
	multi           MultiWorkspaceSnapshot
	delta           bool
	has_diagnostics bool
	show_menus      bool
	expanded        bool
	accessible      bool
	disabled_ai     bool
	layout          WindowLayout
}

__global (
	fixture Fixture
)

fn mock_release(id u64) { fixture.releases[id] = (fixture.releases[id] or { 0 }) + 1 }

fn mock_resource() Resource {
	fixture.next_id++
	return Resource{ id: fixture.next_id, release: mock_release }
}

fn mock_new() arc.Arc[titlebar.Resource] { return arc.new(mock_resource()) }

fn mock_ref(index int) arc.Arc[titlebar.Resource] { return fixture.entities[index].clone() }

fn mock_reset() {
	fixture.jobs = []NativeJob{}
	fixture.sign_ins = []SignInJob{}
	fixture.rendered = []Element{}
	fixture.project = ProjectSnapshot{}
	fixture.entities = []arc.Arc[titlebar.Resource]{}
	fixture.releases = map[u64]int{}
	fixture.next_id = 100
	for _ in 0 .. 16 { fixture.entities << mock_new() }
	fixture.calls = []string{}
	fixture.users = UserSnapshot{}
	fixture.settings = Settings{ show_branch_name: true, show_project_items: true, show_worktree_name: true, show_branch_status_icon: true, show_sign_in: true, show_user_menu: true, show_user_picture: true }
	fixture.platform = .linux
	fixture.status = .signed_out
	fixture.update = .idle
	fixture.creation = CreationSnapshot{}
	fixture.multi = MultiWorkspaceSnapshot{}
	fixture.delta = false
	fixture.has_diagnostics = true
	fixture.show_menus = false
	fixture.expanded = false
	fixture.accessible = false
	fixture.disabled_ai = false
	fixture.layout = .editor
}

fn mock_platform() Platform { return fixture.platform }

fn mock_false() bool { return false }

fn mock_true() bool { return true }

fn mock_new_platform(_ &string, multi &[]arc.Weak[titlebar.Resource]) arc.Arc[titlebar.Resource] {
	assert multi.len <= 1
	return mock_ref(14)
}

fn mock_window_menu(_ &Window) arc.Arc[titlebar.Resource] { return mock_ref(15) }

fn mock_data(_ &Resource) WorkspaceData {
	return WorkspaceData{ project: mock_ref(1), user_store: mock_ref(2), client: mock_ref(3), git_store: mock_ref(4) }
}

fn mock_call() arc.Arc[titlebar.Resource] { return mock_ref(5) }

fn mock_trusted() ?arc.Arc[titlebar.Resource] { return none }

fn mock_update_entity() arc.Arc[titlebar.Resource] { return mock_ref(13) }

fn mock_diagnostics() ?arc.Arc[titlebar.Resource] {
	if fixture.has_diagnostics { return mock_ref(12) }
	return none
}

fn mock_observe(kind ObserveKind, _ &Resource, _ &Window) Resource {
	fixture.calls << 'observe:${kind}'
	return mock_resource()
}

fn mock_notify() { fixture.calls << 'notify' }

fn mock_simulation(_ &Resource) { fixture.calls << 'simulate' }

fn mock_menu_action(_ &Resource, kind ActionKind, _ &string, _ &Window) {
	fixture.calls << 'menu:${kind}'
}

fn mock_project(_ &Resource) ProjectSnapshot { return fixture.project.clone() }

fn mock_repo(value &Resource) Repository {
	for r in fixture.project.repositories { if r.entity.get().id == value.id { return r.clone() } }
	panic('missing repository')
}

fn mock_tree(value &Resource) Worktree {
	for w in fixture.project.worktrees { if w.entity.get().id == value.id { return w.clone() } }
	panic('missing worktree')
}

fn mock_starts(path &string, root &string) bool {
	return *path == *root || path.starts_with(*root + '/')
}

fn mock_path_starts(path &string, root &string, _ PathStyle) bool { return mock_starts(path, root) }

fn mock_name(path &string, _ PathStyle) OptionalText {
	if path.len == 0 { return OptionalText{} }
	return some_text(path.all_after_last('/'))
}

fn mock_stem(path &string, style PathStyle) OptionalText {
	name := mock_name(path, style)
	return some_text(name.text.all_before_last('.'))
}

fn mock_extension(path &string, _ PathStyle) OptionalText {
	if !path.contains('.') { return OptionalText{} }
	return some_text(path.all_after_last('.'))
}

fn mock_strip(path &string, root &string, _ PathStyle) OptionalText {
	if *path == *root { return some_text('') }
	prefix := *root + '/'
	if path.starts_with(prefix) { return some_text(path[prefix.len..]) }
	return OptionalText{}
}

fn mock_separator(_ PathStyle) string { return '/' }

fn mock_identity(path &string, _ PathStyle) string { return path.clone() }

fn mock_linked(_ &Repository, _ PathStyle) OptionalText { return OptionalText{} }

fn mock_delta(_ &WorktreePaths, _ &string) ?DeltaClone {
	if fixture.delta { return DeltaClone{ entity: mock_ref(9) } }
	return none
}

fn mock_delta_name(_ &DeltaClone, _ &string, _ PathStyle) OptionalText {
	return some_text('session-copy')
}

fn mock_truncate(text &string, count int) string {
	runes := text.runes()
	if runes.len <= count { return text.clone() }
	return runes[..count].string() + '…'
}

fn mock_settings() Settings { return fixture.settings }

fn mock_menus() bool { return fixture.show_menus }

fn mock_all_menus(_ &Resource) bool { return fixture.expanded }

fn mock_accessible() bool { return fixture.accessible }

fn mock_multi(_ &Resource) ?arc.Weak[titlebar.Resource] { return fixture.entities[11].downgrade() }

fn mock_set_multi(_ &Resource, value arc.Weak[titlebar.Resource]) { drop_owned(value) }

fn mock_multi_snapshot(_ &Resource) MultiWorkspaceSnapshot { return fixture.multi.clone() }

fn mock_focus(_ &Resource) arc.Arc[titlebar.Resource] { return mock_ref(10) }

fn mock_new_focus() arc.Arc[titlebar.Resource] { return mock_ref(10) }

fn mock_creation(_ &Resource) CreationSnapshot { return fixture.creation.clone() }

fn mock_collab(_ &TitleBar, _ &Window) Element {
	return Element{ kind: .label, text: 'collaborators' }
}

fn mock_call_controls(_ &TitleBar, _ &Window) Element {
	return Element{ kind: .label, text: 'call-controls' }
}

fn mock_status(_ &Resource) ClientStatus { return fixture.status }

fn mock_users(_ &Resource) UserSnapshot { return fixture.users.clone() }

fn mock_cached(_ &Resource, id u64) ?User {
	if id == 1 { return User{ legacy_id: 7, username: 'Host' } }
	return none
}

fn mock_participant(_ &Resource, id u64) ?int {
	if id == 7 { return 4 }
	return none
}

fn mock_children(_ &Resource, _ int, children []Element) {
	fixture.rendered = take_elements(children)
}

fn take_elements(values []Element) []Element { return values }

fn mock_color(_ &Resource, _ &Window) Color { return .title_bar_background }

fn mock_height(_ &Window) f32 { return 34 }

fn mock_update_status() UpdateStatus { return fixture.update }

fn mock_show_update(_ &Resource) bool { return fixture.update == .updated }

fn mock_disable_ai() bool { return fixture.disabled_ai }

fn mock_layout() WindowLayout { return fixture.layout }

fn mock_dispatch(value ExternalAction, _ &Window) { fixture.calls << 'dispatch:${value}' }

fn mock_reload() { fixture.calls << 'reload' }

fn mock_check(_ &Window) { fixture.calls << 'check' }

fn mock_log(value &string) { fixture.calls << 'error:${*value}' }

fn mock_notify_error(_ &arc.Weak[titlebar.Resource], value &string) {
	fixture.calls << 'notify-error:${*value}'
}

fn mock_sign_in(_ &Resource, connect bool) ! {
	assert connect
	return error('denied')
}

fn mock_spawn_sign_in(job SignInJob, _ &Window) { fixture.sign_ins << job }

fn mock_spawn(job NativeJob) { fixture.jobs << job }

fn mock_set_org(_ &Resource, organization Organization) Resource {
	fixture.calls << 'org:${organization.id}'
	return mock_resource()
}

fn mock_await(_ &Resource) ! { return error('failed') }

fn mock_set_layout(layout WindowLayout, fs arc.Arc[titlebar.Resource]) Resource {
	fixture.calls << 'layout:${layout}'
	drop_owned(fs)
	return mock_resource()
}

fn mock_fs() arc.Arc[titlebar.Resource] { return mock_ref(5) }

fn mock_account() string { return 'https://zed.dev/account' }

fn mock_open(value &string) { fixture.calls << 'url:${*value}' }

fn mock_stop() { fixture.calls << 'stop' }

fn mock_security(_ &Resource, show bool, _ &Window) {
	assert show
	fixture.calls << 'security'
}

fn mock_follow(_ &Resource, peer u64, _ &Window) { fixture.calls << 'follow:${peer}' }

fn mock_host() Host {
	return Host{ platform: mock_platform, cross_platform_menu: mock_false, workspace_data: mock_data, new_application_menu: mock_window_menu, active_call: mock_call, trusted_worktrees: mock_trusted, new_update_version: mock_update_entity, new_platform_titlebar: mock_new_platform, new_popover_handle: mock_resource, diagnostics: mock_diagnostics, new_owner: mock_new, observe: mock_observe, notify: mock_notify, update_simulation: mock_simulation, application_menu_action: mock_menu_action, project_snapshot: mock_project, repository_snapshot: mock_repo, worktree_snapshot: mock_tree, native_starts_with: mock_starts, path_starts_with: mock_path_starts, path_file_name: mock_name, path_file_stem: mock_stem, path_extension: mock_extension, path_strip_prefix: mock_strip, path_separator: mock_separator, repo_identity_path: mock_identity, linked_short_name: mock_linked, delta_clone: mock_delta, delta_short_name: mock_delta_name, truncate_text: mock_truncate, settings: mock_settings, git_enabled: mock_true, show_menus: mock_menus, all_menus_shown: mock_all_menus, accessible_mode: mock_accessible, workspace_multi: mock_multi, platform_set_multi: mock_set_multi, multi_snapshot: mock_multi_snapshot, multi_enabled: mock_true, workspace_focus: mock_focus, new_focus: mock_new_focus, workspace_creation: mock_creation, render_collaborators: mock_collab, render_call_controls: mock_call_controls, client_status: mock_status, users: mock_users, cached_user: mock_cached, participant_index: mock_participant, platform_set_children: mock_children, platform_color: mock_color, platform_height: mock_height, tahoe_spacing: mock_false, auto_update_status: mock_update_status, show_update_in_menu: mock_show_update, disable_ai: mock_disable_ai, current_layout: mock_layout, dispatch_action: mock_dispatch, reload: mock_reload, check_update: mock_check, log_error: mock_log, notify_workspace_error: mock_notify_error, spawn_sign_in: mock_spawn_sign_in, sign_in: mock_sign_in, spawn_native: mock_spawn, set_organization: mock_set_org, await_unit: mock_await, global_fs: mock_fs, set_layout: mock_set_layout, account_url: mock_account, open_url: mock_open, stop_propagation: mock_stop, security_modal: mock_security, follow: mock_follow }
}

fn mock_bar(host &Host) TitleBar {
	return new_titlebar('test', &fixture.entities[0], []arc.Weak[titlebar.Resource]{}, &Window{}, host)
}

fn mock_repositories() {
	a := Repository{ entity: mock_ref(8), work_directory_abs_path: '/repo', common_dir_abs_path: '/source/project.git', path_os_len: 5, branch: some_text('main') }
	b := Repository{ entity: mock_ref(9), work_directory_abs_path: '/repo/deep', common_dir_abs_path: '/source/deep.git', path_os_len: 10, branch: some_text('feature'), linked: true }
	fixture.project = ProjectSnapshot{
		worktrees:         [
			Worktree{ entity: mock_ref(6), abs_path: '/other', root_name: 'Other' },
			Worktree{ entity: mock_ref(7), abs_path: '/repo/deep/src', root_name: 'src' },
		]
		repositories:      [a.clone(), b.clone()]
		active_repository: [a]
		worktree_paths:    WorktreePaths{ ordered_pairs: [PathPair{ source_path: '/canonical/Delta.git', folder_path: '/repo/deep/src' }] }
	}
}

fn test_repository_preference_longest_prefix_and_borrowed_delta_identity() {
	mock_reset()
	h := mock_host()
	mock_repositories()
	bar := mock_bar(&h)
	assert fixture.entities[1].strong_count() == 2
	active := bar.effective_active_worktree(&h) or { panic('missing active') }
	assert active.get().id == fixture.entities[7].get().id
	repo := bar.get_repository_for_worktree(active.get(), .posix, &h) or { panic('missing repo') }
	assert repo.get().id == fixture.entities[9].get().id
	identity := bar.project_identity(&h)
	assert identity.name.text == 'deep/src' && identity.linked_worktree_name.text == 'src'
	fixture.delta = true
	delta := delta_checkout_identity(&fixture.project.worktree_paths, &fixture.project.worktrees[1].abs_path, .posix, &h) or { panic('missing delta') }
	assert *delta.source_path == '/canonical/Delta.git' && delta.worktree_name == 'session-copy'
	with_delta := bar.project_identity(&h)
	assert with_delta.name.text == 'Delta/src' && with_delta.linked_worktree_name.text == 'session-copy'
	drop_owned(active)
	drop_owned(repo)
	drop_owned(identity)
	drop_owned(with_delta)
	assert fixture.entities[9].strong_count() == 2
	assert fixture.entities[7].strong_count() == 2
}

fn test_branch_status_detached_head_loading_and_captured_entity_release() {
	mock_reset()
	h := mock_host()
	mock_repositories()
	bar := mock_bar(&h)
	assert branch_status_icon(RepositoryStatus{ conflict: 1, index_modified: 2 }).icon == .warning
	assert branch_status_icon(RepositoryStatus{ worktree_modified: 1, untracked: 1 }).icon == .square_dot
	assert branch_status_icon(RepositoryStatus{ untracked: 1, index_deleted: 1 }).icon == .square_plus
	assert branch_status_icon(RepositoryStatus{ worktree_deleted: 1 }).icon == .square_minus
	fixture.project = ProjectSnapshot{ repositories: [Repository{ entity: mock_ref(9), head_sha: some_text('abcdef0123456') }] }
	fixture.creation = CreationSnapshot{ label: some_text('fresh'), is_switch: true }
	base_workspace := fixture.entities[0].strong_count()
	base_repo := fixture.entities[9].strong_count()
	rendered := bar.render_worktree_and_branch(mock_ref(9), OptionalText{}, &h) or { panic('missing branch') }
	assert rendered.children.len == 3 && rendered.children[0].children[0].text == 'Loading fresh…'
	assert rendered.children[2].children[0].text == 'Create Branch' && rendered.children[2].tooltip_meta == 'Detached HEAD: abcdef01'
	assert fixture.entities[0].strong_count() == base_workspace + 1
	assert fixture.entities[9].strong_count() == base_repo + 1
	drop_owned(rendered)
	assert fixture.entities[0].strong_count() == base_workspace
	assert fixture.entities[9].strong_count() == base_repo
}

fn test_user_menu_deferred_settings_organization_and_sign_in_jobs() {
	mock_reset()
	h := mock_host()
	bar := mock_bar(&h)
	w := Window{}
	fixture.users = UserSnapshot{
		current:              [User{ username: 'Ada', avatar_uri: 'avatar.png' }]
		current_organization: [Organization{ id: 'b', name: 'Team' }]
		organizations:        [
			Organization{ id: 'p', name: 'Personal', is_personal: true },
			Organization{ id: 'b', name: 'Team', plan: some_text('Business') },
		]
	}
	fixture.update = .updated
	render := bar.render_user_menu_button(&h)
	assert render.children[0].children[0].children[0].text == 'Team'
	fixture.layout = .custom
	menu := render.factories[0].open(&w, &h) or { panic('menu') }
	mut org_index := -1
	mut layout_index := -1
	for i, entry in menu.children {
		if entry.action.kind == .set_organization && entry.action.organization[0].id == 'b' {
			org_index = i
		}
		if entry.kind == .submenu { layout_index = i }
	}
	assert org_index >= 0 && layout_index >= 0
	assert menu.children[layout_index].children.len == 3 && menu.children[layout_index].children[2].disabled
	menu.children[org_index].action.execute(&w, &h)
	assert fixture.jobs.len == 1 && 'org:b' in fixture.calls
	fixture.jobs[0].finish(&h)
	assert 'notify-error:failed' in fixture.calls
	sign_in := bar.render_sign_in_button()
	base := fixture.entities[3].strong_count()
	sign_in.action.execute(&w, &h)
	assert fixture.entities[3].strong_count() == base + 1
	fixture.sign_ins[0].run(&h)
	assert 'notify-error:denied' in fixture.calls
	fixture.sign_ins = []SignInJob{}
	assert fixture.entities[3].strong_count() == base
	fixture.disabled_ai = true
	hidden := render.factories[0].open(&w, &h) or { panic('menu') }
	for entry in hidden.children {
		assert entry.kind != .submenu
	}
}

fn test_remote_states_host_follow_and_update_click_rechecks_status() {
	mock_reset()
	h := mock_host()
	bar := mock_bar(&h)
	w := Window{}
	fixture.project = ProjectSnapshot{ via_remote_server: true, remote: [RemoteConnection{ kind: .docker, display_name: 'dev' }], remote_state: .heartbeat_missed }
	remote := bar.render_project_host(&h) or { panic('missing remote') }
	assert remote.tooltip_title == 'Dev Container' && remote.tooltip_meta == 'Connection attempt to dev missed. Retrying...'
	assert remote.children[0].children[0].children[0].indicator_color == .warning
	fixture.project = ProjectSnapshot{ host: ProjectHost{ user_id: 1, peer_id: 42 } }
	user := bar.render_project_host(&h) or { panic('missing host') }
	assert user.player_color_index == 4
	user.action.execute(&w, &h)
	assert 'follow:42' in fixture.calls
	fixture.project = ProjectSnapshot{ restricted: true }
	restricted := bar.render_restricted_mode(&h) or { panic('missing restricted') }
	restricted.action.execute(&w, &h)
	assert 'security' in fixture.calls
	button := bar.render_connection_status(.upgrade_required, &h) or { panic('missing status') }
	assert button.text == 'Please update Zed to Collaborate'
	fixture.update = .updated
	button.action.execute(&w, &h)
	assert fixture.calls.last() == 'reload'
	fixture.update = .checking
	button.action.execute(&w, &h)
	assert fixture.calls.last() == 'check'
}

fn test_render_accessibility_menu_placement_and_diagnostic_subscription_replacement() {
	mock_reset()
	h := mock_host()
	mut bar := mock_bar(&h)
	w := Window{}
	diagnostic := bar.diagnostics_subscription[0].id
	fixture.has_diagnostics = false
	bar.active_call_changed(&h)
	assert bar.diagnostics_subscription.len == 0 && fixture.releases[diagnostic] == 1
	fixture.expanded = true
	first := bar.render(&w, &h)
	assert first.kind == .native && fixture.rendered[0].children.len == 1
	fixture.accessible = true
	second := bar.render(&w, &h)
	assert second.kind == .native && fixture.rendered[0].children.len == 2
	fixture.show_menus = true
	fixture.status = .connecting
	third := bar.render(&w, &h)
	assert third.kind == .vertical && third.children[1].style.height_px == 34
	right := &third.children[1].children[2]
	assert right.children[2].text == 'Signing in…' && right.children[2].animation.alpha_low == 0.4
	bar.on_registered_action(&RegisteredAction{ kind: .simulate_update }, &w, &h)
	assert 'simulate' in fixture.calls
	set_window_layout(.agent, &h)
	assert 'layout:agent' in fixture.calls
}
