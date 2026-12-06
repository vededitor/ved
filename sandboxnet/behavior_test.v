module sandboxnet

import sync.arc

struct MockState {
mut:
	next_fd           int = 100
	closes            []int
	shutdowns         []string
	options           []string
	bound             []SocketAddress
	sent              [][]u8
	replies           [][]u8
	received          []ReceivedMessage
	splice_results    []int
	connect_results   []int
	accepted          []SocketAddress
	clock             i64
	accept_clock_step i64
	connect_code      int
	option_code       int
	failed_option     int
	factory_fail      int
	factory_fds       int = 1
	peer_present      bool
	nonblocking       bool
	ipv6              bool
	files             map[string]string
	links             map[string][]string
	resolved          []SocketAddress
	local             SocketAddress
	last_request      FactoryRequest
	linger_fail       bool
}

struct MockKernel {
	state arc.Arc[MockState]
}

fn mock_kernel() (arc.Arc[MockState], arc.Arc[KernelHolder]) {
	state := arc.new(MockState{})
	return state, kernel_owner(MockKernel{ state: state.clone() })
}

fn (mock &MockKernel) socket(domain int, kind int, protocol int) !int {
	mut state := unsafe { mock.state.get() }
	state.next_fd++
	state.options << 'socket:${domain}:${kind}:${protocol}'
	return state.next_fd
}

fn (mock &MockKernel) close(fd int) {
	mut state := unsafe { mock.state.get() }
	state.closes << fd
}

fn (mock &MockKernel) set_option(fd int, level int, option int, value int) ! {
	mut state := unsafe { mock.state.get() }
	state.options << '${fd}:${level}:${option}:${value}'
	if state.failed_option == option { return errno(eacces) }
}

fn (mock &MockKernel) get_option(fd int, level int, option int) !int {
	return mock.state.get().option_code
}

fn (mock &MockKernel) bind(fd int, address &[]u8) ! {
	mut state := unsafe { mock.state.get() }
	state.bound << decode_address(address) or { return errno(eafnosupport) }
}

fn (mock &MockKernel) listen(fd int, backlog int) ! {
	mut state := unsafe { mock.state.get() }
	state.options << 'listen:${fd}:${backlog}'
}

fn (mock &MockKernel) name(fd int, peer bool) ![]u8 {
	if peer && !mock.state.get().peer_present { return errno(107) }
	return encode_address(mock.state.get().local)
}

fn (mock &MockKernel) connect(fd int, address &[]u8) ! {
	mut state := unsafe { mock.state.get() }
	state.options << 'connect:${fd}'
	mut code := state.connect_code
	if state.connect_results.len > 0 {
		code = state.connect_results[0]
		state.connect_results.delete(0)
	}
	if code != 0 { return errno(code) }
}

fn (mock &MockKernel) wait_for(fd int, events int, timeout_ms i64, validity &Validity) ! {
	mut state := unsafe { mock.state.get() }
	state.options << 'wait:${events}:${timeout_ms}'
	state.clock += state.accept_clock_step
	if !validity.valid() { return errno(econnaborted) }
}

fn (mock &MockKernel) set_nonblocking(fd int, enabled bool) ! {
	mut state := unsafe { mock.state.get() }
	state.options << 'nonblocking:${enabled}'
}

fn (mock &MockKernel) flags(fd int) !int {
	return if mock.state.get().nonblocking { sock_nonblock } else { 0 }
}

fn (mock &MockKernel) accept(fd int, owner &arc.Arc[KernelHolder]) !Accepted {
	mut state := unsafe { mock.state.get() }
	if state.accepted.len == 0 { return errno(eagain) }
	address := state.accepted[0]
	state.accepted.delete(0)
	state.next_fd++
	return Accepted{ socket: owned_fd(state.next_fd, owner.clone()), peer: address }
}

fn (mock &MockKernel) shutdown(fd int, how Shutdown) ! {
	mut state := unsafe { mock.state.get() }
	state.shutdowns << '${fd}:${how}'
}

fn (mock &MockKernel) set_linger(fd int, enabled bool, seconds int) ! {
	mut state := unsafe { mock.state.get() }
	state.options << 'linger:${enabled}:${seconds}'
	if state.linger_fail { return errno(eio) }
}

fn (mock &MockKernel) send(fd int, bytes &[]u8) !int {
	mut state := unsafe { mock.state.get() }
	state.sent << bytes.clone()
	return bytes.len
}

fn (mock &MockKernel) receive(fd int, length int) ![]u8 {
	mut state := unsafe { mock.state.get() }
	if state.replies.len == 0 {
		state.clock += 1000
		return errno(eagain)
	}
	result := state.replies[0].clone()
	state.replies.delete(0)
	return result
}

fn (mock &MockKernel) receive_message(fd int, maximum int) !ReceivedMessage {
	mut state := unsafe { mock.state.get() }
	if state.received.len == 0 { return errno(eio) }
	result := state.received[0].clone()
	state.received.delete(0)
	return result
}

fn (mock &MockKernel) send_message(fd int, payload &[]u8, to &[]u8, from PacketInfo, no_signal bool) ! {
	mut state := unsafe { mock.state.get() }
	assert no_signal
	state.sent << payload.clone()
	state.bound << decode_address(to) or { return errno(eproto) }
	state.options << 'from:${from.address}'
}

fn (mock &MockKernel) pipe(owner &arc.Arc[KernelHolder]) ![]OwnedFd {
	return [owned_fd(201, owner.clone()), owned_fd(202, owner.clone())]
}

fn (mock &MockKernel) splice(from int, to int, length int) !int {
	mut state := unsafe { mock.state.get() }
	state.options << 'splice:${from}:${to}:${length}'
	if state.splice_results.len == 0 { return 0 }
	result := state.splice_results[0]
	state.splice_results.delete(0)
	if result < 0 { return errno(-result) }
	return result
}

fn (mock &MockKernel) set_read_timeout(fd int, milliseconds i64) ! {
	mut state := unsafe { mock.state.get() }
	state.options << 'timeout:${milliseconds}'
}

fn (mock &MockKernel) interface_index(name string) !u32 {
	assert name == 'lo'
	return 1
}

fn (mock &MockKernel) exists(path string) bool { return mock.state.get().ipv6 }

fn (mock &MockKernel) read_file(path string) !string {
	return mock.state.get().files[path] or { return errno(eio) }
}

fn (mock &MockKernel) read_links(path string) ![]string {
	return mock.state.get().links[path] or { return errno(eio) }
}

fn (mock &MockKernel) now_ms() i64 { return mock.state.get().clock }

fn (mock &MockKernel) sleep_ms(milliseconds i64) {
	mut state := unsafe { mock.state.get() }
	state.clock += milliseconds
}

fn (mock &MockKernel) resolve(name string, port u16) ![]SocketAddress {
	return mock.state.get().resolved.clone()
}

fn (mock &MockKernel) factory_receive(fd int, request bool, owner &arc.Arc[KernelHolder]) !FactoryPacket {
	mut state := unsafe { mock.state.get() }
	if request { return FactoryPacket{ eof: true } }
	if state.factory_fail != 0 {
		return FactoryPacket{ response: FactoryResponse{ kind: .failed, native_errno: state.factory_fail } }
	}
	mut descriptors := []OwnedFd{}
	for _ in 0 .. state.factory_fds {
		state.next_fd++
		descriptors << owned_fd(state.next_fd, owner.clone())
	}
	return FactoryPacket{
		response: FactoryResponse{
			kind: if state.last_request.kind == .create_socket {
				.created
			} else {
				.fetched
			}
		}
		fds:      descriptors
	}
}

fn (mock &MockKernel) factory_send_request(fd int, request FactoryRequest) ! {
	mut state := unsafe { mock.state.get() }
	state.last_request = request
}

fn (mock &MockKernel) factory_send_response(fd int, response FactoryResponse, descriptors &[]int) ! {}

fn (mock &MockKernel) pidfd_getfd(pid int, fd int) !int { return 200 }

fn (mock &MockKernel) log(message string) {
	mut state := unsafe { mock.state.get() }
	state.options << message
}

struct TestPolicy {
	ports       []u16
	allow_local bool
	name        string
}

fn (policy &TestPolicy) udp_ports() []u16 { return policy.ports.clone() }

fn (policy &TestPolicy) udp_may_allow(port u16) bool { return port in policy.ports }

fn (policy &TestPolicy) is_fake(address IpAddress) bool { return address.octets[0] == 240 }

fn (policy &TestPolicy) name_for(address IpAddress) ?string {
	if policy.name == '' { return none }
	return policy.name.clone()
}

fn (policy &TestPolicy) classify(address IpAddress) AddressClass {
	if address.octets[0] == 127 { return .loopback }
	if address.octets[0] == 10 { return .local_network }
	return .public_address
}

fn (policy &TestPolicy) name_reaches_local_network(name string, port u16, protocol Protocol) bool {
	return policy.allow_local
}

struct TestAuthorizer {
	allow bool
}

fn (authorizer &TestAuthorizer) authorize(policy &SandboxPolicy, request &AccessRequest, tid int, validity &Validity) bool {
	return authorizer.allow && validity.valid()
}

struct TestDns {}

fn (_ TestDns) serve_tcp(execution &Execution, socket &OwnedFd) {}

fn (_ TestDns) serve_udp(execution &Execution, socket &OwnedFd) {}

struct Queue {
mut:
	jobs []Job
}

struct TestExecutor {
	queue arc.Arc[Queue]
}

fn (executor &TestExecutor) spawn(name string, job Job) ! {
	mut queue := unsafe { executor.queue.get() }
	queue.jobs << job
}

fn cancel_jobs(queue &arc.Arc[Queue]) {
	mut value := unsafe { queue.get() }
	for mut job in value.jobs { job.drop() }
	value.jobs = []Job{}
}

fn make_services(kernel &arc.Arc[KernelHolder], queue &arc.Arc[Queue], allow bool) arc.Arc[Services] {
	return arc.new(Services{ kernel: kernel.clone(), authorizer: TestAuthorizer{ allow: allow }, dns: TestDns{}, executor: TestExecutor{ queue: queue.clone() } })
}

fn test_sockaddr_canonical_and_native_word_codecs() {
	v4 := SocketAddress{ ip: ipv4(127, 0, 0, 1), port: 0x1234 }
	bytes := encode_address(v4)
	assert bytes.len == 16 && bytes[2..4] == [u8(0x12), 0x34]
	assert decode_address(bytes)? == v4
	mut mapped := [16]u8{}
	mapped[10] = 255
	mapped[11] = 255
	mapped[12] = 127
	mapped[15] = 1
	v6 := SocketAddress{ ip: ipv6(mapped), port: v4.port, scope_id: 7 }
	assert encode_address(v6).len == 28
	assert decode_address(encode_address(v6))? == v6
	assert canonical(v6) == v4
	assert decode_address([u8(2), 0, 0]) == none
	assert decode_address([u8(99), 0, 0, 0]) == none
	assert decode_address(encode_address(v6)[..24])?.scope_id == 0
}

fn test_fd_and_watched_owners_release_once() {
	state, kernel := mock_kernel()
	mut network := new_network(owned_fd(1, kernel.clone()))
	mut socket := network.watch(owned_fd(2, kernel.clone()))
	assert socket.strong_count() == 2
	network.close()
	assert network.is_closed()
	assert state.get().shutdowns == ['2:both']
	assert state.get().closes.len == 0
	network.drop()
	assert state.get().closes == [1]
	socket.drop()
	assert state.get().closes == [1, 2]
	assert kernel.strong_count() == 1
}

fn test_closed_network_shutdowns_new_watch_and_mutex_guard_retains_native_lock() {
	state, kernel := mock_kernel()
	mut network := new_network(owned_fd(3, kernel.clone()))
	network.close()
	mut watched := network.watch(owned_fd(4, kernel.clone()))
	assert watched.strong_count() == 1
	assert state.get().shutdowns == ['4:both']
	watched.drop()
	mut mutex := new_mutex()
	mut guard := lock(&mutex)
	assert mutex.owner.strong_count() == 2
	mutex.drop()
	guard.drop()
	network.drop()
	assert state.get().closes == [4, 3]
}

fn test_socket_setup_cleanup_and_netlink_acknowledgements() {
	state, kernel := mock_kernel()
	mut data := unsafe { state.get() }
	mut fd := create_socket(&kernel, .udp, SocketAddress{ ip: ipv6([16]u8{}), port: 90 })!
	assert data.options[..5] == ['socket:10:2:0', '101:1:2:1', '101:41:26:1', '101:41:78:1',
		'101:41:49:1']
	fd.drop()
	data.failed_option = 2
	create_socket(&kernel, .tcp_listener, SocketAddress{}) or { assert err.code() == eacces }
	assert data.closes == [101, 102]
	data.failed_option = 0
	mut reply := []u8{len: 16}
	reply[4] = 2
	append_ne32(mut reply, 0)
	data.replies << reply
	add_local_route(&kernel, af_inet)!
	assert data.sent[0].len == 36
	assert ne16(data.sent[0][4..6]) == 24
	assert data.sent[0][16..24] == [u8(2), 0, 0, 0, 255, 3, 254, 2]
	assert data.closes.last() == 103
	data.replies << [u8(0)]
	send_netlink_request(&kernel, []u8{}) or { assert err.code() == eproto }
}

fn test_parse_diagnostics_proc_and_fallback_listener() {
	mut message := []u8{len: 72}
	message[0] = 2
	message[4] = 0x1f
	message[5] = 0x90
	message[8] = 127
	message[11] = 1
	mut inode := []u8{}
	append_ne32(mut inode, 99)
	for index in 0 .. 4 { message[68 + index] = inode[index] }
	parsed := parse_diagnosed(message)?
	assert parsed.local.port == 8080 && parsed.inode == 99
	assert parse_diagnosed(message[..71]) == none
	proc := parse_proc_socket('0: 0100007F:1F90 00000000:0000 0A 00')?
	$if little_endian {
		assert proc.local == parsed.local
	}
	assert parse_proc_socket('bad') == none
	state, kernel := mock_kernel()
	mut data := unsafe { state.get() }
	data.factory_fail = eio
	data.files['/proc/7/net/tcp'] = 'header\n0: 0100007F:1F90 00000000:0000 0A\n'
	network := new_network(owned_fd(6, kernel.clone()))
	assert listening_in_sandbox(&network, 7, SocketAddress{ ip: ipv4(127, 0, 0, 1), port: 8080 })
}

fn test_factory_malformed_fds_release_and_bridge_filters_racing_peer() {
	state, kernel := mock_kernel()
	mut data := unsafe { state.get() }
	network := new_network(owned_fd(7, kernel.clone()))
	data.factory_fds = 2
	network.fetch_fd(2, 3) or { assert err.code() == enetdown }
	assert data.closes == [101, 102]
	data.factory_fds = 1
	data.local = SocketAddress{ ip: ipv4(127, 0, 0, 1), port: 9000 }
	data.accepted = [SocketAddress{ ip: ipv4(127, 0, 0, 1), port: 9001 }, data.local]
	command := owned_fd(8, kernel.clone())
	mut accepted := network.bridge(&command, SocketAddress{ ip: ipv4(8, 8, 8, 8), port: 443 })!
	assert accepted.raw() == 105
	assert 104 in data.closes && 103 in data.closes
	accepted.drop()
}

fn test_connect_wait_rebinding_and_cancellation() {
	state, kernel := mock_kernel()
	mut data := unsafe { state.get() }
	queue := arc.new(Queue{})
	services := make_services(&kernel, &queue, false)
	policy := SandboxPolicy(TestPolicy{})
	validity := Validity(AlwaysValid{})
	caller := Caller{ tid: 7, still_valid: &validity }
	host := NetHost{ kind: .domain, name: 'example.test' }
	assert may_reach(services.get(), &policy, &host, SocketAddress{ ip: ipv4(8, 8, 8, 8) }, .tcp, &caller)
	assert !may_reach(services.get(), &policy, &host, SocketAddress{ ip: ipv4(127, 0, 0, 1) }, .tcp, &caller)
	local_policy := SandboxPolicy(TestPolicy{ allow_local: true })
	assert may_reach(services.get(), &local_policy, &host, SocketAddress{ ip: ipv4(10, 0, 0, 1) }, .udp, &caller)
	data.connect_code = einprogress
	socket := owned_fd(9, kernel.clone())
	connect_and_wait(&socket, SocketAddress{}, bridge_timeout, &validity)!
	assert 'wait:4:5000' in data.options
	data.option_code = econnrefused
	connect_and_wait(&socket, SocketAddress{}, bridge_timeout, &validity) or { assert err.code() == econnrefused }
}

fn test_relay_jobs_and_pipe_owners_release_after_both_directions() {
	state, kernel := mock_kernel()
	queue := arc.new(Queue{})
	services := make_services(&kernel, &queue, true)
	relay(&services, owned_fd(11, kernel.clone()), owned_fd(12, kernel.clone()))
	mut queued := unsafe { queue.get() }
	assert queued.jobs.len == 2
	assert state.get().closes.len == 0
	job := queued.jobs.pop()
	job.run()
	assert state.get().closes == [201, 202]
	assert state.get().shutdowns == ['11:write']
	cancel_jobs(&queue)
	assert 11 in state.get().closes && 12 in state.get().closes
	assert state.get().closes.len == 4
}

fn test_splice_interrupted_short_write_and_zero_write_error() {
	state, kernel := mock_kernel()
	mut data := unsafe { state.get() }
	from := owned_fd(15, kernel.clone())
	to := owned_fd(16, kernel.clone())
	data.splice_results = [-eintr, 5, 2, 3, 0]
	splice_all(&from, &to)!
	assert 'splice:201:16:3' in data.options
	data.splice_results = [1, 0]
	splice_all(&from, &to) or { assert err.code() == epipe }
	assert data.closes == [201, 202, 201, 202]
}

fn test_datagram_control_selection_and_spoofed_reply_source() {
	state, kernel := mock_kernel()
	mut data := unsafe { state.get() }
	socket := owned_fd(17, kernel.clone())
	source := SocketAddress{ ip: ipv4(127, 0, 0, 1), port: 9000 }
	data.received = [
		ReceivedMessage{
			payload: [u8(1), 2]
			source:  encode_address(source)
			control: [PacketInfo{ address: ipv4(1, 1, 1, 1) }, PacketInfo{ address: ipv4(8, 8, 8, 8) }]
		},
		ReceivedMessage{ payload: [u8(3)] },
	]
	mut buffer := []u8{len: 8}
	value := receive_datagram(&socket, mut buffer)!.value?
	assert value.source == source && value.destination == ipv4(8, 8, 8, 8)
	assert buffer[..2] == [u8(1), 2]
	assert receive_datagram(&socket, mut buffer)!.value == none
	send_datagram(&socket, [u8(9)], source, ipv4(8, 8, 8, 8))!
	assert data.options.last() == 'from:8.8.8.8'
}

fn test_pending_udp_queue_limit_cancel_releases_captured_native_owners() {
	state, kernel := mock_kernel()
	queue := arc.new(Queue{})
	mut services := make_services(&kernel, &queue, true)
	mut execution := arc.new(Execution{ network: new_network(owned_fd(18, kernel.clone())), policy: TestPolicy{}, tree: ProcessTree{ helper: 7 } })
	mut socket := execution.get().network.watch(owned_fd(19, kernel.clone()))
	source := SocketAddress{ ip: ipv4(127, 0, 0, 1), port: 5000 }
	destination := SocketAddress{ ip: ipv4(8, 8, 8, 8), port: 9000 }
	for index in 0 .. 20 {
		relay_datagram(&services, &execution, &socket, source, destination, [u8(index)])
	}
	assert queue.get().jobs.len == 1
	assert queue.get().jobs[0].flows[0].get().queue.len == 16
	assert services.strong_count() == 2
	assert execution.strong_count() == 2
	execution.get().network.close()
	execution.drop()
	services.drop()
	socket.drop()
	assert state.get().closes.len == 0
	cancel_jobs(&queue)
	assert state.get().closes.sorted() == [18, 19]
	assert kernel.strong_count() == 1
}

fn test_denied_flow_expiry_and_successful_flow_queued_send_remove_current() {
	state, kernel := mock_kernel()
	queue := arc.new(Queue{})
	services := make_services(&kernel, &queue, false)
	execution := arc.new(Execution{ network: new_network(owned_fd(20, kernel.clone())), policy: TestPolicy{}, tree: ProcessTree{ helper: 7 } })
	socket := execution.get().network.watch(owned_fd(21, kernel.clone()))
	source := SocketAddress{ ip: ipv4(127, 0, 0, 1), port: 5000 }
	destination := SocketAddress{ ip: ipv4(8, 8, 8, 8), port: 9000 }
	mut data := unsafe { state.get() }
	data.factory_fail = eio
	relay_datagram(&services, &execution, &socket, source, destination, [u8(1)])
	mut queued := unsafe { queue.get() }
	job := queued.jobs.pop()
	job.run()
	assert data.clock == denied_flow_timeout
	assert execution.get().network.state.get().flows.len == 0
	services2 := make_services(&kernel, &queue, true)
	relay_datagram(&services2, &execution, &socket, source, destination, [u8(2), 3])
	job2 := queued.jobs.pop()
	job2.run()
	assert execution.get().network.state.get().flows.len == 0
	assert data.sent == [[u8(2), 3]]
	assert 101 in data.closes
}

fn test_cancelled_domain_connect_and_udp_registry_release_all_captured_owners() {
	state, kernel := mock_kernel()
	mut data := unsafe { state.get() }
	data.nonblocking = true
	data.local = SocketAddress{ ip: ipv4(127, 0, 0, 1), port: 9000 }
	data.accepted = [data.local]
	queue := arc.new(Queue{})
	mut services := make_services(&kernel, &queue, true)
	mut execution := arc.new(Execution{ network: new_network(owned_fd(70, kernel.clone())), policy: TestPolicy{ name: 'relay.example.test'.clone(), ports: [u16(8080)] }, tree: ProcessTree{ helper: 7 } })
	mut command := owned_fd(71, kernel.clone())
	validity := Validity(AlwaysValid{})
	caller := Caller{ tid: 7, still_valid: &validity }
	target := SocketAddress{ ip: ipv4(240, 0, 0, 1), port: 443 }
	assert connect_tcp(&services, &execution, &command, target, &caller)! == .relayed
	assert queue.get().jobs.len == 1
	assert queue.get().jobs[0].host.name == 'relay.example.test'
	ensure_udp_port(&services, &execution, 8080)
	ensure_udp_port(&services, &execution, 8080)
	assert queue.get().jobs.len == 2
	assert execution.get().network.state.get().udp_ports.len == 1
	execution.get().network.close()
	cancel_jobs(&queue)
	assert execution.strong_count() == 1 && services.strong_count() == 1
	retained_name := execution.get().policy.name_for(target.ip) or { panic('lost policy name') }
	assert retained_name == 'relay.example.test'
	execution.drop()
	services.drop()
	command.drop()
	assert kernel.strong_count() == 1 && queue.strong_count() == 1
	assert data.closes.len == 5
	for fd in [70, 71, 101, 102, 103] {
		assert data.closes.filter(it == fd).len == 1
	}
}
