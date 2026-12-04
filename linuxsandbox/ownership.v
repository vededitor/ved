// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

import sync.arc
import sync.stdatomic

__global (
	proxy_path_counter      u64
	validation_path_counter u64
	validation_host_counter u64
)

struct OwnedText implements Owned, Drop {
	value string
mut:
	released bool
}

@[markused]
fn (mut text OwnedText) drop() {
	if text.released { return }
	text.released = true
	unsafe { text.value.free() }
}

fn new_shutdown_flag() ShutdownFlag { return ShutdownFlag{ owner: arc.new(AtomicFlag{}) } }

pub fn (flag &ShutdownFlag) clone() ShutdownFlag {
	return ShutdownFlag{ owner: flag.owner.clone() }
}

pub fn (flag &ShutdownFlag) load() bool { return stdatomic.load_u64(&flag.owner.get().value) != 0 }

pub fn (flag &ShutdownFlag) store(value bool) {
	stdatomic.store_u64(&flag.owner.get().value, if value { u64(1) } else { u64(0) })
}

@[markused]
fn (mut flag ShutdownFlag) drop() { flag.owner.drop() }

fn release_resources(mut values []NativeResource) {
	for values.len > 0 {
		mut resource := values.pop()
		resource.drop()
	}
	unsafe { values.free() }
}

fn release_strings(mut values []string) {
	for values.len > 0 {
		value := values.pop()
		drop_owned(value)
	}
	unsafe { values.free() }
}

// Explicit concrete cleanup makes native payload release safe when both a
// lexical defer and an ownership epilogue reach the same promoted value.
@[markused]
fn (mut reply NativeReply) drop() {
	if reply.released { return }
	reply.released = true
	unsafe {
		reply.status.display.free()
		reply.architecture.name.free()
		reply.data.free()
	}
	release_strings(mut reply.strings)
	release_strings(mut reply.control_error)
	release_resources(mut reply.resources)
	for reply.controls.len > 0 {
		mut control := reply.controls.pop()
		release_resources(mut control.fds)
	}
	unsafe { reply.controls.free() }
}

@[markused]
fn (mut job ThreadJob) drop() {
	if job.released { return }
	job.released = true
	release_resources(mut job.resources)
	release_resources(mut job.fds)
	for job.flags.len > 0 {
		mut flag := job.flags.pop()
		flag.drop()
	}
	for job.streams.len > 0 {
		mut stream := job.streams.pop()
		stream.resource.drop()
	}
	unsafe {
		job.flags.free()
		job.streams.free()
		job.socket_path.free()
	}
	job.host.drop()
}

pub fn unique_proxy_socket_sandbox_path(host &Host) string {
	counter := stdatomic.fetch_add_u64(&proxy_path_counter, 1)
	return '/tmp/zed-sandbox-${native_pid(host)}-${counter}.sock'
}

pub fn unique_validation_socket_sandbox_path(host &Host) string {
	counter := stdatomic.fetch_add_u64(&validation_path_counter, 1)
	return '/tmp/zed-sandbox-validate-${native_pid(host)}-${counter}.sock'
}

pub fn unique_validation_socket_host_path(host &Host) !HostSocketPaths {
	counter := stdatomic.fetch_add_u64(&validation_host_counter, 1)
	temporary := native_string(host, .temporary_directory)!
	defer { drop_owned(temporary) }
	leaf := 'zed-sandbox-validate-${native_pid(host)}-${counter}'
	defer { drop_owned(leaf) }
	directory := join_component(&temporary, &leaf)
	discard_request(host, NativeCall{ op: .remove_directory, path: directory.clone() })
	reply := host.request(NativeCall{ op: .create_directory, path: directory.clone(), mode: 0o700 })!
	drop_owned(reply)
	socket_name := 'validate.sock'
	return HostSocketPaths{ directory: directory.clone(), socket: join_component(&directory, &socket_name) }
}
