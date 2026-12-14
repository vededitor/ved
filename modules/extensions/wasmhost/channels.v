// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import sync.arc
import modules.extensions.wasmhostv080 as api
import modules.extensions.wasmwit as wit

struct ReplyData[T] {
mut:
	ready          bool
	sender_alive   bool = true
	receiver_alive bool = true
	values         []T
	errors         []api.Failure
}

struct SharedReply[T] implements Drop {
	data shared ReplyData[T]
}

@[markused]
fn (mut shared_reply SharedReply[T]) drop[T]() {
	borrowed_data := &shared_reply

	lock borrowed_data.data {
		borrowed_data.data.values = []T{}
		borrowed_data.data.errors = []api.Failure{}
	}
}

struct ReplySender[T] implements Drop {
mut:
	owner   arc.Arc[SharedReply[T]] @[required]
	dropped bool
}

struct ReplyReceiver[T] implements Drop {
mut:
	owner   arc.Arc[SharedReply[T]] @[required]
	dropped bool
	done    bool
}

fn new_reply[T]() (ReplySender[T], ReplyReceiver[T]) {
	owner := arc.new(SharedReply[T]{ data: ReplyData[T]{} })
	return ReplySender[T]{ owner: owner.clone() }, ReplyReceiver[T]{ owner: owner }
}

@[markused]
fn (mut sender ReplySender[T]) drop[T]() {
	if sender.dropped { return }
	sender.dropped = true
	borrowed_data := sender.owner.get()
	lock borrowed_data.data {
		borrowed_data.data.sender_alive = false
	}
	sender.owner.drop()
}

@[markused]
fn (mut receiver ReplyReceiver[T]) drop[T]() {
	if receiver.dropped { return }
	receiver.dropped = true
	borrowed_data := receiver.owner.get()
	lock borrowed_data.data {
		borrowed_data.data.receiver_alive = false
		borrowed_data.data.values = []T{}
		borrowed_data.data.errors = []api.Failure{}
	}
	receiver.owner.drop()
}

fn (mut sender ReplySender[T]) send[T](result api.NativePoll[T]) {
	borrowed_data := sender.owner.get()

	mut owned := result
	is_complete := owned.state != .pending
	assert is_complete
	lock borrowed_data.data {
		if !borrowed_data.data.receiver_alive { return }
		assert !borrowed_data.data.ready
		if owned.state == .ready {
			borrowed_data.data.values << owned.take()
		} else {
			borrowed_data.data.errors << owned.take_error()
		}
		borrowed_data.data.ready = true
	}
}

fn (mut receiver ReplyReceiver[T]) poll[T](closed_message &string) api.NativePoll[T] {
	borrowed_data := receiver.owner.get()

	assert !receiver.done, 'polled completed return channel'
	lock borrowed_data.data {
		if borrowed_data.data.ready {
			receiver.done = true
			if borrowed_data.data.errors.len > 0 {
				return api.native_failed[T](borrowed_data.data.errors.pop())
			}
			assert borrowed_data.data.values.len == 1
			return api.native_ready[T](borrowed_data.data.values.pop())
		}
		if !borrowed_data.data.sender_alive {
			receiver.done = true
			return api.native_failed[T](api.failure(closed_message.clone()))
		}
		return api.native_pending[T]()
	}
}

interface QueuedCall {
mut:
	poll(mut extension wit.Extension, mut state WasmState, mut bindings wit.Bindings) bool
	close()
}

struct PendingCall[T] implements Drop {
mut:
	body          []CallBody[T]
	sender        ReplySender[T] @[required]
	status_source ?u64
	started       bool
}

fn (mut call PendingCall[T]) poll[T](mut extension wit.Extension, mut state WasmState, mut bindings wit.Bindings) bool {
	if !call.started {
		if source := call.status_source {
			$if debug {
				assert state.language_server_status_source == none
			}
			$if test ? {
				assert state.language_server_status_source == none
			}
			state.language_server_status_source = source
			state.host.owner.get().runtime.set_status_source(&state.native, source)
		}
		call.started = true
	}
	result := call.body[0].poll(mut extension, mut state, mut bindings)
	if result.state == .pending { return false }
	if call.status_source != none {
		state.language_server_status_source = none
		state.host.owner.get().runtime.set_status_source(&state.native, none)
	}
	call.sender.send(result)
	call.close()
	return true
}

struct ExtensionQueue {
mut:
	open           bool = true
	receiver_alive bool = true
	items          []QueuedCall
}

struct ExtensionInbox implements Drop {
	data shared ExtensionQueue
}

fn (mut inbox ExtensionInbox) drop() {
	borrowed_data := &inbox

	lock borrowed_data.data {
		for borrowed_data.data.items.len > 0 {
			mut disposing := borrowed_data.data.items.pop()
			disposing.close()
		}
		borrowed_data.data.items = []QueuedCall{}
	}
}

struct ExtensionExecution {
mut:
	states     []WasmState
	extensions []wit.Extension
	bindings   []wit.Bindings
	active     []QueuedCall
	done       bool
}

struct SharedExtensionWorker implements Drop {
	inbox     arc.Arc[ExtensionInbox] @[required]
	execution shared ExtensionExecution
}

fn (mut worker SharedExtensionWorker) drop() {
	borrowed_inbox := worker.inbox.get()
	borrowed_execution := &worker

	lock borrowed_inbox.data {
		borrowed_inbox.data.open = false
		borrowed_inbox.data.receiver_alive = false
		for borrowed_inbox.data.items.len > 0 {
			mut disposing := borrowed_inbox.data.items.pop()
			disposing.close()
		}
		borrowed_inbox.data.items = []QueuedCall{}
	}
	lock borrowed_execution.execution {
		for borrowed_execution.execution.active.len > 0 {
			mut disposing := borrowed_execution.execution.active.pop()
			disposing.close()
		}
		borrowed_execution.execution.active = []QueuedCall{}
		borrowed_execution.execution.extensions = []wit.Extension{}
		borrowed_execution.execution.states = []WasmState{}
		borrowed_execution.execution.bindings = []wit.Bindings{}
	}
	worker.inbox.drop()
}

pub struct ExtensionWorker implements IClone {
mut:
	owner arc.Arc[SharedExtensionWorker] @[required]
}

pub struct WeakExtensionWorker implements IClone {
mut:
	owner arc.Weak[SharedExtensionWorker] @[required]
}

pub fn (worker &ExtensionWorker) clone() ExtensionWorker {
	return ExtensionWorker{ owner: worker.owner.clone() }
}

pub fn (worker &ExtensionWorker) downgrade() WeakExtensionWorker {
	return WeakExtensionWorker{ owner: worker.owner.downgrade() }
}

pub fn (worker &WeakExtensionWorker) clone() WeakExtensionWorker {
	return WeakExtensionWorker{ owner: worker.owner.clone() }
}

pub fn (worker &WeakExtensionWorker) poll() bool {
	owner := worker.owner.upgrade() or { return true }
	return poll_owned_extension_worker(ExtensionWorker{ owner: owner })
}

fn poll_owned_extension_worker(worker ExtensionWorker) bool {
	mut owned := worker
	result := owned.poll()
	owned.owner.drop()
	return result
}

pub fn (worker &ExtensionWorker) poll() bool {
	borrowed_execution := worker.owner.get()

	lock borrowed_execution.execution {
		if borrowed_execution.execution.done { return true }
		for {
			if borrowed_execution.execution.active.len == 0 {
				mut next := take_extension_call(worker.owner.get().inbox.get())
				if next.items.len > 0 {
					borrowed_execution.execution.active << next.items.pop()
				} else if next.closed {
					borrowed_execution.execution.done = true
					return true
				} else {
					return false
				}
			}
			if !borrowed_execution.execution.active[0].poll(mut borrowed_execution.execution.extensions[0], mut borrowed_execution.execution.states[0], mut borrowed_execution.execution.bindings[0]) {
				return false
			}
			for borrowed_execution.execution.active.len > 0 {
				mut disposing := borrowed_execution.execution.active.pop()
				disposing.close()
			}
			borrowed_execution.execution.active = []QueuedCall{}
		}
	}
}

fn (worker &ExtensionWorker) enqueue(call QueuedCall) bool {
	mut owned := call
	borrowed_inbox := worker.owner.get().inbox.get()
	lock borrowed_inbox.data {
		if borrowed_inbox.data.open && borrowed_inbox.data.receiver_alive {
			borrowed_inbox.data.items << owned
			return true
		}
	}
	owned.close()
	return false
}

pub fn (worker &ExtensionWorker) close() {
	borrowed_inbox := worker.owner.get().inbox.get()

	lock borrowed_inbox.data {
		borrowed_inbox.data.open = false
	}
}

// Executor cancellation destroys queued senders; receivers then observe the
// same canceled oneshot error as Rust. This is distinct from close(), which
// lets the message loop finish all messages already accepted by the channel.
pub fn (worker &ExtensionWorker) cancel() {
	borrowed_execution := worker.owner.get()

	lock borrowed_execution.execution {
		cancel_extension_inbox(worker.owner.get().inbox.get())
		if borrowed_execution.execution.states.len > 0 {
			borrowed_execution.execution.states[0].language_server_status_source = none
			clear_native_status(&borrowed_execution.execution.states[0])
		}
		for borrowed_execution.execution.active.len > 0 {
			mut disposing := borrowed_execution.execution.active.pop()
			disposing.close()
		}
		borrowed_execution.execution.active = []QueuedCall{}
		borrowed_execution.execution.extensions = []wit.Extension{}
		borrowed_execution.execution.states = []WasmState{}
		borrowed_execution.execution.bindings = []wit.Bindings{}
		borrowed_execution.execution.done = true
	}
}

pub struct ExtensionCallTask[T] implements Owned {
mut:
	receiver         ReplyReceiver[T] @[required]
	workers          []ExtensionWorker
	tasks            []api.Handle
	closed_message   string
	immediate_errors []api.Failure
	done             bool
}

pub fn (mut task ExtensionCallTask[T]) poll[T]() api.NativePoll[T] {
	assert !task.done, 'polled completed extension call'
	if task.immediate_errors.len > 0 {
		task.done = true
		task.tasks = []api.Handle{}
		task.workers = []ExtensionWorker{}
		return api.native_failed[T](task.immediate_errors.pop())
	}
	result := task.receiver.poll(&task.closed_message)
	if result.state != .pending {
		task.done = true
		task.tasks = []api.Handle{}
		task.workers = []ExtensionWorker{}
	}
	return result
}

pub fn (extension &WasmExtension) call[T](body CallBody[T]) ExtensionCallTask[T] {
	return extension.enqueue_body[T](body, none)
}

// The installation-status WIT methods do not receive a worktree, so expose the
// source through WasmState for the duration of this serialized extension call.
// Clear it before returning so failed calls cannot affect the next invocation.
pub fn (extension &WasmExtension) call_with_language_server_status_source[T](source u64, body CallBody[T]) ExtensionCallTask[T] {
	return extension.enqueue_body[T](body, source)
}

fn (extension &WasmExtension) enqueue_body[T](body CallBody[T], source ?u64) ExtensionCallTask[T] {
	sender, receiver := new_reply[T]()
	manifest := extension.manifest_owner.get()
	accepted := extension.worker.enqueue(PendingCall[T]{ body: [body], sender: sender, status_source: source })
	if accepted { extension.hosts[0].owner.get().runtime.wake_extension_task(&extension.task) }
	mut failures := []api.Failure{}
	if !accepted {
		failures << api.failure('wasm extension channel should not be closed yet, extension ${manifest.name} (id ${manifest.id})')
	}
	return ExtensionCallTask[T]{
		receiver:         receiver
		workers:          [extension.worker.clone()]
		tasks:            [extension.task.clone()]
		closed_message:   'wasm extension channel, extension ${manifest.name} (id ${manifest.id})'
		immediate_errors: failures
	}
}

struct NextExtensionCall {
	closed bool
mut:
	items []QueuedCall
}

fn take_extension_call(inbox &ExtensionInbox) NextExtensionCall {
	lock inbox.data {
		if inbox.data.items.len > 0 {
			return NextExtensionCall{ items: [inbox.data.items.pop_left()] }
		}
		if !inbox.data.open {
			inbox.data.receiver_alive = false
			return NextExtensionCall{ closed: true }
		}
		return NextExtensionCall{}
	}
}

fn cancel_extension_inbox(inbox &ExtensionInbox) {
	lock inbox.data {
		inbox.data.open = false
		inbox.data.receiver_alive = false
		for inbox.data.items.len > 0 {
			mut disposing := inbox.data.items.pop()
			disposing.close()
		}
		inbox.data.items = []QueuedCall{}
	}
}

fn clear_native_status(state &WasmState) {
	state.host.owner.get().runtime.set_status_source(&state.native, none)
}

pub fn (worker &WeakExtensionWorker) cancel() {
	owner := worker.owner.upgrade() or { return }
	cancel_owned_extension_worker(ExtensionWorker{ owner: owner })
}

fn cancel_owned_extension_worker(worker ExtensionWorker) {
	mut owned := worker
	owned.cancel()
	owned.owner.drop()
}

@[markused]
fn (mut call PendingCall[T]) drop[T]() { call.close() }

fn (mut call PendingCall[T]) close[T]() {
	for call.body.len > 0 {
		mut body := call.body.pop()
		body.cancel()
	}
	call.body = []CallBody[T]{}
	call.sender.drop()
}
