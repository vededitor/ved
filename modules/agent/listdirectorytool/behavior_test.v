module listdirectorytool

import sync.arc
import modules.project.lsplogstore as native

struct FakeInput {
mut:
	values  []Input
	delays  int
	failure ?string
	owner   native.Entity @[required]
}

fn (mut input FakeInput) poll_input() !InputPoll {
	if message := input.failure { return error(message.clone()) }
	if input.delays > 0 {
		input.delays--
		return InputPoll{ state: .pending }
	}
	return InputPoll{ state: .ready, values: input.values.clone() }
}

struct RequestPayload {
mut:
	requests []NativeRequest
}

struct RequestSlot {
mut:
	data shared RequestPayload
}

struct Tracked {
	id   u64
	weak native.WeakEntity @[required]
}

struct FakeHost {
mut:
	requests                   []arc.Arc[RequestSlot]
	tracked                    []Tracked
	roots                      []RootEntry
	entries                    []Entry
	skill_path                 []string
	skill_entries              []SkillEntry
	symlink                    bool
	known_worktree             bool = true
	global_flags               map[string]SettingsFlags
	local_flags                map[string]SettingsFlags
	delays                     map[string]int
	failures                   map[string]string
	trace                      []string
	settings_scopes            []string
	snapshots                  int
	change_after_authorization bool
	drops                      arc.Atomic[int] @[required]
}

fn new_host() FakeHost {
	return FakeHost{
		drops:   arc.new_atomic(0)
		entries: [Entry{ path: 'dir', is_dir: true },
			Entry{ path: 'dir/z', parent: 'dir', display: 'root/dir/z' },
			Entry{ path: 'dir/a', parent: 'dir', display: 'root/dir/a' }]
	}
}

fn (mut host FakeHost) handle(id u64) native.Entity {
	count := host.drops.clone()
	owner := native.new_entity(id, fn [count] (_ u64) { count.add(1) })
	host.tracked << Tracked{ id: id, weak: owner.downgrade() }
	return owner
}

fn (host &FakeHost) expired(id u64) bool {
	mut found := false
	for i in 0 .. host.tracked.len {
		if host.tracked[i].id != id { continue }
		found = true
		if value := host.tracked[i].weak.upgrade() {
			mut owner := value
			owner.release()
			return false
		}
	}
	return found
}

fn request_kind(request &NativeRequest) string {
	return match request {
		ResolveSkillRequest { 'resolve' }
		CanonicalRootsRequest { 'roots' }
		ListSkillRequest { 'list_skill' }
		AuthorizeRequest { 'authorize' }
	}
}

fn close_request(slot &arc.Arc[RequestSlot], drops &arc.Atomic[int]) {
	data := slot.get()
	lock data.data {
		data.data.requests = []NativeRequest{}
	}
	drops.add(1)
}

fn (mut host FakeHost) begin(request NativeRequest) native.Entity {
	host.trace << 'begin:' + request_kind(&request)
	slot := arc.new(RequestSlot{ data: RequestPayload{ requests: [request] } })
	host.requests << slot.clone()
	count := host.drops.clone()
	id := u64(1000 + host.requests.len - 1)
	owner := native.new_entity(id, fn [slot, count] (_ u64) { close_request(&slot, &count) })
	host.tracked << Tracked{ id: id, weak: owner.downgrade() }
	return owner
}

fn (mut host FakeHost) poll(request &native.Entity) !NativePoll {
	slot := host.requests[int(request.id()) - 1000].clone()
	data := slot.get()
	rlock data.data {
		value := &data.data.requests[0]
		kind := request_kind(value)
		if host.delays[kind] > 0 {
			host.delays[kind]--
			return NativePoll{ state: .pending }
		}
		if message := host.failures[kind] { return error(message.clone()) }
		return host.reply(value)
	}
}

fn (mut host FakeHost) reply(request &NativeRequest) NativePoll {
	match request {
		ResolveSkillRequest {
			assert request.project.id() == 1
			return NativePoll{ state: .ready, value: PathValue{ paths: host.skill_path.clone() } }
		}
		CanonicalRootsRequest {
			return NativePoll{ state: .ready, value: RootsValue{ roots: ['/canonical/root'] } }
		}
		ListSkillRequest {
			assert request.canonical_path == '/skills/demo'
			return NativePoll{ state: .ready, value: EntriesValue{ entries: host.skill_entries.clone() } }
		}
		AuthorizeRequest {
			assert request.tool_name == name && request.input_path == 'root/dir'
			assert request.canonical_target == '/outside/dir' && request.event_stream.id() == 2
			if host.change_after_authorization {
				host.entries = [Entry{ path: 'dir', is_dir: true },
					Entry{ path: 'dir/new', parent: 'dir', display: 'root/dir/new' }]
			}
			return NativePoll{ state: .ready }
		}
	}
}

fn (mut host FakeHost) root_entries(_ &native.Entity) []RootEntry {
	host.trace << 'root_entries'
	return host.roots.clone()
}

fn (mut host FakeHost) resolve_project_path(project &native.Entity, path &string, roots &[]string) !ProjectPath {
	assert project.id() == 1 && *path == 'root/dir' && *roots == ['/canonical/root']
	host.trace << 'project_path'
	return ProjectPath{ worktree_id: 7, path: 'dir', canonical_target: if host.symlink {
		?string('/outside/dir')
	} else {
		none
	} }
}

fn (mut host FakeHost) worktree(_ &native.Entity, id u64) ?native.Entity {
	assert id == 7
	host.trace << 'worktree'
	if !host.known_worktree { return none }
	return host.handle(100)
}

fn (mut host FakeHost) snapshot(worktree &native.Entity) Snapshot {
	assert worktree.id() == 100
	host.trace << 'snapshot'
	host.snapshots++
	return Snapshot{ entries: host.entries.clone(), owners: [host.handle(200)] }
}

fn (mut host FakeHost) global_settings() native.Entity {
	host.trace << 'global_settings'
	return host.handle(300)
}

fn (mut host FakeHost) worktree_settings(path &ProjectPath) native.Entity {
	host.trace << 'worktree_settings:' + path.path
	host.settings_scopes << path.path.clone()
	return host.handle(301)
}

fn (mut host FakeHost) path_flags(settings &native.Entity, path &string) SettingsFlags {
	kind := if settings.id() == 300 { 'global' } else { 'local' }
	host.trace << kind + ':' + *path
	return if settings.id() == 300 { host.global_flags[*path] } else { host.local_flags[*path] }
}

fn task_for(path string, input_delay int, input_failure ?string, mut host FakeHost) Task {
	project := host.handle(1)
	stream := host.handle(2)
	receiver := host.handle(3)
	return run(arc.new(new(project)), FakeInput{ values: [Input{ path: path }], delays: input_delay, failure: input_failure, owner: receiver }, stream)
}

fn execute(path string, mut host FakeHost) !string {
	mut tasks := [task_for(path, 0, none, mut host)]
	defer { tasks = []Task{} }
	for _ in 0 .. 20 {
		if tasks[0].poll(mut host)! == .ready { return take_output(tasks.pop()) }
	}
	return error('test listing did not complete')
}

fn test_titles_markdown_unicode_and_read_kind() {
	mut host := new_host()
	tool := new(host.handle(1))
	assert kind() == .read && tool.initial_title(none) == 'List directory'
	assert tool.initial_title(Input{ path: 'src' }) == "List the `src` directory's contents"
	assert tool.initial_title(Input{ path: '`a`' }) == "List the `` `a` `` directory's contents"
	assert tool.initial_title(Input{ path: '\u3000a\u0085' }) == "List the `  a  ` directory's contents"
	assert tool.initial_title(Input{ path: '\t\n' }) == "List the `  ` directory's contents"
}

fn test_root_shortcuts_filter_missing_and_nondirectory_roots_and_release_input() {
	for path in ['.', '', './', '*'] {
		mut host := new_host()
		host.roots = [RootEntry{ display: 'z', is_dir: true },
			RootEntry{ display: 'missing', is_dir: true, present: false },
			RootEntry{ display: 'file' }, RootEntry{ display: 'a', is_dir: true }]
		assert execute(path, mut host)! == 'z\na'
		assert host.trace == ['root_entries']
		assert host.expired(1) && host.expired(2) && host.expired(3)
		assert host.drops.load() == 3
	}
}

fn test_global_skill_fast_path_sorts_without_project_resolution() {
	mut host := new_host()
	host.skill_path = ['/skills/demo']
	host.skill_entries = [SkillEntry{ display: 'z' }, SkillEntry{ display: 'B', is_dir: true },
		SkillEntry{ display: 'a' }, SkillEntry{ display: 'A', is_dir: true }]
	assert execute('~/.agents/skills/demo', mut host)! == '# Folders:\nA\nB\n\n# Files:\na\nz\n'
	assert host.trace == ['begin:resolve', 'begin:list_skill']
	assert host.expired(1000) && host.expired(1001) && host.expired(1)
}

fn test_worktree_order_filters_and_directory_scoped_settings() {
	mut host := new_host()
	host.entries = [Entry{ path: 'dir', is_dir: true },
		Entry{ path: 'dir/zdir', parent: 'dir', display: 'root/dir/zdir', is_dir: true },
		Entry{ path: 'dir/adir', parent: 'dir', display: 'root/dir/adir', is_dir: true },
		Entry{ path: 'dir/z', parent: 'dir', display: 'root/dir/z' },
		Entry{ path: 'dir/a', parent: 'dir', display: 'root/dir/a' },
		Entry{ path: 'dir/private', parent: 'dir', display: 'root/dir/private' },
		Entry{ path: 'dir/excluded', parent: 'dir', display: 'root/dir/excluded' },
		Entry{ path: 'dir/z/nested', parent: 'dir/z', display: 'nested' }]
	host.global_flags['dir/private'] = SettingsFlags{ private_path: true }
	host.local_flags['dir/excluded'] = SettingsFlags{ excluded: true }
	assert execute('root/dir', mut host)! == '# Folders:\nroot/dir/zdir\nroot/dir/adir\n\n# Files:\nroot/dir/z\nroot/dir/a\n'
	assert host.settings_scopes == ['dir', 'dir']
	assert 'local:dir/private' !in host.trace && 'global:dir/z/nested' !in host.trace
	assert host.snapshots == 2
	assert host.expired(100) && host.expired(200) && host.expired(300) && host.expired(301)
}

fn test_four_exclusion_errors_precede_authorization_and_snapshot() {
	for reason in 0 .. 4 {
		mut host := new_host()
		host.symlink = true
		if reason < 2 {
			host.global_flags['dir'] = SettingsFlags{ excluded: reason == 0, private_path: true }
		} else {
			host.local_flags['dir'] = SettingsFlags{ excluded: reason == 2, private_path: true }
		}
		if _ := execute('root/dir', mut host) {
			assert false
		} else {
			assert err.msg().contains(['global `file_scan_exclusions`', 'global `private_files`',
				'worktree `file_scan_exclusions`', 'worktree `private_paths`'][reason])
		}
		assert 'begin:authorize' !in host.trace && host.snapshots == 0
		assert host.settings_scopes.len == if reason < 2 { 0 } else { 1 }
		assert host.expired(1) && host.expired(2) && host.expired(100) && host.expired(300)
	}
}

fn test_missing_worktree_path_and_file_errors_release_native_owners() {
	for reason in 0 .. 3 {
		mut host := new_host()
		host.symlink = true
		if reason == 0 { host.known_worktree = false }
		if reason == 1 { host.entries = []Entry{} }
		if reason == 2 { host.entries = [Entry{ path: 'dir' }] }
		if _ := execute('root/dir', mut host) {
			assert false
		} else {
			assert err.msg() == ['root/dir is not in a known worktree', 'Path not found: root/dir',
				'root/dir is not a directory.'][reason]
		}
		assert 'begin:authorize' !in host.trace
		assert host.expired(1) && host.expired(2)
		if reason == 0 {
			assert 'global_settings' !in host.trace
		} else {
			assert host.expired(200)
		}
	}
}

fn test_symlink_authorization_suspends_and_uses_fresh_post_authorization_snapshot() {
	mut host := new_host()
	host.symlink = true
	host.change_after_authorization = true
	host.delays['authorize'] = 1
	mut task := task_for('root/dir', 0, none, mut host)
	assert task.poll(mut host)! == .pending
	assert host.snapshots == 1 && !host.expired(1) && !host.expired(2)
	assert host.expired(3) && host.expired(200)
	assert task.poll(mut host)! == .ready
	assert take_output(task)! == '\n# Files:\nroot/dir/new\n'
	assert host.snapshots == 2 && host.settings_scopes == ['dir', 'dir']
	assert host.expired(1) && host.expired(2) && host.expired(1002)
}

fn test_authorization_and_global_listing_errors_are_preserved() {
	mut denied := new_host()
	denied.symlink = true
	denied.failures['authorize'] = 'permission denied'
	if _ := execute('root/dir', mut denied) {
		assert false
	} else {
		assert err.msg() == 'permission denied'
	}
	assert denied.snapshots == 1 && denied.expired(1) && denied.expired(2)
	mut global := new_host()
	global.skill_path = ['/skills/demo']
	global.failures['list_skill'] = 'directory unreadable'
	if _ := execute('~/.agents/skills/demo', mut global) {
		assert false
	} else {
		assert err.msg() == 'directory unreadable'
	}
	assert global.expired(1) && global.expired(2) && global.expired(1001)
}

fn test_input_failure_and_pending_input_cancellation_release_receiver() {
	mut failed := new_host()
	mut task := task_for('root/dir', 0, 'invalid input', mut failed)
	if _ := task.poll(mut failed) {
		assert false
	} else {
		assert err.msg() == 'invalid input'
	}
	assert failed.trace.len == 0 && failed.expired(1) && failed.expired(2) && failed.expired(3)
	mut pending := new_host()
	mut waiting := task_for('root/dir', 2, none, mut pending)
	assert waiting.poll(mut pending)! == .pending && !pending.expired(3)
	waiting.cancel()
	assert pending.expired(1) && pending.expired(2) && pending.expired(3)
	assert pending.drops.load() == 3
}

fn discard_listing(task Task) {
	assert !task.completed()
}

fn test_dropping_pending_native_work_cancels_request_and_all_captures() {
	mut host := new_host()
	host.delays['resolve'] = 10
	mut task := task_for('root/dir', 0, none, mut host)
	assert task.poll(mut host)! == .pending
	assert !host.expired(1) && !host.expired(1000) && host.expired(3)
	discard_listing(task)
	assert host.expired(1) && host.expired(2) && host.expired(1000)
	assert host.drops.load() == 4
}

fn test_empty_directory_output_keeps_source_newline() {
	mut host := new_host()
	host.entries = [Entry{ path: 'dir', is_dir: true }]
	assert execute('root/dir', mut host)! == 'root/dir is empty.\n'
	host.skill_path = ['/skills/demo']
	assert execute('~/.agents/skills/demo', mut host)! == '~/.agents/skills/demo is empty.\n'
}
