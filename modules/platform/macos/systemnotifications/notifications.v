// SPDX-License-Identifier: Apache-2.0
module systemnotifications

import sync
import sync.arc

pub struct Action implements IClone {
pub:
	id    string
	label string
}

pub struct Notification implements IClone {
pub:
	tag     string
	title   string
	body    string
	actions []Action
}

pub enum CommandKind {
	show
	dismiss
}

pub struct Command implements IClone {
pub:
	kind         CommandKind
	notification Notification
	tag          string
}

pub struct Response implements IClone {
pub:
	tag       string
	action_id ?string
}

pub enum LogLevel {
	info
	warning
	error
}

pub struct Lease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct Resource implements IClone {
	native arc.Arc[Lease]
}

pub fn resource(id u64, release fn (u64)) Resource { return Resource{arc.new(Lease{id, release})} }

pub fn (resource &Resource) id() u64 { return resource.native.get().id }

struct MutexOwner implements Drop {
	pointer &sync.Mutex = sync.new_mutex()
}

fn (mutex &MutexOwner) lock() { mutex.pointer.lock() }

fn (mutex &MutexOwner) unlock() { mutex.pointer.unlock() }

fn (mut mutex MutexOwner) drop() {
	mutex.pointer.destroy()
	unsafe { free(mutex.pointer) }
}

pub struct ResponseCallback implements Drop {
	native arc.Arc[Lease]
	invoke fn (u64, &CallbackHandle, Response) @[required]
}

pub fn response_callback(id u64, release fn (u64), invoke fn (u64, &CallbackHandle, Response)) ResponseCallback {
	return ResponseCallback{arc.new(Lease{id, release}), invoke}
}

pub fn (mut callback ResponseCallback) drop() { callback.native.drop() }

struct CallbackSlot {
	lock MutexOwner
mut:
	values []ResponseCallback
}

pub struct CallbackHandle implements IClone {
	state arc.Arc[CallbackSlot]
}

pub fn (handle &CallbackHandle) replace(callback ResponseCallback) {
	mut slot := unsafe { handle.state.get() }
	slot.lock.lock()
	defer { slot.lock.unlock() }
	slot.values.clear()
	slot.values << callback
}

fn (handle &CallbackHandle) dispatch(response Response) {
	mut slot := unsafe { handle.state.get() }
	slot.lock.lock()
	if slot.values.len == 0 {
		slot.lock.unlock()
		drop_owned(response)
		return
	}
	mut taken := slot.values.pop()
	slot.lock.unlock()
	taken.invoke(taken.native.get().id, handle, response)
	slot.lock.lock()
	if slot.values.len == 0 { slot.values << taken } else { taken.drop() }
	slot.lock.unlock()
}

struct ResponseQueue {
	lock MutexOwner
mut:
	values        []Response
	receiver_open bool = true
}

pub struct ResponseDelegate implements Drop {
	queue arc.Arc[ResponseQueue]
}

fn new_response_delegate(queue arc.Arc[ResponseQueue]) ResponseDelegate {
	return ResponseDelegate{queue}
}

pub fn (mut delegate ResponseDelegate) drop() { delegate.queue.drop() }

pub fn (delegate &ResponseDelegate) did_receive_notification_response(tag string, action string, default_action &string, complete fn ()) {
	defer { complete() }
	action_id := if action == *default_action { ?string(none) } else { ?string(action.clone()) }
	response := Response{tag, action_id}
	mut queue := unsafe { delegate.queue.get() }
	queue.lock.lock()
	defer { queue.lock.unlock() }
	if queue.receiver_open { queue.values << response }
}

pub struct PresentationOptions implements Copy {
pub:
	banner bool
	list   bool
}

pub fn will_present_notification(complete fn (PresentationOptions)) {
	complete(PresentationOptions{true, true})
}

pub struct ResponseTask implements Drop {
mut:
	released bool
	queue    arc.Arc[ResponseQueue]
	callback CallbackHandle
}

pub fn (mut task ResponseTask) drop() {
	if task.released { return }
	task.released = true
	mut queue := unsafe { task.queue.get() }
	queue.lock.lock()
	queue.receiver_open = false
	queue.values.clear()
	queue.lock.unlock()
	task.queue.drop()
	task.callback.state.drop()
}

pub fn (task &ResponseTask) poll_one() bool {
	mut queue := unsafe { task.queue.get() }
	queue.lock.lock()
	if queue.values.len == 0 {
		queue.lock.unlock()
		return false
	}
	response := queue.values.pop_left()
	queue.lock.unlock()
	task.callback.dispatch(response)
	return true
}

pub struct Completion implements IClone {
	status arc.Atomic[int]
}

pub fn (completion &Completion) is_ready() bool { return completion.status.load() != 0 }

pub fn (completion &Completion) worker_stopped() bool { return completion.status.load() == 2 }

fn ready_completion() Completion { return Completion{arc.new_atomic(1)} }

struct CompletionSender implements Drop {
mut:
	released bool
	status   arc.Atomic[int]
}

fn (mut sender CompletionSender) drop() {
	if sender.released { return }
	sender.released = true
	sender.status.compare_and_swap(0, 2)
	sender.status.drop()
}

fn (sender &CompletionSender) complete() { sender.status.store(1) }

struct Envelope implements Drop {
mut:
	commands []Command
	sender   CompletionSender
}

fn (mut envelope Envelope) drop() {
	unsafe { envelope.commands.free() }
	envelope.sender.drop()
}

struct CommandQueue {
	lock MutexOwner
mut:
	values       []Envelope
	worker_alive bool = true
	sender_open  bool = true
}

pub struct CategorySpec implements IClone {
pub:
	identifier             string
	actions                []Action
	action_options_empty   bool = true
	category_options_empty bool = true
	intent_identifiers     []string
}

struct CategoryRecord {
	spec   CategorySpec
	native Resource
}

pub struct DeliveryRequest implements IClone {
pub:
	tag                 string
	title               string
	body                string
	category_identifier ?string
	immediate           bool = true
}

pub struct AuthorizationOptions implements Copy {
pub:
	alert bool = true
	sound bool = true
}

pub struct NativeFunctions {
pub:
	is_app_bundle         fn (u64) !bool                       @[required]
	install_delegate      fn (u64, ResponseDelegate) !Resource @[required]
	start_worker          fn (u64, WorkerTask) !               @[required]
	start_responses       fn (u64, ResponseTask) !Resource     @[required]
	current_center        fn (u64) !Resource                   @[required]
	request_authorization fn (u64, u64, AuthorizationOptions, AuthorizationCompletion) ! @[required]
	make_category         fn (u64, &CategorySpec) !Resource                    @[required]
	set_categories        fn (u64, u64, &[]Resource) !                         @[required]
	add_request           fn (u64, u64, DeliveryRequest, DeliveryCompletion) ! @[required]
	remove_pending        fn (u64, u64, &[]string) ! @[required]
	remove_delivered      fn (u64, u64, &[]string) ! @[required]
	log                   fn (u64, LogLevel, &string) = stderr_log
}

pub fn stderr_log(_ u64, level LogLevel, message &string) { eprintln('${level}: ${*message}') }

pub struct Runtime implements Drop {
	native    arc.Arc[Lease]
	functions NativeFunctions
}

pub fn runtime(id u64, release fn (u64), functions NativeFunctions) Runtime {
	return Runtime{arc.new(Lease{id, release}), functions}
}

pub fn (runtime &Runtime) clone() Runtime {
	return Runtime{runtime.native.clone(), runtime.functions}
}

pub fn (mut runtime Runtime) drop() { runtime.native.drop() }

fn (runtime &Runtime) log(level LogLevel, message string) {
	runtime.functions.log(runtime.native.get().id, level, &message)
}

pub struct AuthorizationCompletion implements Drop {
	runtime Runtime
}

pub fn (mut callback AuthorizationCompletion) drop() { callback.runtime.drop() }

pub fn (callback AuthorizationCompletion) complete(granted bool, problem ?string) {
	mut owner := callback
	defer { owner.drop() }
	if message := problem {
		owner.runtime.log(.warning, 'system notification authorization failed: ${message}')
	} else if !granted {
		owner.runtime.log(.info, 'system notification authorization denied')
	}
}

pub struct DeliveryCompletion implements Drop {
	runtime Runtime
}

pub fn (mut callback DeliveryCompletion) drop() { callback.runtime.drop() }

pub fn (callback DeliveryCompletion) complete(problem ?string) {
	mut owner := callback
	defer { owner.drop() }
	if message := problem {
		owner.runtime.log(.warning, 'failed to deliver system notification: ${message}')
	}
}

pub struct NotificationCenter implements Drop {
	runtime Runtime
	native  Resource
mut:
	categories              []CategoryRecord
	authorization_requested bool
}

pub fn new_center(runtime Runtime) !NotificationCenter {
	mut owner := runtime
	defer { owner.drop() }
	center := owner.functions.current_center(owner.native.get().id)!
	return NotificationCenter{ runtime: owner.clone(), native: center }
}

pub fn (mut center NotificationCenter) drop() {
	center.runtime.drop()
	center.native.native.drop()
	unsafe { center.categories.free() }
}

pub fn (mut center NotificationCenter) request_authorization() {
	if center.authorization_requested { return }
	center.authorization_requested = true
	center.runtime.functions.request_authorization(center.runtime.native.get().id, center.native.id(), AuthorizationOptions{}, AuthorizationCompletion{center.runtime.clone()}) or { center.runtime.log(.warning, 'system notification authorization failed: ${err.msg()}') }
}

pub fn (mut center NotificationCenter) register_category(actions &[]Action) !string {
	for i in 0 .. center.categories.len {
		if center.categories[i].spec.actions == *actions {
			return center.categories[i].spec.identifier.clone()
		}
	}
	identifier := 'gpui-system-notification-${center.categories.len}'
	spec := CategorySpec{ identifier: identifier.clone(), actions: actions.clone() }
	native := center.runtime.functions.make_category(center.runtime.native.get().id, &spec)!
	center.categories << CategoryRecord{spec, native}
	mut all := []Resource{}
	for i in 0 .. center.categories.len { all << center.categories[i].native.clone() }
	defer { unsafe { all.free() } }
	center.runtime.functions.set_categories(center.runtime.native.get().id, center.native.id(), &all)!
	return identifier
}

struct NotificationOwner implements Drop {
mut:
	values []Notification
}

fn (mut owner NotificationOwner) drop() {
	unsafe { owner.values.free() }
}

pub fn (mut center NotificationCenter) show(notification Notification) ! {
	mut owner := NotificationOwner{ values: [notification] }
	defer { owner.drop() }
	value := unsafe { &owner.values[0] }
	center.request_authorization()
	category := if value.actions.len > 0 {
		?string(center.register_category(&value.actions)!)
	} else {
		?string(none)
	}
	request := DeliveryRequest{ tag: value.tag.clone(), title: value.title.clone(), body: value.body.clone(), category_identifier: category }
	center.runtime.functions.add_request(center.runtime.native.get().id, center.native.id(), request, DeliveryCompletion{center.runtime.clone()})!
}

pub fn (center &NotificationCenter) dismiss(tag &string) ! {
	identifiers := [tag.clone()]
	mut first_error := ''
	center.runtime.functions.remove_pending(center.runtime.native.get().id, center.native.id(), &identifiers) or { first_error = err.msg() }
	center.runtime.functions.remove_delivered(center.runtime.native.get().id, center.native.id(), &identifiers) or {
		if first_error.len == 0 {
			first_error = err.msg()
		}
	}
	if first_error.len > 0 { return error(first_error) }
}

pub struct WorkerTask implements Drop {
	queue   arc.Arc[CommandQueue]
	runtime Runtime
mut:
	released bool
	centers  []NotificationCenter
}

pub fn (mut worker WorkerTask) drop() {
	if worker.released { return }
	worker.released = true
	mut queue := unsafe { worker.queue.get() }
	queue.lock.lock()
	queue.worker_alive = false
	queue.values.clear()
	queue.lock.unlock()
	worker.queue.drop()
	worker.runtime.drop()
	unsafe { worker.centers.free() }
}

pub fn (mut worker WorkerTask) initialize_center() ! {
	if worker.centers.len == 0 { worker.centers << new_center(worker.runtime.clone())! }
}

pub fn (worker &WorkerTask) finished() bool {
	queue := worker.queue.get()
	queue.lock.lock()
	defer { queue.lock.unlock() }
	return !queue.sender_open && queue.values.len == 0
}

pub fn (mut worker WorkerTask) run_next() !bool {
	worker.initialize_center()!
	mut queue := unsafe { worker.queue.get() }
	queue.lock.lock()
	if queue.values.len == 0 {
		queue.lock.unlock()
		return false
	}
	mut envelope := queue.values.pop_left()
	queue.lock.unlock()
	defer { envelope.drop() }
	command := unsafe { &envelope.commands[0] }
	if command.kind == .show {
		worker.centers[0].show(command.notification.clone()) or { worker.runtime.log(.warning, 'failed to deliver system notification: ${err.msg()}') }
	} else {
		worker.centers[0].dismiss(&command.tag) or { worker.runtime.log(.warning, 'failed to dismiss system notification: ${err.msg()}') }
	}
	envelope.sender.complete()
	return true
}

pub struct SystemNotificationState implements Drop {
mut:
	initialized    bool
	commands       []arc.Arc[CommandQueue]
	callback       CallbackHandle
	delegates      []Resource
	response_tasks []Resource
}

pub fn new() SystemNotificationState {
	return SystemNotificationState{ callback: CallbackHandle{arc.new(CallbackSlot{})} }
}

pub fn (mut state SystemNotificationState) drop() {
	for i in 0 .. state.commands.len {
		mut queue := unsafe { state.commands[i].get() }
		queue.lock.lock()
		queue.sender_open = false
		queue.lock.unlock()
	}
	unsafe {
		state.commands.free()
		state.response_tasks.free()
		state.delegates.free()
	}
	state.callback.state.drop()
}

pub fn (mut state SystemNotificationState) initialize(runtime &Runtime) {
	if state.initialized { return }
	state.initialized = true
	bundled := runtime.functions.is_app_bundle(runtime.native.get().id) or {
		runtime.log(.error, err.msg())
		return
	}
	if !bundled {
		runtime.log(.info, 'system notifications disabled: not running from an app bundle')
		return
	}
	responses := arc.new(ResponseQueue{})
	mut response_task := ResponseTask{ queue: responses.clone(), callback: state.callback.clone() }
	delegate := new_response_delegate(responses)
	installed := runtime.functions.install_delegate(runtime.native.get().id, delegate) or {
		response_task.drop()
		runtime.log(.error, err.msg())
		return
	}
	state.delegates << installed
	mut queue := arc.new(CommandQueue{})
	defer { queue.drop() }
	worker := WorkerTask{ queue: queue.clone(), runtime: runtime.clone() }
	runtime.functions.start_worker(runtime.native.get().id, worker) or {
		response_task.drop()
		runtime.log(.error, 'failed to start system notification worker: ${err.msg()}')
		return
	}
	state.commands << queue.clone()
	task := runtime.functions.start_responses(runtime.native.get().id, response_task) or {
		runtime.log(.error, err.msg())
		return
	}
	state.response_tasks << task
}

pub fn (mut state SystemNotificationState) send(runtime &Runtime, command Command) Completion {
	state.initialize(runtime)
	if state.commands.len == 0 {
		drop_owned(command)
		return ready_completion()
	}
	mut queue := unsafe { state.commands[0].get() }
	queue.lock.lock()
	defer { queue.lock.unlock() }
	if !queue.worker_alive {
		drop_owned(command)
		runtime.log(.error, 'system notification worker disconnected')
		return ready_completion()
	}
	status := arc.new_atomic(0)
	completion := Completion{status.clone()}
	queue.values << Envelope{ commands: [command], sender: CompletionSender{ status: status } }
	return completion
}

pub fn (mut state SystemNotificationState) on_response(runtime &Runtime, callback ResponseCallback) {
	state.initialize(runtime)
	state.callback.replace(callback)
}

pub fn (completion &Completion) log_if_stopped(runtime &Runtime) {
	if completion.worker_stopped() {
		runtime.log(.error, 'system notification worker stopped before completing a command')
	}
}
