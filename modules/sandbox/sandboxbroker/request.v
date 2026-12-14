module sandboxbroker

import strconv
import sync.arc

pub fn receive(listener &OwnedFd) ?Notification {
	return listener.native.get().api.receive(listener.raw()) or { return none }
}

pub fn handle['a](shared_state &'a arc.Arc[Shared], execution &'a arc.Arc[Execution], notification Notification) {
	owner := execution.get()
	request := Request{ listener: &owner.listener, id: notification.id, tid: int(i32(notification.pid)), number: notification.number, args: notification.args }
	policy := shared_state.get().services.get().api.policy(owner.sandbox)
	broker := Broker{ shared_state: shared_state.get(), execution: owner, request: &request, policy: &policy }
	response := if syscall := shared_state.get().services.get().api.brokered_syscall(request.number) {
		broker.handle_syscall(syscall) or {
			error_response(if err.code() != 0 {
				err.code()
			} else {
				eio
			})
		}
	} else {
		continue_response()
	}
	send_response(&request, response)
}

pub fn (request &Request) int_arg(index int) int { return int(i32(request.args[index])) }

pub fn (request &Request) read_memory(address u64, mut buffer []u8) !int {
	bytes := request.listener.native.get().api.read_memory(request.tid, address, buffer.len)!
	if bytes.len > buffer.len { return errno(eio) }
	for i in 0 .. bytes.len { buffer[i] = bytes[i] }
	return bytes.len
}

pub fn (request &Request) read_bytes(address u64, length int) ![]u8 {
	mut buffer := []u8{len: length}
	if request.read_memory(address, mut buffer)! != length { return errno(efault) }
	return buffer
}

pub fn (request &Request) read_string(index int) ![]u8 {
	mut address := request.args[index]
	if address == 0 { return errno(efault) }
	mut result := []u8{}
	for result.len <= 4096 {
		chunk_end := (address | u64(0xfff)) + 1
		mut chunk := []u8{len: int(chunk_end - address)}
		read := request.read_memory(address, mut chunk)!
		if read == 0 { return errno(efault) }
		for i in 0 .. read {
			if chunk[i] == 0 {
				result << chunk[..i]
				return result
			}
		}
		result << chunk[..read]
		address += u64(read)
	}
	return errno(enametoolong)
}

pub fn (request &Request) status() ?ThreadStatus {
	lock request.cached {
		if request.cached.read { return request.cached.value }
		request.cached.read = true
		text := request.listener.native.get().api.read_status_head(request.tid) or { return none }
		mut tgid_text := ''.to_owned()
		mut umask_text := ''.to_owned()
		for line in text.split_into_lines() {
			if line.starts_with('Tgid:') && tgid_text.len == 0 {
				tgid_text = line[5..].trim_space()
			}
			if line.starts_with('Umask:') && umask_text.len == 0 {
				umask_text = line[6..].trim_space()
			}
		}
		if tgid_text.len == 0 || umask_text.len == 0 { return none }
		tgid := strconv.parse_int(tgid_text, 10, 32) or { return none }
		mask := strconv.parse_uint(umask_text, 8, 32) or { return none }
		value := ThreadStatus{ tgid: int(tgid), umask: u32(mask) }
		request.cached.value = value
		return value
	}
}

pub fn (request &Request) umask() u32 {
	if value := request.status() { return value.umask }
	return 0o022
}

pub fn (request &Request) still_valid() bool { return request.listener.is_valid(request.id) }

pub fn send_response(request &Request, response Response) {
	mut owned := response
	defer { owned.drop() }
	api := request.listener.native.get()
	listener := request.listener.raw()
	mut reply := NotificationResponse{ id: request.id }
	match owned.kind {
		.continue_call { reply.flags = notif_flag_continue }
		.errno { reply.error = i32(-owned.code) }
		.success {}
		.install_fd {
			mut add := AddFd{
				id:          request.id
				flags:       addfd_flag_send
				srcfd:       u32(owned.handles[0].raw())
				newfd_flags: if owned.cloexec {
					u32(o_cloexec)
				} else {
					0
				}
			}
			api.api.add_fd(listener, &add) or {
				if err.code() != einval { return }
				add.flags = 0
				installed := api.api.add_fd(listener, &add) or {
					reply.error = i32(-(if err.code() != 0 { err.code() } else { eio }))
					api.api.send_response(listener, &reply) or {}
					return
				}
				reply.val = i64(installed)
				api.api.send_response(listener, &reply) or {}
				return
			}
			return
		}
	}
	api.api.send_response(listener, &reply) or {}
}
