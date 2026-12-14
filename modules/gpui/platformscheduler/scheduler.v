module platformscheduler

import sync.arc

// A production implementation of [`Scheduler`] that wraps a [`PlatformDispatcher`].
//
// This allows GPUI to use the scheduler crate's executor types with the platform's
// native dispatch mechanisms (e.g., Grand Central Dispatch on macOS).
pub struct PlatformScheduler implements Owned, Drop {
pub:
	state arc.Arc[SchedulerState]
}

pub struct SchedulerState implements Owned, Drop {
pub:
	dispatcher arc.Arc[PlatformDispatcher]
	clock arc.Arc[PlatformClock]
	next_session arc.Atomic[u16]
	foreground_runnables arc.Atomic[u64]
	profiler bool
	services arc.Arc[SchedulerServices]
}

pub fn new(dispatcher PlatformDispatcher, services SchedulerServices, profiler bool) PlatformScheduler {
	shared_dispatcher := arc.new(dispatcher)
	shared_services := arc.new(services)
	clock := arc.new(PlatformClock{dispatcher: shared_dispatcher.clone(), services: shared_services.clone()})
	return PlatformScheduler{state: arc.new(SchedulerState{dispatcher: shared_dispatcher, clock: clock, services: shared_services, next_session: arc.new_atomic(u16(0)), foreground_runnables: arc.new_atomic(u64(0)), profiler: profiler})}
}

pub fn (scheduler &PlatformScheduler) clone() PlatformScheduler { return PlatformScheduler{state: scheduler.state.clone()} }
fn (mut scheduler PlatformScheduler) drop() { scheduler.state.drop() }

pub struct LocalSchedule implements Owned, Drop {
pub:
	session_id u16
	scheduler arc.Weak[SchedulerState]
}
fn (mut schedule LocalSchedule) drop() { schedule.scheduler.drop() }
pub fn (schedule &LocalSchedule) clone() LocalSchedule { return LocalSchedule{session_id: schedule.session_id, scheduler: schedule.scheduler.clone()} }

pub fn (schedule &LocalSchedule) schedule(runnable Runnable) {
	if owner := schedule.scheduler.upgrade() {
		mut lease := PlatformScheduler{state: owner}
		lease.schedule_local(schedule.session_id, runnable)
		lease.drop()
	} else { discard_runnable(runnable) }
}

pub struct LocalExecutor implements Owned, Drop {
pub:
	session_id u16
	scheduler PlatformScheduler
	callback LocalSchedule
}

pub fn (scheduler &PlatformScheduler) foreground_executor() LocalExecutor {
	session_id := scheduler.next_session_id()
	return LocalExecutor{session_id: session_id, scheduler: scheduler.clone(), callback: LocalSchedule{session_id: session_id, scheduler: scheduler.state.downgrade()}}
}

pub fn (scheduler &PlatformScheduler) next_session_id() u16 { return scheduler.state.get().next_session.add(1) }

pub fn (scheduler &PlatformScheduler) foreground_runnable_counter() arc.Atomic[u64] { return scheduler.state.get().foreground_runnables.clone() }

pub fn (scheduler &PlatformScheduler) block(_ ?u16, mut future BlockingFuture, timeout ?i64) bool {
	services := scheduler.state.get().services.get()
	mut deadline := ?i64(none)
	if duration := timeout { deadline = services.instant_now(&services.owner) + duration }
	parker := services.new_parker(&services.owner)
	waker := Waker{capture: parker.owner.clone(), wake_fn: parker.unpark}
	if future.poll(&future.owner, &waker) { return true }
	for {
		if until := deadline {
			parked := scheduler.park_deadline(&parker, until)
			if !parked && until <= services.instant_now(&services.owner) { return false }
		} else { parker.park(&parker.owner) }
		if future.poll(&future.owner, &waker) { return true }
	}
	return false
}

fn (scheduler &PlatformScheduler) park_deadline(parker &Parker, deadline i64) bool {
	// Timer expirations are only delivered every ~15.6 milliseconds by default on Windows.
	// We increase the resolution during this wait so that short timeouts stay reasonably short.
	dispatcher := scheduler.state.get().dispatcher.get()
	mut guard := dispatcher.api.increase_resolution(&dispatcher.owner)
	result := parker.park_deadline(&parker.owner, deadline)
	// Retaining the guard through the wait releases its native resolution lease
	// on every return, including expiration and spurious wakeup.
	guard.drop()
	return result
}

pub fn (scheduler &PlatformScheduler) schedule_local(_ u16, runnable Runnable) {
	state := scheduler.state.get()
	if state.profiler { state.foreground_runnables.add(1) }
	dispatcher := state.dispatcher.get()
	dispatcher.api.dispatch_main(&dispatcher.owner, runnable, .normal)
}

pub fn (scheduler &PlatformScheduler) schedule_background_with_priority(runnable Runnable, priority Priority) {
	dispatcher := scheduler.state.get().dispatcher.get()
	dispatcher.api.dispatch(&dispatcher.owner, runnable, priority)
}

pub fn (scheduler &PlatformScheduler) spawn_realtime(callback RealtimeCallback) {
	dispatcher := scheduler.state.get().dispatcher.get()
	dispatcher.api.spawn_realtime(&dispatcher.owner, callback)
}

pub struct TimerState implements Owned, Drop {
pub:
	completion arc.Atomic[int]
}

pub struct Timer implements Owned, Drop {
pub:
	state arc.Arc[TimerState]
}

pub fn (timer &Timer) is_ready() bool { return timer.state.get().completion.load() != 0 }
pub fn (timer &Timer) canceled() bool { return timer.state.get().completion.load() == 2 }

// The oneshot sender owns its completion state and the dispatch closure capture.
// Dropping a queued runnable closes the sender; its receiver then becomes ready.
pub struct TimerCapture implements Owned, Drop {
pub:
	state arc.Arc[TimerState]
	dispatcher arc.Arc[PlatformDispatcher]
}

fn (mut capture TimerCapture) drop() {
	capture.state.get().completion.compare_and_swap(0, 2)
	capture.state.drop()
	capture.dispatcher.drop()
}

fn destroy_timer_capture(payload voidptr) {
	unsafe {
		mut capture := &TimerCapture(payload)
		capture.drop()
		free(capture)
	}
}

fn signal_timer(owner &NativeHandle) {
	unsafe {
		capture := &TimerCapture(owner.payload())
		capture.state.get().completion.store(1)
	}
}

pub fn (scheduler &PlatformScheduler) timer(duration i64, location string) Timer {
	state := arc.new(TimerState{completion: arc.new_atomic(0)})
	mut dispatcher := scheduler.state.get().dispatcher.clone()
	// Create a runnable that will send the completion signal
	capture := &TimerCapture{state: state.clone(), dispatcher: dispatcher.clone()}
	owner := native_handle(voidptr(capture), destroy_timer_capture)
	services := scheduler.state.get().services.get()
	runnable := Runnable{capture: owner, invoke: signal_timer, metadata: RunnableMeta{location: location, spawned: services.instant_now(&services.owner)}}
	dispatcher.get().api.dispatch_after(&dispatcher.get().owner, duration, runnable)
	dispatcher.drop()
	return Timer{state: state}
}

pub fn (scheduler &PlatformScheduler) clock() arc.Arc[PlatformClock] { return scheduler.state.get().clock.clone() }

pub fn (scheduler PlatformScheduler) spawn_dedicated(callback DedicatedCallback) DedicatedTask {
	session_id := scheduler.next_session_id()
	services := scheduler.state.get().services.clone()
	return services.get().spawn_dedicated(&services.get().owner, session_id, scheduler, callback)
}

pub fn (_ &PlatformScheduler) as_test() ?&TestScheduler { return none }

// A production clock that uses the platform dispatcher's time.
pub struct PlatformClock implements Owned, Drop {
pub:
	dispatcher arc.Arc[PlatformDispatcher]
	services arc.Arc[SchedulerServices]
}

pub fn (clock &PlatformClock) utc_now() UtcDateTime { return clock.services.get().utc_now(&clock.services.get().owner) }
pub fn (clock &PlatformClock) now() i64 { return clock.dispatcher.get().api.now(&clock.dispatcher.get().owner) }

pub fn consume_scheduler(scheduler PlatformScheduler) u16 { return scheduler.next_session_id() }

fn (mut value SchedulerState) drop() {
	value.dispatcher.drop()
	value.clock.drop()
	value.next_session.drop()
	value.foreground_runnables.drop()
	value.services.drop()
}
fn (mut value PlatformClock) drop() { value.dispatcher.drop(); value.services.drop() }
fn (mut value TimerState) drop() { value.completion.drop() }
fn (mut value Timer) drop() { value.state.drop() }
fn (mut value LocalExecutor) drop() { value.scheduler.drop(); value.callback.drop() }

fn discard_runnable(value Runnable) { mut owned := value; owned.drop() }
