module gpuiexecutor

import modules.gpui.platformscheduler { NativeHandle, empty_handle }
import sync.arc

#include <pthread.h>

fn C.pthread_self() uint

@[heap]
struct Events {
mut:
	routes        []Route
	priorities    []Priority
	waits         int
	detaches      int
	cancels       int
	scope_runs    int
	scope_cancels int
	scope_waits   int
	scope_joins   int
	fail_scope    bool
	ready         int
	timers        int
	clock         i64
	cpu           int
	parking       bool
	queued        int
	idle          int
	idle_timeout  i64
	local         int
	session       u64
	sent          int
	location      string
	backtrace     bool
	allow_session bool
	captured      string
	defer_scope   bool
	capture_log   []string
}

struct MockTask {
	events    arc.Arc[Events]
	completed arc.Atomic[bool]
}

fn (task &MockTask) wait() !Output {
	mut events := unsafe { task.events.get() }
	events.waits++
	task.completed.store(true)
	return Output{empty_handle()}
}

fn (task &MockTask) detach() {
	mut events := unsafe { task.events.get() }
	events.detaches++
	task.completed.store(true)
}

fn (task &MockTask) cancel_and_join() {
	if !task.completed.swap(true) {
		mut events := unsafe { task.events.get() }
		events.cancels++
	}
}

fn (task &MockTask) log_tracked(location &string, backtrace bool) Future {
	mut events := unsafe { task.events.get() }
	events.location = location.clone()
	events.backtrace = backtrace
	task.completed.store(true)
	return empty_future()
}

struct MockScope {
	events arc.Arc[Events]
}

fn (_ &MockScope) spawn(work &ScopeWork, _ Priority) { work.run() or { panic(err) } }

fn (scope &MockScope) wait_all() ! {
	mut events := unsafe { scope.events.get() }
	events.scope_waits++
	if events.fail_scope { return error('scope failed') }
}

fn (scope &MockScope) cancel_and_join() {
	mut events := unsafe { scope.events.get() }
	events.scope_joins++
}

@[heap]
struct PendingScopeJobs {
mut:
	values []&ScopeWork
}

struct DelayedScope {
	events  arc.Arc[Events]
	pending arc.Arc[PendingScopeJobs]
}

fn (scope &DelayedScope) spawn(job &ScopeWork, _ Priority) {
	mut pending := unsafe { scope.pending.get() }
	// This native-adapter mock retains the exact borrowed wrapper address, then
	// releases it synchronously in wait/cancel_and_join, as the host contract requires.
	unsafe { pending.values << job }
}

fn (scope &DelayedScope) wait_all() ! {
	mut pending := unsafe { scope.pending.get() }
	for i in 0 .. pending.values.len { pending.values[i].run()! }
	pending.values.clear()
	mut events := unsafe { scope.events.get() }
	events.scope_waits++
}

fn (scope &DelayedScope) cancel_and_join() {
	mut pending := unsafe { scope.pending.get() }
	pending.values.clear()
	mut events := unsafe { scope.events.get() }
	events.scope_joins++
}

struct MockScheduler {
	events arc.Arc[Events]
	test   bool
}

fn (scheduler &MockScheduler) spawn(_ Future, priority Priority, route Route, _ ?i64, _ bool) Task {
	mut events := unsafe { scheduler.events.get() }
	events.routes << route
	events.priorities << priority
	return new_task(MockTask{scheduler.events.clone(), arc.new_atomic(false)})
}

fn (scheduler &MockScheduler) ready() Task {
	mut events := unsafe { scheduler.events.get() }
	events.ready++
	return new_task(MockTask{scheduler.events.clone(), arc.new_atomic(true)})
}

fn (scheduler &MockScheduler) timer(_ i64) Future {
	mut events := unsafe { scheduler.events.get() }
	events.timers++
	return empty_future()
}

fn (scheduler &MockScheduler) now() i64 { return scheduler.events.get().clock }

fn (scheduler &MockScheduler) block(future Future, timeout ?i64, allow_session bool) BlockResult {
	mut events := unsafe { scheduler.events.get() }
	events.allow_session = allow_session
	if timeout != none { return BlockResult{ pending: [future] } }
	return BlockResult{ completed: true, outputs: [Output{empty_handle()}] }
}

fn (scheduler &MockScheduler) create_scope() ScopeBackend {
	if scheduler.events.get().defer_scope {
		return DelayedScope{scheduler.events.clone(), arc.new(PendingScopeJobs{})}
	}
	return MockScope{scheduler.events.clone()}
}

fn (scheduler &MockScheduler) is_test() bool { return scheduler.test }

fn (_ &MockScheduler) clone_local() NativeHandle { return empty_handle() }

fn (_ &MockScheduler) clone_background() NativeHandle { return empty_handle() }

fn (_ &MockScheduler) to_send() NativeHandle { return empty_handle() }

fn (scheduler &MockScheduler) spawn_with_local_dispatch(future Future, dispatch LocalDispatch) Task {
	dispatch.dispatch(LocalRunnable{future.value.clone()})
	return scheduler.spawn(empty_future(), .medium, .foreground, none, false)
}

fn (scheduler &MockScheduler) spawn_send(future Future, handle &NativeHandle) Task {
	assert handle.resource.strong_count() == 1
	mut events := unsafe { scheduler.events.get() }
	events.sent++
	return scheduler.spawn(future, .medium, .foreground, none, false)
}

fn (scheduler &MockScheduler) spawn_send_with_local_dispatch(future Future, handle &NativeHandle, dispatch LocalDispatch) Task {
	assert handle.resource.strong_count() == 1
	mut events := unsafe { scheduler.events.get() }
	events.sent++
	return scheduler.spawn_with_local_dispatch(future, dispatch)
}

fn (scheduler &MockScheduler) spawn_with_idle_dispatch(future Future, dispatch IdleDispatch) Task {
	dispatch.dispatch(LocalRunnable{future.value.clone()})
	return scheduler.spawn(empty_future(), .low, .idle, none, false)
}

fn (scheduler &MockScheduler) schedule_local(session_id u64, _ LocalRunnable) {
	mut events := unsafe { scheduler.events.get() }
	events.local++
	events.session = session_id
}

struct MockDispatcher {
	events    arc.Arc[Events]
	test      bool
	thread_id uint
}

fn (dispatcher &MockDispatcher) is_main_thread() bool {
	return C.pthread_self() == dispatcher.thread_id
}

fn (dispatcher &MockDispatcher) is_test() bool { return dispatcher.test }

fn (_ &MockDispatcher) prevent_app_nap(_ &string) NativeHandle { return empty_handle() }

fn (_ &MockDispatcher) idle_time_remaining() ?i64 { return i64(11) }

fn (_ &MockDispatcher) simulate_random_delay() Future { return empty_future() }

fn (dispatcher &MockDispatcher) advance_clock(duration i64) {
	mut events := unsafe { dispatcher.events.get() }
	events.clock += duration
}

fn (_ &MockDispatcher) tick() bool { return true }

fn (_ &MockDispatcher) run_until_parked() {}

fn (dispatcher &MockDispatcher) allow_parking() {
	mut events := unsafe { dispatcher.events.get() }
	events.parking = true
}

fn (dispatcher &MockDispatcher) forbid_parking() {
	mut events := unsafe { dispatcher.events.get() }
	events.parking = false
}

fn (_ &MockDispatcher) set_block_on_ticks(_ int, _ int) {}

fn (_ &MockDispatcher) rng() NativeHandle { return empty_handle() }

fn (dispatcher &MockDispatcher) num_cpus_override() ?int {
	if dispatcher.events.get().cpu == 0 { return none }
	return dispatcher.events.get().cpu
}

fn (dispatcher &MockDispatcher) set_num_cpus(count int) {
	mut events := unsafe { dispatcher.events.get() }
	events.cpu = count
}

fn (_ &MockDispatcher) parking_log_enabled() bool { return false }

fn (_ &MockDispatcher) test_session_id() u64 { return 23 }

fn (_ &MockDispatcher) profiler_enabled() bool { return true }

fn (dispatcher &MockDispatcher) profiler_queued() {
	mut events := unsafe { dispatcher.events.get() }
	events.queued++
}

fn (dispatcher &MockDispatcher) dispatch_idle(_ LocalRunnable, timeout ?i64) {
	mut events := unsafe { dispatcher.events.get() }
	events.idle++
	events.idle_timeout = timeout or { -1 }
}

struct MockFactory {
	events arc.Arc[Events]
}

fn (factory &MockFactory) background(_ &DispatcherBackend, test bool) SchedulerBackend {
	return MockScheduler{factory.events.clone(), test}
}

fn (factory &MockFactory) foreground(_ &DispatcherBackend, test bool) SchedulerBackend {
	return MockScheduler{factory.events.clone(), test}
}

fn test_background_routes_timer_and_test_configuration() {
	events := arc.new(Events{})
	factory := ExecutorFactory(MockFactory{events.clone()})
	executor := new_background(MockDispatcher{events.clone(), true, C.pthread_self()}, &factory)
	executor.spawn_with_priority(.realtime_audio, empty_future()).detach()
	executor.spawn(empty_future()).detach()
	executor.timer(0).detach()
	executor.timer(100).detach()
	assert events.get().routes == [Route.realtime, .background, .background]
	assert events.get().ready == 1 && events.get().timers == 1
	assert executor.num_cpus() == 4
	executor.set_num_cpus(6)
	assert executor.num_cpus() == 6
	executor.advance_clock(10)
	assert executor.now() == 10
	executor.allow_parking()
	assert events.get().parking
	executor.forbid_parking()
	assert !events.get().parking
	assert executor.tick() && executor.is_test() && executor.is_main_thread()
}

fn submit_on_worker(sender SendForegroundExecutor) Task { return sender.spawn(empty_future()) }

fn test_foreground_session_send_handle_and_ignored_priority() {
	events := arc.new(Events{})
	factory := ExecutorFactory(MockFactory{events.clone()})
	executor := new_foreground(MockDispatcher{events.clone(), true, C.pthread_self()}, &factory)
	executor.spawn_with_priority(.realtime_audio, empty_future()).detach()
	worker := spawn submit_on_worker(executor.to_send())
	worker.wait().detach()
	assert events.get().local == 2 && events.get().session == 23
	assert events.get().sent == 1
	assert executor.inner.strong_count() == 1
	assert events.get().priorities == [Priority.medium, .medium]
	result := executor.block_test(empty_future()) or { panic(err) }
	assert events.get().allow_session
	assert result.value.resource.strong_count() == 1
	pending := executor.block_with_timeout(1, empty_future())
	assert !pending.completed && pending.pending.len == 1
}

fn test_idle_dispatch_profiles_only_platform_executor() {
	events := arc.new(Events{})
	factory := ExecutorFactory(MockFactory{events.clone()})
	executor := new_foreground(MockDispatcher{events.clone(), false, C.pthread_self()}, &factory)
	executor.spawn_when_idle(i64(20), empty_future()).detach()
	assert events.get().queued == 1 && events.get().idle == 1 && events.get().idle_timeout == 20
	test_executor := new_foreground(MockDispatcher{events.clone(), true, C.pthread_self()}, &factory)
	test_executor.spawn_when_idle(none, empty_future()).detach()
	assert events.get().queued == 1 && events.get().idle == 2
	assert (executor.idle_time_remaining() or { panic('missing idle budget') }) == 11
}

struct Work {
	events arc.Arc[Events]
}

fn (work &Work) run() ! {
	mut events := unsafe { work.events.get() }
	events.scope_runs++
}

fn (work &Work) cancel() {
	mut events := unsafe { work.events.get() }
	events.scope_cancels++
}

fn unfinished_scope(executor BackgroundExecutor, events &arc.Arc[Events]) {
	anchor := ScopeAnchor{}
	empty := executor.scoped_priority(.high, &anchor, []ScopedJob[Work]{})
	scope := scope_spawn(empty, ScopedJob{ work: Work{events.clone()}, anchor: &anchor })
	_ = &scope
}

fn started_scope(executor &BackgroundExecutor, events &arc.Arc[Events]) {
	anchor := ScopeAnchor{}
	mut scope := executor.scoped_priority(.high, &anchor, [ScopedJob{ work: Work{events.clone()}, anchor: &anchor }])
	assert scope.num_cpus() == 4
	scope.start()
	scope.start()
}

fn test_scoped_owned_tasks_borrow_marker_and_join_before_drop() {
	events := arc.new(Events{})
	factory := ExecutorFactory(MockFactory{events.clone()})
	executor := new_background(MockDispatcher{events.clone(), true, C.pthread_self()}, &factory)
	anchor := ScopeAnchor{}
	baseline := events.strong_count()
	complete := executor.scoped(&anchor, [
		ScopedJob{ work: Work{events.clone()}, anchor: &anchor },
		ScopedJob{ work: Work{events.clone()}, anchor: &anchor },
	])
	wait_scope(complete) or { panic(err) }
	assert events.get().scope_runs == 2
	assert events.get().scope_waits == 1
	assert events.get().scope_joins == 1
	assert events.get().scope_cancels == 0
	assert events.strong_count() == baseline
	unfinished_scope(executor.clone(), &events)
	assert events.get().scope_cancels == 1 && events.get().scope_joins == 2
	assert events.strong_count() == baseline
	started_scope(&executor, &events)
	assert events.get().scope_runs == 3 && events.get().scope_waits == 1
	assert events.get().scope_cancels == 2 && events.get().scope_joins == 3
	assert events.strong_count() == baseline
	mut observed := unsafe { events.get() }
	observed.fail_scope = true
	mut failed := false
	failing := executor.scoped(&anchor, [ScopedJob{ work: Work{events.clone()}, anchor: &anchor }])
	wait_scope(failing) or {
		failed = true
		assert err.msg() == 'scope failed'
	}
	assert failed && events.get().scope_joins == 4 && events.get().scope_cancels == 3
	assert events.strong_count() == baseline
}

fn abandoned_task(events &arc.Arc[Events]) {
	owned := new_task(MockTask{events.clone(), arc.new_atomic(false)})
	_ = &owned
}

fn test_task_cancel_detach_and_backtrace_routing() {
	events := arc.new(Events{})
	abandoned_task(&events)
	assert events.get().cancels == 1
	factory := ExecutorFactory(MockFactory{events.clone()})
	app := App{new_foreground(MockDispatcher{events.clone(), false, C.pthread_self()}, &factory)}
	location := 'caller.v:9'
	detach_and_log_err_with_backtrace(new_task(MockTask{events.clone(), arc.new_atomic(false)}), &app, &location)
	assert events.get().backtrace && events.get().location == location
	assert events.get().detaches == 1 && events.get().cancels == 1
	submit_on_worker(app.foreground.to_send()).detach()
	assert events.get().sent == 1 && events.get().detaches == 2
}

struct BorrowedWork['a] {
	value  &'a string
	events arc.Arc[Events]
}

fn (work &BorrowedWork['a]) run['a]() ! {
	mut events := unsafe { work.events.get() }
	events.captured = work.value.clone()
	events.capture_log << work.value.clone()
	events.scope_runs++
}

fn (work &BorrowedWork['a]) cancel['a]() {
	mut events := unsafe { work.events.get() }
	events.scope_cancels++
}

fn test_scope_owns_concrete_work_borrowing_caller_string() {
	events := arc.new(Events{ defer_scope: true })
	factory := ExecutorFactory(MockFactory{events.clone()})
	executor := new_background(MockDispatcher{events.clone(), true, C.pthread_self()}, &factory)
	anchor := ScopeAnchor{}
	captured := 'caller-owned capture'.clone()
	later := 'later caller capture'.clone()
	baseline := events.strong_count()
	// Name captured work before enclosing it in a generic owner. Current V loses
	// borrowed-field provenance for nested inline generic struct literals.
	payload := BorrowedWork{&captured, events.clone()}
	job := ScopedJob{ work: payload, anchor: &anchor }
	first := executor.scoped(&anchor, [job])
	later_payload := BorrowedWork{&later, events.clone()}
	later_job := ScopedJob{ work: later_payload, anchor: &anchor }
	mut future := scope_spawn(first, later_job)
	future.start()
	assert events.get().scope_runs == 0
	// Moving the started future must keep both retained wrapper addresses valid.
	wait_scope(future) or { panic(err) }
	assert events.get().capture_log == ['caller-owned capture', 'later caller capture']
	assert captured == 'caller-owned capture' && later == 'later caller capture'
	assert events.get().scope_runs == 2 && events.get().scope_joins == 1
	assert events.strong_count() == baseline
}
