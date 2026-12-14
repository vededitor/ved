// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxprotocol

import json2
import modules.sandbox.sandboxhelper

#include "@VMODROOT/modules/sandbox/linuxsandboxprotocol/fixture.h"
fn C.zsp_pair(&int) int
fn C.zsp_temp() int
fn C.zsp_flags(int) int
fn C.zsp_count() int

fn pair() []int {
	mut fds := []int{len: 2}
	if C.zsp_pair(fds.data) != 0 { panic('socketpair failed') }
	return fds
}

fn temporary() int {
	$if linux { return create_memfd() }
	return C.zsp_temp()
}

fn decode_string(body &string) !string {
	return json2.decode[string](body.clone(), strict: true)!
}

fn exchange() !int {
	fds := pair()
	defer { for fd in fds { close_fd(fd) } }
	message := sandboxhelper.AttachInfo{helper_pid: 71}
	body := encode_attach(&message)!
	assert body == '{"helper_pid":71}'
	fd := temporary()
	defer { close_fd(fd) }
	rights := [fd]
	send_attach(sandboxhelper.BorrowedFd{fd: fds[0]}, message, &rights)!
	result := receive_message[sandboxhelper.AttachInfo](fds[1], decode_attach)!
	info := &result.messages[0]
	assert info.helper_pid == 71
	assert result.descriptors.len == 1
	copy := result.descriptors[0].raw()
	assert copy != fd && C.zsp_flags(copy) == 1
	assert C.zsp_flags(fd) >= 0
	return copy
}

fn test_inline_json_and_received_descriptor_lifetime() {
	copy := exchange()!
	assert C.zsp_flags(copy) == -1
}

fn test_external_body_preserves_payload_and_extra_rights() {
	fds := pair()
	defer { for fd in fds { close_fd(fd) } }
	fd := temporary()
	defer { close_fd(fd) }
	rights := []int{len: max_fds - 1, init: fd}
	body := '"' + 'x'.repeat(max_inline_size - 1) + '"'
	before := C.zsp_count()
	send_body(fds[0], &body, &rights, temporary)!
	assert C.zsp_count() == before
	result := receive_message[string](fds[1], decode_string)!
	text := &result.messages[0]
	assert text.len == max_inline_size - 1 && (*text)[0] == `x`
	assert result.descriptors.len == max_fds - 1
	assert C.zsp_count() == before + max_fds - 1
}

fn test_message_and_descriptor_limits() {
	body := '{}'
	rights := []int{len: max_fds}
	mut rejected := 0
	send_body(-1, &body, &rights, temporary) or {
		assert err.msg() == 'too many descriptors in one sandbox message (8)'
		rejected++
	}
	large := 'x'.repeat(max_message_size + 1)
	empty := []int{}
	send_body(-1, &large, &empty, temporary) or {
		assert err.msg() == 'sandbox message too large (16777217 bytes)'
		rejected++
	}
	assert rejected == 2
}

fn raw_send(socket int, data []u8, rights []int) {
	if C.zsp_send(socket, data.data, data.len, rights.data, rights.len) != 0 {
		panic('raw send failed')
	}
}

fn receive_error(fd int) string {
	receive_message[sandboxhelper.AttachInfo](fd, decode_attach) or { return err.msg().clone() }
	panic('expected a receive error')
}

fn test_malformed_tags_missing_body_and_decode_errors_release_rights() {
	fds := pair()
	defer { for fd in fds { close_fd(fd) } }
	fd := temporary()
	defer { close_fd(fd) }
	before := C.zsp_count()
	for tag in [u8(9), inline_body, memfd_body] {
		raw_send(fds[0], [tag, u8(123)], [fd])
		message := receive_error(fds[1])
		if tag == inline_body { assert message.starts_with('parsing sandbox message:') }
		else { assert message == 'malformed sandbox message' }
		assert C.zsp_count() == before
	}
	raw_send(fds[0], [memfd_body], [])
	message := receive_error(fds[1])
	assert message == 'malformed sandbox message'
}

fn test_empty_packet_is_eof() {
	fds := pair()
	defer { for fd in fds { close_fd(fd) } }
	raw_send(fds[0], [], [])
	result := receive_message[sandboxhelper.AttachInfo](fds[1], decode_attach)!
	assert result.messages.len == 0 && result.descriptors.len == 0
}

fn unavailable() int { return -1 }

fn test_inline_boundary_and_failed_send_cleanup() {
	rights := []int{}
	inline := 'x'.repeat(max_inline_size)
	large := inline + '!'
	mut failures := 0
	send_body(-1, &inline, &rights, unavailable) or {
		assert err.msg().starts_with('sending sandbox message:')
		failures++
	}
	send_body(-1, &large, &rights, unavailable) or {
		assert err.msg().starts_with('creating sandbox message memfd:')
		failures++
	}
	before := C.zsp_count()
	send_body(-1, &large, &rights, temporary) or {
		assert err.msg().starts_with('sending sandbox message:')
		failures++
	}
	assert C.zsp_count() == before
	assert failures == 3
}

fn test_setup_codec_and_descriptor_transfer() {
	fds := pair()
	defer { close_fd(fds[0]) }
	socket := sandboxhelper.owned_fd(fds[1], close_fd)
	setup := sandboxhelper.HelperSetup{command: sandboxhelper.CommandSetup{
		cmd: 'example'.to_owned()
		args: ['one'.to_owned(), 'two'.to_owned()]
		env: {'KEY': 'value'.to_owned()}
		cwd: '/project'.to_owned()
	}}
	fd := temporary()
	defer { close_fd(fd) }
	rights := [fd]
	send_message[sandboxhelper.HelperSetup](fds[0], &setup, &rights, encode_setup)!
	result := receive_setup(&socket)!
	assert result.present && result.descriptors.len == 1
	assert C.zsp_flags(result.descriptors[0].raw()) == 1
	assert result.setup.command == setup.command
}

fn test_linux_truncation_drops_installed_descriptors() {
	$if linux {
		fds := pair()
		defer { for fd in fds { close_fd(fd) } }
		fd := temporary()
		defer { close_fd(fd) }
		before := C.zsp_count()
		raw_send(fds[0], []u8{len: max_inline_size + 2}, [fd])
		message := receive_error(fds[1])
		assert message == 'sandbox message was truncated'
		assert C.zsp_count() == before
	}
}
