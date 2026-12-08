module cratesiorealclient

import sync
import sync.arc
import time

pub enum Method { get patch put delete post }
pub fn (method Method) str() string { return match method { .get { 'GET' } .patch { 'PATCH' } .put { 'PUT' } .delete { 'DELETE' } .post { 'POST' } } }

pub struct HttpRequest implements IClone {
pub:
	method Method
	url Url
	headers map[string]string
	body []u8
}

pub struct HttpResponse implements IClone {
pub:
	status int
	body []u8
	read_error ?string
}

// Typed transport/timer boundary for the missing asynchronous HTTP runtime.
// A host waits for the supplied monotonic deadline and owns requests it sends.
// Returning a response means the awaited send has completed; read_error models
// an independently failing async response body, including deletion responses
// that the Rust code deliberately never reads.
pub interface Transport {
	now() i64
	wait_until(deadline i64) !
	trace(message &string)
	send(request HttpRequest) !HttpResponse
}

pub struct MissingTransport {}
pub fn (_ &MissingTransport) now() i64 { return time.sys_mono_now() }
pub fn (_ &MissingTransport) wait_until(_ i64) ! { return error('crates.io timer/HTTP adapter is not connected') }
pub fn (_ &MissingTransport) trace(_ &string) {}
pub fn (_ &MissingTransport) send(_ HttpRequest) !HttpResponse { return error('crates.io HTTP adapter is not connected') }

pub struct SharedTransport implements Drop {
pub mut:
	transport Transport = MissingTransport{}
}

pub fn shared_transport(transport Transport) arc.Arc[SharedTransport] { return arc.new(SharedTransport{transport: transport}) }
pub fn (mut shared SharedTransport) drop() { shared.transport = MissingTransport{} }

struct ThrottleState implements Drop {
mut:
	lock &sync.Mutex = sync.new_mutex()
	next_request_at ?i64
}

fn (mut state ThrottleState) drop() { state.lock.destroy(); unsafe { free(state.lock) } }

/// Reserving the send time before waiting makes concurrent requests queue up
/// behind each other instead of all waking at the same instant.
pub struct RequestThrottle implements IClone { state arc.Arc[ThrottleState] }

pub fn new_throttle() RequestThrottle { return RequestThrottle{arc.new(ThrottleState{})} }

pub fn (throttle &RequestThrottle) reserve(now i64) i64 {
	mut state := unsafe { &ThrottleState(throttle.state.get()) }
	state.lock.lock()
	defer { state.lock.unlock() }
	next := state.next_request_at or { now }
	send_at := if next > now { next } else { now }
	state.next_request_at = send_at + min_request_interval
	return send_at
}

/// The request rate limit is enforced per client, so share a single client.
pub struct RealCratesIoClient implements Owned {
	http_client arc.Arc[SharedTransport]
	api_token ApiToken
	throttle RequestThrottle
}

pub fn new(http_client arc.Arc[SharedTransport], token ApiToken) RealCratesIoClient {
	return RealCratesIoClient{http_client: http_client, api_token: token, throttle: new_throttle()}
}

pub fn (client &RealCratesIoClient) transport_weak() arc.Weak[SharedTransport] { return client.http_client.downgrade() }
