// SPDX-License-Identifier: GPL-3.0-or-later
module openaiprovider

import modules.llm.providers.openaiclient as wire
import modules.llm.providers.openaicompletion as completion

pub fn open_ai_reasoning_effort_is_supported(effort wire.ReasoningEffort) bool { return effort!=.none }
pub fn default_thinking_reasoning_effort(model &wire.Model) ?wire.ReasoningEffort {
 if effort:=model.reasoning_effort() { if open_ai_reasoning_effort_is_supported(effort) { return effort } }
 efforts:=model.supported_reasoning_efforts()
 if wire.ReasoningEffort.medium in efforts { return wire.ReasoningEffort.medium }
 for effort in efforts { if open_ai_reasoning_effort_is_supported(effort) { return effort } }
 return none
}
pub fn supports_selectable_thinking_effort(model &wire.Model) bool {
 if !model.uses_responses_api() { return false }
 for effort in model.supported_reasoning_efforts() { if open_ai_reasoning_effort_is_supported(effort) { return true } }
 return false
}
pub fn supported_thinking_effort_levels(model &wire.Model) []EffortLevel {
 if !supports_selectable_thinking_effort(model) { return []EffortLevel{} }
 default_effort:=default_thinking_reasoning_effort(model)
 mut result:=[]EffortLevel{}
 for effort in model.supported_reasoning_efforts() {
  if !open_ai_reasoning_effort_is_supported(effort) { continue }
  result<<EffortLevel{name:effort_label(effort),value:effort.str(),is_default:?wire.ReasoningEffort(effort)==default_effort}
 }
 return result
}
fn effort_label(effort wire.ReasoningEffort) string { return match effort { .none {'None'} .minimal {'Minimal'} .low {'Low'} .medium {'Medium'} .high {'High'} .xhigh {'Extra High'} .max {'Max'} } }
fn parse_effort(raw &string) ?wire.ReasoningEffort { return match *raw { 'none' {wire.ReasoningEffort.none} 'minimal' {wire.ReasoningEffort.minimal} 'low' {wire.ReasoningEffort.low} 'medium' {wire.ReasoningEffort.medium} 'high' {wire.ReasoningEffort.high} 'xhigh' {wire.ReasoningEffort.xhigh} 'max' {wire.ReasoningEffort.max} else {none} } }
pub fn normalize_open_ai_response_thinking_effort(request completion.LanguageModelRequest,model &wire.Model) completion.LanguageModelRequest {
 return normalize_borrowed(&request,model)
}
fn normalize_borrowed(request &completion.LanguageModelRequest,model &wire.Model) completion.LanguageModelRequest {
 mut accepted:=false
 if text:=request.thinking_effort {
  if effort:=parse_effort(&text) { accepted=open_ai_reasoning_effort_is_supported(effort) && effort in model.supported_reasoning_efforts() }
 }
 return rebuild_request(request,request.speed,if accepted { clone_optional(request.thinking_effort) } else { none })
}
fn rebuild_request(request &completion.LanguageModelRequest,speed ?completion.Speed,effort ?string) completion.LanguageModelRequest {
 return completion.LanguageModelRequest{thread_id:clone_optional(request.thread_id),prompt_cache_key:clone_optional(request.prompt_cache_key),prompt_id:clone_optional(request.prompt_id),intent:clone_optional(request.intent),messages:request.messages.clone(),tools:request.tools.clone(),tool_choice:request.tool_choice,stop:request.stop.clone(),temperature:request.temperature,thinking_allowed:request.thinking_allowed,thinking_effort:effort,speed:speed,compact_at_tokens:request.compact_at_tokens,max_output_tokens:request.max_output_tokens}
}
fn filtered_request(request completion.LanguageModelRequest,model &LanguageModel) completion.LanguageModelRequest {
 mut speed:=?completion.Speed(none)
 if value:=request.speed { if model.supports_speed(&value) { speed=value } }
 return rebuild_request(&request,speed,clone_optional(request.thinking_effort))
}
fn completion_effort(value ?wire.ReasoningEffort) ?completion.ReasoningEffort {
 if effort:=value { return match effort { .none {completion.ReasoningEffort.none} .minimal {completion.ReasoningEffort.minimal} .low {completion.ReasoningEffort.low} .medium {completion.ReasoningEffort.medium} .high {completion.ReasoningEffort.high} .xhigh {completion.ReasoningEffort.xhigh} .max {completion.ReasoningEffort.max} } }
 return none
}
fn response_request(request completion.LanguageModelRequest,model &wire.Model) !completion.ResponseRequest {
 normalized:=normalize_open_ai_response_thinking_effort(request,model)
 id:=model.id()
 return completion.into_open_ai_response(normalized,&id,model.supports_parallel_tool_calls(),model.supports_prompt_cache_key(),model.max_output_tokens(),completion_effort(default_thinking_reasoning_effort(model)),wire.ReasoningEffort.none in model.supported_reasoning_efforts(),&provider_id)
}
