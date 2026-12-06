module platformscheduler

import sync.arc

struct FixtureState {
mut:
	main_calls int
	background_calls int
	realtime_calls int
	runs int
	priority Priority
	timers []Runnable
	durations []i64
	now i64
	polls int
	ready_after int = 1
	parks int
	unparks int
	resolution_acquires int
	resolution_releases int
	dedicated_calls int
	last_session u16
}

fn fixture_destroy(payload voidptr) {
	unsafe {
		mut state := &FixtureState(payload)
		state.timers.clear()
		state.timers = []Runnable{}
		state.durations.free()
		free(state)
	}
}

fn fixture() NativeHandle {
	state := &FixtureState{}
	return native_handle(voidptr(state), fixture_destroy)
}

fn make_scheduler(owner &NativeHandle, profiler bool) PlatformScheduler {
	return new(PlatformDispatcher{owner: owner.clone(), api: DispatcherFunctions{dispatch: background, dispatch_main: foreground, dispatch_after: after, spawn_realtime: realtime, now: monotonic, increase_resolution: resolution}}, SchedulerServices{owner: owner.clone(), instant_now: monotonic, utc_now: utc, new_parker: parker, spawn_dedicated: dedicated}, profiler)
}

fn foreground(owner &NativeHandle, runnable Runnable, priority Priority) {
	unsafe { mut state := &FixtureState(owner.payload()); state.main_calls++; state.priority = priority }
	runnable.run()
}
fn background(owner &NativeHandle, runnable Runnable, priority Priority) {
	unsafe { mut state := &FixtureState(owner.payload()); state.background_calls++; state.priority = priority }
	runnable.run()
}
fn after(owner &NativeHandle, duration i64, runnable Runnable) {
	unsafe { mut state := &FixtureState(owner.payload()); state.timers << runnable; state.durations << duration }
}
fn realtime(owner &NativeHandle, callback RealtimeCallback) {
	unsafe { mut state := &FixtureState(owner.payload()); state.realtime_calls++ }
	callback.run()
}
fn monotonic(owner &NativeHandle) i64 { unsafe { return (&FixtureState(owner.payload())).now } }
fn utc(_ &NativeHandle) UtcDateTime { return UtcDateTime{seconds: -123456789, nanoseconds: 987654321} }
fn run_increment(owner &NativeHandle) { unsafe { mut state := &FixtureState(owner.payload()); state.runs++ } }
fn runnable(owner &NativeHandle) Runnable { return Runnable{capture: owner.clone(), invoke: run_increment, metadata: RunnableMeta{location: 'fixture'}} }

struct ResolutionCapture {
	owner NativeHandle
}
fn release_resolution(payload voidptr) {
	unsafe {
		mut capture := &ResolutionCapture(payload)
		mut state := &FixtureState(capture.owner.payload())
		state.resolution_releases++
		capture.owner.drop()
		free(capture)
	}
}
fn resolution(owner &NativeHandle) TimerResolutionGuard {
	unsafe { mut state := &FixtureState(owner.payload()); state.resolution_acquires++ }
	capture := &ResolutionCapture{owner: owner.clone()}
	return TimerResolutionGuard{owner: native_handle(voidptr(capture), release_resolution)}
}
fn parker(owner &NativeHandle) Parker { return Parker{owner: owner.clone(), park: park, park_deadline: park_deadline, unpark: unpark} }
fn park(owner &NativeHandle) { unsafe { mut state := &FixtureState(owner.payload()); state.parks++; state.now++ } }
fn park_deadline(owner &NativeHandle, deadline i64) bool {
	unsafe {
		mut state := &FixtureState(owner.payload())
		state.parks++
		if state.parks == 1 { return true }
		state.now = deadline
		return false
	}
}
fn unpark(owner &NativeHandle) { unsafe { mut state := &FixtureState(owner.payload()); state.unparks++ } }
fn poll(owner &NativeHandle, waker &Waker) bool {
	unsafe {
		mut state := &FixtureState(owner.payload())
		state.polls++
		if state.polls >= state.ready_after { return true }
	}
	waker.wake()
	return false
}
fn dedicated(owner &NativeHandle, session u16, scheduler PlatformScheduler, callback DedicatedCallback) DedicatedTask {
	unsafe { mut state := &FixtureState(owner.payload()); state.dedicated_calls++; state.last_session = session }
	executor := LocalExecutor{session_id: session, scheduler: scheduler.clone(), callback: LocalSchedule{session_id: session, scheduler: scheduler.state.downgrade()}}
	output := callback.call(executor)
	assert output.value.resource.strong_count() > 0
	return DedicatedTask{owner: owner.clone()}
}
fn dedicated_callback(owner &NativeHandle, executor LocalExecutor) DedicatedOutput {
	assert executor.session_id == 0
	return DedicatedOutput{value: owner.clone()}
}

fn test_session_ids_wrap_and_local_executor_owns_scheduler() {
	owner := fixture()
	scheduler := make_scheduler(&owner, true)
	first := scheduler.foreground_executor()
	second := scheduler.foreground_executor()
	assert first.session_id == 0 && second.session_id == 1
	scheduler.state.get().next_session.store(65535)
	assert scheduler.next_session_id() == 65535
	assert scheduler.next_session_id() == 0
	before := scheduler.state.strong_count()
	first.callback.schedule(runnable(&owner))
	assert scheduler.state.strong_count() == before
	unsafe { state := &FixtureState(owner.payload()); assert state.main_calls == 1 && state.runs == 1 }
	assert scheduler.foreground_runnable_counter().load() == 1
}

fn test_dispatch_priority_realtime_and_profiler_modes() {
	owner := fixture()
	scheduler := make_scheduler(&owner, false)
	scheduler.schedule_local(7, runnable(&owner))
	scheduler.schedule_background_with_priority(runnable(&owner), .high)
	scheduler.spawn_realtime(RealtimeCallback{capture: owner.clone(), invoke: run_increment})
	unsafe {
		state := &FixtureState(owner.payload())
		assert state.main_calls == 1 && state.background_calls == 1 && state.realtime_calls == 1
		assert state.runs == 3 && state.priority == .high
	}
	assert scheduler.foreground_runnable_counter().load() == 0
	assert scheduler.as_test() == none
}

fn test_block_initial_ready_has_no_wait_or_resolution_guard() {
	owner := fixture()
	scheduler := make_scheduler(&owner, false)
	mut future := BlockingFuture{owner: owner.clone(), poll: poll}
	assert scheduler.block(none, mut future, i64(20))
	unsafe { state := &FixtureState(owner.payload()); assert state.polls == 1 && state.parks == 0 && state.resolution_acquires == 0 }
}

fn test_block_untimed_polling_and_waker() {
	owner := fixture()
	unsafe { mut state := &FixtureState(owner.payload()); state.ready_after = 3 }
	scheduler := make_scheduler(&owner, false)
	mut future := BlockingFuture{owner: owner.clone(), poll: poll}
	assert scheduler.block(u16(2), mut future, none)
	unsafe { state := &FixtureState(owner.payload()); assert state.polls == 3 && state.parks == 2 && state.unparks == 2 }
}

fn test_block_timeout_spurious_wake_releases_each_resolution_guard() {
	owner := fixture()
	unsafe { mut state := &FixtureState(owner.payload()); state.ready_after = 10 }
	scheduler := make_scheduler(&owner, false)
	mut future := BlockingFuture{owner: owner.clone(), poll: poll}
	assert !scheduler.block(none, mut future, i64(25))
	unsafe { state := &FixtureState(owner.payload()); assert state.polls == 2 && state.parks == 2; assert state.resolution_acquires == 2; assert state.resolution_releases == 2; assert state.now == 25 }
}

fn test_timer_dispatch_captures_and_signal_completion() {
	owner := fixture()
	scheduler := make_scheduler(&owner, false)
	timer := scheduler.timer(10, 'timer caller'.to_owned())
	assert !timer.is_ready()
	unsafe {
		mut state := &FixtureState(owner.payload())
		assert state.durations == [i64(10)]
		assert state.timers[0].metadata.location == 'timer caller'
		queued := state.timers.pop()
		queued.run()
	}
	assert timer.is_ready() && !timer.canceled()
}

fn test_timer_cancellation_closes_oneshot_and_drops_dispatch_capture() {
	owner := fixture()
	scheduler := make_scheduler(&owner, false)
	before := scheduler.state.get().dispatcher.strong_count()
	timer := scheduler.timer(20, 'cancel timer')
	assert scheduler.state.get().dispatcher.strong_count() == before + 1
	unsafe { mut state := &FixtureState(owner.payload()); state.timers.clear() }
	assert timer.is_ready() && timer.canceled()
	assert scheduler.state.get().dispatcher.strong_count() == before
}

fn test_clock_uses_utc_service_and_dispatcher_monotonic_clock() {
	owner := fixture()
	unsafe { mut state := &FixtureState(owner.payload()); state.now = 73 }
	scheduler := make_scheduler(&owner, false)
	clock := scheduler.clock()
	assert clock.get().now() == 73
	instant := clock.get().utc_now()
	assert instant.seconds == -123456789
	assert instant.nanoseconds == 987654321
}

fn test_dedicated_spawn_uses_scheduler_service_without_dispatch() {
	owner := fixture()
	scheduler := make_scheduler(&owner, false)
	task := scheduler.spawn_dedicated(DedicatedCallback{capture: owner.clone(), invoke: dedicated_callback})
	assert task.owner.resource.strong_count() > 0
	unsafe { state := &FixtureState(owner.payload()); assert state.dedicated_calls == 1 && state.last_session == 0; assert state.main_calls == 0 && state.background_calls == 0 && state.parks == 0 }
}

fn expired_callback(owner &NativeHandle) LocalSchedule {
	scheduler := make_scheduler(owner, false)
	executor := scheduler.foreground_executor()
	return executor.callback.clone()
}

fn test_weak_callback_does_not_retain_scheduler_and_drops_orphan_runnable() {
	owner := fixture()
	callback := expired_callback(&owner)
	assert callback.scheduler.upgrade() == none
	before := owner.resource.strong_count()
	callback.schedule(runnable(&owner))
	assert owner.resource.strong_count() == before
	unsafe { state := &FixtureState(owner.payload()); assert state.runs == 0 && state.main_calls == 0 }
}

fn scoped_owner() arc.Weak[NativeResource] {
	owner := fixture()
	scheduler := make_scheduler(&owner, true)
	copy := scheduler.clone()
	clock := copy.clock()
	assert clock.get().now() == 0
	return owner.resource.downgrade()
}

fn test_all_native_captures_release_at_scope_exit() {
	weak := scoped_owner()
	assert weak.upgrade() == none
}
