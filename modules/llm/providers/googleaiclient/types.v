// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/google_ai/src/google_ai.rs, including its production suffix.
module googleaiclient

import modules.llm.languagemodelcore as core
import modules.llm.providers.openaiclient as wire

pub const api_url = 'https://generativelanguage.googleapis.com'
pub const provider_name = 'Google AI'

pub type GoogleModelMode = core.ModelMode

// An explicit presence bit keeps owned optional strings safe to take or borrow.
pub struct Text implements IClone {
pub mut:
	present bool
	value   string
}

pub fn some_text(value string) Text { return Text{ present: true, value: value } }

pub fn (value &'a Text) borrow['a]() ?&'a string {
	if value.present { return &value.value }
	return none
}

pub enum Task {
	generate_content
	stream_generate_content
	embed_content
	batch_embed_contents
}

pub struct GenerateContentRequest implements Owned {
pub mut:
	model              ModelName
	contents           []Content
	system_instruction ?SystemInstruction
	generation_config  ?GenerationConfig
	safety_settings    ?[]SafetySetting
	tools              ?[]Tool
	tool_config        ?ToolConfig
	/// Resumes a long decode from where a previous response stopped.
	continuation_token Text
}

pub struct GenerateContentResponse implements Owned {
pub mut:
	// Presence is distinct from an API-provided empty candidates array.
	has_candidates  bool
	candidates      []GenerateContentCandidate
	prompt_feedback ?PromptFeedback
	usage_metadata  ?UsageMetadata
}

pub struct GenerateContentCandidate {
pub mut:
	index              ?u64
	// Blocked candidates can omit content entirely.
	content            Content
	finish_reason      Text
	finish_message     Text
	safety_ratings     ?[]SafetyRating
	citation_metadata  ?CitationMetadata
	continuation_token Text
}

pub struct Content {
pub:
	parts []Part
	role  Role = .model
}

pub fn default_content() Content { return Content{ parts: [], role: .model } }

pub struct SystemInstruction {
pub:
	parts []Part
}

pub enum Role {
	user
	model
}

// The required serde adapter uses this exact untagged variant precedence.
pub type Part = FunctionCallPart | FunctionResponsePart | InlineDataPart | TextPart

pub fn is_false(value &bool) bool { return !*value }

pub struct TextPart {
pub:
	text              string
	thought           bool
	thought_signature Text
}

pub struct InlineDataPart {
pub:
	inline_data GenerativeContentBlob
}

pub struct GenerativeContentBlob {
pub:
	mime_type string
	data      string
}

pub struct FunctionCallPart {
pub:
	function_call     FunctionCall
	/// Thought signature returned by the model for function calls.
	/// Only present on the first function call in parallel call scenarios.
	thought_signature Text
}

pub struct FunctionResponsePart {
pub:
	function_response FunctionResponse
}

pub struct CitationSource {
pub:
	start_index ?u64
	end_index   ?u64
	uri         Text
	license     Text
}

pub struct CitationMetadata {
pub:
	/// Omitted by the API when empty.
	citation_sources []CitationSource
}

pub struct PromptFeedback {
pub:
	block_reason         Text
	safety_ratings       ?[]SafetyRating
	block_reason_message Text
}

pub struct UsageMetadata implements Copy {
pub:
	prompt_token_count           ?u64
	cached_content_token_count   ?u64
	candidates_token_count       ?u64
	tool_use_prompt_token_count  ?u64
	thoughts_token_count         ?u64
	total_token_count            ?u64
}

pub struct ThinkingConfig implements Copy {
pub:
	thinking_budget ?u32
	thinking_level  ?ThinkingLevel
	include_thoughts ?bool
}

pub enum ThinkingLevel {
	minimal
	low
	medium
	high
	xhigh
}

pub fn thinking_level_from_effort(value &string) ?ThinkingLevel {
	return match value.to_lower() {
		'minimal' { ThinkingLevel.minimal }
		'low' { ThinkingLevel.low }
		'medium' { ThinkingLevel.medium }
		'high' { ThinkingLevel.high }
		'xhigh' { ThinkingLevel.xhigh }
		else { none }
	}
}

pub fn (level ThinkingLevel) name() string {
	return match level {
		.minimal { 'Minimal' }
		.low { 'Low' }
		.medium { 'Medium' }
		.high { 'High' }
		.xhigh { 'Extra High' }
	}
}

pub fn (level ThinkingLevel) value() string {
	return match level {
		.minimal { 'minimal' }
		.low { 'low' }
		.medium { 'medium' }
		.high { 'high' }
		.xhigh { 'xhigh' }
	}
}

pub struct GenerationConfig {
pub:
	candidate_count   ?u64
	stop_sequences    ?[]string
	max_output_tokens ?u64
	temperature       ?f64
	top_p             ?f64
	top_k             ?u64
	thinking_config   ?ThinkingConfig
}

pub struct SafetySetting implements Copy {
pub:
	category  HarmCategory
	threshold HarmBlockThreshold
}

pub enum HarmCategory {
	unspecified
	derogatory
	toxicity
	violence
	sexual
	medical
	dangerous
	harassment
	hate_speech
	sexually_explicit
	dangerous_content
}

pub enum HarmBlockThreshold {
	unspecified
	block_low_and_above
	block_medium_and_above
	block_only_high
	block_none
}

pub enum HarmProbability {
	unspecified
	negligible
	low
	medium
	high
}

pub struct SafetyRating {
pub:
	/// Preserve provider categories beyond the configurable safety settings.
	category    string
	probability HarmProbability
	blocked     ?bool
}

pub struct FunctionCall {
pub:
	name string
	args wire.JsonValue
	id   Text
}

pub struct FunctionResponse {
pub:
	name     string
	response wire.JsonValue
	id       Text
	parts    []InlineDataPart
}

pub struct Tool {
pub:
	function_declarations []FunctionDeclaration
}

pub struct ToolConfig {
pub:
	function_calling_config FunctionCallingConfig
}

pub struct FunctionCallingConfig {
pub:
	mode                   FunctionCallingMode
	allowed_function_names ?[]string
}

pub enum FunctionCallingMode {
	auto
	any
	none
}

pub struct FunctionDeclaration {
pub:
	name                   string
	description            string
	parameters             ?wire.JsonValue
	parameters_json_schema ?wire.JsonValue
}

pub struct ModelName implements IClone {
pub mut:
	model_id string
}

pub fn (model &ModelName) is_empty() bool { return model.model_id.len == 0 }

// Counterparts of Serializer::serialize_str and String::deserialize are required
// serde primitives; the source-local models/ transformation is implemented here.
pub interface StringSerializer {
mut:
	serialize_string(value &string) !string
	deserialize_string(value &string) !string
}

pub fn (model &ModelName) serialize(mut serializer StringSerializer) !string {
	value := 'models/' + model.model_id
	return serializer.serialize_string(&value)!
}

pub fn deserialize_model_name(value &string, mut serializer StringSerializer) !ModelName {
	name := serializer.deserialize_string(value)!
	if !name.starts_with('models/') {
		return error('Expected model name to begin with models/, got: ${name}')
	}
	return ModelName{ model_id: name[7..] }
}

/// A Gemini model and the request settings Zed uses for it.
pub struct Model implements IClone {
pub:
	id                        string
	display_name              string
	max_input_tokens          u64
	max_output_tokens         ?u64
	mode                      GoogleModelMode
	/// Empty for models that budget thinking by tokens instead of by level.
	supported_thinking_levels []ThinkingLevel
	default_thinking_level    ?ThinkingLevel
}

/// An entry returned by the `models.list` endpoint.
pub struct ListModelEntry {
pub:
	name                         string
	display_name                 Text
	input_token_limit            ?u64
	output_token_limit           ?u64
	supported_generation_methods []string
	thinking                     bool
}

pub struct ModelsPage {
pub:
	models          []ListModelEntry
	next_page_token Text
}

pub struct GoogleErrorEnvelope {
pub:
	error GoogleError
}

pub struct GoogleError {
pub:
	message string
	status  Text
	details []GoogleErrorDetail
}

pub struct GoogleErrorDetail {
pub:
	reason Text
}

// Required typed replacements for the imported serde_json operations. They
// perform only wire encoding/decoding, never filtering, validation or streaming.
pub interface Codecs {
mut:
	encode_request(request &GenerateContentRequest) !string
	decode_response(data &string) !GenerateContentResponse
	decode_models(data &string) !ModelsPage
	decode_error(data &string) !GoogleErrorEnvelope
}
