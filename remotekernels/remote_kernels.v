// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/repl/src/kernels/remote_kernels.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module remotekernels

import sync.arc

pub struct RemoteServer implements IClone {
pub:
	base_url string
	token    string
}

pub struct KernelSpec implements IClone {
pub:
	argv         []string
	display_name string
	language     string
	env          map[string]string
	metadata     string
}

pub struct RemoteKernelSpecification implements IClone {
pub:
	name       string
	url        string
	token      string
	kernelspec KernelSpec
}

// Authentication and the kernelspec body deliberately do not participate in
// equality: Rust identifies a remote spec by its name and server URL only.
pub fn (spec &RemoteKernelSpecification) equals(other &RemoteKernelSpecification) bool {
	return spec.name == other.name && spec.url == other.url
}

pub struct HttpRequest implements IClone {
pub:
	method  string
	url     string
	headers map[string]string
	body    string
}

pub struct HttpResponse {
pub:
	status int
	body   string
}

pub struct KernelLaunchRequest {
pub:
	name string
	path ?string
}

pub struct NamedKernelSpec implements IClone {
pub:
	name string
	spec KernelSpec
}

pub struct JupyterMessage implements IClone {
pub:
	json string
}

// Explicit wrapper for Rust Result<Option<JupyterMessage>>. V's result and
// option wrappers cannot be stacked directly in a return type.
pub struct IncomingMessage {
pub:
	message ?JupyterMessage
}

pub struct KernelInfoReply implements IClone {
pub:
	json string
}

// PathBuf's borrowed read becomes an explicitly owned path snapshot. The
// marker also keeps a returned string projection from losing move tracking.
pub struct DirectorySnapshot implements Owned {
pub:
	path string
}
pub fn (directory &DirectorySnapshot) clone() DirectorySnapshot {
	return DirectorySnapshot{path: directory.path.clone()}
}

pub enum ExecutionState { idle busy starting }

// A native object has exactly one final release. Arc clones model Rust Arc,
// Entity and Sender ownership; they retain native identity, not copied state.
pub struct NativeLease implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	// Native task adapters may retain their callback captures in the lease.
	// Cancellation runs before these final Arc owners are released.
	captures []arc.Arc[NativeLease]
	released bool
}

fn no_release(_ u64) {}

pub fn (mut lease NativeLease) drop() {
	if !lease.released {
		lease.released = true
		lease.release(lease.id)
		// Arc invokes this custom destructor directly; the current compiler
		// does not append automatic cleanup for fields of the dropped value.
		for lease.captures.len > 0 {
			mut captured := lease.captures.pop()
			captured.drop()
		}
		unsafe { lease.captures.free() }
	}
}

pub fn handle(id u64, release fn (u64)) arc.Arc[NativeLease] {
	return arc.new(NativeLease{id: id, release: release})
}

pub fn task_handle(id u64, release fn (u64), captures []arc.Arc[NativeLease]) arc.Arc[NativeLease] {
	return arc.new(NativeLease{id: id, release: release, captures: captures})
}

pub struct RequestSender {
pub:
	channel arc.Arc[NativeLease]
}

pub fn (sender &RequestSender) clone() RequestSender {
	return RequestSender{channel: sender.channel.clone()}
}

pub fn (sender &RequestSender) send[H](message JupyterMessage, mut host H) ! {
	host.send_request(sender.channel.get().id, message)!
}

pub fn (sender &RequestSender) close_channel[H](mut host H) {
	host.close_channel(sender.channel.get().id)
}

pub struct ChannelPair {
pub:
	sender   RequestSender
	receiver arc.Arc[NativeLease]
}

pub struct SocketPair {
pub:
	writer arc.Arc[NativeLease]
	reader arc.Arc[NativeLease]
}

pub struct RoutingTask {
pub:
	receiver arc.Arc[NativeLease]
	writer   arc.Arc[NativeLease]
}

// Sender failures are intentionally ignored; the upstream task keeps reading
// until every sender is closed and the bounded channel drains.
pub fn (task RoutingTask) run[H](mut host H) ! {
	for {
		message := host.next_request(task.receiver.get().id) or { break }
		host.write_message(task.writer.get().id, message) or {}
	}
}

pub struct ReceivingTask {
pub:
	session arc.Arc[NativeLease]
	reader  arc.Arc[NativeLease]
}

// Capturing a session clone keeps it alive until receiving finishes or the
// task is cancelled. A bad websocket item is logged and does not end the loop.
pub fn (task ReceivingTask) run[H](mut host H) ! {
	for {
		next := host.next_message(task.reader.get().id) or {
			host.log_receive_error(err.msg())
			continue
		}
		if message := next.message {
			host.route_message(task.session.get().id, &message) or {}
		} else {
			break
		}
	}
}

// Launch omits the local path because it need not exist on the remote server.
pub fn launch_remote_kernel[H](server &RemoteServer, http_client &arc.Arc[NativeLease],
	kernel_name &string, _path &string, mut host H) !string {
	launch_request := KernelLaunchRequest{name: kernel_name.clone(), path: none}
	body := host.encode_launch_request(&launch_request)!
	request := HttpRequest{
		method:  'POST'
		url:     host.api_url(server, '/kernels')
		headers: {'Authorization': 'token ${server.token}'}
		body:    body
	}
	response := host.http_send(http_client.get().id, request)!
	if response.status < 200 || response.status >= 300 {
		return error('Failed to launch kernel: ${response.body}')
	}
	return host.decode_kernel_id(&response.body)
}

pub fn list_remote_kernelspecs[H](server RemoteServer, http_client arc.Arc[NativeLease],
	mut host H) ![]RemoteKernelSpecification {
	request := HttpRequest{
		method:  'GET'
		url:     host.api_url(&server, '/kernelspecs')
		headers: {'Authorization': 'token ${server.token}'}
	}
	response := host.http_send(http_client.get().id, request)!
	if response.status < 200 || response.status >= 300 {
		return error('Failed to fetch kernel specs: ${host.status_text(response.status)}')
	}
	mut specs := host.decode_kernel_specs(&response.body)!
	mut result := []RemoteKernelSpecification{cap: specs.len}
	for specs.len > 0 {
		entry := specs.pop_left()
		result << RemoteKernelSpecification{
			name:       entry.name
			url:        server.base_url.clone()
			token:      server.token.clone()
			kernelspec: entry.spec
		}
	}
	if result.len == 0 {
		return error('No kernel specs found')
	}
	return result
}

pub struct RemoteRunningKernel {
	remote_server  RemoteServer
	receiving_task arc.Arc[NativeLease]
	routing_task   arc.Arc[NativeLease]
	http_client    arc.Arc[NativeLease]
	directory      string
	requests       RequestSender
	stdin          RequestSender
pub:
	kernel_id string
mut:
	state ExecutionState
	info  []KernelInfoReply
}

// UI2 owns task scheduling and native websocket transport. All captured
// owners cross that boundary by value, matching Rust async move closures.
pub fn new_kernel[H](spec RemoteKernelSpecification, working_directory string,
	session arc.Arc[NativeLease], mut host H) !RemoteRunningKernel {
	server := RemoteServer{base_url: spec.url, token: spec.token}
	http_client := host.http_client()
	kernel_id := launch_remote_kernel(&server, &http_client, &spec.name, &working_directory,
		mut host)!
	ws_url := '${server.base_url.replace('http', 'ws')}/api/kernels/${kernel_id}/channels?token=${server.token}'
	user_agent := 'Zed/repl (${host.os_name()}; ${host.arch_name()})'
	socket := host.connect_json_websocket(HttpRequest{
		method:  'GET'
		url:     ws_url
		headers: {'User-Agent': user_agent}
	})!
	channel := host.bounded_channel(100)
	routing := host.spawn_routing_task(RoutingTask{receiver: channel.receiver, writer: socket.writer})
	receiving := host.spawn_receiving_task(ReceivingTask{session: session, reader: socket.reader})
	stdin := channel.sender.clone()
	return RemoteRunningKernel{
		remote_server:  server
		receiving_task: receiving
		routing_task:   routing
		http_client:    http_client
		directory:      working_directory
		requests:       channel.sender
		stdin:          stdin
		kernel_id:      kernel_id
		// todo(kyle): pull this from the kernel API to start with
		state:          .idle
		info:           []KernelInfoReply{}
	}
}

// custom debug that keeps tokens out of logs
pub fn (kernel &RemoteRunningKernel) debug() string {
	return 'RemoteRunningKernel { remote_server url: ${kernel.remote_server.base_url}, working_directory: ${kernel.directory}, request_tx: ${kernel.requests.channel.get().id}, execution_state: ${kernel.state}, kernel_info: ${kernel.info} }'
}

pub fn (kernel &RemoteRunningKernel) request_tx() RequestSender { return kernel.requests.clone() }
pub fn (kernel &RemoteRunningKernel) stdin_tx() RequestSender { return kernel.stdin.clone() }
// The current checker accepts an escaping reference through this nested owner.
// Return independent read snapshots so callers cannot outlive kernel storage.
pub fn (kernel &RemoteRunningKernel) working_directory() DirectorySnapshot {
	return DirectorySnapshot{path: kernel.directory.clone()}
}
pub fn (kernel &RemoteRunningKernel) execution_state() ExecutionState { return kernel.state }
pub fn (mut kernel RemoteRunningKernel) set_execution_state(state ExecutionState) { kernel.state = state }
pub fn (kernel &RemoteRunningKernel) kernel_info() ?KernelInfoReply {
	if kernel.info.len == 0 { return none }
	return kernel.info[0].clone()
}
pub fn (mut kernel RemoteRunningKernel) set_kernel_info(info KernelInfoReply) { kernel.info = [info] }

pub fn (mut kernel RemoteRunningKernel) force_shutdown[H](mut host H) ! {
	path := '/kernels/${kernel.kernel_id}'
	request := HttpRequest{
		method:  'DELETE'
		url:     host.api_url(&kernel.remote_server, path)
		headers: {'Authorization': 'token ${kernel.remote_server.token}'}
	}
	response := host.http_send(kernel.http_client.get().id, request)!
	if response.status < 200 || response.status >= 300 {
		return error('Failed to shutdown kernel: ${host.status_text(response.status)}')
	}
}

pub fn (mut kernel RemoteRunningKernel) kill[H](mut host H) {
	kernel.requests.close_channel(mut host)
	kernel.stdin.close_channel(mut host)
}
