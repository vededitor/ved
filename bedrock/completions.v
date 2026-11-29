// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

pub enum CompletionStage {
	waiting_auth
	waiting_transport
	streaming
	finished
	failed
}

pub interface ChatMapper {
mut:
	map_event(payload string) []CompletionEvent
}

pub struct MissingChatMapper {}

pub fn (mut mapper MissingChatMapper) map_event(_ string) []CompletionEvent {
	return [CompletionEvent{ kind: .error, text: 'Missing OpenAI chat completion mapper adapter' }]
}

fn missing_response_mapper() ResponseMapper { return MissingResponseMapper{} }

fn missing_chat_mapper() ChatMapper { return MissingChatMapper{} }

pub struct CompletionAdapters {
pub:
	transport       TransportAdapters
	converse        StreamAdapters
	response_mapper fn () ResponseMapper = missing_response_mapper
	chat_mapper     fn () ChatMapper     = missing_chat_mapper
}

// A returned asynchronous request owns a strong State and its native task.
// Its destructor cancels unresolved auth and transport; host callbacks hold
// weak tickets and cannot revive it after the final owner drops.
struct CompletionLease implements Owned, Drop {
mut:
	state        StateHandle
	task         TaskOwner
	auth_task_id u64
}

@[markused]
fn (mut lease CompletionLease) drop() {
	if lease.auth_task_id != 0 {
		id := lease.auth_task_id
		lease.state.update[bool](fn [id] (mut state State) bool {
			state.auth_resolutions.delete(id)
			return true
		})
	}
	lease.task.lease.drop()
	lease.state.inner.drop()
}

pub struct CompletionRequest implements Owned {
pub mut:
	stage CompletionStage
mut:
	lease           CompletionLease
	config          ModelConfig
	request_auth    AuthResolution
	bedrock_request ?BedrockRequest
	open_ai_request ?OpenAiRequest
	endpoint        string
	region          string
	profile_name    ?string
	custom_endpoint ?string
	headers         map[string]string
	deny_tools      bool
	adapters        CompletionAdapters
	converse_mapper ConverseEventMapper
	response_mapper MantleResponseEventMapper
	chat_mapper     ChatMapper = MissingChatMapper{}
	sse             SseDecoder
	errors          []CompletionEvent
}

pub fn (request &CompletionRequest) ticket() TaskTicket { return request.lease.task.ticket() }

pub fn (provider &BedrockLanguageModelProvider) stream_completion(model &LanguageModel, request LanguageModelRequest, adapters CompletionAdapters, now i64) !CompletionRequest {
	config := provider.config(model)!
	return match config.kind {
		.converse { provider.stream_converse_completion(&config.converse, request, adapters, now)! }
		.mantle { provider.stream_mantle_completion(&config.mantle, request, adapters, now)! }
	}
}

pub fn (provider &BedrockLanguageModelProvider) stream_converse_completion(config &ConverseModel, request LanguageModelRequest, adapters CompletionAdapters, now i64) !CompletionRequest {
	state := provider.state.snapshot()
	deny_tools := request.tool_choice == ?ToolChoice(.none)
	converted := into_bedrock(request, config, state.settings.guardrail_identifier, state.settings.guardrail_version)!
	mut pending := provider.stream_bedrock_request(converted, config.clone(), adapters, now)
	pending.deny_tools = deny_tools
	pending.poll(now)
	return pending
}

pub fn (provider &BedrockLanguageModelProvider) stream_bedrock_request(request BedrockRequest, model ConverseModel, adapters CompletionAdapters, now i64) CompletionRequest {
	state := provider.state.snapshot()
	auth := provider.resolve_request_auth(now)
	task := provider.state.update[TaskOwner](fn (mut state State) TaskOwner { return state.task() })
	return CompletionRequest{
		lease:           CompletionLease{ state: provider.state.clone(), task: task, auth_task_id: auth.ticket.id }
		config:          ModelConfig{ kind: .converse, converse: model.clone() }
		request_auth:    auth
		bedrock_request: request
		region:          bedrock_region(&state.settings, &state.environment)
		profile_name:    aws_profile_name(state.auth)
		custom_endpoint: state.settings.endpoint
		headers:         state.settings.custom_headers.clone()
		converse_mapper: new_converse_event_mapper(model, adapters.converse)
		adapters:        adapters
	}
}

pub fn (provider &BedrockLanguageModelProvider) stream_mantle_completion(config &MantleModel, request LanguageModelRequest, adapters CompletionAdapters, now i64) !CompletionRequest {
	state := provider.state.snapshot()
	region := bedrock_region(&state.settings, &state.environment)
	if region !in mantle_supported_regions {
		return error("${config.resolved_display_name()} is not available in ${region} because Bedrock Mantle isn't offered there. Try switching to one of the following regions: ${mantle_supported_regions.join(', ')}.")
	}
	effort := if config.protocol == .responses {
		mantle_default_reasoning_effort(config)
	} else {
		mantle_selected_reasoning_effort(&request, config)
	}
	converted := adapters.transport.into_open_ai(&request, config, effort)!
	return if config.protocol == .responses {
		provider.stream_response(config, converted, adapters, now)!
	} else {
		provider.stream_chat_completion(config, converted, adapters, now)!
	}
}

pub fn (provider &BedrockLanguageModelProvider) stream_chat_completion(config &MantleModel, request OpenAiRequest, adapters CompletionAdapters, now i64) !CompletionRequest {
	return provider.stream_mantle_request(config, request, 'chat/completions', adapters, now)
}

pub fn (provider &BedrockLanguageModelProvider) stream_response(config &MantleModel, request OpenAiRequest, adapters CompletionAdapters, now i64) !CompletionRequest {
	mut converted := request
	strip_unsupported_mantle_response_fields(mut converted)!
	return provider.stream_mantle_request(config, converted, 'responses', adapters, now)
}

pub fn (provider &BedrockLanguageModelProvider) stream_mantle_request(config &MantleModel, request OpenAiRequest, endpoint string, adapters CompletionAdapters, now i64) CompletionRequest {
	state := provider.state.snapshot()
	auth := provider.resolve_request_auth(now)
	task := provider.state.update[TaskOwner](fn (mut state State) TaskOwner { return state.task() })
	response_mapper := new_mantle_response_event_mapper(adapters.response_mapper())
	chat_mapper := adapters.chat_mapper()
	mut pending := CompletionRequest{
		lease:           CompletionLease{ state: provider.state.clone(), task: task, auth_task_id: auth.ticket.id }
		config:          ModelConfig{ kind: .mantle, mantle: config.clone() }
		request_auth:    auth
		open_ai_request: request
		endpoint:        endpoint
		region:          bedrock_region(&state.settings, &state.environment)
		headers:         state.settings.custom_headers.clone()
		response_mapper: response_mapper
		chat_mapper:     chat_mapper
		adapters:        adapters
	}
	pending.poll(now)
	return pending
}

pub fn (mut request CompletionRequest) poll(now i64) {
	if request.stage != .waiting_auth { return }
	if !request.request_auth.ready {
		id := request.request_auth.ticket.id
		result := request.lease.state.update[AuthResolution](fn [id, now] (mut state State) AuthResolution {
			state.tick(now)
			result := state.request_auth_result(id) or { AuthResolution{} }
			if result.ready { state.auth_results.delete(id) }
			return result
		})
		if !result.ready { return }
		request.request_auth = result
	}
	if message := request.request_auth.error {
		request.errors << CompletionEvent{ kind: .error, text: message.clone() }
		request.stage = .failed
		request.lease.task.finish()
		return
	}
	auth := request.request_auth.auth or { return }
	mut operation := HostOperation{ ticket: request.lease.task.ticket(), region: request.region.clone(), headers: request.headers.clone(), rate_limiter_model: config_id(&request.config) }
	if request.config.kind == .converse {
		operation.kind = .converse_stream
		operation.request = request.bedrock_request
		operation.client_config = build_converse_client(auth.clone(), request.profile_name, request.custom_endpoint, request.region.clone())
	} else {
		converted := request.open_ai_request or { return }
		mut headers := request.headers.clone()
		headers['content-type'] = 'application/json'
		body := converted.body.bytes()
		mut http := HttpRequest{ url: mantle_endpoint_url(&request.region) + '/' + request.endpoint, body: body.clone(), headers: headers }
		auth.apply(mut http, &body, &request.region, &request.adapters.transport) or {
			request.errors << CompletionEvent{ kind: .error, text: err.msg() }
			request.stage = .failed
			request.lease.task.finish()
			return
		}
		operation.kind = .mantle_http
		operation.http_request = http
	}
	request.lease.state.update[bool](fn [operation] (mut state State) bool {
		state.effects << operation.clone()
		return true
	})
	request.stage = .waiting_transport
}

pub fn (mut request CompletionRequest) take_errors() []CompletionEvent {
	result := request.errors.clone()
	request.errors = []CompletionEvent{}
	return result
}

pub fn (mut request CompletionRequest) accept_converse(event ConverseEvent) []CompletionEvent {
	if request.stage !in [.waiting_transport, .streaming] || request.config.kind != .converse {
		return []CompletionEvent{}
	}
	request.stage = .streaming
	output := request.converse_mapper.map_event(event)
	return if request.deny_tools { deny_tool_use_events(output) } else { output }
}

pub fn (mut request CompletionRequest) accept_http_headers(response &HttpResponse) []CompletionEvent {
	if request.stage != .waiting_transport || request.config.kind != .mantle {
		return []CompletionEvent{}
	}
	if response.status < 200 || response.status >= 300 {
		request.stage = .failed
		request.lease.task.finish()
		return [map_mantle_error(&request.config.mantle, response)]
	}
	request.stage = .streaming
	return []CompletionEvent{}
}

pub fn (mut request CompletionRequest) accept_sse_bytes(chunk &string) []CompletionEvent {
	if request.stage != .streaming || request.config.kind != .mantle { return []CompletionEvent{} }
	lines := request.sse.push(chunk)
	return request.map_sse_lines(&lines)
}

fn (mut request CompletionRequest) map_sse_lines(lines &[]string) []CompletionEvent {
	mut output := []CompletionEvent{}
	for line in lines {
		if request.config.mantle.protocol == .responses {
			event := parse_mantle_response_stream_line(line) or {
				output << request.response_mapper.map_event(ResponseEvent{ kind: .failure, text: err.msg() })
				continue
			}
			output << request.response_mapper.map_event(event)
		} else {
			payload := parse_mantle_chat_stream_line(line) or {
				output << CompletionEvent{ kind: .error, text: err.msg() }
				continue
			}
			output << request.chat_mapper.map_event(payload)
		}
	}
	return output
}

pub fn (mut request CompletionRequest) finish_stream() []CompletionEvent {
	mut output := []CompletionEvent{}
	if request.config.kind == .mantle && request.stage == .streaming {
		lines := request.sse.finish()
		output = request.map_sse_lines(&lines)
	}
	request.stage = .finished
	request.lease.task.finish()
	return output
}

pub fn (mut request CompletionRequest) fail_converse(kind &string, message &string) []CompletionEvent {
	mut event := CompletionEvent{ kind: .error, text: message.clone() }
	match *kind {
		'ValidationException' {
			event.category = .invalid_request
			event.error_code = kind.clone()
			if message.contains('model identifier is invalid') {
				event.text = 'Bedrock rejected model ID `${request.config.converse.request_id}` in ${request.region}: ${*message}'
			}
		}
		'ThrottlingException' {
			event.category = .rate_limit
			event.error_code = kind.clone()
			event.text = 'Bedrock request was throttled'
		}
		'ServiceUnavailableException' {
			event.category = .overloaded
			event.error_code = kind.clone()
			event.text = 'Bedrock service is temporarily unavailable'
		}
		'AccessDeniedException' {
			event.category = .permission
			event.error_code = kind.clone()
		}
		'InternalServerException' {
			event.category = .internal_server
			event.error_code = kind.clone()
		}
		else {}
	}
	request.stage = .failed
	request.lease.task.finish()
	return [event]
}
