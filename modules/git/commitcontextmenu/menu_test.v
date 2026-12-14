// vtest vflags: -ownership
module commitcontextmenu

struct FakeHost {
mut:
	repo_alive bool = true
	workspace_alive bool = true
	has_inventory bool = true
	tasks []ResolvedTask
	variables map[string]string
	clipboard string
	events []string
	last_tag string
}

fn (host &FakeHost) display_short(sha &string) string { return (*sha)[..7] }
fn (host &FakeHost) upgrade_repository(entity WeakEntity) ?RepositorySnapshot {
	if !host.repo_alive { return none }
	return RepositorySnapshot{work_directory_abs_path: '/work/project', file_name_utf8: 'project'}
}
fn (host &FakeHost) upgrade_workspace(entity WeakEntity) bool { return host.workspace_alive }
fn (host &FakeHost) task_inventory(entity WeakEntity) ?u64 { return if host.has_inventory { ?u64(17) } else { ?u64(none) } }
fn (mut host FakeHost) resolve_global_tasks_with_tag(id u64, tag &string, context &TaskContext) ![]ResolvedTask {
	assert id == 17
	host.last_tag = tag.clone()
	host.variables = context.task_variables.clone()
	return host.tasks.clone()
}
fn (mut host FakeHost) open_commit_view(sha string, repository WeakEntity, workspace WeakEntity) ! { host.events << 'diff:${sha}' }
fn (mut host FakeHost) write_to_clipboard(text string) ! { host.clipboard = text }
fn (mut host FakeHost) create_tag_at_commit(sha &string, option bool, repository WeakEntity, workspace WeakEntity) ! {
	assert !option; host.events << 'tag:${*sha}'
}
fn (mut host FakeHost) open_at_commit(sha string) ! { host.events << 'graph:${sha}' }
fn (mut host FakeHost) docs_url(slug &string) !string { return 'https://example.test/docs/' + *slug }
fn (mut host FakeHost) open_url(url &string) ! { host.events << url.clone() }
fn (mut host FakeHost) schedule_resolved_task(workspace WeakEntity, task ResolvedTask, option bool) ! {
	assert !option; host.events << 'task:${task.payload}'
}
fn (mut host FakeHost) log_error(message &string) { host.events << 'error:${*message}' }

fn make_menu(tags []string, mut host FakeHost) !Ui2Menu {
	return commit_context_menu(CommitContextMenuData{sha: 'abcdef123456789', tag_names: tags},
		.git_panel, none, 5, WeakEntity{1, 1}, WeakEntity{2, 1}, mut host)!
}

fn test_tags_disabled_single_and_submenu() {
	mut host := FakeHost{}
	empty := make_menu([]string{}, mut host)!
	assert empty.header == 'Commit abcdef1'
	assert empty.entries[2].disabled
	empty.activate(2, none, mut host)!
	assert host.clipboard == ''
	one := make_menu(['v1'], mut host)!
	assert one.entries[2].label == 'Copy Tag: v1'
	one.activate(2, none, mut host)!
	assert host.clipboard == 'v1'
	many := make_menu(['v1', 'v2'], mut host)!
	assert many.entries[2].kind == .submenu && many.entries[2].submenu_width_rems == 10
	many.activate(2, 1, mut host)!
	assert host.clipboard == 'v2'
	many.activate(1, none, mut host)!
	assert host.clipboard == 'abcdef123456789'
}

fn test_ref_context_tasks_and_weak_callbacks() {
	mut host := FakeHost{tasks: [ResolvedTask{'user', 'Inspect', 'payload'}]}
	menu := commit_context_menu(CommitContextMenuData{sha: 'abcdef123456789', tag_names: ['hidden']},
		.git_graph, 'main', 5, WeakEntity{1, 1}, WeakEntity{2, 1}, mut host)!
	assert menu.header == 'Ref main'
	assert menu.entries[2].label == 'Copy Ref Name'
	assert host.last_tag == 'git-command'
	assert host.variables['ZED_GIT_SHA_SHORT'] == 'abcdef1'
	assert host.variables['ZED_GIT_REF'] == 'main'
	assert host.variables['ZED_GIT_REPOSITORY_NAME'] == 'project'
	menu.activate(2, none, mut host)!
	assert host.clipboard == 'main'
	menu.activate(menu.entries.len - 1, none, mut host)!
	assert host.events == ['task:payload']
	host.repo_alive = false
	menu.activate(3, none, mut host)!
	assert host.events.len == 1
	host.workspace_alive = false
	menu.activate(menu.entries.len - 1, none, mut host)!
	assert host.events.len == 1
}

fn test_missing_context_shows_docs_and_panel_graph_action() {
	mut host := FakeHost{repo_alive: false}
	menu := make_menu([]string{}, mut host)!
	assert menu.entries.last().label == 'Learn More'
	assert menu.entries.last().icon_position == 'End'
	menu.activate(menu.entries.len - 1, none, mut host)!
	assert host.events[0].ends_with('/tasks#custom-git-commands')
	menu.activate(4, none, mut host)!
	assert host.events[1] == 'graph:abcdef123456789'
}
