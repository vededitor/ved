// SPDX-License-Identifier: Apache-2.0
module reqwestclient

pub enum RedirectKind {
	no_follow
	follow_limit
	follow_all
}

pub struct RedirectPolicy {
pub:
	kind  RedirectKind
	limit u32
}

pub struct Request implements Drop {
pub:
	method   string
	uri      string
	headers  []Header
	redirect ?RedirectPolicy
	timeout  ?Duration
pub mut:
	body Body
}

pub fn (mut request Request) drop() {
	request.body.drop()
	unsafe {
		request.method.free()
		request.uri.free()
		request.headers.free()
	}
}

pub struct OutgoingRequest implements Drop {
pub:
	method         string
	uri            string
	headers        []Header
	redirect_limit ?u64
	timeout        ?Duration
pub mut:
	body OutgoingBody
}

pub fn (mut request OutgoingRequest) drop() {
	request.body.drop()
	unsafe {
		request.method.free()
		request.uri.free()
		request.headers.free()
	}
}

pub struct NativeResponse implements Drop {
pub:
	status  u16
	version string
	headers []Header
mut:
	readers []AsyncReader
}

pub fn native_response(status u16, version string, headers []Header, reader AsyncReader) NativeResponse {
	return NativeResponse{ status: status, version: version, headers: headers, readers: [reader] }
}

pub fn (mut response NativeResponse) drop() {
	for response.readers.len > 0 {
		mut reader := response.readers.pop()
		reader.drop()
	}
	unsafe {
		response.readers.free()
		response.version.free()
		response.headers.free()
	}
}

pub struct Response implements Drop {
pub:
	status  u16
	version string
	headers []Header
pub mut:
	body Body
}

pub fn (mut response Response) drop() {
	response.body.drop()
	unsafe {
		response.version.free()
		response.headers.free()
	}
}

pub struct PendingApi {
pub:
	poll  fn (u64) ![]NativeResponse = unavailable_poll
	abort fn (u64)                   = unavailable_abort
}

fn unavailable_poll(_ u64) ![]NativeResponse {
	return error('Tokio join/reqwest send adapter is not connected')
}

fn unavailable_abort(_ u64) { panic('Tokio AbortHandle adapter is not connected') }

pub struct PendingRequest implements Drop {
	native NativeHandle
	api    PendingApi
mut:
	closed bool
}

pub fn pending_request(native NativeHandle, api PendingApi) PendingRequest {
	return PendingRequest{ native: native, api: api }
}

pub fn (mut pending PendingRequest) drop() {
	if !pending.closed {
		pending.api.abort(pending.native.id())
		pending.closed = true
	}
	pending.native.drop()
}

pub struct ClientApi {
pub:
	start fn (u64, u64, OutgoingRequest) !PendingRequest = unavailable_start
}

fn unavailable_start(_ u64, _ u64, request OutgoingRequest) !PendingRequest {
	mut owned := request
	owned.drop()
	return error('reqwest request.send adapter is not connected')
}

pub struct NativeClient implements Drop {
	native NativeHandle
	api    ClientApi
}

pub fn native_client(native NativeHandle, api ClientApi) NativeClient {
	return NativeClient{ native: native, api: api }
}

pub fn (client &NativeClient) clone() NativeClient {
	return NativeClient{ native: client.native.clone(), api: client.api }
}

pub fn (mut client NativeClient) drop() { client.native.drop() }

pub struct SendPoll {
pub:
	state PollState
pub mut:
	responses []Response
}

pub struct SendTask implements Drop {
mut:
	client   NativeClient
	runtime  NativeHandle
	requests []OutgoingRequest
	pending  []PendingRequest
	finished bool
}

pub fn (mut task SendTask) drop() {
	for task.requests.len > 0 {
		mut request := task.requests.pop()
		request.drop()
	}
	for task.pending.len > 0 {
		mut pending := task.pending.pop()
		pending.drop()
	}
	unsafe {
		task.requests.free()
		task.pending.free()
	}
	task.client.drop()
	task.runtime.drop()
	task.finished = true
}

pub fn (client &ReqwestClient) send(request Request) SendTask {
	mut owned := request
	defer { owned.drop() }
	mut redirect_limit := ?u64(none)
	if policy := owned.redirect {
		redirect_limit = match policy.kind {
			.no_follow { u64(0) }
			.follow_limit { u64(policy.limit) }
			.follow_all { u64(100) }
		}
	}
	mut body := OutgoingBody{ kind: owned.body.kind }
	if owned.body.kind == .bytes {
		body = OutgoingBody{ kind: .bytes, bytes: owned.body.bytes.clone() }
	} else if owned.body.kind == .reader {
		if owned.body.readers.len != 1 { panic('AsyncBody reader ownership slot is empty') }
		reader := owned.body.readers.pop()
		body = OutgoingBody{ kind: .reader, streams: [new_stream_reader(reader)] }
	}
	outgoing := OutgoingRequest{ method: owned.method.clone(), uri: owned.uri.clone(), headers: clone_headers(&owned.headers), redirect_limit: redirect_limit, timeout: owned.timeout, body: body }
	return SendTask{ client: client.native.clone(), runtime: client.runtime.clone(), requests: [outgoing] }
}

// Polling is the explicit executor boundary for the source BoxFuture. The task
// owns the request before spawn, and owns an abort-on-drop guard after spawn.
pub fn (mut task SendTask) poll() !SendPoll {
	if task.finished { return error('HTTP send future polled after completion') }
	if task.pending.len == 0 {
		request := task.requests.pop()
		pending := task.client.api.start(task.client.native.id(), task.runtime.id(), request) or {
			task.drop()
			if err is HttpError { return redact_error(&err) }
			return err
		}
		task.pending << pending
	}
	mut values := task.pending[0].api.poll(task.pending[0].native.id()) or {
		task.drop()
		if err is HttpError { return redact_error(&err) }
		return err
	}
	// This owned batch also needs cleanup when the adapter returns Pending or
	// violates the zero-or-one response contract. Do not depend on inferred
	// cleanup of an array returned through a result/function-pointer call.
	defer { drop_native_responses(mut values) }
	if values.len == 0 { return SendPoll{ state: .pending } }
	if values.len != 1 {
		task.drop()
		return error('native HTTP response adapter returned more than one response')
	}
	mut native := values.pop()
	defer { native.drop() }
	if native.readers.len != 1 {
		task.drop()
		return error('native HTTP response has no owned body reader')
	}
	reader := native.readers.pop()
	response := Response{ status: native.status, version: native.version.clone(), headers: clone_headers(&native.headers), body: reader_body(reader) }
	// This is the source defer/abort guard: it runs after successful completion,
	// after join/transport errors, and when an unfinished SendTask is abandoned.
	task.drop()
	return SendPoll{ state: .ready, responses: [response] }
}

fn drop_native_responses(mut responses []NativeResponse) {
	for responses.len > 0 {
		mut response := responses.pop()
		response.drop()
	}
	unsafe { responses.free() }
}

// HeaderMap preserves repeated values and arbitrary HeaderValue bytes.
pub struct Header implements IClone {
pub:
	name  string
	value []u8
}

pub fn clone_headers(headers &[]Header) []Header {
	mut result := []Header{cap: headers.len}
	for i in 0 .. headers.len {
		result << Header{ name: headers[i].name.clone(), value: headers[i].value.clone() }
	}
	return result
}
