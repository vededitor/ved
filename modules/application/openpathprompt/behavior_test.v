module openpathprompt

import sync.arc
import modules.foundation.utilpaths

__global (
	native_next     u64
	native_released [8192]int
	native_requests map[u64]FuzzyRequest
	native_wakers   map[u64]arc.Weak[Resource]
)

fn release_native(id u64) {
	native_released[id]++
	assert native_released[id] == 1
	native_requests.delete(id)
	native_wakers.delete(id)
}

fn native() arc.Arc[Resource] {
	native_next++
	return resource(native_next, release_native)
}

struct Fixture implements Drop {
mut:
	entries        []DirectoryItem
	list_ready     bool = true
	list_errors    []string
	fuzzy_ready    bool = true
	matches        []StringMatch
	replace_ready  bool
	answer         ?int
	lists          []u64
	fuzzies        []u64
	prompts        []u64
	observers      []u64
	events         []string
	results        []PromptResult
	path_results   []PathSelection
	project        ProjectInfo = ProjectInfo{ local: true, path_style: .unix }
	active         []utilpaths.Path
	roots          []arc.Arc[Resource]
	root_info      WorktreeInfo
	cwd_error      bool
	file_icons     bool = true
	modals         []Picker
	wakeups        []arc.Weak[Resource]
	close_existing bool
	initial_query  string = './'
}

fn fixture() Fixture {
	return Fixture{ root_info: WorktreeInfo{ absolute_path: utilpaths.path('/project', .unix), root_is_file: false, local: true } }
}

@[markused]
fn (mut host Fixture) drop() {
	host.modals = []Picker{}
	host.wakeups = []arc.Weak[Resource]{}
	host.roots = []arc.Arc[Resource]{}
	host.results = []PromptResult{}
	host.path_results = []PathSelection{}
}

fn (mut host Fixture) sort_mode() ?SortMode { return none }

fn (mut host Fixture) char_bag(text &string) []u8 { return text.bytes() }

fn (mut host Fixture) begin_list_directory(_ &Resource, path string) arc.Arc[Resource] {
	owner := native()
	host.lists << owner.get().id
	host.events << 'list:${path}'
	return owner
}

fn (mut host Fixture) poll_list_directory(_ &Resource) ListPoll {
	return ListPoll{
		ready:         host.list_ready
		paths:         if host.list_ready {
			host.entries.clone()
		} else {
			[]DirectoryItem{}
		}
		error_message: host.list_errors.clone()
	}
}

fn (mut host Fixture) background_executor() arc.Arc[Resource] { return native() }

fn (mut host Fixture) begin_fuzzy(request FuzzyRequest) arc.Arc[Resource] {
	assert !request.smart_case
	assert request.threads
	assert request.max_results == 100
	owner := native()
	native_requests[owner.get().id] = request
	host.fuzzies << owner.get().id
	return owner
}

fn (mut host Fixture) poll_fuzzy(_ &Resource) FuzzyPoll {
	return FuzzyPoll{
		ready:   host.fuzzy_ready
		matches: if host.fuzzy_ready {
			host.matches.clone()
		} else {
			[]StringMatch{}
		}
	}
}

fn (mut host Fixture) watch_operation(operation &Resource, picker arc.Weak[Resource]) {
	native_wakers[operation.id] = picker
}

fn (mut host Fixture) wake_picker(picker arc.Weak[Resource]) { host.wakeups << picker }

fn (mut host Fixture) begin_replace_prompt(level string, message string, detail string, buttons []string) arc.Arc[Resource] {
	assert level == 'critical'
	assert buttons == ['Replace', 'Cancel']
	assert detail.contains('overwrite')
	host.events << message
	owner := native()
	host.prompts << owner.get().id
	return owner
}

fn (mut host Fixture) poll_replace_prompt(_ &Resource) ReplacePoll {
	return ReplacePoll{ ready: host.replace_ready, answer: host.answer }
}

fn (mut host Fixture) send_paths(_ &Resource, result PathSelection) ! {
	host.path_results << result
}

fn (mut host Fixture) send_result(_ &Resource, result []PromptResult) ! {
	mut holder := PromptResults{ values: result }
	holder.values.reverse_in_place()
	for holder.values.len > 0 { host.results << holder.values.pop() }
	host.events << 'send-result'
}

fn (mut host Fixture) invoke_confirmation(_ &Resource, result []PromptResult) {
	mut holder := PromptResults{ values: result }
	holder.values.reverse_in_place()
	for holder.values.len > 0 { host.results << holder.values.pop() }
	host.events << 'custom-confirm'
}

fn (mut host Fixture) custom_footer(_ &Resource) []Element {
	return [Element{ kind: 'custom-footer' }]
}

fn (mut host Fixture) resolve_tilde(_ &Resource, path &string) string {
	return path.replace('~', '/remote-home')
}

fn (mut host Fixture) debug_path(path &utilpaths.Path) string { return '"${path.raw}"' }

fn (mut host Fixture) notify(_ u64) { host.events << 'notify' }

fn (mut host Fixture) emit_dismiss(_ u64) { host.events << 'dismiss' }

fn (mut host Fixture) observe_root(_ &Resource, picker arc.Weak[Resource]) arc.Arc[Resource] {
	owner := native()
	native_wakers[owner.get().id] = picker
	host.observers << owner.get().id
	return owner
}

fn (mut host Fixture) worktree_info(_ &Resource) WorktreeInfo {
	return WorktreeInfo{ absolute_path: utilpaths.clone_path(&host.root_info.absolute_path), root_is_file: host.root_info.root_is_file, local: host.root_info.local, completed_scan_id: host.root_info.completed_scan_id }
}

fn (mut host Fixture) project_info(_ &Resource) ProjectInfo { return host.project }

fn (mut host Fixture) active_file_absolute_path(_ &Resource) []utilpaths.Path {
	host.events << 'active-file'
	return host.active.clone()
}

fn (mut host Fixture) first_visible_root(_ &Resource) []arc.Arc[Resource] {
	return if host.roots.len > 0 { [host.roots[0].clone()] } else { []arc.Arc[Resource]{} }
}

fn (mut host Fixture) current_directory() !utilpaths.Path {
	host.events << 'cwd'
	if host.cwd_error { return error('cwd unavailable') }
	return utilpaths.path('/client/cwd', .unix)
}

fn (mut host Fixture) new_channel(paths_only bool) ChannelPair {
	host.events << 'channel:${paths_only}'
	return ChannelPair{ senders: [native()], receivers: [native()] }
}

fn (mut host Fixture) register_open(_ &Resource, handler OpenHandler) {
	host.events << 'register-open'
	_ = handler
}

fn (mut host Fixture) register_new(_ &Resource, handler NewHandler) {
	host.events << 'register-new'
	_ = handler
}

fn (mut host Fixture) default_query(_ &Resource) string {
	host.events << 'default-query'
	return host.initial_query.clone()
}

fn (mut host Fixture) new_picker_identity() arc.Arc[Resource] { return native() }

fn (mut host Fixture) toggle_modal(_ &Resource, request ModalRequest) {
	if host.close_existing { return }
	mut value := request
	host.modals << value.build(mut host)
}

fn (mut host Fixture) file_icons_enabled() bool { return host.file_icons }

fn (mut host Fixture) folder_icon(expanded bool, _ &string) ?string {
	assert !expanded
	return 'folder.svg'.to_owned()
}

fn (mut host Fixture) file_icon(_ &string) ?string { return 'file.svg'.to_owned() }

fn (mut host Fixture) dispatch_action(action string) { host.events << action }

fn lister() Lister { return Lister{ owner: native(), local: true, path_style: .unix } }

fn fixture_picker(creating bool, mode PromptMode, mut host Host) Picker {
	return Picker{ identity: native(), delegate: with_confirmation(Confirmation{ owner: native(), kind: .result }, lister(), creating, mode, utilpaths.path('/base', .unix), mut host) }
}

fn fixture_candidate(id int, text string, directory bool, mut host Host) CandidateInfo {
	return CandidateInfo{ path: make_candidate(id, text, mut host), is_dir: directory }
}

fn set_list(mut picker Picker, parent string, entries []CandidateInfo) {
	picker.delegate.directory_state = DirectoryState{ kind: .list, parent_path: parent, entries: arc.new(EntrySet{ entries: entries }) }
}

fn set_input(mut picker Picker, text string, exists bool, directory bool, mut host Host) {
	entry := fixture_candidate(0, text.clone(), directory, mut host)
	picker.delegate.directory_state = DirectoryState{ kind: .create, parent_path: '/base/', entries: arc.new(EntrySet{ entries: [entry] }), user_input: [UserInput{ file: make_candidate(1, text, mut host), exists: exists, is_dir: directory }] }
	picker.delegate.string_matches = [StringMatch{ candidate_id: 0, string: picker.delegate.directory_state.user_input[0].file.string.clone() }]
}

fn test_relative_paths_unix_windows_remote_home_and_verbatim() {
	unix := utilpaths.path('/root/subdir', .unix)
	for row in [['./', '/root/subdir/'], ['./foo', '/root/subdir/foo'], ['../', '/root/'],
		['..//nested/', '/root/nested/'], ['.', '/root/subdir'], ['..', '/root'],
		['.\\nested/', '.\\nested/']] {
		assert resolve_relative_path(&row[0], &unix, .unix) == row[1]
	}
	windows := utilpaths.path('C:\\root\\subdir', .windows)
	for row in [['./', 'C:\\root\\subdir\\'], ['.\\foo', 'C:\\root\\subdir\\foo'],
		['..\\/nested\\', 'C:\\root\\nested\\'], ['..', 'C:\\root'], ['C:\\other', 'C:\\other']] {
		assert resolve_relative_path(&row[0], &windows, .windows) == row[1]
	}
	home := utilpaths.path('~', .unix)
	query := '../sub/'.to_owned()
	assert resolve_relative_path(&query, &home, .unix) == '~/../sub/'
	verbatim := utilpaths.path('\\\\?\\C:\\root\\subdir', .windows)
	nested := '.\\nested\\'.to_owned()
	assert resolve_relative_path(&nested, &verbatim, .windows) == '\\\\?\\C:\\root\\subdir\\nested\\'
}

fn test_query_split_and_parent_navigation() {
	assert get_dir_and_suffix('/tmp/file'.to_owned(), .unix).directory == '/tmp/'
	assert get_dir_and_suffix('tmp'.to_owned(), .unix).directory == 'tmp/'
	assert get_dir_and_suffix(''.to_owned(), .unix).directory == '/'
	assert get_dir_and_suffix('C:\\root\\file'.to_owned(), .windows).suffix == 'file'
	assert get_dir_and_suffix(''.to_owned(), .windows).directory == 'C:\\'
	assert get_dir_and_suffix('./'.to_owned(), .windows).directory == './'
	base := utilpaths.path('/root/sub', .unix)
	parent := '../nested/'.to_owned()
	assert parent_directory_query(&parent, &base, .unix) == '/root/'
}

fn test_root_resolution_and_remote_client_boundaries() {
	mut host := fixture()
	workspace := native()
	local := lister()
	host.project = ProjectInfo{ local: false, path_style: .windows }
	host.active = [utilpaths.path('C:\\remote\\file', .windows)]
	client := relative_to(workspace.get(), &local, false, mut host)
	assert client.directories[0].raw == '/client/cwd'
	assert host.events == ['cwd']
	remote := Lister{ owner: native(), path_style: .unix }
	host.project = ProjectInfo{ local: false, path_style: .unix }
	host.active = []utilpaths.Path{}
	home := relative_to(workspace.get(), &remote, false, mut host)
	assert home.directories[0].raw == '~'
	host.roots = [native()]
	host.root_info = WorktreeInfo{ absolute_path: utilpaths.path('/remote/new-file', .unix), local: false }
	unresolved := relative_to(workspace.get(), &remote, true, mut host)
	assert unresolved.directories[0].raw == '/remote/new-file'
	assert unresolved.unresolved_root.len == 1
	known := WorktreeInfo{ absolute_path: utilpaths.path('/remote/new-file', .unix), local: false, completed_scan_id: 1 }
	assert (root_directory(&known, .unix) or { panic('known') }).raw == '/remote'
	host.active = [utilpaths.path('/active/file.rs', .unix)]
	active := relative_to(workspace.get(), &remote, false, mut host)
	assert active.directories[0].raw == '/active'
}

fn test_listing_pending_filter_cache_and_current_directory() {
	mut host := fixture()
	host.list_ready = false
	host.entries = [DirectoryItem{ path: utilpaths.path('z.txt', .unix) },
		DirectoryItem{ path: utilpaths.path('.hidden', .unix) },
		DirectoryItem{ is_dir: true, path: utilpaths.path('folder', .unix) }]
	mut view := fixture_picker(false, .select_path, mut host)
	view.set_query('./'.to_owned(), mut host)
	op := host.lists[0]
	view.poll_tasks(mut host)
	assert view.delegate.match_count() == 0
	assert native_released[op] == 0
	host.list_ready = true
	view.poll_tasks(mut host)
	assert native_released[op] == 1
	assert view.update_tasks.len == 0
	assert view.delegate.match_count() == 3
	assert view.delegate.string_matches[0].string == './'
	assert view.delegate.string_matches[1].string == 'folder'
	assert view.delegate.separators_after_indices() == [0]
	view.set_query('./'.to_owned(), mut host)
	assert host.lists.len == 1
	assert host.wakeups.len == 2
	view.poll_tasks(mut host)
	assert view.delegate.string_matches[0].string == './'
	assert view.delegate.selected_index() == 0
	view.delegate.set_selected_index(1, view.identity.get().id, mut host)
	assert view.delegate.select_child() or { '' } == './folder/'
}

fn test_fuzzy_prefix_order_owns_async_captures_and_cancel() {
	mut host := fixture()
	host.entries = [DirectoryItem{ path: utilpaths.path('alpha', .unix) },
		DirectoryItem{ path: utilpaths.path('alphabet', .unix) },
		DirectoryItem{ path: utilpaths.path('xalpha', .unix) }]
	host.fuzzy_ready = false
	mut view := fixture_picker(false, .select_path, mut host)
	view.set_query('./al'.to_owned(), mut host)
	view.poll_tasks(mut host)
	assert host.fuzzies.len == 1
	operation := host.fuzzies[0]
	executor_id := native_requests[operation].executor.get().id
	assert native_requests[operation].entries.strong_count() == 2
	assert native_requests[operation].candidate_indices == [0, 1, 2]
	assert native_released[executor_id] == 0
	host.matches = [StringMatch{ candidate_id: 2, string: 'xalpha' },
		StringMatch{ candidate_id: 1, string: 'alphabet' },
		StringMatch{ candidate_id: 0, string: 'alpha' }]
	host.fuzzy_ready = true
	view.poll_tasks(mut host)
	assert view.delegate.string_matches[0].string == 'alpha'
	assert view.delegate.string_matches[1].string == 'alphabet'
	assert native_released[operation] == 1
	assert native_released[executor_id] == 1
	assert native_requests.len == 0
	host.list_ready = false
	mut old := view.delegate.update_matches('/old/x'.to_owned(), &view.identity, mut host)
	old_op := host.lists[host.lists.len - 1]
	mut next := view.delegate.update_matches('/new/y'.to_owned(), &view.identity, mut host)
	assert old.cancel_flag.load()
	host.list_ready = true
	assert old.poll(mut view, mut host)
	assert native_released[old_op] == 1
	assert view.delegate.directory_state.parent_path == './'
	next.drop()
}

fn test_create_state_exact_existing_file_retention_and_failure() {
	mut host := fixture()
	host.entries = [DirectoryItem{ path: utilpaths.path('a', .unix) },
		DirectoryItem{ path: utilpaths.path('b', .unix) },
		DirectoryItem{ path: utilpaths.path('c', .unix) }]
	host.fuzzy_ready = false
	mut view := fixture_picker(true, .select_path, mut host)
	view.set_query('./b'.to_owned(), mut host)
	view.poll_tasks(mut host)
	assert view.delegate.directory_state.user_input[0].exists
	assert !view.delegate.directory_state.user_input[0].is_dir
	assert view.delegate.directory_state.user_input[0].file.id == 3
	assert view.delegate.directory_state.entries.get().entries.len == 1
	assert view.delegate.directory_state.entries.get().entries[0].path.string == 'a'
	assert view.delegate.match_count() == 1
	assert (view.delegate.get_entry(0) or { panic('input') }).path.string == 'b'
	host.fuzzy_ready = true
	host.matches = []StringMatch{}
	view.poll_tasks(mut host)
	assert view.delegate.match_count() == 1
	host.list_errors = ['permission denied']
	view.set_query('/unavailable/new'.to_owned(), mut host)
	view.poll_tasks(mut host)
	assert view.delegate.directory_state.user_input[0].file.string == 'new'
	assert !view.delegate.directory_state.user_input[0].exists
}

fn test_confirm_once_secondary_mode_and_dismissal() {
	mut host := fixture()
	mut view := fixture_picker(false, .new_window, mut host)
	sender_id := view.delegate.on_confirm[0].owner.get().id
	set_list(mut view, '/'.to_owned(), [fixture_candidate(0, ''.to_owned(), true, mut host)])
	view.delegate.string_matches = [StringMatch{ candidate_id: 0 }]
	assert view.delegate.select_child() == none
	view.delegate.confirm(false, &view.identity, mut host)
	assert host.results.len == 1
	assert host.results[0].paths[0].raw == '/'
	assert host.results[0].open_in_new_window
	assert native_released[sender_id] == 1
	view.delegate.confirm(true, &view.identity, mut host)
	assert host.results.len == 1
	mut cancelled := fixture_picker(false, .current_window, mut host)
	cancel_id := cancelled.delegate.on_confirm[0].owner.get().id
	cancelled.delegate.dismissed(cancelled.identity.get().id, mut host)
	assert cancelled.delegate.cancel_flag.load()
	assert native_released[cancel_id] == 1
	assert host.events[host.events.len - 1] == 'dismiss'
}

fn test_replace_prompt_cancel_then_confirm_and_capture_release() {
	mut host := fixture()
	mut view := fixture_picker(true, .current_window, mut host)
	set_input(mut view, 'existing'.to_owned(), true, false, mut host)
	view.delegate.confirm(true, &view.identity, mut host)
	assert !view.delegate.should_dismiss()
	op := host.prompts[0]
	view.poll_tasks(mut host)
	assert native_released[op] == 0
	host.replace_ready = true
	host.answer = 1
	view.poll_tasks(mut host)
	assert view.delegate.should_dismiss()
	assert host.results.len == 0
	assert native_released[op] == 1
	host.answer = 0
	view.delegate.confirm(true, &view.identity, mut host)
	view.poll_tasks(mut host)
	assert host.results.len == 1
	assert host.results[0].paths[0].raw == '/base/existing'
	assert host.results[0].open_in_new_window
	assert host.events[host.events.len - 1] == 'dismiss'
	mut missing := fixture_picker(true, .select_path, mut host)
	set_input(mut missing, 'missing'.to_owned(), false, false, mut host)
	missing.delegate.confirm(false, &missing.identity, mut host)
	assert host.results.len == 2
	assert host.results[1].paths[0].raw == '/base/missing'
}

fn test_render_rows_resist_stale_highlights_and_keep_creation_ranges() {
	mut host := fixture()
	mut view := fixture_picker(false, .select_path, mut host)
	set_list(mut view, '/'.to_owned(), [
		fixture_candidate(0, 'file'.to_owned(), false, mut host),
		fixture_candidate(1, './'.to_owned(), true, mut host),
	])
	view.delegate.string_matches = [
		StringMatch{ candidate_id: 0, string: 'wrong', positions: [0, 1] },
		StringMatch{ candidate_id: 1, string: './', positions: [0] },
	]
	stale := view.delegate.render_match(0, true, mut host)
	assert stale[0].children[1].positions.len == 0
	assert stale[0].children[1].text == '/file'
	view.delegate.string_matches[0] = StringMatch{
		candidate_id: 0
		string:       'file'
		positions:    [
			0,
			2,
		]
	}
	row := view.delegate.render_match(0, false, mut host)
	assert row[0].children[1].positions == [1, 3]
	current := view.delegate.render_match(1, false, mut host)
	assert current[0].children[0].text == 'ReplyArrowRight'
	assert current[0].children[1].text == 'open this directory'
	set_input(mut view, 'new'.to_owned(), false, false, mut host)
	created := view.delegate.render_match(0, false, mut host)
	assert created[0].children[1].children[0].text == 'new (create)'
	assert created[0].children[1].children[0].highlights[0].end == 3
	host.file_icons = false
	set_input(mut view, 'old'.to_owned(), true, false, mut host)
	replaced := view.delegate.render_match(0, false, mut host)
	assert replaced[0].children[0].children[0].text == 'old (replace)'
	assert view.delegate.no_matches_text() or { '' } == 'Type a path…'
	placeholder := view.delegate.placeholder_text()
	assert *placeholder.get() == '[directory/]filename.ext'
}

fn test_modal_registration_hidden_entries_root_subscription_and_callbacks() {
	mut host := fixture()
	workspace := native()
	register(workspace.get(), mut host)
	register_new_path(workspace.get(), mut host)
	assert host.events == ['register-open', 'register-new']
	host.project = ProjectInfo{ local: false, path_style: .unix }
	host.roots = [native()]
	host.root_info = WorktreeInfo{ absolute_path: utilpaths.path('/root/file', .unix), local: false }
	receiver := begin_open_prompt(workspace.get(), Lister{ owner: native(), path_style: .unix }, .new_window, mut host)
	assert receiver.get().id > 0
	assert host.modals.len == 1
	assert host.modals[0].delegate.hidden_entries
	assert host.observers.len == 1
	mut modal := host.modals.pop()
	root := host.roots[0].clone()
	subscription := host.observers[0]
	host.root_info = WorktreeInfo{ absolute_path: utilpaths.path('/root/file', .unix), local: false, completed_scan_id: 1 }
	root_changed(mut modal, root.get(), mut host)
	assert native_released[subscription] == 1
	assert modal.delegate.relative_to.raw == '/root'
	assert host.lists.len == 2
	footer := modal.delegate.render_footer(mut host)
	assert footer[0].children[0].text == 'This Window'
	assert footer[0].children[1].text == 'New Window'
	dispatch_footer(&footer[0].children[1], mut host)
	assert host.events[host.events.len - 1] == 'menu::Confirm'
	host.close_existing = true
	before := host.lists.len
	_ := begin_new_prompt(workspace.get(), lister(), 'name'.to_owned(), mut host)
	assert host.lists.len == before
}

fn test_cancelled_future_and_dead_picker_release_captured_owners() {
	mut host := fixture()
	host.fuzzy_ready = false
	host.entries = [DirectoryItem{ path: utilpaths.path('entry', .unix) }]
	mut view := fixture_picker(false, .select_path, mut host)
	view.set_query('./en'.to_owned(), mut host)
	view.poll_tasks(mut host)
	operation := host.fuzzies[0]
	executor := native_requests[operation].executor.get().id
	retained := native_requests[operation].entries.clone()
	assert retained.strong_count() == 3
	view.update_tasks = []UpdateTask{}
	assert native_released[operation] == 1
	assert native_released[executor] == 1
	assert retained.strong_count() == 1
	host.list_ready = false
	mut orphan := view.delegate.update_matches('/gone/x'.to_owned(), &view.identity, mut host)
	listing := host.lists[host.lists.len - 1]
	view.identity.drop()
	assert orphan.poll(mut view, mut host)
	assert native_released[listing] == 1
	assert native_requests.len == 0
	assert native_wakers.len == 0
}

fn test_paths_sender_custom_footer_and_abandoned_delegate_cleanup() {
	mut host := fixture()
	sender := native()
	sender_id := sender.get().id
	list := lister()
	list_id := list.owner.get().id
	mut delegate := new_delegate(sender, list, true, utilpaths.path('/base', .unix), mut host)
	identity := native()
	delegate.dismissed(identity.get().id, mut host)
	assert host.path_results.len == 1
	assert !host.path_results[0].has_result
	assert native_released[sender_id] == 1
	delegate.drop()
	assert native_released[list_id] == 1
	callback := native()
	callback_id := callback.get().id
	owned := with_confirmation(Confirmation{ owner: native(), kind: .custom }, lister(), false, .select_path, utilpaths.path('/', .unix), mut host)
	abandoned_sender := owned.on_confirm[0].owner.get().id
	mut custom := with_footer(owned, arc.new(Footer{ kind: .custom, owners: [callback] }))
	footer := custom.render_footer(mut host)
	assert footer[0].kind == 'custom-footer'
	assert native_released[callback_id] == 0
	custom.drop()
	assert native_released[callback_id] == 1
	assert native_released[abandoned_sender] == 1
}
