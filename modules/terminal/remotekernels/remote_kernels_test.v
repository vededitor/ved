// vtest vflags: -ownership
module remotekernels

import json2
import sync.arc

struct FakeRemoteHost {
mut:
	requests        []HttpRequest
	websockets      []HttpRequest
	status          int = 200
	body            string = '{"id":"kernel-7"}'
	specs           []NamedKernelSpec
	capacity        int
	routing         []RoutingTask
	receiving       []ReceivingTask
	closed          []u64
	outgoing        []JupyterMessage
	written         []string
	incoming        []JupyterMessage
	routed          []string
	receive_errors  []string
	fail_next_read  bool
	fail_next_write bool
}

struct KernelJson { id string }

fn (_ &FakeRemoteHost) api_url(server &RemoteServer, path string) string { return '${server.base_url}/api${path}' }
fn (_ &FakeRemoteHost) http_client() arc.Arc[NativeLease] { return handle(1, no_release) }
fn (mut host FakeRemoteHost) http_send(_ u64, request HttpRequest) !HttpResponse {
	host.requests << request
	return HttpResponse{status: host.status, body: host.body.clone()}
}
fn (_ &FakeRemoteHost) encode_launch_request(request &KernelLaunchRequest) !string {
	assert request.path == none
	return '{"name":${json2.encode(request.name)},"path":null}'
}
fn (_ &FakeRemoteHost) decode_kernel_id(body &string) !string {
	decoded := json2.decode[KernelJson](*body)!
	return decoded.id
}
fn (host &FakeRemoteHost) decode_kernel_specs(_ &string) ![]NamedKernelSpec { return host.specs.clone() }
fn (_ &FakeRemoteHost) status_text(status int) string { return '${status} test status' }
fn (_ &FakeRemoteHost) os_name() string { return 'linux' }
fn (_ &FakeRemoteHost) arch_name() string { return 'x86_64' }
fn (mut host FakeRemoteHost) connect_json_websocket(request HttpRequest) !SocketPair {
	host.websockets << request
	return SocketPair{writer: handle(20, no_release), reader: handle(21, no_release)}
}
fn (mut host FakeRemoteHost) bounded_channel(capacity int) ChannelPair {
	host.capacity = capacity
	return ChannelPair{sender: RequestSender{channel: handle(50, no_release)}, receiver: handle(60, no_release)}
}
fn (mut host FakeRemoteHost) spawn_routing_task(task RoutingTask) arc.Arc[NativeLease] {
	host.routing << task
	return handle(30, no_release)
}
fn (mut host FakeRemoteHost) spawn_receiving_task(task ReceivingTask) arc.Arc[NativeLease] {
	host.receiving << task
	return handle(31, no_release)
}
fn (mut host FakeRemoteHost) close_channel(id u64) { host.closed << id }
fn (mut host FakeRemoteHost) send_request(_ u64, message JupyterMessage) ! { host.outgoing << message }
fn (mut host FakeRemoteHost) next_request(_ u64) ?JupyterMessage {
	if host.outgoing.len == 0 { return none }
	return host.outgoing.pop_left()
}
fn (mut host FakeRemoteHost) next_message(_ u64) !IncomingMessage {
	if host.fail_next_read { host.fail_next_read = false; return error('bad frame') }
	if host.incoming.len == 0 { return IncomingMessage{} }
	return IncomingMessage{message: host.incoming.pop_left()}
}
fn (mut host FakeRemoteHost) write_message(_ u64, message JupyterMessage) ! {
	host.written << message.json
	if host.fail_next_write { host.fail_next_write = false; return error('send failed') }
}
fn (mut host FakeRemoteHost) route_message(_ u64, message &JupyterMessage) ! { host.routed << message.json.clone() }
fn (mut host FakeRemoteHost) log_receive_error(message string) { host.receive_errors << message }

fn specification() RemoteKernelSpecification {
	return RemoteKernelSpecification{name: 'python3', url: 'https://server', token: 'SECRET', kernelspec: KernelSpec{language: 'python'}}
}

fn test_launch_request_path_omission_and_http_failure_body() {
	mut host := FakeRemoteHost{}
	server := RemoteServer{base_url: 'https://server', token: 'SECRET'}
	client := host.http_client()
	name := 'python"3'
	path := '/local/only'
	assert launch_remote_kernel(&server, &client, &name, &path, mut host)! == 'kernel-7'
	assert host.requests[0].method == 'POST'
	assert host.requests[0].url == 'https://server/api/kernels'
	assert host.requests[0].headers['Authorization'] == 'token SECRET'
	assert host.requests[0].body == '{"name":"python\\"3","path":null}'
	host.status = 403
	host.body = 'denied'
	if _ := launch_remote_kernel(&server, &client, &name, &path, mut host) { assert false }
	else { assert err.msg() == 'Failed to launch kernel: denied' }
	assert client.strong_count() == 1
}

fn test_specs_own_server_strings_and_equality_ignores_secret() {
	mut host := FakeRemoteHost{specs: [NamedKernelSpec{name: 'python3', spec: KernelSpec{language: 'python'}}]}
	server := RemoteServer{base_url: 'https://server', token: 'SECRET'}
	specs := list_remote_kernelspecs(server, host.http_client(), mut host)!
	assert specs.len == 1 && specs[0].token == 'SECRET'
	other := RemoteKernelSpecification{name: 'python3', url: 'https://server', token: 'changed'}
	assert specs[0].equals(&other)
	assert host.requests[0].method == 'GET' && host.requests[0].body == ''
	mut empty := FakeRemoteHost{}
	if _ := list_remote_kernelspecs(RemoteServer{}, empty.http_client(), mut empty) { assert false }
	else { assert err.msg() == 'No kernel specs found' }
	empty.status = 503
	if _ := list_remote_kernelspecs(RemoteServer{}, empty.http_client(), mut empty) { assert false }
	else { assert err.msg() == 'Failed to fetch kernel specs: 503 test status' }
}

fn test_running_kernel_websocket_sender_sharing_state_shutdown_and_debug() {
	mut host := FakeRemoteHost{}
	session := handle(9, no_release)
	mut kernel := new_kernel(specification(), '/local'.to_owned(), session.clone(), mut host)!
	assert host.capacity == 100 && host.routing.len == 1 && host.receiving.len == 1
	assert session.strong_count() == 2
	assert host.websockets[0].url == 'wss://server/api/kernels/kernel-7/channels?token=SECRET'
	assert host.websockets[0].headers['User-Agent'] == 'Zed/repl (linux; x86_64)'
	assert kernel.working_directory().path == '/local'
	assert kernel.execution_state() == .idle
	assert kernel.kernel_info() == none
	kernel.set_execution_state(.busy)
	kernel.set_kernel_info(KernelInfoReply{json: '{"language":"python"}'})
	assert kernel.execution_state() == .busy
	assert kernel.kernel_info()?.json == '{"language":"python"}'
	assert !kernel.debug().contains('SECRET')
	request_sender := kernel.request_tx()
	stdin_sender := kernel.stdin_tx()
	assert arc.ptr_eq(&request_sender.channel, &stdin_sender.channel)
	request_sender.send(JupyterMessage{json: 'execute'}, mut host)!
	stdin_sender.send(JupyterMessage{json: 'input'}, mut host)!
	kernel.force_shutdown(mut host)!
	assert host.requests[1].method == 'DELETE'
	assert host.requests[1].url == 'https://server/api/kernels/kernel-7'
	kernel.kill(mut host)
	assert host.closed == [u64(50), 50]
	host.status = 500
	mut failed := false
	kernel.force_shutdown(mut host) or {
		failed = true
		assert err.msg() == 'Failed to shutdown kernel: 500 test status'
	}
	assert failed
}

fn test_message_loops_continue_after_errors_and_disconnected_adapter_fails() {
	mut host := FakeRemoteHost{
		outgoing: [JupyterMessage{json: 'a'}, JupyterMessage{json: 'b'}]
		incoming: [JupyterMessage{json: 'reply'}]
		fail_next_read: true
		fail_next_write: true
	}
	route := RoutingTask{receiver: handle(1, no_release), writer: handle(2, no_release)}
	route.run(mut host)!
	assert host.written == ['a', 'b']
	receive := ReceivingTask{session: handle(3, no_release), reader: handle(4, no_release)}
	receive.run(mut host)!
	assert host.receive_errors == ['bad frame'] && host.routed == ['reply']
	server := RemoteServer{base_url: 'https://none', token: ''}
	name := 'python'
	path := ''
	if _ := placeholder_launch(&server, &name, &path) { assert false }
	else { assert err.msg().contains('not connected') }
}

// This host stores the callback captures in each task lease, modeling native
// cancellation without relying on a test registry that outlives the kernel.
struct LifecycleHost { FakeRemoteHost }
fn (mut _ LifecycleHost) spawn_routing_task(task RoutingTask) arc.Arc[NativeLease] {
	return task_handle(30, no_release, [task.receiver, task.writer])
}
fn (mut _ LifecycleHost) spawn_receiving_task(task ReceivingTask) arc.Arc[NativeLease] {
	return task_handle(31, no_release, [task.session, task.reader])
}
struct TaskWeakRefs {
	session arc.Weak[NativeLease]
	routing arc.Weak[NativeLease]
	receiving arc.Weak[NativeLease]
}
fn scope_owned_kernel() !TaskWeakRefs {
	mut host := LifecycleHost{}
	session := handle(9, no_release)
	weak := session.downgrade()
	kernel := new_kernel(specification(), '/local'.to_owned(), session, mut host)!
	// Keep a successful upgrade in a named owner: an unnamed Option<Arc>
	// comparison is not released by the current compiler's assertion lowering.
	assert session_is_alive(&weak)
	return TaskWeakRefs{session: weak, routing: kernel.routing_task.downgrade(), receiving: kernel.receiving_task.downgrade()}
}
fn session_is_alive(weak &arc.Weak[NativeLease]) bool {
	if owner := weak.upgrade() { return owner.get().id == 9 }
	return false
}
fn test_final_kernel_owner_releases_tasks_and_session_captures() {
	weak := scope_owned_kernel()!
	assert weak.routing.upgrade() == none
	assert weak.receiving.upgrade() == none
	assert weak.session.upgrade() == none
}
fn detached_directory() !DirectorySnapshot {
	mut host := LifecycleHost{}
	kernel := new_kernel(specification(), '/local'.to_owned(), handle(9, no_release), mut host)!
	return kernel.working_directory()
}
fn test_directory_snapshot_outlives_its_kernel() {
	directory := detached_directory()!
	assert directory.path == '/local'
	copy := directory.clone()
	assert directory.path == copy.path
}
