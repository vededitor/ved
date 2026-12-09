module windowsdialog

import sync
import sync.arc

// Shared atomics preserve Rc/Arc identity; explicit clone makes the extra owner visible.
pub struct DialogOwner implements Owned {
	hwnd uint
	closed arc.Atomic[bool]
	serialization arc.Atomic[bool]
}
pub fn new_owner(hwnd uint) DialogOwner {
	return DialogOwner{hwnd: hwnd, closed: arc.new_atomic(false), serialization: arc.new_atomic(false)}
}
pub fn (owner &DialogOwner) clone() DialogOwner {
	return DialogOwner{hwnd: owner.hwnd, closed: owner.closed.clone(), serialization: owner.serialization.clone()}
}
pub fn (owner &DialogOwner) close() { owner.closed.store(true) }
pub fn (owner &DialogOwner) is_closed() bool { return owner.closed.load() }
pub fn (owner &DialogOwner) is_busy() bool { return owner.serialization.load() }
pub struct IdleWaiter implements Owned {
	owner DialogOwner
mut:
	ready bool
}
pub fn (owner &DialogOwner) when_idle() IdleWaiter {
	// After close(), queued requests cannot start a native dialog. Only the
	// active dialog can still use the HWND, and it holds this lock until exit.
	return IdleWaiter{owner: owner.clone()}
}
pub fn (mut waiter IdleWaiter) poll() bool {
	if waiter.ready { return true }
	if !waiter.owner.serialization.compare_and_swap(false, true) { return false }
	waiter.owner.serialization.store(false)
	waiter.ready = true
	return true
}
struct SerializationGuard implements Drop {
	busy arc.Atomic[bool]
}
fn (mut guard SerializationGuard) drop() { guard.busy.store(false); guard.busy.drop() }

pub struct Cancellation implements Owned {
	requested arc.Atomic[bool]
	owner_closed []arc.Atomic[bool]
}
pub fn new_cancellation(owners &[]DialogOwner) Cancellation {
	assert owners.len <= 1
	mut closed := []arc.Atomic[bool]{}
	if owners.len > 0 { closed << owners[0].closed.clone() }
	return Cancellation{requested: arc.new_atomic(false), owner_closed: closed}
}
pub fn (cancellation &Cancellation) clone() Cancellation {
	mut closed := []arc.Atomic[bool]{}
	if cancellation.owner_closed.len > 0 { closed << cancellation.owner_closed[0].clone() }
	return Cancellation{requested: cancellation.requested.clone(), owner_closed: closed}
}
pub fn (cancellation &Cancellation) request() { cancellation.requested.store(true) }
pub fn (cancellation &Cancellation) is_requested() bool {
	return cancellation.requested.load() || (cancellation.owner_closed.len > 0 && cancellation.owner_closed[0].load())
}

pub enum PollState { pending ready closed }
pub struct DialogPoll[T] implements Owned, Drop {
pub:
	state PollState
	values []T
	error string
mut:
	live bool = true
}
fn (mut result DialogPoll[T]) drop() {
	if !result.live { return }
	result.live = false
	unsafe { result.values.free(); result.error.free() }
}
struct ChannelState[T] implements Owned, Drop {
mut:
	mutex sync.Mutex
	result []DialogPoll[T]
	sender_alive bool = true
	receiver_alive bool = true
}
fn (mut state ChannelState[T]) drop() {
	for index in 0 .. state.result.len { state.result[index].drop() }
	unsafe { state.result.free() }
	state.mutex.destroy()
}
pub struct Sender[T] implements Drop {
mut:
	state []arc.Arc[ChannelState[T]]
}
pub struct Receiver[T] implements Drop {
mut:
	state []arc.Arc[ChannelState[T]]
}
struct Channel[T] implements Owned, Drop {
mut:
	senders []Sender[T]
	receivers []Receiver[T]
}
fn (mut channel Channel[T]) drop() {
	for index in 0 .. channel.senders.len { channel.senders[index].drop() }
	for index in 0 .. channel.receivers.len { channel.receivers[index].drop() }
	unsafe { channel.senders.free(); channel.receivers.free() }
}
fn new_channel[T]() Channel[T] {
	state := arc.new(ChannelState[T]{})
	mut value := unsafe { state.get() }
	value.mutex.init()
	return Channel[T]{senders: [Sender[T]{state: [state.clone()]}], receivers: [Receiver[T]{state: [state]}]}
}
fn (sender &Sender[T]) is_canceled() bool {
	mut state := unsafe { sender.state[0].get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	return !state.receiver_alive
}
fn (mut sender Sender[T]) send(result DialogPoll[T]) bool {
	mut state := unsafe { sender.state[0].get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	assert state.sender_alive
	state.sender_alive = false
	if !state.receiver_alive { drop_owned(result); return false }
	state.result << result
	return true
}
fn (mut sender Sender[T]) drop() {
	if sender.state.len > 0 {
		mut state := unsafe { sender.state[0].get() }
		state.mutex.lock()
		state.sender_alive = false
		state.mutex.unlock()
	}
	for index in 0 .. sender.state.len { sender.state[index].drop() }
	unsafe { sender.state.free() }
}
pub fn (mut receiver Receiver[T]) poll() DialogPoll[T] {
	mut state := unsafe { receiver.state[0].get() }
	state.mutex.lock()
	defer { state.mutex.unlock() }
	if state.result.len > 0 { return state.result.pop() }
	if !state.sender_alive { return DialogPoll[T]{state: .closed, error: 'oneshot canceled'} }
	return DialogPoll[T]{state: .pending}
}
pub fn (mut receiver Receiver[T]) cancel() {
	mut state := unsafe { receiver.state[0].get() }
	state.mutex.lock()
	state.receiver_alive = false
	for index in 0 .. state.result.len { state.result[index].drop() }
	state.result.clear()
	state.mutex.unlock()
}
fn (mut receiver Receiver[T]) drop() {
	if receiver.state.len > 0 { receiver.cancel() }
	for index in 0 .. receiver.state.len { receiver.state[index].drop() }
	unsafe { receiver.state.free() }
}

// A dedicated native thread owns this slot. NativeApi.thread_slot is the typed
// boundary to Windows thread-local storage; callbacks always run on that thread.
pub struct CancellationSlot implements Owned {
mut:
	current []Cancellation
}
pub fn (mut slot CancellationSlot) install(cancellation Cancellation) {
	slot.current.clear()
	slot.current << cancellation
}
pub fn (mut slot CancellationSlot) clear() { slot.current.clear() }
pub fn (slot &CancellationSlot) requested() bool { return slot.current.len > 0 && slot.current[0].is_requested() }
pub struct NativeApi {
pub:
	@[required]
	co_initialize fn () !
	@[required]
	co_uninitialize fn ()
	// Register cancel_dialog on this thread, using a 100ms Win32 SetTimer.
	@[required]
	set_timer fn (uint) uint
	@[required]
	kill_timer fn (uint) !
	@[required]
	last_error fn () string
	@[required]
	thread_slot fn () &CancellationSlot
	@[required]
	current_thread_id fn () u32
	@[required]
	enumerate_windows fn (u32, fn (uint, &NativeApi) bool, &NativeApi) !
	@[required]
	class_name fn (uint, uint) []u16
	@[required]
	post_close fn (uint) !
	@[required]
	log_error fn (&string)
}
struct Apartment implements Owned, Drop { api NativeApi; mut: live bool = true }
fn new_apartment(api NativeApi) !Apartment {
	api.co_initialize()!
	return Apartment{api: api}
}
fn (mut apartment Apartment) drop() {
	if apartment.live { apartment.live = false; apartment.api.co_uninitialize() }
}
struct CancellationTimer implements Owned, Drop { timer uint; api NativeApi; mut: live bool = true }
fn new_cancellation_timer(api NativeApi, cancellation Cancellation) !CancellationTimer {
	timer := api.set_timer(100)
	if timer == 0 { return error('starting native dialog cancellation timer: ${api.last_error()}') }
	mut slot := api.thread_slot()
	slot.install(cancellation)
	return CancellationTimer{timer: timer, api: api}
}
fn (mut timer CancellationTimer) drop() {
	if !timer.live { return }
	timer.live = false
	mut slot := timer.api.thread_slot()
	slot.clear()
	timer.api.kill_timer(timer.timer) or {
		message := err.msg()
		timer.api.log_error(&message)
	}
}
pub fn cancellation_requested(api &NativeApi) bool { return api.thread_slot().requested() }
pub fn cancel_dialog(api &NativeApi) {
	if cancellation_requested(api) {
		api.enumerate_windows(api.current_thread_id(), close_dialog, api) or {
			message := err.msg()
			api.log_error(&message)
		}
	}
}
pub const button_clicked = u32(2)
pub const id_cancel = uint(2)
pub const hresult_ok = i32(0)
pub const hresult_false = i32(1)
pub fn task_dialog_callback(api &NativeApi, notification u32, button uint, has_cancel_button int) i32 {
	// WM_CLOSE requires TDF_ALLOW_DIALOG_CANCELLATION, which also enables Esc/X.
	// Only allow those user gestures when the prompt offered a Cancel button.
	if notification == button_clicked && button == id_cancel && has_cancel_button == 0 && !cancellation_requested(api) { return hresult_false }
	return hresult_ok
}
pub fn close_dialog(hwnd uint, api &NativeApi) bool {
	// Shell dialogs can open further modal dialogs. Close only dialog windows
	// on this dedicated thread, not hidden COM infrastructure windows.
	class_name := api.class_name(hwnd, 32)
	if class_name == [u16(`#`), u16(`3`), u16(`2`), u16(`7`), u16(`7`), u16(`0`)] {
		api.post_close(hwnd) or {
			message := err.msg()
			api.log_error(&message)
		}
	}
	return true
}

pub struct ForegroundExecutor[T, C] {
pub:
	api NativeApi
	// Detach and drive poll until it returns true; polling must keep the event loop live.
	@[required]
	spawn fn (DialogTask[T, C])
	// Consume the job on a dedicated thread named windows-native-dialog.
	@[required]
	spawn_native fn (&string, NativeJob[T, C]) !
}
pub struct NativeJob[T, C] implements Owned, Drop {
mut:
	senders []Sender[T]
	contexts []C
	cancellation Cancellation
	hwnd uint
	api NativeApi
	@[required]
	dialog fn (C, uint) !T
}
fn (mut job NativeJob[T, C]) drop() {
	for index in 0 .. job.senders.len { job.senders[index].drop() }
	unsafe { job.senders.free(); job.contexts.free(); job.cancellation.owner_closed.free() }
	job.cancellation.requested.drop()
}
pub fn (job NativeJob[T, C]) run() {
	mut owned := job
	defer { owned.drop() }
	result := owned.run_dialog() or {
		owned.senders[0].send(DialogPoll[T]{state: .ready, error: err.msg()})
		return
	}
	owned.senders[0].send(DialogPoll[T]{state: .ready, values: [result]})
}
fn (mut job NativeJob[T, C]) run_dialog() !T {
	mut apartment := new_apartment(job.api)!
	defer { apartment.drop() }
	mut timer := new_cancellation_timer(job.api, job.cancellation.clone())!
	defer { timer.drop() }
	if job.cancellation.is_requested() { return error('dialog cancelled') }
	result := job.dialog(job.contexts.pop(), job.hwnd) or {
		if job.cancellation.is_requested() { return error('dialog cancelled') }
		return err
	}
	if job.cancellation.is_requested() { drop_owned(result); return error('dialog cancelled') }
	return result
}
enum TaskStage { queued running done }
pub struct DialogTask[T, C] implements Owned, Drop {
mut:
	owners []DialogOwner
	senders []Sender[T]
	contexts []C
	guards []SerializationGuard
	workers []Receiver[T]
	cancellation Cancellation
	api NativeApi
	@[required]
	dialog fn (C, uint) !T
	@[required]
	spawn_native fn (&string, NativeJob[T, C]) !
	stage TaskStage
}
fn (mut task DialogTask[T, C]) drop() {
	finish_task(mut task)
	unsafe { task.guards.free(); task.workers.free(); task.contexts.free(); task.senders.free(); task.owners.free(); task.cancellation.owner_closed.free() }
	task.cancellation.requested.drop()
}
/// Native modal loops may synchronously message their owner, so the foreground
/// thread must keep pumping messages rather than waiting for the dialog thread.
/// Holding the owner's lock through native completion also allows window
/// destruction to wait for the dialog without blocking the foreground thread.
pub fn show_dialog[T, C](owners []DialogOwner, executor &ForegroundExecutor[T, C], context C, dialog fn (C, uint) !T) Receiver[T] {
	assert owners.len <= 1
	mut channel := new_channel[T]()
	defer { channel.drop() }
	cancellation := new_cancellation(&owners)
	mut task := DialogTask[T, C]{owners: owners, senders: [channel.senders.pop()], contexts: [context], cancellation: cancellation, api: executor.api, dialog: dialog, spawn_native: executor.spawn_native}
	if task.cancellation.is_requested() {
		task.senders[0].send(DialogPoll[T]{state: .ready, error: 'dialog owner has closed'})
		task.drop()
		return channel.receivers.pop()
	}
	executor.spawn(task)
	return channel.receivers.pop()
}
pub fn (mut task DialogTask[T, C]) poll() bool {
	if task.stage == .done { return true }
	if task.stage == .queued {
		// Let Windows manage enabling and activating the owner. Overlapping
		// modal loops could otherwise re-enable it while another dialog is open.
		if task.owners.len > 0 {
			if !task.owners[0].serialization.compare_and_swap(false, true) {
				if task.senders[0].is_canceled() { finish_task(mut task); return true }
				return false
			}
			task.guards << SerializationGuard{busy: task.owners[0].serialization.clone()}
		}
		if task.senders[0].is_canceled() || task.cancellation.is_requested() { finish_task(mut task); return true }
		mut channel := new_channel[T]()
		defer { channel.drop() }
		task.workers << channel.receivers.pop()
		hwnd := if task.owners.len > 0 { task.owners[0].hwnd } else { uint(0) }
		thread_name := 'windows-native-dialog'
		task.spawn_native(&thread_name, NativeJob[T, C]{senders: [channel.senders.pop()], contexts: [task.contexts.pop()], cancellation: task.cancellation.clone(), hwnd: hwnd, api: task.api, dialog: task.dialog}) or {
			task.guards.clear()
			task.senders[0].send(DialogPoll[T]{state: .ready, error: err.msg()})
			finish_task(mut task)
			return true
		}
		task.stage = .running
	}
	result := task.workers[0].poll()
	if result.state == .pending {
		if task.senders[0].is_canceled() { task.cancellation.request() }
		return false
	}
	// Neither launch another dialog nor destroy the owner until the
	// native loop exits, even if the caller no longer wants its result.
	task.guards.clear()
	if result.state == .closed {
		task.senders[0].send(DialogPoll[T]{state: .ready, error: result.error.clone()})
	} else { task.senders[0].send(result) }
	finish_task(mut task)
	return true
}
fn finish_task[T, C](mut task DialogTask[T, C]) {
	task.guards.clear()
	for index in 0 .. task.workers.len { task.workers[index].drop() }
	task.workers.clear()
	task.contexts.clear()
	for index in 0 .. task.senders.len { task.senders[index].drop() }
	task.senders.clear()
	task.owners.clear()
	task.stage = .done
}
