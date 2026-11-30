// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

struct FixtureResource implements Copy {
	id   u64
	kind NativeKind
}

struct FixtureStep implements Owned, IClone {
	operation NativeOperation
	response  NativeReply
	resources []FixtureResource
	pending   int
	path      string
}

struct FixtureRecord implements Owned {
	operation NativeOperation
	path      string
	other     []string
	handles   []u64
	millis    u64
	options   OpenOptions
	data      []u8
	command   []CommandSpec
	policy    CancellationPolicy
}

__global (
	fixture_steps      = []FixtureStep{}
	fixture_records    = []FixtureRecord{}
	fixture_next       = 0
	fixture_ids        = map[u64]NativeKind{}
	fixture_release    = map[u64]int{}
	fixture_poll_count = map[u64]int{}
	fixture_active     = map[u64]int{}
	fixture_cancels    = []NativeOperation{}
	fixture_detaches   = []NativeOperation{}
	fixture_logs       = []string{}
	fixture_platform   = Platform.linux
)

fn fixture_handle(id u64, kind NativeKind) NativeHandle {
	assert id !in fixture_ids, 'duplicate native acquisition ${id}'
	fixture_ids[id] = kind
	return native_handle(id, kind, fixture_release_handle)
}

fn fixture_release_handle(kind NativeKind, id u64) {
	assert id in fixture_ids && fixture_ids[id] == kind
	fixture_release[id]++
	assert fixture_release[id] == 1, 'native double release ${id}'
}

fn fixture_new_watcher(_host &NativeHandle, kind WatcherKind, _executor &NativeHandle) NativeHandle {
	return fixture_handle(if kind == .native { u64(3) } else { u64(4) }, .watcher)
}

fn fixture_now(_host &NativeHandle) u64 { return 42 }

fn fixture_log(_host &NativeHandle, level string, message string) {
	fixture_logs << '${level}: ${message}'
}

fn fixture_parent(value &Path) PathChoice {
	text := value.raw
	if text.len == 0 || text == '/' { return PathChoice{} }
	cleaned := if text.ends_with('/') { text.trim_string_right('/') } else { text.clone() }
	if !cleaned.contains('/') { return PathChoice{ values: [path('')] } }
	prefix := cleaned.all_before_last('/')
	return PathChoice{ values: [path(if prefix.len == 0 { '/' } else { prefix.clone() })] }
}

fn fixture_join(base &Path, tail &Path) Path {
	if tail.encoding == .utf16 { return clone_path(tail) }
	if tail.raw.starts_with('/') || base.raw.len == 0 { return clone_path(tail) }
	if tail.raw.len == 0 { return clone_path(base) }
	return path(base.raw.trim_string_right('/') + '/' + tail.raw)
}

fn fixture_strip(value &Path, prefix &Path) PathChoice {
	if value.raw == prefix.raw { return PathChoice{ values: [path('')] } }
	start := prefix.raw.trim_string_right('/') + '/'
	if value.raw.starts_with(start) {
		return PathChoice{ values: [path(value.raw[start.len..].clone())] }
	}
	return PathChoice{}
}

fn fixture_name(value &Path) PathChoice {
	if value.raw == '' || value.raw == '/' { return PathChoice{} }
	return PathChoice{ values: [path(value.raw.all_after_last('/'))] }
}

fn fixture_relative(value &Path) bool {
	return !value.raw.starts_with('/') && !(value.encoding == .utf16 && value.wide.len > 1 && value.wide[1] == u16(`:`))
}

fn fixture_empty(value &Path) bool { return value.raw.len == 0 && value.wide.len == 0 }

fn fixture_display(value &Path) string { return value.raw.clone() }

fn fixture_debug(value &Path) string { return '"${value.raw}"' }

fn fixture_path_hooks() PathHooks {
	return PathHooks{ parent: fixture_parent, join: fixture_join, strip_prefix: fixture_strip, file_name: fixture_name, is_relative: fixture_relative, is_empty: fixture_empty, display: fixture_display, debug: fixture_debug }
}

fn fixture_reset(steps []FixtureStep, platform Platform) {
	for id, kind in fixture_ids {
		if id !in fixture_release { eprintln('unreleased ${kind} ${id}') }
	}
	assert fixture_release.len == fixture_ids.len
	fixture_steps.clear()
	for i in 0 .. steps.len { fixture_steps << steps[i].clone() }
	fixture_records.clear()
	fixture_next = 0
	fixture_ids = map[u64]NativeKind{}
	fixture_release = map[u64]int{}
	fixture_poll_count = map[u64]int{}
	fixture_active = map[u64]int{}
	fixture_cancels = []NativeOperation{}
	fixture_detaches = []NativeOperation{}
	fixture_logs = []string{}
	fixture_platform = platform
}

fn fixture_fs() Fs {
	return new_real_fs(Host{
		owner:                    fixture_handle(1, .host)
		platform:                 fixture_platform
		paths:                    fixture_path_hooks()
		begin:                    fixture_begin
		synchronous:              fixture_sync
		new_watcher:              fixture_new_watcher
		now_ns:                   fixture_now
		log:                      fixture_log
		unsupported_rename_codes: [
			38,
			95,
			22,
		]
	}, fixture_handle(2, .executor), []Path{})
}

fn fixture_record(request &NativeRequest) {
	mut ids := []u64{}
	for value in request.handles { ids << value.id }
	mut others := []string{}
	for value in request.other { others << value.raw.clone() }
	fixture_records << FixtureRecord{ operation: request.operation, path: request.path.raw.clone(), other: others, handles: ids, millis: request.millis, options: request.open_options, data: request.data.clone(), command: request.command.clone(), policy: request.cancellation }
}

fn fixture_begin(_host &NativeHandle, request &NativeRequest) NativeTicket {
	assert fixture_next < fixture_steps.len, 'unexpected native operation ${request.operation}'
	index := fixture_next
	fixture_next++
	assert fixture_steps[index].operation == request.operation, 'expected ${fixture_steps[index].operation}, got ${request.operation}'
	if fixture_steps[index].path.len > 0 {
		assert request.path.raw == fixture_steps[index].path
	}
	fixture_record(request)
	id := u64(1000 + index)
	fixture_active[id] = index
	return NativeTicket{ owner: fixture_handle(id, .operation), poll: fixture_poll, cancel: fixture_cancel }
}

fn fixture_poll(ticket &NativeHandle, _request &NativeRequest) NativeReply {
	index := fixture_active[ticket.id]
	polled := fixture_poll_count[ticket.id]
	fixture_poll_count[ticket.id] = polled + 1
	if fixture_steps[index].pending < 0 || polled < fixture_steps[index].pending {
		return NativeReply{ status: .pending }
	}
	step := fixture_steps[index].clone()
	return fixture_response(&step)
}

fn fixture_response(step &FixtureStep) NativeReply {
	reply := &step.response
	mut owners := []NativeHandle{}
	for spec in step.resources { owners << fixture_handle(spec.id, spec.kind) }
	return NativeReply{ status: reply.status, errors: reply.errors.clone(), handles: owners, paths: reply.paths.clone(), data: reply.data.clone(), text: reply.text.clone(), metadata: reply.metadata, boolean: reply.boolean, integer: reply.integer, upper: reply.upper, lower: reply.lower, wide: reply.wide.clone(), output: reply.output.clone(), entries: reply.entries.clone(), trash: reply.trash.clone(), done: reply.done }
}

fn fixture_cancel(_ticket &NativeHandle, request &NativeRequest) {
	if request.cancellation == .detach {
		fixture_detaches << request.operation
	} else {
		fixture_cancels << request.operation
	}
}

fn fixture_sync(host &NativeHandle, request &NativeRequest) NativeReply {
	ticket := fixture_begin(host, request)
	return ticket.poll(&ticket.owner, request)
}

fn fixture_done(task FsTask) TaskOutput {
	mut owned := task
	status := poll_task(mut owned)
	assert status != .pending
	return take_task_output(mut owned) or { panic(err) }
}

fn fixture_assert_finished() {
	assert fixture_next == fixture_steps.len
}

fn fixture_ready() NativeReply { return NativeReply{ status: .ready } }

fn fixture_error(kind ErrorKind) NativeReply {
	return NativeReply{ status: .failed, errors: [FsError{ kind: kind, message: 'injected ${kind}' }] }
}

fn fixture_file(id u64) []FixtureResource { return [FixtureResource{ id: id, kind: .file }] }

fn test_basic_create_options_and_native_scope_release() {
	eprintln('test_basic_create_options_and_native_scope_release')
	fixture_reset([FixtureStep{ operation: .open_file, response: fixture_ready(), resources: fixture_file(10) }], .linux)
	{
		fs := fixture_fs()
		p := path('/file')
		output := fixture_done(create_file(&fs, &p, CreateOptions{}))
		assert output.status == .ready
		assert fixture_records[0].options.create_new && !fixture_records[0].options.truncate
		assert 10 in fixture_release
		assert fs_strong_count(&fs) == 1
	}
	fixture_assert_finished()
	for id, kind in fixture_ids {
		if id !in fixture_release { eprintln('unreleased ${kind} ${id}') }
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_line_endings_bare_cr_chunk_boundaries_and_unicode_trim() {
	eprintln('test_line_endings_bare_cr_chunk_boundaries_and_unicode_trim')
	rope := RopeSnapshot{ chunks: ['a\r', '\nb\r\n', 'c\r\r\n', '\n'], byte_len: 13 }
	parts := chunks_with_line_ending(&rope, .unix)
	assert parts.join('') == 'a\r\nb\nc\r\n\n'
	text := '\u0085\u00a0\u2009 branch \u3000'
	assert rust_trim(&text) == 'branch'
	bytes := '\u00a0failed\u3000\r\n'.bytes()
	assert git_failure_message(&bytes) == 'failed'
	assert lossy_utf8(&[u8(0xf0), 0x80, 0x80, 0x80]) == '����'
	assert lossy_utf8(&[u8(0xe2), 0x82]) == '�'
	assert to_seconds_and_nanos_for_persistence(MTime{ before_epoch: true }) == none
	assert from_seconds_and_nanos(2, 1500000000) == MTime{ seconds: 3, nanos: 500000000 }
	assert trash_id_to_proto(trash_id_from_proto(u64(2) << 32 | 9)) == (u64(3) << 32 | 9)
}

fn test_lock_backoff_same_file_and_cancellation() {
	eprintln('test_lock_backoff_same_file_and_cancellation')
	fixture_reset([
		FixtureStep{ operation: .open_file, response: fixture_ready(), resources: fixture_file(10) },
		FixtureStep{ operation: .try_lock, response: fixture_error(.would_block) },
		FixtureStep{ operation: .timer, response: fixture_ready() },
		FixtureStep{ operation: .try_lock, response: fixture_error(.would_block) },
		FixtureStep{ operation: .timer, pending: -1 },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/lock')
		mut task := lock_file(&fs, &p, .exclusive)
		assert poll_task(mut task) == .pending
		assert fixture_records[2].millis == 5 && fixture_records[4].millis == 10
		assert fixture_records[1].handles == [u64(10)] && fixture_records[3].handles == [u64(10)]
		assert 10 !in fixture_release
	}
	assert fixture_cancels == [NativeOperation.timer]
	assert 10 in fixture_release
	assert fixture_release.len == fixture_ids.len
}

fn test_lock_guard_holds_acquired_file_until_result_drops() {
	eprintln('test_lock_guard_holds_acquired_file_until_result_drops')
	fixture_reset([
		FixtureStep{ operation: .open_file, response: fixture_ready(), resources: fixture_file(10) },
		FixtureStep{ operation: .try_lock, response: fixture_ready() },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/lock')
		{
			output := fixture_done(lock_file(&fs, &p, .shared))
			assert output.locks.len == 1
			assert file_lock_native_id(&output.locks[0]) == 10
			assert 10 !in fixture_release
		}
		assert 10 in fixture_release
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_rename_parent_atomic_unsupported_and_metadata_error_fallback() {
	eprintln('test_rename_parent_atomic_unsupported_and_metadata_error_fallback')
	fixture_reset([
		FixtureStep{ operation: .create_dir_all, path: '/dst', response: fixture_ready() },
		FixtureStep{ operation: .rename_no_replace, response: NativeReply{ status: .failed, errors: [FsError{ kind: .unsupported, os_code: 38, message: 'unsupported' }] } },
		FixtureStep{ operation: .metadata, path: '/dst/b', response: fixture_error(.other) },
		FixtureStep{ operation: .rename, response: fixture_ready() },
	], .linux)
	{
		fs := fixture_fs()
		source := path('/a')
		target := path('/dst/b')
		output := fixture_done(rename(&fs, &source, &target, RenameOptions{ create_parents: true }))
		assert output.status == .ready
	}
	fixture_assert_finished()
	assert fixture_release.len == fixture_ids.len
}

fn test_metadata_symlink_fallback_and_windows_junction_remove() {
	eprintln('test_metadata_symlink_fallback_and_windows_junction_remove')
	fixture_reset([
		FixtureStep{ operation: .symlink_metadata, response: NativeReply{ status: .ready, metadata: NativeMetadata{ inode: 7, is_symlink: true, is_file: true, len: 9, unix_mode: 0o755 } } },
		FixtureStep{ operation: .metadata, response: fixture_error(.not_a_directory) },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/link')
		result := fixture_done(metadata(&fs, &p))
		assert result.metadata[0].inode == 7 && result.metadata[0].is_symlink && result.metadata[0].is_executable
		assert fixture_logs.len == 1
	}
	fixture_reset([
		FixtureStep{ operation: .symlink_metadata, response: NativeReply{ status: .ready, metadata: NativeMetadata{ is_symlink: true } } },
		FixtureStep{ operation: .metadata, response: NativeReply{ status: .ready, metadata: NativeMetadata{ is_dir: true } } },
		FixtureStep{ operation: .open_file, response: fixture_ready(), resources: fixture_file(10) },
		FixtureStep{ operation: .windows_file_id, response: NativeReply{ status: .ready, upper: 1, lower: 2 } },
		FixtureStep{ operation: .windows_is_executable, response: NativeReply{ status: .ready, boolean: false } },
		FixtureStep{ operation: .remove_dir, response: fixture_error(.not_found) },
	], .windows)
	{
		fs := fixture_fs()
		p := path('/junction')
		result := fixture_done(remove_file(&fs, &p, RemoveOptions{}))
		assert result.status == .ready
	}
	assert fixture_release.len == fixture_ids.len
}

fn (step &FixtureStep) clone() FixtureStep {
	return FixtureStep{ operation: step.operation, response: clone_native_reply(&step.response), resources: step.resources.clone(), pending: step.pending, path: step.path.clone() }
}

fn test_save_chunk_write_flush_order_and_error_cleanup() {
	eprintln('test_save_chunk_write_flush_order_and_error_cleanup')
	fixture_reset([
		FixtureStep{ operation: .create_dir_all, response: fixture_ready() },
		FixtureStep{ operation: .open_file, response: fixture_ready(), resources: fixture_file(10) },
		FixtureStep{ operation: .write_all, response: fixture_ready() },
		FixtureStep{ operation: .write_all, response: fixture_ready() },
		FixtureStep{ operation: .write_all, response: fixture_ready() },
		FixtureStep{ operation: .flush, response: fixture_error(.other) },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/dir/file')
		rope := RopeSnapshot{ chunks: ['a\nb'], byte_len: 3 }
		result := fixture_done(save(&fs, &p, &rope, .windows))
		assert result.status == .failed
		assert fixture_records[2].data.bytestr() == 'a'
		assert fixture_records[3].data.bytestr() == '\r\n'
		assert fixture_records[4].data.bytestr() == 'b'
		assert 10 in fixture_release
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_atomic_write_windows_closes_file_before_replace_and_cleans_temp() {
	eprintln('test_atomic_write_windows_closes_file_before_replace_and_cleans_temp')
	fixture_reset([
		FixtureStep{ operation: .temp_dir, path: '/dir', response: NativeReply{ status: .ready, paths: [path('/dir/.tmp')] }, resources: [FixtureResource{ id: 10, kind: .temp_directory }] },
		FixtureStep{ operation: .open_file, path: '/dir/.tmp/temp_file', response: fixture_ready(), resources: fixture_file(11) },
		FixtureStep{ operation: .write_all, response: fixture_ready() },
		FixtureStep{ operation: .create_destination_new, response: fixture_error(.already_exists) },
		FixtureStep{ operation: .replace_file_windows, response: fixture_error(.other), pending: 1 },
	], .windows)
	{
		fs := fixture_fs()
		mut task := atomic_write(&fs, path('/dir/file'), 'content'.clone())
		assert poll_task(mut task) == .pending
		assert 11 in fixture_release && 10 !in fixture_release
		assert fixture_records[4].handles == [u64(10)]
		assert poll_task(mut task) == .failed
		result := take_task_output(mut task) or { panic(err) }
		assert result.errors.len == 1 && 10 in fixture_release
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_atomic_write_unix_persist_owns_temp_and_reader_cancel_owns_both() {
	eprintln('test_atomic_write_unix_persist_owns_temp_and_reader_cancel_owns_both')
	fixture_reset([
		FixtureStep{ operation: .temp_file, response: fixture_ready(), resources: [FixtureResource{ id: 10, kind: .temp_file }] },
		FixtureStep{ operation: .write_all, response: fixture_ready() },
		FixtureStep{ operation: .persist_temp, pending: -1 },
	], .linux)
	{
		fs := fixture_fs()
		mut task := atomic_write(&fs, path('/file'), 'text'.clone())
		assert poll_task(mut task) == .pending
		assert 10 !in fixture_release
	}
	assert 10 in fixture_release && fixture_cancels == [NativeOperation.persist_temp]
	fixture_reset([
		FixtureStep{ operation: .open_file, response: fixture_ready(), resources: fixture_file(11) },
		FixtureStep{ operation: .copy_reader, pending: -1 },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/file')
		input := AsyncReader{ owner: fixture_handle(10, .reader) }
		mut task := create_file_with(&fs, &p, input)
		assert poll_task(mut task) == .pending
		assert 10 !in fixture_release && 11 !in fixture_release
	}
	assert fixture_cancels == [NativeOperation.copy_reader]
	assert fixture_release.len == fixture_ids.len
}

fn fixture_trash_reply(name string) NativeReply {
	return NativeReply{ status: .ready, trash: [TrashItem{ id: path('trash-id'), name: path(name), original_parent: path('/original'), time_deleted: 999 }] }
}

fn test_trash_absolute_restore_detaches_and_slot_generations() {
	eprintln('test_trash_absolute_restore_detaches_and_slot_generations')
	fixture_reset([
		FixtureStep{ operation: .absolute_path, response: NativeReply{ status: .ready, paths: [path('/original/link')] } },
		FixtureStep{ operation: .trash_delete, response: fixture_trash_reply('link') },
		FixtureStep{ operation: .restore_detached, pending: -1 },
		FixtureStep{ operation: .restore_detached, response: fixture_ready() },
		FixtureStep{ operation: .absolute_path, response: NativeReply{ status: .ready, paths: [path('/original/next')] } },
		FixtureStep{ operation: .trash_delete, response: fixture_trash_reply('next') },
	], .linux)
	{
		fs := fixture_fs()
		p := path('link')
		trashed := fixture_done(trash(&fs, &p, RemoveOptions{ recursive: true }))
		id := trashed.trash_id or { panic('missing trash id') }
		assert id == TrashId{ index: 1, generation: 1 }
		original := original_path_for_trash_id(&fs, id)
		assert original.values[0].raw == '/original/link'
		{
			mut task := restore(&fs, id)
			assert poll_task(mut task) == .pending
		}
		assert fixture_detaches == [NativeOperation.restore_detached] && fixture_cancels.len == 0
		assert original_path_for_trash_id(&fs, id).values.len == 1
		restored := fixture_done(restore(&fs, id))
		assert restored.paths[0].raw == '/original/link'
		assert original_path_for_trash_id(&fs, id).values.len == 0
		duplicate := fixture_done(restore(&fs, id))
		assert duplicate.restore_errors[0].kind == .already_restored
		next := fixture_done(trash(&fs, &p, RemoveOptions{}))
		assert next.trash_id or { TrashId{} } == TrashId{ index: 1, generation: 3 }
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_git_init_ignores_exit_status_and_trims_unicode_branch() {
	eprintln('test_git_init_ignores_exit_status_and_trims_unicode_branch')
	fixture_reset([
		FixtureStep{ operation: .command_output, response: NativeReply{ status: .ready, output: [CommandOutput{ success: false, stdout: '\u00a0main\u3000'.bytes() }] } },
		FixtureStep{ operation: .command_output, response: NativeReply{ status: .ready, output: [CommandOutput{ success: false }] } },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/repo')
		result := fixture_done(git_init(&fs, &p, 'fallback'))
		assert result.status == .ready
		assert fixture_records[1].command[0].args == ['init', '-b', 'main']
	}
	assert fixture_release.len == fixture_ids.len
}

fn fixture_assert_job_events(events []JobEvent) {
	defer { drop_owned(events) }
	assert events.len == 3
	assert events[0].kind == .started && events[0].info[0].id == 0 && events[0].info[0].start_ns == 42
	assert events[1].kind == .updated && events[1].message == 'Receiving: 1'
	assert events[2].kind == .completed && events[2].id == 0
}

fn test_git_clone_progress_deduplicates_unicode_and_completes_on_error() {
	eprintln('test_git_clone_progress_deduplicates_unicode_and_completes_on_error')
	fixture_reset([
		FixtureStep{
			operation: .process_spawn
			response:  fixture_ready()
			resources: [
				FixtureResource{ id: 10, kind: .process },
				FixtureResource{ id: 11, kind: .stderr },
			]
		},
		FixtureStep{ operation: .process_stderr_read, response: NativeReply{ status: .ready, data: '\u00a0Receiving: 1\u3000\rReceiving: 1\n'.bytes() } },
		FixtureStep{ operation: .process_stderr_read, response: NativeReply{ status: .ready, done: true } },
		FixtureStep{ operation: .process_status, response: NativeReply{ status: .ready, boolean: false } },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/repo')
		url := 'source'.clone()
		receiver := subscribe_to_jobs(&fs)
		result := fixture_done(git_clone(&fs, &p, &url))
		assert result.status == .failed && result.errors[0].message == 'git clone failed: Receiving: 1'
		fixture_assert_job_events(take_job_events(&receiver))
		assert fixture_records[0].command[0].kill_on_drop && fixture_records[0].command[0].stderr_piped && fixture_records[0].command[0].stdout_null
		assert 10 in fixture_release && 11 in fixture_release
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_git_command_output_bias_and_timeout_cancellation() {
	eprintln('test_git_command_output_bias_and_timeout_cancellation')
	fixture_reset([
		FixtureStep{ operation: .command_output, response: NativeReply{ status: .ready, output: [CommandOutput{ success: true, stdout: 'ok'.bytes() }] } },
		FixtureStep{ operation: .timer, response: fixture_ready() },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/repo')
		git := path('/git')
		result := fixture_done(git_command(&fs, &git, &p, ['status']))
		assert result.text == 'ok'
		assert fixture_poll_count[1001] == 0 && fixture_cancels == [NativeOperation.timer]
	}
	fixture_reset([FixtureStep{ operation: .command_output, pending: -1 },
		FixtureStep{ operation: .timer, response: fixture_ready() }], .linux)
	{
		fs := fixture_fs()
		p := path('/repo')
		git := path('/git')
		result := fixture_done(git_command(&fs, &git, &p, ['status']))
		assert result.status == .failed && result.errors[0].kind == .timeout
		assert fixture_cancels == [NativeOperation.command_output]
		assert fixture_records[0].command[0].untrusted && fixture_records[0].command[0].kill_on_drop
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_case_probe_close_error_overrides_and_caches_true() {
	eprintln('test_case_probe_close_error_overrides_and_caches_true')
	fixture_reset([
		FixtureStep{ operation: .temp_dir, response: NativeReply{ status: .ready, paths: [path('/tmp/probe')] }, resources: [FixtureResource{ id: 10, kind: .temp_directory }] },
		FixtureStep{ operation: .open_file, path: '/tmp/probe/case_sensitivity_test.tmp', response: fixture_ready(), resources: fixture_file(11) },
		FixtureStep{ operation: .open_file, path: '/tmp/probe/CASE_SENSITIVITY_TEST.TMP', response: fixture_error(.already_exists) },
		FixtureStep{ operation: .close_temp_dir, response: fixture_error(.other) },
	], .linux)
	{
		fs := fixture_fs()
		first := fixture_done(is_case_sensitive(&fs))
		second := fixture_done(is_case_sensitive(&fs))
		assert first.boolean && second.boolean
		assert fixture_logs.len == 1 && fixture_logs[0].contains('falling back to true')
		assert fixture_next == 4
	}
	assert fixture_release.len == fixture_ids.len
}

fn fixture_dir_meta() NativeReply {
	return NativeReply{ status: .ready, metadata: NativeMetadata{ is_dir: true } }
}

fn fixture_regular_meta() NativeReply {
	return NativeReply{ status: .ready, metadata: NativeMetadata{ is_file: true } }
}

fn fixture_entry(name string) NativeReply {
	return NativeReply{ status: .ready, entries: [DirectoryEntry{ name: path(name) }] }
}

fn test_recursive_directory_depth_first_skips_entry_errors_and_dot_names() {
	eprintln('test_recursive_directory_depth_first_skips_entry_errors_and_dot_names')
	fixture_reset([
		FixtureStep{ operation: .symlink_metadata, path: '/src', response: fixture_dir_meta() },
		FixtureStep{ operation: .read_dir_open, response: fixture_ready(), resources: [FixtureResource{ id: 10, kind: .directory }] },
		FixtureStep{ operation: .read_dir_init, response: fixture_ready(), resources: [FixtureResource{ id: 11, kind: .directory }] },
		FixtureStep{ operation: .directory_next, response: fixture_entry('.') },
		FixtureStep{ operation: .directory_next, response: fixture_error(.other) },
		FixtureStep{ operation: .directory_next, response: fixture_entry('nested') },
		FixtureStep{ operation: .symlink_metadata, path: '/src/nested', response: fixture_dir_meta() },
		FixtureStep{ operation: .read_dir_open, response: fixture_ready(), resources: [FixtureResource{ id: 12, kind: .directory }] },
		FixtureStep{ operation: .read_dir_init, response: fixture_ready(), resources: [FixtureResource{ id: 13, kind: .directory }] },
		FixtureStep{ operation: .directory_next, response: fixture_entry('file') },
		FixtureStep{ operation: .symlink_metadata, path: '/src/nested/file', response: fixture_regular_meta() },
		FixtureStep{ operation: .directory_next, response: NativeReply{ status: .ready, done: true } },
		FixtureStep{ operation: .directory_next, response: fixture_entry('last') },
		FixtureStep{ operation: .symlink_metadata, path: '/src/last', response: fixture_regular_meta() },
		FixtureStep{ operation: .directory_next, response: NativeReply{ status: .ready, done: true } },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/src')
		result := fixture_done(read_dir_items(&fs, &p))
		assert result.items.len == 4
		assert result.items[0].path.raw == '/src' && result.items[0].is_dir
		assert result.items[1].path.raw == '/src/nested'
		assert result.items[2].path.raw == '/src/nested/file'
		assert result.items[3].path.raw == '/src/last'
	}
	fixture_assert_finished()
	assert fixture_release.len == fixture_ids.len
}

fn test_copy_recursive_ignores_directory_removal_failure() {
	eprintln('test_copy_recursive_ignores_directory_removal_failure')
	fixture_reset([
		FixtureStep{ operation: .symlink_metadata, path: '/src', response: fixture_dir_meta() },
		FixtureStep{ operation: .read_dir_open, response: fixture_ready(), resources: [FixtureResource{ id: 10, kind: .directory }] },
		FixtureStep{ operation: .read_dir_init, response: fixture_ready(), resources: [FixtureResource{ id: 11, kind: .directory }] },
		FixtureStep{ operation: .directory_next, response: NativeReply{ status: .ready, done: true } },
		FixtureStep{ operation: .symlink_metadata, path: '/dst', response: fixture_error(.not_found) },
		FixtureStep{ operation: .remove_dir_all, response: fixture_error(.other) },
		FixtureStep{ operation: .create_dir_all, path: '/dst', response: fixture_ready() },
	], .linux)
	{
		fs := fixture_fs()
		source := path('/src')
		target := path('/dst')
		result := fixture_done(copy_recursive(&fs, &source, &target, CopyOptions{}))
		assert result.status == .ready
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_current_path_windows_length_guards_and_repo_optional_binary() {
	eprintln('test_current_path_windows_length_guards_and_repo_optional_binary')
	fixture_reset([
		FixtureStep{ operation: .windows_final_path_size, response: NativeReply{ status: .ready, integer: 2 } },
		FixtureStep{
			operation: .windows_final_path
			response:  NativeReply{
				status:  .ready
				integer: 2
				wide:    [
					u16(0xd800),
					65,
				]
			}
		},
		FixtureStep{ operation: .open_repo, response: fixture_ready(), resources: [FixtureResource{ id: 11, kind: .repository }] },
	], .windows)
	{
		fs := fixture_fs()
		handle := FileHandle{ owner: fixture_handle(10, .file) }
		result := current_path(&fs, &handle) or { panic(err) }
		assert result.wide == [u16(0xd800), 65]
		dotgit := path('/repo/.git')
		repository := open_repo(&fs, &dotgit, []Path{}) or { panic(err) }
		assert repository.id == 11
		assert fixture_records[2].command.len == 0
	}
	assert fixture_release.len == fixture_ids.len
}

fn fixture_assert_completed_events(events []JobEvent) {
	defer { drop_owned(events) }
	assert events.len == 2 && events[0].kind == .started && events[1].kind == .completed
}

fn test_clone_cancellation_releases_child_and_prunes_dead_subscribers() {
	eprintln('test_clone_cancellation_releases_child_and_prunes_dead_subscribers')
	fixture_reset([
		FixtureStep{
			operation: .process_spawn
			response:  fixture_ready()
			resources: [
				FixtureResource{ id: 10, kind: .process },
				FixtureResource{ id: 11, kind: .stderr },
			]
		},
		FixtureStep{ operation: .process_stderr_read, pending: -1 },
	], .linux)
	{
		fs := fixture_fs()
		p := path('/repo')
		url := 'url'.clone()
		receiver := subscribe_to_jobs(&fs)
		{
			discarded := subscribe_to_jobs(&fs)
			assert discarded.core.strong_count() == 2
		}
		{
			mut task := git_clone(&fs, &p, &url)
			assert poll_task(mut task) == .pending
			assert 10 !in fixture_release && 11 !in fixture_release
		}
		fixture_assert_completed_events(take_job_events(&receiver))
		assert fixture_cancels == [NativeOperation.process_stderr_read]
		core := fs.core.get().subscribers.get()
		rlock core.state {
			assert core.state.senders.len == 1
		}
	}
	assert fixture_release.len == fixture_ids.len
}

fn test_watch_subscription_retains_fs_and_pending_watch_cancels() {
	eprintln('test_watch_subscription_retains_fs_and_pending_watch_cancels')
	fixture_reset([FixtureStep{
		operation: .watcher_watch
		response:  fixture_ready()
		resources: [
			FixtureResource{ id: 10, kind: .stream },
			FixtureResource{ id: 11, kind: .watcher },
		]
	}], .linux)
	{
		fs := fixture_fs()
		p := path('/root')
		{
			result := fixture_done(watch(&fs, &p, 30))
			assert result.watches.len == 1
			assert fs_strong_count(&fs) == 2
		}
		assert fs_strong_count(&fs) == 1 && 10 in fixture_release && 11 in fixture_release
	}
	fixture_reset([FixtureStep{ operation: .watcher_watch, pending: -1 }], .linux)
	{
		fs := fixture_fs()
		p := path('/root')
		{
			mut task := watch(&fs, &p, 30)
			assert poll_task(mut task) == .pending
			assert fs_strong_count(&fs) == 3
		}
		assert fs_strong_count(&fs) == 1
	}
	assert fixture_cancels == [NativeOperation.watcher_watch]
	assert fixture_release.len == fixture_ids.len
}
