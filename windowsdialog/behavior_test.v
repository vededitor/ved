module windowsdialog

import sync.arc

__global (
	fixture_tasks = []DialogTask[string, string]{}
	fixture_jobs = []NativeJob[string, string]{}
	fixture_slot = CancellationSlot{}
	fixture_events = []string{}
	fixture_posted = []uint{}
	fixture_spawn_error = false
	fixture_com_error = false
	fixture_timer_error = false
	fixture_kill_error = false
	fixture_enum_error = false
	fixture_post_error = false
	fixture_dialog_calls = 0
)
fn fixture_reset() {
	fixture_tasks.clear()
	fixture_jobs.clear()
	fixture_slot.clear()
	fixture_events.clear()
	fixture_posted.clear()
	fixture_spawn_error = false
	fixture_com_error = false
	fixture_timer_error = false
	fixture_kill_error = false
	fixture_enum_error = false
	fixture_post_error = false
	fixture_dialog_calls = 0
}
fn fixture_co_initialize() ! {
	fixture_events << 'co_init'
	if fixture_com_error { return error('COM initialization failed') }
}
fn fixture_co_uninitialize() { fixture_events << 'co_uninit' }
fn fixture_set_timer(interval uint) uint {
	assert interval == 100
	fixture_events << 'set_timer'
	return if fixture_timer_error { uint(0) } else { uint(73) }
}
fn fixture_kill_timer(timer uint) ! {
	assert timer == 73 && !fixture_slot.requested() && fixture_slot.current.len == 0
	fixture_events << 'kill_timer'
	if fixture_kill_error { return error('KillTimer failed') }
}
fn fixture_last_error() string { return 'native timer error'.to_owned() }
fn fixture_thread_slot() &CancellationSlot { return unsafe { &CancellationSlot(voidptr(&fixture_slot)) } }
fn fixture_thread_id() u32 { return 42 }
fn fixture_enumerate_windows(thread_id u32, callback fn (uint, &NativeApi) bool, api &NativeApi) ! {
	assert thread_id == 42
	fixture_events << 'enum_windows'
	if fixture_enum_error { return error('EnumThreadWindows failed') }
	for hwnd in [uint(1), uint(2), uint(3), uint(4)] { assert callback(hwnd, api) }
}
fn fixture_class_name(hwnd uint, limit uint) []u16 {
	assert limit == 32
	return match hwnd {
		1, 3 { [u16(`#`), u16(`3`), u16(`2`), u16(`7`), u16(`7`), u16(`0`)] }
		2 { [u16(`C`), u16(`O`), u16(`M`)] }
		else { [u16(`#`), u16(`3`), u16(`2`), u16(`7`), u16(`7`), u16(`0`), u16(`x`)] }
	}
}
fn fixture_post_close(hwnd uint) ! {
	fixture_posted << hwnd
	if fixture_post_error { return error('PostMessageW failed') }
}
fn fixture_log_error(message &string) { fixture_events << message.clone() }
fn fixture_api() NativeApi {
	return NativeApi{co_initialize: fixture_co_initialize, co_uninitialize: fixture_co_uninitialize, set_timer: fixture_set_timer, kill_timer: fixture_kill_timer, last_error: fixture_last_error, thread_slot: fixture_thread_slot, current_thread_id: fixture_thread_id, enumerate_windows: fixture_enumerate_windows, class_name: fixture_class_name, post_close: fixture_post_close, log_error: fixture_log_error}
}
fn fixture_spawn(task DialogTask[string, string]) { fixture_tasks << task }
fn fixture_spawn_native(name &string, job NativeJob[string, string]) ! {
	assert *name == 'windows-native-dialog'
	fixture_events << 'spawn_native'
	if fixture_spawn_error { return error('native thread spawn failed') }
	fixture_jobs << job
}
fn fixture_executor() ForegroundExecutor[string, string] {
	return ForegroundExecutor[string, string]{api: fixture_api(), spawn: fixture_spawn, spawn_native: fixture_spawn_native}
}
fn fixture_dialog(context string, hwnd uint) !string {
	fixture_dialog_calls++
	fixture_events << 'dialog:${hwnd}'
	if context == 'cancel' || context == 'cancel_error' { fixture_slot.current[0].request() }
	if context == 'fail' || context == 'cancel_error' { return error('native dialog failed') }
	return '${context}:${hwnd}'
}
fn fixture_run_job() { fixture_jobs.pop_left().run() }

fn test_owner_serialization_close_and_idle_wait_without_blocking() {
	fixture_reset()
	executor := fixture_executor()
	owner := new_owner(23)
	mut first := show_dialog[string, string]([owner.clone()], &executor, 'first'.to_owned(), fixture_dialog)
	mut second := show_dialog[string, string]([owner.clone()], &executor, 'second'.to_owned(), fixture_dialog)
	assert first.poll().state == .pending
	assert !fixture_tasks[0].poll() && owner.is_busy()
	assert !fixture_tasks[1].poll() && fixture_jobs.len == 1
	mut idle := owner.when_idle()
	assert !idle.poll()
	fixture_run_job()
	assert owner.is_busy() && !idle.poll()
	assert fixture_tasks[0].poll()
	result := first.poll()
	assert result.state == .ready && result.values == ['first:23'] && result.error == ''
	assert !fixture_tasks[1].poll() && fixture_jobs.len == 1
	owner.close()
	assert owner.is_closed() && !idle.poll()
	fixture_run_job()
	assert fixture_dialog_calls == 1 && owner.is_busy()
	assert fixture_tasks[1].poll() && !owner.is_busy() && idle.poll()
	cancelled := second.poll()
	assert cancelled.state == .ready && cancelled.error == 'dialog cancelled'
	mut closed := show_dialog[string, string]([owner.clone()], &executor, 'closed'.to_owned(), fixture_dialog)
	assert fixture_tasks.len == 2
	assert closed.poll().error == 'dialog owner has closed'
}

fn test_caller_cancellation_keeps_owner_locked_through_native_completion() {
	fixture_reset()
	executor := fixture_executor()
	owner := new_owner(55)
	mut active := show_dialog[string, string]([owner.clone()], &executor, 'active'.to_owned(), fixture_dialog)
	mut queued := show_dialog[string, string]([owner.clone()], &executor, 'queued'.to_owned(), fixture_dialog)
	assert !fixture_tasks[0].poll()
	queued.cancel()
	assert fixture_tasks[1].poll() && fixture_jobs.len == 1 && owner.is_busy()
	active.cancel()
	assert !fixture_tasks[0].poll() && owner.is_busy()
	mut idle := owner.when_idle()
	assert !idle.poll()
	fixture_run_job()
	assert fixture_dialog_calls == 0 && owner.is_busy()
	assert fixture_tasks[0].poll() && idle.poll() && !owner.is_busy()
	assert active.poll().state == .closed
	// A close after submission, before the foreground lock is acquired, drops
	// the sender exactly as the source's early-return branch does.
	mut delayed := show_dialog[string, string]([owner.clone()], &executor, 'delayed'.to_owned(), fixture_dialog)
	owner.close()
	assert fixture_tasks[2].poll()
	assert delayed.poll().state == .closed
}

fn test_native_guards_cleanup_and_cancellation_override_dialog_results() {
	fixture_reset()
	executor := fixture_executor()
	for context in ['ok', 'fail', 'cancel', 'cancel_error'] {
		mut receiver := show_dialog[string, string]([]DialogOwner{}, &executor, context.clone(), fixture_dialog)
		index := fixture_tasks.len - 1
		assert !fixture_tasks[index].poll()
		fixture_run_job()
		assert fixture_slot.current.len == 0
		assert fixture_tasks[index].poll()
		result := receiver.poll()
		assert result.state == .ready
		if context == 'ok' { assert result.values == ['ok:0'] }
		else if context == 'fail' { assert result.error == 'native dialog failed' }
		else { assert result.error == 'dialog cancelled' }
		assert fixture_events[fixture_events.len - 2..] == ['kill_timer', 'co_uninit']
	}
}

fn test_spawn_com_timer_and_worker_channel_failures_release_owner() {
	for kind in ['spawn', 'com', 'timer', 'channel'] {
		fixture_reset()
		executor := fixture_executor()
		owner := new_owner(7)
		fixture_spawn_error = kind == 'spawn'
		fixture_com_error = kind == 'com'
		fixture_timer_error = kind == 'timer'
		mut receiver := show_dialog[string, string]([owner.clone()], &executor, 'failure'.to_owned(), fixture_dialog)
		if kind == 'spawn' { assert fixture_tasks[0].poll() }
		else {
			assert !fixture_tasks[0].poll()
			if kind == 'channel' { fixture_jobs.clear() } else { fixture_run_job() }
			assert fixture_tasks[0].poll()
		}
		assert !owner.is_busy() && fixture_dialog_calls == 0
		result := receiver.poll()
		assert result.state == .ready && result.values.len == 0
		match kind {
			'spawn' { assert result.error == 'native thread spawn failed'; assert fixture_events == ['spawn_native'] }
			'com' { assert result.error == 'COM initialization failed'; assert fixture_events == ['spawn_native', 'co_init'] }
			'timer' { assert result.error == 'starting native dialog cancellation timer: native timer error'; assert fixture_events == ['spawn_native', 'co_init', 'set_timer', 'co_uninit'] }
			else { assert result.error == 'oneshot canceled' }
		}
	}
}

fn test_task_button_policy_timer_cancel_and_dialog_window_filtering() {
	fixture_reset()
	api := fixture_api()
	cancellation := new_cancellation(&[]DialogOwner{})
	fixture_slot.install(cancellation.clone())
	for internally_cancelled in [false, true] {
		if internally_cancelled { cancellation.request() }
		for has_cancel_button in [0, 1] {
			for button in [uint(2), uint(1), ~uint(0)] {
				expected := if button == 2 && has_cancel_button == 0 && !internally_cancelled { hresult_false } else { hresult_ok }
				assert task_dialog_callback(&api, button_clicked, button, has_cancel_button) == expected
				assert task_dialog_callback(&api, 99, button, has_cancel_button) == hresult_ok
			}
		}
		cancel_dialog(&api)
		if !internally_cancelled { assert fixture_posted.len == 0 && fixture_events.len == 0 }
	}
	assert fixture_posted == [uint(1), uint(3)]
	fixture_post_error = true
	cancel_dialog(&api)
	assert fixture_events.filter(it == 'PostMessageW failed').len == 2
	fixture_enum_error = true
	cancel_dialog(&api)
	assert fixture_events.last() == 'EnumThreadWindows failed'
	fixture_slot.clear()
	assert !cancellation_requested(&api)
	fixture_kill_error = true
	kill_failure_scope(api)
	assert fixture_events.last() == 'KillTimer failed'
}
fn kill_failure_scope(api NativeApi) {
	timer := new_cancellation_timer(api, new_cancellation(&[]DialogOwner{})) or { panic(err) }
	assert timer.timer == 73
}

struct Payload implements Owned { text string; resource arc.Arc[int] }
fn payload_alive(weak &arc.Weak[int]) bool {
	value := weak.upgrade() or { return false }
	return *value.get() > 0
}
fn channel_lifecycle_scope() arc.Weak[int] {
	resource := arc.new(9)
	weak := resource.downgrade()
	mut channel := new_channel[Payload]()
	assert channel.senders[0].send(DialogPoll[Payload]{state: .ready, values: [Payload{text: 'payload'.to_owned(), resource: resource}]})
	assert payload_alive(&weak)
	channel.receivers.clear()
	assert weak.upgrade() == none
	return weak
}
fn channel_consumption_scope() arc.Weak[int] {
	resource := arc.new(10)
	weak := resource.downgrade()
	mut channel := new_channel[Payload]()
	channel.senders[0].send(DialogPoll[Payload]{state: .ready, values: [Payload{text: 'payload'.to_owned(), resource: resource}]})
	result := channel.receivers[0].poll()
	assert result.values[0].text == 'payload' && *result.values[0].resource.get() == 10
	channel.senders.clear()
	channel.receivers.clear()
	assert payload_alive(&weak)
	return weak
}
fn dropped_receiver_scope(mut receiver Receiver[string]) { assert receiver.poll().state == .pending }
fn channel_storage_scope() arc.Weak[ChannelState[string]] {
	channel := new_channel[string]()
	return channel.senders[0].state[0].downgrade()
}
fn payload_dialog(payload Payload, hwnd uint) !string {
	assert *payload.resource.get() == 11 && hwnd == 0
	return payload.text.clone()
}
fn cancelled_payload_scope() arc.Weak[int] {
	resource := arc.new(11)
	weak := resource.downgrade()
	mut channel := new_channel[string]()
	cancellation := new_cancellation(&[]DialogOwner{})
	cancellation.request()
	job := NativeJob[string, Payload]{senders: [channel.senders.pop()], contexts: [Payload{text: 'capture'.to_owned(), resource: resource}], cancellation: cancellation, api: fixture_api(), dialog: payload_dialog}
	job.run()
	assert channel.receivers[0].poll().error == 'dialog cancelled'
	return weak
}
fn rejected_payload_scope() arc.Weak[int] {
	resource := arc.new(12)
	weak := resource.downgrade()
	mut channel := new_channel[Payload]()
	channel.receivers.clear()
	assert !channel.senders[0].send(DialogPoll[Payload]{state: .ready, values: [Payload{text: 'rejected'.to_owned(), resource: resource}]})
	return weak
}
fn test_oneshot_payload_transfer_release_and_dropped_receiver_detection() {
	fixture_reset()
	weak_channel := channel_storage_scope()
	assert weak_channel.upgrade() == none
	weak_context := cancelled_payload_scope()
	assert weak_context.upgrade() == none
	weak_rejected := rejected_payload_scope()
	assert weak_rejected.upgrade() == none
	weak_discarded := channel_lifecycle_scope()
	assert weak_discarded.upgrade() == none
	weak_consumed := channel_consumption_scope()
	assert weak_consumed.upgrade() == none
	mut channel := new_channel[string]()
	mut receiver := channel.receivers.pop()
	dropped_receiver_scope(mut receiver)
	receiver.cancel()
	assert channel.senders[0].is_canceled()
	assert !channel.senders[0].send(DialogPoll[string]{state: .ready, values: ['discard'.to_owned()]})
}
