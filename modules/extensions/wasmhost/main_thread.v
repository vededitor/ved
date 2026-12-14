// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import sync.arc
import modules.extensions.wasmhostv080 as api

interface QueuedMainCall {
mut:
	poll(app &api.Handle) bool
	close()
}

struct PendingMainCall[T] implements Drop {
mut:
	body   []MainThreadBody[T]
	sender ReplySender[T] @[required]
}

fn (mut call PendingMainCall[T]) poll[T](app &api.Handle) bool {
	result := call.body[0].poll(app)
	if result.state == .pending { return false }
	call.sender.send(result)
	call.close()
	return true
}

struct MainThreadQueue {
mut:
	open  bool = true
	items []QueuedMainCall
}

struct MainThreadInbox implements Drop {
	data shared MainThreadQueue
}

fn (mut inbox MainThreadInbox) drop() {
	borrowed_data := &inbox

	lock borrowed_data.data {
		for borrowed_data.data.items.len > 0 {
			mut disposing := borrowed_data.data.items.pop()
			disposing.close()
		}
		borrowed_data.data.items = []QueuedMainCall{}
	}
}

struct MainThreadExecution {
mut:
	active []QueuedMainCall
	done   bool
}

struct SharedMainThreadWorker implements Drop {
mut:
	inbox     arc.Arc[MainThreadInbox] @[required]
	app       api.Handle               @[required]
	execution shared MainThreadExecution
}

fn (mut worker SharedMainThreadWorker) drop() {
	borrowed_inbox := worker.inbox.get()
	borrowed_execution := &worker

	lock borrowed_inbox.data {
		borrowed_inbox.data.open = false
		for borrowed_inbox.data.items.len > 0 {
			mut disposing := borrowed_inbox.data.items.pop()
			disposing.close()
		}
		borrowed_inbox.data.items = []QueuedMainCall{}
	}
	lock borrowed_execution.execution {
		for borrowed_execution.execution.active.len > 0 {
			mut disposing := borrowed_execution.execution.active.pop()
			disposing.close()
		}
		borrowed_execution.execution.active = []QueuedMainCall{}
	}
	worker.inbox.drop()
	worker.app.drop()
}

pub struct MainThreadWorker implements IClone {
mut:
	owner arc.Arc[SharedMainThreadWorker] @[required]
}

pub struct WeakMainThreadWorker implements IClone {
mut:
	owner arc.Weak[SharedMainThreadWorker] @[required]
}

fn new_main_thread_worker(app api.Handle) MainThreadWorker {
	return MainThreadWorker{
		owner: arc.new(SharedMainThreadWorker{
			inbox:     arc.new(MainThreadInbox{ data: MainThreadQueue{} })
			app:       app
			execution: MainThreadExecution{}
		})
	}
}

pub fn (worker &MainThreadWorker) clone() MainThreadWorker {
	return MainThreadWorker{ owner: worker.owner.clone() }
}

pub fn (worker &MainThreadWorker) downgrade() WeakMainThreadWorker {
	return WeakMainThreadWorker{ owner: worker.owner.downgrade() }
}

pub fn (worker &WeakMainThreadWorker) clone() WeakMainThreadWorker {
	return WeakMainThreadWorker{ owner: worker.owner.clone() }
}

pub fn (worker &WeakMainThreadWorker) poll() bool {
	owner := worker.owner.upgrade() or { return true }
	return poll_owned_main_thread_worker(MainThreadWorker{ owner: owner })
}

fn poll_owned_main_thread_worker(worker MainThreadWorker) bool {
	mut owned := worker
	result := owned.poll()
	owned.owner.drop()
	return result
}

pub fn (worker &MainThreadWorker) poll() bool {
	borrowed_execution := worker.owner.get()

	lock borrowed_execution.execution {
		if borrowed_execution.execution.done { return true }
		for {
			if borrowed_execution.execution.active.len == 0 {
				mut next := take_main_thread_call(worker.owner.get().inbox.get())
				if next.items.len > 0 {
					borrowed_execution.execution.active << next.items.pop()
				} else if next.closed {
					borrowed_execution.execution.done = true
					return true
				} else {
					return false
				}
			}
			if !borrowed_execution.execution.active[0].poll(&worker.owner.get().app) {
				return false
			}
			for borrowed_execution.execution.active.len > 0 {
				mut disposing := borrowed_execution.execution.active.pop()
				disposing.close()
			}
			borrowed_execution.execution.active = []QueuedMainCall{}
		}
	}
}

fn (worker &MainThreadWorker) enqueue(call QueuedMainCall) bool {
	mut owned := call
	borrowed_inbox := worker.owner.get().inbox.get()
	lock borrowed_inbox.data {
		if borrowed_inbox.data.open {
			borrowed_inbox.data.items << owned
			return true
		}
	}
	owned.close()
	return false
}

pub fn (worker &MainThreadWorker) cancel() {
	borrowed_execution := worker.owner.get()

	lock borrowed_execution.execution {
		cancel_main_thread_inbox(worker.owner.get().inbox.get())
		for borrowed_execution.execution.active.len > 0 {
			mut disposing := borrowed_execution.execution.active.pop()
			disposing.close()
		}
		borrowed_execution.execution.active = []QueuedMainCall{}
		borrowed_execution.execution.done = true
	}
}

pub struct MainThreadTask[T] implements Owned {
mut:
	receiver       ReplyReceiver[T] @[required]
	closed_message string
}

pub fn (mut task MainThreadTask[T]) poll[T]() api.NativePoll[T] {
	mut result := task.receiver.poll(&task.closed_message)
	if result.state == .failed { panic(result.take_error().msg()) }
	return result
}

pub fn (state &WasmState) on_main_thread[T](body MainThreadBody[T]) MainThreadTask[T] {
	sender, receiver := new_reply[T]()
	manifest := state.manifest.get()
	if !state.host.owner.get().main_thread.enqueue(PendingMainCall[T]{ body: [body], sender: sender }) {
		panic('main thread message channel should not be closed yet, extension ${manifest.name} (id ${manifest.id})')
	}
	state.host.owner.get().runtime.wake_main_thread_task(&state.host.owner.get().main_thread_task)
	return MainThreadTask[T]{ receiver: receiver, closed_message: 'main thread message channel, extension ${manifest.name} (id ${manifest.id})' }
}

pub fn (host &WasmHost) poll_main_thread() bool { return host.owner.get().main_thread.poll() }

struct NextMainThreadCall {
	closed bool
mut:
	items []QueuedMainCall
}

fn take_main_thread_call(inbox &MainThreadInbox) NextMainThreadCall {
	lock inbox.data {
		if inbox.data.items.len > 0 {
			return NextMainThreadCall{ items: [inbox.data.items.pop_left()] }
		}
		return NextMainThreadCall{ closed: !inbox.data.open }
	}
}

fn cancel_main_thread_inbox(inbox &MainThreadInbox) {
	lock inbox.data {
		inbox.data.open = false
		for inbox.data.items.len > 0 {
			mut disposing := inbox.data.items.pop()
			disposing.close()
		}
		inbox.data.items = []QueuedMainCall{}
	}
}

pub fn (worker &WeakMainThreadWorker) cancel() {
	owner := worker.owner.upgrade() or { return }
	cancel_owned_main_thread_worker(MainThreadWorker{ owner: owner })
}

fn cancel_owned_main_thread_worker(worker MainThreadWorker) {
	mut owned := worker
	owned.cancel()
	owned.owner.drop()
}

@[markused]
fn (mut call PendingMainCall[T]) drop[T]() { call.close() }

fn (mut call PendingMainCall[T]) close[T]() {
	for call.body.len > 0 {
		mut body := call.body.pop()
		body.cancel()
	}
	call.body = []MainThreadBody[T]{}
	call.sender.drop()
}
