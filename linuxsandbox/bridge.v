// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

pub fn run_bridge(host &Host, socket_path string, port u16, program &string, program_args &[]string) ProcessOutcome {
	path := OwnedText{ value: socket_path }
	defer { drop_owned(path) }
	listener := request_resource(host, NativeCall{ op: .tcp_bind, port: port, loopback: true }) or {
		host.stderr('zed: failed to bind sandbox proxy bridge: ${err}')
		return ProcessOutcome{ kind: .exit, code: sandbox_setup_failed_exit_code }
	}
	task_handle := spawn_thread(host, ThreadSpec{ name: 'zed-sandbox-bridge', stack_size: uint(128 * 1024) }, ThreadJob{ kind: .bridge_listener, host: host.clone(), socket_path: path.value.clone(), resources: [listener] }) or {
		host.stderr('zed: failed to spawn sandbox proxy bridge: ${err}')
		return ProcessOutcome{ kind: .exit, code: sandbox_setup_failed_exit_code }
	}
	drop_owned(task_handle)
	mut programs := build_command_seccomp_program(host) or {
		host.stderr('zed: failed to build sandbox seccomp filter: ${err}')
		return ProcessOutcome{ kind: .exit, code: sandbox_setup_failed_exit_code }
	}
	defer { drop_owned(programs) }
	command := CommandLine{ program: program.clone(), args: clone_strings(program_args) }
	defer { drop_owned(command) }
	child := host.owner.get().spawn_command(&host.owner.get().resource, &command, PreExec{ host: host.clone(), programs: drain_resources(mut programs.programs) }) or {
		host.stderr('zed: failed to spawn sandboxed command: ${err}')
		return ProcessOutcome{ kind: .exit, code: sandbox_setup_failed_exit_code }
	}
	defer { drop_owned(child) }
	status := host.resource_request(&child, NativeCall{ op: .wait_child }) or {
		host.stderr('zed: failed to wait for sandboxed command: ${err}')
		return ProcessOutcome{ kind: .exit, code: sandbox_setup_failed_exit_code }
	}
	defer { drop_owned(status) }
	if code := status.status.code { return ProcessOutcome{ kind: .exit, code: code } }
	signal := status.status.signal or { 1 }
	return ProcessOutcome{ kind: .exit, code: 128 + signal }
}

pub fn run_thread_job(value ThreadJob) {
	mut job := value
	defer { drop_owned(job) }
	match job.kind {
		.validation { run_validation_job(mut job) }
		.bridge_listener {
			listener := job.resources.pop()
			run_bridge_listener(&job.host, listener, job.socket_path.clone())
		}
		.bridge_connection {
			stream := job.resources.pop()
			forward_bridge_connection(&job.host, stream, job.socket_path.clone())
		}
		.bridge_pump {
			to := job.streams.pop()
			from := job.streams.pop()
			copy_one_way(&job.host, from, to)
		}
	}
}

pub fn run_bridge_listener(host &Host, listener NativeResource, socket_path string) {
	defer { drop_owned(listener) }
	defer { drop_owned(socket_path) }
	for {
		mut reply := host.resource_request(&listener, NativeCall{ op: .socket_accept }) or {
			host.stderr('zed: sandbox bridge accept failed: ${err}')
			continue
		}
		if reply.incoming_end {
			drop_owned(reply)
			break
		}
		stream := take_resource(mut reply.resources) or { panic(err) }
		drop_owned(reply)
		if task_handle := spawn_thread(host, ThreadSpec{ name: 'zed-sandbox-bridge-conn', stack_size: uint(128 * 1024) }, ThreadJob{ kind: .bridge_connection, host: host.clone(), socket_path: socket_path.clone(), resources: [stream] }) {
			drop_owned(task_handle)
		} else {
			host.stderr('zed: failed to spawn sandbox bridge connection thread: ${err}')
		}
	}
}

pub fn forward_bridge_connection(host &Host, tcp_stream NativeResource, socket_path string) {
	mut pending := [tcp_stream]
	defer { drop_owned(pending) }
	path := OwnedText{ value: socket_path }
	defer { drop_owned(path) }
	unix_stream := request_resource(host, NativeCall{ op: .unix_connect, path: path.value.clone() }) or {
		host.stderr('zed: sandbox bridge failed to connect to proxy socket ${lossy(&path.value)}: ${err}')
		return
	}
	copy_bidirectional(host, pending.pop(), unix_stream)
}

pub fn copy_bidirectional(host &Host, tcp_stream NativeResource, unix_stream NativeResource) {
	mut streams := [tcp_stream, unix_stream]
	defer { drop_owned(streams) }
	tcp_read := resource_result(host, resource_at(&streams, 0), NativeCall{ op: .stream_clone }) or {
		host.stderr('zed: sandbox bridge failed to clone TCP stream: ${err}')
		return
	}
	mut readers := [tcp_read]
	defer { drop_owned(readers) }
	unix_read := resource_result(host, resource_at(&streams, 1), NativeCall{ op: .stream_clone }) or {
		host.stderr('zed: sandbox bridge failed to clone Unix stream: ${err}')
		return
	}
	readers << unix_read
	to := Stream{ kind: .unix, resource: streams.pop() }
	from := Stream{ kind: .tcp, resource: take_front(mut readers) }
	to_proxy := spawn_thread(host, ThreadSpec{ name: 'zed-sandbox-bridge-out', stack_size: uint(128 * 1024) }, ThreadJob{ kind: .bridge_pump, host: host.clone(), streams: [
		from,
		to,
	] }) or {
		host.stderr('zed: failed to spawn sandbox bridge pump thread: ${err}')
		return
	}
	defer { drop_owned(to_proxy) }
	copy_one_way(host, Stream{ kind: .unix, resource: readers.pop() }, Stream{ kind: .tcp, resource: streams.pop() })
	joined := host.resource_request(&to_proxy, NativeCall{ op: .thread_join }) or {
		host.stderr('zed: sandbox bridge pump thread panicked')
		return
	}
	defer { drop_owned(joined) }
	if !joined.flag { host.stderr('zed: sandbox bridge pump thread panicked') }
}

pub fn (stream &TcpStream) shutdown(host &Host, how Shutdown) ! {
	reply := host.resource_request(&stream.resource, NativeCall{ op: .shutdown_tcp, shutdown: how })!
	drop_owned(reply)
}

pub fn (stream &UnixStream) shutdown(host &Host, how Shutdown) ! {
	reply := host.resource_request(&stream.resource, NativeCall{ op: .shutdown_unix, shutdown: how })!
	drop_owned(reply)
}

pub fn (stream &Stream) shutdown(host &Host, how Shutdown) ! {
	op := if stream.kind == .tcp {
		NativeOperation.shutdown_tcp
	} else {
		NativeOperation.shutdown_unix
	}
	reply := host.resource_request(&stream.resource, NativeCall{ op: op, shutdown: how })!
	drop_owned(reply)
}

pub fn copy_one_way(host &Host, from Stream, to Stream) {
	defer { drop_owned(from) }
	defer { drop_owned(to) }
	mut buffer := []u8{len: pump_buffer_size}
	defer { drop_owned(buffer) }
	for {
		reply := host.resource_request(&from.resource, NativeCall{ op: .read, buffer_capacity: pump_buffer_size }) or { break }
		count := reply.data.len
		if count == 0 {
			drop_owned(reply)
			break
		}
		assert count <= pump_buffer_size
		for i := 0; i < count; i++ { buffer[i] = reply.data[i] }
		drop_owned(reply)
		written := host.resource_request(&to.resource, NativeCall{ op: .write_all, data: buffer[..count].clone() }) or { break }
		drop_owned(written)
	}
	to.shutdown(host, .write) or {}
}
