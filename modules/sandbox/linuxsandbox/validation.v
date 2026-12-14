// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

fn resource_at['a](values &'a []NativeResource, index int) &'a NativeResource {
	return &(*values)[index]
}

fn take_front(mut resources []NativeResource) NativeResource { return resources.pop_left() }

fn drain_resources(mut resources []NativeResource) []NativeResource {
	mut result := []NativeResource{cap: resources.len}
	for resources.len > 0 { result << take_front(mut resources) }
	return result
}

pub fn spawn_validation_sender(host &Host, fds []NativeResource) !ValidationFdSender {
	mut pending := FdBatch{ fds: fds }
	defer { drop_owned(pending) }
	if pending.fds.len > max_validated_binds {
		return error('too many writable binds to validate (${pending.fds.len} > ${max_validated_binds})')
	}
	paths := unique_validation_socket_host_path(host)!
	defer { drop_owned(paths) }
	listener := request_resource(host, NativeCall{ op: .unix_bind, path: paths.socket.clone() })!
	mut listeners := [listener]
	defer { drop_owned(listeners) }
	permissions := host.request(NativeCall{ op: .chmod, path: paths.socket.clone(), mode: 0o600 })!
	drop_owned(permissions)
	sandbox_path := unique_validation_socket_sandbox_path(host)
	shutdown := new_shutdown_flag()
	task_handle := spawn_thread(host, ThreadSpec{ name: 'zed-sandbox-validation' }, ThreadJob{
		kind:        .validation
		host:        host.clone()
		socket_path: paths.socket.clone()
		resources:   [listeners.pop()]
		fds:         drain_resources(mut pending.fds)
		flags:       [shutdown.clone()]
	})!
	drop_owned(task_handle)
	return ValidationFdSender{ host: host.clone(), host_directory: paths.directory.clone(), host_path: paths.socket.clone(), sandbox_path: sandbox_path, shutdown: shutdown }
}

pub fn (sender &'a ValidationFdSender) host_socket_path['a]() &'a string {
	return &sender.host_path
}

pub fn (sender &'a ValidationFdSender) sandbox_socket_path['a]() &'a string {
	return &sender.sandbox_path
}

@[markused]
fn (mut sender ValidationFdSender) drop() {
	if sender.released { return }
	sender.released = true
	sender.shutdown.store(true)
	discard_request(&sender.host, NativeCall{ op: .unix_connect, path: sender.host_path.clone() })
	discard_request(&sender.host, NativeCall{ op: .remove_file, path: sender.host_path.clone() })
	discard_request(&sender.host, NativeCall{ op: .remove_directory, path: sender.host_directory.clone() })
	sender.shutdown.drop()
	sender.host.drop()
	unsafe {
		sender.host_directory.free()
		sender.host_path.free()
		sender.sandbox_path.free()
	}
}

fn run_validation_job(mut job ThreadJob) {
	mut raw_fds := []int{cap: job.fds.len}
	for i := 0; i < job.fds.len; i++ { raw_fds << job.fds[i].raw_fd }
	defer { drop_owned(raw_fds) }
	if stream := resource_result(&job.host, &job.resources[0], NativeCall{ op: .socket_accept }) {
		if !job.flags[0].load() {
			send_fds(&job.host, &stream, &raw_fds) or { job.host.warn('[sandbox] failed to send validation fds: ${err}') }
		}
		drop_owned(stream)
	} else {
		if !job.flags[0].load() {
			job.host.warn('[sandbox] sandbox validation accept failed: ${err}')
		}
	}
	fds := drain_resources(mut job.fds)
	drop_owned(fds)
	listener := job.resources.pop()
	drop_owned(listener)
	discard_request(&job.host, NativeCall{ op: .remove_file, path: job.socket_path.clone() })
}

pub fn send_fds(host &Host, stream &NativeResource, fds &[]int) ! {
	reply := host.resource_request(stream, NativeCall{ op: .send_fds, data: [u8(0)], fd_numbers: fds.clone(), no_signal: true })!
	drop_owned(reply)
}

pub fn recv_fds(host &Host, stream &NativeResource) !FdBatch {
	mut reply := host.resource_request(stream, NativeCall{ op: .recv_fds, data: [u8(0)], max_fds: max_validated_binds, close_on_exec: true })!
	defer { drop_owned(reply) }
	if reply.control_truncated { return error('validation descriptors were truncated in transit') }
	if reply.control_error.len > 0 { return error(reply.control_error[0].clone()) }
	mut result := FdBatch{}
	for i := 0; i < reply.controls.len; i++ {
		if reply.controls[i].kind == .rights {
			for reply.controls[i].fds.len > 0 {
				result.fds << take_front(mut reply.controls[i].fds)
			}
		}
	}
	return result
}

pub fn fd_dev_ino['a](host &Host, fd BorrowedFd['a]) !Identity {
	reply := host.resource_request(fd.owner, NativeCall{ op: .fd_stat })!
	defer { drop_owned(reply) }
	return reply.identity
}

pub fn lstat_dev_ino(host &Host, path &string) !Identity {
	reply := host.request(NativeCall{ op: .path_lstat, path: path.clone() })!
	defer { drop_owned(reply) }
	return reply.identity
}

pub fn validate_binds(host &Host, socket_path &string, paths &[]string) ! {
	stream := request_resource(host, NativeCall{ op: .unix_connect, path: socket_path.clone() }) or {
		return error('connecting to validation socket ${lossy(socket_path)}: ${err}')
	}
	defer { drop_owned(stream) }
	fds := recv_fds(host, &stream) or { return error('receiving validation descriptors: ${err}') }
	defer { drop_owned(fds) }
	if fds.fds.len != paths.len {
		return error('expected ${paths.len} validation descriptor(s), received ${fds.fds.len}')
	}
	for i := 0; i < paths.len; i++ {
		path := &(*paths)[i]
		expected := fd_dev_ino(host, fds.fds[i].borrow_fd()) or { return error('fstat of captured descriptor for ${lossy(path)}: ${err}') }
		mounted := lstat_dev_ino(host, path) or { return error('lstat of mounted bind ${lossy(path)}: ${err}') }
		if expected != mounted {
			return error('writable bind ${lossy(path)} was redirected (captured inode (${expected.device}, ${expected.inode}), mounted inode (${mounted.device}, ${mounted.inode}))')
		}
	}
}
