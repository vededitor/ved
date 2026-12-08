// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelrequest

import sync.arc
import unicode

struct TextStorage {
	value string
}

// SharedText is an actual atomically counted owner, matching Arc<str>/SharedString.
pub struct SharedText implements Owned {
	owner arc.Arc[TextStorage]
}

pub fn shared_text(value string) SharedText { return SharedText{arc.new(TextStorage{value})} }

pub fn (text &SharedText) clone() SharedText { return SharedText{text.owner.clone()} }

pub fn (text &SharedText) text() string { return text.owner.get().value.clone() }

pub fn (text &'a SharedText) borrow['a]() &'a string { return &text.owner.get().value }

pub fn (text &SharedText) strong_count() u64 { return text.owner.strong_count() }

pub struct ImageSize implements Copy {
pub:
	width  int
	height int
}

pub struct LanguageModelImage implements Owned {
pub:
	source SharedText
}

pub fn new_image(source string) LanguageModelImage {
	return LanguageModelImage{shared_text(source)}
}

pub fn empty_image() LanguageModelImage { return new_image('') }

pub fn (image &LanguageModelImage) clone() LanguageModelImage {
	return LanguageModelImage{image.source.clone()}
}

pub fn (image &LanguageModelImage) len() int { return image.source.owner.get().value.len }

pub fn (image &LanguageModelImage) is_empty() bool { return image.len() == 0 }

pub fn (image &LanguageModelImage) to_base64_url() string {
	return 'data:image/png;base64,${image.source.owner.get().value}'
}

pub fn (image &LanguageModelImage) debug() string {
	return 'LanguageModelImage { source: "<${image.len()} bytes>" }'
}

pub struct ToolText implements Owned {
pub:
	text SharedText
}

pub type LanguageModelToolResultContent = ToolText | LanguageModelImage

pub fn content_from_str(value &string) LanguageModelToolResultContent {
	return ToolText{shared_text(value.clone())}
}

pub fn content_from_string(value string) LanguageModelToolResultContent {
	return ToolText{shared_text(value)}
}

pub fn content_from_error(value IError) LanguageModelToolResultContent {
	return ToolText{shared_text(value.msg())}
}

pub fn content_from_image(image LanguageModelImage) LanguageModelToolResultContent { return image }

pub fn (content &LanguageModelToolResultContent) clone() LanguageModelToolResultContent {
	return match content {
		ToolText { ToolText{content.text.clone()} }
		LanguageModelImage { content.clone() }
	}
}

// to_str returns another shared owner, preserving cheap Arc storage sharing.
pub fn (content &LanguageModelToolResultContent) to_str() ?SharedText {
	if content is ToolText { return content.text.clone() }
	return none
}

fn whitespace_only(text &string) bool {
	for character in text.runes() { if !unicode.is_space(character) { return false } }
	return true
}

pub fn (content &LanguageModelToolResultContent) is_empty() bool {
	return match content {
		ToolText { whitespace_only(content.text.borrow()) }
		LanguageModelImage { false }
	}
}

pub struct JsonValue implements Owned, IClone {
pub:
	encoded string = 'null'
}

pub struct LanguageModelToolResult implements Owned {
pub:
	tool_use_id string
	tool_name   SharedText
	is_error    bool
	content     []LanguageModelToolResultContent
	output      ?JsonValue
}

pub fn (result &LanguageModelToolResult) text_contents() string {
	mut buffer := ''
	for index in 0 .. result.content.len {
		part := &result.content[index]
		if part is ToolText { buffer += *part.text.borrow() }
	}
	return buffer
}

pub fn (result &LanguageModelToolResult) is_content_empty() bool {
	for index in 0 .. result.content.len { if !result.content[index].is_empty() { return false } }
	return true
}

pub struct ImageView['a] {
	result &'a LanguageModelToolResult
	index  int
}

pub fn (result &'a LanguageModelToolResult) images['a]() []ImageView['a] {
	mut images := []ImageView['a]{}
	for index in 0 .. result.content.len {
		if result.content[index] is LanguageModelImage { images << ImageView['a]{result, index} }
	}
	return images
}

pub fn (view &ImageView['a]) snapshot['a]() LanguageModelImage {
	part := &view.result.content[view.index]
	if part is LanguageModelImage { return part.clone() }
	panic('image iterator invariant')
}

pub fn (result &LanguageModelToolResult) clone() LanguageModelToolResult {
	mut content := []LanguageModelToolResultContent{}
	for index in 0 .. result.content.len { content << result.content[index].clone() }
	mut output := ?JsonValue(none)
	if value := result.output { output = value.clone() }
	return LanguageModelToolResult{
		tool_use_id: result.tool_use_id.clone()
		tool_name:   result.tool_name.clone()
		is_error:    result.is_error
		content:     content
		output:      output
	}
}

pub enum LanguageModelVendor {
	anthropic
	open_ai
	google
	x_ai
}

pub enum Role {
	user
	assistant
	system
}

pub enum Speed {
	standard
	fast
	ultrafast
}

pub fn (speed Speed) toggle() Speed {
	return if speed == .standard { Speed.fast } else { Speed.standard }
}

pub struct ProviderCompactionState implements Owned {
	provider      string
	format_value  SharedText
	payload_value SharedText
}

pub fn new_provider_state(provider_id string, format string, payload string) ProviderCompactionState {
	return ProviderCompactionState{provider_id, shared_text(format), shared_text(payload)}
}

pub fn (state &'a ProviderCompactionState) provider_id['a]() &'a string { return &state.provider }

pub fn (state &'a ProviderCompactionState) format['a]() &'a string {
	return state.format_value.borrow()
}

pub fn (state &'a ProviderCompactionState) payload['a]() &'a string {
	return state.payload_value.borrow()
}

pub fn (state &ProviderCompactionState) clone() ProviderCompactionState {
	return ProviderCompactionState{state.provider.clone(), state.format_value.clone(), state.payload_value.clone()}
}

pub struct SummaryContext implements Owned {
pub:
	content        SharedText
	provider_state ?ProviderCompactionState
}

pub type CompactedContext = SummaryContext | ProviderCompactionState

pub struct Compaction implements Owned {
pub:
	context CompactedContext
}

pub struct Text implements Owned {
pub:
	text string
}

pub struct Thinking implements Owned {
pub:
	text      string
	signature ?string
}

pub struct RedactedThinking implements Owned {
pub:
	text string
}

pub struct ReasoningEffort implements Owned {
pub:
	model_vendor LanguageModelVendor
	effort       string
}

// Typed placeholders for sibling core/tool-use declarations.
pub struct JsonToolInput implements Owned {
pub:
	value JsonValue
}

pub struct TextToolInput implements Owned {
pub:
	value string
}

pub type LanguageModelToolUseInput = JsonToolInput | TextToolInput

pub struct LanguageModelToolUse implements Owned {
pub:
	id                string
	name              string
	raw_input         string
	input             LanguageModelToolUseInput
	is_input_complete bool
	thought_signature ?string
}

pub type MessageContent = Text
	| Thinking
	| RedactedThinking
	| LanguageModelImage
	| LanguageModelToolUse
	| LanguageModelToolResult
	| Compaction
	| ReasoningEffort

pub fn message_from_string(value string) MessageContent { return Text{value} }

pub fn message_from_str(value &string) MessageContent { return Text{value.clone()} }

pub fn (content &MessageContent) is_empty() bool {
	return match content {
		Text { whitespace_only(&content.text) }
		Thinking { content.signature == none && whitespace_only(&content.text) }
		LanguageModelToolResult { content.is_content_empty() }
		ReasoningEffort { true }
		else { false }
	}
}

pub struct LanguageModelRequestMessage implements Owned {
pub:
	role              Role
	content           []MessageContent
	cache             bool
	reasoning_details ?arc.Arc[JsonValue]
}

pub fn (message &LanguageModelRequestMessage) string_contents() string {
	mut buffer := ''
	for index in 0 .. message.content.len {
		content := &message.content[index]
		match content {
			Text { buffer += content.text }
			Thinking { buffer += content.text }
			LanguageModelToolResult { buffer += content.text_contents() }
			else {}
		}
	}
	return buffer
}

pub fn (message &LanguageModelRequestMessage) contents_empty() bool {
	for index in 0 .. message.content.len { if !message.content[index].is_empty() { return false } }
	return true
}

pub enum LanguageModelCustomToolGrammarSyntax {
	lark
	regex
}

pub struct TextFormat implements Copy {}

pub struct GrammarFormat implements Owned {
pub:
	syntax     LanguageModelCustomToolGrammarSyntax
	definition string
}

pub type LanguageModelCustomToolFormat = TextFormat | GrammarFormat

pub struct FunctionToolInput implements Owned {
pub:
	input_schema        JsonValue
	use_input_streaming bool
}

pub struct CustomToolInput implements Owned {
pub:
	format ?LanguageModelCustomToolFormat
}

pub type LanguageModelRequestToolInput = FunctionToolInput | CustomToolInput

pub struct LanguageModelRequestTool implements Owned {
pub:
	name        string
	description string
	input       LanguageModelRequestToolInput
}

pub fn function_tool(name string, description string, input_schema JsonValue, use_input_streaming bool) LanguageModelRequestTool {
	return LanguageModelRequestTool{name, description, FunctionToolInput{input_schema, use_input_streaming}}
}

pub enum LanguageModelToolChoice {
	auto
	any
	none
}

pub enum CompletionIntent {
	user_prompt
	subagent
	tool_results
	thread_summarization
	thread_context_summarization
	create_file
	edit_file
	inline_assist
	terminal_inline_assist
	generate_git_commit_message
}

pub struct LanguageModelRequest implements Owned {
pub:
	thread_id         ?string
	prompt_cache_key  ?string
	prompt_id         ?string
	intent            ?CompletionIntent
	messages          []LanguageModelRequestMessage
	tools             []LanguageModelRequestTool
	tool_choice       ?LanguageModelToolChoice
	stop              []string
	temperature       ?f32
	thinking_allowed  bool
	thinking_effort   ?string
	speed             ?Speed
	compact_at_tokens ?u64
	max_output_tokens ?u64
}

pub fn (request &LanguageModelRequest) effective_max_output_tokens(model_maximum ?u64) ?u64 {
	if requested := request.max_output_tokens {
		if maximum := model_maximum { return if requested < maximum { requested } else { maximum } }
		return requested
	}
	return model_maximum
}

pub fn (request &LanguageModelRequest) contains_custom_tool_input() bool {
	for index in 0 .. request.tools.len {
		if request.tools[index].input is CustomToolInput { return true }
	}
	for message_index in 0 .. request.messages.len {
		message := &request.messages[message_index]
		for content_index in 0 .. message.content.len {
			content := &message.content[content_index]
			if content is LanguageModelToolUse {
				if content.input is TextToolInput { return true }
			}
		}
	}
	return false
}
