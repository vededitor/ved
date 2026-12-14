module wslkernel

import modules.terminal.nativekernel as native
import sync.arc

pub struct JsonValue implements Owned, IClone { pub: encoded string = 'null' }
pub struct JupyterKernelspec implements Owned, IClone {
pub:
	argv []string
	display_name string
	language string
	interrupt_mode ?string
	env ?map[string]string
	metadata ?map[string]JsonValue
}
pub struct WslKernelSpecification implements Owned, IClone {
pub:
	name string
	kernelspec JupyterKernelspec
	distro string
}
pub struct CommandOutput implements Owned, IClone {
pub:
	success bool
	status_debug string
	stdout []u8
	stderr []u8
}
pub struct StatusPoll implements Owned, IClone { pub: status ?native.ExitStatus }
pub enum StreamKind { stdout stderr }
pub struct StreamLine implements Owned, IClone { pub: done bool failure ?string text string }
pub interface StreamApi {
	next_line() StreamLine
	read_all() ![]u8
	close()
}
pub struct Stream implements Owned, Drop { mut: apis []StreamApi }
pub fn own_stream(api StreamApi) Stream { return Stream{apis:[api]} }
pub fn (stream &'a Stream) api['a]() &'a StreamApi { return &stream.apis[0] }
pub fn (mut stream Stream) drop() {
	for stream.apis.len>0 { api:=stream.apis.pop();api.close();drop_owned(api) }
	unsafe { stream.apis.free() }
}
pub interface ProcessApi {
	id() int
	try_status() !StatusPoll
	take_stream(kind StreamKind) ?Stream
	wait_status(cancelled &arc.Atomic[bool]) !native.ExitStatus
	kill() !
	close()
}
pub struct ProcessResource implements Owned, Drop { mut: apis []ProcessApi }
pub fn own_process(api ProcessApi) ProcessResource { return ProcessResource{apis:[api]} }
pub fn (process &'a ProcessResource) api['a]() &'a ProcessApi { return &process.apis[0] }
pub fn (mut process ProcessResource) drop() {
	for process.apis.len>0 { api:=process.apis.pop();api.close();drop_owned(api) }
	unsafe { process.apis.free() }
}

pub struct StreamTask implements Owned { stream Stream warn bool }
pub struct StatusTask implements Owned {
	process arc.Arc[ProcessResource]
	session arc.Arc[native.Session]
	cancelled arc.Atomic[bool]
}
pub struct StatusTaskGuard implements Owned, Drop { cancelled arc.Atomic[bool] }
pub fn (mut guard StatusTaskGuard) drop() { guard.cancelled.store(true);guard.cancelled.drop() }

pub struct FileCleanup implements Owned {
pub:
	@[required]
	remove_file fn (&string) !
}

pub interface Host {
mut:
	reserve_ephemeral_port(ip &string) !u16
	runtime_dir() string
	temporary_dir() string
	connection_file_cleanup() FileCleanup
	uuid() string
	run_command(command &native.Command) !CommandOutput
	spawn_process(command native.Command,piped_stdin bool,piped_stdout bool,piped_stderr bool,kill_on_drop bool) !ProcessApi
	timer(milliseconds u64)
	connect_iopub(info &native.ConnectionInfo,topic &string,session_id &string) !native.Socket
	peer_identity(session_id &string) !string
	connect_shell(info &native.ConnectionInfo,session_id &string,identity string) !native.Socket
	connect_control(info &native.ConnectionInfo,session_id &string) !native.Socket
	connect_stdin(info &native.ConnectionInfo,session_id &string,identity string) !native.Socket
	start_kernel_tasks(session arc.Arc[native.Session],iopub native.Socket,shell native.Socket,control native.Socket,stdin_socket native.Socket) !(native.Sender,native.Sender)
	spawn_stream(task StreamTask)
	spawn_status(task StatusTask)
	join_discovery(tasks []DiscoveryTask) []WslKernelSpecification
	build_python_exec_shell_script(arguments &string,cd_command &string,set_env_command &string) string
	log(level native.LogLevel,message &string)
}

pub struct StartTask implements Owned {
	specification WslKernelSpecification
	entity_id u64
	working_directory string
	fs arc.Arc[native.SharedFilesystem]
	session arc.Arc[native.Session]
}

pub struct WslRunningKernel implements Owned, Drop {
pub:
	process arc.Arc[ProcessResource]
mut:
	connection_path string
	process_status_task []StatusTaskGuard
	working_directory string
	request_sender native.Sender
	stdin_sender native.Sender
	execution_state native.ExecutionState
	kernel_info []native.KernelInfoReply
	cleanup FileCleanup
	dropped bool
}

// Own partially established sockets until all four can be transferred to the
// sibling task launcher. Unwinding any connection error closes acquired sockets.
struct StartupSockets implements Owned, Drop { mut: values []native.Socket }
fn (mut sockets StartupSockets) drop() {
	for sockets.values.len>0 { drop_owned(sockets.values.pop()) }
	unsafe { sockets.values.free() }
}
