// Zed crates/language_models/src/provider/anthropic/telemetry.rs
// @ 1ee5d079e0c70319134f3579db345be210b808bb.
module anthropictelemetry

import modules.llm.providers.anthropicprovider
import sync.arc
import x.json2
import os

pub struct AnthropicEventData implements IClone {
pub:
	completion_type AnthropicCompletionType
	event AnthropicEventType
	language_name ?string
	message_id ?string
}

pub enum AnthropicCompletionType {
	editor
	terminal
	panel
}

pub enum AnthropicEventType {
	invoked
	response
	accept
	reject
}

pub fn (kind AnthropicCompletionType) as_str() string {
	return match kind {
		.editor { 'natural_language_completion_in_editor' }
		.terminal { 'natural_language_completion_in_terminal' }
		.panel { 'conversation_message' }
	}
}

pub fn (kind AnthropicEventType) as_str() string {
	return match kind {
		.invoked { 'invoke' }
		.response { 'response' }
		.accept { 'accept' }
		.reject { 'reject' }
	}
}

pub struct AnthropicEventReporter {
	http_client arc.Arc[anthropicprovider.Resource]
	executor arc.Arc[anthropicprovider.Resource]
	api_key ?string
	is_anthropic bool
}

pub struct EventJob {
pub:
	event AnthropicEventData
	client arc.Arc[anthropicprovider.Resource]
	api_key string
}

pub struct HttpRequest {
pub:
	method string
	uri string
	headers map[string]string
	body string
}

// The application supplies its real language-model registry, HTTP transport,
// background executor, and error logger. The detached job owns the event,
// credential and shared client; it does not capture a borrowed App.
pub interface Runtime {
	http_client() arc.Arc[anthropicprovider.Resource]
	background_executor() arc.Arc[anthropicprovider.Resource]
	api_key(model &anthropicprovider.LanguageModel) ?string
mut:
	detach(executor arc.Arc[anthropicprovider.Resource], job EventJob)
	send(client &arc.Arc[anthropicprovider.Resource], request HttpRequest) !int
	log_error(message &string)
}

pub fn new(model &anthropicprovider.LanguageModel, runtime &Runtime) AnthropicEventReporter {
	return AnthropicEventReporter{
		http_client: runtime.http_client()
		executor: runtime.background_executor()
		api_key: runtime.api_key(model)
		is_anthropic: model.provider_id == anthropicprovider.provider_id
	}
}

pub fn (reporter &AnthropicEventReporter) clone() AnthropicEventReporter {
	mut key := ?string(none)
	if value := reporter.api_key { key = value.clone() }
	return AnthropicEventReporter{
		http_client: reporter.http_client.clone()
		executor: reporter.executor.clone()
		api_key: key
		is_anthropic: reporter.is_anthropic
	}
}

pub fn report_anthropic_event(model &anthropicprovider.LanguageModel, event AnthropicEventData, mut runtime Runtime) {
	reporter := new(model, &runtime)
	reporter.report(event, mut runtime)
}

pub fn (reporter &AnthropicEventReporter) report(event AnthropicEventData, mut runtime Runtime) {
	if !reporter.is_anthropic { return }
	api_key := reporter.api_key or { return }
	runtime.detach(reporter.executor.clone(), EventJob{
		event: event
		client: reporter.http_client.clone()
		api_key: api_key.clone()
	})
}

pub fn serialize_event(event &AnthropicEventData) string {
	mut language := json2.Any(json2.Null{})
	mut message := json2.Any(json2.Null{})
	if name := event.language_name { language = json2.Any(name.clone()) }
	if id := event.message_id { message = json2.Any(id.clone()) }
	metadata := {
		'language_name': language
		'message_id': message
		'platform': json2.Any(os.user_os())
	}
	payload := {
		'completion_type': json2.Any(event.completion_type.as_str())
		'event': json2.Any(event.event.as_str())
		'metadata': json2.Any(metadata)
	}
	return json2.Any(payload).json_str()
}

pub fn send_anthropic_event(job EventJob, mut runtime Runtime) ! {
	body := serialize_event(&job.event)
	request := HttpRequest{
		method: 'POST'
		uri: '${anthropicprovider.default_api_url}/v1/log/zed'
		headers: {
			'X-Api-Key': job.api_key
			'Content-Type': 'application/json'
		}
		body: body
	}
	status := runtime.send(&job.client, request) or {
		return error('Failed to send telemetry HTTP request to Anthropic: ${err.msg()}')
	}
	if status < 200 || status >= 300 {
		return error('Anthropic telemetry logging failed with HTTP status: ${status}')
	}
}

pub fn run_job(job EventJob, mut runtime Runtime) {
	send_anthropic_event(job, mut runtime) or {
		message := err.msg()
		runtime.log_error(&message)
	}
}
