// SPDX-License-Identifier: GPL-3.0-or-later
module bedrockclient

import sync.arc
import math

pub enum DocumentKind {
	null_value
	boolean
	positive
	negative
	floating
	text
	array
	object
}

pub struct Document implements IClone {
pub:
	kind     DocumentKind
	boolean  bool
	positive u64
	negative i64
	floating f64
	text     string
	array    []Document
	object   map[string]Document
}

pub enum ValueKind {
	null_value
	boolean
	unsigned
	signed
	floating
	text
	array
	object
	invalid_number
}

pub struct Value implements IClone {
pub:
	kind     ValueKind
	boolean  bool
	unsigned u64
	signed   i64
	floating f64
	text     string
	array    []Value
	object   map[string]Value
}

pub fn aws_document_to_value(document &Document) Value {
	match document.kind {
		.null_value { return Value{} }
		.boolean { return Value{ kind: .boolean, boolean: document.boolean } }
		.positive { return Value{ kind: .unsigned, unsigned: document.positive } }
		.negative {
			if document.negative >= 0 {
				return Value{ kind: .unsigned, unsigned: u64(document.negative) }
			}
			return Value{ kind: .signed, signed: document.negative }
		}
		.floating {
			if math.is_nan(document.floating) || math.is_inf(document.floating, 0) {
				panic('non-finite AWS number cannot be represented by serde_json::Number')
			}
			return Value{ kind: .floating, floating: document.floating }
		}
		.text { return Value{ kind: .text, text: document.text.clone() } }
		.array {
			mut values := []Value{}
			for i in 0 .. document.array.len { values << aws_document_to_value(&document.array[i]) }
			return Value{ kind: .array, array: values }
		}
		.object {
			mut values := map[string]Value{}
			for key, _ in document.object {
				value := unsafe { &document.object[key] }
				values[key.clone()] = aws_document_to_value(value)
			}
			return Value{ kind: .object, object: values }
		}
	}
}

pub fn value_to_aws_document(value &Value) Document {
	match value.kind {
		.null_value, .invalid_number { return Document{} }
		.boolean { return Document{ kind: .boolean, boolean: value.boolean } }
		.unsigned { return Document{ kind: .positive, positive: value.unsigned } }
		.signed {
			if value.signed >= 0 { return Document{ kind: .positive, positive: u64(value.signed) } }
			return Document{ kind: .negative, negative: value.signed }
		}
		.floating { return Document{ kind: .floating, floating: value.floating } }
		.text { return Document{ kind: .text, text: value.text.clone() } }
		.array {
			mut values := []Document{}
			for i in 0 .. value.array.len { values << value_to_aws_document(&value.array[i]) }
			return Document{ kind: .array, array: values }
		}
		.object {
			mut values := map[string]Document{}
			for key, _ in value.object {
				item := unsafe { &value.object[key] }
				values[key.clone()] = value_to_aws_document(item)
			}
			return Document{ kind: .object, object: values }
		}
	}
}

pub enum Effort {
	low
	medium
	high
	xhigh
	max
}

pub fn (effort Effort) as_str() string {
	return match effort {
		.low { 'low' }
		.medium { 'medium' }
		.high { 'high' }
		.xhigh { 'xhigh' }
		.max { 'max' }
	}
}

pub enum ThinkingKind {
	enabled
	adaptive
	reasoning
	disabled
	between_tools
}

pub struct Thinking implements IClone {
pub:
	kind                  ThinkingKind
	budget_tokens         ?u64
	effort                Effort = .high
	reasoning_effort      ?Effort
	binding_controls_beta ?string
}

fn text_document(text string) Document { return Document{ kind: .text, text: text } }

fn object_document(fields map[string]Document) Document {
	return Document{ kind: .object, object: fields }
}

pub fn thinking_request_fields(thinking &Thinking) map[string]Document {
	mut fields := map[string]Document{}
	match thinking.kind {
		.enabled {
			if budget := thinking.budget_tokens {
				fields['thinking'] = object_document({
					'type':          text_document('enabled')
					'budget_tokens': Document{ kind: .positive, positive: budget }
				})
			}
		}
		.adaptive {
			mut value := {
				'type':    text_document('adaptive')
				'display': text_document('summarized')
			}
			if beta := thinking.binding_controls_beta {
				value['block_binding'] = object_document({
					'prefix_mismatch_behavior': text_document('drop_block')
				})
				fields['anthropic_beta'] = Document{ kind: .array, array: [text_document(beta.clone())] }
			}
			fields['thinking'] = object_document(value)
			fields['output_config'] = object_document({
				'effort': text_document(thinking.effort.as_str())
			})
		}
		.reasoning {
			effort := if some := thinking.reasoning_effort { some.as_str() } else { 'none' }
			fields['reasoning'] = object_document({
				'effort': text_document(effort)
			})
		}
		.disabled { fields['thinking'] = object_document({
			'type': text_document('disabled')
		}) }
		.between_tools {
			fields['thinking'] = object_document({
				'type': text_document('between_tools')
			})
		}
	}
	return fields
}

pub enum ErrorKind {
	validation
	rate_limited
	service_unavailable
	access_denied
	internal_server
	other
}

pub struct BedrockError {
pub:
	kind        ErrorKind
	description string
}

pub fn (err BedrockError) msg() string {
	return match err.kind {
		.rate_limited { 'rate limited' }
		.service_unavailable { 'service unavailable' }
		else { err.description.clone() }
	}
}

pub fn (_ BedrockError) code() int { return 0 }

pub fn wire_max_tokens(value u64) !i32 {
	if value == 0 { return BedrockError{.validation, 'max_tokens 0 must be positive'} }
	if value > u64(2147483647) {
		return BedrockError{.validation, 'max_tokens ${value} exceeds the Converse limit of 2147483647'}
	}
	return i32(value)
}

// Payload trees are owned SDK values; native bindings supply the actual SDK types.
pub struct Message implements IClone {
pub:
	payload Document
}

pub struct SystemBlock implements IClone {
pub:
	payload Document
}

pub struct Tool implements IClone {
pub:
	payload Document
}

pub struct ToolConfiguration implements IClone {
pub:
	tools    []Tool
	settings Document
}

pub struct Request implements IClone {
pub:
	model                string
	max_tokens           ?u64
	messages             []Message
	tools                ?ToolConfiguration
	thinking             ?Thinking
	system               []SystemBlock
	temperature          ?f32
	top_p                ?f32
	guardrail_identifier ?string
	guardrail_version    ?string
}

// Value is the HTTP library's HeaderValue::to_str result, including failure.
pub struct CustomHeader implements IClone {
pub:
	name  string
	value ?string
}

pub struct InferenceConfiguration implements Copy {
pub:
	max_tokens  ?i32
	temperature ?f32
	top_p       ?f32
}

pub struct GuardrailConfiguration implements IClone {
pub:
	identifier string
	version    string
}

pub struct PreparedRequest implements IClone {
pub:
	model             string
	messages          []Message
	additional_fields ?Document
	tools             ?ToolConfiguration
	inference         InferenceConfiguration
	system            []SystemBlock
	guardrail         ?GuardrailConfiguration
	headers           map[string]string
}

pub enum SdkFailureKind {
	validation
	throttling
	service_unavailable
	model_not_ready
	access_denied
	internal_server
	other_service
	transport
}

pub struct SdkFailure {
pub:
	kind    SdkFailureKind
	message ?string
	context string
}

pub fn (err SdkFailure) msg() string { return err.context.clone() }

pub fn (_ SdkFailure) code() int { return 0 }

pub fn map_sdk_error(failure &SdkFailure) BedrockError {
	return match failure.kind {
		.validation { BedrockError{.validation, failure.message or { 'validation error' }} }
		.throttling { BedrockError{ kind: .rate_limited } }
		.service_unavailable, .model_not_ready { BedrockError{ kind: .service_unavailable } }
		.access_denied { BedrockError{.access_denied, failure.message or { 'access denied' }} }
		.internal_server {
			BedrockError{.internal_server, failure.message or { 'internal server error' }}
		}
		.other_service, .transport { BedrockError{.other, failure.context.clone()} }
	}
}

pub struct Lease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct Response implements IClone {
pub:
	payload Document
}

pub enum ReceiveKind {
	event
	end
	failure
}

pub struct Receive {
pub:
	kind          ReceiveKind
	response      Response
	error_context string
}

pub struct StreamItem {
pub:
	response      ?Response
	error_message ?string
}

pub struct Stream implements Drop {
	native  arc.Arc[Lease]
	receive fn (u64) Receive @[required]
mut:
	ended bool
}

pub fn stream(id u64, release fn (u64), receive fn (u64) Receive) Stream {
	return Stream{ native: arc.new(Lease{id, release}), receive: receive }
}

pub fn (mut stream Stream) drop() { stream.native.drop() }

pub fn (mut stream Stream) next() ?StreamItem {
	if stream.ended { return none }
	received := stream.receive(stream.native.get().id)
	return match received.kind {
		.end {
			stream.ended = true
			return none
		}
		.event { StreamItem{ response: received.response } }
		.failure { StreamItem{ error_message: received.error_context } }
	}
}

pub struct Client implements Drop {
	native arc.Arc[Lease]
	send   fn (u64, &PreparedRequest) !Stream @[required]
}

pub fn client(id u64, release fn (u64), send fn (u64, &PreparedRequest) !Stream) Client {
	return Client{arc.new(Lease{id, release}), send}
}

pub fn (mut client Client) drop() { client.native.drop() }

pub fn (client &Client) clone() Client { return Client{client.native.clone(), client.send} }

pub fn unavailable_send(_ u64, _ &PreparedRequest) !Stream {
	return error('AWS Bedrock SDK send adapter unavailable')
}

struct RequestOwner implements Drop {
mut:
	client   Client
	requests []Request
	headers  []CustomHeader
}

fn (mut owner RequestOwner) drop() {
	owner.client.drop()
	unsafe {
		owner.requests.free()
		owner.headers.free()
	}
}

pub fn stream_completion(client Client, request Request, extra_headers []CustomHeader) !Stream {
	mut owner := RequestOwner{ client: client, requests: [request], headers: extra_headers }
	defer { owner.drop() }
	input := unsafe { &owner.requests[0] }
	mut additional := map[string]Document{}
	if thinking := input.thinking { additional = thinking_request_fields(&thinking) }
	additional_fields := if additional.len > 0 {
		?Document(object_document(additional))
	} else {
		?Document(none)
	}
	mut tools := ?ToolConfiguration(none)
	if configuration := input.tools {
		if configuration.tools.len > 0 { tools = configuration.clone() }
	}
	mut max_tokens := ?i32(none)
	if limit := input.max_tokens { max_tokens = wire_max_tokens(limit)! }
	mut guardrail := ?GuardrailConfiguration(none)
	if identifier := input.guardrail_identifier {
		guardrail = GuardrailConfiguration{identifier.clone(), input.guardrail_version or { 'DRAFT' }}
	}
	mut headers := map[string]string{}
	for i in 0 .. owner.headers.len {
		entry := unsafe { &owner.headers[i] }
		headers[entry.name.clone()] = entry.value or { '' }
	}
	prepared := PreparedRequest{ model: input.model.clone(), messages: input.messages.clone(), additional_fields: additional_fields, tools: tools, inference: InferenceConfiguration{max_tokens, input.temperature, input.top_p}, system: input.system.clone(), guardrail: guardrail, headers: headers }
	return owner.client.send(owner.client.native.get().id, &prepared) or {
		if err is SdkFailure { return map_sdk_error(&err) }
		return BedrockError{.other, err.msg()}
	}
}
