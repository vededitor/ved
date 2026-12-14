// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelapi

import sync
import sync.arc

pub const background_stream_buffer_size = 32
pub struct TokenUsage {pub: input_tokens u64 output_tokens u64 cache_creation_input_tokens u64 cache_read_input_tokens u64}
pub struct UsageCell implements Drop {
mut:
 mutex &sync.Mutex = sync.new_mutex()
 value TokenUsage
}
fn (cell &UsageCell) read() TokenUsage {
 // Rust Arc<Mutex<T>> uses interior mutability. The unsafe reborrow below is
 // confined to this mutex-guarded cell and never exposes a mutable reference.
 mut locked:=unsafe{&UsageCell(cell)}
 locked.mutex.lock()
 defer{locked.mutex.unlock()}
 return locked.value
}
fn (cell &UsageCell) write(value TokenUsage){
 mut locked:=unsafe{&UsageCell(cell)}
 locked.mutex.lock()
 defer{locked.mutex.unlock()}
 locked.value=value
}
@[markused]
fn (mut cell UsageCell) drop(){cell.mutex.destroy();unsafe{free(cell.mutex)}}
pub struct Usage implements Owned,IClone,Drop {owner arc.Arc[UsageCell] @[required]}
pub fn new_usage() Usage{return Usage{owner:arc.new(UsageCell{})}}
pub fn (usage &Usage) read() TokenUsage{return usage.owner.get().read()}
pub fn (usage &Usage) clone() Usage{return Usage{owner:usage.owner.clone()}}
fn (usage &Usage) write(value TokenUsage){usage.owner.get().write(value)}
@[markused]
fn (mut usage Usage) drop(){usage.owner.drop()}

pub enum EventKind {queued started start_message text thinking redacted_thinking reasoning_details input_transformations stop tool_use tool_use_json_parse_error compaction usage_update}
pub struct ToolUse implements IClone {pub: id string name string input string is_input_complete bool}
pub struct CompletionEvent implements IClone {pub: kind EventKind text string message_id string usage TokenUsage tool_use ?ToolUse}
pub struct EventOption {pub: event ?CompletionEvent}
// next awaits one imported stream poll; the native scheduler drives readiness.
// Ownership of the actual future and provider is carried by the lease.
pub struct CompletionStream implements Owned,Drop {
mut:
 owner Handle @[required]
 next_fn fn (&Handle) !EventOption @[required]
 ended bool
}
pub fn completion_stream(owner Handle,next_fn fn (&Handle) !EventOption) CompletionStream{return CompletionStream{owner:owner,next_fn:next_fn}}
pub fn (mut events CompletionStream) next() !EventOption {
 if events.ended{return EventOption{}}
 result:=events.next_fn(&events.owner)!
 if result.event==none{events.ended=true}
 return result
}
@[markused]
pub fn (mut events CompletionStream) drop(){events.owner.drop()}
fn empty_next(_ &Handle) !EventOption{return EventOption{}}
pub fn empty_stream() CompletionStream{return completion_stream(handle(0,ignore_release),empty_next)}
pub struct TextOption {pub: text ?string}
pub struct LanguageModelTextStream implements Owned {
pub:
 message_id ?string
 last_token_usage Usage @[required]
mut:
 stream CompletionStream @[required]
 first_item_text ?string
}
pub fn default_text_stream() LanguageModelTextStream{return LanguageModelTextStream{stream:empty_stream(),last_token_usage:new_usage()}}
pub fn text_stream(source CompletionStream) LanguageModelTextStream {
 mut events:=source
 mut message_id:=?string(none)
 mut first_text:=?string(none)
 // The upstream adapter consumes one first event before filtering the tail.
 // A first error/usage/non-text event is intentionally discarded by `_ => ()`.
 if first:=events.next(){if event:=first.event{if event.kind==.start_message{message_id=event.message_id.clone()}else if event.kind==.text{first_text=event.text.clone()}}}
 return LanguageModelTextStream{message_id:message_id,first_item_text:first_text,stream:events,last_token_usage:new_usage()}
}
pub fn (mut text LanguageModelTextStream) next() !TextOption {
 if value:=text.first_item_text {out:=value.clone();text.first_item_text=none;return TextOption{text:out}}
 for {
  result:=text.stream.next()!
  event:=result.event or{return TextOption{}}
  match event.kind {
   .text{return TextOption{text:event.text.clone()}}
   .usage_update{text.last_token_usage.write(event.usage)}
   .queued,.started,.start_message,.thinking,.redacted_thinking,.reasoning_details,.input_transformations,.stop,.tool_use,.tool_use_json_parse_error,.compaction{}
  }
 }
 return TextOption{}
}
pub fn first_complete_tool(mut events CompletionStream) !ToolUse {
 for {
  result:=events.next()!
  event:=result.event or {return error('Stream ended without receiving a complete tool use')}
  if event.kind==.tool_use {if tool:=event.tool_use{if tool.is_input_complete{return tool.clone()}}}
 }
 return error('Stream ended without receiving a complete tool use')
}

// `futures::channel::mpsc` parks a full sender behind a `std` mutex that the
// receiver also locks, which traps when the receiver polls on the browser's
// main thread.
// The typed executor boundary must supply a bounded asynchronous channel. It
// receives the translated relay loop and retains its task until the receiving
// stream is dropped. Send failure closes the producer immediately.
pub interface BackgroundSink {
mut:
 send(event CompletionEvent) bool
 fail(message string) bool
 close()
}
pub struct BackgroundRelay implements Owned {mut: events CompletionStream @[required]}
pub fn (mut relay BackgroundRelay) run(mut sink BackgroundSink) {
 for {
  result:=relay.events.next() or {if !sink.fail(err.msg()){return};continue}
  event:=result.event or {sink.close();return}
  if !sink.send(event){return}
 }
}
pub interface BackgroundExecutor {
mut:
 spawn_relay(relay BackgroundRelay,capacity int) CompletionStream
}
pub fn stream_in_background(events CompletionStream,mut executor BackgroundExecutor) CompletionStream {
 return executor.spawn_relay(BackgroundRelay{events:events},background_stream_buffer_size)
}

// The source helper is generic over every Send output, including result items.
// This representation keeps the output untouched while the imported executor
// supplies its platform-specific channel and task implementation.
pub struct ValueOption[T] {pub mut: values []T}
pub struct ValueStream[T] implements Owned,Drop {mut: owner Handle @[required] next_fn fn (&Handle) ValueOption[T] @[required]}
pub fn value_stream[T](owner Handle,next_fn fn (&Handle) ValueOption[T]) ValueStream[T]{return ValueStream[T]{owner:owner,next_fn:next_fn}}
@[markused]
pub fn (mut stream ValueStream[T]) drop[T](){stream.owner.drop()}
pub struct ValueSink[T] implements Owned {pub: owner Handle @[required] send fn (&Handle,T) bool @[required] close fn (&Handle) @[required]}
pub struct ValueRelay[T] implements Owned {mut: source ValueStream[T] @[required]}
pub fn (mut relay ValueRelay[T]) run[T](sink &ValueSink[T]){
 for {mut item:=relay.source.next_fn(&relay.source.owner);if item.values.len==0{sink.close(&sink.owner);return};assert item.values.len==1;if !sink.send(&sink.owner,item.values.pop()){return}}
}
pub struct ValueExecutor[T] {pub: spawn_relay fn (ValueRelay[T],int) ValueStream[T] @[required]}
pub fn stream_values_in_background[T](events ValueStream[T],executor &ValueExecutor[T]) ValueStream[T]{return executor.spawn_relay(ValueRelay[T]{source:events},background_stream_buffer_size)}
