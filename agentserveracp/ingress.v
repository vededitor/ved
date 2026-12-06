// SPDX-License-Identifier: GPL-3.0-or-later
module agentserveracp

import x.json2

pub struct NotificationByteCounter {
pub mut:
	count uint
}

pub fn (mut counter NotificationByteCounter) write(bytes &[]u8) !uint {
	size := uint(bytes.len)
	counter.count = if counter.count > ~uint(0) - size { ~uint(0) } else { counter.count + size }
	return size
}

pub fn (mut counter NotificationByteCounter) flush() ! {}

pub type NotificationToSize = SessionWire | TerminalWire

pub fn notification_size(notification NotificationToSize, mut host Host) !uint {
	encoded := match notification {
		TerminalWire {
			host.encode_terminal(&notification) or {
				drop_owned(err)
				return acp_text_error(internal_error_code, 'Internal error', 'Failed to size ACP session update')
			}
		}
		SessionWire {
			host.encode_session(&notification) or {
				drop_owned(err)
				return acp_text_error(internal_error_code, 'Internal error', 'Failed to size ACP session update')
			}
		}
	}
	defer { drop_owned(encoded) }
	mut counter := NotificationByteCounter{}
	counter.write(&encoded)!
	return counter.count
}

pub interface TerminalDispatch {
mut:
	dispatch(notification DecodedTerminalNotification, encoded_bytes uint, mut host Host) !
}

pub interface SessionDispatch {
mut:
	dispatch(notification InboundSessionNotification, encoded_bytes uint, mut host Host) !
}

pub struct TerminalHandler implements Drop {
pub:
	measure_payload bool
mut:
	dispatchers []TerminalDispatch
}

@[markused]
pub fn (mut handler TerminalHandler) drop() {
	for handler.dispatchers.len > 0 {
		dispatcher := handler.dispatchers.pop()
		drop_owned(dispatcher)
	}
	handler.dispatchers = []TerminalDispatch{}
}

pub struct SessionHandler implements Drop {
mut:
	dispatchers []SessionDispatch
}

@[markused]
pub fn (mut handler SessionHandler) drop() {
	for handler.dispatchers.len > 0 {
		dispatcher := handler.dispatchers.pop()
		drop_owned(dispatcher)
	}
	handler.dispatchers = []SessionDispatch{}
}

pub enum RouteKind {
	auth
	permission
	create_elicitation
	complete_elicitation
}

pub struct IngressRoute {
pub:
	kind   RouteKind
	sender DispatchSender
}

pub struct ClientBuilder implements Drop {
pub mut:
	base_owners []Entity
	terminals   []TerminalHandler
	sessions    []SessionHandler
	routes      []IngressRoute
}

@[markused]
pub fn (mut builder ClientBuilder) drop() {
	builder.base_owners = []Entity{}
	builder.terminals = []TerminalHandler{}
	builder.sessions = []SessionHandler{}
	builder.routes = []IngressRoute{}
}

pub fn v2_terminal_client_builder(dispatch TerminalDispatch) ClientBuilder {
	return with_v2_terminal_notifications(ClientBuilder{}, false, dispatch)
}

pub fn with_v2_terminal_notifications(builder ClientBuilder, measure_payload bool, dispatch TerminalDispatch) ClientBuilder {
	mut result := builder
	result.terminals << TerminalHandler{ measure_payload: measure_payload, dispatchers: [dispatch] }
	return result
}

pub fn with_v2_session_notifications(builder ClientBuilder, dispatch SessionDispatch) ClientBuilder {
	mut result := builder
	result.sessions << SessionHandler{ dispatchers: [dispatch] }
	return result
}

struct QueueTerminalDispatch {
	sender DispatchSender
}

fn (mut dispatch QueueTerminalDispatch) dispatch(notification DecodedTerminalNotification, encoded_bytes uint, mut host Host) ! {
	converted := InboundSessionNotification{ session_id: notification.session_id.clone(), update: SessionUpdate{ kind: .terminal, json: notification.update_json.clone() } }
	enqueue_notification(&dispatch.sender, Notification{ kind: .session, session: converted, encoded_bytes: encoded_bytes }, dispatch_notification, mut host)
}

struct QueueSessionDispatch {
	sender DispatchSender
}

fn (mut dispatch QueueSessionDispatch) dispatch(notification InboundSessionNotification, encoded_bytes uint, mut host Host) ! {
	enqueue_notification(&dispatch.sender, Notification{ kind: .session, session: notification, encoded_bytes: encoded_bytes }, dispatch_notification, mut host)
}

pub fn with_v2_client_ingress(builder ClientBuilder, dispatch_sender DispatchSender) ClientBuilder {
	terminal := with_v2_terminal_notifications(builder, true, QueueTerminalDispatch{ sender: dispatch_sender.clone() })
	mut result := with_v2_session_notifications(terminal, QueueSessionDispatch{ sender: dispatch_sender.clone() })
	result.routes << IngressRoute{ kind: .auth, sender: dispatch_sender.clone() }
	result.routes << IngressRoute{ kind: .permission, sender: dispatch_sender.clone() }
	result.routes << IngressRoute{ kind: .create_elicitation, sender: dispatch_sender.clone() }
	result.routes << IngressRoute{ kind: .complete_elicitation, sender: dispatch_sender }
	return result
}

struct TerminalDiscriminator {
	update TerminalUpdateDiscriminator
}

struct TerminalUpdateDiscriminator {
	session_update string @[json: 'sessionUpdate']
}

fn is_terminal_message(message &UntypedMessage) bool {
	if message.method != 'session/update' { return false }
	parsed := json2.decode[TerminalDiscriminator](message.params) or {
		drop_owned(err)
		return false
	}
	return parsed.update.session_update in ['terminal_update', 'terminal_output_chunk']
}

pub struct RetainedIngress {
pub:
	message    UntypedMessage
	session    SessionWire
	connection Entity
	retry      bool
}

pub struct IngressResult {
pub:
	handled   bool
	remaining []RetainedIngress
}

pub fn (mut builder ClientBuilder) receive_terminal(message UntypedMessage, connection Entity, mut host Host) !IngressResult {
	if builder.terminals.len == 0 || !is_terminal_message(&message) {
		return IngressResult{ remaining: [RetainedIngress{ message: message, connection: connection }] }
	}
	defer { drop_owned(connection) }
	notification := host.parse_terminal(&message)!
	encoded_bytes := if builder.terminals[0].measure_payload {
		notification_size(NotificationToSize(notification.clone()), mut host)!
	} else {
		uint(0)
	}
	mut decoded := host.decode_terminal(notification) or {
		error := take_error(err)
		return acp_text_error(invalid_params_code, 'Invalid params', error.chain())
	}
	if decoded.notifications.len == 0 {
		return acp_text_error(internal_error_code, 'Internal error', 'Terminal notification was not decoded')
	}
	builder.terminals[0].dispatchers[0].dispatch(decoded.notifications.pop(), encoded_bytes, mut host)!
	return IngressResult{ handled: true }
}

pub fn (mut builder ClientBuilder) receive_session(notification SessionWire, connection Entity, mut host Host) !IngressResult {
	if builder.sessions.len == 0 {
		return IngressResult{ remaining: [RetainedIngress{ session: notification, connection: connection }] }
	}
	encoded_bytes := notification_size(NotificationToSize(notification.clone()), mut host) or {
		drop_owned(connection)
		return take_error(err)
	}
	mut converted := host.convert_session(&notification)
	if converted.notifications.len == 0 {
		return IngressResult{ remaining: [RetainedIngress{ session: notification, connection: connection }] }
	}
	defer { drop_owned(connection) }
	builder.sessions[0].dispatchers[0].dispatch(converted.notifications.pop(), encoded_bytes, mut host)!
	return IngressResult{ handled: true }
}

pub fn (builder &ClientBuilder) receive_notification(notification Notification, mut host Host) ?Notification {
	kind := match notification.kind {
		.auth { RouteKind.auth }
		.complete { RouteKind.complete_elicitation }
		.session { return notification }
	}
	for i in 0 .. builder.routes.len {
		if builder.routes[i].kind == kind {
			enqueue_notification(&builder.routes[i].sender, notification, dispatch_notification, mut host)
			return none
		}
	}
	return notification
}

pub struct RetainedRequest {
pub:
	request   Request
	responder Responder
}

pub fn (builder &ClientBuilder) receive_request(request Request, responder Responder, mut host Host) ?RetainedRequest {
	kind := if request.kind == .permission {
		RouteKind.permission
	} else {
		RouteKind.create_elicitation
	}
	for i in 0 .. builder.routes.len {
		if builder.routes[i].kind == kind {
			handler := if request.kind == .permission {
				RequestHandler(handle_v2_request_permission)
			} else {
				RequestHandler(handle_v2_create_elicitation)
			}
			enqueue_request(&builder.routes[i].sender, request, responder, handler, mut host)
			return none
		}
	}
	return RetainedRequest{ request: request, responder: responder }
}
