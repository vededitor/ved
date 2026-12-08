// vtest vflags: -ownership
module schedulerexecutor

import sync.arc

struct ExecProbe {
mut:
	destinations []string
	priorities []Priority
	metadata []RunnableMeta
	capacities []int
	sessions []u64
	timeouts []u64
	timers []u64
	realtime []RealtimeRunner
	dedicated []arc.Arc[ExecutionState[AnyOutput]]
	scheduler_drops int
	future_drops int
	runs int
	runnable_drops int
}
struct NoopWaker {}
fn (value &NoopWaker) wake() {}
fn exec_context() PollContext { return PollContext{ waker: waker(NoopWaker{}) } }
struct ExecutionState[T] {
mut:
	futures []Future[T]
	result Poll[T]
	schedules []Schedule
	cancelled bool
	finished bool
}
struct ExecutionDriver[T] implements Drop { owner arc.Arc[ExecutionState[T]] }
fn (driver &ExecutionDriver[T]) is_finished() bool { return driver.owner.get().finished || driver.owner.get().cancelled }
fn (driver &ExecutionDriver[T]) debug_name() string { return 'test-runtime' }
fn (mut driver ExecutionDriver[T]) poll(ctx &PollContext) Poll[T] {
	mut state := unsafe { driver.owner.get() }
	if state.cancelled { return Poll[T]{ kind: .cancelled } }
	if !state.finished { return Poll[T]{} }
	return Poll[T]{ kind: .ready, values: [state.result.values.pop()] }
}
fn (mut driver ExecutionDriver[T]) cancel() { mut state := unsafe { driver.owner.get() }; state.cancelled = true; state.futures.clear(); state.schedules.clear() }
fn (mut driver ExecutionDriver[T]) detach() {}
fn (mut driver ExecutionDriver[T]) drop() { driver.owner.drop() }
struct ExecutionRunnable[T] implements Drop { owner arc.Arc[ExecutionState[T]] mut: ran bool }
fn (mut runner ExecutionRunnable[T]) run() {
	runner.ran = true
	mut state := unsafe { runner.owner.get() }
	if state.cancelled { return }
	ctx := exec_context()
	mut result := state.futures[0].poll(&ctx)
	if result.kind == .ready {
		state.result = Poll[T]{ kind: .ready, values: [result.values.pop()] }
		state.finished = true
		state.futures.clear()
		state.schedules.clear()
	}
}
fn (mut runner ExecutionRunnable[T]) drop() {
	if !runner.ran { mut state := unsafe { runner.owner.get() }; state.cancelled = true; state.futures.clear(); state.schedules.clear() }
	runner.owner.drop()
}
struct ExecFactory[T]  { probe arc.Arc[ExecProbe] }
fn (factory &ExecFactory[T]) create(future Future[T], schedule Schedule, metadata RunnableMeta) SpawnPair[T] {
	mut p := unsafe { factory.probe.get() }; p.metadata << metadata
	owner := arc.new(ExecutionState[T]{ futures: [future], schedules: [schedule] })
	return SpawnPair[T]{ runnables: [runnable(ExecutionRunnable[T]{ owner: owner.clone() })], drivers: [TaskDriver[T](ExecutionDriver[T]{ owner: owner })] }
}
struct ExecFuture implements Drop { probe arc.Arc[ExecProbe] mut: remaining int value int }
fn (mut future ExecFuture) poll(ctx &PollContext) Poll[int] { if future.remaining > 0 { future.remaining--; return Poll[int]{} }; return Poll[int]{ kind: .ready, values: [future.value] } }
fn (mut future ExecFuture) drop() { mut p := unsafe { future.probe.get() }; p.future_drops++; future.probe.drop() }
struct UnitFuture {}
fn (mut future UnitFuture) poll(ctx &PollContext) Poll[Unit] { return Poll[Unit]{ kind: .ready, values: [Unit{}] } }
fn (mut future UnitFuture) drop() {}
struct ExecDispatch { probe arc.Arc[ExecProbe] name string }
fn (dispatch &ExecDispatch) send(value Runnable) { mut p := unsafe { dispatch.probe.get() }; p.destinations << dispatch.name.clone(); value.run() }
struct TestQueueState { mut: items []Runnable closed bool }
struct QueueSend { owner arc.Arc[TestQueueState] }
fn (sender &QueueSend) send(value Runnable) { mut state := unsafe { sender.owner.get() }; if !state.closed { state.items << value } }
struct QueueReceive implements Drop { owner arc.Arc[TestQueueState] }
fn (mut receiver QueueReceive) recv_async(ctx &PollContext) QueueRead {
	mut state := unsafe { receiver.owner.get() }
	if state.items.len > 0 { return QueueRead{ kind: .item, items: [state.items.pop_left()] } }
	return QueueRead{ kind: if state.closed { .closed } else { .pending } }
}
fn (mut receiver QueueReceive) recv_blocking() QueueRead {
	mut state := unsafe { receiver.owner.get() }
	if state.items.len > 0 { return QueueRead{ kind: .item, items: [state.items.pop_left()] } }
	// This deterministic adapter closes after draining the finite test input.
	return QueueRead{ kind: .closed }
}
fn (mut receiver QueueReceive) drop() { mut state := unsafe { receiver.owner.get() }; state.closed = true; state.items.clear(); receiver.owner.drop() }
struct ExecScheduler implements Drop { probe arc.Arc[ExecProbe] }
fn (scheduler &ExecScheduler) now() u64 { return 123 }
fn (scheduler &ExecScheduler) is_test() bool { return true }
fn (scheduler &ExecScheduler) timer(duration u64, location string) Future[Unit] { mut p := unsafe { scheduler.probe.get() }; p.timers << duration; return UnitFuture{} }
fn (scheduler &ExecScheduler) block(session ?u64, mut future BlockingFuture, timeout ?u64) {
	mut p := unsafe { scheduler.probe.get() }
	p.sessions << session or { 0 }
	p.timeouts << timeout or { 0 }
	ctx := exec_context()
	if timeout != none { _ = future.poll(&ctx); return }
	for !future.poll(&ctx) {}
}
fn (scheduler &ExecScheduler) schedule_background_with_priority(value Runnable, priority Priority) { mut p := unsafe { scheduler.probe.get() }; p.priorities << priority; value.run() }
fn (scheduler &ExecScheduler) runnable_queue(capacity ?int) RunnableQueue {
	mut p := unsafe { scheduler.probe.get() }; p.capacities << capacity or { -1 }
	owner := arc.new(TestQueueState{})
	return RunnableQueue{ senders: [dispatcher(QueueSend{ owner: owner.clone() })], receivers: [QueueReceiver(QueueReceive{ owner: owner })] }
}
fn (scheduler &ExecScheduler) spawn_realtime(runner RealtimeRunner) { mut p := unsafe { scheduler.probe.get() }; p.realtime << runner }
fn (scheduler &ExecScheduler) spawn_dedicated(owner SchedulerHandle, closure DedicatedClosure) Task[AnyOutput] {
	local := new_local_executor(99, owner, dispatcher(ExecDispatch{ probe: scheduler.probe.clone(), name: 'dedicated' }))
	mut closures := [closure]
	future := closures[0].start(local)
	state := arc.new(ExecutionState[AnyOutput]{ futures: [future] })
	mut p := unsafe { scheduler.probe.get() }; p.dedicated << state.clone()
	return from_async_task[AnyOutput](ExecutionDriver[AnyOutput]{ owner: state })
}
fn (mut scheduler ExecScheduler) drop() { mut p := unsafe { scheduler.probe.get() }; p.scheduler_drops++; scheduler.probe.drop() }
fn exec_scheduler(probe &arc.Arc[ExecProbe]) SchedulerHandle { return scheduler_handle(ExecScheduler{ probe: probe.clone() }) }
fn exec_local(probe &arc.Arc[ExecProbe]) LocalExecutor { return new_local_executor(42, exec_scheduler(probe), dispatcher(ExecDispatch{ probe: probe.clone(), name: 'local' })) }
fn test_local_send_dispatch_and_metadata() {
	probe := arc.new(ExecProbe{})
	local := exec_local(&probe)
	assert local.session_id() == 42 && local.is_test() && local.now() == 123
	assert local.scheduler().owner.strong_count() == 1
	ctx := exec_context()
	mut task := local.spawn[int](ExecFuture{ probe: probe.clone(), value: 7 }, ExecFactory[int]{ probe: probe.clone() }, 'local.v:7')
	assert task.poll(&ctx).values[0] == 7
	mut alternative := local.spawn_with_dispatch[int](ExecFuture{ probe: probe.clone(), value: 8 }, dispatcher(ExecDispatch{ probe: probe.clone(), name: 'alternate' }), ExecFactory[int]{ probe: probe.clone() }, 'alternate.v:8')
	assert alternative.poll(&ctx).values[0] == 8
	send := local.to_send()
	drop_owned(local)
	assert probe.get().scheduler_drops == 0
	mut sent := send.spawn[int](ExecFuture{ probe: probe.clone(), value: 9 }, ExecFactory[int]{ probe: probe.clone() }, 'send.v:9')
	assert sent.poll(&ctx).values[0] == 9
	assert probe.get().destinations == ['local', 'alternate', 'local']
	assert probe.get().metadata[0].location == 'local.v:7' && probe.get().metadata[0].spawned > 0
	assert probe.get().future_drops == 3
	drop_owned(send)
	assert probe.get().scheduler_drops == 1
}
fn test_block_timeout_returns_the_original_future_and_timer_forwarding() {
	probe := arc.new(ExecProbe{})
	local := exec_local(&probe)
	assert local.block_on[int](ExecFuture{ probe: probe.clone(), remaining: 2, value: 4 }) == 4
	mut timed := local.block_with_timeout[int](10, ExecFuture{ probe: probe.clone(), remaining: 1, value: 5 })
	assert !timed.completed && timed.futures.len == 1
	ctx := exec_context()
	assert timed.futures[0].poll(&ctx).values[0] == 5
	completed := local.block_with_timeout[int](20, ExecFuture{ probe: probe.clone(), value: 6 })
	assert completed.completed && completed.values[0] == 6
	mut timer := local.timer(12, 'timer')
	assert timer.poll(&ctx).kind == .ready
	assert probe.get().sessions == [u64(42), 42, 42] && probe.get().timeouts == [u64(0), 10, 20]
	assert probe.get().timers == [u64(12)]
}
struct CountRunnable implements Drop { probe arc.Arc[ExecProbe] }
fn (mut runnable CountRunnable) run() { mut p := unsafe { runnable.probe.get() }; p.runs++ }
fn (mut runnable CountRunnable) drop() { mut p := unsafe { runnable.probe.get() }; p.runnable_drops++; runnable.probe.drop() }
fn expired_background(probe &arc.Arc[ExecProbe]) Schedule { executor := new_background_executor(exec_scheduler(probe)); return executor.schedule_with_priority(.low) }
fn test_background_priority_and_weak_scheduler_lifetime() {
	probe := arc.new(ExecProbe{})
	background := new_background_executor(exec_scheduler(&probe))
	ctx := exec_context()
	mut normal := background.spawn[int](ExecFuture{ probe: probe.clone(), value: 1 }, ExecFactory[int]{ probe: probe.clone() }, 'normal')
	mut high := background.spawn_with_priority[int](.high, ExecFuture{ probe: probe.clone(), value: 2 }, ExecFactory[int]{ probe: probe.clone() }, 'high')
	assert normal.poll(&ctx).values[0] == 1 && high.poll(&ctx).values[0] == 2
	assert probe.get().priorities == [.normal, .high]
	assert background.is_test() && background.now() == 123
	mut timer := background.timer(22, 'background timer'); assert timer.poll(&ctx).kind == .ready
	dead := expired_background(&probe)
	assert probe.get().scheduler_drops == 1
	dead.dispatch(runnable(CountRunnable{ probe: probe.clone() }))
	assert probe.get().runs == 0 && probe.get().runnable_drops == 1
}
struct DedicatedIntFactory { probe arc.Arc[ExecProbe] }
fn (mut factory DedicatedIntFactory) start(executor LocalExecutor) Future[int] { assert executor.session_id() == 99; return ExecFuture{ probe: factory.probe.clone(), value: 31 } }
fn (mut factory DedicatedIntFactory) drop() { factory.probe.drop() }
fn tick_dedicated(probe &arc.Arc[ExecProbe], index int) {
	mut state := unsafe { probe.get().dedicated[index].get() }
	ctx := exec_context()
	mut result := state.futures[0].poll(&ctx)
	if result.kind == .ready { state.result = Poll[AnyOutput]{ kind: .ready, values: [result.values.pop()] }; state.finished = true; state.futures.clear() }
}
fn test_dedicated_boxing_queue_execution_and_session_cancellation() {
	probe := arc.new(ExecProbe{})
	local := exec_local(&probe)
	background := new_background_executor(exec_scheduler(&probe))
	mut one := local.spawn_dedicated[int](DedicatedIntFactory{ probe: probe.clone() })
	tick_dedicated(&probe, 0)
	ctx := exec_context()
	assert one.poll(&ctx).values[0] == 31
	dedicated := new_dedicated_executor(&background)
	assert probe.get().capacities == [-1]
	mut task := dedicated.spawn[int](ExecFuture{ probe: probe.clone(), value: 70 }, ExecFactory[int]{ probe: probe.clone() }, 'dedicated:70')
	assert !task.is_ready()
	tick_dedicated(&probe, 1)
	assert task.poll(&ctx).values[0] == 70
	queued := dedicated.spawn[int](ExecFuture{ probe: probe.clone(), value: 71 }, ExecFactory[int]{ probe: probe.clone() }, 'dedicated:71')
	mut fallible := queued.fallible()
	drop_owned(dedicated)
	assert probe.get().dedicated[1].get().cancelled
	assert fallible.poll(&ctx).kind == .ready && fallible.poll(&ctx).values.len == 0
}
fn test_realtime_bounded_queue_and_receive_loop() {
	probe := arc.new(ExecProbe{})
	background := new_background_executor(exec_scheduler(&probe))
	mut task := background.spawn_realtime[int](ExecFuture{ probe: probe.clone(), value: 88 }, ExecFactory[int]{ probe: probe.clone() }, 'audio')
	assert probe.get().capacities == [1] && !task.is_ready()
	mut p := unsafe { probe.get() }
	p.realtime.pop().run()
	ctx := exec_context()
	assert task.poll(&ctx).values[0] == 88
}
