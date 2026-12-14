// SPDX-License-Identifier: GPL-3.0-or-later
module httpproxy

import os
import sync.arc

fn log(platform &arc.Arc[NativePlatform], level string, message string) { platform.get().api.log(&level, &message) }

fn runtime_state(config ProxyConfig) arc.Arc[RuntimeState] {
	upstream := if value := config.upstream { ?UpstreamProxy(value.clone()) } else { ?UpstreamProxy(none) }
	return arc.new(RuntimeState{allowlist: config.allowlist.clone(), upstream: upstream, events: config.events.clone(), platform: config.platform.clone(), active_connections: arc.new_atomic(0)})
}

pub fn spawn_proxy(config ProxyConfig) !ProxyHandle {
	listener := config.platform.get().api.bind_tcp_loopback(0) or { return error('failed to bind proxy listener on 127.0.0.1:0: ${err.msg()}') }
	port := listener.port() or { return error('failed to read proxy local addr: ${err.msg()}') }
	// Inform the parent before starting the accept loop; sends never block.
	config.events.get().sender.send(ProxyEvent{kind: .ready, port: port}) or {}
	shutdown := arc.new_atomic(false)
	platform := config.platform.clone()
	state := runtime_state(config)
	name := 'http-proxy-listener'
	native_thread := platform.get().api.spawn_listener(ListenerTask{listener: listener, state: state, shutdown: shutdown.clone()}, &name, 128 * 1024) or { return error('failed to spawn proxy listener thread: ${err.msg()}') }
	return ProxyHandle{port_number: port, shutdown: shutdown, platform: platform, listener_thread: [native_thread]}
}

pub fn spawn_unix_temp(config ProxyConfig) !ProxyHandle {
	directory := unique_temp_socket_directory(&config.platform)
	path := os.join_path(directory, 'proxy.sock')
	return spawn_unix_with_cleanup(path, directory, config)!
}

pub fn spawn_unix(path &string, config ProxyConfig) !ProxyHandle {
	return spawn_unix_with_cleanup(path.clone(), none, config)!
}

pub fn spawn_unix_with_cleanup(path string, cleanup_directory ?string, config ProxyConfig) !ProxyHandle {
	parent := os.dir(path)
	if parent != '' {
		config.platform.get().api.create_dir_all(&parent) or { return error('failed to create proxy socket directory ${parent}: ${err.msg()}') }
	}
	if config.platform.get().api.path_exists(&path) {
		config.platform.get().api.remove_file(&path) or { return error('failed to remove stale proxy socket ${path}: ${err.msg()}') }
	}
	listener := config.platform.get().api.bind_unix(&path) or { return error('failed to bind proxy Unix socket ${path}: ${err.msg()}') }
	port := reserve_loopback_port(&config.platform)!
	config.events.get().sender.send(ProxyEvent{kind: .ready, port: port}) or {}
	shutdown := arc.new_atomic(false)
	platform := config.platform.clone()
	state := runtime_state(config)
	name := 'http-proxy-unix-listener'
	native_thread := platform.get().api.spawn_listener(ListenerTask{listener: listener, state: state, shutdown: shutdown.clone(), unix_socket: true}, &name, 128 * 1024) or { return error('failed to spawn proxy Unix listener thread: ${err.msg()}') }
	return ProxyHandle{port_number: port, socket_path_value: path, has_socket_path: true, cleanup_directory: cleanup_directory or { '' }, has_cleanup_directory: cleanup_directory != none, shutdown: shutdown, platform: platform, listener_thread: [native_thread]}
}

pub fn (handle &ProxyHandle) port() u16 { return handle.port_number }
pub fn (handle &'a ProxyHandle) socket_path['a]() ?&'a string {
	if handle.has_socket_path { return &handle.socket_path_value }
	return none
}

pub fn (mut handle ProxyHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	handle.shutdown.store(true)
	// Waking accept requires an actual self-connection, not only the flag.
	if handle.has_socket_path { handle.platform.get().api.wake_unix(&handle.socket_path_value) or {} } else { handle.platform.get().api.wake_tcp(handle.port_number) or {} }
	for handle.listener_thread.len > 0 {
		native_thread := handle.listener_thread.pop()
		native_thread.join() or { log(&handle.platform, 'warn', '[http_proxy] listener thread panicked') }
	drop_owned(native_thread)
	}
	if handle.has_socket_path {
		path := &handle.socket_path_value
		handle.platform.get().api.remove_file(path) or {
			if err.code() != 2 { log(&handle.platform, 'debug', '[http_proxy] failed to remove proxy Unix socket ${*path}: ${err.msg()}') }
		}
	}
	if handle.has_cleanup_directory {
		directory := &handle.cleanup_directory
		handle.platform.get().api.remove_dir(directory) or {
			if err.code() != 2 { log(&handle.platform, 'debug', '[http_proxy] failed to remove proxy socket directory ${*directory}: ${err.msg()}') }
		}
	}
	unsafe { handle.listener_thread.free() }
	unsafe { handle.socket_path_value.free() }
	unsafe { handle.cleanup_directory.free() }
	handle.shutdown.drop()
	handle.platform.drop()
}

pub fn unique_temp_socket_directory(platform &arc.Arc[NativePlatform]) string {
	// The native counter is a process-wide atomic fetch_add, including across
	// distinct platform handles. unix_nanos returns zero before the Unix epoch.
	counter := platform.get().api.next_socket_counter()
	nanos := platform.get().api.unix_nanos()
	return os.join_path(platform.get().api.temp_dir(), 'zed-proxy-${platform.get().api.process_id()}-${nanos}-${counter}')
}

pub fn reserve_loopback_port(platform &arc.Arc[NativePlatform]) !u16 {
	listener := platform.get().api.bind_tcp_loopback(0) or { return error('failed to reserve proxy bridge port: ${err.msg()}') }
	return listener.port() or { return error('failed to read reserved proxy bridge port: ${err.msg()}') }
}

pub fn run_listener(task ListenerTask) {
	for {
		if stream := task.listener.accept() {
			if task.shutdown.load() { log(&task.state.get().platform, 'debug', '[http_proxy] listener stopping (shutdown signaled)'); break }
			spawn_connection(stream, &task.state)
		} else {
			if task.shutdown.load() { break }
			// EMFILE and other transient accept failures do not stop the loop.
			log(&task.state.get().platform, 'warn', '[http_proxy] accept failed: ${err.msg()}')
		}
	}
}

pub fn run_unix_listener(task ListenerTask) {
	for {
		if stream := task.listener.accept() {
			if task.shutdown.load() { log(&task.state.get().platform, 'debug', '[http_proxy] Unix listener stopping (shutdown signaled)'); break }
			spawn_connection(stream, &task.state)
		} else {
			if task.shutdown.load() { break }
			log(&task.state.get().platform, 'warn', '[http_proxy] Unix accept failed: ${err.msg()}')
		}
	}
}

pub fn (task ListenerTask) run() {
	if task.unix_socket { run_unix_listener(task) } else { run_listener(task) }
}

pub fn spawn_connection(stream ClientStream, state &arc.Arc[RuntimeState]) {
	previous := state.get().active_connections.add(1)
	if previous >= max_concurrent_connections {
		state.get().active_connections.sub(1)
		log(&state.get().platform, 'warn', '[http_proxy] dropping connection: ${max_concurrent_connections} connections already active')
		return
	}
	slot := ConnectionSlot{state: state.clone()}
	name := 'http-proxy-conn'
	state.get().platform.get().api.spawn_connection(ConnectionTask{stream: stream, state: state.clone(), slot: slot}, &name, 128 * 1024) or {
		log(&state.get().platform, 'warn', '[http_proxy] failed to spawn connection thread: ${err.msg()}')
	}
}

pub fn (task ConnectionTask) run() {
	// The slot remains owned until handler return, including the error path.
	slot := task.slot
	state := task.state
	platform := state.get().platform.clone()
	defer { drop_owned(slot); drop_owned(state); drop_owned(platform) }
	platform.get().api.handle_connection(task.stream, state.clone()) or {
		log(&platform, 'debug', '[http_proxy] connection handler error: ${err.msg()}')
	}
}
