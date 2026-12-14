// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

pub interface NativeNotificationCallback {
mut:
	call(params Payload, executor &Executor)
	release()
}

pub interface NativeRequestCallback {
mut:
	call(params Payload, executor &Executor) ResponseFuture
	release()
}

pub interface NativeIoCallback {
mut:
	call(kind IoKind, message &string)
	release()
}

pub interface NativeUnhandledCallback {
	call(message &IncomingMessage) bool
	release()
}

pub struct RegisteredHandler implements Drop {
mut:
	decoder       Decoder
	notifications []NativeNotificationCallback
	requests      []NativeRequestCallback
	outbound      []OutboundSender
	pending       []SharedCell[PendingTasks]
}

@[markused]
pub fn (mut handler RegisteredHandler) drop() {
	handler.decoder.drop()
	for handler.notifications.len > 0 {
		mut native := handler.notifications.pop()
		native.release()
		drop_owned(native)
	}
	handler.notifications = []NativeNotificationCallback{}
	for handler.requests.len > 0 {
		mut native := handler.requests.pop()
		native.release()
		drop_owned(native)
	}
	handler.requests = []NativeRequestCallback{}
	handler.outbound = []OutboundSender{}
	for handler.pending.len > 0 { release_shared(handler.pending.pop()) }
	handler.pending = []SharedCell[PendingTasks]{}
}

pub struct HandlerEntry {
pub:
	method string
pub mut:
	handlers []RegisteredHandler
}

pub struct NotificationHandlers implements Drop {
pub mut:
	entries []HandlerEntry
}

@[markused]
pub fn (mut table NotificationHandlers) drop() { table.entries = []HandlerEntry{} }

fn remove_handler(table &SharedCell[NotificationHandlers], method &string) {
	mut guard := write_recover(table)
	mut state := unsafe { guard.get() }
	mut kept := []HandlerEntry{}
	for state.entries.len > 0 {
		entry := state.entries.pop()
		if entry.method == *method { drop_owned(entry) } else { kept << entry }
	}
	kept.reverse_in_place()
	state.entries = kept
	release_guard(guard)
}

fn insert_handler(table &SharedCell[NotificationHandlers], method string, handler RegisteredHandler) {
	mut guard := write_recover(table)
	mut state := unsafe { guard.get() }
	mut duplicate := false
	for i in 0 .. state.entries.len {
		if state.entries[i].method == method {
			duplicate = true
			break
		}
	}
	assert !duplicate, 'registered multiple handlers for the same LSP method'
	state.entries << HandlerEntry{ method: method, handlers: [handler] }
	release_guard(guard)
}

pub struct PendingTaskEntry {
pub:
	id RequestId
pub mut:
	tasks []Task
}

pub struct PendingTasks implements Drop {
pub mut:
	entries []PendingTaskEntry
}

@[markused]
pub fn (mut pending PendingTasks) drop() { pending.entries = []PendingTaskEntry{} }

fn remove_pending(pending &SharedCell[PendingTasks], id &RequestId) {
	mut guard := write_recover(pending)
	mut state := unsafe { guard.get() }
	mut kept := []PendingTaskEntry{}
	for state.entries.len > 0 {
		entry := state.entries.pop()
		if entry.id.equals(id) { drop_owned(entry) } else { kept << entry }
	}
	kept.reverse_in_place()
	state.entries = kept
	release_guard(guard)
}

fn insert_pending(pending &SharedCell[PendingTasks], id RequestId, task Task) {
	remove_pending(pending, &id)
	mut guard := write_recover(pending)
	mut state := unsafe { guard.get() }
	state.entries << PendingTaskEntry{ id: id, tasks: [task] }
	release_guard(guard)
}

fn (mut handler RegisteredHandler) call(mut message IncomingMessage, executor &Executor) {
	if handler.notifications.len > 0 {
		input := if message.params.len > 0 { message.params.pop() } else { json_payload('null') }
		params := deserialize_params(input, &handler.decoder) or {
			log_error(executor, err)
			return
		}
		handler.notifications[0].call(params, executor)
		return
	}
	if message.ids.len == 0 { return }
	id := message.ids.pop()
	input := if message.params.len > 0 { message.params.pop() } else { json_payload('null') }
	params := deserialize_params(input, &handler.decoder) or {
		description := err.msg()
		executor.log(.error, 'error deserializing ${message.method} request: ${description}')
		response := response_error_new(response_error_code_from(-32700), description.clone())
		handler.outbound[0].send(serialized_message(encode_response_error(&id, &response))) or { drop_owned(err) }
		drop_owned(err)
		return
	}
	future := handler.requests[0].call(params, executor)
	pending_job := job(RespondJob{ id: id.clone(), futures: [future], outbound: handler.outbound[0].clone(), pending: handler.pending[0].clone(), executor: executor.clone() })
	task := executor.spawn(pending_job, true)
	insert_pending(&handler.pending[0], id, task)
}

struct RespondJob implements Drop {
mut:
	id       RequestId
	futures  []ResponseFuture
	outbound OutboundSender
	pending  SharedCell[PendingTasks]
	executor Executor
	done     bool
}

fn (mut work RespondJob) poll() !bool {
	assert !work.done
	mut result := work.futures[0].poll() or {
		error := take_connection_error(err)
		response := if error.rpc.len > 0 {
			error.rpc[0].clone()
		} else {
			response_error_new(response_error_code_from(-32803), error.message.clone())
		}
		work.outbound.send(serialized_message(encode_response_error(&work.id, &response))) or { drop_owned(err) }
		work.done = true
		remove_pending(&work.pending, &work.id)
		return true
	}
	if !result.ready { return false }
	assert result.values.len == 1
	value := result.values.pop()
	serialized := encode_response(&work.id, &value)
	drop_owned(value)
	drop_owned(result)
	work.outbound.send(serialized_message(serialized)) or { drop_owned(err) }
	work.done = true
	remove_pending(&work.pending, &work.id)
	return true
}

@[markused]
fn (mut work RespondJob) drop() {
	work.id.text = ''
	work.futures = []ResponseFuture{}
	work.outbound.drop()
	work.pending.drop()
	work.executor.drop()
}

pub struct IoEntry {
pub:
	id int
pub mut:
	callbacks []NativeIoCallback
}

pub struct IoHandlers implements Drop {
pub mut:
	entries []IoEntry
}

@[markused]
pub fn (mut handlers IoHandlers) drop() {
	for handlers.entries.len > 0 {
		mut entry := handlers.entries.pop()
		for entry.callbacks.len > 0 {
			mut native := entry.callbacks.pop()
			native.release()
			drop_owned(native)
		}
	}
	handlers.entries = []IoEntry{}
}

fn remove_io(handlers &SharedCell[IoHandlers], id int) {
	mut guard := write_recover(handlers)
	mut state := unsafe { guard.get() }
	mut kept := []IoEntry{}
	for state.entries.len > 0 {
		mut entry := state.entries.pop()
		if entry.id == id {
			for entry.callbacks.len > 0 {
				mut native := entry.callbacks.pop()
				native.release()
				drop_owned(native)
			}
		} else {
			kept << entry
		}
	}
	kept.reverse_in_place()
	state.entries = kept
	release_guard(guard)
}

pub fn notify_io(handlers &SharedCell[IoHandlers], kind IoKind, message &string) {
	mut guard := write_recover(handlers)
	mut state := unsafe { guard.get() }
	for i in 0 .. state.entries.len { state.entries[i].callbacks[0].call(kind, message) }
	release_guard(guard)
}

pub enum SubscriptionKind {
	notification
	io
}

pub struct Subscription implements Drop {
pub:
	kind SubscriptionKind
pub mut:
	method string
	id     int
mut:
	notification_handlers []WeakCell[NotificationHandlers]
	io_handlers           []WeakCell[IoHandlers]
}

pub fn (mut subscription Subscription) detach() {
	for subscription.notification_handlers.len > 0 {
		mut weak := subscription.notification_handlers.pop()
		weak.core.drop()
	}
	subscription.notification_handlers = []WeakCell[NotificationHandlers]{}
	for subscription.io_handlers.len > 0 {
		mut weak := subscription.io_handlers.pop()
		weak.core.drop()
	}
	subscription.io_handlers = []WeakCell[IoHandlers]{}
}

@[markused]
pub fn (mut subscription Subscription) drop() {
	if subscription.notification_handlers.len > 0 {
		if handlers := subscription.notification_handlers[0].upgrade() {
			remove_handler(&handlers, &subscription.method)
			release_shared(handlers)
		}
	}
	if subscription.io_handlers.len > 0 {
		if handlers := subscription.io_handlers[0].upgrade() {
			remove_io(&handlers, subscription.id)
			release_shared(handlers)
		}
	}
	subscription.detach()
	subscription.method = ''
}
