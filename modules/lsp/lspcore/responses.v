// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

pub struct ResponseHandlers implements Drop {
pub mut:
	active  bool = true
	entries []ResponseEntry
}

pub struct ResponseEntry {
pub:
	id RequestId
pub mut:
	deliveries []ResponseDelivery
}

pub struct ResponseDelivery implements Drop {
mut:
	senders  []ReplySender
	decoder  Decoder
	executor Executor
}

@[markused]
pub fn (mut delivery ResponseDelivery) drop() {
	delivery.senders = []ReplySender{}
	delivery.decoder.drop()
	delivery.executor.drop()
}

@[markused]
pub fn (mut table ResponseHandlers) drop() { table.entries = []ResponseEntry{} }

fn clear_responses(table &SharedCell[ResponseHandlers]) {
	mut guard := write_recover(table)
	mut entries := unsafe { guard.get() }
	entries.active = false
	entries.entries = []ResponseEntry{}
	release_guard(guard)
}

fn remove_response(table &SharedCell[ResponseHandlers], id &RequestId) ?ResponseDelivery {
	mut guard := write_recover(table)
	mut state := unsafe { guard.get() }
	mut kept := []ResponseEntry{}
	mut removed := []ResponseDelivery{}
	for state.entries.len > 0 {
		mut entry := state.entries.pop()
		if entry.id.equals(id) { removed << entry.deliveries.pop() } else { kept << entry }
	}
	kept.reverse_in_place()
	state.entries = kept
	release_guard(guard)
	if removed.len > 0 { return removed.pop() }
	return none
}

// Called by the missing input_handler module after matching a wire response.
// The removed FnOnce handler owns its decoder, oneshot sender and executor.
pub fn deliver_response(table &SharedCell[ResponseHandlers], id RequestId, response RpcResult) ?Task {
	mut delivery := remove_response(table, &id) or {
		drop_owned(response)
		return none
	}
	return delivery.run(response)
}

fn (mut delivery ResponseDelivery) run(response RpcResult) Task {
	assert delivery.senders.len == 1
	return delivery.executor.spawn(job(DecodeResponseJob{ senders: [delivery.senders.pop()], response: [response], decoder: delivery.decoder.clone(), executor: delivery.executor.clone() }), false)
}

struct DecodeResponseJob implements Drop {
mut:
	senders  []ReplySender
	response []RpcResult
	decoder  Decoder
	executor Executor
}

fn (mut work DecodeResponseJob) poll() !bool {
	assert work.senders.len == 1 && work.response.len == 1
	mut response := work.response.pop()
	mut sender := work.senders.pop()
	if response.errors.len > 0 {
		error := response.errors.pop()
		sender.send(ConnectionResult{ errors: [ConnectionError{ message: error.message.clone(), rpc: [error] }] })
	} else {
		assert response.values.len == 1
		raw := response.values.pop()
		value := deserialize_result(&raw, &work.decoder) or {
			message := err.msg()
			work.executor.log(.error, 'failed to deserialize response from language server: ${message}. response from language server: ${raw}')
			drop_owned(err)
			sender.send(ConnectionResult{ errors: [connection_error('failed to deserialize response: ${message}')] })
			return true
		}
		sender.send(ConnectionResult{ values: [value] })
	}
	return true
}

@[markused]
fn (mut work DecodeResponseJob) drop() {
	work.senders = []ReplySender{}
	work.response = []RpcResult{}
	work.decoder.drop()
	work.executor.drop()
}

pub interface LspRequestFuture {
	id() int
mut:
	poll() ?ConnectionResult
}

pub struct LspRequest implements Drop {
pub:
	request_id int
mut:
	state    RequestState
	armed    bool
	begun    bool
	finished bool
}

pub fn lsp_request_new(id int, state RequestState) LspRequest {
	return LspRequest{ request_id: id, state: state }
}

pub struct RequestState implements Drop {
pub mut:
	response_handlers SharedCell[ResponseHandlers]
	outbound          WeakOutboundSender
	executor          Executor
	receivers         []ReplyReceiver
	timers            []Timer
	startup_errors    []ConnectionError
	method            string
	started_ns        u64
}

@[markused]
pub fn (mut state RequestState) drop() {
	state.response_handlers.drop()
	state.outbound.drop()
	state.executor.drop()
	state.receivers = []ReplyReceiver{}
	state.timers = []Timer{}
	state.startup_errors = []ConnectionError{}
	state.method = ''
}

pub fn (request &LspRequest) id() int { return request.request_id }

// The continuation owns its pending future state. Polling never moves a native
// future's pinned allocation: native futures expose only their stable adapter.
pub fn (mut request LspRequest) poll() ?ConnectionResult {
	assert !request.finished, 'request already completed'
	if !request.begun {
		request.begun = true
		if request.state.startup_errors.len > 0 {
			request.finished = true
			return ConnectionResult{ errors: [request.state.startup_errors.pop_left()] }
		}
		request.armed = true
	}
	if response := request.state.receivers[0].poll() {
		request.state.executor.log(.trace, 'Took ${request.state.executor.now_ns() - request.state.started_ns}ns to receive response to ${request.state.method} id ${request.request_id}')
		request.armed = false
		request.finished = true
		if response.kind == .connection_reset {
			request.state.executor.log(.error, 'Server reset connection for a request ${request.state.method} id ${request.request_id}')
		}
		return response
	}
	if request.state.timers[0].poll() {
		request.state.executor.log(.error, 'Cancelled LSP request task for ${request.state.method} id ${request.request_id} which took over ${request.state.timers[0].duration_ns}ns')
		mut guard := read_recover(&request.state.response_handlers)
		active := guard.get().active
		release_guard(guard)
		request.finished = true
		if !active {
			request.cancel_armed()
			return ConnectionResult{ errors: [connection_error('server shut down')] }
		}
		response_id := int_request_id(request.request_id)
		if removed := remove_response(&request.state.response_handlers, &response_id) {
			drop_owned(removed)
		}
		request.cancel_armed()
		return ConnectionResult{ kind: .timeout }
	}
	return none
}

@[markused]
pub fn (mut request LspRequest) drop() {
	request.cancel_armed()
	request.state.drop()
}

pub fn request_internal_with_timer(next_id &AtomicId, response_handlers &SharedCell[ResponseHandlers], outbound &OutboundSender, executor &Executor, timer Timer, method string, params Payload, decoder Decoder) LspRequest {
	id := next_id.next()
	request_id := int_request_id(id)
	message := encode_request(&request_id, &method, &params)
	drop_owned(params)
	mut channel := reply_channel()
	mut guard := write_recover(response_handlers)
	mut table := unsafe { guard.get() }
	mut startup_errors := []ConnectionError{}
	if !table.active {
		startup_errors << connection_error('server shut down')
	} else {
		table.entries << ResponseEntry{ id: int_request_id(id), deliveries: [ResponseDelivery{ senders: [channel.senders.pop()], decoder: decoder.clone(), executor: executor.clone() }] }
	}
	release_guard(guard)
	outbound.send(serialized_message(message)) or {
		startup_errors << connection_error("failed to write to language server's stdin: ${err.msg()}")
		drop_owned(err)
	}
	// Preserve first failure precedence: registration precedes send in the source.
	return lsp_request_new(id, RequestState{ response_handlers: response_handlers.clone(), outbound: outbound.downgrade(), executor: executor.clone(), receivers: [channel.receivers.pop()], timers: [timer], startup_errors: startup_errors, method: method, started_ns: executor.now_ns() })
}

pub fn request_internal(next_id &AtomicId, response_handlers &SharedCell[ResponseHandlers], outbound &OutboundSender, executor &Executor, timeout_ns u64, method string, params Payload, decoder Decoder) LspRequest {
	return request_internal_with_timer(next_id, response_handlers, outbound, executor, request_timeout_future(executor, timeout_ns), method, params, decoder)
}

pub fn request_timeout_future(executor &Executor, timeout_ns u64) Timer {
	if timeout_ns == 0 || timeout_ns == max_duration_ns { return never_timer() }
	return executor.timer(timeout_ns)
}

pub fn notify_internal(outbound &OutboundSender, method string, params Payload) ! {
	return outbound.send(pending_message(NotificationSerialization{ method: method, params: [params] }))
}

fn (mut request LspRequest) cancel_armed() {
	if request.armed {
		request.armed = false
		if sender := request.state.outbound.upgrade() {
			id := request.request_id
			notify_internal(&sender, '$/cancelRequest', json_payload('{"id":${id}}')) or { drop_owned(err) }
			drop_owned(sender)
		}
	}
}
