// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

import sync.arc

pub interface NativeAcknowledgmentSender {
	send() bool
	release()
}

pub struct AcknowledgmentSender implements Drop {
mut:
	native []NativeAcknowledgmentSender
}

pub fn acknowledgment_sender(native NativeAcknowledgmentSender) AcknowledgmentSender {
	return AcknowledgmentSender{ native: [native] }
}

pub fn (sender &AcknowledgmentSender) send() bool { return sender.native[0].send() }

@[markused]
pub fn (mut sender AcknowledgmentSender) drop() {
	if sender.native.len > 0 {
		native := sender.native.pop()
		native.release()
		drop_owned(native)
	}
	sender.native = []NativeAcknowledgmentSender{}
}

pub struct AcknowledgmentPair {
pub:
	sender   AcknowledgmentSender
	receiver Acknowledgment
}

// Dynamic work implements the Rust consuming Box contract through a unique
// ForegroundWork envelope. run/reject remove its payload before dispatch;
// every branch then destroys the dynamic box and all still-owned captures.
pub interface ForegroundWorkItem {
mut:
	run(mut host Host, context &ClientContext)
	reject(mut host Host)
}

pub struct ForegroundWork implements Drop {
mut:
	items []ForegroundWorkItem
}

pub fn foreground_work(item ForegroundWorkItem) ForegroundWork {
	return ForegroundWork{ items: [item] }
}

pub fn (mut work ForegroundWork) run(mut host Host, context &ClientContext) {
	assert work.items.len == 1, 'foreground work already consumed'
	mut item := work.items.pop()
	item.run(mut host, context)
	drop_owned(item)
}

pub fn (mut work ForegroundWork) reject(mut host Host) {
	assert work.items.len == 1, 'foreground work already consumed'
	mut item := work.items.pop()
	item.reject(mut host)
	drop_owned(item)
}

@[markused]
pub fn (mut work ForegroundWork) drop() {
	for work.items.len > 0 {
		item := work.items.pop()
		drop_owned(item)
	}
	work.items = []ForegroundWorkItem{}
}

pub interface NativeDispatchQueue {
	send(work ForegroundWork) ?ForegroundWork
	one_shot() AcknowledgmentPair
	release()
}

struct DispatchOwner implements Drop {
mut:
	native []NativeDispatchQueue
}

@[markused]
fn (mut owner DispatchOwner) drop() {
	if owner.native.len > 0 {
		native := owner.native.pop()
		native.release()
		drop_owned(native)
	}
	owner.native = []NativeDispatchQueue{}
}

pub struct DispatchSender implements IClone, Drop {
mut:
	owner arc.Arc[DispatchOwner]
}

pub fn dispatch_sender(native NativeDispatchQueue) DispatchSender {
	return DispatchSender{ owner: arc.new(DispatchOwner{ native: [native] }) }
}

pub fn (sender &DispatchSender) clone() DispatchSender {
	return DispatchSender{ owner: sender.owner.clone() }
}

pub fn (sender &'a DispatchSender) borrow['a]() &'a NativeDispatchQueue {
	return &sender.owner.get().native[0]
}

@[markused]
pub fn (mut sender DispatchSender) drop() { sender.owner.drop() }

pub struct ForegroundBarrier implements Drop {
mut:
	acknowledgment []AcknowledgmentSender
}

pub fn (mut work ForegroundBarrier) run(mut host Host, context &ClientContext) {
	ack := work.acknowledgment.pop()
	defer { drop_owned(ack) }
	if !ack.send() {
		host.log(.debug, 'ACP foreground barrier was cancelled before acknowledgment')
	}
}

pub fn (mut work ForegroundBarrier) reject(mut host Host) {
	host.log(.debug, 'ACP foreground dispatch queue closed before acknowledgment')
}

@[markused]
pub fn (mut work ForegroundBarrier) drop() { work.acknowledgment = []AcknowledgmentSender{} }

pub struct ClientDisconnectWork implements Drop {
mut:
	acknowledgment []AcknowledgmentSender
}

pub fn (mut work ClientDisconnectWork) run(mut host Host, context &ClientContext) {
	if status := context.auth_status.upgrade() {
		host.auth_disconnect(&status)
		drop_owned(status)
	}
	if context.active_request_scopes.len > 0 {
		mut guard := write_recover(&context.active_request_scopes[0])
		mut scopes := unsafe { guard.get() }
		scopes.ids.clear()
		release_guard(guard)
	}
	if context.pending_session_updates.len > 0 {
		mut guard := write_recover(&context.pending_session_updates[0])
		mut pending := unsafe { guard.get() }
		pending.native[0].clear()
		release_guard(guard)
	}
	mut threads := snapshot_threads(&context.sessions)
	for threads.len > 0 {
		weak := threads.pop()
		if thread_owner := weak.upgrade() {
			host.thread_cancel_elicitations(&thread_owner)
			host.thread_connection_lost(&thread_owner)
			host.notify(&thread_owner)
			drop_owned(thread_owner)
		}
		drop_owned(weak)
	}
	host.store_cancel_all(&context.request_elicitations)
	ack := work.acknowledgment.pop()
	defer { drop_owned(ack) }
	if !ack.send() {
		host.log(.debug, 'ACP disconnect cleanup waiter was cancelled before acknowledgment')
	}
}

pub fn (mut work ClientDisconnectWork) reject(mut host Host) {
	host.log(.debug, 'ACP foreground dispatch queue closed before disconnect cleanup')
}

@[markused]
pub fn (mut work ClientDisconnectWork) drop() { work.acknowledgment = []AcknowledgmentSender{} }

pub enum QueueWaitKind {
	disconnect
	barrier
}

pub struct QueueWaitJob implements Drop {
pub:
	kind QueueWaitKind
mut:
	sender []DispatchSender
}

pub fn settle_after_disconnect(sender DispatchSender) QueueWaitJob {
	return QueueWaitJob{ kind: .disconnect, sender: [sender] }
}

pub fn drain_foreground_queue(sender &DispatchSender) QueueWaitJob {
	return QueueWaitJob{ kind: .barrier, sender: [sender.clone()] }
}

pub fn (mut job QueueWaitJob) run(mut host Host) ! {
	assert job.sender.len == 1, 'queue wait already consumed'
	sender := job.sender.pop()
	defer { drop_owned(sender) }
	pair := sender.borrow().one_shot()
	mut received := pair.receiver
	defer { drop_owned(received) }
	work := if job.kind == .disconnect {
		foreground_work(ClientDisconnectWork{ acknowledgment: [pair.sender] })
	} else {
		foreground_work(ForegroundBarrier{ acknowledgment: [pair.sender] })
	}
	if rejected := sender.borrow().send(work) {
		mut pending := rejected
		pending.reject(mut host)
		drop_owned(pending)
		return dispatch_queue_closed_error()
	}
	ok := received.wait() or {
		if job.kind == .barrier {
			error := take_error(err)
			return error.context(ErrorFrame{ message: 'ACP foreground dispatch queue closed' })
		}
		drop_owned(err)
		return dispatch_queue_closed_error()
	}
	if !ok { return dispatch_queue_closed_error() }
}

@[markused]
pub fn (mut job QueueWaitJob) drop() { job.sender = []DispatchSender{} }

pub type RequestHandler = fn (Request, Responder, mut Host, &ClientContext)

pub struct RequestForegroundWork implements Drop {
mut:
	requests   []Request
	responders []Responder
	handler    RequestHandler = handle_v2_request_permission
}

pub fn (mut work RequestForegroundWork) run(mut host Host, context &ClientContext) {
	work.handler(work.requests.pop(), work.responders.pop(), mut host, context)
}

pub fn (mut work RequestForegroundWork) reject(mut host Host) {
	host.log(.error, 'ACP foreground dispatch queue closed while handling inbound request')
	mut responder := work.responders.pop()
	responder.respond_error(dispatch_queue_closed_error()) or { log_native_error(mut host, err) }
	drop_owned(responder)
}

@[markused]
pub fn (mut work RequestForegroundWork) drop() {
	work.requests = []Request{}
	work.responders = []Responder{}
}

pub enum NotificationKind {
	session
	auth
	complete
}

pub struct Notification {
pub:
	kind           NotificationKind
	session        InboundSessionNotification
	encoded_bytes  uint
	json           string
	elicitation_id string
}

pub type NotificationHandler = fn (Notification, mut Host, &ClientContext)

pub struct NotificationForegroundWork implements Drop {
mut:
	notifications []Notification
	handler       NotificationHandler = dispatch_notification
}

pub fn (mut work NotificationForegroundWork) run(mut host Host, context &ClientContext) {
	work.handler(work.notifications.pop(), mut host, context)
}

pub fn (mut work NotificationForegroundWork) reject(mut host Host) {
	host.log(.error, 'ACP foreground dispatch queue closed while handling inbound notification')
}

@[markused]
pub fn (mut work NotificationForegroundWork) drop() { work.notifications = []Notification{} }

pub fn enqueue_request(sender &DispatchSender, request Request, responder Responder, handler RequestHandler, mut host Host) {
	work := foreground_work(RequestForegroundWork{ requests: [request], responders: [responder], handler: handler })
	if rejected := sender.borrow().send(work) {
		mut pending := rejected
		pending.reject(mut host)
		drop_owned(pending)
	}
}

pub fn enqueue_notification(sender &DispatchSender, notification Notification, handler NotificationHandler, mut host Host) {
	work := foreground_work(NotificationForegroundWork{ notifications: [notification], handler: handler })
	if rejected := sender.borrow().send(work) {
		mut pending := rejected
		pending.reject(mut host)
		drop_owned(pending)
	}
}

fn dispatch_notification(notification Notification, mut host Host, context &ClientContext) {
	match notification.kind {
		.session {
			route_v2_session_notification(notification.session, notification.encoded_bytes, mut host, context)
		}
		.auth { host.update_auth_status(notification.json, context) }
		.complete { handle_v2_complete_elicitation(notification.elicitation_id, mut host, context) }
	}
}
