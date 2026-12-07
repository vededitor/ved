// vtest vflags: -ownership
module httpproxy

import sync.arc

struct Trace {
mut:
	steps []string
	listeners []ListenerTask
	events []ProxyEvent
	logs []string
	removed_files []string
	removed_dirs []string
	created []string
	stale bool
	spawn_error bool
	handler_error bool
	listener_error bool
	join_error bool
	handled int
	listeners_closed arc.Atomic[int] = arc.new_atomic(0)
	streams_closed arc.Atomic[int] = arc.new_atomic(0)
	threads_closed arc.Atomic[int] = arc.new_atomic(0)
	counter arc.Atomic[u64] = arc.new_atomic(u64(0))
}

struct TestEvents { trace arc.Arc[Trace] }
fn (events &TestEvents) send(event ProxyEvent) ! {
	mut trace := unsafe { events.trace.get() }
	trace.steps << 'ready'
	trace.events << event
}
struct TestAllowlist {}
fn (policy &TestAllowlist) allows_any() bool { return false }
fn (policy &TestAllowlist) allows(host &string) bool { return *host == 'example.org' }
struct TestSocket { closed arc.Atomic[int] }
fn (socket &TestSocket) close() { socket.closed.add(1) }
struct TestListener { trace arc.Arc[Trace] unix_socket bool }
fn (listener &TestListener) accept() !ClientStream { return own_stream(if listener.unix_socket { StreamKind.unix } else { StreamKind.tcp }, TestSocket{closed: listener.trace.get().streams_closed.clone()}) }
fn (listener &TestListener) port() !u16 { return 8123 }
fn (listener &TestListener) close() { listener.trace.get().listeners_closed.add(1) }
struct TestThread { trace arc.Arc[Trace] }
fn (native_thread &TestThread) join() ! {
	mut trace := unsafe { native_thread.trace.get() }
	trace.steps << 'join'
	task := trace.listeners.pop()
	task.run()
	if trace.join_error { return error('panic') }
}
fn (native_thread &TestThread) close() { native_thread.trace.get().threads_closed.add(1) }

struct TestPlatform { trace arc.Arc[Trace] }
fn (platform &TestPlatform) bind_tcp_loopback(port u16) !Listener {
	assert port == 0
	mut trace := unsafe { platform.trace.get() }
	trace.steps << 'bind_tcp'
	return own_listener(TestListener{trace: platform.trace.clone()})
}
fn (platform &TestPlatform) bind_unix(path &string) !Listener {
	mut trace := unsafe { platform.trace.get() }
	trace.steps << 'bind_unix:${*path}'
	return own_listener(TestListener{trace: platform.trace.clone(), unix_socket: true})
}
fn (platform &TestPlatform) spawn_listener(task ListenerTask, name &string, stack_size int) !ThreadHandle {
	assert stack_size == 128 * 1024
	mut trace := unsafe { platform.trace.get() }
	trace.steps << 'spawn:${*name}'
	if trace.listener_error { drop_owned(task); return error('unavailable') }
	trace.listeners << task
	return own_thread(TestThread{trace: platform.trace.clone()})
}
fn (platform &TestPlatform) spawn_connection(task ConnectionTask, name &string, stack_size int) ! {
	assert *name == 'http-proxy-conn' && stack_size == 128 * 1024
	if platform.trace.get().spawn_error { drop_owned(task); return error('resource limit') }
	task.run()
}
fn (platform &TestPlatform) handle_connection(stream ClientStream, state arc.Arc[RuntimeState]) ! {
	defer { drop_owned(stream); drop_owned(state) }
	assert state.get().active_connections.load() == 1
	host := 'example.org'
	assert state.get().allowlist.get().allowlist.allows(&host)
	mut trace := unsafe { platform.trace.get() }
	trace.handled++
	if trace.handler_error { return error('handler failed') }
}
fn (platform &TestPlatform) create_dir_all(path &string) ! { mut trace := unsafe { platform.trace.get() }; trace.created << path.clone() }
fn (platform &TestPlatform) path_exists(path &string) bool { return platform.trace.get().stale }
fn (platform &TestPlatform) remove_file(path &string) ! { mut trace := unsafe { platform.trace.get() }; trace.removed_files << path.clone() }
fn (platform &TestPlatform) remove_dir(path &string) ! { mut trace := unsafe { platform.trace.get() }; trace.removed_dirs << path.clone() }
fn (platform &TestPlatform) wake_tcp(port u16) ! { mut trace := unsafe { platform.trace.get() }; trace.steps << 'wake_tcp:${port}' }
fn (platform &TestPlatform) wake_unix(path &string) ! { mut trace := unsafe { platform.trace.get() }; trace.steps << 'wake_unix:${*path}' }
fn (platform &TestPlatform) temp_dir() string { return '/tmp' }
fn (platform &TestPlatform) process_id() int { return 7 }
fn (platform &TestPlatform) unix_nanos() u64 { return 100 }
fn (platform &TestPlatform) next_socket_counter() u64 { return platform.trace.get().counter.add(1) }
fn (platform &TestPlatform) log(level &string, message &string) { mut trace := unsafe { platform.trace.get() }; trace.logs << '${*level}: ${*message}' }

fn config(trace &arc.Arc[Trace]) ProxyConfig {
	return ProxyConfig{allowlist: arc.new(Policy{allowlist: TestAllowlist{}}), events: arc.new(Events{sender: TestEvents{trace: trace.clone()}}), platform: arc.new(NativePlatform{api: TestPlatform{trace: trace.clone()}})}
}
fn socket(trace &arc.Arc[Trace]) ClientStream { return own_stream(.tcp, TestSocket{closed: trace.get().streams_closed.clone()}) }

fn test_methods_and_policy_diagnostics() {
	connect := RequestMethod{kind: .connect}
	get := RequestMethod{kind: .http, verb: 'GET'}
	assert *connect.as_str() == 'CONNECT' && *get.as_str() == 'GET'
	for kind in [DenyKind.host_not_in_allowlist, .ip_literal_rejected, .resolved_to_forbidden_ip] {
		reason := DenyReason{kind: kind, value: 'example.org'}
		assert reason.proxy_status_error() == 'destination_ip_prohibited'
		assert reason.human_explanation().contains('example.org')
	}
	reason := DenyReason{kind: .resolved_to_forbidden_ip, value: 'local.test'}
	assert reason.human_explanation() == "host 'local.test' resolves only to loopback/private/link-local addresses, which sandbox policy blocks"
}

fn test_ready_precedes_thread_spawn_and_drop_wakes_then_joins() {
	trace := arc.new(Trace{})
	{
		proxy := spawn_proxy(config(&trace)) or { panic(err) }
		assert proxy.port() == 8123 && proxy.socket_path() == none
		assert trace.get().steps == ['bind_tcp', 'ready', 'spawn:http-proxy-listener']
		assert trace.get().events.len == 1 && trace.get().events[0].kind == .ready && trace.get().events[0].port == 8123
	}
	assert trace.get().steps[3..] == ['wake_tcp:8123', 'join']
	assert trace.get().listeners_closed.load() == 1 && trace.get().threads_closed.load() == 1
	assert trace.get().streams_closed.load() == 1 && trace.get().handled == 0
	assert trace.get().listeners.len == 0
}

fn test_unix_temp_cleanup_and_unique_directory() {
	trace := arc.new(Trace{stale: true, join_error: true})
	{
		proxy := spawn_unix_temp(config(&trace)) or { panic(err) }
		assert *(proxy.socket_path() or { panic('path') }) == '/tmp/zed-proxy-7-100-0/proxy.sock'
		assert trace.get().created == ['/tmp/zed-proxy-7-100-0']
		assert trace.get().listeners_closed.load() == 1
	}
	assert trace.get().removed_files == ['/tmp/zed-proxy-7-100-0/proxy.sock', '/tmp/zed-proxy-7-100-0/proxy.sock']
	assert trace.get().removed_dirs == ['/tmp/zed-proxy-7-100-0']
	assert trace.get().logs.any(it.contains('listener thread panicked'))
	assert trace.get().listeners_closed.load() == 2 && trace.get().threads_closed.load() == 1
	configuration := config(&trace)
	assert unique_temp_socket_directory(&configuration.platform) == '/tmp/zed-proxy-7-100-1'
}

fn test_connection_capacity_and_slot_cleanup_on_every_exit() {
	trace := arc.new(Trace{})
	state := runtime_state(config(&trace))
	spawn_connection(socket(&trace), &state)
	assert state.get().active_connections.load() == 0 && trace.get().handled == 1
	{
		mut values := unsafe { trace.get() }
		values.handler_error = true
	}
	spawn_connection(socket(&trace), &state)
	assert state.get().active_connections.load() == 0 && trace.get().handled == 2
	{
		mut values := unsafe { trace.get() }
		values.spawn_error = true
	}
	spawn_connection(socket(&trace), &state)
	assert state.get().active_connections.load() == 0 && trace.get().handled == 2
	state.get().active_connections.store(max_concurrent_connections)
	spawn_connection(socket(&trace), &state)
	assert state.get().active_connections.load() == max_concurrent_connections
	assert trace.get().streams_closed.load() == 4
	assert trace.get().logs.any(it.contains('handler failed')) && trace.get().logs.any(it.contains('failed to spawn connection thread'))
	assert trace.get().logs.any(it.contains('256 connections already active'))
}

struct TransientListener { trace arc.Arc[Trace] shutdown arc.Atomic[bool] attempts arc.Atomic[int] }
fn (listener &TransientListener) accept() !ClientStream {
	attempt := listener.attempts.add(1)
	if attempt == 0 { return error('fd exhaustion') }
	if attempt == 2 { listener.shutdown.store(true) }
	return socket(&listener.trace)
}
fn (listener &TransientListener) port() !u16 { return 8123 }
fn (listener &TransientListener) close() { listener.trace.get().listeners_closed.add(1) }
fn test_transient_accept_error_continues_and_shutdown_stops_dispatch() {
	for unix_socket in [false, true] {
		trace := arc.new(Trace{})
		shutdown := arc.new_atomic(false)
		attempts := arc.new_atomic(0)
		task := ListenerTask{listener: own_listener(TransientListener{trace: trace.clone(), shutdown: shutdown.clone(), attempts: attempts.clone()}), state: runtime_state(config(&trace)), shutdown: shutdown, unix_socket: unix_socket}
		task.run()
		assert attempts.load() == 3 && trace.get().handled == 1
		assert trace.get().streams_closed.load() == 2 && trace.get().listeners_closed.load() == 1
		assert trace.get().logs.any(it.contains('fd exhaustion'))
	}
}

fn test_spawn_failure_drops_bound_listener_and_reports_context() {
	trace := arc.new(Trace{listener_error: true})
	spawn_proxy(config(&trace)) or { assert err.msg().starts_with('failed to spawn proxy listener thread') }
	assert trace.get().listeners_closed.load() == 1
	assert trace.get().events.len == 1 && trace.get().listeners.len == 0
}
