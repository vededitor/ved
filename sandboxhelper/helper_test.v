// vtest vflags: -ownership
module sandboxhelper

import sync.arc

struct FakeHost {
mut:
	calls []string
	waits []WaitStatus
	wait_index int
	fail string
	closed chan int
	error_messages []string
	result_code int = -1
}
fn new_host() FakeHost {
	return FakeHost{closed: chan int{cap: 64}, waits: [WaitStatus{pid: 42, status: 7 << 8}, WaitStatus{pid: -1, error_number: echild}]}
}
fn (mut host FakeHost) record(step string) ! { host.calls << step.clone(); if host.fail == step { return error('injected failure') } }
fn (host &FakeHost) descriptor(number int) OwnedFd {
	closed := host.closed
	return owned_fd(number, fn [closed] (number int) { closed <- number })
}
fn (mut host FakeHost) set_parent_death_signal() ! { host.record('parent_death')! }
fn (mut host FakeHost) inherited_fd(number int) !OwnedFd { host.record('inherited:${number}')!; return host.descriptor(number) }
fn (mut host FakeHost) receive_setup(socket &OwnedFd) !SetupMessage {
	assert socket.raw() == 3; host.record('receive_setup')!
	return SetupMessage{present: true, setup: HelperSetup{command: CommandSetup{cmd: '/bin/tool', args: ['one'], env: {'ONLY': 'value'}, cwd: '/work'}}, descriptors: [host.descriptor(77)]}
}
fn (_ &FakeHost) getuid() u32 { return 1000 }
fn (_ &FakeHost) getgid() u32 { return 1001 }
fn (_ &FakeHost) getpid() int { return 100 }
fn (_ &FakeHost) getppid() int { return 100 }
fn (mut host FakeHost) unshare(flags u64) ! { assert flags == 0x58020000; host.record('unshare')! }
fn (mut host FakeHost) write_file(path string, contents string) ! {
	if path == '/proc/self/setgroups' { assert contents == 'deny' }
	else if path == '/proc/self/uid_map' { assert contents == '1000 1000 1' }
	else { assert path == '/proc/self/gid_map' && contents == '1001 1001 1' }
	host.record(path)!
}
fn (mut host FakeHost) socket(domain int, kind int, protocol int) !OwnedFd {
	assert domain == 2 && kind == 0x80002 && protocol == 0; host.record('loopback_socket')!; return host.descriptor(7)
}
fn (mut host FakeHost) interface_flags(socket &OwnedFd, name string) !int { assert socket.raw() == 7 && name == 'lo'; host.record('get_flags')!; return 8 }
fn (mut host FakeHost) set_interface_flags(socket &OwnedFd, name string, flags int) ! { assert socket.raw() == 7 && name == 'lo' && flags == 9; host.record('set_flags')! }
fn (mut host FakeHost) configure_namespace() ! { host.record('configure_net')! }
fn (mut host FakeHost) create_dns_sockets() ![]OwnedFd { host.record('dns_sockets')!; return [host.descriptor(8), host.descriptor(9)] }
fn (mut host FakeHost) mount(request MountRequest) ! {
	assert request.target == '/' && request.flags == 278528
	assert request.source == none && request.filesystem == none && request.data == none
	host.record('mount_private')!
}
fn (mut host FakeHost) mount_setattr(path string, attributes u64, recursive bool) ! { assert path == '/' && attributes == 1 && recursive; host.record('read_only')! }
fn (mut host FakeHost) prctl(operation int, value u64) ! {
	if operation == 36 { assert value == 1; host.record('subreaper')! }
	else if operation == 24 { host.calls << 'cap:${value}'; if host.fail == 'capdrop' { return error('EINVAL') } }
	else { assert operation == 47 && value == 4; host.record('ambient')! }
}
fn (mut host FakeHost) install_signal(signal int, state arc.Atomic[bool], flags int, empty_mask bool) ! {
	mut retained := state; defer { retained.drop() }
	assert signal == sigterm && flags == 0 && empty_mask && !retained.load()
	host.record('signal_handler')!
}
fn (mut host FakeHost) waitpid(pid int, flags int) WaitStatus {
	assert pid == -1 && flags == 0
	host.calls << 'waitpid'
	if host.wait_index >= host.waits.len { return WaitStatus{pid: -1, error_number: echild, error_message: 'no children'} }
	result := host.waits[host.wait_index].clone(); host.wait_index++; return result
}
fn (mut host FakeHost) all_processes() []Process { host.calls << 'all_processes'; return [Process{pid: 51, parent: 100}, Process{pid: 52, parent: 999}] }
fn (mut host FakeHost) kill(pid int, signal int) ! { assert pid == 51 && signal == sigkill; host.record('kill:51')! }
fn (mut host FakeHost) signal_mask(block bool, signal int) { assert signal == sigterm; host.calls << if block { 'mask_block' } else { 'mask_unblock' } }
fn (mut host FakeHost) spawn_factory(name string, socket OwnedFd) ! {
	mut owned := socket; defer { owned.drop() }; assert name == 'zed-sandbox-factory' && owned.raw() == 4; host.record('factory')!
}
fn (mut host FakeHost) build_filter() []u8 { host.calls << 'build_filter'; return [u8(1), 2, 3] }
fn (mut host FakeHost) spawn(command &CommandSpec, child &ChildSetup) !int {
	assert command.command == '/bin/tool' && command.args == ['one'] && command.cwd == '/work'
	assert command.clear_environment && command.environment == {'ONLY': 'value'}
	host.record('fork')!
	child.pre_exec(mut host)!
	host.record('exec')!
	return 42
}
fn (mut host FakeHost) install_filter(filter &[]u8) !OwnedFd { assert *filter == [u8(1), 2, 3]; host.record('install_filter')!; return host.descriptor(10) }
fn (mut host FakeHost) send_attach(socket BorrowedFd, info AttachInfo, fds &[]int) ! { assert socket.fd == 4 && info.helper_pid == 100 && *fds == [10, 8, 9]; host.record('send_attach')! }
fn (mut host FakeHost) capset(header CapabilityHeader, data [2]CapabilityData) ! {
	assert header.version == 0x20080522 && header.pid == 0
	for word in data { assert word.effective == 0 && word.permitted == 0 && word.inheritable == 0 }
	host.record('capset')!
}
fn (mut host FakeHost) print_error(message string) { host.error_messages << message }
fn (mut host FakeHost) exit(code int) { host.result_code = code }

fn test_complete_helper_order_status_and_descriptor_release() {
	mut host := new_host()
	assert run_helper(mut host) or { panic(err) } == 7
	assert host.calls.index('mount_private') < host.calls.index('read_only')
	assert host.calls.index('read_only') < host.calls.index('subreaper')
	assert host.calls.index('fork') < host.calls.index('capset')
	assert host.calls.index('install_filter') + 1 == host.calls.index('send_attach')
	assert host.calls.index('send_attach') < host.calls.index('exec')
	assert host.calls.index('exec') < host.calls.index('factory')
	assert host.calls.index('mask_block') + 1 == host.calls.index('factory')
	assert host.calls.index('factory') + 1 == host.calls.index('mask_unblock')
	mut closed := []int{}
	for _ in 0 .. 7 { closed << <-host.closed }
	assert closed == [77, 3, 7, 10, 8, 9, 4]
}

fn test_wait_reaps_other_children_retries_eintr_and_honors_sigterm() {
	mut host := new_host()
	host.waits = [WaitStatus{pid: 99, status: 0}, WaitStatus{pid: -1, error_number: eintr}, WaitStatus{pid: 42, status: 9}]
	mut terminate := arc.new_atomic(false); defer { terminate.drop() }
	assert wait_for_command(42, &terminate, mut host) or { panic(err) } == 137
	assert host.wait_index == 3
	on_terminate(&terminate, sigterm)
	assert wait_for_command(42, &terminate, mut host) or { panic(err) } == 143
	assert host.wait_index == 3
	assert exit_code(0) == 0 && exit_code(255 << 8) == 255 && exit_code(15) == 143 && exit_code(0x7f) == 128
}

fn test_setup_failure_and_factory_signal_unblocking() {
	mut host := new_host(); host.fail = 'unshare'
	run(mut host)
	assert host.result_code == setup_failed && host.error_messages[0].contains('creating sandbox namespaces failed')
	assert 'configure_net' !in host.calls
	mut factory_host := new_host(); factory_host.fail = 'factory'
	if _ := start_factory(factory_host.descriptor(4), mut factory_host) { assert false }
	else { assert err.msg().contains('starting the socket factory') }
	assert factory_host.calls == ['mask_block', 'factory', 'mask_unblock']
	closed := <-factory_host.closed
	assert closed == 4
}

fn test_capability_bounding_errors_are_ignored_but_ambient_error_is_not() {
	mut host := new_host(); host.fail = 'capdrop'
	drop_capabilities(mut host) or { panic(err) }
	assert host.calls.len == 66 && host.calls[0] == 'cap:0' && host.calls[63] == 'cap:63'
	assert host.calls[64] == 'ambient' && host.calls[65] == 'capset'
	mut broken := new_host(); broken.fail = 'ambient'
	if _ := drop_capabilities(mut broken) { assert false }
	assert 'capset' !in broken.calls
}
