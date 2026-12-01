// SPDX-License-Identifier: GPL-3.0-or-later
module openlistener

import os

pub fn listen_for_cli_connections(opener OpenListener, host Host, data_dir string, release_channel string) ! {
	socket_path := os.join_path(data_dir, 'zed-${release_channel}.sock')
	probe := call(&host, HostRequest{op: .datagram_connect, text: socket_path.clone()})!
	// remove the socket if the process listening on it has died
	if probe.code == 1 { call(&host, HostRequest{op: .remove_file, text: socket_path.clone()})! }
	bound := call(&host, HostRequest{op: .datagram_bind, text: socket_path.clone()})!
	listener := one_handle(&bound)!
	spawn datagram_worker(opener, host, listener)
}
fn datagram_worker(opener OpenListener, host Host, listener Native) {
	for {
		message := call(&host, HostRequest{op: .datagram_receive, handles: [listener.clone()], number: 1024}) or { break }
		if !message.available { break }
		opener.open(RawOpenRequest{urls: [message.text.clone()]})
	}
}
pub fn connect_to_cli(server_name &string, host &Host) !CliConnection {
	connected := call(host, HostRequest{op: .ipc_connect, text: server_name.clone()}) or { return error('error connecting to cli: ${err.msg()}') }
	handshake_tx := one_handle(&connected)!
	request_channel := call(host, HostRequest{op: .ipc_channel})!
	response_channel := call(host, HostRequest{op: .ipc_channel})!
	if request_channel.handles.len != 2 || response_channel.handles.len != 2 { return error('IPC channel adapter requires sender and receiver owners') }
	call(host, HostRequest{op: .ipc_handshake, handles: [handshake_tx.clone(), request_channel.handles[0].clone(), response_channel.handles[1].clone()]}) or { return error('error sending ipc handshake: ${err.msg()}') }
	sender, receiver := new_channel()
	spawn ipc_forward_worker(host.clone(), request_channel.handles[1].clone(), sender)
	return CliConnection{requests: receiver, responses: response_channel.handles[0].clone()}
}
fn ipc_forward_worker(host Host, receiver Native, sender Sender) {
	for {
		reply := call(&host, HostRequest{op: .ipc_receive, handles: [receiver.clone()]}) or { break }
		if !reply.available { break }
		if !sender.send(Message{kind: .cli, cli: reply.request.clone()}) { break }
	}
}

// Useful to native IPC integrations that already provide their own transport.
// The receiver and response sink are unique owners; clones belong only to senders.
pub fn connection_from_sink(sink Native) (Sender, CliConnection) {
	sender, receiver := new_channel()
	return sender, CliConnection{requests: receiver, responses: sink}
}
