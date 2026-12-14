// SPDX-License-Identifier: GPL-3.0-or-later
module llamacppclient

import json2
import net.urllib
import modules.llm.providers.openaiclient

// Async HTTP services are supplied by the native executor. Response bodies and
// pending futures are owned resources; streams retain them after the call.
pub interface ResponseBody {
mut:
	read_to_string() !string
	next_line() !openaiclient.Line
	drop()
}
pub struct HttpResponse {
pub:
	status u16
	status_display string
pub mut:
	bodies []ResponseBody
}
pub interface ResponseFuture {
mut:
	wait() !HttpResponse
	drop()
}
pub interface HttpClient {
mut:
	build_request(request openaiclient.HttpRequest) !openaiclient.HttpRequest
	start_send(request openaiclient.HttpRequest) ResponseFuture
}
pub interface EventDecoder {
mut:
	decode_event(raw &string) !openaiclient.ResponseStreamEvent
}
fn headers(accept string, api_key ?string, extra &[]openaiclient.Header) []openaiclient.Header {
	mut result := [openaiclient.header('Accept', accept.clone())]
	if key := api_key { result << openaiclient.header('Authorization', 'Bearer ${key}') }
	for header in extra { result << header.clone() }
	return result
}
fn send(mut client HttpClient, request openaiclient.HttpRequest) !HttpResponse {
	built := client.build_request(request)!
	mut pending := client.start_send(built)
	defer { drop_owned(pending) }
	return pending.wait()!
}
fn read_success(mut response HttpResponse) !string {
	if response.bodies.len != 1 { return error('HTTP adapter must provide exactly one response body') }
	body := response.bodies[0].read_to_string()!
	if response.status < 200 || response.status >= 300 { return error('Failed to connect to llama.cpp API: ${response.status_display} ${body}') }
	return body
}
pub fn get_models(mut client HttpClient, api_url &string, api_key ?string, extra_headers &[]openaiclient.Header) ![]ModelEntry {
	mut response := send(mut client, openaiclient.HttpRequest{ method: 'GET', uri: '${*api_url}/v1/models', headers: headers('application/json', api_key, extra_headers) })!
	body := read_success(mut response)!
	parsed := json2.decode[ListModelsResponse](body, strict: true) or { return error('Unable to parse llama.cpp models response: ${err.msg()}') }
	return parsed.data
}
pub fn props_uri(api_url &string, model ?string) !string {
	if id := model {
		mut uri := urllib.parse('${*api_url}/props') or { return error('invalid llama.cpp API URL: ${err.msg()}') }
		if uri.scheme.len == 0 || uri.host.len == 0 { return error('invalid llama.cpp API URL') }
		uri.raw_query = 'model=' + urllib.query_escape(id)
		return uri.str()
	}
	return '${*api_url}/props'
}
pub fn get_props(mut client HttpClient, api_url &string, api_key ?string, model ?string, extra_headers &[]openaiclient.Header) !Props {
	mut response := send(mut client, openaiclient.HttpRequest{ method: 'GET', uri: props_uri(api_url, model)!, headers: headers('application/json', api_key, extra_headers) })!
	body := read_success(mut response)!
	return json2.decode[Props](body, strict: true) or { return error('Unable to parse llama.cpp props response: ${err.msg()}') }
}
pub struct CompletionStream implements Owned {
mut:
	bodies []ResponseBody
}
pub fn stream_chat_completion(mut client HttpClient, api_url &string, api_key ?string, request ChatCompletionRequest, extra_headers &[]openaiclient.Header) !CompletionStream {
	mut request_headers := []openaiclient.Header{}
	request_headers << openaiclient.header('Content-Type', 'application/json')
	if key := api_key { request_headers << openaiclient.header('Authorization', 'Bearer ${key}') }
	for header in extra_headers { request_headers << header.clone() }
	mut response := send(mut client, openaiclient.HttpRequest{ uri: '${*api_url}/v1/chat/completions', headers: request_headers, body: request.encode_json()! })!
	if response.bodies.len != 1 { return error('HTTP adapter must provide exactly one response body') }
	if response.status < 200 || response.status >= 300 { _ = read_success(mut response)! }
	return CompletionStream{ bodies: [response.bodies.pop()] }
}
pub struct CompletionPoll {
pub:
	eof bool
	event openaiclient.ResponseStreamEvent
}
struct ErrorEnvelope { error openaiclient.ResponseStreamError }
pub fn (mut stream CompletionStream) next(mut decoder EventDecoder) !CompletionPoll {
	for {
		line := stream.bodies[0].next_line()!
		if line.eof { return CompletionPoll{ eof: true } }
		if !line.text.starts_with('data: ') { continue }
		payload := line.text[6..]
		if payload == '[DONE]' { continue }
		root := json2.decode[map[string]json2.Any](payload.clone(), strict: true)!
		if 'error' in root {
			problem := json2.decode[ErrorEnvelope](payload, strict: true)!
			return error(problem.error.message.clone())
		}
		return CompletionPoll{ event: decoder.decode_event(&payload)! }
	}
	return CompletionPoll{ eof: true }
}
pub struct ModelEventStream implements Owned {
mut:
	bodies []ResponseBody
}
pub struct ModelEventPoll {
pub:
	eof bool
	event ModelEvent
}
pub fn stream_model_events(mut client HttpClient, api_url &string, api_key ?string, extra_headers &[]openaiclient.Header) !ModelEventStream {
	mut response := send(mut client, openaiclient.HttpRequest{ method: 'GET', uri: '${*api_url}/models/sse', headers: headers('text/event-stream', api_key, extra_headers) })!
	if response.bodies.len != 1 { return error('HTTP adapter must provide exactly one response body') }
	if response.status < 200 || response.status >= 300 {
		body := response.bodies[0].read_to_string()!
		return error('Failed to open llama.cpp model event stream: ${response.status_display} ${body}')
	}
	return ModelEventStream{ bodies: [response.bodies.pop()] }
}
pub fn (mut stream ModelEventStream) next() !ModelEventPoll {
	for {
		line := stream.bodies[0].next_line() or { continue }
		if line.eof { return ModelEventPoll{ eof: true } }
		if !line.text.starts_with('data:') { continue }
		payload := line.text[5..].trim_left('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
		return ModelEventPoll{ event: json2.decode[ModelEvent](payload, strict: true)! }
	}
	return ModelEventPoll{ eof: true }
}
