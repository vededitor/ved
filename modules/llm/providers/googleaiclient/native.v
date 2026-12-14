// SPDX-License-Identifier: GPL-3.0-or-later
module googleaiclient

import modules.llm.providers.openaiclient as wire
import sync.arc
import sync.stdatomic

pub type HttpRequest = wire.HttpRequest
pub type Line = wire.Line
pub type ResponseBody = wire.ResponseBody

pub interface NativeUrl {
mut:
	append_query_pair(name &string, value &string)
	to_string() string
	host() Text
	drop()
}

pub interface Urls {
mut:
	parse(value &string) !NativeUrl
}

pub interface ResponseFuture {
mut:
	wait() !HttpResponse
	drop()
}

pub interface HttpClient {
mut:
	build_request(request HttpRequest) !HttpRequest
	start_send(request HttpRequest) ResponseFuture
	drop()
}

pub struct HttpResponse implements Drop {
pub:
	status u16
pub mut:
	headers []wire.Header
mut:
	bodies   []ResponseBody
	released bool
}

pub fn http_response(status u16, headers []wire.Header, body ResponseBody) HttpResponse {
	return HttpResponse{ status: status, headers: headers, bodies: [body] }
}

@[markused]
pub fn (mut response HttpResponse) drop() {
	if response.released { return }
	response.released = true
	for response.bodies.len > 0 { drop_owned(response.bodies.pop()) }
	for response.headers.len > 0 { drop_owned(response.headers.pop()) }
	unsafe { response.bodies.free(); response.headers.free() }
}

fn (mut response HttpResponse) read_to_string() !string {
	if response.bodies.len != 1 { return error('response body has been consumed') }
	return response.bodies[0].read_to_string()!
}

struct ClientCell implements Drop {
mut:
	busy   u64
	native []HttpClient
}

@[markused]
fn (mut cell ClientCell) drop() {
	for cell.native.len > 0 { drop_owned(cell.native.pop()) }
	unsafe { cell.native.free() }
}

@[noinit]
pub struct ClientHandle implements IClone, Drop {
mut:
	cell arc.Arc[ClientCell]
}

@[noinit]
pub struct ClientWeak implements Drop {
mut:
	cell arc.Weak[ClientCell]
}

pub fn client(native HttpClient) ClientHandle {
	return ClientHandle{ cell: arc.new(ClientCell{ native: [native] }) }
}

pub fn (client &ClientHandle) clone() ClientHandle { return ClientHandle{ cell: client.cell.clone() } }

pub fn (client &ClientHandle) downgrade() ClientWeak { return ClientWeak{ cell: client.cell.downgrade() } }

pub fn (client &ClientHandle) strong_count() u64 { return client.cell.strong_count() }

pub fn (weak &ClientWeak) is_alive() bool {
	mut owner := weak.cell.upgrade() or { return false }
	defer { owner.drop() }
	return true
}

@[markused]
pub fn (mut client ClientHandle) drop() { client.cell.drop() }

@[markused]
pub fn (mut weak ClientWeak) drop() { weak.cell.drop() }

// Only the native call is exclusive: waiting on its owned future is outside the
// guard, so a shared HttpClient may have multiple asynchronous requests in flight.
struct ClientGuard implements Drop {
mut:
	cell     arc.Arc[ClientCell]
	released bool
}

fn (client &ClientHandle) lock() ClientGuard {
	cell := client.cell.get()
	unsafe {
		if !stdatomic.compare_and_swap_u64(&cell.busy, 0, 1) { panic('reentrant native HttpClient call') }
	}
	return ClientGuard{ cell: client.cell.clone() }
}

fn (guard &'a ClientGuard) get['a]() &'a ClientCell { return guard.cell.get() }

@[markused]
fn (mut guard ClientGuard) drop() {
	if guard.released { return }
	guard.released = true
	cell := guard.cell.get()
	unsafe { stdatomic.store_u64(&cell.busy, 0) }
	guard.cell.drop()
}

fn (client &ClientHandle) build_request(request HttpRequest) !HttpRequest {
	mut guard := client.lock()
	defer { guard.drop() }
	unsafe {
		mut cell := guard.get()
		return cell.native[0].build_request(request)!
	}
}

fn (client &ClientHandle) start_send(request HttpRequest) ResponseFuture {
	mut guard := client.lock()
	defer { guard.drop() }
	unsafe {
		mut cell := guard.get()
		return cell.native[0].start_send(request)
	}
}

fn success(status u16) bool { return status >= 200 && status < 300 }

fn rust_trim(text &string) string {
	return text.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}
