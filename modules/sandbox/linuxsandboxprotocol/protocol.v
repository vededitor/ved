// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/sandbox_linux/src/protocol.rs.
module linuxsandboxprotocol

import modules.sandbox.sandboxhelper

#include "@VMODROOT/modules/sandbox/linuxsandboxprotocol/packet.h"
fn C.zsp_send(int, &u8, int, &int, int) int
fn C.zsp_receive(int, &u8, int, &int, &int, &int) int
fn C.zsp_memfd() int
fn C.zsp_write_body(int, &u8, int) int
fn C.zsp_read_body(int, &u8, int) int
fn C.close(int) int

pub const max_fds = 8
pub const max_inline_size = 64 * 1024
pub const max_message_size = 16 * 1024 * 1024
const inline_body = u8(0)
const memfd_body = u8(1)

fn close_fd(fd int) { C.close(fd) }
fn create_memfd() int { return C.zsp_memfd() }

fn body_memfd(body &string, create fn () int) !sandboxhelper.OwnedFd {
	fd := create()
	if fd < 0 { return error('creating sandbox message memfd: errno ${-fd}') }
	owner := sandboxhelper.owned_fd(fd, close_fd)
	status := C.zsp_write_body(fd, body.str, body.len)
	if status < 0 { return error('writing sandbox message: errno ${-status}') }
	return owner
}

// The caller supplies the JSON codec for the channel's concrete serde type.
// Sending borrows both the socket and the caller's descriptors.
pub fn send_message[T](socket int, message &T, fds &[]int, encode fn (&T) !string) ! {
	body := encode(message) or { return error('serializing sandbox message: ${err.msg()}') }
	send_body(socket, &body, fds, create_memfd)!
}

fn send_body(socket int, body &string, fds &[]int, create fn () int) ! {
	if body.len > max_message_size { return error('sandbox message too large (${body.len} bytes)') }
	if fds.len >= max_fds { return error('too many descriptors in one sandbox message (${fds.len})') }
	mut rights := []int{cap: max_fds}
	mut packet := []u8{}
	mut owners := []sandboxhelper.OwnedFd{}
	if body.len <= max_inline_size {
		packet << inline_body
		packet << body.bytes()
	} else {
		owners << body_memfd(body, create)!
		rights << owners[0].raw()
		packet << memfd_body
	}
	for fd in fds { rights << fd }
	status := C.zsp_send(socket, packet.data, packet.len, rights.data, rights.len)
	if status < 0 { return error('sending sandbox message: errno ${-status}') }
}

pub struct Received[T] implements Owned {
pub mut:
	// Zero entries on EOF, otherwise one owned value that can be moved out.
	messages []T
	descriptors []sandboxhelper.OwnedFd
}

// A missing message denotes orderly peer shutdown. Keep the raw descriptors
// under a single cleanup guard until decoding has succeeded.
pub fn receive_message[T](socket int, decode fn (&string) !T) !Received[T] {
	mut packet := []u8{len: max_inline_size + 1}
	mut rights := []int{len: max_fds, init: -1}
	mut count := 0
	mut truncated := 0
	length := C.zsp_receive(socket, packet.data, packet.len, rights.data, &count, &truncated)
	defer {
		for fd in rights {
			if fd >= 0 { close_fd(fd) }
		}
	}
	if length < 0 { return error('receiving sandbox message: errno ${-length}') }
	if truncated != 0 { return error('sandbox message was truncated') }
	if length == 0 && count == 0 { return Received[T]{} }
	mut first := 0
	mut body := ''
	if length >= 1 && packet[0] == inline_body {
		body = packet[1..length].bytestr()
	} else if length == 1 && packet[0] == memfd_body && count > 0 {
		mut contents := []u8{len: max_message_size}
		n := C.zsp_read_body(rights[0], contents.data, contents.len)
		if n < 0 { return error('reading sandbox message: errno ${-n}') }
		body = contents[..n].bytestr()
		first = 1
	} else {
		return error('malformed sandbox message')
	}
	value := decode(&body) or { return error('parsing sandbox message: ${err.msg()}') }
	mut descriptors := []sandboxhelper.OwnedFd{cap: count - first}
	for i in first .. count {
		descriptors << sandboxhelper.owned_fd(rights[i], close_fd)
		rights[i] = -1
	}
	return Received[T]{messages: [value], descriptors: descriptors}
}
