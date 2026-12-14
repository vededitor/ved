module fswatcher

import sync.arc

struct BackendTestState {
mut:
	watches          []string
	unwatches        []string
	failures         map[string]WatchErrorKind
	unwatch_failure  bool
	clock            u64
	callbacks        []NotifyEvent
	queued           []EventResult
	diagnostics      []Diagnostic
	jobs             []arc.Weak[PollJob]
	existing         map[string]bool
	case_insensitive bool
	poll             bool
	signals          int
	timers           []u64
	blocking         int
	link             string
	canonical        string
	task_drops       arc.Atomic[u32]
}

fn release_test_state(id u64) {
	mut state := unsafe { &BackendTestState(voidptr(id)) }
	unsafe {
		state.watches.free()
		state.unwatches.free()
		state.failures.free()
		state.callbacks.free()
		state.queued.free()
		state.diagnostics.free()
		state.jobs.free()
		state.existing.free()
		state.timers.free()
		state.link.free()
		state.canonical.free()
	}
	state.task_drops.drop()
	unsafe { free(state) }
}

fn host_resource() arc.Arc[NativeResource] {
	state := &BackendTestState{ task_drops: arc.new_atomic(u32(0)) }
	return arc.new(NativeResource{ id: unsafe { u64(voidptr(state)) }, release: release_test_state })
}

fn host_backend_watch(resource &NativeResource, path &string, _ bool) OperationResult {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.watches << path.clone()
	if kind := state.failures[*path] {
		return OperationResult{ ok: false, failure: WatchFailure{ kind: kind, message: 'fixture watch failure' } }
	}
	return OperationResult{}
}

fn host_backend_unwatch(resource &NativeResource, path &string) OperationResult {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.unwatches << path.clone()
	if state.unwatch_failure {
		return OperationResult{ ok: false, failure: WatchFailure{ kind: .watch_not_found, message: 'already removed' } }
	}
	return OperationResult{}
}

fn host_callback(resource &NativeResource, event &NotifyEvent) ! {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.callbacks << event.clone()
}

fn fixture_callback(resource &arc.Arc[NativeResource]) Callback {
	return Callback(UserCallback{ resource: resource.clone(), call: host_callback })
}

fn host_clock(resource &NativeResource) u64 {
	state := unsafe { &BackendTestState(voidptr(resource.id)) }
	return state.clock
}

fn host_timer(resource &NativeResource, value u64) ! {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.timers << value
}

fn host_yield(_ &NativeResource) ! {}

fn host_spawn_dispatch(_ &NativeResource, _ arc.Arc[DispatchJob]) !Task {
	// Tests explicitly inject dispatch; this fixture does not start a worker.
	return Task{ resource: empty_resource() }
}

struct PollTaskPayload {
mut:
	job   arc.Arc[PollJob]
	drops arc.Atomic[u32]
}

fn release_poll_task(id u64) {
	mut payload := unsafe { &PollTaskPayload(voidptr(id)) }
	payload.job.drop()
	payload.drops.add(1)
	payload.drops.drop()
	unsafe { free(payload) }
}

fn host_spawn_poll(resource &NativeResource, job arc.Arc[PollJob]) !Task {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.jobs << job.downgrade()
	payload := &PollTaskPayload{ job: job, drops: state.task_drops.clone() }
	return Task{ resource: arc.new(NativeResource{ id: unsafe { u64(voidptr(payload)) }, release: release_poll_task }) }
}

fn host_blocking(resource &NativeResource, work BlockingWork) !BlockingReply {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.blocking++
	return work.execute()
}

fn host_event_send(resource &NativeResource, event EventResult) ! {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.queued << event
}

fn host_event_receive(resource &NativeResource) !EventResult {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	if state.queued.len == 0 { return error('closed fixture channel') }
	event := state.queued[0].clone()
	state.queued.delete(0)
	return event
}

fn host_event_try(resource &NativeResource) ?EventResult {
	return host_event_receive(resource) or { return none }
}

fn host_diagnostic(resource &NativeResource, diagnostic &Diagnostic) {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.diagnostics << diagnostic.clone()
}

fn host_rescan(_ &NativeResource, _ &NotifyEvent) ?string { return none }

fn host_signal(resource &NativeResource) ! {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	state.signals++
}

fn host_signal_receive(resource &NativeResource) ! {
	mut state := unsafe { &BackendTestState(voidptr(resource.id)) }
	if state.signals == 0 { return error('no fixture signal') }
	state.signals--
}

fn fixture_scheduler(resource &arc.Arc[NativeResource]) Scheduler {
	return Scheduler{ resource: resource.clone(), timer: host_timer, spawn_dispatch: host_spawn_dispatch, spawn_poll: host_spawn_poll, run_blocking: host_blocking, yield_now: host_yield, now: host_clock }
}

fn fixture_services(resource &arc.Arc[NativeResource], platform Platform) OsServices {
	return OsServices{ scheduler: fixture_scheduler(resource), channel: EventChannel{ resource: resource.clone(), send: host_event_send, receive: host_event_receive, try_receive: host_event_try }, diagnostics: Diagnostics{ resource: resource.clone(), record: host_diagnostic, rescan: host_rescan }, factory: placeholder_backend_factory(), rules: PathRules{ platform: platform }, probe: SystemProbe{ environment: host_no_environment } }
}

fn fixture_watcher(resource &arc.Arc[NativeResource], kind OsWatcherKind, platform Platform) OsWatcher {
	return with_backend(kind, fixture_services(resource, platform), Backend{ resource: resource.clone(), watch: host_backend_watch, unwatch: host_backend_unwatch }) or { panic(err) }
}

fn host_fs_exists(resource &NativeResource, path &string) !bool {
	state := unsafe { &BackendTestState(voidptr(resource.id)) }
	return state.existing[*path]
}

fn host_fs_case(resource &NativeResource, _ &string) !bool {
	state := unsafe { &BackendTestState(voidptr(resource.id)) }
	return !state.case_insensitive
}

fn host_fs_poll(resource &NativeResource, _ &string) !bool {
	state := unsafe { &BackendTestState(voidptr(resource.id)) }
	return state.poll
}

fn host_fs_link(resource &NativeResource, _ &string) !string {
	state := unsafe { &BackendTestState(voidptr(resource.id)) }
	if state.link == '' { return error('not a symlink') }
	return state.link.clone()
}

fn host_fs_canonical(resource &NativeResource, _ &string) !string {
	state := unsafe { &BackendTestState(voidptr(resource.id)) }
	if state.canonical == '' { return error('no canonical fixture') }
	return state.canonical.clone()
}

fn host_fs_telemetry(_ &NativeResource, _ &string) {}

fn fixture_fs(resource &arc.Arc[NativeResource], fake bool) FileSystem {
	return FileSystem{ resource: resource.clone(), path_exists: host_fs_exists, case_sensitive: host_fs_case, requires_poll: host_fs_poll, read_link: host_fs_link, canonicalize: host_fs_canonical, telemetry_poll: host_fs_telemetry, is_fake: fake }
}

fn fixture_pending(resource &arc.Arc[NativeResource]) PendingEvents {
	return new_pending_events(SignalChannel{ resource: resource.clone(), send: host_signal, receive: host_signal_receive }, PathRules{ platform: .linux })
}

fn fixture_fs_watcher(resource &arc.Arc[NativeResource], fake bool) FsWatcher {
	return new_fs_watcher(fixture_watcher(resource, .native, .linux), fixture_watcher(resource, .poll, .linux), fixture_fs(resource, fake), fixture_scheduler(resource), fixture_pending(resource), SystemProbe{ environment: host_no_environment })
}

fn host_no_environment(_ &string) ?string { return none }

fn test_recursive_coverage_promotes_shallowest_and_retains_failed_parent() {
	path_arg_1 := '/root'
	path_arg_2 := '/root/a'
	path_arg_3 := '/root/a/deep'

	resource := host_resource()
	mut state := unsafe { &BackendTestState(voidptr(resource.get().id)) }
	watcher := fixture_watcher(&resource, .poll, .linux)
	parent := (watcher.add(path_arg_1, false, fixture_callback(&resource)) or { panic(err) }).id or { panic('missing id') }
	child := (watcher.add(path_arg_2, false, fixture_callback(&resource)) or { panic(err) }).id or { panic('missing id') }
	deep := (watcher.add(path_arg_3, false, fixture_callback(&resource)) or { panic(err) }).id or { panic('missing id') }
	assert state.watches == [path_arg_1]
	state.failures[path_arg_2] = .other
	watcher.remove(parent)
	assert state.unwatches.len == 0
	assert state.watches == [path_arg_1, path_arg_2]
	state.failures.delete(path_arg_2)
	watcher.remove(child)
	assert state.watches == [path_arg_1, path_arg_2, path_arg_3]
	assert state.unwatches == [path_arg_1]
	watcher.remove(deep)
	assert state.unwatches == [path_arg_1, path_arg_3]
}

fn test_native_staleness_dedup_callbacks_and_watch_limit_retry() {
	path_arg_1 := '/root'
	path_arg_2 := '/root/child'
	path_arg_3 := '/limited'
	path_arg_4 := '/other'

	resource := host_resource()
	mut state := unsafe { &BackendTestState(voidptr(resource.get().id)) }
	watcher := fixture_watcher(&resource, .native, .linux)
	watcher.add(path_arg_1, false, fixture_callback(&resource)) or { panic(err) }
	watcher.add(path_arg_2, false, fixture_callback(&resource)) or { panic(err) }
	watcher.dispatch(EventResult{ event: NotifyEvent{ kind: .rename, paths: [
		path_arg_1,
		path_arg_2,
	] } }) or { panic(err) }
	assert state.callbacks.len == 2
	watcher.add(path_arg_2, false, fixture_callback(&resource)) or { panic(err) }
	assert state.unwatches == [path_arg_2]
	assert state.watches == [path_arg_1, path_arg_2, path_arg_2]
	state.failures[path_arg_3] = .max_files_watch
	first := watcher.add(path_arg_3, false, fixture_callback(&resource)) or { panic(err) }
	assert first.id == none
	state.failures.delete(path_arg_3)
	skipped := watcher.add(path_arg_4, false, fixture_callback(&resource)) or { panic(err) }
	assert skipped.id == none && path_arg_4 !in state.watches
	state.clock = 5000
	retried := watcher.add(path_arg_3, false, fixture_callback(&resource)) or { panic(err) }
	assert retried.id != none
	state.unwatch_failure = true
	watcher.remove(retried.id or { panic('missing id') })
}

fn test_pending_registration_cancel_and_worker_execution() {
	path_arg_1 := '/created'
	path_arg_2 := '/cancelled'

	resource := host_resource()
	mut state := unsafe { &BackendTestState(voidptr(resource.get().id)) }
	watcher := fixture_fs_watcher(&resource, false)
	watcher.add(path_arg_1) or { panic(err) }
	watcher.add(path_arg_1) or { panic(err) }
	assert state.jobs.len == 1
	job := state.jobs[0].upgrade() or { panic('lost poll task') }
	assert !(job.get().poll_once() or { panic(err) })
	state.existing[path_arg_1] = true
	assert job.get().poll_once() or { panic(err) }
	assert state.blocking == 2
	assert state.watches == [path_arg_1]
	assert state.task_drops.load() == 1
	queued := watcher.owner.get().pending.take()
	assert queued.len == 1 && queued[0].kind == ?PathEventKind(.created)
	watcher.add(path_arg_2) or { panic(err) }
	assert state.jobs.len == 2
	watcher.remove(path_arg_2) or { panic(err) }
	assert state.jobs[1].upgrade() == none
	assert state.task_drops.load() == 2
	watcher.remove(path_arg_1) or { panic(err) }
	assert state.unwatches == [path_arg_1]
}

fn test_rescan_coalescing_root_filter_and_event_order() {
	path_arg_1 := '/a'
	path_arg_2 := '/a/child'
	path_arg_3 := '/a/ordinary'
	path_arg_4 := '/a/child/deep'
	path_arg_5 := '/a/new'
	path_arg_6 := '/Root'
	path_arg_7 := '/ROOT/a'
	path_arg_8 := '/outside'
	path_arg_9 := '/same'

	rules := PathRules{ platform: .linux }
	mut pending := [PathEvent{ path: path_arg_1, kind: .changed },
		PathEvent{ path: path_arg_2, kind: .rescan }, PathEvent{ path: path_arg_3, kind: .changed }]
	assert !enqueue_path_events(mut pending, [
		PathEvent{ path: path_arg_1, kind: .rescan },
		PathEvent{ path: path_arg_4, kind: .rescan },
	], &rules)
	assert pending.len == 2
	assert pending[0].path == path_arg_1 && pending[0].kind == ?PathEventKind(.rescan)
	assert pending[1].path == path_arg_3 && pending[1].kind == ?PathEventKind(.changed)
	assert !enqueue_path_events(mut pending, [PathEvent{ path: path_arg_5, kind: .rescan }], &rules)
	assert pending.len == 2
	mut rooted := []PathEvent{}
	assert push_notify_event(mut rooted, path_arg_6, true, path_arg_6, &NotifyEvent{
		kind:   .modify
		paths:  [
			path_arg_7,
			path_arg_8,
		]
		rescan: true
	}, &rules) or { panic(err) }
	assert rooted.len == 1 && rooted[0].path == path_arg_7
	rooted.clear()
	assert push_notify_event(mut rooted, path_arg_6, false, path_arg_6, &NotifyEvent{ rescan: true }, &rules) or { panic(err) }
	assert rooted[0].path == path_arg_6 && rooted[0].kind == ?PathEventKind(.rescan)
	mut duplicate := []PathEvent{}
	enqueue_path_events(mut duplicate, [PathEvent{ path: path_arg_9, kind: .changed },
		PathEvent{ path: path_arg_9, kind: .created }, PathEvent{ path: path_arg_9, kind: .removed }], &rules)
	assert duplicate[0].kind == ?PathEventKind(.removed)
}

fn test_dispatch_batch_bounds_overflow_dedup_and_access_filter() {
	path_arg_1 := '/root'
	path_arg_2 := '/root/file'
	path_arg_3 := '/root/subtree'

	resource := host_resource()
	mut state := unsafe { &BackendTestState(voidptr(resource.get().id)) }
	watcher := fixture_watcher(&resource, .native, .linux)
	watcher.add(path_arg_1, false, fixture_callback(&resource)) or { panic(err) }
	sink := watcher.event_sink()
	sink.send(EventResult{ event: NotifyEvent{ kind: .access, paths: [path_arg_1] } })
	assert state.queued.len == 0
	for _ in 0 .. 5 { sink.send(EventResult{ event: NotifyEvent{ rescan: true } }) }
	for _ in 0 .. 260 {
		sink.send(EventResult{ event: NotifyEvent{ kind: .modify, paths: [path_arg_2] } })
	}
	inner := watcher.inner.get()
	job := DispatchJob{ kind: .native, state: inner.state.clone(), channel: inner.channel.clone(), scheduler: inner.scheduler.clone(), rules: inner.rules, diagnostics: inner.diagnostics.clone() }
	first := host_event_receive(resource.get()) or { panic(err) }
	job.dispatch_batch(first) or { panic(err) }
	assert state.callbacks.len == 252
	assert state.queued.len == 9
	sink.send(EventResult{ event: NotifyEvent{ paths: [path_arg_3], rescan: true } })
	assert state.diagnostics.len == 268
}

fn test_path_identity_depths_and_owner_retention() {
	path_arg_1 := '/a//b/./'
	path_arg_2 := '/a/b'
	path_arg_3 := '/A/B/'
	path_arg_4 := '/a/bad'
	path_arg_5 := '/a/../b'
	path_arg_6 := '/a'
	path_arg_7 := './a'
	path_arg_8 := r'C:\a\\b\.'
	path_arg_9 := r'C:\a\b'
	path_arg_10 := r'c:\a\b'
	path_arg_11 := 'C:/a/b'
	path_arg_12 := '/A/B'
	path_arg_13 := '/a/b/file'
	path_arg_14 := '/survives'

	rules := PathRules{ platform: .linux }
	left := exact(path_arg_1, &rules)
	right := exact(path_arg_2, &rules)
	assert key_equal(&left, &right)
	fold := folded(path_arg_3, &rules) or { panic(err) }
	assert fold.path == path_arg_2 && !key_equal(&left, &fold)
	assert !rules.under(path_arg_4, path_arg_2)
	assert rules.under(path_arg_5, path_arg_6)
	assert exact(path_arg_7, &rules).path == path_arg_7
	windows := PathRules{ platform: .windows }
	assert exact(path_arg_8, &windows).path == path_arg_9
	assert exact(path_arg_10, &windows).path == exact(path_arg_11, &windows).path
	mut paths := WatchPaths{}
	paths.insert(exact(path_arg_6, &rules), PathRegistrationState{ path: path_arg_6, watched: true, watcher_ids: [u32(1)] }, &rules)
	paths.insert(folded(path_arg_12, &rules) or { panic(err) }, PathRegistrationState{ path: path_arg_12, watched: true, watcher_ids: [u32(2)] }, &rules)
	mut ids := []u32{}
	paths.watcher_ids_covering(path_arg_13, mut ids, &rules) or { panic(err) }
	assert ids == [u32(1), 2]
	assert paths.exact_depths[2] == 1 && paths.folded_depths[3] == 1
	removed_key := exact(path_arg_6, &rules)
	paths.remove(&removed_key, &rules) or { panic('missing path') }
	assert paths.exact_depths.len == 0
	mut retained := []EventSink{}
	resource := host_resource()
	{
		watcher := fixture_watcher(&resource, .poll, .linux)
		retained << watcher.event_sink()
	}
	retained[0].send(EventResult{ event: NotifyEvent{ kind: .create, paths: [path_arg_14] } })
	state := unsafe { &BackendTestState(voidptr(resource.get().id)) }
	assert state.queued.len == 1
}

fn probe_environment(name &string) ?string {
	return match *name {
		'ZED_FILE_WATCHER_POLL_MS' { '499'.clone() }
		'ZED_NATIVE_WATCH_LIMIT_COOLDOWN_SECONDS' { '+999'.clone() }
		'WSL_DISTRO_NAME' { 'Ubuntu'.clone() }
		else { none }
	}
}

fn probe_text(path &string) !string {
	if *path == '/proc/self/mountinfo' {
		return '1 0 0:1 / / rw - ext4 root rw\n2 1 0:2 / /mnt/data rw - fuse.virtiofs host rw\n3 2 0:3 / /mnt/data/remote rw - fuse.sshfs remote rw\n4 1 0:4 / /space\\040dir rw - virtiofs host rw\n'
	}
	return 'Linux Microsoft WSL2'
}

fn probe_fuse(_ &string) !u64 { return 0x65735546 }

fn probe_ext4(_ &string) !u64 { return 0xef53 }

fn probe_insensitive(_ &string) !int { return 0 }

fn probe_error(_ &string) !int { return -1 }

fn test_platform_probe_fallbacks_mount_precedence_and_clamps() {
	path_arg_1 := '/mnt/data/path'
	path_arg_2 := '/mnt/database/path'
	path_arg_3 := '/mnt/data/remote/path'
	path_arg_4 := '/space dir/file'
	path_arg_5 := 'bad\x00path'
	path_arg_6 := '/mnt/c/path'
	path_arg_7 := '/mnt/cd/path'
	path_arg_8 := '/x'

	probe := SystemProbe{ platform: .linux, environment: probe_environment, read_text: probe_text, statfs_type: probe_fuse, case_sensitivity: probe_insensitive }
	assert poll_interval(&probe) == 500 && native_watch_limit_cooldown(&probe) == 300
	assert is_virtiofs(path_arg_1, &probe)
	assert !is_virtiofs(path_arg_2, &probe)
	assert !is_virtiofs(path_arg_3, &probe)
	assert is_virtiofs(path_arg_4, &probe)
	assert !detect_requires_poll_watcher_linux(path_arg_1, &probe)
	assert detect_requires_poll_watcher_linux(path_arg_3, &probe)
	assert !detect_requires_poll_watcher_linux(path_arg_5, &probe)
	assert is_wsl_drvfs_path(path_arg_6, &probe)
	assert !is_wsl_drvfs_path(path_arg_7, &probe)
	assert case_insensitive_path_macos(path_arg_8, &probe)
	error_probe := SystemProbe{ case_sensitivity: probe_error }
	assert !case_insensitive_path_macos(path_arg_8, &error_probe)
	assert !case_insensitive_path_linux(path_arg_8) && case_insensitive_path_windows(path_arg_8)
	assert is_max_files_watch_error(&WatchFailure{ kind: .max_files_watch })
	assert !is_max_files_watch_error(&WatchFailure{ kind: .max_files_watch, notify: false })
}

fn test_symlink_stream_retains_watcher_and_batches_events() {
	path_arg_1 := '/dir/link'
	path_arg_2 := '/target/file'
	path_arg_3 := '/target'

	resource := host_resource()
	mut state := unsafe { &BackendTestState(voidptr(resource.get().id)) }
	state.existing[path_arg_1] = true
	state.existing[path_arg_2] = true
	state.existing[path_arg_3] = true
	state.link = '../target/file'
	state.canonical = path_arg_2
	session := watch(fixture_fs(&resource, true), fixture_watcher(&resource, .native, .linux), fixture_watcher(&resource, .poll, .linux), fixture_scheduler(&resource), SignalChannel{ resource: resource.clone(), send: host_signal, receive: host_signal_receive }, path_arg_1, 25, PathRules{ platform: .linux }, SystemProbe{ environment: host_no_environment })
	assert state.watches == [path_arg_1, path_arg_2, path_arg_3]
	session.watcher.owner.get().pending.push([PathEvent{ path: path_arg_2, kind: .changed }])
	events := session.stream.next() or { panic(err) }
	assert events.len == 1 && events[0].path == path_arg_2
	assert state.timers == [u64(25)]
}
