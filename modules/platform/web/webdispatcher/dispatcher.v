// SPDX-License-Identifier: Apache-2.0
// Port of crates/gpui_web/src/dispatcher.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module webdispatcher

import modules.gpui.gpuiqueue
import sync
import sync.arc
import sync.stdatomic

pub const min_background_threads = uint(2)
pub fn shared_memory_supported(window &Window) bool {
	host := &window.owner.get().host
	buffer_name := 'SharedArrayBuffer'; atomics_name := 'Atomics'
	has_buffer := host.has_global(&buffer_name) or { false }
	has_atomics := host.has_global(&atomics_name) or { false }
	is_shared := host.shared_memory_buffer()
	return has_buffer && has_atomics && is_shared
}
pub fn wait_async_supported(window &Window) bool {
	host := &window.owner.get().host
	host.get_atomics() or { return false }
	return host.get_wait_async_is_function() or { false }
}
enum ItemKind { runnable delayed idle
	// TODO-Wasm: Shouldn't these run on their own dedicated thread?
	realtime_function
}
struct MainThreadItem implements Drop {
	kind ItemKind
	millis i32
	timeout ?Duration
mut:
	runnables []Runnable
	released bool
}
fn item_for(kind ItemKind, runnable Runnable, millis i32, timeout ?Duration) MainThreadItem { return MainThreadItem{kind: kind, millis: millis, timeout: timeout, runnables: [runnable]} }
fn (mut item MainThreadItem) drop() { if item.released { return }; item.released = true; for item.runnables.len > 0 { mut runnable := item.runnables.pop(); runnable.drop() }; unsafe { item.runnables.free() } }
pub struct MailboxState implements Drop {
mut:
	sender gpuiqueue.PriorityQueueSender[MainThreadItem] @[required]
	receiver gpuiqueue.PriorityQueueReceiver[MainThreadItem] @[required]
	receiver_lock &sync.Mutex = sync.new_mutex()
	signal stdatomic.AtomicVal[i32] = stdatomic.atomic_value(i32(0))
	released bool
}
pub fn (mut state MailboxState) drop() {
	if state.released { return }; state.released = true
	state.sender.drop(); state.receiver.drop(); state.receiver_lock.destroy()
	unsafe { free(state.receiver_lock) }
}
pub struct MainThreadMailbox implements IClone, Drop { pub mut: owner arc.Arc[MailboxState] @[required] }
pub fn new_mailbox() MainThreadMailbox {
	sender, receiver := gpuiqueue.new_priority_queue[MainThreadItem]()
	return MainThreadMailbox{owner: arc.new(MailboxState{sender: sender, receiver: receiver})}
}
pub fn (mut mailbox MainThreadMailbox) drop() { mailbox.owner.drop() }
fn queue_priority(priority Priority) gpuiqueue.Priority { return match priority { .realtime_audio { .realtime_audio } .high { .high } .medium { .medium } .low { .low } } }
fn (mailbox &MainThreadMailbox) post(window &Window, priority Priority, item MainThreadItem) {
	if failure := mailbox.owner.get().sender.spin_send(queue_priority(priority), item) {
		mut rejected := failure.item; rejected.drop()
		log_message(window, .error, 'MainThreadMailbox::send failed: receiver disconnected')
	}
	// TODO-Wasm: Verify this lock-free protocol
	mut view := mailbox.signal_view(); defer { view.drop() }
	window.owner.get().host.atomics_store(&view, 1) or {}
	window.owner.get().host.atomics_notify(&view) or {}
}
pub fn (mailbox &MainThreadMailbox) drain(window &Window) {
	mut state := unsafe { mailbox.owner.get() }
	// Only the main thread accesses this receiver; never park if that changes.
	if !state.receiver_lock.try_lock() { panic('main-thread mailbox receiver must not be locked') }
	defer { state.receiver_lock.unlock() }
	for {
		// We need these `spin` variants because we can't acquire a lock on the main thread.
		// TODO-WASM: Should we do something different?
		result := state.receiver.spin_try_pop()
		if result.status != .item { break }
		item := result.item or { break }
		execute_on_main_thread(window, item)
	}
}
pub struct SignalView implements IClone, Drop { mut: owner arc.Arc[MailboxState] @[required] }
pub fn (mailbox &MainThreadMailbox) signal_view() SignalView { return SignalView{owner: mailbox.owner.clone()} }
pub fn (mut view SignalView) drop() { view.owner.drop() }
pub fn (view &SignalView) load() i32 { mut state := unsafe { view.owner.get() }; return state.signal.load() }
pub fn (view &SignalView) store(value i32) { mut state := unsafe { view.owner.get() }; state.signal.store(value) }
pub fn (view &SignalView) wasm_byte_offset() u32 { return u32(uint(&view.owner.get().signal)) }
pub fn (view &SignalView) length() int { return 1 }
pub fn (mailbox &MainThreadMailbox) run_waker_loop(window Window) {
	mut owned_window := window
	if !shared_memory_supported(&owned_window) { log_message(&owned_window, .warn, 'SharedArrayBuffer not available; main thread mailbox waker loop disabled'); owned_window.drop(); return }
	task := WakerTask{mailbox: mailbox.clone(), view: mailbox.signal_view(), window: owned_window.clone()}
	owned_window.owner.get().host.spawn_local(task)
	owned_window.drop()
}
pub struct WakerTask implements Drop { mut: mailbox MainThreadMailbox @[required] view SignalView @[required] window Window @[required] released bool }
pub fn (mut task WakerTask) step() bool {
	task.window.owner.get().host.atomics_store(&task.view, 0) or { panic('Atomics.store failed') }
	// Items posted between the previous drain and the store above
	// set the signal we just cleared, so their notify is lost.
	// Drain again after re-arming to avoid missing them.
	task.mailbox.drain(&task.window)
	mut result := task.window.owner.get().host.wait_async(&task.view, 0) or { log_message(&task.window, .error, 'Atomics.waitAsync failed: ${err.msg()}'); return false }
	defer { result.drop() }
	// `async: false` means the signal changed between the store and
	// the wait ("not-equal"): work has already arrived, so skip
	// waiting and drain immediately.
	if result.is_async { result.take_promise().wait() or {} }
	task.mailbox.drain(&task.window)
	return true
}
pub fn (task WakerTask) run() { mut owned := task; defer { owned.drop() }; for owned.step() {} }
pub fn (mut task WakerTask) drop() { if task.released { return }; task.released = true; task.view.drop(); task.mailbox.drop(); task.window.drop() }
pub struct WorkerTask implements Drop { mut: receiver gpuiqueue.PriorityQueueReceiver[Runnable] @[required] window Window @[required] name string released bool }
pub fn (task WorkerTask) run() {
	mut owned := task; defer { owned.drop() }
	for {
		runnable := owned.receiver.pop() or { log_message(&owned.window, .info, '${owned.name}: channel disconnected, exiting'); break }
		runnable.run()
	}
}
pub fn (mut task WorkerTask) drop() { if task.released { return }; task.released = true; task.receiver.drop(); task.window.drop(); drop_owned(task.name) }

pub struct WebDispatcher implements Drop {
	main_thread_id u64
pub:
	supports_threads bool
mut:
	background_sender gpuiqueue.PriorityQueueSender[Runnable] @[required]
	main_thread_mailbox MainThreadMailbox @[required]
	background_threads []WorkerHandle
	window Window @[required]
	released bool
}
pub fn new(window Window, allow_threads bool, options BuildOptions) WebDispatcher {
	sender, mut receiver := gpuiqueue.new_priority_queue[Runnable]()
	defer { receiver.drop() }
	mailbox := new_mailbox()
	supports_threads := options.multithreaded && allow_threads && shared_memory_supported(&window) && wait_async_supported(&window)
	if supports_threads { mailbox.run_waker_loop(window.clone()) } else if options.multithreaded && allow_threads { log_message(&window, .warn, 'Required WebAssembly threading APIs are unavailable; falling back to single-threaded dispatcher') }
	mut threads := []WorkerHandle{}
	if supports_threads {
		hardware := window.owner.get().host.hardware_concurrency()
		thread_count := uint(if hardware > f64(min_background_threads) { hardware } else { f64(min_background_threads) })
		// TODO-Wasm: Is it bad to have web workers blocking for a long time like this?
		for index in 0 .. thread_count {
			name := 'background-worker-${index}'
			task := WorkerTask{receiver: receiver.clone(), window: window.clone(), name: name.clone()}
			handle := window.owner.get().host.spawn_worker(name, task) or { panic('failed to spawn background worker thread') }
			threads << handle
		}
	}
	return WebDispatcher{main_thread_id: window.owner.get().host.current_thread_id(), background_sender: sender, main_thread_mailbox: mailbox, supports_threads: supports_threads, background_threads: threads, window: window}
}
pub fn (mut dispatcher WebDispatcher) drop() {
	if dispatcher.released { return }; dispatcher.released = true
	dispatcher.background_sender.drop(); dispatcher.main_thread_mailbox.drop()
	for dispatcher.background_threads.len > 0 { mut handle := dispatcher.background_threads.pop(); handle.drop() }
	unsafe { dispatcher.background_threads.free() }
	dispatcher.window.drop()
}
fn (dispatcher &WebDispatcher) on_main_thread() bool { return dispatcher.window.owner.get().host.current_thread_id() == dispatcher.main_thread_id }
pub fn (dispatcher &WebDispatcher) is_main_thread() bool { return dispatcher.on_main_thread() }
pub fn (dispatcher &WebDispatcher) dispatch(runnable Runnable, priority Priority) {
	if !dispatcher.supports_threads { dispatcher.dispatch_on_main_thread(runnable, priority); return }
	failure := if dispatcher.on_main_thread() { dispatcher.background_sender.spin_send(queue_priority(priority), runnable) } else { dispatcher.background_sender.send(queue_priority(priority), runnable) }
	if rejected := failure { log_message(&dispatcher.window, .error, 'dispatch: failed to send to background queue: SendError(${rejected.item.debug()})'); mut item := rejected.item; item.drop() }
}
pub fn (dispatcher &WebDispatcher) dispatch_on_main_thread(runnable Runnable, priority Priority) {
	if dispatcher.on_main_thread() { mut window := browser_window(&dispatcher.window); defer { window.drop() }; schedule_runnable(&window, runnable, priority) }
	else { dispatcher.main_thread_mailbox.post(&dispatcher.window, priority, item_for(.runnable, runnable, 0, none)) }
}
pub fn (dispatcher &WebDispatcher) dispatch_after(duration Duration, runnable Runnable) {
	millis := i32(duration.clamped_millis(2147483647))
	if dispatcher.on_main_thread() { mut window := browser_window(&dispatcher.window); defer { window.drop() }; window.owner.get().host.set_timeout(callback_for(runnable), millis) or {} }
	else { dispatcher.main_thread_mailbox.post(&dispatcher.window, .high, item_for(.delayed, runnable, millis, none)) }
}
pub fn (dispatcher &WebDispatcher) spawn_realtime(function Runnable) {
	if dispatcher.on_main_thread() { mut window := browser_window(&dispatcher.window); defer { window.drop() }; window.owner.get().host.queue_microtask(callback_for(function)) }
	else { dispatcher.main_thread_mailbox.post(&dispatcher.window, .high, item_for(.realtime_function, function, 0, none)) }
}
pub fn (dispatcher &WebDispatcher) dispatch_on_main_thread_when_idle(runnable Runnable, timeout ?Duration) {
	if dispatcher.on_main_thread() { mut window := browser_window(&dispatcher.window); defer { window.drop() }; schedule_idle_runnable(&window, runnable, timeout) }
	else { dispatcher.main_thread_mailbox.post(&dispatcher.window, .low, item_for(.idle, runnable, 0, timeout)) }
}
pub fn (dispatcher &WebDispatcher) idle_time_remaining() ?Duration { if !dispatcher.on_main_thread() { return none }; return dispatcher.window.current_idle_time_remaining() }
pub fn (dispatcher &WebDispatcher) now() Instant { return dispatcher.window.owner.get().host.now() }
fn browser_window(window &Window) Window { if !window.owner.get().host.window_available() { panic('must be running in a browser window context') }; return window.clone() }
fn execute_on_main_thread(window &Window, item MainThreadItem) {
	mut owned := item; defer { owned.drop() }
	runnable := owned.runnables.pop()
	match owned.kind {
		.runnable, .realtime_function { runnable.run() }
		.idle { schedule_idle_runnable(window, runnable, owned.timeout) }
		.delayed { window.owner.get().host.set_timeout(callback_for(runnable), owned.millis) or {} }
	}
}
/// Registers one `requestIdleCallback` per runnable, mirroring how
/// `dispatch_after` maps each timer to its own platform alarm. The browser
/// already provides the queue semantics a central pump would rebuild: idle
/// callbacks run in registration order, an idle period drains as many as its
/// deadline allows, and a callback whose `timeout` expires is posted as an
/// ordinary task instead.
fn schedule_idle_runnable(window &Window, runnable Runnable, timeout ?Duration) {
	if !idle_callback_supported(window) {
		// Safari: run idle work as ordinary macrotasks. With no metered
		// deadline, `idle_time_remaining` stays `None` and idle tasks bound
		// their own slices.
		schedule_runnable(window, runnable, .low); return
	}
	callback := idle_callback_for(window.clone(), runnable)
	millis := if value := timeout { ?u32(value.clamped_millis(4294967295)) } else { ?u32(none) }
	window.owner.get().host.request_idle_callback(callback, millis) or { log_message(window, .error, 'requestIdleCallback failed: ${err.msg()}') }
}
fn idle_callback_supported(window &Window) bool {
	state := window.owner.get(); thread_id := state.host.current_thread_id()
	lock state.locals {
		for index in 0 .. state.locals.entries.len {
			if state.locals.entries[index].thread_id == thread_id {
				if supported := state.locals.entries[index].supported { return supported }
				probed := state.host.has_idle_callback() or { false }; state.locals.entries[index].supported = probed; return probed
			}
		}
		probed := state.host.has_idle_callback() or { false }; state.locals.entries << ThreadIdleState{thread_id: thread_id, supported: probed}; return probed
	}
}
fn schedule_runnable(window &Window, runnable Runnable, priority Priority) {
	callback := callback_for(runnable)
	if priority == .realtime_audio { window.owner.get().host.queue_microtask(callback) }
	else {
		// TODO-Wasm: this ought to enqueue so we can dequeue with proper priority
		window.owner.get().host.set_timeout(callback, 0) or {}
	}
}
