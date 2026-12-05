module sandboxbroker

import sync.arc

#include <fcntl.h>
#include <unistd.h>

fn C.open(path &char, flags int, mode int) int
fn C.close(fd int) int
fn C.fcntl(fd int, cmd int, value int) int

struct OpenRecord implements IClone {
	path   string
	flags  int
	mode   u32
	parent int
}

struct ResolveRecord implements IClone {
	root int
	path string
	mode ResolveMode
}

struct AskRecord implements IClone {
	handler  u64
	requests []RequestedAccess
}

struct TestState {
mut:
	next_fd               int = 10000
	closed                []int
	real_fd               int    = -1
	valid                 bool   = true
	status_text           string = 'Tgid:\t41\nUmask:\t0027\n'
	status_missing        bool
	status_reads          int
	memory                map[u64]u8
	reads                 []u64
	read_lengths          []int
	links                 map[string]string
	fd_paths              map[int]string
	stats                 map[int]FileStat
	entry_exists          bool
	entry_directory       bool
	open_results          []int
	opens                 []OpenRecord
	calls                 []FsCall
	operation_error       int
	resolve_specs         []ResolvedSpec
	resolves              []ResolveRecord
	invalidate_resolution bool
	members               []int         = [41, 42]
	processes             []ProcessInfo = [ProcessInfo{41, 7}, ProcessInfo{42, 7}, ProcessInfo{99, 7}]
	signals               []int
	thread_group_value    ?int = 41
	tty                   Device
	rules                 map[string]WireAccess
	rules_after_ask       map[string]WireAccess
	ask_outcomes          []AskOutcome
	asks                  []AskRecord
	denials               [][]RequestedAccess
	policy_revision       u64
	wide                  bool
	same_beneath          bool = true
	fetch_error           int
	fetched_fd            int = 200
	domain                int = af_unix
	domain_error          bool
	socket_type           int  = sock_stream
	protocol              int  = ipproto_tcp
	decode                bool = true
	tcp                   TcpOutcome
	tcp_calls             int
	udp_calls             int
	unix_calls            [][]u8
	unix_kinds            []UnixCall
	add_results           []int
	adds                  []AddFd
	replies               []NotificationResponse
}

struct Trace {
mut:
	state shared TestState
}

struct TestNative {
	trace arc.Arc[Trace]
}

struct TestServices {
	trace arc.Arc[Trace]
}

fn (native &TestNative) close_fd(fd int) {
	trace := native.trace.get()
	lock trace.state {
		trace.state.closed << fd
		if fd == trace.state.real_fd {
			assert C.close(fd) == 0
		}
	}
}

fn (native &TestNative) receive(_ int) !Notification { return Notification{ id: 8, pid: 41 } }

fn (native &TestNative) read_memory(_ int, address u64, length int) ![]u8 {
	trace := native.trace.get()
	lock trace.state {
		trace.state.reads << address
		trace.state.read_lengths << length
		mut bytes := []u8{}
		for i in 0 .. length {
			at := address + u64(i)
			if at !in trace.state.memory { break }
			bytes << trace.state.memory[at]
		}
		return bytes
	}
}

fn (native &TestNative) read_status_head(_ int) ?string {
	trace := native.trace.get()
	lock trace.state {
		trace.state.status_reads++
		if trace.state.status_missing { return none }
		return trace.state.status_text.clone()
	}
}

fn (native &TestNative) still_valid(_ int, _ u64) bool {
	trace := native.trace.get()
	rlock trace.state {
		return trace.state.valid
	}
}

fn (native &TestNative) open(path &string, flags int, mode u32) !int {
	return native.open_at(at_fdcwd, path, flags, mode)
}

fn (native &TestNative) open_at(parent int, name &string, flags int, mode u32) !int {
	trace := native.trace.get()
	lock trace.state {
		trace.state.opens << OpenRecord{name.clone(), flags, mode, parent}
		if trace.state.open_results.len > 0 {
			value := trace.state.open_results[0]
			trace.state.open_results.delete(0)
			if value < 0 { return errno(-value) }
			return value
		}
		trace.state.next_fd++
		return trace.state.next_fd
	}
}

fn (native &TestNative) read_link(path &string) !string {
	trace := native.trace.get()
	rlock trace.state {
		if *path !in trace.state.links { return errno(enoent) }
		return trace.state.links[*path].clone()
	}
}

fn (native &TestNative) fd_path(fd int) !string {
	trace := native.trace.get()
	rlock trace.state {
		return trace.state.fd_paths[fd] or { '/work/object'.to_owned() }
	}
}

fn (native &TestNative) fstat(fd int) !FileStat {
	trace := native.trace.get()
	rlock trace.state {
		return trace.state.stats[fd] or { FileStat{ mode: 0x8000 } }
	}
}

fn (native &TestNative) fstat_at(_ int, _ &string, _ int) !FileStat {
	trace := native.trace.get()
	rlock trace.state {
		if !trace.state.entry_exists { return errno(enoent) }
		return FileStat{ mode: if trace.state.entry_directory { s_ifdir } else { u32(0x8000) } }
	}
}

fn (native &TestNative) socket_option(_ int, option SocketOption) !int {
	trace := native.trace.get()
	rlock trace.state {
		if option == .domain && trace.state.domain_error { return errno(einval) }
		return match option {
			.domain { trace.state.domain }
			.socket_type { trace.state.socket_type }
			.protocol { trace.state.protocol }
		}
	}
}

fn (native &TestNative) unix_call(_ int, address &[]u8, call UnixCall) ! {
	trace := native.trace.get()
	lock trace.state {
		trace.state.unix_calls << address.clone()
		trace.state.unix_kinds << call
	}
}

fn (native &TestNative) filesystem(call &FsCall) ! {
	trace := native.trace.get()
	lock trace.state {
		trace.state.calls << call.clone()
		if trace.state.operation_error != 0 { return errno(trace.state.operation_error) }
	}
}

fn (native &TestNative) thread_group(_ int) ?int {
	trace := native.trace.get()
	rlock trace.state {
		return trace.state.thread_group_value
	}
}

fn (native &TestNative) process_info(pid int) ?ProcessInfo {
	trace := native.trace.get()
	rlock trace.state {
		for value in trace.state.processes { if value.pid == pid { return value } }
		return none
	}
}

fn (native &TestNative) all_processes() []ProcessInfo {
	trace := native.trace.get()
	rlock trace.state {
		return trace.state.processes.clone()
	}
}

fn (native &TestNative) controlling_terminal(_ int) ?Device {
	trace := native.trace.get()
	rlock trace.state {
		return trace.state.tty
	}
}

fn (native &TestNative) kill(pid int, _ int) {
	trace := native.trace.get()
	lock trace.state {
		trace.state.signals << pid
	}
}

fn (native &TestNative) add_fd(_ int, request &AddFd) !int {
	trace := native.trace.get()
	lock trace.state {
		trace.state.adds << *request
		if trace.state.add_results.len == 0 { return 61 }
		value := trace.state.add_results[0]
		trace.state.add_results.delete(0)
		if value < 0 { return errno(-value) }
		return value
	}
}

fn (native &TestNative) send_response(_ int, response &NotificationResponse) ! {
	trace := native.trace.get()
	lock trace.state {
		trace.state.replies << *response
	}
}

fn (services &TestServices) brokered_syscall(number i64) ?Brokered {
	if number == 99 { return .pidfd_open }
	return none
}

fn (services &TestServices) policy(_ u64) PolicySnapshot {
	trace := services.trace.get()
	rlock trace.state {
		return PolicySnapshot{ revision: trace.state.policy_revision }
	}
}

fn (services &TestServices) fs_access(_ &PolicySnapshot, path &string, permission Permission) WireAccess {
	trace := services.trace.get()
	key := '${permission}:${*path}'
	rlock trace.state {
		return trace.state.rules[key] or { WireAccess{ kind: .allow } }
	}
}

fn (services &TestServices) same_beneath(_ &PolicySnapshot, _ &string, _ &string, _ Permission) bool {
	trace := services.trace.get()
	rlock trace.state {
		return trace.state.same_beneath
	}
}

fn (services &TestServices) widens(_ &PolicySnapshot, _ &string, _ &string, _ Permission) bool {
	trace := services.trace.get()
	rlock trace.state {
		return trace.state.wide
	}
}

fn (services &TestServices) ask(_ u64, handler u64, requests &[]RequestedAccess, _ int, listener &OwnedFd, id u64) AskOutcome {
	assert listener.is_valid(id)
	trace := services.trace.get()
	lock trace.state {
		trace.state.asks << AskRecord{handler, requests.clone()}
		if trace.state.rules_after_ask.len > 0 {
			trace.state.rules = trace.state.rules_after_ask.clone()
			trace.state.rules_after_ask.clear()
			trace.state.policy_revision++
		}
		if trace.state.ask_outcomes.len == 0 { return .granted }
		value := trace.state.ask_outcomes[0]
		trace.state.ask_outcomes.delete(0)
		return value
	}
}

fn (services &TestServices) report_denial(_ u64, requests &[]RequestedAccess, _ int) {
	trace := services.trace.get()
	lock trace.state {
		trace.state.denials << requests.clone()
	}
}

fn (services &TestServices) resolve(root &OwnedFd, _ &Request, _ u64, path &string, mode ResolveMode) !ResolvedSpec {
	trace := services.trace.get()
	lock trace.state {
		trace.state.resolves << ResolveRecord{root.raw(), path.clone(), mode}
		if trace.state.invalidate_resolution { trace.state.valid = false }
		if trace.state.resolve_specs.len == 0 { return ResolvedSpec{ kind: .object, fd: 50 } }
		return trace.state.resolve_specs.pop()
	}
}

fn (services &TestServices) tree_contains(_ u64, pid int) bool {
	trace := services.trace.get()
	rlock trace.state {
		return pid in trace.state.members
	}
}

fn (services &TestServices) tree_members(_ u64) []ProcessInfo {
	trace := services.trace.get()
	rlock trace.state {
		return trace.state.processes.filter(it.pid in trace.state.members)
	}
}

fn (services &TestServices) proc_path_pid(path &string) ?int {
	if !path.starts_with('/proc/') { return none }
	parts := path.split('/')
	if parts.len < 3 { return none }
	pid := parts[2].int()
	if pid <= 0 { return none }
	return pid
}

fn (services &TestServices) fetch_fd(_ u64, _ int, _ int) !int {
	trace := services.trace.get()
	rlock trace.state {
		if trace.state.fetch_error != 0 { return errno(trace.state.fetch_error) }
		return trace.state.fetched_fd
	}
}

fn (services &TestServices) decode_address(bytes &[]u8) ?Destination {
	trace := services.trace.get()
	rlock trace.state {
		if !trace.state.decode { return none }
		return Destination{ address: bytes.clone(), family: af_inet }
	}
}

fn (services &TestServices) connect_tcp(_ u64, _ &OwnedFd, _ &Destination, _ int, listener &OwnedFd, id u64) !TcpOutcome {
	assert listener.is_valid(id)
	trace := services.trace.get()
	lock trace.state {
		trace.state.tcp_calls++
		return trace.state.tcp
	}
}

fn (services &TestServices) connect_udp(_ u64, _ &Destination) {
	trace := services.trace.get()
	lock trace.state {
		trace.state.udp_calls++
	}
}

struct Harness implements Drop {
	trace        arc.Arc[Trace]
	native       arc.Arc[Native]
	shared_state arc.Arc[Shared]
	execution    arc.Arc[Execution]
}

fn new_harness() Harness {
	trace := arc.new(Trace{})
	native := arc.new(Native{ api: TestNative{ trace: trace.clone() } })
	services := arc.new(ServiceHost{ api: TestServices{ trace: trace.clone() } })
	shared_state := arc.new(new_shared(native.clone(), services, 9000))
	execution := arc.new(new_execution(1, 2, 3, own_fd(&native, 9001)))
	return Harness{trace, native, shared_state, execution}
}

@[markused]
fn (mut h Harness) drop() {
	h.execution.drop()
	h.shared_state.drop()
	h.native.drop()
	h.trace.drop()
}

fn put(trace &Trace, address u64, bytes []u8) {
	lock trace.state {
		for i, b in bytes { trace.state.memory[address + u64(i)] = b }
	}
}

fn test_request_page_boundaries_short_reads_status_cache_and_integer_registers() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 4094, [u8(`a`), `b`, `c`, 0])
	request := Request{
		listener: &h.execution.get().listener
		tid:      41
		args:     [
			u64(4094),
			u64(0x12345678ffffffff),
			0,
			0,
			0,
			0,
		]!
	}
	assert request.read_string(0)! == 'abc'.bytes()
	assert request.int_arg(1) == -1
	assert request.umask() == 0o027
	assert (request.status() or { panic('status') }).tgid == 41
	rlock trace.state {
		assert trace.state.reads == [u64(4094), 4096]
		assert trace.state.read_lengths == [2, 4096]
		assert trace.state.status_reads == 1
	}
	request.read_bytes(4094, 5) or {
		assert err.code() == efault
		return
	}
	assert false
}

fn test_live_policy_groups_handlers_remembers_rules_and_write_denials_use_erofs() {
	h := new_harness()
	trace := h.trace.get()
	request := Request{ listener: &h.execution.get().listener, tid: 41 }
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	lock trace.state {
		trace.state.rules = {
			'read:/a':  WireAccess{ kind: .ask, handler: 1 }
			'write:/b': WireAccess{ kind: .ask, handler: 1 }
			'read:/c':  WireAccess{ kind: .ask, handler: 2 }
		}
		trace.state.rules_after_ask = {
			'read:/c': WireAccess{ kind: .deny }
		}
	}
	checks := [RequestedAccess{.read, '/a'}, RequestedAccess{.write, '/b'},
		RequestedAccess{.read, '/c'}]
	broker.authorize(&checks) or { assert err.code() == eacces }
	rlock trace.state {
		assert trace.state.asks.len == 1
		assert trace.state.asks[0].requests.len == 2
		assert trace.state.denials[0][0].path == '/c'
	}
	lock trace.state {
		trace.state.rules = {
			'write:/readonly': WireAccess{ kind: .deny }
		}
	}
	broker.authorize(&[RequestedAccess{.write, '/readonly'}]) or {
		assert err.code() == erofs
		return
	}
	assert false
}

fn test_read_open_uses_sandbox_mount_and_holds_checked_object_until_reopen() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, '/document\x00'.bytes())
	request := Request{
		listener: &h.execution.get().listener
		tid:      41
		args:     [
			u64(100),
			0,
			0,
			0,
			0,
			0,
		]!
	}
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	mut response := broker.open_file(at_fdcwd, 0, o_rdonly | o_cloexec, 0)!
	assert response.kind == .install_fd && response.cloexec
	rlock trace.state {
		assert trace.state.opens[0].path == '/proc/41/root'
		assert trace.state.resolves[0].root != 9000
		assert trace.state.opens[1].path == '/proc/self/fd/50'
		assert trace.state.opens[1].flags & o_noctty != 0
		assert 50 in trace.state.closed
	}
	response.drop()
	rlock trace.state {
		assert trace.state.closed.contains(10002)
	}
}

fn test_create_umask_and_concurrent_entry_fallback_preserve_nofollow() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, '/new\x00'.bytes())
	lock trace.state {
		trace.state.resolve_specs = [ResolvedSpec{ kind: .entry, fd: 51, name: 'new' }]
		trace.state.fd_paths[51] = '/work'
		trace.state.open_results = [-eexist, 61]
	}
	request := Request{
		listener: &h.execution.get().listener
		tid:      41
		args:     [
			u64(100),
			0,
			0,
			0,
			0,
			0,
		]!
	}
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	mut response := broker.open_file(at_fdcwd, 0, o_creat | o_rdwr, 0o777)!
	response.drop()
	rlock trace.state {
		assert trace.state.resolves[0].root == 9000
		assert trace.state.opens[0].flags & (o_excl | o_nofollow) == (o_excl | o_nofollow)
		assert trace.state.opens[0].mode == 0o750
		assert trace.state.opens[1].flags & o_creat == 0
		assert trace.state.opens[1].flags & o_nofollow != 0
		assert trace.state.closed == [51, 61]
	}
}

fn test_recycled_target_releases_resolution_without_acting() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, '/file\x00'.bytes())
	lock trace.state {
		trace.state.invalidate_resolution = true
	}
	request := Request{
		listener: &h.execution.get().listener
		tid:      41
		args:     [
			u64(100),
			0,
			0,
			0,
			0,
			0,
		]!
	}
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	broker.open_file(at_fdcwd, 0, o_wronly, 0) or { assert err.code() == esrch }
	rlock trace.state {
		assert trace.state.closed == [50]
		assert trace.state.opens.len == 0
		assert trace.state.calls.len == 0
	}
}

fn test_process_group_signal_emulation_excludes_foreign_processes_and_self_for_all() {
	h := new_harness()
	trace := h.trace.get()
	request := Request{ listener: &h.execution.get().listener, tid: 41 }
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	assert broker.kill(0, 15)!.kind == .success
	rlock trace.state {
		assert trace.state.signals == [41, 42]
	}
	lock trace.state {
		trace.state.signals.clear()
	}
	assert broker.kill(-1, 15)!.kind == .success
	rlock trace.state {
		assert trace.state.signals == [42]
	}
	broker.process_or_group(1, 7, 0, 1) or { assert err.code() == eperm }
	broker.kill(-2147483648, 0) or {
		assert err.code() == einval
		return
	}
	assert false
}

fn test_abstract_unix_address_is_copied_and_never_continued() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, [u8(1), 0, 0, `x`])
	request := Request{ listener: &h.execution.get().listener, tid: 41 }
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	assert broker.connect(5, 100, 4)!.kind == .success
	rlock trace.state {
		assert trace.state.unix_calls == [[u8(1), 0, 0, `x`]]
		assert trace.state.unix_kinds == [UnixCall.connect]
		assert trace.state.closed == [200]
	}
}

fn test_ip_tcp_and_udp_network_outcomes_keep_target_socket_alive_and_release_it() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, [u8(2), 0, 1, 2])
	lock trace.state {
		trace.state.domain = af_inet
		trace.state.tcp = .relayed
	}
	request := Request{ listener: &h.execution.get().listener, tid: 41 }
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	assert broker.connect(5, 100, 4)!.kind == .success
	lock trace.state {
		trace.state.socket_type = sock_dgram
		trace.state.protocol = ipproto_udp
	}
	assert broker.connect(5, 100, 4)!.kind == .continue_call
	rlock trace.state {
		assert trace.state.tcp_calls == 1
		assert trace.state.udp_calls == 1
		assert trace.state.closed == [200, 200]
	}
}

fn test_notification_addfd_fallback_and_owned_native_descriptor_close() {
	h := new_harness()
	trace := h.trace.get()
	fd := C.open(c'/dev/null', 0, 0)
	assert fd >= 0
	lock trace.state {
		trace.state.real_fd = fd
		trace.state.add_results = [-einval, 73]
	}
	request := Request{ listener: &h.execution.get().listener, id: 91, tid: 41 }
	send_response(&request, install_response(own_fd(&h.native, fd), true))
	assert C.fcntl(fd, 1, 0) == -1
	rlock trace.state {
		assert trace.state.closed == [fd]
		assert trace.state.adds.len == 2
		assert trace.state.adds[0].flags == addfd_flag_send
		assert trace.state.adds[1].flags == 0
		assert trace.state.adds[0].newfd_flags == u32(o_cloexec)
		assert trace.state.replies == [NotificationResponse{ id: 91, val: 73 }]
	}
}

fn test_scope_drop_closes_listener_host_root_and_cached_root_exactly_once() {
	mut h := new_harness()
	trace := h.trace.clone()
	weak := h.native.downgrade()
	request := Request{ listener: &h.execution.get().listener, tid: 41 }
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	assert broker.sandbox_root()!.raw() == 10001
	assert broker.sandbox_root()!.raw() == 10001
	h.drop()
	value := trace.get()
	rlock value.state {
		assert value.state.closed == [9001, 10001, 9000]
	}
	if _ := weak.upgrade() {
		assert false, 'native services retained after every owning fd/context was dropped'
	}
}

fn test_existing_mkdir_refuses_before_policy_prompt_and_mutation() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, '/existing\x00'.bytes())
	lock trace.state {
		trace.state.resolve_specs = [ResolvedSpec{ kind: .entry, fd: 51, name: 'existing' }]
		trace.state.entry_exists = true
		trace.state.rules = {
			'write:/work/object/existing': WireAccess{ kind: .ask, handler: 1 }
		}
	}
	request := Request{
		listener: &h.execution.get().listener
		tid:      41
		args:     [
			u64(100),
			0,
			0,
			0,
			0,
			0,
		]!
	}
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	broker.mkdir(at_fdcwd, 0, 0o777) or { assert err.code() == eexist }
	rlock trace.state {
		assert trace.state.asks.len == 0
		assert trace.state.calls.len == 0
		assert trace.state.closed == [51]
	}
}

fn test_rename_and_hard_link_reject_policy_widening_before_native_change() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, '/old\x00'.bytes())
	put(trace, 200, '/new\x00'.bytes())
	lock trace.state {
		trace.state.resolve_specs = [
			ResolvedSpec{ kind: .entry, fd: 52, name: 'new' },
			ResolvedSpec{ kind: .entry, fd: 51, name: 'old' },
		]
		trace.state.entry_exists = true
		trace.state.wide = true
	}
	request := Request{
		listener: &h.execution.get().listener
		tid:      41
		args:     [
			u64(100),
			200,
			0,
			0,
			0,
			0,
		]!
	}
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	broker.rename(PathArg{at_fdcwd, 0}, PathArg{at_fdcwd, 1}, 0) or { assert err.code() == eacces }
	lock trace.state {
		trace.state.entry_exists = false
		trace.state.resolve_specs = [
			ResolvedSpec{ kind: .entry, fd: 54, name: 'old' },
			ResolvedSpec{ kind: .entry, fd: 53, name: 'new' },
		]
	}
	broker.link(PathArg{at_fdcwd, 0}, PathArg{at_fdcwd, 1}, 0) or { assert err.code() == eacces }
	broker.link(PathArg{at_fdcwd, 0}, PathArg{at_fdcwd, 1}, at_empty_path) or { assert err.code() == eperm }
	rlock trace.state {
		assert trace.state.calls.len == 0
		assert trace.state.closed == [52, 51, 54, 53]
	}
}

fn test_path_unix_socket_uses_authorized_pinned_object_and_releases_both_descriptors() {
	h := new_harness()
	trace := h.trace.get()
	mut address := [u8(1), 0]
	address << '/socket\x00'.bytes()
	put(trace, 100, address)
	lock trace.state {
		trace.state.stats[50] = FileStat{ mode: s_ifsock }
		trace.state.fd_paths[50] = '/socket'
	}
	request := Request{ listener: &h.execution.get().listener, tid: 41 }
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	assert broker.connect(5, 100, 10)!.kind == .success
	rlock trace.state {
		assert trace.state.unix_calls.len == 1
		assert trace.state.unix_calls[0][2..] == '/proc/self/fd/50\x00'.bytes()
		assert trace.state.closed == [50, 200]
	}
}

fn test_utimens_field_decoding_and_access_flag_masking_preserve_write_authorization() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, '/object\x00'.bytes())
	mut times := []u8{}
	for field in [i64(11), 22, 33, 44] {
		for shift in 0 .. 8 { times << u8(u64(field) >> u32(shift * 8)) }
	}
	put(trace, 200, times)
	request := Request{
		listener: &h.execution.get().listener
		tid:      41
		args:     [
			u64(0xffffffffffffff9c),
			100,
			200,
			u64(at_symlink_nofollow),
			0,
			0,
		]!
	}
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	assert broker.utimens()!.kind == .success
	assert broker.access(at_fdcwd, 1, 4, at_symlink_nofollow | at_eaccess)!.kind == .success
	rlock trace.state {
		assert trace.state.calls[0].kind == .utimensat
		assert trace.state.calls[0].times == [TimeSpec{11, 22}, TimeSpec{33, 44}]
		assert trace.state.calls[1].kind == .faccessat
		assert trace.state.calls[1].flags == at_eaccess
		assert trace.state.resolves.all(!it.mode.follow)
	}
}

fn test_foreign_proc_and_deleted_objects_are_rejected_and_atomic_addfd_needs_no_send() {
	h := new_harness()
	trace := h.trace.get()
	put(trace, 100, '/object\x00'.bytes())
	lock trace.state {
		trace.state.fd_paths[50] = '/proc/99/environ'
	}
	request := Request{
		listener: &h.execution.get().listener
		tid:      41
		args:     [
			u64(100),
			0,
			0,
			0,
			0,
			0,
		]!
	}
	policy := PolicySnapshot{}
	broker := Broker{ shared_state: h.shared_state.get(), execution: h.execution.get(), request: &request, policy: &policy }
	broker.open_file(at_fdcwd, 0, o_wronly, 0) or { assert err.code() == eacces }
	lock trace.state {
		trace.state.fd_paths[50] = '/work/deleted (deleted)'
	}
	broker.open_file(at_fdcwd, 0, o_wronly, 0) or { assert err.code() == enoent }
	send_response(&request, install_response(own_fd(&h.native, 71), false))
	rlock trace.state {
		assert trace.state.opens.len == 0
		assert trace.state.adds.len == 1
		assert trace.state.replies.len == 0
		assert trace.state.closed == [50, 50, 71]
	}
}
