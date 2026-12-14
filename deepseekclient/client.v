// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekclient

import encoding.utf8
import sync.arc

pub struct Header implements IClone { pub: name string value string }
pub struct HttpRequest implements Owned {
pub:
	method string
	url string
	headers []Header
	body string
}

@[noinit]
pub struct NativeLease implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct LineRead { pub: end bool line string }
pub struct Body implements Owned {
pub:
	owner arc.Arc[NativeLease]
	read_line fn (&NativeLease) !LineRead = missing_line
	read_all fn (&NativeLease) ![]u8 = missing_body
}
pub struct HttpResponse implements Owned {
pub:
	status u16
	status_text string
mut:
	bodies []Body
}
pub fn response(status u16, status_text string, body Body) HttpResponse {
	return HttpResponse{status: status, status_text: status_text, bodies: [body]}
}
pub struct HttpClient {
pub:
	owner arc.Arc[NativeLease]
	build fn (&NativeLease, HttpRequest) !HttpRequest = missing_build
	send fn (&NativeLease, HttpRequest) !HttpResponse = missing_send
}

pub struct StreamItem {
pub:
	end bool
	event ?StreamResponse
}
pub struct EventStream implements Owned {
mut:
	body Body
}

// The boxed stream in Rust owns the response body and does not retain borrowed
// HTTP client, API URL, key, or headers. The same rule holds for this V owner.
// The host read callback supplies one line; a read or decode error is returned
// to the caller without silently ending the stream.
pub fn (mut stream EventStream) next() !StreamItem {
	for {
		read := stream.body.read_line(stream.body.owner.get())!
		if read.end { return StreamItem{end: true} }
		mut end := read.line.len
		if end > 0 && read.line[end - 1] == u8(10) {
			end--
			if end > 0 && read.line[end - 1] == u8(13) { end-- }
		}
		line := read.line[..end]
		if !line.starts_with('data: ') { continue }
		payload := line[6..]
		if payload == '[DONE]' { continue }
		return StreamItem{event: decode_stream_response(&payload)!}
	}
}

fn rust_whitespace(ch rune) bool {
	return (ch >= 9 && ch <= 13) || ch in [rune(32), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (ch >= 0x2000 && ch <= 0x200a)
}

fn trimmed_key(value &string) string {
	chars := value.runes()
	mut first := 0
	mut last := chars.len
	for first < last && rust_whitespace(chars[first]) { first++ }
	for last > first && rust_whitespace(chars[last - 1]) { last-- }
	return chars[first..last].string()
}

pub fn stream_completion(client &HttpClient, api_url &string, api_key &string, request Request, extra_headers &[]Header) !EventStream {
	mut headers := [
		Header{name: 'Content-Type', value: 'application/json'},
		Header{name: 'Authorization', value: 'Bearer ${trimmed_key(api_key)}'},
	]
	for header in extra_headers { headers << header.clone() }
	built := client.build(client.owner.get(), HttpRequest{method: 'POST', url: '${*api_url}/chat/completions', headers: headers, body: request.to_json()})!
	mut received := client.send(client.owner.get(), built)!
	if received.bodies.len != 1 { return error('HTTP response must own one body') }
	if received.status >= 200 && received.status <= 299 {
		return EventStream{body: received.bodies.pop()}
	}
	body := &received.bodies[0]
	bytes := body.read_all(body.owner.get())!
	message := bytes.bytestr()
	if !utf8.validate_str(message) { return error('stream did not contain valid UTF-8') }
	status := if received.status_text.len > 0 { received.status_text.clone() } else { received.status.str() }
	return error('Failed to connect to DeepSeek API: ${status} ${message}')
}

fn missing_line(_ &NativeLease) !LineRead { return error('async line reader adapter is not installed') }
fn missing_body(_ &NativeLease) ![]u8 { return error('async body reader adapter is not installed') }
fn missing_build(_ &NativeLease, _ HttpRequest) !HttpRequest { return error('HTTP request builder adapter is not installed') }
fn missing_send(_ &NativeLease, _ HttpRequest) !HttpResponse { return error('HTTP transport adapter is not installed') }

// The transport transfers a handle to the client or response body. Its
// release callback runs when the last owner drops the handle.
pub fn native_lease(id u64, release fn (u64)) arc.Arc[NativeLease] {
	return arc.new(NativeLease{ id: id, release: release })
}
