module welcomepage

import sync.arc

fn named_project(paths []string) string {
	value := path_list(paths, .unix)
	result := project_name(&value)
	drop_owned(value)
	return result
}

fn test_project_names_preserve_sorted_paths_and_lossy_file_names() {
	assert named_project([]) == 'Untitled'
	assert named_project(['/home/user/my-project']) == 'my-project'
	assert named_project(['/home/user/zed', '/home/user/api']) == 'api, zed'
	assert named_project(['/']) == 'Untitled'
	assert named_project(['.', '..']) == 'Untitled'
}

fn test_section_table_ascii_heading_action_and_focus_ownership() {
	focus := arc.new(FocusToken{ id: 3 })
	sections := content()
	assert sections.len == 2 && sections[0].entries.len == 4 && sections[1].entries.len == 3
	header := new_section_header('Get é Started').render()
	assert header.title == 'GET é STARTED'
	action := Action{ kind: .open_settings }
	button := new_section_button('Settings', 'Settings', &action, 4, focus.clone())
	assert focus.strong_count() == 2
	view := button.render()
	assert view.id == 'onb-button-Settings-4' && view.tab_index == 4
	assert focus.strong_count() == 2
	mut runtime := Runtime{}
	view.click(mut runtime)
	assert runtime.dispatches[0].focus_id == 3 && runtime.dispatches[0].action.kind == .open_settings
}

fn database() arc.Arc[Database] { return arc.new(Database{ id: 1 }) }

fn workspace(filesystem &arc.Arc[FileSystem]) arc.Arc[Workspace] {
	return arc.new(Workspace{ id: 2, database_id: i64(9), filesystem: filesystem.clone() })
}

fn page(workspace &arc.Arc[Workspace], fallback bool, database &arc.Arc[Database], mut runtime Runtime) WelcomePage {
	return new_page(workspace.downgrade(), fallback, arc.new(PageToken{ id: 10 }), arc.new(FocusToken{ id: 20 }), database.clone(), mut runtime)
}

fn agent_index(view &WelcomeView) int {
	if view.agent != none { return view.agent.tab_index }
	return -1
}

fn exit_index(view &WelcomeView) int {
	if view.onboarding != none { return view.onboarding.tab_index }
	return -1
}

fn recent_count(page &WelcomePage) int {
	if page.recent_workspaces != none { return page.recent_workspaces.len }
	return -1
}

fn test_render_recent_fallback_agent_and_onboarding_indices() {
	filesystem := arc.new(FileSystem{})
	workspace := workspace(&filesystem)
	db := database()
	mut runtime := Runtime{ ai_enabled: true }
	mut first := page(&workspace, false, &db, mut runtime)
	view := first.render(&runtime)
	assert view.welcome_label == 'Welcome to Zed' && agent_index(&view) == 7 && exit_index(&view) == 8
	assert view.first_section.buttons.len == 4 && view.second_section.header.title == 'CONFIGURE'
	before_extra := first.focus.strong_count()
	first.recent_workspaces = [RecentWorkspace{ paths: path_list(['/real'], .unix), identity_paths: path_list(['/display'], .unix) }]
	extra := first.render(&runtime)
	assert !extra.showing_recent_projects && extra.second_section.header.title == 'CONFIGURE'
	drop_owned(extra)
	assert first.focus.strong_count() == before_extra

	assert runtime.recent_tasks.len == 0
	mut returning := page(&workspace, true, &db, mut runtime)
	mut entries := []RecentWorkspace{}
	for i in 0 .. 6 {
		entries << RecentWorkspace{ paths: path_list(['/actual/path'], .unix), identity_paths: path_list(['/project/' + i.str()], .unix) }
	}
	returning.recent_workspaces = entries
	recent := returning.render(&runtime)
	assert recent.welcome_label == 'Welcome back to Zed' && recent.showing_recent_projects
	assert recent.second_section.buttons.len == 5 && recent.second_section.buttons[4].tab_index == 8
	assert agent_index(&recent) == -1 && exit_index(&recent) == -1
	card := first.render_agent_card(7)
	card.click(mut runtime)
	assert runtime.dispatches[0].action.kind == .toggle_sidebar
	assert runtime.dispatches[1].action.kind == .toggle_agent
	assert view.dispatch(.select_next, 0, mut first, mut runtime)
	assert view.dispatch(.select_previous, 0, mut first, mut runtime)
	assert runtime.focus_next == 1 && runtime.focus_previous == 1
	assert first.owner.strong_count() == 1
	observer := first.owner.downgrade()
	assert notify_focus(&observer, &first, mut runtime)
	assert first.owner.strong_count() == 1
	expired := expired_welcome_view(&workspace, &db, mut runtime)
	assert expired.owner.upgrade() == none
	assert !expired.dispatch(.select_next, 0, mut first, mut runtime)
}

fn expired_welcome_view(workspace &arc.Arc[Workspace], db &arc.Arc[Database], mut runtime Runtime) WelcomeView {
	target := page(workspace, false, db, mut runtime)
	view := target.render(&runtime)
	drop_owned(target)
	return view
}

fn recent_success(_ u64, _ &FileSystem) ![]RecentWorkspace {
	return [RecentWorkspace{ paths: path_list(['/open'], .unix), identity_paths: path_list(['/display'], .unix) }]
}

fn recent_failure(_ u64, _ &FileSystem) ![]RecentWorkspace { return error('database failed') }

fn test_recent_load_owned_task_success_and_error() {
	filesystem := arc.new(FileSystem{ id: 4 })
	workspace := workspace(&filesystem)
	db := arc.new(Database{ id: 1, recent: recent_success })
	mut runtime := Runtime{}
	mut target := page(&workspace, true, &db, mut runtime)
	assert recent_count(&target) == -1
	assert filesystem.strong_count() == 3 && db.strong_count() == 2
	task := runtime.recent_tasks.pop_left()
	assert task.run(mut target, mut runtime)
	assert recent_count(&target) == 1 && runtime.notifications == 1
	assert filesystem.strong_count() == 2 && db.strong_count() == 1
	bad_db := arc.new(Database{ id: 2, recent: recent_failure })
	mut second := page(&workspace, true, &bad_db, mut runtime)
	bad_task := runtime.recent_tasks.pop_left()
	assert bad_task.run(mut second, mut runtime)
	assert recent_count(&second) == 0 && runtime.logs == ['database failed']
	assert workspace.strong_count() == 1
}

fn test_recent_open_uses_real_paths_and_remote_picker() {
	filesystem := arc.new(FileSystem{})
	workspace := workspace(&filesystem)
	db := database()
	mut runtime := Runtime{ default_open_behavior: .new_window }
	mut target := page(&workspace, false, &db, mut runtime)
	target.recent_workspaces = [
		RecentWorkspace{ paths: path_list(['/actual'], .unix), identity_paths: path_list(['/identity'], .unix) },
		RecentWorkspace{ location: .remote, paths: path_list(['/remote'], .unix), identity_paths: path_list(['/remote-identity'], .unix) },
	]
	target.open_recent_project(OpenRecentProject{ index: 0 }, mut runtime)
	assert runtime.open_requests[0].mode == .new_window
	assert runtime.open_requests[0].paths[0].raw == '/actual'
	target.open_recent_project(OpenRecentProject{ index: 1 }, mut runtime)
	assert runtime.dispatches.last().action.kind == .open_recent && runtime.dispatches.last().window
	target.open_recent_project(OpenRecentProject{ index: 99 }, mut runtime)
	assert runtime.open_requests.len == 1 && runtime.dispatches.len == 1
	assert workspace.strong_count() == 1
}

fn save_seen(_ u64, statement &string, item_id u64, workspace_id i64, is_open bool) ! {
	assert *statement == save_welcome_page_sql && item_id == 7 && workspace_id == 9 && is_open
	return error('save called')
}

fn query_true(_ u64, statement &string, item_id u64, workspace_id i64) !bool {
	assert *statement == get_welcome_page_sql && workspace_id == 9
	return item_id == 7
}

fn cleanup_seen(_ u64, alive &[]u64, workspace_id i64, table &string) ! {
	assert *alive == [u64(7), 8] && workspace_id == 9 && *table == 'welcome_pages'
	return error('cleanup called')
}

struct Recorder {
mut:
	events []ItemEvent
}

fn (mut recorder Recorder) emit(event ItemEvent) { recorder.events << event }

fn test_persistence_sql_lifetimes_and_item_events() {
	filesystem := arc.new(FileSystem{})
	workspace := workspace(&filesystem)
	db := arc.new(Database{ id: 1, execute: save_seen, query_bool: query_true, delete_unloaded: cleanup_seen })
	project := arc.new(Project{})
	mut runtime := Runtime{}
	mut target := deserialize(project.clone(), workspace.downgrade(), 9, 7, db.clone(), arc.new(PageToken{ id: 10 }), arc.new(FocusToken{ id: 20 }), mut runtime) or { panic(err) }
	assert project.strong_count() == 1 && db.strong_count() == 1
	assert !target.fallback_to_recent_projects && serialized_item_kind() == 'WelcomePage'
	assert target.tab_content_text() == 'Welcome' && !target.show_toolbar()
	without_database_id := arc.new(Workspace{ id: 99, filesystem: filesystem.clone() })
	assert target.serialize(without_database_id.get(), 7, false, db.clone()) == none
	assert db.strong_count() == 1

	save := target.serialize(workspace.get(), 7, true, db.clone()) or { panic('missing save task') }
	assert db.strong_count() == 2
	save.run() or { assert err.msg() == 'save called' }
	assert db.strong_count() == 1
	clean := cleanup(9, [u64(7), 8], db.clone())
	clean.run() or { assert err.msg() == 'cleanup called' }
	assert db.strong_count() == 1
	if _ := deserialize(project.clone(), workspace.downgrade(), 9, 8, db.clone(), arc.new(PageToken{ id: 11 }), arc.new(FocusToken{ id: 21 }), mut runtime) {
		assert false
	}
	assert project.strong_count() == 1 && db.strong_count() == 1
	mut recorder := Recorder{}
	event := ItemEvent{ kind: .native, native_tag: 55 }
	to_item_events(event, mut recorder)
	assert recorder.events == [event]
	assert !target.should_serialize(event) && target.should_serialize(ItemEvent{ kind: .update_tab })
}

fn test_transparent_recent_action_json() {
	for index in [u64(0), 1, 18446744073709551615] {
		action := OpenRecentProject{ index: index }
		text := action.to_json()
		assert open_recent_project_from_json(&text) or { panic(err) } == action
	}
	for text in ['-1', '1.0', '01', '+1', '{"index":1}', '18446744073709551616'] {
		if _ := open_recent_project_from_json(&text) {
			assert false
		}
	}
}
