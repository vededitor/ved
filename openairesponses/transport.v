// SPDX-License-Identifier: GPL-3.0-or-later
module openairesponses

pub enum Operation {
	compact
	count_tokens
	stream
}

enum RequestStage {
	created
	sending
	reading
	done
}

type RequestPayload = CompactRequest | CountTokensRequest | Request

pub struct ResponseTask['a] implements Owned, Drop {
	client        &'a HttpClient
	provider_name &'a string
	api_url       &'a string
	api_key       &'a string
	extra_headers &'a []Header
	operation     Operation
mut:
	stage        RequestStage
	payloads     []RequestPayload
	send_futures []Resource
	responses    []HttpResponse
	host_context StringCell
	is_streaming bool
}

pub struct ResponseOutcome implements Owned {
pub:
	operation Operation
	compacted CompactedResponse
	tokens    u64
pub mut:
	streams []ResponseStream
}

pub struct TaskPoll implements Owned {
pub:
	pending bool
	done    bool
	errors  []RequestError
pub mut:
	outputs []ResponseOutcome
}

pub fn compact_response['a](client &'a HttpClient, provider_name &'a string, api_url &'a string, api_key &'a string, request CompactRequest, extra_headers &'a []Header) ResponseTask['a] {
	return send_response_request(client, provider_name, api_url, api_key, .compact, RequestPayload(request), extra_headers)
}

/// Counts structured input, including images and tools, without generating output.
pub fn count_input_tokens['a](client &'a HttpClient, provider_name &'a string, api_url &'a string, api_key &'a string, request CountTokensRequest, extra_headers &'a []Header) ResponseTask['a] {
	return send_response_request(client, provider_name, api_url, api_key, .count_tokens, RequestPayload(request), extra_headers)
}

pub fn stream_response['a](client &'a HttpClient, provider_name &'a string, api_url &'a string, api_key &'a string, request Request, extra_headers &'a []Header) ResponseTask['a] {
	return send_response_request(client, provider_name, api_url, api_key, .stream, RequestPayload(request), extra_headers)
}

fn send_response_request['a](client &'a HttpClient, provider_name &'a string, api_url &'a string, api_key &'a string, operation Operation, request RequestPayload, extra_headers &'a []Header) ResponseTask['a] {
	return ResponseTask['a]{ client: client, provider_name: provider_name, api_url: api_url, api_key: api_key, extra_headers: extra_headers, operation: operation, payloads: [request] }
}

fn release_payloads(mut values []RequestPayload) { drop_owned(values) }

fn (mut task ResponseTask['a]) clear_captures['a]() {
	for task.payloads.len > 0 { drop_owned(task.payloads.pop()) }
	for task.send_futures.len > 0 {
		mut future := task.send_futures.pop()
		future.drop()
	}
	for task.responses.len > 0 { drop_owned(task.responses.pop()) }
}

// Lifetime-only cleanup may be reachable solely through generated scope exits.
@[markused]
fn (mut task ResponseTask['a]) drop['a]() {
	task.clear_captures()
	release_payloads(mut task.payloads)
	release_resources(mut task.send_futures)
	release_responses(mut task.responses)
	release_string(mut task.host_context)
}

fn (mut task ResponseTask['a]) fail['a](failure RequestError) TaskPoll {
	task.stage = .done
	task.clear_captures()
	return TaskPoll{ done: true, errors: [failure] }
}

fn (mut task ResponseTask['a]) complete['a](outcome ResponseOutcome) TaskPoll {
	task.stage = .done
	task.clear_captures()
	return TaskPoll{ done: true, outputs: [outcome] }
}

fn success(status int) bool { return status >= 200 && status < 300 }

fn (mut task ResponseTask['a]) start['a]() ! {
	payload := &task.payloads[0]
	body := match payload {
		Request { payload.to_json() }
		CompactRequest { payload.to_json() }
		CountTokensRequest { payload.to_json() }
	}
	if payload is Request { task.is_streaming = payload.stream }
	route := match task.operation {
		.compact { '/responses/compact' }
		.count_tokens { '/responses/input_tokens' }
		.stream { '/responses' }
	}
	mut headers := [Header{ name: 'Content-Type', value: 'application/json' },
		Header{ name: 'Authorization', value: 'Bearer ${task.api_key.trim(' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')}' }]
	for i in 0 .. task.extra_headers.len { headers << (*task.extra_headers)[i].clone() }
	request := HttpRequest{ method: 'POST', url: '${*task.api_url}${route}', headers: headers, body: body }
	uri := task.client.host.validate(&request)!
	task.host_context = StringCell{ text: uri.host or { task.api_url.clone() } }
	// Sending is performed separately so transport failures retain their
	// HttpSend classification and the URI host extracted by the builder.
	task.send_futures << task.client.host.start_send(&task.client.resource, request) or {
		return SendFailure{ message: StringCell{ text: err.msg().clone() }, causes: [err] }
	}
	task.stage = .sending
}

struct SendFailure implements Owned, Drop {
mut:
	message StringCell
	causes  []IError
}

fn (failure &SendFailure) msg() string { return failure.message.text.clone() }

fn (_ &SendFailure) code() int { return 0 }

// Keep recursive boxed error ownership behind a concrete destructor boundary.
// The inner error is released when the outer HttpSend error finally dies.
fn release_errors(mut values []IError) { drop_owned(values) }

@[markused]
fn (mut failure SendFailure) drop() {
	release_errors(mut failure.causes)
	release_string(mut failure.message)
}

pub fn (mut task ResponseTask['a]) poll['a]() TaskPoll {
	if task.stage == .done { return TaskPoll{ done: true } }
	if task.stage == .created {
		task.start() or {
			kind := if err is SendFailure {
				RequestErrorKind.http_send
			} else {
				RequestErrorKind.other
			}
			return task.fail(RequestError{
				kind:     kind
				provider: if kind == .http_send {
					task.provider_name.clone()
				} else {
					''
				}
				host:     if kind == .http_send { task.host_context.text.clone() } else { '' }
				message:  err.msg().clone()
				causes:   [err]
			})
		}
	}
	if task.stage == .sending {
		mut step := task.client.host.poll_send(&task.send_futures[0]) or {
			return task.fail(RequestError{ kind: .http_send, provider: task.provider_name.clone(), host: task.host_context.text.clone(), message: err.msg().clone(), causes: [err] })
		}
		if step.pending { return TaskPoll{ pending: true } }
		if step.responses.len != 1 {
			return task.fail(RequestError{ kind: .other, message: 'HTTP send adapter returned no response' })
		}
		task.responses << step.responses.pop()
		for task.send_futures.len > 0 {
			mut future := task.send_futures.pop()
			future.drop()
		}
		status := task.responses[0].status
		if success(status) && task.operation == .stream && task.is_streaming {
			mut response := task.responses.pop()
			defer { drop_owned(response) }
			if response.bodies.len != 1 {
				return task.fail(RequestError{ kind: .other, message: 'HTTP response adapter returned no body' })
			}
			stream := ResponseStream{ streaming: true, bodies: [response.bodies.pop()], provider_name: StringCell{ text: task.provider_name.clone() }, host: task.client.host }
			return task.complete(ResponseOutcome{ operation: .stream, streams: [stream] })
		}
		task.stage = .reading
	}
	if task.responses.len != 1 || task.responses[0].bodies.len != 1 {
		return task.fail(RequestError{ kind: .other, message: 'HTTP response adapter returned no body' })
	}
	step := task.client.host.poll_body(&task.responses[0].bodies[0]) or { return task.fail(RequestError{ kind: .other, message: err.msg().clone(), causes: [err] }) }
	if step.pending { return TaskPoll{ pending: true } }
	status := task.responses[0].status
	if !success(status) {
		return task.fail(RequestError{ kind: .http_response_error, provider: task.provider_name.clone(), status_code: task.responses[0].status, body: step.text, headers: task.responses[0].headers.clone() })
	}
	return task.decode_success(&step.text)
}

fn (mut task ResponseTask['a]) decode_success['a](body &string) TaskPoll {
	value := parse_json(body) or { return task.invalid_success(body, err) }
	match task.operation {
		.compact {
			response := decode_compacted_response(&value) or { return task.invalid_success(body, err) }
			return task.complete(ResponseOutcome{ operation: .compact, compacted: response })
		}
		.count_tokens {
			fields := value.object() or { return task.invalid_success(body, err) }
			tokens := required_number(&fields, 'input_tokens') or { return task.invalid_success(body, err) }
			return task.complete(ResponseOutcome{ operation: .count_tokens, tokens: tokens })
		}
		.stream {
			summary := decode_response_summary(&value) or { return task.invalid_success(body, err) }
			mut events := synthesize_events(summary)
			events.reverse_in_place()
			stream := ResponseStream{ events: events, host: task.client.host }
			return task.complete(ResponseOutcome{ operation: .stream, streams: [stream] })
		}
	}
}

fn (mut task ResponseTask['a]) invalid_success['a](body &string, failure IError) TaskPoll {
	message := failure.msg().clone()
	if task.operation == .stream {
		log := 'Failed to parse OpenAI non-streaming response: `${message}`\nResponse: `${*body}`'
		task.client.host.log_error(&log)
	}
	return task.fail(RequestError{ kind: .other, message: message, causes: [failure] })
}

pub struct ResponseStream implements Owned, Drop {
	streaming bool
	host      Host
mut:
	bodies        []Resource
	provider_name StringCell
	events        []StreamEvent
	done          bool
}

pub struct StreamPoll implements Owned {
pub:
	pending bool
	end     bool
	errors  []RequestError
pub mut:
	events []StreamEvent
}

pub fn (mut stream ResponseStream) next() StreamPoll {
	if stream.done { return StreamPoll{ end: true } }
	if !stream.streaming {
		if stream.events.len == 0 {
			stream.done = true
			return StreamPoll{ end: true }
		}
		return StreamPoll{ events: [stream.events.pop()] }
	}
	for {
		line := stream.host.poll_line(&stream.bodies[0]) or { return StreamPoll{ errors: [RequestError{ kind: .read_response, provider: stream.provider_name.text.clone(), message: err.msg().clone(), causes: [err] }] } }
		if line.pending { return StreamPoll{ pending: true } }
		if line.end {
			stream.done = true
			return StreamPoll{ end: true }
		}
		start := if line.text.starts_with('data: ') {
			6
		} else if line.text.starts_with('data:') {
			5
		} else {
			continue
		}
		text := line.text[start..].clone()
		if text == '[DONE]' || text.len == 0 { continue }
		event := decode_stream_event(&text) or {
			message := err.msg().clone()
			log := 'Failed to parse OpenAI responses stream event: `${message}`\nResponse: `${text}`'
			stream.host.log_error(&log)
			return StreamPoll{ errors: [RequestError{ kind: .deserialize_response, provider: stream.provider_name.text.clone(), message: message, causes: [err] }] }
		}
		return StreamPoll{ events: [event] }
	}
	return StreamPoll{ end: true }
}

fn (mut stream ResponseStream) drop() {
	for stream.bodies.len > 0 {
		mut body := stream.bodies.pop()
		body.drop()
	}
	release_resources(mut stream.bodies)
	release_events(mut stream.events)
	release_string(mut stream.provider_name)
}
