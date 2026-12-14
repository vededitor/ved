module fakegitrepo

import sync.arc

struct FsSnapshot implements IClone {
	files       map[string][]u8
	directories map[string]i64
}

struct Probe implements IClone {
mut:
	next                u64 = 10
	files               map[string][]u8
	directories         map[string]i64
	snapshots           map[u64]FsSnapshot
	ignores             map[u64][]string
	released            map[string]int
	host_releases       int
	payload_releases    int
	delay_pending       int
	delay_error         bool
	state_error         bool
	counted_state_error bool
	error_releases      int
	changes             []string
	state_calls         []string
	graph_chunks        []int
	oid_values          []Oid
	send_pending        int
	closed              bool
	write_failure       string
	random_counter      int
}

struct TestHost implements Drop {
mut:
	probe SharedCell[Probe]
}

struct CountedError implements IError, Drop {
mut:
	probe SharedCell[Probe]
}

fn (value &CountedError) msg() string { return 'counted state failure' }

fn (value &CountedError) code() int { return 1 }

@[markused]
fn (mut value CountedError) drop() {
	mut guard := value.probe.lock()
	mut state := unsafe { guard.get() }
	state.error_releases++
	guard.drop()
	value.probe.drop()
}

@[markused]
fn (mut host TestHost) drop() {
	mut guard := host.probe.lock()
	mut state := unsafe { guard.get() }
	state.payload_releases++
	guard.drop()
	host.probe.drop()
}

fn (host &TestHost) begin_delay() !u64 {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.next++
	return state.next
}

fn (host &TestHost) poll_delay(_id u64) !bool {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.delay_error { return error('delay failed') }
	if state.delay_pending > 0 {
		state.delay_pending--
		return false
	}
	return true
}

fn (host &TestHost) release(kind NativeKind, id u64) {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	key := '${kind}:${id}'
	state.released[key]++
	assert state.released[key] == 1
	if kind == .snapshot { state.snapshots.delete(id) }
	if kind == .ignore_matcher { state.ignores.delete(id) }
}

fn (host &TestHost) release_host() {
	mut guard := host.probe.lock()
	mut state := unsafe { guard.get() }
	state.host_releases++
	guard.drop()
}

fn (host &TestHost) files() []string {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut paths := guard.get().files.keys()
	paths.sort()
	return paths
}

fn (host &TestHost) read_file(path &string) ![]u8 {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	if *path !in guard.get().files { return error('missing file ${*path}') }
	return guard.get().files[*path].clone()
}

fn (host &TestHost) write_file(path &string, bytes &[]u8, append bool) ! {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.write_failure == *path { return error('write failed') }
	if append { state.files[*path] << bytes.clone() } else { state.files[*path] = bytes.clone() }
}

fn (host &TestHost) read_dir(path &string) ![]DirectoryEntry {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	if *path !in guard.get().directories { return error('missing directory') }
	mut names := []string{}
	for candidate, _ in guard.get().directories {
		parent := parent_path(&candidate)
		if parent == *path { names << candidate.clone() }
	}
	for candidate, _ in guard.get().files {
		parent := parent_path(&candidate)
		if parent == *path { names << candidate.clone() }
	}
	names.sort()
	mut entries := []DirectoryEntry{}
	for name in names { entries << DirectoryEntry{ path: name.clone() } }
	return entries
}

fn (host &TestHost) create_dir(path &string) ! {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	mut next := path.clone()
	for next.len > 0 {
		if next !in state.directories {
			state.next++
			state.directories[next] = i64(state.next)
		}
		if next == '/' { break }
		next = parent_path(&next)
	}
}

fn (host &TestHost) remove_dir(path &string, options RemoveOptions) ! {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if *path !in state.directories && !options.ignore_if_not_exists {
		return error('missing directory')
	}
	files := state.files.keys()
	for file in files { if path_starts_with(&file, path) { state.files.delete(file) } }
	directories := state.directories.keys()
	for directory in directories {
		if path_starts_with(&directory, path) { state.directories.delete(directory) }
	}
}

fn (host &TestHost) rename(old_path &string, new_path &string, options RenameOptions) ! {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if *old_path !in state.directories { return error('missing directory') }
	if *new_path in state.directories && !options.overwrite { return error('already exists') }
	files := state.files.keys()
	for path in files {
		if suffix := relative_path(&path, old_path) {
			target := join_path(new_path, &suffix)
			state.files[target] = state.files[path].clone()
			state.files.delete(path)
		}
	}
	directories := state.directories.keys()
	for path in directories {
		if suffix := relative_path(&path, old_path) {
			target := join_path(new_path, &suffix)
			state.directories[target] = state.directories[path]
			state.directories.delete(path)
		}
	}
}

fn (host &TestHost) metadata(path &string) !Metadata {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	if *path in guard.get().directories {
		return Metadata{ present: true, is_directory: true, mtime_nanoseconds: guard.get().directories[*path] }
	}
	return Metadata{ present: *path in guard.get().files }
}

fn (host &TestHost) entry(_path &string) !u64 {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.next++
	id := state.next
	state.snapshots[id] = FsSnapshot{ files: state.files.clone(), directories: state.directories.clone() }
	return id
}

fn (host &TestHost) insert_entry(_path &string, snapshot u64) ! {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if snapshot !in state.snapshots { return error('missing snapshot') }
	state.files = state.snapshots[snapshot].files.clone()
	state.directories = state.snapshots[snapshot].directories.clone()
}

fn (host &TestHost) random_oid() Oid {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.random_counter++
	value := '${state.random_counter:040x}'
	return parse_oid(&value) or { panic(err) }
}

fn (host &TestHost) git_state_access(path &string, write bool) ! {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.state_calls << '${*path}:${write}'
	if state.counted_state_error { return CountedError{ probe: host.probe.clone() } }
	if state.state_error { return error('state access failed') }
}

fn (host &TestHost) git_state_changed(path &string) {
	mut guard := host.probe.lock()
	mut state := unsafe { guard.get() }
	state.changes << path.clone()
	guard.drop()
}

fn (host &TestHost) original_repo_path_from_common_dir(_path &string) Text { return Text{} }

fn (host &TestHost) build_ignore(_root &string, lines &[]string) !u64 {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.next++
	state.ignores[state.next] = lines.clone()
	return state.next
}

fn (host &TestHost) match_ignore(matcher u64, path &string, _is_directory bool) IgnoreMatch {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut result := IgnoreMatch.none
	for rule in guard.get().ignores[matcher] {
		if rule.len == 0 { continue }
		if rule.starts_with('!') {
			if path.ends_with(rule[1..]) { result = .whitelist }
		} else if path.ends_with(rule) {
			result = .ignore
		}
	}
	return result
}

fn (host &TestHost) poll_graph_send(_sender u64, _sequence int, commits &[]arc.Arc[InitialGraphCommitData]) !SendPoll {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.send_pending > 0 {
		state.send_pending--
		return SendPoll{ pending: true }
	}
	state.graph_chunks << commits.len
	return SendPoll{ accepted: !state.closed }
}

fn (host &TestHost) poll_oid_send(_sender u64, _sequence int, oid Oid) !SendPoll {
	mut guard := host.probe.lock()
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	if state.send_pending > 0 {
		state.send_pending--
		return SendPoll{ pending: true }
	}
	if !state.closed { state.oid_values << oid }
	return SendPoll{ accepted: !state.closed }
}

struct Environment implements Drop {
mut:
	probe   SharedCell[Probe]
	runtime arc.Arc[Runtime]  @[required]
	fs      FakeFs            @[required]
	repo    FakeGitRepository @[required]
}

fn environment(state FakeGitRepositoryState) Environment {
	probe := shared_cell(Probe{
		directories: {
			'/repo':      i64(1)
			'/repo/.git': i64(2)
		}
	})
	runtime := runtime(TestHost{ probe: probe.clone() })
	fs := fake_fs(&runtime)
	path := '/repo/.git'
	fs.set_state(&path, state)
	repo := new_repository(&fs, RepositoryPaths{ dot_git_path: path, repository_dir_path: '/repo/.git', common_dir_path: '/repo/.git' })
	return Environment{ probe: probe, runtime: runtime, fs: fs, repo: repo }
}

fn (mut env Environment) close_services() {
	env.repo.drop()
	env.fs.drop()
	env.runtime.drop()
}

@[markused]
fn (mut env Environment) drop() {
	env.close_services()
	env.probe.drop()
}

fn (env &Environment) state() FakeGitRepositoryState {
	return env.fs.state_snapshot(&env.repo.paths.dot_git_path) or { panic(err) }
}

fn (env &Environment) probe_snapshot() Probe {
	mut guard := env.probe.lock()
	defer { guard.drop() }
	return guard.get().clone()
}

fn (env &Environment) put(path string, bytes []u8) {
	mut guard := env.probe.lock()
	mut state := unsafe { guard.get() }
	state.files[path] = bytes
	guard.drop()
}

fn complete(mut task Task) Reply {
	for _ in 0 .. 5000 {
		poll := task.poll() or { panic(err) }
		if !poll.pending { return poll.value.clone() }
	}
	panic('bounded fake task did not complete')
}

fn failure(mut task Task) string {
	for _ in 0 .. 5000 {
		poll := task.poll() or {
			message := err.msg().clone()
			drop_owned(err)
			return message
		}
		if !poll.pending { panic('expected failure') }
	}
	panic('bounded fake task did not fail')
}

fn fixture_oid(value string) Oid { return parse_oid(&value) or { panic(err) } }

fn test_defaults_refs_revision_reads_and_error_order() {
	mut state := new_state()
	assert state.refs['HEAD'] == 'abc'
	assert state.default_branch_ref.value == 'refs/remotes/origin/main'
	state.head_contents['a'] = 'head'.bytes()
	state.index_contents['a'] = 'index'.bytes()
	state.commit_history << FakeCommitSnapshot{
		sha:           'old'
		head_contents: {
			'a': 'old value'.bytes()
		}
	}
	mut env := environment(state)
	mut create := env.repo.create_ref('refs/tags/v1', 'abc')
	complete(mut create)
	mut duplicate := env.repo.create_ref('refs/tags/v1', 'def')
	assert failure(mut duplicate) == 'reference refs/tags/v1 already exists'
	mut read := env.repo.load_revisions([':a', 'HEAD:a', 'abc:a', 'old:a', 'missing', 'HEAD:../bad'])
	values := complete(mut read).byte_values
	assert values.len == 6
	assert values[0].value.bytestr() == 'index'
	assert values[1].value.bytestr() == 'head'
	assert values[2].value.bytestr() == 'head'
	assert values[3].value.bytestr() == 'old value'
	assert !values[4].present && !values[5].present
	mut invalid := env.repo.load_revisions(['HEAD:a\n'])
	assert failure(mut invalid).contains('contains a newline')
	assert env.state().load_revisions_calls.len == 2
	mut resolve := env.repo.revparse_batch(['HEAD', 'missing'])
	resolved := complete(mut resolve)
	assert resolved.texts[0].value == 'abc' && !resolved.texts[1].present
	mut show := env.repo.show('unknown')
	assert failure(mut show) == 'unable to resolve revision: unknown'
}

fn test_commit_reset_checkout_and_stage_errors() {
	mut state := new_state()
	state.head_contents['a'] = 'old'.bytes()
	state.index_contents['a'] = 'new'.bytes()
	mut env := environment(state)
	mut commit := env.repo.commit('unused', [], CommitOptions{}, [], {})
	complete(mut commit)
	assert env.state().refs['HEAD'] == 'fake-commit-1'
	mut soft := env.repo.reset('HEAD~', .soft, {})
	complete(mut soft)
	assert env.state().head_contents['a'].bytestr() == 'old'
	assert env.state().index_contents['a'].bytestr() == 'new'
	mut again := env.repo.commit('', [], CommitOptions{}, [], {})
	complete(mut again)
	mut mixed := env.repo.reset('abc', .mixed, {})
	complete(mut mixed)
	assert env.state().index_contents['a'].bytestr() == 'old'
	mut empty := env.repo.commit('', [], CommitOptions{}, [], {})
	assert failure(mut empty).starts_with('nothing to commit')
	mut bad_offset := env.repo.reset('HEAD~x', .soft, {})
	assert failure(mut bad_offset) == 'Invalid HEAD~ offset: HEAD~x'
	mut checkout := env.repo.checkout_files(some_text('HEAD'), ['a', 'unknown'], {})
	assert failure(mut checkout).contains("pathspec 'unknown'")
	assert env.probe_snapshot().files.len == 0
	mut known := env.repo.checkout_files(some_text('HEAD'), ['a'], {})
	complete(mut known)
	assert env.probe_snapshot().files['/repo/a'].bytestr() == 'old'
	env.put('/repo/a', 'working'.bytes())
	mut stage := env.repo.stage_paths(['a', 'deleted'], {})
	complete(mut stage)
	assert env.state().index_contents['a'].bytestr() == 'working'
	mut unstage := env.repo.unstage_paths(['a'], {})
	complete(mut unstage)
	assert env.state().index_contents['a'].bytestr() == 'old'
}

fn test_status_diff_stats_and_ignore_matcher_lifetimes() {
	mut state := new_state()
	state.head_contents = {
		'a':     'old\n'.bytes()
		'gone':  'gone'.bytes()
		'equal': 'same'.bytes()
	}
	state.index_contents = {
		'a':     'staged\n'.bytes()
		'equal': 'same'.bytes()
		'new':   'staged'.bytes()
	}
	state.unmerged_paths['a'] = UnmergedStatus{ first: .modified, second: .deleted }
	mut env := environment(state)
	env.put('/repo/a', 'working\nsecond\n'.bytes())
	env.put('/repo/equal', 'same'.bytes())
	env.put('/repo/new', 'staged'.bytes())
	env.put('/repo/untracked', 'x'.bytes())
	env.put('/repo/ignored', 'x'.bytes())
	env.put('/repo/.gitignore', 'ignored\n'.bytes())
	env.put('/repo/.git/private', 'x'.bytes())
	prefixes := [''.to_owned()]
	mut task := env.repo.status(&prefixes)
	// Ready status holds a snapshot, even if the filesystem subsequently changes.
	env.put('/repo/untracked', 'later'.bytes())
	result := complete(mut task)
	assert result.status.map(it.path) == ['.gitignore', 'a', 'gone', 'new', 'untracked']
	assert result.status[1].status.kind == .unmerged
	assert result.status[2].status.index_status == .deleted
	assert env.probe_snapshot().ignores.len == 0
	empty := []string{}
	mut no_paths := env.repo.status(&empty)
	assert complete(mut no_paths).status.len == 0
	mut diff := env.repo.diff_stat(.head_to_worktree, &empty)
	stats := complete(mut diff).diff_stats
	assert stats.map(it.path) == ['a', 'gone', 'new']
	assert stats[0].added == 2 && stats[0].deleted == 1
	assert stats[1].added == 0 && stats[1].deleted == 1
	assert stats[2].added == 1
	assert count_lines(&[u8(255), `\n`, `\r`]) == 2
}

fn test_blob_gate_cancellation_peak_open_and_snapshot() {
	mut gate := new_blob_read_gate()
	id := fixture_oid('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')
	mut first := gate.wait(id)
	mut second := gate.wait(id)
	assert gate.waiting() == 2 && gate.peak_concurrent() == 2
	first.drop()
	assert gate.waiting() == 1 && gate.is_waiting(id)
	assert gate.release(id)
	assert second.ready()
	assert !gate.release(id)
	second.drop()
	mut third := gate.wait(id)
	gate.open()
	assert third.ready() && gate.waiting() == 0
	mut fourth := gate.wait(id)
	assert fourth.ready() && gate.waiting() == 0
	third.drop()
	fourth.drop()
	gate.drop()
}

fn test_suspended_blob_read_keeps_fs_and_cancels_waiter() {
	mut gate := new_blob_read_gate()
	id := fixture_oid('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb')
	mut state := new_state()
	state.oids[id.str()] = 'blob'.bytes()
	state.blob_read_gate << gate.clone()
	mut env := environment(state)
	mut task := env.repo.load_blob_content(id)
	assert task.poll()!.pending
	assert gate.waiting() == 1
	env.close_services()
	assert env.probe_snapshot().host_releases == 0
	task.drop()
	assert gate.waiting() == 0
	assert env.probe_snapshot().host_releases == 1
	assert env.probe_snapshot().payload_releases == 1
	assert env.probe.strong_count() == 1
	assert gate.state.strong_count() == 1
	gate.drop()
}

fn test_pending_delay_cancellation_and_error_release() {
	mut env := environment(new_state())
	{
		mut guard := env.probe.lock()
		mut value := unsafe { guard.get() }
		value.delay_pending = 3
		guard.drop()
	}
	mut task := env.repo.create_ref('later', 'value')
	assert task.poll()!.pending
	task.drop()
	assert 'later' !in env.state().refs
	assert env.probe_snapshot().released.len == 1
	{
		mut guard := env.probe.lock()
		mut value := unsafe { guard.get() }
		value.delay_error = true
		guard.drop()
	}
	mut failed := env.repo.branches()
	assert failure(mut failed) == 'delay failed'
	assert env.probe_snapshot().released.len == 2
	env.close_services()
	assert env.probe_snapshot().host_releases == 1
	assert env.probe_snapshot().payload_releases == 1
}

fn test_branches_remotes_force_delete_and_trust_sharing() {
	mut env := environment(new_state())
	mut branch := env.repo.create_branch('origin/topic', Text{})
	complete(mut branch)
	assert 'origin' in env.state().remotes
	mut local := env.repo.create_branch('z', Text{})
	complete(mut local)
	mut active := env.repo.change_branch('z')
	complete(mut active)
	mut rename := env.repo.rename_branch('z', 'a')
	complete(mut rename)
	mut branches := env.repo.branches()
	result := complete(mut branches).branches
	assert result.branches.map(it.ref_name) == ['refs/heads/a', 'refs/remotes/origin/topic']
	assert result.branches[0].is_head
	assert result.remote_default_branch.value == 'origin/main'
	mut default_branch := env.repo.default_branch(false)
	assert complete(mut default_branch).text.value == 'main'
	mut remove := env.repo.remove_remote('origin')
	complete(mut remove)
	assert 'origin/topic' !in env.state().branches
	mut clone := env.repo.clone()
	clone.set_trusted(true)
	assert env.repo.is_trusted()
	clone.drop()
}

fn test_worktree_creation_rename_time_and_missing_checkout_cleanup() {
	mut env := environment(new_state())
	mut task := env.repo.create_worktree(CreateWorktreeTarget{ kind: .new_branch, branch_name: 'feature', base_sha: some_text('base') }, '/linked')
	complete(mut task)
	assert env.probe_snapshot().files['/linked/.git'].bytestr() == 'gitdir: /repo/.git/worktrees/feature'
	assert env.state().refs['refs/heads/feature'] == 'base'
	mut duplicate := env.repo.create_worktree(CreateWorktreeTarget{ kind: .new_branch, branch_name: 'feature' }, '/must-not-exist')
	assert failure(mut duplicate) == "a branch named 'feature' already exists"
	assert '/must-not-exist' !in env.probe_snapshot().directories
	mut list := env.repo.worktrees()
	all := complete(mut list).worktrees
	assert all.len == 2 && all[0].is_main && all[1].sha == 'base'
	mut timestamp := env.repo.worktree_created_at('/linked')
	created := complete(mut timestamp).time
	assert created.present
	mut rename := env.repo.rename_worktree('/linked', '/moved')
	complete(mut rename)
	assert env.probe_snapshot().files['/repo/.git/worktrees/feature/gitdir'].bytestr() == '/moved/.git'
	path := '/moved'
	env.repo.host().remove_dir(&path, RemoveOptions{ recursive: true })!
	mut remove := env.repo.remove_worktree('/moved', true)
	complete(mut remove)
	assert '/repo/.git/worktrees/feature' !in env.probe_snapshot().directories
	assert env.probe_snapshot().changes.len == 3
}

fn test_checkpoint_snapshots_are_shared_and_released_at_last_repo_owner() {
	mut env := environment(new_state())
	env.put('/repo/file', 'before'.bytes())
	mut task := env.repo.create_archive_checkpoint()
	checkpoint := complete(mut task).checkpoint
	assert checkpoint.staged_sha != checkpoint.unstaged_sha
	assert env.probe_snapshot().snapshots.len == 1
	env.put('/repo/file', 'after'.bytes())
	mut restore := env.repo.restore_archive_checkpoint('unused', checkpoint.unstaged_sha.clone())
	complete(mut restore)
	assert env.probe_snapshot().files['/repo/file'].bytestr() == 'before'
	mut clone := env.repo.clone()
	env.close_services()
	assert env.probe_snapshot().snapshots.len == 1
	clone.drop()
	assert env.probe_snapshot().snapshots.len == 0
	assert env.probe_snapshot().host_releases == 1
	assert env.probe_snapshot().payload_releases == 1
}

fn test_graph_chunking_closed_search_and_sender_capture_release() {
	mut state := new_state()
	mut retained := arc.new(InitialGraphCommitData{ ref_names: ['refs/heads/shared'.to_owned()] })
	state.graph_commits << retained.clone()
	for _ in 0 .. 1000 { state.graph_commits << arc.new(InitialGraphCommitData{}) }
	id := fixture_oid('abcdefabcdefabcdefabcdefabcdefabcdefabcd')
	state.commit_data[id.str()] = FakeCommitDataEntry{ success: true, data: CommitData{ sha: id, message: 'Fix Important Bug' } }
	mut env := environment(state)
	sender := own_native(&env.runtime, .graph_sender, 100)
	mut task := env.repo.initial_graph_data(Text{}, Text{}, sender)
	complete(mut task)
	assert env.probe_snapshot().graph_chunks == [1000, 1]
	assert env.probe_snapshot().released['graph_sender:100'] == 1
	assert retained.strong_count() == 2
	sender2 := own_native(&env.runtime, .oid_sender, 101)
	mut search := env.repo.search_commits(Text{}, SearchCommitArgs{ query: 'important' }, sender2)
	complete(mut search)
	assert env.probe_snapshot().oid_values == [id]
	assert env.probe_snapshot().released['oid_sender:101'] == 1
	mut reader := env.repo.commit_data_reader()!
	env.close_services()
	assert reader.read(id)!.message == 'Fix Important Bug'
	assert env.probe_snapshot().host_releases == 0
	reader.drop()
	assert env.probe_snapshot().host_releases == 1
	assert retained.strong_count() == 1
	retained.drop()
}

fn test_tree_diff_missing_blob_and_working_capture() {
	id := fixture_oid('cccccccccccccccccccccccccccccccccccccccc')
	mut state := new_state()
	state.merge_base_contents['a'] = id
	state.oids[id.str()] = 'old'.bytes()
	state.head_contents['a'] = 'new'.bytes()
	state.index_contents['added'] = 'new'.bytes()
	mut env := environment(state)
	env.put('/repo/a', 'old'.bytes())
	env.put('/repo/added', 'working'.bytes())
	mut captured := env.repo.diff_tree(.merge_base_with_worktree)
	env.put('/repo/a', 'later'.bytes())
	result := complete(mut captured)
	assert 'a' !in result.tree_diff
	assert result.tree_diff['added'].kind == .added
	mut head := env.repo.diff_tree(.merge_base)
	assert complete(mut head).tree_diff['a'].kind == .modified
}

fn test_fetch_log_shared_state_errors_and_noop_contracts() {
	mut env := environment(new_state())
	snapshot := env.state()
	mut fetch := env.repo.fetch(FetchOptions{ kind: .remote, remote: 'origin' }, [], {})
	assert complete(mut fetch).remote_output.stdout == ''
	mut guard := snapshot.fetches.lock()
	assert guard.get().entries.len == 1
	assert guard.get().entries[0].remote == 'origin'
	guard.drop()
	mut history := env.repo.file_history_changed_files(['a', 'b'], 5)
	assert complete(mut history).file_history.len == 2
	mut repair := env.repo.repair_worktrees()
	complete(mut repair)
	{
		mut probe := env.probe.lock()
		mut state := unsafe { probe.get() }
		state.state_error = true
		probe.drop()
	}
	mut remotes := env.repo.remote_urls()
	assert complete(mut remotes).strings.len == 0
	mut branches := env.repo.branches()
	assert failure(mut branches) == 'state access failed'
}

fn test_all_tracked_status_combinations_and_force_delete() {
	mut state := new_state()
	for bits in 1 .. 8 {
		path := 'p${bits}'
		if bits & 1 != 0 { state.head_contents[path] = 'head'.bytes() }
		if bits & 2 != 0 { state.index_contents[path] = 'index'.bytes() }
	}
	state.branches['blocked'] = true
	state.branches_requiring_force_delete['blocked'] = true
	state.worktrees_requiring_force_delete['/dirty'] = true
	mut env := environment(state)
	for bits in 1 .. 8 { if bits & 4 != 0 { env.put('/repo/p${bits}', 'working'.bytes()) } }
	prefixes := [''.to_owned()]
	mut status := env.repo.status(&prefixes)
	entries := complete(mut status).status
	assert entries.len == 7
	assert entries[0].status.index_status == .deleted && entries[0].status.worktree_status == .deleted
	assert entries[1].status.index_status == .added && entries[1].status.worktree_status == .deleted
	assert entries[2].status.index_status == .modified && entries[2].status.worktree_status == .deleted
	assert entries[3].status.kind == .untracked
	assert entries[4].status.index_status == .deleted && entries[4].status.worktree_status == .added
	assert entries[5].status.index_status == .added && entries[5].status.worktree_status == .modified
	assert entries[6].status.index_status == .modified && entries[6].status.worktree_status == .modified
	mut branch := env.repo.delete_branch(false, 'blocked', false)
	assert failure(mut branch).contains('not fully merged')
	mut forced := env.repo.delete_branch(false, 'blocked', true)
	complete(mut forced)
	assert 'blocked' !in env.state().branches_requiring_force_delete
	mut worktree := env.repo.remove_worktree('/dirty', false)
	assert failure(mut worktree).contains('contains modified or untracked files')
}

fn test_blob_completion_captures_bytes_and_missing_oid_waits() {
	mut gate := new_blob_read_gate()
	id := fixture_oid('dddddddddddddddddddddddddddddddddddddddd')
	mut state := new_state()
	state.oids[id.str()] = 'captured'.bytes()
	state.blob_read_gate << gate.clone()
	mut env := environment(state)
	mut task := env.repo.load_blob_content(id)
	assert task.poll()!.pending
	mut changed := env.state()
	changed.oids[id.str()] = 'changed'.bytes()
	env.fs.set_state(&env.repo.paths.dot_git_path, changed)
	assert gate.release(id)
	assert complete(mut task).bytes.value.bytestr() == 'captured'
	missing := fixture_oid('eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee')
	mut absent := env.repo.load_blob_content(missing)
	assert absent.poll()!.pending
	gate.open()
	assert failure(mut absent) == 'oid does not exist'
	env.close_services()
	assert gate.state.strong_count() == 1
	gate.drop()
}

fn test_pending_channel_cancellation_releases_sender_and_retained_graph() {
	mut retained := arc.new(InitialGraphCommitData{ ref_names: ['owned'.to_owned()] })
	mut state := new_state()
	state.graph_commits << retained.clone()
	mut env := environment(state)
	{
		mut guard := env.probe.lock()
		mut value := unsafe { guard.get() }
		value.send_pending = 20
		guard.drop()
	}
	sender := own_native(&env.runtime, .graph_sender, 200)
	mut task := env.repo.initial_graph_data(Text{}, Text{}, sender)
	assert task.poll()!.pending
	assert retained.strong_count() == 3
	env.close_services()
	assert env.probe_snapshot().host_releases == 0
	task.drop()
	assert retained.strong_count() == 1
	assert env.probe_snapshot().released['graph_sender:200'] == 1
	assert env.probe_snapshot().payload_releases == 1
	retained.drop()
}

fn test_ready_and_suppressed_errors_keep_and_release_concrete_payloads() {
	mut env := environment(new_state())
	{
		mut guard := env.probe.lock()
		mut state := unsafe { guard.get() }
		state.counted_state_error = true
		guard.drop()
	}
	prefixes := []string{}
	mut ready := env.repo.status(&prefixes)
	assert env.probe_snapshot().error_releases == 0
	env.close_services()
	assert env.probe_snapshot().host_releases == 1
	assert env.probe_snapshot().error_releases == 0
	ready.drop()
	assert env.probe_snapshot().error_releases == 1
	assert env.probe.strong_count() == 1
	mut second := environment(new_state())
	{
		mut guard := second.probe.lock()
		mut state := unsafe { guard.get() }
		state.counted_state_error = true
		guard.drop()
	}
	mut suppressed := second.repo.remote_urls()
	assert complete(mut suppressed).strings.len == 0
	assert second.probe_snapshot().error_releases == 1
	mut delivered := second.repo.status(&prefixes)
	assert failure(mut delivered) == 'counted state failure'
	assert second.probe_snapshot().error_releases == 2
	second.close_services()
	assert second.probe.strong_count() == 1
}
