module contextservertypes

import json2

// Expanded owned Rust DTOs and field-exact serde codecs.
pub struct MessageParams {
pub mut:
	level  LoggingLevel
	logger ?string
	data   json2.Any
}

pub fn message_params_from_json(source &string) !MessageParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := MessageParams{}
	if raw := fields['level'] {
		value := json2.encode(raw)
		result.level = json2.decode_standard[LoggingLevel](*&value, strict: true)!
	} else {
		return error('missing level')
	}
	if raw := fields['logger'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.logger = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['data'] {
		value := json2.encode(raw)
		result.data = json2.decode_standard[json2.Any](*&value, strict: true)!
	} else {
		return error('missing data')
	}
	return result
}

pub fn (value &MessageParams) to_json() string {
	mut members := []string{}
	members << '"level":' + json2.encode(value.level)
	if item := value.logger {
		members << '"logger":' + json2.encode(item)
	} else {
		members << '"logger":null'
	}
	members << '"data":' + json2.encode(value.data)
	return '{' + members.join(',') + '}'
}

pub struct ResourcesUpdatedParams {
pub mut:
	uri string
}

pub fn resources_updated_params_from_json(source &string) !ResourcesUpdatedParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourcesUpdatedParams{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing uri')
	}
	return result
}

pub fn (value &ResourcesUpdatedParams) to_json() string {
	mut members := []string{}
	members << '"uri":' + json2.encode(value.uri)
	return '{' + members.join(',') + '}'
}

pub struct InitializeParams {
pub mut:
	protocol_version ProtocolVersion
	capabilities     ClientCapabilities
	client_info      Implementation
	meta             ?map[string]json2.Any
}

pub fn initialize_params_from_json(source &string) !InitializeParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := InitializeParams{}
	if raw := fields['protocolVersion'] {
		value := json2.encode(raw)
		result.protocol_version = protocol_version_from_json(&value)!
	} else {
		return error('missing protocolVersion')
	}
	if raw := fields['capabilities'] {
		value := json2.encode(raw)
		result.capabilities = client_capabilities_from_json(&value)!
	} else {
		return error('missing capabilities')
	}
	if raw := fields['clientInfo'] {
		value := json2.encode(raw)
		result.client_info = implementation_from_json(&value)!
	} else {
		return error('missing clientInfo')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &InitializeParams) to_json() string {
	mut members := []string{}
	members << '"protocolVersion":' + value.protocol_version.to_json()
	members << '"capabilities":' + value.capabilities.to_json()
	members << '"clientInfo":' + value.client_info.to_json()
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct CallToolParams {
pub mut:
	name      string
	arguments ?json2.Any
	meta      ?map[string]json2.Any
}

pub fn call_tool_params_from_json(source &string) !CallToolParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CallToolParams{}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['arguments'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.arguments = json2.decode_standard[json2.Any](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CallToolParams) to_json() string {
	mut members := []string{}
	members << '"name":' + json2.encode(value.name)
	if item := value.arguments {
		members << '"arguments":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ResourcesUnsubscribeParams {
pub mut:
	uri  Url
	meta ?map[string]json2.Any
}

pub fn resources_unsubscribe_params_from_json(source &string) !ResourcesUnsubscribeParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourcesUnsubscribeParams{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ResourcesUnsubscribeParams) to_json() string {
	mut members := []string{}
	members << '"uri":' + value.uri.to_json()
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ResourcesSubscribeParams {
pub mut:
	uri  Url
	meta ?map[string]json2.Any
}

pub fn resources_subscribe_params_from_json(source &string) !ResourcesSubscribeParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourcesSubscribeParams{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ResourcesSubscribeParams) to_json() string {
	mut members := []string{}
	members << '"uri":' + value.uri.to_json()
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ResourcesReadParams {
pub mut:
	uri  Url
	meta ?map[string]json2.Any
}

pub fn resources_read_params_from_json(source &string) !ResourcesReadParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourcesReadParams{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ResourcesReadParams) to_json() string {
	mut members := []string{}
	members << '"uri":' + value.uri.to_json()
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct LoggingSetLevelParams {
pub mut:
	level LoggingLevel
	meta  ?map[string]json2.Any
}

pub fn logging_set_level_params_from_json(source &string) !LoggingSetLevelParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := LoggingSetLevelParams{}
	if raw := fields['level'] {
		value := json2.encode(raw)
		result.level = json2.decode_standard[LoggingLevel](*&value, strict: true)!
	} else {
		return error('missing level')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &LoggingSetLevelParams) to_json() string {
	mut members := []string{}
	members << '"level":' + json2.encode(value.level)
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct PromptsGetParams {
pub mut:
	name      string
	arguments ?map[string]string
	meta      ?map[string]json2.Any
}

pub fn prompts_get_params_from_json(source &string) !PromptsGetParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := PromptsGetParams{}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['arguments'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.arguments = json2.decode_standard[map[string]string](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &PromptsGetParams) to_json() string {
	mut members := []string{}
	members << '"name":' + json2.encode(value.name)
	if item := value.arguments {
		members << '"arguments":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct CompletionCompleteParams {
pub mut:
	reference CompletionReference
	argument  CompletionArgument
	context   ?CompletionContext
	meta      ?map[string]json2.Any
}

pub fn completion_complete_params_from_json(source &string) !CompletionCompleteParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CompletionCompleteParams{}
	if raw := fields['ref'] {
		value := json2.encode(raw)
		result.reference = completion_reference_from_json(&value)!
	} else {
		return error('missing ref')
	}
	if raw := fields['argument'] {
		value := json2.encode(raw)
		result.argument = completion_argument_from_json(&value)!
	} else {
		return error('missing argument')
	}
	if raw := fields['context'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.context = completion_context_from_json(&value)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CompletionCompleteParams) to_json() string {
	mut members := []string{}
	members << '"ref":' + value.reference.to_json()
	members << '"argument":' + value.argument.to_json()
	if item := value.context {
		members << '"context":' + item.to_json()
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct CompletionContext {
pub mut:
	arguments ?map[string]string
}

pub fn completion_context_from_json(source &string) !CompletionContext {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CompletionContext{}
	if raw := fields['arguments'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.arguments = json2.decode_standard[map[string]string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CompletionContext) to_json() string {
	mut members := []string{}
	if item := value.arguments {
		members << '"arguments":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct PromptReference {
pub mut:
	ty   PromptReferenceType
	name string
}

pub fn prompt_reference_from_json(source &string) !PromptReference {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := PromptReference{}
	if raw := fields['type'] {
		value := json2.encode(raw)
		result.ty = prompt_reference_type_from_json(&value)!
	} else {
		return error('missing type')
	}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	return result
}

pub fn (value &PromptReference) to_json() string {
	mut members := []string{}
	members << '"type":' + value.ty.to_json()
	members << '"name":' + json2.encode(value.name)
	return '{' + members.join(',') + '}'
}

pub struct ResourceReference {
pub mut:
	ty  PromptReferenceType
	uri Url
}

pub fn resource_reference_from_json(source &string) !ResourceReference {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourceReference{}
	if raw := fields['type'] {
		value := json2.encode(raw)
		result.ty = prompt_reference_type_from_json(&value)!
	} else {
		return error('missing type')
	}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	return result
}

pub fn (value &ResourceReference) to_json() string {
	mut members := []string{}
	members << '"type":' + value.ty.to_json()
	members << '"uri":' + value.uri.to_json()
	return '{' + members.join(',') + '}'
}

pub struct CompletionArgument {
pub mut:
	name  string
	value string
}

pub fn completion_argument_from_json(source &string) !CompletionArgument {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CompletionArgument{}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['value'] {
		value := json2.encode(raw)
		result.value = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing value')
	}
	return result
}

pub fn (value &CompletionArgument) to_json() string {
	mut members := []string{}
	members << '"name":' + json2.encode(value.name)
	members << '"value":' + json2.encode(value.value)
	return '{' + members.join(',') + '}'
}

pub struct InitializeResponse {
pub mut:
	protocol_version ProtocolVersion
	capabilities     ServerCapabilities
	server_info      Implementation
	meta             ?map[string]json2.Any
}

pub fn initialize_response_from_json(source &string) !InitializeResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := InitializeResponse{}
	if raw := fields['protocolVersion'] {
		value := json2.encode(raw)
		result.protocol_version = protocol_version_from_json(&value)!
	} else {
		return error('missing protocolVersion')
	}
	if raw := fields['capabilities'] {
		value := json2.encode(raw)
		result.capabilities = server_capabilities_from_json(&value)!
	} else {
		return error('missing capabilities')
	}
	if raw := fields['serverInfo'] {
		value := json2.encode(raw)
		result.server_info = implementation_from_json(&value)!
	} else {
		return error('missing serverInfo')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &InitializeResponse) to_json() string {
	mut members := []string{}
	members << '"protocolVersion":' + value.protocol_version.to_json()
	members << '"capabilities":' + value.capabilities.to_json()
	members << '"serverInfo":' + value.server_info.to_json()
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ResourcesReadResponse {
pub mut:
	contents []ResourceContentsType
	meta     ?map[string]json2.Any
}

pub fn resources_read_response_from_json(source &string) !ResourcesReadResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourcesReadResponse{}
	if raw := fields['contents'] {
		value := json2.encode(raw)
		result.contents = resource_contents_type_array_from_json(&value)!
	} else {
		return error('missing contents')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ResourcesReadResponse) to_json() string {
	mut members := []string{}
	members << '"contents":' + resource_contents_type_array_to_json(&value.contents)
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ResourcesListResponse {
pub mut:
	resources   []Resource
	next_cursor ?string
	meta        ?map[string]json2.Any
}

pub fn resources_list_response_from_json(source &string) !ResourcesListResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourcesListResponse{}
	if raw := fields['resources'] {
		value := json2.encode(raw)
		result.resources = resource_array_from_json(&value)!
	} else {
		return error('missing resources')
	}
	if raw := fields['nextCursor'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.next_cursor = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ResourcesListResponse) to_json() string {
	mut members := []string{}
	members << '"resources":' + resource_array_to_json(&value.resources)
	if item := value.next_cursor {
		members << '"nextCursor":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct SamplingMessage {
pub mut:
	role    Role
	content MessageContent
}

pub fn sampling_message_from_json(source &string) !SamplingMessage {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := SamplingMessage{}
	if raw := fields['role'] {
		value := json2.encode(raw)
		result.role = json2.decode_standard[Role](*&value, strict: true)!
	} else {
		return error('missing role')
	}
	if raw := fields['content'] {
		value := json2.encode(raw)
		result.content = message_content_from_json(&value)!
	} else {
		return error('missing content')
	}
	return result
}

pub fn (value &SamplingMessage) to_json() string {
	mut members := []string{}
	members << '"role":' + json2.encode(value.role)
	members << '"content":' + value.content.to_json()
	return '{' + members.join(',') + '}'
}

pub struct CreateMessageRequest {
pub mut:
	messages          []SamplingMessage
	model_preferences ?ModelPreferences
	system_prompt     ?string
	include_context   ?string
	temperature       ?f64
	max_tokens        u32
	stop_sequences    ?[]string
	metadata          ?json2.Any
}

pub fn create_message_request_from_json(source &string) !CreateMessageRequest {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CreateMessageRequest{}
	if raw := fields['messages'] {
		value := json2.encode(raw)
		result.messages = sampling_message_array_from_json(&value)!
	} else {
		return error('missing messages')
	}
	if raw := fields['modelPreferences'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.model_preferences = model_preferences_from_json(&value)!
		}
	}
	if raw := fields['systemPrompt'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.system_prompt = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['includeContext'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.include_context = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['temperature'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.temperature = json2.decode_standard[f64](*&value, strict: true)!
		}
	}
	if raw := fields['maxTokens'] {
		value := json2.encode(raw)
		result.max_tokens = json2.decode_standard[u32](*&value, strict: true)!
	} else {
		return error('missing maxTokens')
	}
	if raw := fields['stopSequences'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.stop_sequences = json2.decode_standard[[]string](*&value, strict: true)!
		}
	}
	if raw := fields['metadata'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.metadata = json2.decode_standard[json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CreateMessageRequest) to_json() string {
	mut members := []string{}
	members << '"messages":' + sampling_message_array_to_json(&value.messages)
	if item := value.model_preferences {
		members << '"modelPreferences":' + item.to_json()
	}
	if item := value.system_prompt {
		members << '"systemPrompt":' + json2.encode(item)
	}
	if item := value.include_context {
		members << '"includeContext":' + json2.encode(item)
	}
	if item := value.temperature {
		members << '"temperature":' + json2.encode(item)
	}
	members << '"maxTokens":' + json2.encode(value.max_tokens)
	if item := value.stop_sequences {
		members << '"stopSequences":' + json2.encode(item)
	}
	if item := value.metadata {
		members << '"metadata":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct CreateMessageResult {
pub mut:
	role        Role
	content     MessageContent
	model       string
	stop_reason ?string
}

pub fn create_message_result_from_json(source &string) !CreateMessageResult {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CreateMessageResult{}
	if raw := fields['role'] {
		value := json2.encode(raw)
		result.role = json2.decode_standard[Role](*&value, strict: true)!
	} else {
		return error('missing role')
	}
	if raw := fields['content'] {
		value := json2.encode(raw)
		result.content = message_content_from_json(&value)!
	} else {
		return error('missing content')
	}
	if raw := fields['model'] {
		value := json2.encode(raw)
		result.model = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing model')
	}
	if raw := fields['stopReason'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.stop_reason = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CreateMessageResult) to_json() string {
	mut members := []string{}
	members << '"role":' + json2.encode(value.role)
	members << '"content":' + value.content.to_json()
	members << '"model":' + json2.encode(value.model)
	if item := value.stop_reason {
		members << '"stopReason":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct PromptMessage {
pub mut:
	role    Role
	content MessageContent
}

pub fn prompt_message_from_json(source &string) !PromptMessage {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := PromptMessage{}
	if raw := fields['role'] {
		value := json2.encode(raw)
		result.role = json2.decode_standard[Role](*&value, strict: true)!
	} else {
		return error('missing role')
	}
	if raw := fields['content'] {
		value := json2.encode(raw)
		result.content = message_content_from_json(&value)!
	} else {
		return error('missing content')
	}
	return result
}

pub fn (value &PromptMessage) to_json() string {
	mut members := []string{}
	members << '"role":' + json2.encode(value.role)
	members << '"content":' + value.content.to_json()
	return '{' + members.join(',') + '}'
}

pub struct MessageAnnotations {
pub mut:
	audience ?[]Role
	priority ?f64
}

pub fn message_annotations_from_json(source &string) !MessageAnnotations {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := MessageAnnotations{}
	if raw := fields['audience'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.audience = json2.decode_standard[[]Role](*&value, strict: true)!
		}
	}
	if raw := fields['priority'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.priority = json2.decode_standard[f64](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &MessageAnnotations) to_json() string {
	mut members := []string{}
	if item := value.audience {
		members << '"audience":' + json2.encode(item)
	}
	if item := value.priority {
		members << '"priority":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct PromptsGetResponse {
pub mut:
	description ?string
	messages    []PromptMessage
	meta        ?map[string]json2.Any
}

pub fn prompts_get_response_from_json(source &string) !PromptsGetResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := PromptsGetResponse{}
	if raw := fields['description'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.description = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['messages'] {
		value := json2.encode(raw)
		result.messages = prompt_message_array_from_json(&value)!
	} else {
		return error('missing messages')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &PromptsGetResponse) to_json() string {
	mut members := []string{}
	if item := value.description {
		members << '"description":' + json2.encode(item)
	}
	members << '"messages":' + prompt_message_array_to_json(&value.messages)
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct PromptsListResponse {
pub mut:
	prompts     []Prompt
	next_cursor ?string
	meta        ?map[string]json2.Any
}

pub fn prompts_list_response_from_json(source &string) !PromptsListResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := PromptsListResponse{}
	if raw := fields['prompts'] {
		value := json2.encode(raw)
		result.prompts = prompt_array_from_json(&value)!
	} else {
		return error('missing prompts')
	}
	if raw := fields['nextCursor'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.next_cursor = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &PromptsListResponse) to_json() string {
	mut members := []string{}
	members << '"prompts":' + prompt_array_to_json(&value.prompts)
	if item := value.next_cursor {
		members << '"nextCursor":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct CompletionCompleteResponse {
pub mut:
	completion CompletionResult
	meta       ?map[string]json2.Any
}

pub fn completion_complete_response_from_json(source &string) !CompletionCompleteResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CompletionCompleteResponse{}
	if raw := fields['completion'] {
		value := json2.encode(raw)
		result.completion = completion_result_from_json(&value)!
	} else {
		return error('missing completion')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CompletionCompleteResponse) to_json() string {
	mut members := []string{}
	members << '"completion":' + value.completion.to_json()
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct CompletionResult {
pub mut:
	values   []string
	total    ?u32
	has_more ?bool
	meta     ?map[string]json2.Any
}

pub fn completion_result_from_json(source &string) !CompletionResult {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CompletionResult{}
	if raw := fields['values'] {
		value := json2.encode(raw)
		result.values = json2.decode_standard[[]string](*&value, strict: true)!
	} else {
		return error('missing values')
	}
	if raw := fields['total'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.total = json2.decode_standard[u32](*&value, strict: true)!
		}
	}
	if raw := fields['hasMore'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.has_more = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CompletionResult) to_json() string {
	mut members := []string{}
	members << '"values":' + json2.encode(value.values)
	if item := value.total {
		members << '"total":' + json2.encode(item)
	}
	if item := value.has_more {
		members << '"hasMore":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct Prompt {
pub mut:
	name        string
	title       ?string
	description ?string
	arguments   ?[]PromptArgument
}

pub fn prompt_from_json(source &string) !Prompt {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := Prompt{}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['title'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.title = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['description'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.description = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['arguments'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.arguments = prompt_argument_array_from_json(&value)!
		}
	}
	return result
}

pub fn (value &Prompt) to_json() string {
	mut members := []string{}
	members << '"name":' + json2.encode(value.name)
	if item := value.title {
		members << '"title":' + json2.encode(item)
	}
	if item := value.description {
		members << '"description":' + json2.encode(item)
	}
	if item := value.arguments {
		members << '"arguments":' + prompt_argument_array_to_json(&item)
	}
	return '{' + members.join(',') + '}'
}

pub struct PromptArgument {
pub mut:
	name        string
	title       ?string
	description ?string
	required    ?bool
}

pub fn prompt_argument_from_json(source &string) !PromptArgument {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := PromptArgument{}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['title'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.title = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['description'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.description = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['required'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.required = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &PromptArgument) to_json() string {
	mut members := []string{}
	members << '"name":' + json2.encode(value.name)
	if item := value.title {
		members << '"title":' + json2.encode(item)
	}
	if item := value.description {
		members << '"description":' + json2.encode(item)
	}
	if item := value.required {
		members << '"required":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ClientCapabilities {
pub mut:
	experimental ?map[string]json2.Any
	sampling     ?json2.Any
	roots        ?RootsCapabilities
}

pub fn client_capabilities_from_json(source &string) !ClientCapabilities {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ClientCapabilities{}
	if raw := fields['experimental'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.experimental = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	if raw := fields['sampling'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.sampling = json2.decode_standard[json2.Any](*&value, strict: true)!
		}
	}
	if raw := fields['roots'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.roots = roots_capabilities_from_json(&value)!
		}
	}
	return result
}

pub fn (value &ClientCapabilities) to_json() string {
	mut members := []string{}
	if item := value.experimental {
		members << '"experimental":' + json2.encode(item)
	}
	if item := value.sampling {
		members << '"sampling":' + json2.encode(item)
	}
	if item := value.roots {
		members << '"roots":' + item.to_json()
	}
	return '{' + members.join(',') + '}'
}

pub struct ServerCapabilities {
pub mut:
	experimental ?map[string]json2.Any
	logging      ?json2.Any
	completions  ?json2.Any
	prompts      ?PromptsCapabilities
	resources    ?ResourcesCapabilities
	tools        ?ToolsCapabilities
}

pub fn server_capabilities_from_json(source &string) !ServerCapabilities {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ServerCapabilities{}
	if raw := fields['experimental'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.experimental = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	if raw := fields['logging'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.logging = json2.decode_standard[json2.Any](*&value, strict: true)!
		}
	}
	if raw := fields['completions'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.completions = json2.decode_standard[json2.Any](*&value, strict: true)!
		}
	}
	if raw := fields['prompts'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.prompts = prompts_capabilities_from_json(&value)!
		}
	}
	if raw := fields['resources'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.resources = resources_capabilities_from_json(&value)!
		}
	}
	if raw := fields['tools'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.tools = tools_capabilities_from_json(&value)!
		}
	}
	return result
}

pub fn (value &ServerCapabilities) to_json() string {
	mut members := []string{}
	if item := value.experimental {
		members << '"experimental":' + json2.encode(item)
	}
	if item := value.logging {
		members << '"logging":' + json2.encode(item)
	}
	if item := value.completions {
		members << '"completions":' + json2.encode(item)
	}
	if item := value.prompts {
		members << '"prompts":' + item.to_json()
	}
	if item := value.resources {
		members << '"resources":' + item.to_json()
	}
	if item := value.tools {
		members << '"tools":' + item.to_json()
	}
	return '{' + members.join(',') + '}'
}

pub struct PromptsCapabilities {
pub mut:
	list_changed ?bool
}

pub fn prompts_capabilities_from_json(source &string) !PromptsCapabilities {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := PromptsCapabilities{}
	if raw := fields['listChanged'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.list_changed = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &PromptsCapabilities) to_json() string {
	mut members := []string{}
	if item := value.list_changed {
		members << '"listChanged":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ResourcesCapabilities {
pub mut:
	subscribe    ?bool
	list_changed ?bool
}

pub fn resources_capabilities_from_json(source &string) !ResourcesCapabilities {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourcesCapabilities{}
	if raw := fields['subscribe'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.subscribe = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	if raw := fields['listChanged'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.list_changed = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ResourcesCapabilities) to_json() string {
	mut members := []string{}
	if item := value.subscribe {
		members << '"subscribe":' + json2.encode(item)
	}
	if item := value.list_changed {
		members << '"listChanged":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ToolsCapabilities {
pub mut:
	list_changed ?bool
}

pub fn tools_capabilities_from_json(source &string) !ToolsCapabilities {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ToolsCapabilities{}
	if raw := fields['listChanged'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.list_changed = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ToolsCapabilities) to_json() string {
	mut members := []string{}
	if item := value.list_changed {
		members << '"listChanged":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct RootsCapabilities {
pub mut:
	list_changed ?bool
}

pub fn roots_capabilities_from_json(source &string) !RootsCapabilities {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := RootsCapabilities{}
	if raw := fields['listChanged'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.list_changed = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &RootsCapabilities) to_json() string {
	mut members := []string{}
	if item := value.list_changed {
		members << '"listChanged":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct Tool implements IClone {
pub mut:
	name          string
	title         ?string
	description   ?string
	input_schema  json2.Any
	output_schema ?json2.Any
	annotations   ?ToolAnnotations
}

pub fn tool_from_json(source &string) !Tool {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := Tool{}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['title'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.title = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['description'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.description = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['inputSchema'] {
		value := json2.encode(raw)
		result.input_schema = json2.decode_standard[json2.Any](*&value, strict: true)!
	} else {
		return error('missing inputSchema')
	}
	if raw := fields['outputSchema'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.output_schema = json2.decode_standard[json2.Any](*&value, strict: true)!
		}
	}
	if raw := fields['annotations'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.annotations = tool_annotations_from_json(&value)!
		}
	}
	return result
}

pub fn (value &Tool) to_json() string {
	mut members := []string{}
	members << '"name":' + json2.encode(value.name)
	if item := value.title {
		members << '"title":' + json2.encode(item)
	}
	if item := value.description {
		members << '"description":' + json2.encode(item)
	}
	members << '"inputSchema":' + json2.encode(value.input_schema)
	if item := value.output_schema {
		members << '"outputSchema":' + json2.encode(item)
	}
	if item := value.annotations {
		members << '"annotations":' + item.to_json()
	}
	return '{' + members.join(',') + '}'
}

pub struct ToolAnnotations implements IClone {
pub mut:
	title            ?string
	read_only_hint   ?bool
	destructive_hint ?bool
	idempotent_hint  ?bool
	open_world_hint  ?bool
}

pub fn tool_annotations_from_json(source &string) !ToolAnnotations {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ToolAnnotations{}
	if raw := fields['title'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.title = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['readOnlyHint'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.read_only_hint = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	if raw := fields['destructiveHint'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.destructive_hint = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	if raw := fields['idempotentHint'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.idempotent_hint = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	if raw := fields['openWorldHint'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.open_world_hint = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ToolAnnotations) to_json() string {
	mut members := []string{}
	if item := value.title {
		members << '"title":' + json2.encode(item)
	}
	if item := value.read_only_hint {
		members << '"readOnlyHint":' + json2.encode(item)
	}
	if item := value.destructive_hint {
		members << '"destructiveHint":' + json2.encode(item)
	}
	if item := value.idempotent_hint {
		members << '"idempotentHint":' + json2.encode(item)
	}
	if item := value.open_world_hint {
		members << '"openWorldHint":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct Implementation {
pub mut:
	name        string
	title       ?string
	version     string
	description ?string
}

pub fn implementation_from_json(source &string) !Implementation {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := Implementation{}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['title'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.title = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['version'] {
		value := json2.encode(raw)
		result.version = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing version')
	}
	if raw := fields['description'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.description = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &Implementation) to_json() string {
	mut members := []string{}
	members << '"name":' + json2.encode(value.name)
	if item := value.title {
		members << '"title":' + json2.encode(item)
	}
	members << '"version":' + json2.encode(value.version)
	if item := value.description {
		members << '"description":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct Resource {
pub mut:
	uri         Url
	name        string
	title       ?string
	description ?string
	mime_type   ?string
}

pub fn resource_from_json(source &string) !Resource {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := Resource{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['title'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.title = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['description'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.description = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['mimeType'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.mime_type = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &Resource) to_json() string {
	mut members := []string{}
	members << '"uri":' + value.uri.to_json()
	members << '"name":' + json2.encode(value.name)
	if item := value.title {
		members << '"title":' + json2.encode(item)
	}
	if item := value.description {
		members << '"description":' + json2.encode(item)
	}
	if item := value.mime_type {
		members << '"mimeType":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ResourceContents {
pub mut:
	uri       Url
	mime_type ?string
}

pub fn resource_contents_from_json(source &string) !ResourceContents {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourceContents{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	if raw := fields['mimeType'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.mime_type = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ResourceContents) to_json() string {
	mut members := []string{}
	members << '"uri":' + value.uri.to_json()
	if item := value.mime_type {
		members << '"mimeType":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct TextResourceContents {
pub mut:
	uri       Url
	mime_type ?string
	text      string
}

pub fn text_resource_contents_from_json(source &string) !TextResourceContents {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := TextResourceContents{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	if raw := fields['mimeType'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.mime_type = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['text'] {
		value := json2.encode(raw)
		result.text = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing text')
	}
	return result
}

pub fn (value &TextResourceContents) to_json() string {
	mut members := []string{}
	members << '"uri":' + value.uri.to_json()
	if item := value.mime_type {
		members << '"mimeType":' + json2.encode(item)
	}
	members << '"text":' + json2.encode(value.text)
	return '{' + members.join(',') + '}'
}

pub struct BlobResourceContents {
pub mut:
	uri       Url
	mime_type ?string
	blob      string
}

pub fn blob_resource_contents_from_json(source &string) !BlobResourceContents {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := BlobResourceContents{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	if raw := fields['mimeType'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.mime_type = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['blob'] {
		value := json2.encode(raw)
		result.blob = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing blob')
	}
	return result
}

pub fn (value &BlobResourceContents) to_json() string {
	mut members := []string{}
	members << '"uri":' + value.uri.to_json()
	if item := value.mime_type {
		members << '"mimeType":' + json2.encode(item)
	}
	members << '"blob":' + json2.encode(value.blob)
	return '{' + members.join(',') + '}'
}

pub struct ResourceTemplate {
pub mut:
	uri_template string
	name         string
	title        ?string
	description  ?string
	mime_type    ?string
}

pub fn resource_template_from_json(source &string) !ResourceTemplate {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ResourceTemplate{}
	if raw := fields['uriTemplate'] {
		value := json2.encode(raw)
		result.uri_template = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing uriTemplate')
	}
	if raw := fields['name'] {
		value := json2.encode(raw)
		result.name = json2.decode_standard[string](*&value, strict: true)!
	} else {
		return error('missing name')
	}
	if raw := fields['title'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.title = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['description'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.description = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['mimeType'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.mime_type = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ResourceTemplate) to_json() string {
	mut members := []string{}
	members << '"uriTemplate":' + json2.encode(value.uri_template)
	members << '"name":' + json2.encode(value.name)
	if item := value.title {
		members << '"title":' + json2.encode(item)
	}
	if item := value.description {
		members << '"description":' + json2.encode(item)
	}
	if item := value.mime_type {
		members << '"mimeType":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ModelPreferences {
pub mut:
	hints                 ?[]ModelHint
	cost_priority         ?f64
	speed_priority        ?f64
	intelligence_priority ?f64
}

pub fn model_preferences_from_json(source &string) !ModelPreferences {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ModelPreferences{}
	if raw := fields['hints'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.hints = model_hint_array_from_json(&value)!
		}
	}
	if raw := fields['costPriority'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.cost_priority = json2.decode_standard[f64](*&value, strict: true)!
		}
	}
	if raw := fields['speedPriority'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.speed_priority = json2.decode_standard[f64](*&value, strict: true)!
		}
	}
	if raw := fields['intelligencePriority'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.intelligence_priority = json2.decode_standard[f64](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ModelPreferences) to_json() string {
	mut members := []string{}
	if item := value.hints {
		members << '"hints":' + model_hint_array_to_json(&item)
	}
	if item := value.cost_priority {
		members << '"costPriority":' + json2.encode(item)
	}
	if item := value.speed_priority {
		members << '"speedPriority":' + json2.encode(item)
	}
	if item := value.intelligence_priority {
		members << '"intelligencePriority":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ModelHint {
pub mut:
	name ?string
}

pub fn model_hint_from_json(source &string) !ModelHint {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ModelHint{}
	if raw := fields['name'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.name = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ModelHint) to_json() string {
	mut members := []string{}
	if item := value.name {
		members << '"name":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct CancelledParams {
pub mut:
	request_id RequestId
	reason     ?string
}

pub fn cancelled_params_from_json(source &string) !CancelledParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CancelledParams{}
	if raw := fields['requestId'] {
		value := json2.encode(raw)
		result.request_id = request_id_from_json(&value)!
	} else {
		return error('missing requestId')
	}
	if raw := fields['reason'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.reason = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CancelledParams) to_json() string {
	mut members := []string{}
	members << '"requestId":' + value.request_id.to_json()
	if item := value.reason {
		members << '"reason":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ProgressParams {
pub mut:
	progress_token ProgressToken
	progress       f64
	message        ?string
	total          ?f64
	meta           ?map[string]json2.Any
}

pub fn progress_params_from_json(source &string) !ProgressParams {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ProgressParams{}
	if raw := fields['progressToken'] {
		value := json2.encode(raw)
		result.progress_token = progress_token_from_json(&value)!
	} else {
		return error('missing progressToken')
	}
	if raw := fields['progress'] {
		value := json2.encode(raw)
		result.progress = json2.decode_standard[f64](*&value, strict: true)!
	} else {
		return error('missing progress')
	}
	if raw := fields['message'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.message = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['total'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.total = json2.decode_standard[f64](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ProgressParams) to_json() string {
	mut members := []string{}
	members << '"progressToken":' + value.progress_token.to_json()
	members << '"progress":' + json2.encode(value.progress)
	if item := value.message {
		members << '"message":' + json2.encode(item)
	}
	if item := value.total {
		members << '"total":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct Completion {
pub mut:
	values []string
	total  CompletionTotal
}

pub struct CallToolResponse {
pub mut:
	content            []ToolResponseContent
	is_error           ?bool
	meta               ?map[string]json2.Any
	structured_content ?json2.Any
}

pub fn call_tool_response_from_json(source &string) !CallToolResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := CallToolResponse{}
	if raw := fields['content'] {
		value := json2.encode(raw)
		result.content = tool_response_content_array_from_json(&value)!
	} else {
		return error('missing content')
	}
	if raw := fields['isError'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.is_error = json2.decode_standard[bool](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	if raw := fields['structuredContent'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.structured_content = json2.decode_standard[json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &CallToolResponse) to_json() string {
	mut members := []string{}
	members << '"content":' + tool_response_content_array_to_json(&value.content)
	if item := value.is_error {
		members << '"isError":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	if item := value.structured_content {
		members << '"structuredContent":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ListToolsResponse {
pub mut:
	tools       []Tool
	next_cursor ?string
	meta        ?map[string]json2.Any
}

pub fn list_tools_response_from_json(source &string) !ListToolsResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ListToolsResponse{}
	if raw := fields['tools'] {
		value := json2.encode(raw)
		result.tools = tool_array_from_json(&value)!
	} else {
		return error('missing tools')
	}
	if raw := fields['nextCursor'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.next_cursor = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ListToolsResponse) to_json() string {
	mut members := []string{}
	members << '"tools":' + tool_array_to_json(&value.tools)
	if item := value.next_cursor {
		members << '"nextCursor":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ListResourceTemplatesResponse {
pub mut:
	resource_templates []ResourceTemplate
	next_cursor        ?string
	meta               ?map[string]json2.Any
}

pub fn list_resource_templates_response_from_json(source &string) !ListResourceTemplatesResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ListResourceTemplatesResponse{}
	if raw := fields['resourceTemplates'] {
		value := json2.encode(raw)
		result.resource_templates = resource_template_array_from_json(&value)!
	} else {
		return error('missing resourceTemplates')
	}
	if raw := fields['nextCursor'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.next_cursor = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ListResourceTemplatesResponse) to_json() string {
	mut members := []string{}
	members << '"resourceTemplates":' + resource_template_array_to_json(&value.resource_templates)
	if item := value.next_cursor {
		members << '"nextCursor":' + json2.encode(item)
	}
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct ListRootsResponse {
pub mut:
	roots []Root
	meta  ?map[string]json2.Any
}

pub fn list_roots_response_from_json(source &string) !ListRootsResponse {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := ListRootsResponse{}
	if raw := fields['roots'] {
		value := json2.encode(raw)
		result.roots = root_array_from_json(&value)!
	} else {
		return error('missing roots')
	}
	if raw := fields['_meta'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.meta = json2.decode_standard[map[string]json2.Any](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &ListRootsResponse) to_json() string {
	mut members := []string{}
	members << '"roots":' + root_array_to_json(&value.roots)
	if item := value.meta {
		members << '"_meta":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

pub struct Root {
pub mut:
	uri  Url
	name ?string
}

pub fn root_from_json(source &string) !Root {
	fields := json2.decode_standard[map[string]json2.Any](*source, strict: true)!
	mut result := Root{}
	if raw := fields['uri'] {
		value := json2.encode(raw)
		result.uri = url_from_json(&value)!
	} else {
		return error('missing uri')
	}
	if raw := fields['name'] {
		value := json2.encode(raw)
		if value != 'null' {
			result.name = json2.decode_standard[string](*&value, strict: true)!
		}
	}
	return result
}

pub fn (value &Root) to_json() string {
	mut members := []string{}
	members << '"uri":' + value.uri.to_json()
	if item := value.name {
		members << '"name":' + json2.encode(item)
	}
	return '{' + members.join(',') + '}'
}

fn model_hint_array_from_json(source &string) ![]ModelHint {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []ModelHint{}
	for value in values {
		raw := json2.encode(value)
		result << model_hint_from_json(&raw)!
	}
	return result
}

fn model_hint_array_to_json(values &[]ModelHint) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn prompt_array_from_json(source &string) ![]Prompt {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []Prompt{}
	for value in values {
		raw := json2.encode(value)
		result << prompt_from_json(&raw)!
	}
	return result
}

fn prompt_array_to_json(values &[]Prompt) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn prompt_argument_array_from_json(source &string) ![]PromptArgument {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []PromptArgument{}
	for value in values {
		raw := json2.encode(value)
		result << prompt_argument_from_json(&raw)!
	}
	return result
}

fn prompt_argument_array_to_json(values &[]PromptArgument) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn prompt_message_array_from_json(source &string) ![]PromptMessage {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []PromptMessage{}
	for value in values {
		raw := json2.encode(value)
		result << prompt_message_from_json(&raw)!
	}
	return result
}

fn prompt_message_array_to_json(values &[]PromptMessage) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn resource_array_from_json(source &string) ![]Resource {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []Resource{}
	for value in values {
		raw := json2.encode(value)
		result << resource_from_json(&raw)!
	}
	return result
}

fn resource_array_to_json(values &[]Resource) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn resource_contents_type_array_from_json(source &string) ![]ResourceContentsType {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []ResourceContentsType{}
	for value in values {
		raw := json2.encode(value)
		result << resource_contents_type_from_json(&raw)!
	}
	return result
}

fn resource_contents_type_array_to_json(values &[]ResourceContentsType) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn resource_template_array_from_json(source &string) ![]ResourceTemplate {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []ResourceTemplate{}
	for value in values {
		raw := json2.encode(value)
		result << resource_template_from_json(&raw)!
	}
	return result
}

fn resource_template_array_to_json(values &[]ResourceTemplate) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn root_array_from_json(source &string) ![]Root {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []Root{}
	for value in values {
		raw := json2.encode(value)
		result << root_from_json(&raw)!
	}
	return result
}

fn root_array_to_json(values &[]Root) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn sampling_message_array_from_json(source &string) ![]SamplingMessage {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []SamplingMessage{}
	for value in values {
		raw := json2.encode(value)
		result << sampling_message_from_json(&raw)!
	}
	return result
}

fn sampling_message_array_to_json(values &[]SamplingMessage) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn tool_array_from_json(source &string) ![]Tool {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []Tool{}
	for value in values {
		raw := json2.encode(value)
		result << tool_from_json(&raw)!
	}
	return result
}

fn tool_array_to_json(values &[]Tool) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn tool_response_content_array_from_json(source &string) ![]ToolResponseContent {
	values := json2.decode_standard[[]json2.Any](*source, strict: true)!
	mut result := []ToolResponseContent{}
	for value in values {
		raw := json2.encode(value)
		result << tool_response_content_from_json(&raw)!
	}
	return result
}

fn tool_response_content_array_to_json(values &[]ToolResponseContent) string {
	mut result := []string{}
	for value in *values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

pub fn initialize_request() Request[InitializeParams, InitializeResponse] {
	return Request[InitializeParams, InitializeResponse]{ method: 'initialize' }
}

pub fn call_tool_request() Request[CallToolParams, CallToolResponse] {
	return Request[CallToolParams, CallToolResponse]{ method: 'tools/call' }
}

pub fn resources_unsubscribe_request() Request[ResourcesUnsubscribeParams, Unit] {
	return Request[ResourcesUnsubscribeParams, Unit]{ method: 'resources/unsubscribe' }
}

pub fn resources_subscribe_request() Request[ResourcesSubscribeParams, Unit] {
	return Request[ResourcesSubscribeParams, Unit]{ method: 'resources/subscribe' }
}

pub fn resources_read_request() Request[ResourcesReadParams, ResourcesReadResponse] {
	return Request[ResourcesReadParams, ResourcesReadResponse]{ method: 'resources/read' }
}

pub fn resources_list_request() Request[Unit, ResourcesListResponse] {
	return Request[Unit, ResourcesListResponse]{ method: 'resources/list' }
}

pub fn logging_set_level_request() Request[LoggingSetLevelParams, Unit] {
	return Request[LoggingSetLevelParams, Unit]{ method: 'logging/setLevel' }
}

pub fn prompts_get_request() Request[PromptsGetParams, PromptsGetResponse] {
	return Request[PromptsGetParams, PromptsGetResponse]{ method: 'prompts/get' }
}

pub fn prompts_list_request() Request[Unit, PromptsListResponse] {
	return Request[Unit, PromptsListResponse]{ method: 'prompts/list' }
}

pub fn completion_complete_request() Request[CompletionCompleteParams, CompletionCompleteResponse] {
	return Request[CompletionCompleteParams, CompletionCompleteResponse]{ method: 'completion/complete' }
}

pub fn ping_request() Request[Unit, Unit] { return Request[Unit, Unit]{ method: 'ping' } }

pub fn list_tools_request() Request[Unit, ListToolsResponse] {
	return Request[Unit, ListToolsResponse]{ method: 'tools/list' }
}

pub fn list_resource_templates_request() Request[Unit, ListResourceTemplatesResponse] {
	return Request[Unit, ListResourceTemplatesResponse]{ method: 'resources/templates/list' }
}

pub fn list_roots_request() Request[Unit, ListRootsResponse] {
	return Request[Unit, ListRootsResponse]{ method: 'roots/list' }
}

pub fn initialized_notification() Notification[Unit] {
	return Notification[Unit]{ method: 'notifications/initialized' }
}

pub fn progress_notification() Notification[ProgressParams] {
	return Notification[ProgressParams]{ method: 'notifications/progress' }
}

pub fn message_notification() Notification[MessageParams] {
	return Notification[MessageParams]{ method: 'notifications/message' }
}

pub fn cancelled_notification() Notification[CancelledParams] {
	return Notification[CancelledParams]{ method: 'notifications/cancelled' }
}

pub fn resources_updated_notification() Notification[ResourcesUpdatedParams] {
	return Notification[ResourcesUpdatedParams]{ method: 'notifications/resources/updated' }
}

pub fn resources_list_changed_notification() Notification[Unit] {
	return Notification[Unit]{ method: 'notifications/resources/list_changed' }
}

pub fn tools_list_changed_notification() Notification[Unit] {
	return Notification[Unit]{ method: 'notifications/tools/list_changed' }
}

pub fn prompts_list_changed_notification() Notification[Unit] {
	return Notification[Unit]{ method: 'notifications/prompts/list_changed' }
}

pub fn roots_list_changed_notification() Notification[Unit] {
	return Notification[Unit]{ method: 'notifications/roots/list_changed' }
}
