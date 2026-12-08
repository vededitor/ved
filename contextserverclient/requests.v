// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverclient

import sync.arc
import json2

/// Sends a JSON-RPC request to the context server and waits for a response.
/// This function handles serialization, deserialization, timeout, and error handling.
pub fn (client &'a Client) request['a, 'b](method &'b string,params &'b JsonValue,mut host Host) !RequestFuture['a] {
 timeout:=client.request_timeout or {default_request_timeout_ms}
 return client.request_with(method,params,[]arc.Arc[Resource]{},timeout,mut host)
}
pub fn (client &'a Client) request_with['a, 'b](method &'b string,params &'b JsonValue,cancel []arc.Arc[Resource],timeout ?u64,mut host Host) !RequestFuture['a] {
 assert cancel.len<=1
 // AtomicVal uses sequentially consistent operations; no non-atomic access
 // to next is permitted through this shared allocation.
 mut counter:=unsafe { client.counter.get() }
 id:=counter.next.add(1)
 encoded:=Request{id:RequestId(id),method:method,params:params}.encode()
 receiver:=arc.new(ResponseCell{})
 request_id:=RequestId(id);key:=request_id_key(&request_id);registry:=client.responses.get()
 mut registered:=false
 lock registry.data { if registry.data.alive { registry.data.handlers[key]=receiver.clone();registered=true } }
 // The source attempts the send even when handler registration has failed,
 // then propagates the registration error before a send error.
 mut send_error:=?string(none)
 host.try_send(client.outbound.get(),encoded) or { send_error=err.msg() }
 started:=host.monotonic_ms()
 if !registered { return error('server shut down') }
 if message:=send_error { return error("failed to write to context server's stdin: ${message}") }
 return RequestFuture['a]{client:client,receiver:receiver,method:method.clone(),id:id,started:started,timeout:timeout,cancel:cancel}
}
pub fn (mut future RequestFuture['a]) poll['a](mut host Host) RequestPoll {
 if future.done { return RequestPoll{state:.done} }
 cell:=future.receiver.get()
 mut response:='';mut delivered:=false;mut canceled:=false
 rlock cell.data { response=cell.data.response.clone();delivered=cell.data.delivered;canceled=cell.data.canceled }
 if delivered {
  future.done=true
  elapsed:=host.monotonic_ms()-future.started
  log(mut host,'trace','took ${elapsed}ms to receive response to ${future.method} id ${future.id}')
  parsed:=parse_message(&response) or { return failed(err.msg()) }
  if parsed.kind!=.response { return failed('Invalid response') }
  return response_result(&parsed)
 }
 if canceled {
  future.done=true
  last:=future.client.last_error.get()
  lock last.data {
   if message:=owned_option(last.data.error_value) { last.data.error_value=none;return failed(message.clone()) }
  }
  return failed('cancelled')
 }
 if future.cancel.len>0 && host.cancel_ready(future.cancel[0].get()) {
  future.done=true
  method:='notifications/cancelled'
  params:=JsonValue{text:'{"requestId":${future.id}}'}
  future.client.notify(&method,&params,mut host) or { log(mut host,'error',err.msg()) }
  return RequestPoll{state:.ready,error_value:ClientError{kind:.request_canceled,message:RequestCanceled{}.msg()}}
 }
 if timeout:=future.timeout {
  if host.monotonic_ms()-future.started>=timeout {
   future.done=true
   log(mut host,'error','cancelled csp request task for ${future.method} id ${future.id} which took over ${timeout}ms')
   return failed('Context server request timeout')
  }
 }
 return RequestPoll{state:.pending}
}
fn response_result(parsed &ParsedMessage) RequestPoll {
 if problem:=owned_option(parsed.failure) { return failed(problem.message.clone()) }
 if value:=owned_option(parsed.result) { return RequestPoll{state:.ready,result:value} }
 return failed('Invalid response: no result or error')
}
fn failed(message string) RequestPoll { return RequestPoll{state:.ready,error_value:ClientError{message:message}} }
fn owned_option[T](value ?T) ?T { return value }

// Deserialize the ready response into the caller's requested owned type, as
// serde_json::from_str<T> does after the response/error envelope is checked.
pub fn (poll &RequestPoll) deserialize[T]() !T {
 if poll.state!=.ready { return error('request response is not ready') }
 mut problems:=poll_errors(poll)
 if problems.len>0 {
  problem:=problems.pop()
  if problem.kind==.request_canceled { return RequestCanceled{} }
  return error(problem.message.clone())
 }
 mut values:=poll_values(poll)
 if values.len==0 { return error('Invalid response: no result or error') }
 value:=values.pop()
 return json2.decode_standard[T](value.text.clone(),strict:true)
}
fn poll_errors(poll &RequestPoll) []ClientError { if problem:=owned_option(poll.error_value) { return [problem] };return []ClientError{} }
fn poll_values(poll &RequestPoll) []JsonValue { if value:=owned_option(poll.result) { return [value] };return []JsonValue{} }
