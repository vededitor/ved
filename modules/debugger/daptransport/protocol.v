// SPDX-License-Identifier: GPL-3.0-or-later
module daptransport

import json2
import encoding.utf8
import strconv

pub struct Message implements IClone {
pub:
 seq u64
 kind string @[json: 'type']
 command string
 event string
 request_seq u64
 success bool
 message ?string
 body ?string @[raw]
 arguments ?string @[raw]
}
struct AdapterErrorMessage {
 format string
 variables map[string]json2.Any
}
struct ErrorResponse {
 error ?AdapterErrorMessage
}

pub fn decode_message(text &string) !Message {
 value := json2.decode[Message](*text, strict: true) or {
  return error('deserializing server message: ${err}')
 }
 if value.kind !in ['request', 'response', 'event'] {
  return error('deserializing server message: unknown message type ${value.kind}')
 }
 return value
}

pub fn encode_message(value &Message) !string {
 if value.kind !in ['request', 'response', 'event'] { return error('unknown DAP message type') }
 mut out := '{"seq":${value.seq},"type":${json2.encode(value.kind)}'
 if value.kind in ['request', 'response'] { out += ',"command":${json2.encode(value.command)}' }
 if value.kind == 'event' { out += ',"event":${json2.encode(value.event)}' }
 if value.kind == 'response' {
  out += ',"request_seq":${value.request_seq},"success":${value.success}'
  if message := value.message { out += ',"message":${json2.encode(message)}' }
 }
 if body := value.body {
  _ = json2.parse(body)!
  out += ',"body":${body}'
 }
 if arguments := value.arguments {
  _ = json2.parse(arguments)!
  out += ',"arguments":${arguments}'
 }
 return out + '}'
}

pub fn build_rpc_message(message string) string {
 return 'Content-Length: ${message.len}\r\n\r\n${message}'
}

pub fn interpolate_message(format string, variables &map[string]json2.Any) string {
 mut out := ''
 mut position := 0
 for position < format.len {
  relative := format[position..].index('{') or {
   out += format[position..]
   break
  }
  begin := position + relative
  out += format[position..begin]
  end_relative := format[begin..].index('}') or {
   out += format[begin..]
   break
  }
  end := begin + end_relative
  name := format[begin + 1..end]
  if name.len == 0 || name.contains('{') {
   out += format[begin..end + 1]
  } else if value := (*variables)[name] {
   if value is string { out += value } else { out += json2.encode(value) }
  } else {
   out += format[begin..end + 1]
  }
  position = end + 1
 }
 return out
}

pub fn process_response(response Message) !Message {
 if response.success { return response }
 if body := response.body {
  if payload := json2.decode[ErrorResponse](body, strict: true) {
   if details := payload.error {
    return error(interpolate_message(details.format.clone(), &details.variables))
   }
  }
 }
 if message := response.message { return error(message.clone()) }
 return error('Received error response from adapter. Response: ${encode_message(&response) or { "invalid response" }}')
}

pub fn log_adapter_line(handlers &[]LogHandler, kind IoKind, line &string) {
 entry := LogEntry{ kind: .adapter, io: kind, message: line.clone() }
 for i in 0 .. handlers.len {
  if handlers[i].kind == .adapter { handlers[i].callback(&entry) }
 }
}

fn log_rpc(handlers &[]LogHandler, kind IoKind, message &[]Message, text &string) {
 mut command := ?string(none)
 if message.len > 0 && message[0].kind in ['request', 'response'] { command = message[0].command.clone() }
 entry := LogEntry{ kind: .rpc, io: kind, command: command, message: text.clone() }
 for i in 0 .. handlers.len {
  if handlers[i].kind == .rpc { handlers[i].callback(&entry) }
 }
}

pub fn handle_adapter_log(stream &Handle, kind IoKind, handlers &[]LogHandler, mut host Host) bool {
 read := host.read_line(stream) or { host.log_error('handle_adapter_log: ${err}'); return false }
 if read.state == .pending { return true }
 if read.state == .closed { return false }
 // Clean up logs by trimming unnecessary whitespace/newlines before inserting into log.
 line := read.bytes.bytestr().trim_space()
 log_adapter_line(handlers, kind, &line)
 return true
}

// Poll one complete frame, retaining partial headers and read_exact body state
// whenever an asynchronous reader yields.
pub fn (mut worker ReaderWorker) receive_server_message(handlers &[]LogHandler, mut host Host) !MessagePoll {
 if worker.closed { return MessagePoll{state: .closed} }
 for {
  if !worker.expecting_content {
   read := host.read_line(&worker.stream)!
   if read.state == .pending { return MessagePoll{state: .pending} }
   if read.state == .closed { worker.closed = true; return MessagePoll{state: .closed} }
   worker.header << read.bytes
   if worker.header.len == 0 || worker.header.last() != `\n` { continue }
   line := worker.header.bytestr()
   worker.header = []u8{}
   if line == '\r\n' {
    length := worker.content_length or { return error('missing content length') }
    worker.content = []u8{cap:length}
    worker.expecting_content = true
   } else {
    trimmed := line.trim_space()
    if split := trimmed.index(': ') {
     if trimmed[..split] == 'Content-Length' {
      raw_length := trimmed[split + 2..]
      parsed := strconv.parse_uint(raw_length, 10, 64) or { return error('invalid content length') }
      if parsed > u64(max_int) { return error('invalid content length') }
      worker.content_length = int(parsed)
     }
    }
    continue
   }
  }
  length := worker.content_length or { return error('missing content length') }
  if worker.content.len < length {
   read := host.read_bytes(&worker.stream, length - worker.content.len) or { return error('reading after a loop: ${err}') }
   if read.state == .pending { return MessagePoll{state: .pending} }
   if read.state == .closed { return error('reading after a loop: unexpected end of stream') }
   worker.content << read.bytes
   if worker.content.len < length { continue }
  }
  text := worker.content.bytestr()
  if !utf8.validate_str(text) { return error('invalid utf8 from server') }
  worker.expecting_content = false
  worker.content_length = none
  worker.content = []u8{}
  message := decode_message(&text) or {
   empty := []Message{}
   log_rpc(handlers, .stdout, &empty, &text)
   return err
  }
  values := [message]
  log_rpc(handlers, .stdout, &values, &text)
  return MessagePoll{state: .ready, message: values}
 }
 return MessagePoll{state: .pending}
}

pub fn (worker &WriterWorker) send_to_server(handlers &[]LogHandler, mut host Host) !PollState {
 incoming := host.dequeue(&worker.receiver)!
 if incoming.state == .pending { return .pending }
 if incoming.state == .closed { return error('receiving from a closed channel') }
 for i in 0 .. incoming.message.len {
  raw := encode_message(&incoming.message[i])!
  selected := [incoming.message[i].clone()]
  log_rpc(handlers, .stdin, &selected, &raw)
  frame := build_rpc_message(raw)
  bytes := frame.bytes()
  host.write_all(&worker.stream, &bytes)!
  host.flush(&worker.stream)!
 }
 return .ready
}

pub fn (mut worker ReaderWorker) recv_from_server(mut pending PendingRequests, handlers &[]LogHandler, mut host Host) !PollState {
 result := worker.receive_server_message(handlers, mut host) or {
  pending.flush(err.msg())
  return err
 }
 if result.state == .closed { pending.flush('debugger shutdown unexpectedly'); return .closed }
 for i in 0 .. result.message.len {
  if result.message[i].kind == 'response' {
   mut sender := pending.remove(result.message[i].request_seq)!
   if sender.len > 0 {
    delivery := process_response(result.message[i].clone()) or {
     sender.pop().send(ResponseResult{failure:err.msg()})
     continue
    }
    sender.pop().send(ResponseResult{response:[delivery]})
   } else { host.dispatch_message(result.message[i].clone()) }
  } else { host.dispatch_message(result.message[i].clone()) }
 }
 return result.state
}
