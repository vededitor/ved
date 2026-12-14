// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekprovider

import modules.llm.providers.openaicompletion as core

pub fn into_deepseek(request core.LanguageModelRequest,model &Model,max_output_tokens ?u64) !Request { return convert_request(&request,model,max_output_tokens) }
fn convert_request(request &core.LanguageModelRequest,model &Model,maximum ?u64) !Request {
 for tool in request.tools { if tool.kind==.custom { return error('DeepSeek does not support custom tools') } }
 for message in request.messages { for content in message.content { if contains_custom_tool_use(&content) { return error('DeepSeek does not support custom tools') } } }
 max_tokens:=effective_max_output_tokens(request,maximum)
 thinking:=deepseek_thinking(model,request.thinking_allowed)
 enabled:=if mode:=thinking {mode.kind==.enabled} else {false}
 mut messages:=[]core.ChatMessage{}
 mut reasoning:='';mut has_reasoning:=false
 for message in request.messages {
  for content in message.content {
   match content.kind {
    .text {
     should_add:=if message.role==.user {!blank(&content.text)} else {content.text.len>0}
     if should_add {
      match message.role {
       .user { add_user_message_content_part(core.ContentPart{text:content.text.clone()},mut messages) }
       .assistant {
        messages<<core.ChatMessage{role:.assistant,content:[core.ContentPart{text:content.text.clone()}],plain_content:true,reasoning_content:if has_reasoning {?string(reasoning.clone())} else {none}}
        reasoning='';has_reasoning=false
       }
       .system { messages<<core.ChatMessage{role:.system,content:[core.ContentPart{text:content.text.clone()}],plain_content:true} }
       else { return error('DeepSeek request contains an unsupported message role') }
      }
     }
    }
    .thinking {
     // Accumulate reasoning content for next assistant message
     reasoning+=content.text;has_reasoning=true
    }
    .redacted_thinking,.compaction,.summary_compaction,.reasoning_effort {}
    .image { if message.role==.user { add_user_message_content_part(core.ContentPart{kind:.image,image_url:image_url(&content.image_source)},mut messages) } }
    .tool_use {
     mut uses:=tool_use_snapshot(&content);if uses.len==0 { return error('tool-use content requires a payload') };use:=uses.pop()
     if use.input_kind!=.json { return error('DeepSeek does not support custom tool calls') }
     parsed:=core.parse_json(&use.input.json_text) or { return error('invalid JSON tool input: ${err.msg()}') }
     call:=core.ChatToolCall{id:use.id.clone(),name:core.shared_text_copy(&use.name),arguments:parsed.json_text.clone()}
     index:=messages.len-1
     if index>=0 && messages[index].role==.assistant { messages[index].tool_calls<<call } else {
      messages<<core.ChatMessage{role:.assistant,content:none,tool_calls:[call],reasoning_content:if has_reasoning {?string(reasoning.clone())} else {none}}
      reasoning='';has_reasoning=false
     }
    }
    .tool_result {
     mut results:=tool_result_snapshot(&content);if results.len==0 { return error('tool-result content requires a payload') };result:=results.pop()
     mut parts:=[]core.ContentPart{}
     for part in result.content {
      if part.kind==.text { parts<<core.ContentPart{text:part.text.clone()} } else if part.kind==.image && model.supports_images() { parts<<core.ContentPart{kind:.image,image_url:image_url(&part.image_source)} }
     }
     plain:=parts.len==1 && parts[0].kind==.text
     messages<<core.ChatMessage{role:.tool,content:parts,plain_content:plain,tool_call_id:result.tool_use_id.clone()}
    }
   }
  }
 }
 mut tools:=[]core.WireTool{}
 for tool in request.tools { if tool.kind!=.function { return error('DeepSeek does not support custom tools') };tools<<core.WireTool{kind:.function,name:tool.name.clone(),description:tool.description.clone(),parameters:tool.input_schema.clone()} }
 choice:=if value:=request.tool_choice {?ToolChoice(match value {.auto {ToolChoice.auto} .any {ToolChoice.required} .none {ToolChoice.none}})} else {none}
 return Request{model:model.id(),messages:messages,max_tokens:max_tokens,temperature:if enabled {none} else {request.temperature},thinking:thinking,reasoning_effort:if enabled {into_deepseek_reasoning_effort(request.thinking_effort)} else {none},tool_choice:choice,tools:tools}
}
pub fn add_user_message_content_part(part core.ContentPart,mut messages []core.ChatMessage) {
 index:=messages.len-1
 if index>=0 && messages[index].role==.user {
  previous:=messages[index].clone();mut parts:=core.chat_message_copy_content_parts(&previous);parts<<part
  messages[index].plain_content=false;messages[index].content=parts.clone()
 } else { plain:=part.kind==.text;messages<<core.ChatMessage{role:.user,content:[part],plain_content:plain} }
}
pub fn deepseek_thinking(model &Model,thinking_allowed bool) ?Thinking { if model.kind==.custom { return none };return Thinking{kind:if thinking_allowed {.enabled} else {.disabled}} }
pub fn into_deepseek_reasoning_effort(effort ?string) ?ReasoningEffort { if value:=effort { return match value {'low' {ReasoningEffort.low} 'high' {ReasoningEffort.high} 'max' {ReasoningEffort.max} else {none}} };return none }
fn effective_max_output_tokens(request &core.LanguageModelRequest,maximum ?u64) ?u64 { if requested:=request.max_output_tokens { if limit:=maximum { return if requested<limit {requested} else {limit} };return requested };return maximum }
fn image_url(source &string) string { return 'data:image/png;base64,${*source}' }
fn blank(text &string) bool { for ch in text.runes() { if ch !in [rune(9),10,11,12,13,32,0x85,0xa0,0x1680,0x2028,0x2029,0x202f,0x205f,0x3000] && !(ch>=0x2000 && ch<=0x200a) { return false } };return true }

fn owned_option[T](value ?T) ?T { return value }

fn contains_custom_tool_use(content &core.Content) bool { mut custom:=false;if use:=owned_option(content.tool_use) { custom=use.input_kind==.text };return custom }
fn tool_use_snapshot(content &core.Content) []core.ToolUse { if use:=owned_option(content.tool_use) { return [use] };return []core.ToolUse{} }
fn tool_result_snapshot(content &core.Content) []core.ToolResult { if result:=owned_option(content.tool_result) { return [result] };return []core.ToolResult{} }
