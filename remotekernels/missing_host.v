// SPDX-License-Identifier: GPL-3.0-or-later
module remotekernels

import sync.arc

// Native dependencies are deliberately explicit. The UI2 host supplies HTTP,
// Jupyter schema decoding, websocket streams, bounded channels and cancellable
// tasks. The disconnected adapter reports errors before any network operation.
pub struct MissingHost {}

pub fn (_ MissingHost) api_url(server &RemoteServer, suffix string) string {
	return '${server.base_url.trim_right('/')}/api${suffix}'
}
pub fn (_ MissingHost) http_client() arc.Arc[NativeLease] { return handle(0, no_release) }
pub fn (_ MissingHost) http_send(_ u64, _ HttpRequest) !HttpResponse {
	return error('UI2 HTTP client adapter is not connected')
}
pub fn (_ MissingHost) encode_launch_request(_ &KernelLaunchRequest) !string {
	return error('Jupyter KernelLaunchRequest encoder adapter is not connected')
}
pub fn (_ MissingHost) decode_kernel_id(_ &string) !string {
	return error('Jupyter Kernel decoder adapter is not connected')
}
pub fn (_ MissingHost) decode_kernel_specs(_ &string) ![]NamedKernelSpec {
	return error('Jupyter KernelSpecsResponse decoder adapter is not connected')
}
pub fn (_ MissingHost) status_text(status int) string { return status.str() }
pub fn (_ MissingHost) os_name() string { return 'unconnected' }
pub fn (_ MissingHost) arch_name() string { return 'unconnected' }
pub fn (_ MissingHost) connect_json_websocket(_ HttpRequest) !SocketPair {
	return error('UI2 JSON websocket adapter is not connected')
}
// These infallible task/channel constructors are reached only after a host
// supplies the missing HTTP and websocket adapters. Zero is a sentinel handle.
pub fn (_ MissingHost) bounded_channel(_ int) ChannelPair {
	return ChannelPair{sender: RequestSender{channel: handle(0, no_release)}, receiver: handle(0, no_release)}
}
pub fn (_ MissingHost) spawn_routing_task(_ RoutingTask) arc.Arc[NativeLease] { return handle(0, no_release) }
pub fn (_ MissingHost) spawn_receiving_task(_ ReceivingTask) arc.Arc[NativeLease] { return handle(0, no_release) }
pub fn (_ MissingHost) send_request(_ u64, _ JupyterMessage) ! {
	return error('UI2 bounded channel adapter is not connected')
}
pub fn (_ MissingHost) next_request(_ u64) ?JupyterMessage { return none }
pub fn (_ MissingHost) next_message(_ u64) !IncomingMessage { return IncomingMessage{} }
pub fn (_ MissingHost) write_message(_ u64, _ JupyterMessage) ! {
	return error('UI2 websocket writer adapter is not connected')
}
pub fn (_ MissingHost) route_message(_ u64, _ &JupyterMessage) ! {
	return error('KernelSession::route adapter is not connected')
}
pub fn (_ MissingHost) close_channel(_ u64) {}
pub fn (_ MissingHost) log_receive_error(_ string) {}

// Concrete entry points instantiate the generic production paths for a build
// without a native application attached.
pub fn placeholder_launch(server &RemoteServer, name &string, path &string) !string {
	mut host := MissingHost{}
	client := host.http_client()
	return launch_remote_kernel(server, &client, name, path, mut host)
}
pub fn placeholder_specs(server RemoteServer) ![]RemoteKernelSpecification {
	mut host := MissingHost{}
	return list_remote_kernelspecs(server, host.http_client(), mut host)
}
pub fn placeholder_new(spec RemoteKernelSpecification, directory string) !RemoteRunningKernel {
	mut host := MissingHost{}
	return new_kernel(spec, directory, handle(0, no_release), mut host)
}
pub fn placeholder_shutdown(mut kernel RemoteRunningKernel) ! {
	mut host := MissingHost{}
	kernel.force_shutdown(mut host)!
	kernel.kill(mut host)
}
pub fn placeholder_route(task RoutingTask) ! {
	mut host := MissingHost{}
	task.run(mut host)!
}
pub fn placeholder_receive(task ReceivingTask) ! {
	mut host := MissingHost{}
	task.run(mut host)!
}
