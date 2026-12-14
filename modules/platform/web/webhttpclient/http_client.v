// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/gpui_web/src/http_client.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module webhttpclient

import sync.arc

pub const response_body_channel_capacity = 8

fn release_nothing(_ u64) {}

pub struct Resource implements Drop {
pub:
	id u64
	release fn (u64) = release_nothing
mut:
	dropped bool
}
pub fn (mut resource Resource) drop() {
	if resource.dropped { return }
	resource.dropped = true
	resource.release(resource.id)
}

/// Controls whether browser Fetch requests include credentials.
pub enum FetchCredentials {
	// Never send credentials in the request or include credentials in the response.
	omit
	// Only send and include credentials for same-origin requests. This is the default.
	same_origin
	// Always include credentials, even for cross-origin requests.
	include
}

pub struct FetchHttpClient {
	executor arc.Arc[Resource]
	reported_user_agent string
	has_user_agent bool
	credentials FetchCredentials = .same_origin
}

/// Creates a browser Fetch client using the web platform's foreground executor.
pub fn new(executor arc.Arc[Resource]) FetchHttpClient { return FetchHttpClient{executor: executor} }

/// Creates a browser Fetch client with the given reported user agent.
pub fn with_user_agent(executor arc.Arc[Resource], user_agent &string) !FetchHttpClient {
	for byte in user_agent.bytes() {
		if (byte < 32 && byte != 9) || byte == 127 { return error('invalid header value') }
	}
	return FetchHttpClient{executor: executor, reported_user_agent: user_agent.clone(), has_user_agent: true}
}

pub fn (client FetchHttpClient) with_credentials(credentials FetchCredentials) FetchHttpClient {
	return FetchHttpClient{executor: client.executor.clone(), reported_user_agent: client.reported_user_agent.clone(), has_user_agent: client.has_user_agent, credentials: credentials}
}

pub fn (client &FetchHttpClient) user_agent() ?string {
	if client.has_user_agent { return client.reported_user_agent.clone() }
	return none
}
pub fn (_ &FetchHttpClient) proxy() ?string { return none }

pub struct Header implements IClone {
pub:
	name string
	value string
}

pub enum RedirectKind { no_follow follow_limit follow_all }
pub struct RedirectPolicy {
pub:
	kind RedirectKind
	limit u32
}

pub struct RequestParts implements IClone {
pub:
	method string
	uri string
	headers []Header
	redirect ?RedirectPolicy
}

pub struct OptionalBytes {
pub:
	present bool
	bytes []u8
}

pub struct AsyncBody {
pub:
	bytes []u8
	has_reader bool
	reader arc.Arc[Resource] = arc.new(Resource{})
}

pub struct Request {
pub:
	parts RequestParts
	body AsyncBody
}

pub struct SendTask {
	executor arc.Arc[Resource]
	parts RequestParts
	body AsyncBody
	credentials FetchCredentials
}

pub fn (client &FetchHttpClient) send(request Request) SendTask {
	return SendTask{executor: client.executor.clone(), parts: request.parts, body: request.body, credentials: client.credentials}
}

pub fn (task SendTask) run(mut host Host) !Response {
	body := read_body_to_bytes(task.body, mut host)!
	fetch_task := FetchTask{parts: task.parts, bytes: body, credentials: task.credentials}
	return host.foreground_fetch(task.executor.get(), fetch_task)
}

pub struct FetchTask {
	parts RequestParts
	bytes OptionalBytes
	credentials FetchCredentials
}

pub enum BrowserRedirect { default_policy manual follow }

pub struct FetchInit {
pub:
	method string
	credentials FetchCredentials
	redirect BrowserRedirect
	body OptionalBytes
}

pub struct HeaderEntry {
pub:
	is_array bool = true
	has_name bool
	has_value bool
	name string
	value string
	description string
}

pub struct BrowserResponse {
pub:
	is_response bool = true
	status u16
	headers []HeaderEntry
	has_reader bool
	reader arc.Arc[Resource] = arc.new(Resource{})
	reader_is_default bool = true
	description string
}

pub struct Response {
pub:
	status u16
	headers []Header
mut:
	body ?ReadableStreamBody
}

pub fn (task FetchTask) run(mut host Host) !Response { return fetch(task.parts, task.bytes, task.credentials, mut host) }

pub fn global_fetch(request &Resource, mut host Host) !arc.Arc[Resource] { return host.global_fetch(request) }

pub fn fetch(parts RequestParts, body_bytes OptionalBytes, credentials FetchCredentials, mut host Host) !Response {
	mut redirect := BrowserRedirect.default_policy
	if policy := parts.redirect {
		redirect = match policy.kind { .no_follow { .manual } .follow_limit, .follow_all { .follow } }
	}
	init := FetchInit{method: parts.method.clone(), credentials: credentials, redirect: redirect, body: body_bytes}
	request := host.create_request(&parts.uri, &init) or { return error('failed to create fetch Request: ${err}') }
	for header in parts.headers {
		for byte in header.value.bytes() {
			if (byte < 32 && byte != 9) || byte >= 127 { return error('non-ASCII header value for ${header.name}') }
		}
		host.set_header(request.get(), &header.name, &header.value) or { return error('failed to set header ${header.name}: ${err}') }
	}
	promise := global_fetch(request.get(), mut host) or { return error('fetch threw an error: ${err}') }
	response := host.await_response(promise.get()) or { return error('fetch failed: ${err}') }
	if !response.is_response { return error('fetch result is not a Response: ${response.description}') }
	// `Headers` is a JS iterable yielding `[name, value]` pairs.
	// `js_sys::Array::from` calls `Array.from()` which accepts any iterable.
	mut headers := []Header{}
	for index, pair in response.headers {
		if !pair.is_array {
			message := 'skipping non-array header entry at index ${index}: ${pair.description}'
			host.log_warning(&message)
			continue
		}
		if pair.has_name && pair.has_value {
			if !valid_header_name(&pair.name) || !valid_header_value(&pair.value) { return error('invalid response header') }
			headers << Header{name: pair.name.clone(), value: pair.value.clone()}
			continue
		}
		message := 'skipping response header at index ${index}: name=${pair.name}, value=${pair.value}'
		host.log_warning(&message)
	}
	if response.status < 100 || response.status > 999 { return error('invalid status code') }
	if response.has_reader {
		if !response.reader_is_default { return error('response body reader has an unexpected type: ${response.description}') }
		body := new_readable_stream_body(response.reader.clone(), mut host)
		return Response{status: response.status, headers: headers, body: body}
	}
	return Response{status: response.status, headers: headers}
}

// Request bodies are buffered into memory because streaming uploads require
// half-duplex Fetch support that browsers largely don't ship yet.
pub fn read_body_to_bytes(body AsyncBody, mut host Host) !OptionalBytes {
	return buffered_body(&body, mut host)
}

fn buffered_body(body &AsyncBody, mut host Host) !OptionalBytes {
	mut bytes := body.bytes.clone()
	if body.has_reader {
		for {
			chunk := host.read_request_chunk(body.reader.get())!
			if chunk.present { bytes << chunk.bytes } else { break }
		}
	}
	if bytes.len == 0 { return OptionalBytes{} }
	return OptionalBytes{present: true, bytes: bytes}
}

struct CancellationGuard implements Drop {
	canceled arc.Atomic[bool]
mut:
	dropped bool
}
fn (mut guard CancellationGuard) drop() {
	if guard.dropped { return }
	guard.dropped = true
	guard.canceled.store(true)
	guard.canceled.drop()
}

pub struct ReadableStreamBody implements Drop {
	channel arc.Arc[Resource]
	// Dropping this sender resolves the pump's cancellation future, which
	// cancels the browser-side `ReadableStream`.
	cancellation CancellationGuard
mut:
	buffered []u8
	offset int
	ended bool
	dropped bool
}

pub fn (mut body ReadableStreamBody) drop() {
	if body.dropped { return }
	body.dropped = true
	body.cancellation.drop()
	body.channel.drop()
	drop_owned(body.buffered)
}

pub struct Pump {
	reader arc.Arc[Resource]
	channel arc.Arc[Resource]
	canceled arc.Atomic[bool]
mut:
	pending ?Chunk
	finished bool
}

pub fn new_readable_stream_body(reader arc.Arc[Resource], mut host Host) ReadableStreamBody {
	// The pump runs on the browser main thread while a worker may read the
	// body. futures::mpsc's internal mutex can park the main thread.
	channel := host.new_body_channel(response_body_channel_capacity)
	canceled := arc.new_atomic(false)
	host.spawn_pump(Pump{reader: reader, channel: channel.clone(), canceled: canceled.clone()})
	return ReadableStreamBody{channel: channel, cancellation: CancellationGuard{canceled: canceled}}
}

pub struct Chunk implements IClone {
pub:
	bytes []u8
	has_error bool
	error_message string
}

pub enum PollState { pending ready closed }
pub struct ChunkPoll {
pub:
	state PollState
	chunk Chunk
}

pub struct ReadPoll {
pub:
	state PollState
	result JsReadResult
	has_error bool
	error_message string
}

pub struct JsReadResult {
pub:
	done ?bool
	is_byte_array bool = true
	bytes []u8
	description string
}

pub struct ReadResult {
pub:
	pending bool
	count int
}

pub fn (mut body ReadableStreamBody) poll_read(mut output []u8, mut host Host) !ReadResult {
	if output.len == 0 || body.ended { return ReadResult{} }
	for body.offset == body.buffered.len {
		incoming := host.poll_chunk(body.channel.get())
		match incoming.state {
			.pending { return ReadResult{pending: true} }
			.closed { body.ended = true; return ReadResult{} }
			.ready {
				if incoming.chunk.has_error { return error(incoming.chunk.error_message.clone()) }
				body.buffered = incoming.chunk.bytes.clone()
				body.offset = 0
			}
		}
	}
	count := int_min(output.len, body.buffered.len - body.offset)
	for i in 0 .. count { output[i] = body.buffered[body.offset + i] }
	body.offset += count
	return ReadResult{count: count}
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

// One nonblocking poll of the original async pump. The native scheduler resumes
// it after readiness/backpressure changes. A pending send retains its whole chunk.
pub fn pump_response_body(mut pump Pump, mut host Host) bool {
	if pump.finished { return true }
	if pump.canceled.load() {
		cancel_reader(pump.reader.get(), mut host)
		finish_pump(mut pump, mut host)
		return true
	}
	if pending := pump.pending {
		match host.try_send_chunk(pump.channel.get(), &pending) {
			.pending { pump.pending = pending; return false }
			.closed {
				if pending.has_error {
					message := 'response body receiver was dropped after a stream error'
					host.log_debug(&message)
				} else { cancel_reader(pump.reader.get(), mut host) }
				finish_pump(mut pump, mut host); return true
			}
			.ready {
				if pending.has_error { finish_pump(mut pump, mut host); return true }
				pump.pending = none
				return false
			}
		}
	}
	read := host.read_response(pump.reader.get())
	if read.state == .pending { return false }
	if read.state == .closed { finish_pump(mut pump, mut host); return true }
	if read.has_error {
		pump.pending = Chunk{has_error: true, error_message: 'response stream failed: ${read.error_message}'}
		return false
	}
	chunk := response_chunk(read.result) or {
		pump.pending = Chunk{has_error: true, error_message: err.msg()}
		return false
	}
	if chunk.present { pump.pending = Chunk{bytes: chunk.bytes.clone()} } else { finish_pump(mut pump, mut host) }
	return pump.finished
}

fn finish_pump(mut pump Pump, mut host Host) {
	pump.finished = true
	host.close_body_sender(pump.channel.get())
}

pub fn response_chunk(result JsReadResult) !OptionalBytes {
	// `ReadableStreamReadResult` is a dictionary type, so there is no runtime
	// class to check against; `unchecked_into` is the only available cast.
	if done := result.done { if done { return OptionalBytes{} } }
	if !result.is_byte_array { return error('response stream yielded a non-byte chunk: ${result.description}') }
	return OptionalBytes{present: true, bytes: result.bytes.clone()}
}

pub fn cancel_reader(reader &Resource, mut host Host) {
	host.cancel_reader(reader) or {
		message := 'failed to cancel response body reader: ${err}'
		host.log_debug(&message)
	}
}

pub interface Host {
mut:
	foreground_fetch(executor &Resource, task FetchTask) !Response
	create_request(url &string, init &FetchInit) !arc.Arc[Resource]
	set_header(request &Resource, name &string, value &string) !
	global_fetch(request &Resource) !arc.Arc[Resource]
	await_response(promise &Resource) !BrowserResponse
	read_request_chunk(reader &Resource) !OptionalBytes
	new_body_channel(capacity int) arc.Arc[Resource]
	spawn_pump(pump Pump)
	poll_chunk(channel &Resource) ChunkPoll
	try_send_chunk(channel &Resource, chunk &Chunk) PollState
	read_response(reader &Resource) ReadPoll
	close_body_sender(channel &Resource)
	cancel_reader(reader &Resource) !
	log_debug(message &string)
	log_warning(message &string)
}

fn valid_header_name(value &string) bool {
	if value.len == 0 { return false }
	for byte in value.bytes() {
		if (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`)
			|| (byte >= `0` && byte <= `9`) || byte in [u8(`!`),`#`,`$`,`%`,`&`,`'`,`*`,`+`,`-`,`.`,`^`,`_`,`\x60`,`|`,`~`] { continue }
		return false
	}
	return true
}

fn valid_header_value(value &string) bool {
	for byte in value.bytes() { if (byte < 32 && byte != 9) || byte == 127 { return false } }
	return true
}

pub fn (mut response Response) take_body() ?ReadableStreamBody {
	if body := response.body { return body }
	return none
}
