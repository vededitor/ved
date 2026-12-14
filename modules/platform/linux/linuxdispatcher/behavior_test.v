module linuxdispatcher

import sync.arc

__global (
	dispatcher_values = []int{}
	dispatcher_messages = []int{}
	dispatcher_connected = true
	dispatcher_pings = 0
	dispatcher_closed = 0
	dispatcher_tasks = []Runnable{}
	dispatcher_timers = []TimerAfter{}
	dispatcher_runs = []u64{}
	dispatcher_releases = []u64{}
	dispatcher_threads = []string{}
	dispatcher_profile_starts = 0
	dispatcher_profile_ends = 0
	dispatcher_stops = 0
	dispatcher_logs = []string{}
	dispatcher_fail_send = false
	dispatcher_thread_id = u64(99)
)

fn release_handle(_ u64) {}
fn fixture_handle(id u64) Handle { return handle(id, release_handle) }
fn ping_notify(_ &Handle) { dispatcher_pings++ }
fn ping_process(_ &Handle, _ u32, _ u64) !PingResult { return PingResult{fired: true, action: .disable} }
fn ping_poll(_ &Handle, _ PollOperation, _ u64, _ u64) ! {}
fn make_ping(_ &Handle) !PingPair {
	return PingPair{ping: Ping{owner: fixture_handle(1), notify: ping_notify}, source: PingSource{owner: fixture_handle(2), process: ping_process, poll: ping_poll}}
}
fn int_send(_ &Handle, _ Priority, value int) []int {
	if !dispatcher_connected { return [value] }
	dispatcher_values << value
	return []int{}
}
fn int_receive(_ &Handle, _ bool) QueueEvent[int] {
	if dispatcher_values.len > 0 { return QueueEvent[int]{kind: .message, values: [dispatcher_values.pop_left()]} }
	return QueueEvent[int]{kind: if dispatcher_connected { .empty } else { .closed }}
}
fn int_queue(_ &Handle) QueuePair[int] {
	return QueuePair[int]{sender: QueueSender[int]{owner: fixture_handle(3), transmit: int_send}, receiver: QueueReceiver[int]{owner: fixture_handle(4), receive: int_receive}}
}
fn receive_event(event QueueEvent[int]) {
	match event.kind {
		.message { dispatcher_messages << event.values[0] }
		.closed { dispatcher_closed++ }
		.empty {}
	}
}

fn test_calloop_queue_events_and_wakeups() {
	dispatcher_values.clear()
	dispatcher_messages.clear()
	dispatcher_connected = true
	dispatcher_pings = 0
	dispatcher_closed = 0
	mut pair := new_calloop_queue(QueueFactory[int]{owner: fixture_handle(5), make_ping: make_ping, make_queue: int_queue})
	assert pair.receiver.process_events(0, 1, receive_event) or { panic(err) } == .disable
	assert dispatcher_pings == 0
	assert pair.sender.send(.medium, 11).len == 0
	assert dispatcher_pings == 1
	assert pair.receiver.process_events(0, 1, receive_event) or { panic(err) } == .continue_
	assert dispatcher_messages == [11]
	assert dispatcher_pings == 2
	assert pair.receiver.process_events(0, 1, receive_event) or { panic(err) } == .disable
	dispatcher_connected = false
	assert pair.sender.send(.high, 22) == [22]
	assert dispatcher_pings == 2
	assert pair.receiver.process_events(0, 1, receive_event) or { panic(err) } == .remove
	assert dispatcher_closed == 1
	pair.receiver.register(1, 2) or { panic(err) }
	pair.receiver.reregister(1, 2) or { panic(err) }
	pair.receiver.unregister(1) or { panic(err) }
	err := ChannelError{inner: NativeError{message: 'ping failed', error_code: 7}}
	assert err.msg() == 'ping failed' && err.source().code() == 7
}

fn run_native(id u64) { dispatcher_runs << id }
fn release_native(id u64) { dispatcher_releases << id }
fn runnable(id u64) Runnable { return Runnable{id: id, location: 'file:${id}', spawned: 4, run_fn: run_native, release: release_native} }
fn task_send(_ &Handle, _ Priority, value Runnable) []Runnable {
	if dispatcher_fail_send { return [value] }
	dispatcher_tasks << value
	return []Runnable{}
}
fn task_receive(_ &Handle, _ bool) QueueEvent[Runnable] {
	if dispatcher_tasks.len > 0 { return QueueEvent[Runnable]{kind: .message, values: [dispatcher_tasks.pop_left()]} }
	return QueueEvent[Runnable]{kind: .closed}
}
fn timer_send(_ &Handle, _ Priority, value TimerAfter) []TimerAfter {
	if dispatcher_fail_send { return [value] }
	dispatcher_timers << value
	return []TimerAfter{}
}
fn timer_receive(_ &Handle, _ bool) QueueEvent[TimerAfter] {
	if dispatcher_timers.len > 0 { return QueueEvent[TimerAfter]{kind: .message, values: [dispatcher_timers.pop_left()]} }
	return QueueEvent[TimerAfter]{kind: .closed}
}
fn task_queue(_ &Handle) QueuePair[Runnable] { return QueuePair[Runnable]{sender: QueueSender[Runnable]{owner: fixture_handle(6), transmit: task_send}, receiver: QueueReceiver[Runnable]{owner: fixture_handle(7), receive: task_receive}} }
fn timer_queue(_ &Handle) QueuePair[TimerAfter] { return QueuePair[TimerAfter]{sender: QueueSender[TimerAfter]{owner: fixture_handle(8), transmit: timer_send}, receiver: QueueReceiver[TimerAfter]{owner: fixture_handle(9), receive: timer_receive}} }
fn parallelism(_ &Handle) ?int { return 1 }
fn current_thread(_ &Handle) u64 { return dispatcher_thread_id }
fn spawn_worker(_ &Handle, name &string, _ Worker) !Handle { dispatcher_threads << name.clone(); return fixture_handle(10) }
fn spawn_timer(_ &Handle, name &string, _ TimerThread) !Handle { dispatcher_threads << name.clone(); return fixture_handle(11) }
fn schedule(_ &Handle, timer TimerTask) ! {
	mut owned := timer
	assert owned.duration_ns == 100
	assert owned.fire() == .drop
	assert owned.fire() == .drop
}
fn stop_timers(_ &Handle) { dispatcher_stops++ }
fn realtime(_ &Handle, task RealtimeTask) !Handle { task.run(); return fixture_handle(12) }
fn fifo(_ &Handle, priority int) ! { assert priority == 65; return error('permission denied') }
fn start_profile(_ &Handle, spawned i64, location &string) { assert spawned == 4 && location.starts_with('file:'); dispatcher_profile_starts++ }
fn end_profile(_ &Handle) { dispatcher_profile_ends++ }
fn log_message(_ &Handle, message &string) { dispatcher_logs << message.clone() }
fn runtime() Runtime { return Runtime{owner: fixture_handle(20), parallelism: parallelism, thread_id: current_thread, background_queue: task_queue, timer_queue: timer_queue, spawn_worker: spawn_worker, spawn_timer: spawn_timer, schedule: schedule, stop_timers: stop_timers, spawn_realtime: realtime, set_fifo: fifo, profile_start: start_profile, profile_end: end_profile, log: log_message} }

fn test_dispatch_workers_timers_shutdown_and_realtime() {
	dispatcher_tasks.clear()
	dispatcher_timers.clear()
	dispatcher_runs.clear()
	dispatcher_releases.clear()
	dispatcher_threads.clear()
	dispatcher_logs.clear()
	dispatcher_profile_starts = 0
	dispatcher_profile_ends = 0
	dispatcher_stops = 0
	dispatcher_fail_send = false
	dispatcher_thread_id = 99
	shared_handle := fixture_handle(1)
	queue := task_queue(&shared_handle)
	sender := new_sender(queue.sender.clone(), Ping{owner: fixture_handle(2), notify: ping_notify})
	dispatcher := new(sender, runtime())
	assert dispatcher_threads == ['Worker-0', 'Worker-1', 'Timer']
	assert dispatcher.is_main_thread()
	dispatcher_thread_id = 100
	assert !dispatcher.is_main_thread()
	dispatcher.dispatch(runnable(31), .high)
	dispatcher.dispatch_on_main_thread(runnable(32), .medium)
	worker := Worker{runtime: runtime(), receiver: queue.receiver.clone()}
	worker.run()
	assert dispatcher_runs == [u64(31), 32]
	assert dispatcher_releases == [u64(31), 32]
	dispatcher.dispatch_after(100, runnable(33))
	timers := timer_queue(&shared_handle)
	timer_thread := TimerThread{runtime: runtime(), receiver: timers.receiver.clone()}
	timer_thread.run()
	assert dispatcher_runs == [u64(31), 32, 33]
	assert dispatcher_stops == 1
	assert dispatcher_profile_starts == 3 && dispatcher_profile_ends == 3
	dispatcher.spawn_realtime(runnable(34))
	assert dispatcher_runs.last() == 34
	assert dispatcher_logs == ['failed to set realtime thread priority']
	dispatcher_fail_send = true
	dispatcher.dispatch_on_main_thread(runnable(35), .low)
	dispatcher.dispatch_after(100, runnable(36))
	assert 35 !in dispatcher_releases && 36 !in dispatcher_releases
	assert dispatcher_releases == [u64(31), 32, 33, 34]
}

fn worker_lease_scope() []arc.Weak[NativeOwner] {
	runtime_owner := runtime()
	queue := task_queue(&runtime_owner.owner)
	weak_runtime := runtime_owner.owner.owner.downgrade()
	weak_receiver := queue.receiver.owner.owner.downgrade()
	worker := Worker{runtime: runtime_owner, receiver: queue.receiver.clone()}
	worker.run()
	return [weak_runtime, weak_receiver]
}
fn timer_lease_scope() []arc.Weak[NativeOwner] {
	runtime_owner := runtime()
	queue := timer_queue(&runtime_owner.owner)
	weak_runtime := runtime_owner.owner.owner.downgrade()
	weak_receiver := queue.receiver.owner.owner.downgrade()
	timer_thread := TimerThread{runtime: runtime_owner, receiver: queue.receiver.clone()}
	timer_thread.run()
	return [weak_runtime, weak_receiver]
}
fn realtime_lease_scope() arc.Weak[NativeOwner] {
	runtime_owner := runtime()
	weak := runtime_owner.owner.owner.downgrade()
	task := RealtimeTask{runtime: runtime_owner, runnables: [runnable(100)]}
	// The fixture's FIFO setup fails; the closure still runs and all owners drop.
	task.run()
	return weak
}
fn test_worker_timer_and_realtime_receiver_leases_are_released() {
	dispatcher_tasks.clear()
	dispatcher_timers.clear()
	workers := worker_lease_scope()
	for index in 0 .. workers.len { assert workers[index].upgrade() == none }
	timers := timer_lease_scope()
	for index in 0 .. timers.len { assert timers[index].upgrade() == none }
	realtime := realtime_lease_scope()
	assert realtime.upgrade() == none
	assert dispatcher_runs.last() == 100 && dispatcher_releases.last() == 100
}
