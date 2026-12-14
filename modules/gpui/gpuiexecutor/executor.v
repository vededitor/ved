// SPDX-License-Identifier: Apache-2.0
module gpuiexecutor

import modules.gpui.platformscheduler { NativeHandle, empty_handle }
import sync.arc
import runtime

pub enum Priority {
	realtime_audio
	high
	medium
	low
}

pub enum Route {
	background
	realtime
	foreground
	idle
}

// Scheduler Future/Task results cross this sibling boundary as owned opaque
// values. NativeHandle clones share one allocation; no future body is copied.
pub struct Future implements Owned {
pub:
	value NativeHandle
}

pub struct Output implements Owned {
pub:
	value NativeHandle
}

pub interface TaskBackend {
	wait() !Output
	detach()
	cancel_and_join()
	log_tracked(location &string, backtrace bool) Future
}

pub struct Task implements Owned, Drop {
mut:
	backends []TaskBackend
}

pub fn new_task(backend TaskBackend) Task { return Task{ backends: [backend] } }

pub fn (mut task Task) drop() {
	for task.backends.len > 0 {
		backend := task.backends.pop()
		backend.cancel_and_join()
		drop_owned(backend)
	}
	unsafe { task.backends.free() }
}

pub fn (task Task) detach() {
	mut owned := task
	backend := owned.backends.pop()
	backend.detach()
}

pub fn (mut task Task) wait() !Output {
	assert task.backends.len == 1
	return task.backends[0].wait()
}

pub fn (task Task) log_tracked(location &string, backtrace bool) Future {
	mut owned := task
	backend := owned.backends.pop()
	return backend.log_tracked(location, backtrace)
}

// Every method below is a missing scheduler/platform operation, rather than
// replacement executor logic. Hosts must implement cancellation as a join:
// cancel_and_join returns only once the future and its borrowed captures die.
pub interface SchedulerBackend {
	spawn(future Future, priority Priority, route Route, timeout ?i64, profiler bool) Task
	ready() Task
	timer(duration i64) Future
	now() i64
	block(future Future, timeout ?i64, allow_session bool) BlockResult
	create_scope() ScopeBackend
	is_test() bool
	clone_local() NativeHandle
	clone_background() NativeHandle
	to_send() NativeHandle
	spawn_with_local_dispatch(future Future, dispatch LocalDispatch) Task
	spawn_send(future Future, send_handle &NativeHandle) Task
	spawn_send_with_local_dispatch(future Future, send_handle &NativeHandle, dispatch LocalDispatch) Task
	spawn_with_idle_dispatch(future Future, dispatch IdleDispatch) Task
	schedule_local(session_id u64, runnable LocalRunnable)
}

pub interface ScopeBackend {
	spawn(job &ScopeWork, priority Priority)
	wait_all() !
	cancel_and_join()
}

pub interface DispatcherBackend {
	is_main_thread() bool
	is_test() bool
	prevent_app_nap(reason &string) NativeHandle
	idle_time_remaining() ?i64
	simulate_random_delay() Future
	advance_clock(duration i64)
	tick() bool
	run_until_parked()
	allow_parking()
	forbid_parking()
	set_block_on_ticks(first int, last int)
	rng() NativeHandle
	num_cpus_override() ?int
	set_num_cpus(count int)
	parking_log_enabled() bool
	test_session_id() u64
	profiler_enabled() bool
	profiler_queued()
	dispatch_idle(runnable LocalRunnable, timeout ?i64)
}

pub interface ExecutorFactory {
	background(dispatcher &DispatcherBackend, use_test_scheduler bool) SchedulerBackend
	foreground(dispatcher &DispatcherBackend, use_test_scheduler bool) SchedulerBackend
}

pub struct LocalRunnable implements Owned {
pub:
	value NativeHandle
}

pub struct LocalDispatch implements Owned {
	scheduler  arc.Weak[SchedulerBackend]
	session_id u64
}

pub fn (dispatch &LocalDispatch) clone() LocalDispatch {
	return LocalDispatch{dispatch.scheduler.clone(), dispatch.session_id}
}

pub fn (dispatch &LocalDispatch) dispatch(runnable LocalRunnable) {
	if owner := dispatch.scheduler.upgrade() {
		dispatch_upgraded(owner, dispatch.session_id, runnable)
	}
}

// Consume the upgraded Arc in an ordinary owner parameter. Current V does not
// release an optional Arc guard local until it is moved into an owning call.
fn dispatch_upgraded(owner arc.Arc[SchedulerBackend], session_id u64, runnable LocalRunnable) {
	owner.get().schedule_local(session_id, runnable)
}

fn clone_dispatches(values &[]LocalDispatch) []LocalDispatch {
	mut result := []LocalDispatch{}
	for i in 0 .. values.len { result << values[i].clone() }
	return result
}

pub struct IdleDispatch implements Owned {
	dispatcher arc.Arc[DispatcherBackend]
	timeout    ?i64
	profiler   bool
}

pub fn (dispatch &IdleDispatch) dispatch(runnable LocalRunnable) {
	if dispatch.profiler { dispatch.dispatcher.get().profiler_queued() }
	dispatch.dispatcher.get().dispatch_idle(runnable, dispatch.timeout)
}

pub struct BlockResult implements Owned {
pub mut:
	completed bool
	outputs   []Output
	// The original pending future is returned on timeout, preserving ownership.
	pending []Future
}

pub struct BackgroundExecutor implements Owned {
	inner            arc.Arc[SchedulerBackend]
	dispatcher_owner arc.Arc[DispatcherBackend]
}

pub struct ForegroundExecutor implements Owned {
	inner                arc.Arc[SchedulerBackend]
	dispatcher_owner     arc.Arc[DispatcherBackend]
	foreground_runnables bool
	test_dispatches      []LocalDispatch
}

pub struct SendForegroundExecutor implements Owned {
	inner           arc.Arc[SchedulerBackend]
	send_handle     NativeHandle
	test_dispatches []LocalDispatch
}

pub struct App {
pub:
	foreground ForegroundExecutor
}

pub fn new_background(dispatcher DispatcherBackend, factory &ExecutorFactory) BackgroundExecutor {
	owner := arc.new(dispatcher)
	inner := factory.background(owner.get(), owner.get().is_test())
	return BackgroundExecutor{arc.new(inner), owner}
}

pub fn (executor &BackgroundExecutor) clone() BackgroundExecutor {
	return BackgroundExecutor{executor.inner.clone(), executor.dispatcher_owner.clone()}
}

pub fn (executor &BackgroundExecutor) scheduler_executor() NativeHandle {
	return executor.inner.get().clone_background()
}

pub fn (executor &BackgroundExecutor) prevent_app_nap(reason &string) NativeHandle {
	return executor.dispatcher_owner.get().prevent_app_nap(reason)
}

pub fn (executor &BackgroundExecutor) spawn(future Future) Task {
	return executor.spawn_with_priority(.medium, future)
}

pub fn (executor &BackgroundExecutor) spawn_with_priority(priority Priority, future Future) Task {
	// Realtime audio gets a dedicated thread rather than a queued priority.
	route := if priority == .realtime_audio { Route.realtime } else { Route.background }
	return executor.inner.get().spawn(future, priority, route, none, false)
}

// Returning an owner preserves Rust's async cancellation boundary: the caller
// can retain the borrowed task, start it, wait for it, or cancel it by dropping it.
pub fn (executor &BackgroundExecutor) scoped['a, W](anchor &'a ScopeAnchor, jobs []ScopedJob['a, W]) Scope['a, W] {
	return executor.scoped_priority(.medium, anchor, jobs)
}

pub fn (executor &BackgroundExecutor) scoped_priority['a, W](priority Priority, anchor &'a ScopeAnchor, jobs []ScopedJob['a, W]) Scope['a, W] {
	return new_scope(executor.clone(), priority, anchor, jobs)
}

pub fn (executor &BackgroundExecutor) now() i64 { return executor.inner.get().now() }

pub fn (executor &BackgroundExecutor) timer(duration i64) Task {
	assert duration >= 0
	if duration == 0 { return executor.inner.get().ready() }
	return executor.spawn(executor.inner.get().timer(duration))
}

pub fn (executor &BackgroundExecutor) simulate_random_delay() Future {
	assert executor.is_test()
	return executor.dispatcher_owner.get().simulate_random_delay()
}

pub fn (executor &BackgroundExecutor) advance_clock(duration i64) {
	assert executor.is_test()
	executor.dispatcher_owner.get().advance_clock(duration)
}

pub fn (executor &BackgroundExecutor) tick() bool {
	assert executor.is_test()
	return executor.dispatcher_owner.get().tick()
}

pub fn (executor &BackgroundExecutor) run_until_parked() {
	assert executor.is_test()
	// Scheduler.run advances to the next timer after runnable work drains,
	// preserving the historical run-until-parked behavior.
	executor.dispatcher_owner.get().run_until_parked()
}

pub fn (executor &BackgroundExecutor) allow_parking() {
	assert executor.is_test()
	executor.dispatcher_owner.get().allow_parking()
	if executor.dispatcher_owner.get().parking_log_enabled() {
		eprintln('[gpui::executor] allow_parking: enabled')
	}
}

pub fn (executor &BackgroundExecutor) set_block_on_ticks(first int, last int) {
	assert executor.is_test()
	executor.dispatcher_owner.get().set_block_on_ticks(first, last)
}

pub fn (executor &BackgroundExecutor) forbid_parking() {
	assert executor.is_test()
	executor.dispatcher_owner.get().forbid_parking()
}

pub fn (executor &BackgroundExecutor) rng() NativeHandle {
	assert executor.is_test()
	return executor.dispatcher_owner.get().rng()
}

pub fn (executor &BackgroundExecutor) num_cpus() int {
	if executor.dispatcher_owner.get().is_test() {
		return executor.dispatcher_owner.get().num_cpus_override() or { 4 }
	}
	return runtime.nr_cpus()
}

pub fn (executor &BackgroundExecutor) set_num_cpus(count int) {
	assert executor.is_test(), 'set_num_cpus can only be called on a test executor'
	executor.dispatcher_owner.get().set_num_cpus(count)
}

pub fn (executor &BackgroundExecutor) is_main_thread() bool {
	return executor.dispatcher_owner.get().is_main_thread()
}

pub fn (executor &BackgroundExecutor) is_test() bool { return executor.inner.get().is_test() }

pub fn (executor &'a BackgroundExecutor) dispatcher['a]() &'a arc.Arc[DispatcherBackend] {
	return &executor.dispatcher_owner
}

pub fn new_foreground(dispatcher DispatcherBackend, factory &ExecutorFactory) ForegroundExecutor {
	owner := arc.new(dispatcher)
	test := owner.get().is_test()
	inner := factory.foreground(owner.get(), test)
	// Test schedulers do not run GPUI profiler hooks; incrementing a counter
	// there would have no matching decrement.
	owned_inner := arc.new(inner)
	mut dispatches := []LocalDispatch{}
	if test { dispatches << LocalDispatch{owned_inner.downgrade(), owner.get().test_session_id()} }
	profiler := !test && owner.get().profiler_enabled()
	return ForegroundExecutor{owned_inner, owner, profiler, dispatches}
}

pub fn (executor &ForegroundExecutor) clone() ForegroundExecutor {
	return ForegroundExecutor{executor.inner.clone(), executor.dispatcher_owner.clone(), executor.foreground_runnables, clone_dispatches(&executor.test_dispatches)}
}

pub fn (executor &ForegroundExecutor) to_send() SendForegroundExecutor {
	return SendForegroundExecutor{executor.inner.clone(), executor.inner.get().to_send(), clone_dispatches(&executor.test_dispatches)}
}

pub fn (executor &SendForegroundExecutor) clone() SendForegroundExecutor {
	return SendForegroundExecutor{executor.inner.clone(), executor.send_handle.clone(), clone_dispatches(&executor.test_dispatches)}
}

pub fn (executor &SendForegroundExecutor) spawn(future Future) Task {
	if executor.test_dispatches.len > 0 {
		return executor.inner.get().spawn_send_with_local_dispatch(future, &executor.send_handle, executor.test_dispatches[0].clone())
	}
	return executor.inner.get().spawn_send(future, &executor.send_handle)
}

pub fn (executor &ForegroundExecutor) spawn(future Future) Task {
	assert executor.dispatcher_owner.get().is_main_thread(), 'foreground executor is thread-affine; use to_send from another thread'
	if executor.test_dispatches.len > 0 {
		return executor.inner.get().spawn_with_local_dispatch(future, executor.test_dispatches[0].clone())
	}
	return executor.inner.get().spawn(future, .medium, .foreground, none, false)
}

pub fn (executor &ForegroundExecutor) spawn_with_priority(_ Priority, future Future) Task {
	// Foreground priority is deliberately ignored: main tasks remain ordered.
	return executor.spawn(future)
}

pub fn (executor &ForegroundExecutor) spawn_when_idle(timeout ?i64, future Future) Task {
	assert executor.dispatcher_owner.get().is_main_thread()
	return executor.inner.get().spawn_with_idle_dispatch(future, IdleDispatch{executor.dispatcher_owner.clone(), timeout, executor.foreground_runnables})
}

pub fn (executor &ForegroundExecutor) idle_time_remaining() ?i64 {
	return executor.dispatcher_owner.get().idle_time_remaining()
}

pub fn (executor &ForegroundExecutor) block_test(future Future) !Output {
	// Permit same-session foreground work while blocking, avoiding deadlock.
	mut result := executor.inner.get().block(future, none, true)
	if result.outputs.len != 1 { return error('block_test future did not complete') }
	return result.outputs.pop()
}

pub fn (executor &ForegroundExecutor) block_on(future Future) !Output {
	mut result := executor.inner.get().block(future, none, false)
	if result.outputs.len != 1 { return error('blocking future did not complete') }
	return result.outputs.pop()
}

pub fn (executor &ForegroundExecutor) block_with_timeout(duration i64, future Future) BlockResult {
	return executor.inner.get().block(future, duration, false)
}

pub fn (executor &'a ForegroundExecutor) dispatcher['a]() &'a arc.Arc[DispatcherBackend] {
	return &executor.dispatcher_owner
}

pub fn (executor &ForegroundExecutor) scheduler_executor() NativeHandle {
	return executor.inner.get().clone_local()
}

pub fn detach_and_log_err(task Task, cx &App, location &string) {
	cx.foreground.spawn(task.log_tracked(location, false)).detach()
}

pub fn detach_and_log_err_with_backtrace(task Task, cx &App, location &string) {
	cx.foreground.spawn(task.log_tracked(location, true)).detach()
}

// Borrowed captures remain tied to the caller. The host's typed scoped adapter
// may enqueue this borrow only until cancel_and_join has destroyed all futures.
pub interface ScopeWork {
	run() !
	cancel()
}

@[heap]
pub struct ScopeAnchor implements Owned {}

// Keep the concrete payload type in the owner: erasing it to ScopeWork here
// would hide borrowed captures from the current compiler's lifetime analysis.
pub struct ScopedJob['a, W] implements Owned, Drop {
pub:
	work   W
	anchor &'a ScopeAnchor
}

pub fn (mut job ScopedJob['a, W]) drop['a]() { drop_owned(job.work) }

struct ScopeNativeWork['a, W] {
	work &'a W
}

fn (work &ScopeNativeWork['a, W]) run['a]() ! { work.work.run()! }

fn (work &ScopeNativeWork['a, W]) cancel['a]() { work.work.cancel() }

@[heap]
struct ScopeState implements Owned, Drop {
	executor BackgroundExecutor
	priority Priority
mut:
	dispatches []ScopeWork
	backends   []ScopeBackend
	started    bool
	completed  bool
	closed     bool
}

fn (mut state ScopeState) close() {
	if state.closed { return }
	state.closed = true
	for state.backends.len > 0 {
		backend := state.backends.pop()
		backend.cancel_and_join()
		drop_owned(backend)
	}
	for state.dispatches.len > 0 {
		dispatch := state.dispatches.pop()
		drop_owned(dispatch)
	}
	unsafe { state.backends.free() }
	unsafe { state.dispatches.free() }
}

fn (mut state ScopeState) drop() {
	state.close()
	drop_owned(state.executor)
}

// Appending a job returns a new immutable owner node. Its direct current and
// previous fields preserve both captured loans in current V, unlike mutating
// a member array, whose borrowed-payload provenance the compiler can lose.
pub struct Scope['a, W] implements Owned, Drop {
	anchor &'a ScopeAnchor
	state  arc.Arc[ScopeState]
mut:
	current  []ScopedJob['a, W]
	previous []Scope['a, W]
	closed   bool
}

fn new_scope['a, W](executor BackgroundExecutor, priority Priority, anchor &'a ScopeAnchor, jobs []ScopedJob['a, W]) Scope['a, W] {
	$if W.unaliased_typ is $interface {
		$compile_error('scoped tasks require a concrete payload; use a typed sum for mixed work')
	}
	backend := executor.inner.get().create_scope()
	state := arc.new(ScopeState{ executor: executor, priority: priority, backends: [backend] })
	return Scope['a, W]{ anchor: anchor, state: state, current: jobs }
}

pub fn (scope &Scope['a, W]) num_cpus['a]() int { return scope.state.get().executor.num_cpus() }

pub fn scope_spawn['a, W](scope Scope['a, W], work_item ScopedJob['a, W]) Scope['a, W] {
	assert !scope.state.get().started && !scope.state.get().closed
	return Scope['a, W]{ anchor: scope.anchor, state: scope.state.clone(), current: [work_item], previous: [scope] }
}

fn collect_scope_dispatches['a, W](scope &Scope['a, W], mut dispatches []ScopeWork) {
	for i in 0 .. scope.previous.len {
		collect_scope_dispatches(&scope.previous[i], mut dispatches)
	}
	for i in 0 .. scope.current.len {
		dispatches << ScopeNativeWork{ work: &scope.current[i].work }
	}
}

fn cancel_scope_work['a, W](scope &Scope['a, W]) {
	for i in 0 .. scope.previous.len { cancel_scope_work(&scope.previous[i]) }
	for i in 0 .. scope.current.len { scope.current[i].work.cancel() }
}

// The first poll of Rust's scoped future starts every collected task. Starting
// is separate from waiting so abandonment after scheduling still cancels/joins.
pub fn (mut scope Scope['a, W]) start['a]() {
	assert !scope.closed
	// These Arc aliases are private nodes of this one move-only scope. The host
	// borrows only dispatch wrappers; it never receives mutable ScopeState.
	mut state := unsafe { scope.state.get() }
	assert !state.closed
	if state.started { return }
	state.started = true
	// Freeze every payload and collect all wrappers before handing addresses
	// to the host; joining always precedes destruction of either collection.
	collect_scope_dispatches(&scope, mut state.dispatches)
	for i in 0 .. state.dispatches.len {
		state.backends[0].spawn(&state.dispatches[i], state.priority)
	}
}

pub fn (mut scope Scope['a, W]) finish['a]() ! {
	assert !scope.closed
	if scope.state.get().completed { return }
	scope.start()
	mut state := unsafe { scope.state.get() }
	state.backends[0].wait_all()!
	state.completed = true
}

// Await consumes the future owner. A free function avoids duplicate evaluation
// of receiver arguments in the current compiler's chained consuming-method path.
pub fn wait_scope['a, W](scope Scope['a, W]) ! {
	mut owned := scope
	defer { owned.drop() }
	owned.finish()!
}

pub fn (mut scope Scope['a, W]) drop['a]() {
	if scope.closed { return }
	scope.closed = true
	mut state := unsafe { scope.state.get() }
	if !state.closed {
		if !state.completed { cancel_scope_work(&scope) }
		// Drop the scope's sender, then wait for every spawned future sender
		// to disappear before destroying any captured work in any owner node.
		state.close()
	}
	for scope.previous.len > 0 {
		previous := scope.previous.pop()
		drop_owned(previous)
	}
	for scope.current.len > 0 {
		work_item := scope.current.pop()
		drop_owned(work_item)
	}
	unsafe { scope.previous.free() }
	unsafe { scope.current.free() }
	scope.state.drop()
}

pub fn empty_future() Future { return Future{empty_handle()} }
