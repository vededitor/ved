// SPDX-License-Identifier: Apache-2.0
module webdispatcher

import sync.arc

struct BrowserConfig implements Copy { buffer bool = true atomics bool = true shared_buffer bool = true atomics_error bool wait_function bool = true wait_error bool global_error bool idle bool = true idle_error bool timeout_error bool idle_schedule_error bool hardware f64 = 1 }
enum ScheduleKind { timeout microtask idle }
struct ScheduleRecord implements Copy { kind ScheduleKind millis i32 timeout ?u32 }
enum WaitMode { synchronous asynchronous failed }
struct TraceData {
mut:
	thread_id u64 = 1
	callbacks []ScheduledCallback
	wakers []WakerTask
	workers []WorkerTask
	injections []Runnable
	schedules []ScheduleRecord
	worker_names []string
	operations []string
	runs []int
	closed_actions []int
	logs []string
	log_levels []LogLevel
	idle_probes int
	window_closes int
	thread_detaches int
	deadline_closes int
	deadline_reads int
	idle_observations []Duration
	promise_waits int
	promise_closes int
	wait_mode WaitMode
	promise_rejects bool
}
struct TraceState { mut: data shared TraceData }
struct TestBrowser { config BrowserConfig mut: trace arc.Arc[TraceState] }
fn new_test_window(trace arc.Arc[TraceState], config BrowserConfig) Window { return new_window(TestBrowser{trace: trace, config: config}) }
fn (host &TestBrowser) has_global(name &string) !bool { if host.config.global_error { return error('reflection denied') }; return if *name == 'SharedArrayBuffer' { host.config.buffer } else { host.config.atomics } }
fn (host &TestBrowser) shared_memory_buffer() bool { return host.config.shared_buffer }
fn (host &TestBrowser) get_atomics() ! { if host.config.atomics_error { return error('Atomics lookup failed') } }
fn (host &TestBrowser) get_wait_async_is_function() !bool { if host.config.wait_error { return error('waitAsync lookup failed') }; return host.config.wait_function }
fn (host &TestBrowser) current_thread_id() u64 { cell := host.trace.get(); rlock cell.data { return cell.data.thread_id } }
fn (host &TestBrowser) hardware_concurrency() f64 { return host.config.hardware }
fn (host &TestBrowser) window_available() bool { return true }
fn (host &TestBrowser) now() Instant { return Instant{nanoseconds: 12345} }
fn (host &TestBrowser) has_idle_callback() !bool { cell := host.trace.get(); lock cell.data { cell.data.idle_probes++ }; if host.config.idle_error { return error('idle reflection failed') }; return host.config.idle }
fn (host &TestBrowser) set_timeout(callback ScheduledCallback, millis i32) ! {
	if host.config.timeout_error { mut owned := callback; defer { owned.drop() }; return error('timeout failed') }
	cell := host.trace.get(); lock cell.data { cell.data.schedules << ScheduleRecord{kind: .timeout, millis: millis}; cell.data.callbacks << callback }
}
fn (host &TestBrowser) queue_microtask(callback ScheduledCallback) { cell := host.trace.get(); lock cell.data { cell.data.schedules << ScheduleRecord{kind: .microtask}; cell.data.callbacks << callback } }
fn (host &TestBrowser) request_idle_callback(callback ScheduledCallback, timeout ?u32) ! {
	if host.config.idle_schedule_error { mut owned := callback; defer { owned.drop() }; return error('idle registration failed') }
	cell := host.trace.get(); lock cell.data { cell.data.schedules << ScheduleRecord{kind: .idle, timeout: timeout}; cell.data.callbacks << callback }
}
fn (host &TestBrowser) atomics_store(view &SignalView, value i32) ! { cell := host.trace.get(); lock cell.data { cell.data.operations << 'store:${value}' }; view.store(value) }
fn (host &TestBrowser) atomics_notify(view &SignalView) ! { cell := host.trace.get(); lock cell.data { cell.data.operations << 'notify' }; assert view.length() == 1 }
fn (host &TestBrowser) wait_async(view &SignalView, expected i32) !WaitResult {
	assert expected == 0
	cell := host.trace.get()
	mut mode := WaitMode.synchronous
	lock cell.data { cell.data.operations << 'wait'; mode = cell.data.wait_mode }
	if mode == .failed { return error('test wait failed') }
	if mode == .asynchronous { return asynchronous_wait(new_promise(TestPromise{trace: host.trace.clone(), view: view.clone()})) }
	inject(&host.trace, view)
	return synchronous_wait()
}
fn (host &TestBrowser) spawn_local(task WakerTask) { cell := host.trace.get(); lock cell.data { cell.data.wakers << task } }
fn (host &TestBrowser) spawn_worker(name string, task WorkerTask) !WorkerHandle {
	cell := host.trace.get(); lock cell.data { cell.data.worker_names << name; cell.data.workers << task }
	return new_worker_handle(TestThreadHandle{trace: host.trace.clone()})
}
fn (host &TestBrowser) log(level LogLevel, message &string) { cell := host.trace.get(); lock cell.data { cell.data.logs << message.clone(); cell.data.log_levels << level } }
fn (mut host TestBrowser) close() { cell := host.trace.get(); lock cell.data { cell.data.window_closes++ }; host.trace.drop() }
struct TestThreadHandle { mut: trace arc.Arc[TraceState] }
fn (mut handle TestThreadHandle) detach() { cell := handle.trace.get(); lock cell.data { cell.data.thread_detaches++ }; handle.trace.drop() }
struct TestPromise { mut: trace arc.Arc[TraceState] view SignalView }
fn (mut promise TestPromise) wait() ! {
	cell := promise.trace.get(); mut reject := false
	lock cell.data { cell.data.promise_waits++; cell.data.operations << 'await'; reject = cell.data.promise_rejects }
	inject(&promise.trace, &promise.view)
	if reject { return error('rejected promise') }
}
fn (mut promise TestPromise) close() { cell := promise.trace.get(); lock cell.data { cell.data.promise_closes++ }; promise.view.drop(); promise.trace.drop() }
fn inject(trace &arc.Arc[TraceState], view &SignalView) {
	cell := trace.get()
	mut injections := []Runnable{}
	lock cell.data { for cell.data.injections.len > 0 { injections << cell.data.injections.pop_left() } }
	for injections.len > 0 {
		runnable := injections.pop_left()
		view.owner.get().sender.spin_send(.high, item_for(.runnable, runnable, 0, none))
		view.store(1)
	}
	unsafe { injections.free() }
}
struct RecordAction { id int mut: trace arc.Arc[TraceState] tokens []arc.Arc[string] }
fn new_action(trace &arc.Arc[TraceState], id int) Runnable { return new_runnable(RecordAction{id: id, trace: trace.clone()}) }
fn (action &RecordAction) debug() string { return 'Runnable(${action.id})' }
fn (mut action RecordAction) run() { cell := action.trace.get(); lock cell.data { cell.data.runs << action.id; cell.data.operations << 'run:${action.id}' } }
fn (mut action RecordAction) close() { cell := action.trace.get(); lock cell.data { cell.data.closed_actions << action.id }; for action.tokens.len > 0 { mut token := action.tokens.pop(); token.drop() }; unsafe { action.tokens.free() }; action.trace.drop() }
struct TestDeadline { mut: trace arc.Arc[TraceState] }
fn (deadline &TestDeadline) time_remaining_ms() f64 { cell := deadline.trace.get(); lock cell.data { cell.data.deadline_reads++; return if cell.data.deadline_reads == 1 { 12.5 } else { 7.0 } } }
fn (mut deadline TestDeadline) close() { cell := deadline.trace.get(); lock cell.data { cell.data.deadline_closes++ }; deadline.trace.drop() }
struct IdleAction { mut: window Window trace arc.Arc[TraceState] }
fn (action &IdleAction) debug() string { return 'IdleAction' }
fn (mut action IdleAction) run() {
	first := action.window.current_idle_time_remaining() or { panic('missing current idle deadline') }
	second := action.window.current_idle_time_remaining() or { panic('missing second idle deadline') }
	cell := action.trace.get(); lock cell.data { cell.data.idle_observations << first; cell.data.idle_observations << second }
}
fn (mut action IdleAction) close() { action.window.drop(); action.trace.drop() }
fn set_thread(trace &arc.Arc[TraceState], id u64) { cell := trace.get(); lock cell.data { cell.data.thread_id = id } }
fn take_callback(trace &arc.Arc[TraceState]) ScheduledCallback { cell := trace.get(); lock cell.data { return cell.data.callbacks.pop_left() } }
fn take_waker(trace &arc.Arc[TraceState]) WakerTask { cell := trace.get(); lock cell.data { return cell.data.wakers.pop_left() } }
fn take_worker(trace &arc.Arc[TraceState]) WorkerTask { cell := trace.get(); lock cell.data { return cell.data.workers.pop_left() } }
fn callback_count(trace &arc.Arc[TraceState]) int { cell := trace.get(); rlock cell.data { return cell.data.callbacks.len } }
fn waker_count(trace &arc.Arc[TraceState]) int { cell := trace.get(); rlock cell.data { return cell.data.wakers.len } }
fn worker_count(trace &arc.Arc[TraceState]) int { cell := trace.get(); rlock cell.data { return cell.data.workers.len } }
fn cancel_all(trace &arc.Arc[TraceState]) {
	for callback_count(trace) > 0 { mut item := take_callback(trace); item.drop() }
	for waker_count(trace) > 0 { mut item := take_waker(trace); item.drop() }
	for worker_count(trace) > 0 { mut item := take_worker(trace); item.drop() }
}

fn test_capability_probes_fallback_and_main_thread_scheduling() {
	trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), BrowserConfig{wait_function: false}); defer { window.drop() }
	assert shared_memory_supported(&window) && !wait_async_supported(&window)
	mut dispatcher := new(window.clone(), true, BuildOptions{multithreaded: true}); defer { dispatcher.drop() }
	assert !dispatcher.supports_threads && dispatcher.is_main_thread() && dispatcher.now().nanoseconds == 12345
	dispatcher.dispatch(new_action(&trace, 1), .high)
	dispatcher.dispatch_on_main_thread(new_action(&trace, 2), .realtime_audio)
	dispatcher.dispatch_after(Duration{seconds: ~u64(0)}, new_action(&trace, 3))
	dispatcher.spawn_realtime(new_action(&trace, 4))
	cell := trace.get(); rlock cell.data { assert cell.data.logs.len == 1; assert cell.data.workers.len == 0 && cell.data.wakers.len == 0; assert cell.data.runs.len == 0; assert cell.data.schedules[0].kind == .timeout && cell.data.schedules[0].millis == 0; assert cell.data.schedules[1].kind == .microtask; assert cell.data.schedules[2].millis == 2147483647; assert cell.data.schedules[3].kind == .microtask }
	for callback_count(&trace) > 0 { take_callback(&trace).invoke() }
	rlock cell.data { assert cell.data.runs == [1, 2, 3, 4] && cell.data.closed_actions == [1, 2, 3, 4] }
}
fn test_reflection_failures_and_build_flags_disable_thread_startup() {
	for config in [BrowserConfig{buffer: false}, BrowserConfig{atomics: false}, BrowserConfig{shared_buffer: false}, BrowserConfig{global_error: true}] {
		trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), config); defer { window.drop() }; assert !shared_memory_supported(&window)
	}
	for config in [BrowserConfig{atomics_error: true}, BrowserConfig{wait_error: true}] {
		trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), config); defer { window.drop() }; assert !wait_async_supported(&window)
	}
	trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), BrowserConfig{}); defer { window.drop() }
	mut compiled_out := new(window.clone(), true, BuildOptions{}); defer { compiled_out.drop() }; assert !compiled_out.supports_threads
	mut denied := new(window.clone(), false, BuildOptions{multithreaded: true}); defer { denied.drop() }; assert !denied.supports_threads
	cell := trace.get(); rlock cell.data { assert cell.data.logs.len == 0 && cell.data.workers.len == 0 && cell.data.wakers.len == 0 }
}
fn test_workers_minimum_hardware_count_queue_and_disconnected_receiver() {
	trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), BrowserConfig{}); defer { window.drop() }
	mut dispatcher := new(window.clone(), true, BuildOptions{multithreaded: true})
	assert dispatcher.supports_threads && worker_count(&trace) == 2 && waker_count(&trace) == 1
	dispatcher.dispatch(new_action(&trace, 1), .medium)
	set_thread(&trace, 2); assert !dispatcher.is_main_thread(); dispatcher.dispatch(new_action(&trace, 2), .medium)
	dispatcher.drop()
	for worker_count(&trace) > 0 { take_worker(&trace).run() }
	cancel_all(&trace)
	cell := trace.get(); rlock cell.data { assert cell.data.worker_names == ['background-worker-0', 'background-worker-1']; assert cell.data.runs == [1, 2] && cell.data.closed_actions == [1, 2]; assert cell.data.thread_detaches == 2; assert cell.data.logs.len == 2 }
	other_trace := arc.new(TraceState{}); mut other_window := new_test_window(other_trace.clone(), BrowserConfig{hardware: 3.9}); defer { other_window.drop() }
	mut other := new(other_window.clone(), true, BuildOptions{multithreaded: true}); defer { other.drop() }; assert worker_count(&other_trace) == 3
	other.dispatch(new_action(&other_trace, 4), .high)
	cancel_all(&other_trace)
	other.dispatch(new_action(&other_trace, 3), .high)
	other_cell := other_trace.get(); rlock other_cell.data { assert other_cell.data.closed_actions == [3] && other_cell.data.runs.len == 0; assert other_cell.data.logs == ['dispatch: failed to send to background queue: SendError(Runnable(3))'] }
	other.drop()
	rlock other_cell.data { assert other_cell.data.closed_actions == [3, 4] }
}
fn test_worker_mailbox_executes_immediate_and_defers_timers_and_idle() {
	trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), BrowserConfig{}); defer { window.drop() }
	mut dispatcher := new(window.clone(), false, BuildOptions{}); defer { dispatcher.drop() }
	set_thread(&trace, 2)
	dispatcher.dispatch_on_main_thread(new_action(&trace, 1), .high)
	set_thread(&trace, 1); dispatcher.main_thread_mailbox.drain(&window)
	assert callback_count(&trace) == 0
	set_thread(&trace, 2); dispatcher.spawn_realtime(new_action(&trace, 2)); set_thread(&trace, 1); dispatcher.main_thread_mailbox.drain(&window)
	set_thread(&trace, 2); dispatcher.dispatch_after(milliseconds(33), new_action(&trace, 3)); set_thread(&trace, 1); dispatcher.main_thread_mailbox.drain(&window)
	take_callback(&trace).invoke()
	set_thread(&trace, 2); dispatcher.dispatch_on_main_thread_when_idle(new_action(&trace, 4), milliseconds(9)); assert dispatcher.idle_time_remaining() == none; set_thread(&trace, 1); dispatcher.main_thread_mailbox.drain(&window)
	deadline := new_idle_deadline(TestDeadline{trace: trace.clone()}); take_callback(&trace).invoke_idle(deadline)
	cell := trace.get(); rlock cell.data { assert cell.data.runs == [1, 2, 3, 4]; assert cell.data.schedules.len == 2; assert cell.data.schedules[0].millis == 33 && cell.data.schedules[1].kind == .idle; assert cell.data.schedules[1].timeout or { 0 } == 9; assert cell.data.operations.filter(it == 'notify').len == 4 }
}
fn test_waker_rearms_then_drains_and_handles_sync_async_and_rejection() {
	trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), BrowserConfig{}); defer { window.drop() }
	mut mailbox := new_mailbox(); defer { mailbox.drop() }; mailbox.run_waker_loop(window.clone())
	mut task := take_waker(&trace); defer { task.drop() }
	mailbox.post(&window, .high, item_for(.runnable, new_action(&trace, 1), 0, none))
	cell := trace.get(); lock cell.data { cell.data.operations.clear(); cell.data.injections << new_action(&trace, 2) }
	assert task.step()
	rlock cell.data { assert cell.data.operations == ['store:0', 'run:1', 'wait', 'run:2']; assert cell.data.promise_waits == 0 }
	lock cell.data { cell.data.operations.clear(); cell.data.wait_mode = .asynchronous; cell.data.promise_rejects = true; cell.data.injections << new_action(&trace, 3) }
	assert task.step()
	rlock cell.data { assert cell.data.operations == ['store:0', 'wait', 'await', 'run:3']; assert cell.data.promise_waits == 1 && cell.data.promise_closes == 1 }
	lock cell.data { cell.data.wait_mode = .failed }
	assert !task.step()
	rlock cell.data { assert cell.data.logs.len == 1 && cell.data.logs[0].contains('Atomics.waitAsync failed: test wait failed'); assert cell.data.closed_actions == [1, 2, 3] }
}
fn test_idle_deadline_is_live_cleared_and_timeout_clamped() {
	trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), BrowserConfig{}); defer { window.drop() }
	mut dispatcher := new(window.clone(), false, BuildOptions{}); defer { dispatcher.drop() }
	assert dispatcher.idle_time_remaining() == none
	dispatcher.dispatch_on_main_thread_when_idle(new_runnable(IdleAction{window: window.clone(), trace: trace.clone()}), Duration{seconds: ~u64(0)})
	dispatcher.dispatch_on_main_thread_when_idle(new_action(&trace, 2), none)
	deadline := new_idle_deadline(TestDeadline{trace: trace.clone()}); weak := deadline.owner.downgrade()
	take_callback(&trace).invoke_idle(deadline)
	gone := weak.upgrade() == none; assert gone
	assert dispatcher.idle_time_remaining() == none
	mut canceled := take_callback(&trace); canceled.drop()
	cell := trace.get(); rlock cell.data { assert cell.data.idle_probes == 1; assert cell.data.schedules[0].timeout or { 0 } == 4294967295; assert cell.data.schedules[1].timeout == none; assert cell.data.idle_observations == [Duration{nanoseconds: 12500000}, Duration{nanoseconds: 7000000}]; assert cell.data.deadline_closes == 1 && cell.data.deadline_reads == 2 }
}
fn test_safari_idle_fallback_and_reflection_error_cache() {
	for config in [BrowserConfig{idle: false}, BrowserConfig{idle_error: true}] {
		trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), config); defer { window.drop() }
		mut dispatcher := new(window.clone(), false, BuildOptions{}); defer { dispatcher.drop() }
		dispatcher.dispatch_on_main_thread_when_idle(new_action(&trace, 1), milliseconds(10)); dispatcher.dispatch_on_main_thread_when_idle(new_action(&trace, 2), none)
		for callback_count(&trace) > 0 { take_callback(&trace).invoke() }
		assert dispatcher.idle_time_remaining() == none
		cell := trace.get(); rlock cell.data { assert cell.data.idle_probes == 1; assert cell.data.schedules[0].kind == .timeout && cell.data.schedules[0].millis == 0; assert cell.data.runs == [1, 2] }
	}
}
fn test_registration_errors_drop_payloads_and_waker_capability_guard() {
	trace := arc.new(TraceState{}); mut window := new_test_window(trace.clone(), BrowserConfig{timeout_error: true, idle_schedule_error: true, shared_buffer: false}); defer { window.drop() }
	mut dispatcher := new(window.clone(), false, BuildOptions{}); defer { dispatcher.drop() }
	dispatcher.dispatch_on_main_thread(new_action(&trace, 1), .low); dispatcher.dispatch_after(milliseconds(10), new_action(&trace, 2)); dispatcher.dispatch_on_main_thread_when_idle(new_action(&trace, 3), none)
	mut mailbox := new_mailbox(); defer { mailbox.drop() }; mailbox.run_waker_loop(window.clone())
	cell := trace.get(); rlock cell.data { assert cell.data.closed_actions == [1, 2, 3]; assert cell.data.runs.len == 0 && cell.data.callbacks.len == 0 && cell.data.wakers.len == 0; assert cell.data.logs.len == 2 }
}
fn retained_idle_callback(trace &arc.Arc[TraceState]) (arc.Weak[WindowState], arc.Weak[string]) {
	mut window := new_test_window(trace.clone(), BrowserConfig{}); defer { window.drop() }; weak := window.owner.downgrade()
	mut dispatcher := new(window.clone(), false, BuildOptions{}); defer { dispatcher.drop() }
	token := arc.new('capture'.to_owned()); token_weak := token.downgrade()
	dispatcher.dispatch_on_main_thread_when_idle(new_runnable(RecordAction{id: 9, trace: trace.clone(), tokens: [token]}), none)
	return weak, token_weak
}
fn retained_signal_view() (SignalView, arc.Weak[MailboxState]) {
	mut mailbox := new_mailbox(); defer { mailbox.drop() }; weak := mailbox.owner.downgrade(); return mailbox.signal_view(), weak
}
fn test_callbacks_and_signal_views_retain_actual_allocations_until_release() {
	trace := arc.new(TraceState{}); weak, token_weak := retained_idle_callback(&trace)
	mut live := weak.upgrade() or { panic('callback lost window') }; live.drop()
	mut token_live := token_weak.upgrade() or { panic('callback lost captured payload') }; token_live.drop()
	mut callback := take_callback(&trace); callback.drop()
	gone := weak.upgrade() == none; token_gone := token_weak.upgrade() == none; assert gone && token_gone
	cell := trace.get(); rlock cell.data { assert cell.data.window_closes == 1 && cell.data.closed_actions == [9] }
	mut view, mailbox_weak := retained_signal_view(); view.store(7); assert view.load() == 7 && view.length() == 1
	mut clone := view.clone(); view.drop(); assert clone.load() == 7; clone.drop()
	mailbox_gone := mailbox_weak.upgrade() == none; assert mailbox_gone
 mut queued_view, queued_weak := retained_queued_signal(&trace)
 mut queued_alive := queued_weak.upgrade() or { panic('queued runnable released early') }; queued_alive.drop()
 queued_view.drop()
 queued_gone := queued_weak.upgrade() == none; assert queued_gone
 rlock cell.data { assert cell.data.closed_actions == [9, 10] && cell.data.runs.len == 0 && cell.data.window_closes == 2 }
}

fn retained_queued_signal(trace &arc.Arc[TraceState]) (SignalView, arc.Weak[string]) {
 mut window := new_test_window(trace.clone(), BrowserConfig{}); defer { window.drop() }
 mut mailbox := new_mailbox(); defer { mailbox.drop() }
 token := arc.new('queued capture'.to_owned()); weak := token.downgrade()
 mailbox.post(&window, .high, item_for(.runnable, new_runnable(RecordAction{id: 10, trace: trace.clone(), tokens: [token]}), 0, none))
 return mailbox.signal_view(), weak
}
