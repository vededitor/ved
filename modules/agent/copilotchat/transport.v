// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

import modules.llm.chatcompletion
import encoding.utf8
import sync.arc

fn body_text(body &Resource, host &Host) !string {
	bytes := host.read_body(body)!
	text := bytes.bytestr()
	if !utf8.validate_str(text) { return error('HTTP body is not valid UTF-8') }
	return text
}

fn success(status int) bool { return status >= 200 && status < 300 }

fn graphql_endpoint(text &string) !string {
	raw := chatcompletion.parse_json(text)!
	fields := raw.object()!
	data := field(&fields, 'data') or { return error('GraphQL response contained no data field') }
	if data.is_null() { return error('GraphQL response contained no data field') }
	df := data.object()!
	viewer := required(&df, 'viewer')!
	vf := viewer.object()!
	endpoints := required(&vf, 'copilotEndpoints')!
	ef := endpoints.object()!
	return text_field(&ef, 'api')!
}

pub fn discover_api_endpoint(token &string, configuration &Configuration, client &arc.Arc[copilotchat.Resource], host &Host) !string {
	request := HttpRequest{
		method:  'POST'
		url:     configuration.graphql_url()
		headers: {
			'Authorization': 'Bearer ${*token}'
			'Content-Type':  'application/json'
		}
		body:    '{"query":"query { viewer { copilotEndpoints { api } } }"}'
	}
	response := host.send(client.get(), request)!
	defer { drop_owned(response) }
	if !success(response.status) {
		return error('GraphQL endpoint discovery failed: ${response.status}')
	}
	text := body_text(&response.body, host)!
	return graphql_endpoint(&text) or {
		if err.msg() == 'GraphQL response contained no data field' { return err }
		return error('Failed to parse GraphQL response for Copilot endpoint discovery: ${err.msg()}')
	}
}

pub fn copilot_request_headers(token &string, initiated ?bool, location ?ChatLocation, host &Host) map[string]string {
	mut headers := {
		'Authorization':        'Bearer ${*token}'
		'Content-Type':         'application/json'
		'Editor-Version':       'Zed/${host.editor_version()}'
		'X-GitHub-Api-Version': copilot_api_version
	}
	if user := initiated { headers['X-Initiator'] = if user { 'user' } else { 'agent' } }
	if place := location {
		intent := place.to_intent_string()
		headers['X-Interaction-Type'] = intent.clone()
		headers['OpenAI-Intent'] = intent
	}
	return headers
}

pub fn request_models(url string, token string, client arc.Arc[copilotchat.Resource], host &Host) ![]Model {
	defer { drop_owned(client) }
	request := HttpRequest{ method: 'GET', url: url, headers: copilot_request_headers(&token, none, none, host) }
	response := host.send(client.get(), request)!
	defer { drop_owned(response) }
	if !success(response.status) { return error('Failed to request models: ${response.status}') }
	text := body_text(&response.body, host)!
	value := chatcompletion.parse_json(&text)!
	fields := value.object()!
	data := required(&fields, 'data')!
	return deserialize_models_skip_errors(&data, host)!
}

pub fn get_models(url string, token string, client arc.Arc[copilotchat.Resource], host &Host) ![]Model {
	return chat_models(request_models(url, token, client, host)!)
}

pub struct ResponseStep implements Owned {
pub:
	end    bool
	events []ResponseEvent
}

pub struct CompletionStream implements Owned {
	response HttpResponse
	host     Host
mut:
	streaming bool
	done      bool
	one       []ResponseEvent
}

pub fn (mut stream CompletionStream) next() !ResponseStep {
	if stream.done { return ResponseStep{ end: true } }
	if !stream.streaming {
		stream.done = true
		return ResponseStep{ events: [stream.one.pop()] }
	}
	for {
		line := stream.host.read_line(&stream.response.body)!
		if line.end {
			stream.done = true
			return ResponseStep{ end: true }
		}
		if !line.text.starts_with('data: ') { continue }
		text := line.text[6..].clone()
		if text.starts_with('[DONE]') { continue }
		response := deserialize_response(&text)!
		if response.choices.len == 0 { continue }
		return ResponseStep{ events: [response] }
	}
	return ResponseStep{ end: true }
}

pub fn stream_chat_completion(client arc.Arc[copilotchat.Resource], token string, url string, request Request, initiated bool, location ChatLocation, host &Host) !CompletionStream {
	defer {
		drop_owned(client)
		drop_owned(request)
	}
	mut vision := false
	for message in request.messages {
		if message.role != .system && message.content.multipart {
			for part in message.content.parts {
				if part.kind == .image {
					vision = true
					break
				}
			}
		}
		if vision { break }
	}
	mut headers := copilot_request_headers(&token, initiated, location, host)
	if vision { headers['Copilot-Vision-Request'] = 'true' }
	outgoing := HttpRequest{ method: 'POST', url: url, headers: headers, body: request.to_json() }
	response := host.send(client.get(), outgoing)!
	if !success(response.status) {
		defer { drop_owned(response) }
		text := body_text(&response.body, host)!
		return error('Failed to connect to API: ${response.status} ${text}')
	}
	mut one := []ResponseEvent{}
	if !request.stream {
		text := body_text(&response.body, host)!
		one << deserialize_response(&text)!
	}
	return CompletionStream{ response: response, host: *host, streaming: request.stream, one: one }
}

pub enum MessageErrorKind {
	read_response
	deserialize_response
}

pub struct MessageStep implements Owned {
pub:
	end    bool
	events []ExternalEvent
	errors []MessageStreamError
}

pub struct MessageStreamError implements IClone {
pub:
	kind    MessageErrorKind
	message string
}

pub struct MessagesStream implements Owned {
	response HttpResponse
	host     Host
mut:
	done bool
}

pub fn (mut stream MessagesStream) next() MessageStep {
	if stream.done { return MessageStep{ end: true } }
	for {
		line := stream.host.read_line(&stream.response.body) or { return MessageStep{ errors: [MessageStreamError{ kind: .read_response, message: err.msg() }] } }
		if line.end {
			stream.done = true
			return MessageStep{ end: true }
		}
		start := if line.text.starts_with('data: ') {
			6
		} else if line.text.starts_with('data:') {
			5
		} else {
			continue
		}
		text := line.text[start..].clone()
		if text.starts_with('[DONE]') || text.len == 0 { continue }
		event := stream.host.decode_anthropic(&text) or {
			message := err.msg()
			log := 'Failed to parse Copilot messages stream event: `${message}`\nResponse: `${text}`'
			stream.host.log(.error, &log)
			return MessageStep{ errors: [MessageStreamError{ kind: .deserialize_response, message: message }] }
		}
		return MessageStep{ events: [event] }
	}
	return MessageStep{ end: true }
}

pub fn stream_messages(client arc.Arc[copilotchat.Resource], token string, url string, body string, initiated bool, location ChatLocation, beta ?string, host &Host) !MessagesStream {
	defer { drop_owned(client) }
	mut headers := copilot_request_headers(&token, initiated, location, host)
	if value := beta { headers['anthropic-beta'] = value.clone() }
	response := host.send(client.get(), HttpRequest{ method: 'POST', url: url, headers: headers, body: body })!
	if !success(response.status) {
		defer { drop_owned(response) }
		text := body_text(&response.body, host)!
		return error('Failed to connect to API: ${response.status} ${text}')
	}
	return MessagesStream{ response: response, host: *host }
}
