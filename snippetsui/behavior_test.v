// vtest vflags: -ownership
module snippetsui

import sync.arc

struct TestHost {
mut:
	entries []DirectoryEntry
	read_failure bool
	create_failure bool
	open_modal bool = true
	observing bool
	actions []Action
	created []string
	system_open []string
	file_open []string
	workspace_open []u64
	dismissed []u64
	notified []u64
	errors []string
}
fn (mut host TestHost) observe_workspaces() ! { host.observing = true }
fn (mut host TestHost) register_action(_ u64, action Action) ! { host.actions << action }
fn (mut host TestHost) toggle_modal(_ u64) !bool { return host.open_modal }
fn (mut host TestHost) read_dir(_ &string) ![]DirectoryEntry {
	if host.read_failure { return error('read failure') }
	return host.entries.clone()
}
fn (mut host TestHost) create_dir_all(path &string) ! {
	if host.create_failure { return error('create failure') }
	host.created << path.clone()
}
fn (mut host TestHost) open_with_system(path &string) ! { host.system_open << path.clone() }
fn (mut host TestHost) open_file(workspace u64, path &string, visible_none bool) ! {
	assert visible_none
	host.file_open << path.clone()
	host.workspace_open << workspace
}
fn (mut host TestHost) notify_error(_ u64, message string) { host.errors << message }
fn (mut host TestHost) log_error(message string) { host.errors << message }
fn (mut host TestHost) dismiss(selector u64) { host.dismissed << selector }
fn (mut host TestHost) notify_picker(selector u64) { host.notified << selector }
struct TestMatcher {}
fn (_ &TestMatcher) match_strings(candidates &[]Candidate, query &string, case_sensitive bool, smart_case bool, max_results int) ![]StringMatch {
	assert !case_sensitive && smart_case && max_results == 100
	if *query == 'error' { return error('fuzzy unavailable') }
	mut result := []StringMatch{}
	for candidate in candidates {
		if candidate.text.to_lower().contains(query.to_lower()) {
			result << StringMatch{candidate_id: candidate.id, text: candidate.text.clone(), positions: [0], score: 1}
		}
	}
	return result
}
fn registry() arc.Arc[LanguageRegistry] {
	return arc.new(LanguageRegistry{languages: [Language{name: 'Rust', path_suffixes: ['rs']}, Language{name: 'Plain Text', path_suffixes: ['txt']}, Language{name: 'C/C++', path_suffixes: ['cc']}]})
}
fn test_scope_conversion_registration_and_folder_error() {
	assert scope_file_name(ScopeName{value: 'global'.to_owned()}).with_extension() == 'snippets.json'
	assert scope_name(ScopeFileName{value: 'snippets'.to_owned()}).value == 'global'
	assert scope_file_name(ScopeName{value: 'rust'.to_owned()}).with_extension() == 'rust.json'
	plain := 'Plain Text'
	pathlike := 'C/C++'
	assert snippet_scope_id(&plain) == 'plaintext' && snippet_scope_id(&pathlike) == 'cc++'
	mut host := TestHost{create_failure: true}
	init(mut host) or { panic(err) }
	workspace := WorkspaceIdentity{id: 7}
	register(&workspace, mut host) or { panic(err) }
	directory := '/snippets'
	open_folder(&workspace, &directory, mut host) or { panic(err) }
	assert host.observing && host.actions == [Action.configure_snippets, .open_folder]
	assert host.errors == ['create failure'] && host.system_open == ['/snippets']
}
fn test_discovery_empty_matches_icons_and_selection_clamp() {
	workspace := arc.new(WorkspaceIdentity{id: 7})
	mut host := TestHost{entries: [DirectoryEntry{name: 'snippets.json'}, DirectoryEntry{name: 'rust.json'}, DirectoryEntry{name: 'plaintext.json'}, DirectoryEntry{name: 'ignored.JSON'}, DirectoryEntry{name: '.json'}, DirectoryEntry{name: 'bad.json', valid_utf8: false}, DirectoryEntry{error_message: 'entry failed'}]}
	mut selector := new_selector(registry(), workspace.downgrade(), '/snippets'.to_owned(), 10, 20, mut host)
	assert selector.focus_handle() == 20
	view := selector.render()
	assert view.vertical && view.picker.get().id == 10
	matcher := FuzzyMatcher(TestMatcher{})
	task := selector.delegate.update_matches('')
	matches := task.run(&matcher) or { panic(err) }
	selector.delegate.set_selected_index(99)
	selector.delegate.accept_matches(matches, mut host)
	assert selector.delegate.match_count() == 4 && selector.delegate.selected_index() == 3
	icons := IconCatalog{by_path: {'rs': 'rust.svg'}, default_icon: 'default.svg', tool_web_icon: 'web.svg'}
	global := selector.delegate.render_match(0, true, true, &icons) or { panic('global') }
	assert global.file_label == ?string('snippets.json') && global.icon == ?string('web.svg')
	rust := selector.delegate.render_match(1, false, true, &icons) or { panic('rust') }
	assert rust.file_label == ?string('rust.json') && rust.icon == ?string('rust.svg')
	plain := selector.delegate.render_match(2, false, false, &icons) or { panic('plain') }
	assert plain.file_label == ?string('plaintext.json') && plain.icon == none
	assert selector.delegate.render_match(99, false, true, &icons) == none
	assert host.errors == ['entry failed'] && host.notified == [u64(10)]
	assert selector.delegate.placeholder_text() == 'Select snippet scope...'
}
fn test_owned_match_task_confirm_and_weak_workspace() {
	workspace := arc.new(WorkspaceIdentity{id: 42})
	mut host := TestHost{}
	mut selector := new_selector(registry(), workspace.downgrade(), '/snippets/'.to_owned(), 5, 6, mut host)
	matcher := FuzzyMatcher(TestMatcher{})
	task := selector.delegate.update_matches('ru'.to_owned())
	matches := task.run(&matcher) or { panic(err) }
	selector.delegate.accept_matches(matches, mut host)
	assert selector.delegate.match_count() == 1
	open := selector.delegate.confirm(mut host) or { panic('open request') }
	assert host.dismissed == [u64(5)] && host.file_open.len == 0
	assert workspace.strong_count() == 2
	open.run(mut host) or { panic(err) }
	assert host.file_open == ['/snippets/rust.json'] && host.workspace_open == [u64(42)]
	assert workspace.strong_count() == 1
	selector.delegate.set_selected_index(7)
	assert selector.delegate.confirm(mut host) == none
	assert host.dismissed.len == 2
}
fn test_modal_toggle_and_error_propagation() {
	workspace := arc.new(WorkspaceIdentity{id: 9})
	mut host := TestHost{open_modal: false}
	closed := configure_snippets(&workspace, registry(), '/snippets', 1, 2, mut host) or { panic(err) }
	assert closed.selector.len == 0
	host.open_modal = true
	host.read_failure = true
	mut selector := new_selector(registry(), workspace.downgrade(), '/snippets', 1, 2, mut host)
	assert host.errors == ['read failure']
	matcher := FuzzyMatcher(TestMatcher{})
	failed := selector.delegate.update_matches('error')
	failed.run(&matcher) or { assert err.msg() == 'fuzzy unavailable' }
	selector.delegate.accept_matches([]StringMatch{}, mut host)
	assert selector.delegate.selected_index() == 0
	assert selector.delegate.confirm(mut host) == none
}
