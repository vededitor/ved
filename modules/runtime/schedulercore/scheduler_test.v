// vtest vflags: -ownership
module schedulercore

import modules.runtime.schedulerexecutor
import sync.arc

struct Receiver { mut: state ChannelPoll }
fn (mut r Receiver) poll(context &schedulerexecutor.PollContext) ChannelPoll {
	// A native pending receiver retains/clones this waker. Calling it here
	// verifies that Timer forwarded the caller's current polling context.
	context.waker.wake()
	return r.state
}
fn (mut r Receiver) drop() {}
struct TimerWaker { calls arc.Atomic[int] }
fn (waker &TimerWaker) wake() { waker.calls.add(1) }

fn test_priorities_process_marker_and_timer_cancellation() {
	assert default_priority() == .medium
	assert Priority.high.weight() == 60 && Priority.medium.weight() == 30
	assert Priority.low.weight() == 10 && Priority.realtime_audio.weight() == 0
	assert new_session_id(65535).id == 65535
	mark_test_scheduler_created()
	assert test_scheduler_created()
	wakes := arc.new_atomic(0)
	context := schedulerexecutor.PollContext{waker: schedulerexecutor.waker(TimerWaker{wakes.clone()})}
	mut pending := new_timer(Receiver{})
	assert pending.poll(&context) == .pending
	mut cancelled := new_timer(Receiver{state: .cancelled})
	assert cancelled.poll(&context) == .ready
	mut delivered := new_timer(Receiver{state: .delivered})
	assert delivered.poll(&context) == .ready
	assert wakes.load() == 3
	meta := new_with_callers_location(file: 'caller.v', line: 37, function: 'spawn')
	assert meta.location.file == 'caller.v' && meta.location.line == 37
	assert meta.spawned.instant > 0
}

// The following fixture is a deterministic, single-thread native adapter.
// Its interior Arc mutations all occur while the test platform drains one
// queued ThreadBody; no borrowed reference leaves that owning Arc's scope.
struct QueueState {
mut:
	items []schedulerexecutor.Runnable
	closed bool
}
struct Sender implements Drop { owner arc.Arc[QueueState] }
fn (sender &Sender) send(runnable schedulerexecutor.Runnable) {
	mut state := unsafe { sender.owner.get() }
	state.items << runnable
}
fn (mut sender Sender) drop() {
	mut state := unsafe { sender.owner.get() }
	state.closed = true
	sender.owner.drop()
}
struct QueueReceiver implements Drop { owner arc.Arc[QueueState] }
fn (mut receiver QueueReceiver) recv_blocking() schedulerexecutor.QueueRead {
	mut state := unsafe { receiver.owner.get() }
	if state.items.len > 0 { return schedulerexecutor.QueueRead{kind: .item, items: [state.items.pop_left()]} }
	assert state.closed, 'dedicated executor retained its last runnable sender'
	return schedulerexecutor.QueueRead{kind: .closed}
}
fn (mut receiver QueueReceiver) recv_async(context &schedulerexecutor.PollContext) schedulerexecutor.QueueRead { return receiver.recv_blocking() }
fn (mut receiver QueueReceiver) drop() { receiver.owner.drop() }
struct NativeQueueFactory {}
fn (factory &NativeQueueFactory) unbounded() schedulerexecutor.RunnableQueue {
	owner := arc.new(QueueState{})
	return schedulerexecutor.RunnableQueue{senders: [schedulerexecutor.dispatcher(Sender{owner.clone()})],
		receivers: [schedulerexecutor.QueueReceiver(QueueReceiver{owner})]}
}

struct State {
	polls arc.Atomic[int]
	cancels arc.Atomic[int]
mut:
	futures []schedulerexecutor.Future[int]
	schedules []schedulerexecutor.Schedule
	result int
	finished bool
	cancelled bool
}
struct Driver implements Drop { owner arc.Arc[State] }
fn (driver &Driver) is_finished() bool { return driver.owner.get().finished }
fn (driver &Driver) debug_name() string { return 'dedicated-test' }
fn (mut driver Driver) poll(context &schedulerexecutor.PollContext) schedulerexecutor.Poll[int] {
	state := driver.owner.get()
	if state.cancelled { return schedulerexecutor.Poll[int]{kind: .cancelled} }
	if !state.finished { return schedulerexecutor.Poll[int]{} }
	return schedulerexecutor.Poll[int]{kind: .ready, values: [state.result]}
}
fn (mut driver Driver) detach() {}
fn (mut driver Driver) cancel() {
	mut state := unsafe { driver.owner.get() }
	state.cancels.add(1)
	state.cancelled = true
	state.futures.clear()
	state.schedules.clear()
}
fn (mut driver Driver) drop() { driver.owner.drop() }
struct Runner implements Drop { owner arc.Arc[State] }
fn (mut runner Runner) run() {
	mut state := unsafe { runner.owner.get() }
	if state.cancelled { return }
	state.polls.add(1)
	context := context()
	mut result := state.futures[0].poll(&context)
	assert result.kind == .ready
	state.result = result.values.pop()
	state.finished = true
	state.futures.clear()
	state.schedules.clear()
}
fn (mut runner Runner) drop() { runner.owner.drop() }
struct NativeTaskFactory { polls arc.Atomic[int] cancels arc.Atomic[int] }
fn (factory &NativeTaskFactory) create(future schedulerexecutor.Future[int], schedule schedulerexecutor.Schedule, metadata schedulerexecutor.RunnableMeta) schedulerexecutor.SpawnPair[int] {
	owner := arc.new(State{polls: factory.polls.clone(), cancels: factory.cancels.clone(), futures: [future], schedules: [schedule]})
	return schedulerexecutor.SpawnPair[int]{runnables: [schedulerexecutor.runnable(Runner{owner.clone()})],
		drivers: [schedulerexecutor.TaskDriver[int](Driver{owner})]}
}

struct IntFuture {}
fn (mut future IntFuture) poll(context &schedulerexecutor.PollContext) schedulerexecutor.Poll[int] { return schedulerexecutor.Poll[int]{kind: .ready, values: [55]} }
fn (mut future IntFuture) drop() {}
struct Job {}
fn (mut job Job) start(executor schedulerexecutor.LocalExecutor) schedulerexecutor.Future[int] {
	assert executor.session_id() == 12
	// This native fixture returns a future that does not retain the executor;
	// consume the factory's owning argument at this point.
	drop_owned(executor)
	return IntFuture{}
}
fn (mut job Job) drop() {}
struct Waker {}
fn (waker &Waker) wake() {}
fn context() schedulerexecutor.PollContext { return schedulerexecutor.PollContext{waker: schedulerexecutor.waker(Waker{})} }

struct NativeScheduler {}
fn (scheduler &NativeScheduler) now() u64 { return 0 }
fn (scheduler &NativeScheduler) is_test() bool { return true }
fn (scheduler &NativeScheduler) timer(duration u64, location string) schedulerexecutor.Future[schedulerexecutor.Unit] { panic('unused timer adapter') }
fn (scheduler &NativeScheduler) block(session ?u64, mut future schedulerexecutor.BlockingFuture, timeout ?u64) { panic('unused blocking adapter') }
fn (scheduler &NativeScheduler) schedule_background_with_priority(value schedulerexecutor.Runnable, priority schedulerexecutor.Priority) { panic('unused background adapter') }
fn (scheduler &NativeScheduler) runnable_queue(capacity ?int) schedulerexecutor.RunnableQueue { return NativeQueueFactory{}.unbounded() }
fn (scheduler &NativeScheduler) spawn_realtime(runner schedulerexecutor.RealtimeRunner) { panic('unused realtime adapter') }
fn (scheduler &NativeScheduler) spawn_dedicated(owner schedulerexecutor.SchedulerHandle, job schedulerexecutor.DedicatedClosure) schedulerexecutor.Task[schedulerexecutor.AnyOutput] { panic('unused dedicated dispatch adapter') }

struct CapturePlatform {
mut:
	names []string
	bodies []ThreadBody
}
fn (platform &CapturePlatform) target() ThreadTarget { return .native }
fn (mut platform CapturePlatform) spawn_named(name string, body ThreadBody) ! {
	platform.names << name
	platform.bodies << body
}
fn (mut platform CapturePlatform) drain() {
	mut body := platform.bodies.pop()
	body.run()
}

fn test_dedicated_rendezvous_is_nonblocking_and_drains_owned_queue() {
	mut platform := CapturePlatform{}
	polls := arc.new_atomic(0)
	cancels := arc.new_atomic(0)
	mut task := spawn_dedicated_thread[int](new_session_id(12), schedulerexecutor.scheduler_handle(NativeScheduler{}),
		Job{}, NativeTaskFactory{polls.clone(), cancels.clone()}, NativeQueueFactory{}, mut platform)
	assert !task.is_ready() && polls.load() == 0
	assert platform.names == ['spawn_dedicated session SessionId(12)']
	platform.drain()
	assert polls.load() == 1
	context := context()
	assert task.poll(&context).values == [55]
}

fn test_cancellation_before_rendezvous_delivery_reaches_root_task() {
	mut platform := CapturePlatform{}
	polls := arc.new_atomic(0)
	cancels := arc.new_atomic(0)
	mut task := spawn_dedicated_thread[int](new_session_id(12), schedulerexecutor.scheduler_handle(NativeScheduler{}),
		Job{}, NativeTaskFactory{polls.clone(), cancels.clone()}, NativeQueueFactory{}, mut platform)
	task.drop()
	platform.drain()
	assert cancels.load() == 1
	assert polls.load() == 0
}
