// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekprovider

import modules.llm.providers.openaicompletion as core
import sync.arc

struct RawToolCall implements IClone { mut: id string name string arguments string }
pub struct DeepSeekEventMapper implements Owned { mut: tool_calls_by_index map[int]RawToolCall adapters core.CompletionAdapters }
pub fn new_mapper() DeepSeekEventMapper { return DeepSeekEventMapper{} }
pub fn new_mapper_with_adapters(adapters core.CompletionAdapters) DeepSeekEventMapper { return DeepSeekEventMapper{adapters:adapters} }
fn success(event core.CompletionEvent) core.CompletionResult { return core.CompletionResult{event:event} }
fn failure(message string) core.CompletionResult { return core.CompletionResult{error_value:core.CompletionError{message:message}} }
pub fn (mut mapper DeepSeekEventMapper) map_event(event StreamResponse) []core.CompletionResult { return map_borrowed_event(mut mapper,&event) }
fn map_borrowed_event(mut mapper DeepSeekEventMapper,event &StreamResponse) []core.CompletionResult {
 if event.choices.len==0 { return [failure('Response contained no choices')] }
 choice:=&event.choices[0]
 mut events:=[]core.CompletionResult{}
 if text:=choice.delta.content { if text.len>0 { events<<success(core.CompletionEvent{kind:.text,text:text.clone()}) } }
 if text:=choice.delta.reasoning_content { events<<success(core.CompletionEvent{kind:.thinking,text:text.clone()}) }
 for delta in choice.delta.tool_calls {
  mut entry:=if old:=mapper.tool_calls_by_index[delta.index] {old.clone()} else {RawToolCall{}}
  apply_delta(mut entry,&delta)
  if entry.id.len>0 && entry.name.len>0 {
   if repaired:=mapper.adapters.fix_streamed_json(&entry.arguments) {
    if input:=core.parse_json(&repaired) { events<<success(core.CompletionEvent{kind:.tool_use,tool_use:core.ToolUse{id:entry.id.clone(),name:core.shared_text(entry.name.clone()),is_input_complete:false,input:input,raw_input:entry.arguments.clone()}}) }
   }
  }
  mapper.tool_calls_by_index[delta.index]=entry
 }
 if usage:=event.usage { events<<success(core.CompletionEvent{kind:.usage_update,usage:core.TokenUsage{input_tokens:usage.prompt_tokens,output_tokens:usage.completion_tokens}}) }
 if reason:=choice.finish_reason {
  match reason {
   'stop' { events<<success(core.CompletionEvent{kind:.stop,stop_reason:core.StopReason{kind:.end_turn}}) }
   'tool_calls' {
    calls:=mapper.tool_calls_by_index.values().clone();mapper.tool_calls_by_index.clear()
    for call in calls {
     if input:=mapper.adapters.parse_tool_arguments(&call.arguments) { events<<success(core.CompletionEvent{kind:.tool_use,tool_use:core.ToolUse{id:call.id.clone(),name:core.shared_text(call.name.clone()),is_input_complete:true,input:input,raw_input:call.arguments.clone()}}) } else {
      events<<success(core.CompletionEvent{kind:.tool_use_json_parse_error,id:call.id.clone(),tool_name:core.shared_text(call.name.clone()),raw_input:core.shared_text(call.arguments.clone()),json_parse_error:err.msg()})
     }
    }
    events<<success(core.CompletionEvent{kind:.stop,stop_reason:core.StopReason{kind:.tool_use}})
   }
   else { eprintln('Unexpected DeepSeek stop_reason: ${reason}');events<<success(core.CompletionEvent{kind:.stop,stop_reason:core.StopReason{kind:.end_turn}}) }
  }
 }
 return events
}
pub struct MappedStream implements Owned {
 source arc.Arc[Resource]
 permit arc.Arc[Resource]
mut:
 mapper DeepSeekEventMapper
 queued []core.CompletionResult
 ended bool
}
pub fn (mapper DeepSeekEventMapper) map_stream(source arc.Arc[Resource],permit arc.Arc[Resource]) MappedStream { return MappedStream{mapper:mapper,source:source,permit:permit} }
pub fn (mut stream MappedStream) poll(mut host Host) core.CompletionPoll {
 for {
  if stream.queued.len>0 { result:=stream.queued[0].clone();stream.queued.delete(0);return core.CompletionPoll{state:.ready,result:result} }
  if stream.ended { return core.CompletionPoll{state:.done} }
  incoming:=host.poll_stream(stream.source.get())
  match incoming.state {
   .pending { return core.CompletionPoll{state:.pending} }
   .done { stream.ended=true;return core.CompletionPoll{state:.done} }
   .ready { stream.queued=map_poll(mut stream.mapper,&incoming) }
  }
 }
 return core.CompletionPoll{state:.done}
}
fn map_poll(mut mapper DeepSeekEventMapper,incoming &SourcePoll) []core.CompletionResult {
 if problem:=incoming.error_value { return [core.CompletionResult{error_value:problem.clone()}] }
 if event:=incoming.event { return mapper.map_event(event.clone()) }
 return [failure('DeepSeek source returned Ready without an event or error')]
}

fn apply_delta(mut entry RawToolCall,delta &ToolCallChunk) { if id:=delta.id { entry.id=id.clone() };if function:=owned_option(delta.function) { apply_function(mut entry,&function) } }
fn apply_function(mut entry RawToolCall,function &FunctionChunk) { if name:=function.name { entry.name=name.clone() };if arguments:=function.arguments { entry.arguments+=arguments } }
