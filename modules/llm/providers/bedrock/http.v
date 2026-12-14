// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import json2
import time
import encoding.utf8

pub fn mantle_endpoint_url(region &string) string {
	return 'https://bedrock-mantle.${*region}.api.aws/openai/v1'
}

pub struct SigV4Input implements IClone {
pub:
	request     HttpRequest
	credentials Credentials
	region      string
	service     string = 'bedrock-mantle'
	timestamp   i64
}

pub struct TransportAdapters {
pub:
	// AWS SDK signing and OpenAI sibling conversion are external functions.
	// An unconnected adapter fails before any transport work is queued.
	sign_sigv4   fn (&SigV4Input) !map[string]string = missing_sigv4
	into_open_ai fn (&LanguageModelRequest, &MantleModel, ?string) !OpenAiRequest = missing_open_ai_conversion
}

fn missing_sigv4(_ &SigV4Input) !map[string]string {
	return error('Missing aws_sigv4 signer adapter')
}

fn missing_open_ai_conversion(_ &LanguageModelRequest, _ &MantleModel, _ ?string) !OpenAiRequest {
	return error('Missing OpenAI request conversion adapter')
}

pub fn (auth &RequestAuth) apply(mut request HttpRequest, body &[]u8, region &string, adapters &TransportAdapters) ! {
	if auth.is_api_key {
		value := 'Bearer ' + auth.api_key.trim_space()
		if value.bytes().any(it == 0 || it == `\r` || it == `\n`) {
			return error('building Mantle bearer token authorization header: invalid header value')
		}
		request.headers['authorization'] = value
	} else {
		sign_mantle_request_sigv4(mut request, body, &auth.credentials, region, adapters)!
	}
}

pub fn sign_mantle_request_sigv4(mut request HttpRequest, body &[]u8, credentials &Credentials, region &string, adapters &TransportAdapters) ! {
	sign_mantle_request_sigv4_at(mut request, body, credentials, region, time.now().unix(), adapters)!
}

pub fn sign_mantle_request_sigv4_at(mut request HttpRequest, body &[]u8, credentials &Credentials, region &string, timestamp i64, adapters &TransportAdapters) ! {
	if 'host' !in request.headers {
		separator := request.url.index('://') or { return error('invalid host header derived from Mantle request URI') }
		after_scheme := request.url[separator + 3..]
		authority := after_scheme.all_before('/').all_before('?').all_before('#')
		if authority.len == 0 || authority.contains('\r') || authority.contains('\n') {
			return error('invalid host header derived from Mantle request URI')
		}
		request.headers['host'] = authority.clone()
	}
	for name, value in request.headers {
		if !utf8.validate_str(value) || value.contains('\r') || value.contains('\n') {
			return error('header ${name} is not valid UTF-8 and cannot be signed')
		}
	}
	mut signable := request.clone()
	signable.body = body.clone()
	input := SigV4Input{ request: signable, credentials: credentials.clone(), region: region.clone(), timestamp: timestamp }
	instructions := adapters.sign_sigv4(&input)!
	for name, value in instructions { request.headers[name.clone()] = value.clone() }
}

pub fn sdk_config_loader(request_auth RequestAuth, profile_name ?string, region string) SdkConfig {
	preference := if request_auth.is_api_key { ['httpBearerAuth'] } else { []string{} }
	return SdkConfig{ auth: request_auth, profile_name: profile_name, region: region, auth_scheme_preference: preference }
}

pub fn build_control_plane_client(request_auth RequestAuth, profile_name ?string, region string) SdkConfig {
	mut config := sdk_config_loader(request_auth, profile_name, region)
	config.timeout_disabled = true
	return config
}

pub fn build_converse_client(request_auth RequestAuth, profile_name ?string, endpoint ?string, region string) SdkConfig {
	mut config := sdk_config_loader(request_auth, profile_name, region)
	config.timeout_disabled = true
	config.stalled_stream_protection_disabled = true
	if value := endpoint {
		if value.len > 0 { config.endpoint = value.clone() }
	}
	return config
}

pub fn map_mantle_error(model &MantleModel, response &HttpResponse) CompletionEvent {
	if response.status == 403 {
		return CompletionEvent{ kind: .error, category: .permission, status_code: 403, text: 'Bedrock Mantle denied this request for ${model.resolved_display_name()}. Mantle-only models require IAM permissions for the `bedrock-mantle` endpoint (for example via the `AmazonBedrockMantleInferenceAccess` managed policy) in addition to whatever permissions your existing Bedrock credentials already have.' }
	}
	return CompletionEvent{ kind: .error, status_code: response.status, text: response.body.clone() }
}

pub fn parse_mantle_chat_stream_line(line &string) !string {
	value := json2.decode[json2.Any](*line)!
	object := value.as_map()
	if problem := object['error'] {
		fields := problem.as_map()
		message := (fields['message'] or { json2.Any('Mantle chat stream error') }).str()
		return error(message)
	}
	return line.clone()
}

pub fn parse_mantle_response_stream_line(line &string) !ResponseEvent {
	value := json2.decode[json2.Any](*line)!
	object := value.as_map()
	name := (object['type'] or { return error('Mantle response event has no type') }).str()
	kind := match name {
		'response.output_item.added' { ResponseEventKind.output_item_added }
		'response.output_item.done' { ResponseEventKind.output_item_done }
		'response.output_text.delta' { ResponseEventKind.output_text_delta }
		'response.output_text.done' { ResponseEventKind.output_text_done }
		'response.content_part.added' { ResponseEventKind.content_part_added }
		'response.content_part.done' { ResponseEventKind.content_part_done }
		'response.refusal.delta' { ResponseEventKind.refusal_delta }
		'response.refusal.done' { ResponseEventKind.refusal_done }
		else { ResponseEventKind.other }
	}
	mut item_kind := ResponseItemKind.other
	mut id := ?string(none)
	mut phase := ?string(none)
	if item_id := object['item_id'] {
		if item_id !is json2.Null { id = item_id.str() }
	}
	if item := object['item'] {
		fields := item.as_map()
		item_type := (fields['type'] or { json2.Any('') }).str()
		item_kind = match item_type {
			'message' { .message }
			'reasoning' { .reasoning }
			'function_call' { .tool_call }
			else { .other }
		}
		if item_id := fields['id'] {
			if item_id !is json2.Null { id = item_id.str() }
		}
		if item_phase := fields['phase'] {
			if item_phase !is json2.Null { phase = item_phase.str() }
		}
	}
	mut content_index := ?int(none)
	if index := object['content_index'] {
		if index !is json2.Null { content_index = index.int() }
	}
	text := if kind in [.output_text_delta, .refusal_delta] {
		(object['delta'] or { json2.Any('') }).str()
	} else {
		(object['text'] or { json2.Any('') }).str()
	}
	return ResponseEvent{ kind: kind, item_kind: item_kind, item_id: id, phase: phase, output_index: (object['output_index'] or { json2.Any(0) }).int(), content_index: content_index, sequence_number: (object['sequence_number'] or { json2.Any(0) }).i64(), text: text, payload: line.clone() }
}

pub struct SseDecoder {
mut:
	pending string
}

pub fn (mut decoder SseDecoder) push(chunk &string) []string {
	decoder.pending += *chunk
	mut output := []string{}
	for {
		index := decoder.pending.index('\n') or { break }
		line := decoder.pending[..index].trim_right('\r').clone()
		decoder.pending = decoder.pending[index + 1..].clone()
		if payload := sse_payload(&line) { output << payload }
	}
	return output
}

pub fn (mut decoder SseDecoder) finish() []string {
	line := decoder.pending.clone()
	decoder.pending = ''
	if payload := sse_payload(&line) { return [payload] }
	return []string{}
}

fn sse_payload(line &string) ?string {
	payload := if line.starts_with('data: ') {
		line[6..].clone()
	} else if line.starts_with('data:') {
		line[5..].clone()
	} else {
		return none
	}
	if payload.len == 0 || payload == '[DONE]' { return none }
	return payload
}

pub fn stream_mantle_sse(response &HttpResponse) ![]string {
	if response.status < 200 || response.status >= 300 {
		return error('Amazon Bedrock HTTP ${response.status}: ${response.body}')
	}
	mut decoder := SseDecoder{}
	mut lines := decoder.push(&response.body)
	lines << decoder.finish()
	return lines
}

pub fn strip_unsupported_mantle_response_fields(mut request OpenAiRequest) ! {
	request.context_management = none
	if request.body.len == 0 { return }
	value := json2.decode[json2.Any](request.body)!
	mut object := value.as_map()
	object.delete('context_management')
	request.body = json2.encode(object)
}
