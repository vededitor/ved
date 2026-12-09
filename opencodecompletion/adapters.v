module opencodecompletion

import sync.arc

pub enum ApiProtocol { anthropic open_ai_chat open_ai_responses google }
pub enum ReasoningEffort { none minimal low medium high xhigh }
pub enum ModelMode { default_mode adaptive_thinking thinking }
pub enum CacheMode { none automatic }
pub enum MaxTokensParameter { unspecified max_completion_tokens }
pub enum MapperKind { anthropic chat_completion open_ai_response google }
pub enum Role { system user assistant tool }

pub struct Model implements IClone {
pub:
	id string
	protocol ApiProtocol
	max_output_tokens ?u64
	interleaved_reasoning bool
	supported_reasoning_effort_levels ?[]ReasoningEffort
}
pub struct DiscoveredModel implements IClone { pub: model Model; supports_thinking bool; supports_images bool }
pub struct Header implements IClone { pub: name string; value string }
pub struct RequestMessage implements IClone { pub: role Role; content string; extra []u8 }
// Opaque extra payloads retain every cross-module request detail not inspected
// by dispatch. The supplied converters own interpreting their native format.
pub struct LanguageModelRequest {
pub:
	thinking_allowed bool
	thinking_effort ?string
	messages []RequestMessage
	extra []u8
pub mut:
	max_output_tokens ?u64
}
pub fn (request &LanguageModelRequest) effective_max_output_tokens(maximum ?u64) ?u64 {
	if requested := request.max_output_tokens {
		if limit := maximum { return if requested < limit { requested } else { limit } }
		return requested
	}
	return maximum
}

pub struct Thinking implements IClone {
pub:
	mode ModelMode
	budget_tokens ?u64
	block_binding ?string
	extra []u8
}
pub struct WireMessage implements IClone {
pub:
	role Role
	content string
	extra []u8
pub mut:
	reasoning_content ?string
}
pub struct WireRequest {
pub:
	model string
	max_output_tokens ?u64
	extra []u8
pub mut:
	thinking ?Thinking
	messages []WireMessage
}

pub struct ConversionOptions {
pub:
	protocol ApiProtocol
	model_id string
	default_temperature ?f32
	max_output_tokens ?u64
	mode ModelMode
	thinking_types ?string
	allows_per_message_effort bool
	cache_mode CacheMode
	compaction_state_owner string
	supports_parallel_tool_calls bool
	supports_prompt_cache_key bool
	max_tokens_parameter MaxTokensParameter
	reasoning_effort ?ReasoningEffort
	default_reasoning_effort ?ReasoningEffort
	interleaved_reasoning bool
	supports_none_reasoning_effort bool
	budget_tokens ?u64
}
pub struct TransportConfig {
pub:
	protocol ApiProtocol
	api_url string
	api_key string
	provider_name string
	custom_headers []Header
	beta_option ?string
}
pub struct MapperConfig { pub: kind MapperKind; provider_name string; provider_id string }

// Typed native client identity. The service attachment owns the backing client;
// dispatch borrows this token and cannot return a reference to it.
pub struct HttpClient { pub: id u64 }

pub struct CompletionEvent { pub: kind string; text string; payload []u8 }
pub struct EventPoll { pub: ended bool; events []CompletionEvent }
pub struct StreamResource implements Drop {
pub:
	id u64
	poll fn (u64) !EventPoll @[required]
	release fn (u64) @[required]
}
fn (mut resource StreamResource) drop() { resource.release(resource.id) }

// The callback resource remains lazy: dispatch never collects the stream.
pub struct RawStream implements Drop { mut: resource arc.Arc[StreamResource] @[required] }
pub struct CompletionStream implements Drop { mut: resource arc.Arc[StreamResource] @[required] }
pub fn new_raw_stream(resource arc.Arc[StreamResource]) RawStream { return RawStream{resource: resource} }
pub fn new_completion_stream(resource arc.Arc[StreamResource]) CompletionStream { return CompletionStream{resource: resource} }
pub fn (stream &RawStream) shared_resource() arc.Arc[StreamResource] { return stream.resource.clone() }
pub fn (mut stream RawStream) drop() { stream.resource.drop() }
pub fn (mut stream CompletionStream) drop() { stream.resource.drop() }
pub fn (stream &CompletionStream) poll() !EventPoll { return stream.resource.get().poll(stream.resource.get().id)! }

// Missing provider crates are explicit typed boundaries, not no-op conversions.
// Converters consume all request payloads; transport consumes the wire request;
// mappers consume the raw stream and retain it until their own stream is dropped.
pub interface CompletionServices {
	normalize_reasoning_effort(value &string) ?ReasoningEffort
	convert(request LanguageModelRequest, options ConversionOptions) !WireRequest
	stream(client &HttpClient, config TransportConfig, request WireRequest) !RawStream
	map_stream(raw RawStream, config MapperConfig) !CompletionStream
}

// An application without its protocol attachments gets an explicit error.
pub struct MissingServices {}
pub fn (_ &MissingServices) normalize_reasoning_effort(_ &string) ?ReasoningEffort { return none }
pub fn (_ &MissingServices) convert(_ LanguageModelRequest, options ConversionOptions) !WireRequest {
	return CompletionError{provider_id: options.compaction_state_owner.clone(), message: 'OpenCode protocol converter is not attached'}
}
pub fn (_ &MissingServices) stream(_ &HttpClient, config TransportConfig, _ WireRequest) !RawStream {
	return CompletionError{provider_name: config.provider_name.clone(), message: 'OpenCode HTTP transport is not attached'}
}
pub fn (_ &MissingServices) map_stream(raw RawStream, config MapperConfig) !CompletionStream {
	mut owner := raw
	defer { owner.drop() }
	return CompletionError{provider_id: config.provider_id.clone(), provider_name: config.provider_name.clone(), message: 'OpenCode event mapper is not attached'}
}
pub struct CompletionError {
pub:
	provider_id string
	provider_name string
	message string
	status int
}
pub fn (problem CompletionError) msg() string { return problem.message.clone() }
pub fn (problem CompletionError) code() int { return problem.status }
