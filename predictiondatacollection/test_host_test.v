// SPDX-License-Identifier: GPL-3.0-or-later
module predictiondatacollection

import sync.arc

struct TestPayload implements Owned, Drop {
	name string
}

fn (payload &TestPayload) native_type_name() string { return payload.name.clone() }

fn (mut payload TestPayload) drop() {
	unsafe { payload.name.free() }
}

fn native(name string) arc.Arc[NativePayload] {
	return arc.new(NativePayload(TestPayload{ name: name }))
}

fn fixture_project() arc.Arc[Project] { return arc.new(Project{ native: native('project') }) }

fn fixture_buffer() arc.Arc[Buffer] { return arc.new(Buffer{ native: native('capture') }) }

fn fixture_event(path string, with_cache bool) StoredEvent {
	mut contexts := []arc.Arc[FileContext]{}
	if with_cache { contexts << arc.new(FileContext{ native: native('context') }) }
	return StoredEvent{ event: arc.new(Event{ path: path, native: native('event') }), file_context: contexts }
}

struct TestConfig implements Owned {
	capture_text     string = 'first\nsecond'
	file_worktree    ?u64   = u64(1)
	new_text         string = 'new\n'
	old_text         string = 'old\n'
	base_exists      bool   = true
	hunks            []DiffHunk
	root             string = 'root'
	absolute         string = '/work/root'
	style            PathStyle
	buffer_id        u64 = 42
	missing_worktree bool
	fail_open        bool
	fail_diff        bool
	fail_git         bool
	unified          string = 'native hunk\n'
}

struct TestTrace implements Owned, Drop {
mut:
	opened             []string
	cache              []arc.Arc[Diff]
	debug_messages     []string
	unified_calls      []string
	diagnostic_text    string
	diagnostic_range   PointRange
	diagnostic_row     u32
	diagnostic_limit   uint
	snapshots          int
	git_reads          int
	diff_opens         int
	cache_writes       int
	editable_runs      int
	job_closed         int
	job_dropped        int
	related_dropped    int
	diagnostic_dropped int
}

fn (mut trace TestTrace) drop() {
	for trace.cache.len > 0 {
		mut cached := trace.cache.pop()
		cached.drop()
	}
	unsafe {
		trace.cache.free()
		trace.opened.free()
		trace.debug_messages.free()
		trace.unified_calls.free()
		trace.diagnostic_text.free()
	}
}

struct TestHost implements Owned, Drop {
	MissingHost
	config arc.Arc[TestConfig] @[required]
	trace  arc.Arc[TestTrace]  @[required]
}

fn fixture_host(config TestConfig, trace &arc.Arc[TestTrace]) TestHost {
	return TestHost{ config: arc.new(config), trace: trace.clone() }
}

fn (mut host TestHost) drop() {
	host.config.drop()
	host.trace.drop()
}

fn (host &TestHost) buffer_id(_ &arc.Arc[Buffer]) u64 { return host.config.get().buffer_id }

fn (host &TestHost) snapshot(buffer &arc.Arc[Buffer]) !BufferSnapshot {
	mut trace := unsafe { host.trace.get() }
	trace.snapshots++
	if buffer.get().native.get().native_type_name() == 'capture' {
		return snapshot(host.config.get().capture_text.clone(), 1, host.config.get().file_worktree)
	}
	return snapshot(host.config.get().new_text.clone(), host.config.get().buffer_id, u64(1))
}

fn (host &TestHost) git_store(_ &arc.Arc[Project]) !arc.Arc[GitStore] {
	mut trace := unsafe { host.trace.get() }
	trace.git_reads++
	if host.config.get().fail_git { return error('git unavailable') }
	return arc.new(GitStore{ native: native('git') })
}

fn (host &TestHost) worktree(_ &arc.Arc[Project], id u64) ?Worktree {
	assert id == 1
	if host.config.get().missing_worktree { return none }
	return Worktree{ root_name: host.config.get().root.clone(), absolute_path: host.config.get().absolute.clone(), path_style: host.config.get().style }
}

fn (_ &TestHost) strip_absolute_prefix(path &string, root &string) ?string {
	return strip_relative_prefix(path, root)
}

fn (_ &TestHost) compare_paths(left &string, right &string) int {
	return if *left < *right {
		-1
	} else if *left > *right {
		1
	} else {
		0
	}
}

fn (host &TestHost) open_buffer(_ &arc.Arc[Project], path ProjectPath) !arc.Arc[Buffer] {
	assert path.worktree_id == 1
	mut trace := unsafe { host.trace.get() }
	trace.opened << path.path.clone()
	if host.config.get().fail_open { return error('open failed') }
	return arc.new(Buffer{ native: native('opened') })
}

fn (host &TestHost) cached_diff(_ &arc.Arc[FileContext]) ?arc.Arc[Diff] {
	if host.trace.get().cache.len == 0 { return none }
	return host.trace.get().cache[0].clone()
}

fn (host &TestHost) set_cached_diff(_ &arc.Arc[FileContext], diff arc.Arc[Diff]) ! {
	mut trace := unsafe { host.trace.get() }
	trace.cache_writes++
	for trace.cache.len > 0 {
		mut cached := trace.cache.pop()
		cached.drop()
	}
	trace.cache << diff
}

fn (host &TestHost) open_uncommitted_diff(_ &arc.Arc[GitStore], buffer arc.Arc[Buffer]) !arc.Arc[Diff] {
	mut owned := buffer
	defer { owned.drop() }
	mut trace := unsafe { host.trace.get() }
	trace.diff_opens++
	if host.config.get().fail_diff { return error('diff failed') }
	return arc.new(Diff{ buffer_id: host.config.get().buffer_id, native: native('diff') })
}

fn (host &TestHost) diff_snapshot(diff &arc.Arc[Diff], current &BufferSnapshot) !DiffSnapshot {
	assert diff.get().buffer_id == current.buffer_id()
	return DiffSnapshot{ base: snapshot(host.config.get().old_text.clone(), 0, none), base_exists: host.config.get().base_exists, hunks: host.config.get().hunks.clone() }
}

fn (_ &TestHost) anchor_to_offset(anchor Anchor, _ &BufferSnapshot) uint {
	return uint(anchor.native_id)
}

fn (_ &TestHost) cursor_excerpt(value &BufferSnapshot, offset uint) ExcerptRanges {
	return ExcerptRanges{ points: PointRange{ end: value.max_point() }, offsets: OffsetRange{ end: uint(value.text().len) }, cursor_offset: offset }
}

fn (_ &TestHost) syntax_ranges(_ &BufferSnapshot, _ uint, excerpt &OffsetRange) []OffsetRange {
	return [excerpt.clone()]
}

fn (_ &TestHost) editable_and_context_ranges(text &string, cursor uint, syntax &[]OffsetRange, context_lines uint, editable_lines uint) EditableRanges {
	assert context_lines == 100
	assert editable_lines == 50
	assert syntax.len == 1
	assert cursor <= uint(text.len)
	return EditableRanges{ context: OffsetRange{ end: uint(text.len) }, editable: OffsetRange{ end: uint(text.len) } }
}

fn (host &TestHost) unified_diff(old_text &string, new_text &string, old_row u32, new_row u32) !string {
	mut trace := unsafe { host.trace.get() }
	trace.unified_calls << '${old_row}:${new_row}:${*old_text}|${*new_text}'
	return host.config.get().unified.clone()
}

struct TestDiagnostic implements Owned, Drop {
	text  string
	trace arc.Arc[TestTrace] @[required]
}

fn (diagnostic &TestDiagnostic) native_message() string { return diagnostic.text.clone() }

fn (mut diagnostic TestDiagnostic) drop() {
	mut trace := unsafe { diagnostic.trace.get() }
	trace.diagnostic_dropped++
	diagnostic.trace.drop()
	unsafe { diagnostic.text.free() }
}

fn (host &TestHost) active_buffer_diagnostics(value &BufferSnapshot, range PointRange, cursor_row u32, limit uint) []arc.Arc[ActiveBufferDiagnostic] {
	mut trace := unsafe { host.trace.get() }
	trace.diagnostic_text = value.text().clone()
	trace.diagnostic_range = range
	trace.diagnostic_row = cursor_row
	trace.diagnostic_limit = limit
	return [arc.new(ActiveBufferDiagnostic(TestDiagnostic{ text: 'diagnostic'.to_owned(), trace: host.trace.clone() }))]
}

fn (host &TestHost) debug(message string) {
	mut trace := unsafe { host.trace.get() }
	trace.debug_messages << message
}

struct TestRelated implements Owned, Drop {
	path  string
	trace arc.Arc[TestTrace] @[required]
}

fn (file &TestRelated) native_path() string { return file.path.clone() }

fn (mut file TestRelated) drop() {
	mut trace := unsafe { file.trace.get() }
	trace.related_dropped++
	file.trace.drop()
	unsafe { file.path.free() }
}

struct TestJob implements Owned, Drop {
	trace arc.Arc[TestTrace] @[required]
	fail  bool
}

fn (mut job TestJob) run() ![]arc.Arc[RelatedFile] {
	mut trace := unsafe { job.trace.get() }
	trace.editable_runs++
	if job.fail { return error('editable failed') }
	return [arc.new(RelatedFile(TestRelated{ path: 'related'.to_owned(), trace: job.trace.clone() }))]
}

fn (mut job TestJob) close() {
	mut trace := unsafe { job.trace.get() }
	trace.job_closed++
}

fn (mut job TestJob) drop() {
	mut trace := unsafe { job.trace.get() }
	trace.job_dropped++
	job.trace.drop()
}

fn fixture_job(trace &arc.Arc[TestTrace], fail bool) EditableTask {
	return editable_task(TestJob{ trace: trace.clone(), fail: fail })
}

fn test_native_fixture_is_connected() {
	trace := arc.new(TestTrace{})
	host := fixture_host(TestConfig{}, &trace)
	value := fixture_buffer()
	assert (host.snapshot(&value) or { panic(err) }).buffer_id() == 1
}

fn test_cursor_excerpt_calls_sibling_services_with_byte_ranges() {
	trace := arc.new(TestTrace{})
	host := fixture_host(TestConfig{}, &trace)
	value := snapshot('aé\nz'.to_owned(), 7, u64(1))
	text, cursor, range := compute_cursor_excerpt(&value, Anchor{ native_id: 3 }, &host)
	assert text == 'aé\nz'
	assert cursor == 3
	assert range.start == Point{}
	assert range.end == value.max_point()
}

fn test_relative_path_normalization_and_prefix_boundaries() {
	for original, expected in {
		'./root//a/../b/': 'root/b'
		'':                ''
		'root/./file':     'root/file'
		'a/..':            ''
		'1:/file':         '1:/file'
		'C:relative':      'C:relative'
	} {
		assert (relative_path(&original, .windows) or { panic(err) }) == expected
	}
	windows := '.\\root\\a\\..\\b\\'
	assert (relative_path(&windows, .windows) or { panic(err) }) == 'root/b'
	for path in ['/absolute', '\\absolute', 'C:/absolute', '\\\\server\\share', '../outside'] {
		if _ := relative_path(&path, .windows) {
			assert false
		} else {
			assert err.msg().len > 0
		}
	}
	path := 'rootish/file'
	root := 'root'
	assert strip_relative_prefix(&path, &root) == none
	equal := 'root'
	assert (strip_relative_prefix(&equal, &root) or { panic('prefix') }) == ''
}

fn test_diff_new_file_rust_lines_and_sorted_paths() {
	trace := arc.new(TestTrace{})
	host := fixture_host(TestConfig{}, &trace)
	data := UncommittedDiffSnapshot{
		entries: [
			DiffEntry{ path: arc.new('b'.to_owned()), buffer: snapshot(''.to_owned(), 2, none), diff: DiffSnapshot{ base: snapshot('', 0, none) } },
			DiffEntry{ path: arc.new('a'.to_owned()), buffer: snapshot('one\r\ntwo\n'.to_owned(), 1, none), diff: DiffSnapshot{ base: snapshot('', 0, none) } },
		]
	}
	text := compute_uncommitted_diff(data, &host) or { panic(err) }
	assert text == '--- /dev/null\n+++ b/a\n@@ -0,0 +1,2 @@\n+one\n+two\n--- /dev/null\n+++ b/b\n@@ -0,0 +1,0 @@\n'
	bare_cr := 'tail\r'
	assert rust_lines(&bare_cr) == ['tail\r']
	assert trace.get().unified_calls.len == 0
}

fn test_existing_diff_context_ranges_merge_on_either_side() {
	trace := arc.new(TestTrace{})
	host := fixture_host(TestConfig{ unified: 'HUNK' }, &trace)
	base := snapshot('x\n'.repeat(30), 0, none)
	current := snapshot('y\n'.repeat(30), 1, none)
	data := UncommittedDiffSnapshot{
		entries: [DiffEntry{
			path:   arc.new('file')
			buffer: current
			diff:   DiffSnapshot{
				base:        base
				base_exists: true
				hunks:       [
					DiffHunk{ old_bytes: OffsetRange{ start: 10, end: 12 }, new_points: PointRange{ start: Point{ row: 5 }, end: Point{ row: 6 } } },
					DiffHunk{ old_bytes: OffsetRange{ start: 14, end: 16 }, new_points: PointRange{ start: Point{ row: 15 }, end: Point{ row: 16 } } },
					DiffHunk{ old_bytes: OffsetRange{ start: 50, end: 52 }, new_points: PointRange{ start: Point{ row: 25 }, end: Point{ row: 26 } } },
				]
			}
		}]
	}
	assert estimated_diff_size(&data) == 12
	text := compute_uncommitted_diff(data, &host) or { panic(err) }
	assert text == '--- a/file\n+++ b/file\nHUNKHUNK\n'
	assert trace.get().unified_calls.len == 2
	assert trace.get().unified_calls[0].starts_with('2:2:')
	assert trace.get().unified_calls[1].starts_with('22:22:')
}

fn test_latest_event_deduplication_paths_and_stale_buffer_cache() {
	for cached_id in [u64(42), 999] {
		trace := arc.new(TestTrace{})
		mut state := unsafe { trace.get() }
		old := arc.new(Diff{ buffer_id: cached_id, native: native('cached') })
		weak := old.downgrade()
		state.cache << old
		host := fixture_host(TestConfig{}, &trace)
		events := StoredEvents{
			values: [fixture_event('root/a', false), fixture_event('root/b', false),
				fixture_event('root/a', true), fixture_event('other/ignored', false),
				fixture_event('/outside/ignored', false), fixture_event('/work/root/c', false)]
		}
		task := uncommitted_diffs_for_events(fixture_project(), 1, events, &host)
		assert trace.get().git_reads == 1
		assert trace.get().opened.len == 0
		mut result := task.run(&host)
		assert result.shared_error() == none
		mut data := result.take_snapshot() or { panic('snapshot') }
		assert data.entries.len == 3
		assert trace.get().opened == ['c', 'a', 'b']
		assert trace.get().diff_opens == if cached_id == 42 { 2 } else { 3 }
		assert trace.get().cache_writes == if cached_id == 42 { 0 } else { 1 }
		if cached_id == 999 {
			assert weak.upgrade() == none
		}
		data.drop()
	}
}

fn captured_with(config TestConfig, trace &arc.Arc[TestTrace], editable_fail bool) !CapturedPredictionContext {
	host := fixture_host(config, trace)
	mut selected := capture_prediction_context(fixture_project(), fixture_buffer(), Anchor{ native_id: 7 }, StoredEvents{ values: [fixture_event('root/a', false)] }, 'repository'.to_owned(), 'revision'.to_owned(), fixture_job(trace, editable_fail), &host)!
	assert selected.is_some()
	assert trace.get().snapshots == 1
	assert trace.get().editable_runs == 0
	task := selected.take() or { return error('capture task missing') }
	return task.run(&host)!
}

fn has_diff(value &CapturedPredictionContext) bool { return value.uncommitted_diff != none }

fn captured_text(value &CapturedPredictionContext) string {
	if text := value.uncommitted_diff { return text.clone() }
	return ''
}

fn assert_metadata(value &CapturedPredictionContext) {
	assert (value.repository_url or { panic('repository') }) == 'repository'
	assert (value.revision or { panic('revision') }) == 'revision'
}

fn test_capture_pinned_snapshot_diagnostics_and_result_cleanup() {
	trace := arc.new(TestTrace{})
	mut captured := captured_with(TestConfig{}, &trace, false) or { panic(err) }
	assert_metadata(&captured)
	assert has_diff(&captured)
	assert captured.buffer_diagnostics.len == 1
	assert captured.editable_context.len == 1
	assert trace.get().diagnostic_text == 'first\nsecond'
	assert trace.get().diagnostic_range.start == Point{}
	assert trace.get().diagnostic_range.end == Point{ row: 1, column: 6 }
	assert trace.get().diagnostic_row == 1
	assert trace.get().diagnostic_limit == 100
	assert trace.get().editable_runs == 1
	assert trace.get().job_closed == 1
	assert trace.get().job_dropped == 1
	captured.drop()
	assert trace.get().diagnostic_dropped == 1
	assert trace.get().related_dropped == 1
}

fn test_capture_without_file_returns_none_and_closes_input_task() {
	trace := arc.new(TestTrace{})
	host := fixture_host(TestConfig{ file_worktree: none }, &trace)
	selected := capture_prediction_context(fixture_project(), fixture_buffer(), Anchor{}, StoredEvents{}, 'url'.to_owned(), none, fixture_job(&trace, false), &host) or { panic(err) }
	assert !selected.is_some()
	assert trace.get().git_reads == 0
	assert trace.get().editable_runs == 0
	assert trace.get().job_closed == 1
	assert trace.get().job_dropped == 1
}

fn test_capture_diff_and_editable_failures_are_logged_and_tolerated() {
	for config in [TestConfig{ missing_worktree: true }, TestConfig{ fail_open: true },
		TestConfig{ fail_diff: true }, TestConfig{ fail_git: true }] {
		trace := arc.new(TestTrace{})
		mut captured := captured_with(config, &trace, true) or { panic(err) }
		assert !has_diff(&captured)
		assert captured.editable_context.len == 0
		assert trace.get().debug_messages.len == 2
		assert trace.get().debug_messages[0].starts_with('failed to capture uncommitted diff: ')
		assert trace.get().debug_messages[1] == 'failed to capture editable context: editable failed'
		assert trace.get().diagnostic_limit == 100
		captured.drop()
	}
}

fn test_capture_estimated_and_formatted_size_boundaries() {
	for estimated in [65536, 65537] {
		trace := arc.new(TestTrace{})
		config := TestConfig{ old_text: '', new_text: 'x'.repeat(estimated), hunks: [DiffHunk{ old_bytes: OffsetRange{}, new_points: PointRange{ end: Point{ column: u32(estimated) } } }] }
		mut captured := captured_with(config, &trace, false) or { panic(err) }
		assert has_diff(&captured) == (estimated == 65536)
		assert trace.get().unified_calls.len == if estimated == 65536 { 1 } else { 0 }
		captured.drop()
	}
	for rendered in [65536, 65537] {
		trace := arc.new(TestTrace{})
		config := TestConfig{ new_text: 'n', old_text: 'o', unified: 'x'.repeat(rendered - 17) + '\n', hunks: [DiffHunk{ old_bytes: OffsetRange{ end: 1 }, new_points: PointRange{ end: Point{ column: 1 } } }] }
		mut captured := captured_with(config, &trace, false) or { panic(err) }
		assert has_diff(&captured) == (rendered == 65536)
		if rendered == 65536 {
			assert captured_text(&captured).len == 65536
		}
		assert trace.get().unified_calls.len == 1
		captured.drop()
	}
}

fn expired_snapshot() arc.Weak[SnapshotData] {
	value := snapshot('owned'.to_owned(), 1, none)
	weak := value.data.downgrade()
	alias := value.clone()
	assert *alias.text() == 'owned'
	return weak
}

fn expired_shared_error() arc.Weak[CaptureErrorData] {
	value := shared_capture_error('failure'.to_owned())
	weak := value.data.downgrade()
	alias := value.clone()
	assert arc.ptr_eq(&value.data, &alias.data)
	assert *alias.message() == 'failure'
	return weak
}

fn test_snapshot_and_shared_error_final_owner_expiry() {
	snapshot_weak := expired_snapshot()
	assert snapshot_weak.upgrade() == none
	error_weak := expired_shared_error()
	assert error_weak.upgrade() == none
}

fn dropped_pending_capture(trace &arc.Arc[TestTrace]) (arc.Weak[Project], arc.Weak[Event], arc.Weak[SnapshotData]) {
	host := fixture_host(TestConfig{}, trace)
	owner := fixture_project()
	project_weak := owner.downgrade()
	stored := fixture_event('root/a'.to_owned(), false)
	event_weak := stored.event.downgrade()
	selected := capture_prediction_context(owner, fixture_buffer(), Anchor{}, StoredEvents{ values: [stored] }, 'url'.to_owned(), 'rev'.to_owned(), fixture_job(trace, false), &host) or { panic(err) }
	assert selected.is_some()
	snapshot_weak := selected.pending[0].snapshot.data.downgrade()
	return project_weak, event_weak, snapshot_weak
}

fn test_dropping_pending_capture_releases_inputs_and_cancels_job() {
	trace := arc.new(TestTrace{})
	project_weak, event_weak, snapshot_weak := dropped_pending_capture(&trace)
	assert project_weak.upgrade() == none
	assert event_weak.upgrade() == none
	assert snapshot_weak.upgrade() == none
	assert trace.get().editable_runs == 0
	assert trace.get().job_closed == 1
	assert trace.get().job_dropped == 1
}
