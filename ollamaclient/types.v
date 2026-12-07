// SPDX-License-Identifier: GPL-3.0-or-later
module ollamaclient

pub const ollama_api_url = 'http://localhost:11434'

// The sibling settings_content::KeepAlive is an untagged seconds/duration value.
pub type KeepAlive = i64 | string
pub type ThinkingValue = bool | string
pub struct Thinking implements IClone {
pub:
	values []ThinkingValue
	default_value ThinkingValue
}

pub struct Model implements IClone {
pub:
	name string
	display_name_override string
	has_display_name bool
	max_tokens u64
	keep_alive ?KeepAlive
	supports_tools ?bool
	supports_vision ?bool
	supports_thinking ?bool
	thinking ?Thinking
	disabled ?string
}

fn get_max_tokens(_ &string) u64 { return 4096 }

pub fn new_model(name &string, max_tokens ?u64, supports_tools ?bool, supports_vision ?bool, supports_thinking ?bool, thinking ?Thinking) Model {
	return Model{
		name: name.clone()
		display_name_override: if name.ends_with(':latest') { name[..name.len - 7] } else { '' }
		has_display_name: name.ends_with(':latest')
		max_tokens: max_tokens or { get_max_tokens(name) }
		keep_alive: KeepAlive(i64(-1))
		supports_tools: supports_tools
		supports_vision: supports_vision
		supports_thinking: supports_thinking
		thinking: thinking
	}
}

pub fn new_disabled(name &string, reason string) Model {
	return Model{
		name: name.clone()
		display_name_override: if name.ends_with(':latest') { name[..name.len - 7] } else { '' }
		has_display_name: name.ends_with(':latest')
		max_tokens: get_max_tokens(name)
		keep_alive: KeepAlive(i64(-1))
		disabled: reason
	}
}

pub fn (model &'a Model) id['a]() &'a string { return &model.name }
pub fn (model &'a Model) display_name['a]() &'a string {
	if model.has_display_name { return &model.display_name_override }
	return &model.name
}
pub fn (model &Model) max_token_count() u64 { return model.max_tokens }

pub enum Role { assistant user system tool }
// A tagged record represents the Rust enum. Fields irrelevant to its role are
// omitted by encode_message; required role-specific fields are checked on decode.
pub struct ChatMessage implements IClone {
pub:
	role Role
	content string
	tool_calls ?[]OllamaToolCall
	images ?[]string
	thinking ?string
	tool_name string
}
pub struct OllamaToolCall implements IClone {
pub:
	id string
	function OllamaFunctionCall
}
pub struct OllamaFunctionCall implements IClone {
pub:
	name string
	arguments JsonValue
}
pub struct OllamaFunctionTool implements IClone {
pub:
	name string
	description ?string
	parameters ?JsonValue
}
pub struct OllamaTool implements IClone { pub: function OllamaFunctionTool }
// JsonValue owns validated arbitrary JSON. It preserves numeric/string payloads
// while the missing serde_json dependency is represented by V's json2 parser.
pub struct JsonValue implements IClone { pub: raw string }

pub struct ChatRequest {
pub:
	model string
	messages []ChatMessage
	stream bool
	keep_alive KeepAlive = i64(-1)
	options ?ChatOptions
	tools []OllamaTool
	think ?ThinkingValue
}

// https://github.com/ollama/ollama/blob/main/docs/modelfile.md#valid-parameters-and-values
pub struct ChatOptions implements IClone {
pub:
	num_ctx ?u64
	num_predict ?i64
	stop ?[]string
	temperature ?f32
	top_p ?f32
}
pub struct ChatResponseDelta {
pub:
	model string
	created_at string
	message ChatMessage
	done_reason ?string
	done bool
	prompt_eval_count ?u64
	eval_count ?u64
}
pub struct LocalModelsResponse { pub: models []LocalModelListing @[required] }
pub struct LocalModelListing implements IClone {
pub:
	name string @[required]
	modified_at string @[required]
	size u64 @[required]
	digest string @[required]
	details ModelDetails @[required]
}
pub struct ModelDetails implements IClone {
pub:
	format string @[required]
	family string @[required]
	families ?[]string
	parameter_size string @[required]
	quantization_level string @[required]
}
pub struct ModelShow {
pub:
	capabilities []string
	context_length ?u64
	architecture ?string
	thinking ?Thinking
}

pub fn (model &ModelShow) supports_tools() bool {
	// .contains expects &String, which would require an additional allocation
	for value in model.capabilities { if value == 'tools' { return true } }
	return false
}
pub fn (model &ModelShow) supports_vision() bool {
	for value in model.capabilities { if value == 'vision' { return true } }
	return false
}
pub fn (model &ModelShow) supports_thinking() bool {
	for value in model.capabilities { if value == 'thinking' { return true } }
	return false
}
