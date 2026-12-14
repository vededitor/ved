// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxprotocol

import json2
import modules.sandbox.sandboxhelper

pub fn encode_attach(info &sandboxhelper.AttachInfo) !string {
	return json2.encode(*info)
}

pub fn decode_attach(body &string) !sandboxhelper.AttachInfo {
	return json2.decode[sandboxhelper.AttachInfo](body.clone(), strict: true)!
}

pub fn send_attach(socket sandboxhelper.BorrowedFd, info sandboxhelper.AttachInfo, fds &[]int) ! {
	send_message[sandboxhelper.AttachInfo](socket.fd, &info, fds, encode_attach)!
}

pub fn encode_setup(setup &sandboxhelper.HelperSetup) !string {
	return json2.encode(setup.clone())
}

pub fn decode_setup(body &string) !sandboxhelper.HelperSetup {
	return json2.decode[sandboxhelper.HelperSetup](body.clone(), strict: true)!
}

pub fn receive_setup(socket &sandboxhelper.OwnedFd) !sandboxhelper.SetupMessage {
	mut packet := receive_message[sandboxhelper.HelperSetup](socket.raw(), decode_setup)!
	if packet.messages.len == 0 { return sandboxhelper.SetupMessage{} }
	mut result := sandboxhelper.SetupMessage{present: true, setup: packet.messages.pop()}
	for packet.descriptors.len > 0 {
		result.descriptors << packet.descriptors.pop_left()
	}
	return result
}
