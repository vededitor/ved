// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandbox

import sync.arc

pub enum NativeOperation {
	path_env
	args_env
	architecture
	process_id
	temporary_directory
	is_file
	exists
	metadata
	remove_directory
	create_directory
	chmod
	remove_file
	unix_bind
	unix_connect
	socket_accept
	tcp_bind
	stream_clone
	read
	write_all
	shutdown_tcp
	shutdown_unix
	send_fds
	recv_fds
	fd_stat
	path_lstat
	probe_command
	exec_command
	wait_child
	thread_join
	build_filter
	compile_filter
}

pub struct NativeCall implements Owned {
pub:
	op              NativeOperation
	path            string
	args            []string
	mode            u32
	port            u16
	loopback        bool
	stdin_null      bool
	stdout_null     bool
	stderr_piped    bool
	data            []u8
	fd_numbers      []int
	max_fds         uint
	no_signal       bool
	close_on_exec   bool
	shutdown        Shutdown
	buffer_capacity uint
	filters         []FilterSpec
}

pub struct NativeReply implements Owned, Drop {
pub:
	flag              bool
	number            u64
	metadata          Metadata
	identity          Identity
	status            ExitStatus
	architecture      Architecture
	data              []u8
	strings           []string
	control_truncated bool
	control_error     []string
	incoming_end      bool
pub mut:
	resources []NativeResource
	controls  []ControlMessage
	released  bool
}

pub struct NativeBackend implements Owned {
pub:
	resource      NativeResource
	call          fn (&NativeResource, &NativeCall, &NativeResource) !NativeReply = missing_call
	spawn_thread  fn (&NativeResource, &ThreadSpec, ThreadJob) !NativeResource    = missing_spawn_thread
	spawn_command fn (&NativeResource, &CommandLine, PreExec) !NativeResource     = missing_spawn_command
	apply_filter  fn (&NativeResource, &NativeResource) !                         = missing_apply_filter
	log           fn (&NativeResource, string, string) = missing_log
	exit          fn (&NativeResource, int)            = missing_exit
}

pub struct Host implements IClone, Drop {
	owner arc.Arc[linuxsandbox.NativeBackend]
}

pub fn new_host(backend NativeBackend) Host { return Host{ owner: arc.new(backend) } }

pub fn (host &Host) clone() Host { return Host{ owner: host.owner.clone() } }

@[markused]
fn (mut host Host) drop() { host.owner.drop() }

pub fn (host &'a Host) backend['a]() &'a NativeBackend { return host.owner.get() }

fn missing_call(_ &NativeResource, call &NativeCall, _ &NativeResource) !NativeReply {
	return error('linuxsandbox: missing native adapter ${call.op}')
}

fn missing_spawn_thread(_ &NativeResource, _ &ThreadSpec, job ThreadJob) !NativeResource {
	drop_owned(job)
	return error('linuxsandbox: missing native thread scheduler')
}

fn missing_spawn_command(_ &NativeResource, _ &CommandLine, hook PreExec) !NativeResource {
	drop_owned(hook)
	return error('linuxsandbox: missing native process spawn adapter')
}

fn missing_apply_filter(_ &NativeResource, _ &NativeResource) ! {
	return error('linuxsandbox: missing seccompiler apply_filter adapter')
}

fn missing_log(_ &NativeResource, level string, message string) {
	defer { drop_owned(level) }
	defer { drop_owned(message) }
	eprintln('[${level}] ${message}')
}

fn missing_exit(_ &NativeResource, code int) {
	panic('linuxsandbox: missing process exit adapter (${code})')
}

fn (host &Host) request(call NativeCall) !NativeReply {
	defer { drop_owned(call) }
	return host.owner.get().call(&host.owner.get().resource, &call, &NativeResource{})
}

fn (host &Host) resource_request(resource &NativeResource, call NativeCall) !NativeReply {
	defer { drop_owned(call) }
	return host.owner.get().call(&host.owner.get().resource, &call, resource)
}

fn (host &Host) warn(message string) {
	host.owner.get().log(&host.owner.get().resource, 'warning', message)
}

fn (host &Host) stderr(message string) {
	host.owner.get().log(&host.owner.get().resource, 'stderr', message)
}

fn discard_request(host &Host, call NativeCall) {
	if result := host.request(call) { drop_owned(result) }
}

fn take_resource(mut resources []NativeResource) !NativeResource {
	if resources.len != 1 {
		return error('linuxsandbox: native adapter must return exactly one owned resource')
	}
	return resources.pop()
}

fn request_resource(host &Host, call NativeCall) !NativeResource {
	mut reply := host.request(call)!
	defer { drop_owned(reply) }
	return take_resource(mut reply.resources)
}

fn resource_result(host &Host, resource &NativeResource, call NativeCall) !NativeResource {
	mut reply := host.resource_request(resource, call)!
	defer { drop_owned(reply) }
	return take_resource(mut reply.resources)
}

fn native_bool(host &Host, op NativeOperation, path &string) bool {
	reply := host.request(NativeCall{ op: op, path: path.clone() }) or { return false }
	defer { drop_owned(reply) }
	return reply.flag
}

fn native_pid(host &Host) u64 {
	reply := host.request(NativeCall{ op: .process_id }) or { panic(err) }
	defer { drop_owned(reply) }
	return reply.number
}

fn native_string(host &Host, op NativeOperation) !string {
	reply := host.request(NativeCall{ op: op })!
	defer { drop_owned(reply) }
	if reply.strings.len != 1 { return error('linuxsandbox: ${op} adapter must return one string') }
	return reply.strings[0].clone()
}

fn spawn_thread(host &Host, spec ThreadSpec, job ThreadJob) !NativeResource {
	defer { drop_owned(spec) }
	return host.owner.get().spawn_thread(&host.owner.get().resource, &spec, job)
}
