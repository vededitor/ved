// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverclient

import sync.arc

/// Handles input from the server's stdout.
///
/// This function continuously reads lines from the provided stdout stream,
/// parses them as JSON-RPC responses or notifications, and dispatches them
/// to the appropriate handlers. It processes both responses (which are matched
/// to pending requests) and notifications (which trigger registered handlers).
pub fn (mut job InputJob) handle_input(mut host Host) PollState {
 if job.ended { return .done }
 for {
  incoming:=host.receive(job.transport.get())
  match incoming.state {
   .pending { return .pending }
   .done { host.yield_now();job.ended=true;return .done }
   .ready {
    log(mut host,'trace','recv: ${incoming.message}')
    parsed:=parse_message(&incoming.message) or { log(mut host,'error','Unhandled JSON from context_server: ${incoming.message}');continue }
    match parsed.kind {
     .request {
      cell:=job.requests.get()
      lock cell.data { if parsed.method in cell.data.handlers { cell.data.handlers[parsed.method].call(copy_id(&parsed.id),&parsed.params,job.app.clone()) } }
     }
     .response {
      key:=request_id_key(&parsed.id);registry:=job.responses.get()
      mut deliveries:=[]arc.Arc[ResponseCell]{}
      lock registry.data {
       if registry.data.alive && key in registry.data.handlers {
        deliveries<<registry.data.handlers[key].clone();registry.data.handlers.delete(key)
       }
      }
      for response in deliveries { cell:=response.get();lock cell.data { cell.data.response=incoming.message.clone();cell.data.delivered=true } }
     }
     .notification { cell:=job.subscriptions.get();lock cell.data { cell.data.notify(&parsed.method,parsed.params.clone(),&job.app) } }
     .unhandled { log(mut host,'error','Unhandled JSON from context_server: ${incoming.message}') }
    }
   }
  }
 }
 return .done
}
/// Handles the stderr output from the context server.
/// Continuously reads and logs any error messages from the server.
pub fn (mut job ErrorJob) handle_err(mut host Host) PollState {
 if job.ended { return .done }
 for {
  incoming:=host.receive_err(job.transport.get())
  match incoming.state {
   .pending { return .pending }
   .done { job.ended=true;return .done }
   .ready { log(mut host,'debug','context server stderr: ${trim_whitespace(&incoming.message)}') }
  }
 }
 return .done
}
/// Handles the output to the context server's stdin.
/// This function continuously receives messages from the outbound channel,
/// writes them to the server's stdin, and manages the lifecycle of response handlers.
pub fn (mut job OutputJob) handle_output(mut host Host) PollState {
 if job.ended { return .done }
 for {
  outgoing:=host.receive_outbound(job.receiver.get())
  match outgoing.state {
   .pending { return .pending }
   .done { job.finish();return .done }
   .ready {
    log(mut host,'trace','outgoing message: ${outgoing.message}')
    host.send(job.transport.get(),outgoing.message.clone()) or {
     log(mut host,'debug','transport send failed: ${err.msg()}')
     cell:=job.last_error.get();lock cell.data { cell.data.error_value=err.msg() }
     job.finish();return .done
    }
   }
  }
 }
 return .done
}
fn clear_responses(registry &ResponseRegistry) {
 mut receivers:=[]arc.Arc[ResponseCell]{}
 lock registry.data {
  if registry.data.alive {
   for _,response in registry.data.handlers { receivers<<response.clone() }
   registry.data.handlers.clear();registry.data.alive=false
  }
 }
 for response in receivers { cell:=response.get();lock cell.data { cell.data.canceled=true } }
}
fn (mut job OutputJob) finish() {
 if job.ended { return }
 clear_responses(job.responses.get())
 for job.signal.len>0 { signal:=job.signal.pop();drop_owned(signal) }
 job.ended=true
}
pub fn (mut job OutputJob) drop() { job.finish() }
fn copy_id(id &RequestId) RequestId { return match id { int {int(id)} string {id.clone()} } }
fn trim_whitespace(value &string) string {
 chars:=value.runes();mut first:=0;mut last:=chars.len
 for first<last && whitespace(chars[first]) { first++ }
 for last>first && whitespace(chars[last-1]) { last-- }
 return chars[first..last].string()
}
fn whitespace(ch rune) bool { return ch in [rune(9),10,11,12,13,32,0x85,0xa0,0x1680,0x2028,0x2029,0x202f,0x205f,0x3000] || (ch>=0x2000 && ch<=0x200a) }
