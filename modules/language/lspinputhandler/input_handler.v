// SPDX-License-Identifier: GPL-3.0-or-later
module lspinputhandler

import encoding.utf8

pub const incoming_queue_capacity = 128
pub const header_delimiter = '\r\n\r\n'
pub const content_len_header = 'Content-Length: '

pub struct NotificationOrRequest implements Owned {
pub:
 json string
}

pub struct AnyResponse implements Owned {
pub:
 id string
 result ?string
 response_error ?string
}

// The stdout task owns the reader. The host connects the buffered reader,
// bounded channel, IO hooks and response table. take_response_handler removes
// the callback under its lock; invoking it must not hold that lock.
pub interface InputHost {
mut:
 read_until(u8) ![]u8
 read_exact(int) ![]u8
 trace(string)
 incoming_io(string)
 parse_incoming(&[]u8) ?NotificationOrRequest
 parse_response(&[]u8) ?AnyResponse
 send_incoming(NotificationOrRequest) !
 take_response_handler(string) ?ResponseHandler
 warn(string)
}

pub interface ResponseHandler {
mut:
 respond(?string, ?string) !
}

pub fn read_headers(mut host InputHost) !string {
 mut header := []u8{}
 for {
  line := host.read_until(10)!
  if line.len == 0 { return error('Unexpected EOF reading LSP headers') }
  header << line
  if header.len >= 4 && header[header.len - 4] == 13 && header[header.len - 3] == 10 && header[header.len - 2] == 13 && header[header.len - 1] == 10 {
   break
  }
 }
 value := header.bytestr()
 if !utf8.validate_str(value) { return error('Invalid UTF-8 LSP headers') }
 return value
}

pub fn content_length(headers string) !int {
 for line in headers.split('\r\n') {
  if line.starts_with(content_len_header) {
   value := line[content_len_header.len..].trim_space()
   if value.len == 0 { return error('Invalid Content-Length') }
   mut length := 0
   for c in value.bytes() {
    if c < 48 || c > 57 || length > (2147483647 - int(c - 48)) / 10 {
     return error('Invalid Content-Length')
    }
    length = length * 10 + int(c - 48)
   }
   return length
  }
 }
 return error('Missing Content-Length header')
}

// Await each channel send before reading again, preserving bounded-queue
// backpressure. Response callbacks are removed before they are invoked.
pub fn read_message(mut host InputHost) ! {
 headers := read_headers(mut host)!
 length := content_length(headers)!
 bytes := host.read_exact(length)!
 if bytes.len != length { return error('Unexpected EOF reading LSP body') }
 value := bytes.bytestr()
 if utf8.validate_str(value) {
  host.trace(value.clone())
  host.incoming_io(value.clone())
 }
 if incoming := host.parse_incoming(&bytes) {
  host.send_incoming(incoming)!
  return
 }
 if response := host.parse_response(&bytes) {
  mut callback := host.take_response_handler(response.id) or { return }
  if response_error := response.response_error {
   callback.respond(none, response_error)!
  } else {
   callback.respond(response.result or { 'null' }, none)!
  }
  return
 }
 if !utf8.validate_str(value) { return error('Invalid UTF-8 LSP message') }
 host.warn('Failed to parse LSP message: ${value}')
}

pub fn run(mut host InputHost) ! {
 for {
  read_message(mut host)!
 }
}
