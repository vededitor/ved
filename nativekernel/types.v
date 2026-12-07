// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/repl/src/kernels/native_kernel.rs.
module nativekernel

import sync.arc

pub struct JupyterKernelspec implements IClone {
pub:
	display_name string
	language string
	argv []string
	env ?map[string]string
}

pub struct LocalKernelSpecification implements IClone {
pub:
	name string
	path string
	kernelspec JupyterKernelspec
}

pub struct Command implements IClone {
pub:
	program string
	args []string
	env map[string]string
pub mut:
	cwd string
}

pub struct ConnectionInfo {
pub:
	transport string = 'tcp'
	ip string
	stdin_port u16
	control_port u16
	hb_port u16
	shell_port u16
	iopub_port u16
	signature_scheme string = 'hmac-sha256'
	key string
	kernel_name ?string
}

pub struct DirectoryEntry {
pub:
	path string
	failure ?string
}

pub interface Filesystem {
	is_dir(path &string) bool
	load(path &string) !string
	read_dir(path &string) ![]DirectoryEntry
	create_dir(path &string) !
	atomic_write(path string, content string) !
	remove_file(path &string) !
}

pub struct SharedFilesystem { pub: api Filesystem }

pub enum ExecutionState { idle busy starting }

pub struct KernelInfoReply implements IClone {
pub:
	protocol_version string
	implementation string
	implementation_version string
	language string
	banner string
}

pub struct ExitStatus { pub: success bool debug string }
pub enum LogLevel { info error warning }
pub struct OutputLine { pub: done bool level LogLevel text string failure ?string }

// Process I/O and OS lifetime belong to util::process. close releases native
// ownership; it must kill/reap an unclaimed child as the upstream Child does.
pub interface ProcessApi {
	id() int
	next_output() OutputLine
	wait_status() !ExitStatus
	kill() !
	close()
}

pub struct ProcessResource implements Drop { mut: apis []ProcessApi }
pub fn own_process(api ProcessApi) ProcessResource { return ProcessResource{apis: [api]} }
pub fn (process &'a ProcessResource) api['a]() &'a ProcessApi { return &process.apis[0] }
pub fn (mut process ProcessResource) drop() {
	for process.apis.len > 0 { api := process.apis.pop(); api.close(); drop_owned(api) }
	unsafe { process.apis.free() }
}

pub interface KernelSession {
	kernel_errored(message &string)
	notify()
}
pub struct Session { pub: api KernelSession }

pub interface MessageSink {
	send(message string) !
	close_channel()
}

pub struct Channel { pub: api MessageSink }
pub struct Sender { pub: channel arc.Arc[Channel] }
pub fn (sender &Sender) clone() Sender { return Sender{channel: sender.channel.clone()} }
pub fn (sender &Sender) send(message string) ! { sender.channel.get().api.send(message)! }
pub fn (sender &Sender) close_channel() { sender.channel.get().api.close_channel() }

pub interface SocketApi { close() }
pub struct Socket implements Drop { mut: apis []SocketApi }
pub fn own_socket(api SocketApi) Socket { return Socket{apis: [api]} }
pub fn (mut socket Socket) drop() {
	for socket.apis.len > 0 { api := socket.apis.pop(); api.close(); drop_owned(api) }
	unsafe { socket.apis.free() }
}

pub struct LogTask { process arc.Arc[ProcessResource] }
pub struct StatusTask {
	process arc.Arc[ProcessResource]
	session arc.Arc[Session]
	cancelled arc.Atomic[bool]
}

pub struct StatusTaskGuard implements Drop { cancelled arc.Atomic[bool] }
pub fn (mut guard StatusTaskGuard) drop() { guard.cancelled.store(true); guard.cancelled.drop() }

pub struct PythonPrefix { pub: success bool stdout []u8 }

// The host implements native process/ZeroMQ bindings and schedules these owned
// task bodies. Peer identity and both bounded request channels remain external
// jupyter_zmq_client/start_kernel_tasks operations.
pub interface Host {
mut:
	reserve_ephemeral_port(ip &string) !u16
	runtime_dir() string
	data_dirs() []string
	environment(name &string) ?string
	python_prefix() !PythonPrefix
	uuid() string
	spawn_process(command Command, piped_stdin bool, piped_stdout bool, piped_stderr bool) !ProcessApi
	connect_iopub(info &ConnectionInfo, topic &string, session_id &string) !Socket
	connect_control(info &ConnectionInfo, session_id &string) !Socket
	peer_identity(session_id &string) !string
	connect_shell(info &ConnectionInfo, session_id &string, identity string) !Socket
	connect_stdin(info &ConnectionInfo, session_id &string, identity string) !Socket
	start_kernel_tasks(session arc.Arc[Session], iopub Socket, shell Socket, control Socket, stdin_socket Socket) !(Sender, Sender)
	spawn_logs(task LogTask)
	spawn_status(task StatusTask)
	log(level LogLevel, message &string)
}

pub struct NativeRunningKernel implements Drop {
pub:
	process arc.Arc[ProcessResource]
mut:
	connection_path string
	process_status_task []StatusTaskGuard
	working_directory string
	request_sender Sender
	stdin_sender Sender
	execution_state ExecutionState
	kernel_info []KernelInfoReply
	fs arc.Arc[SharedFilesystem]
	dropped bool
}
