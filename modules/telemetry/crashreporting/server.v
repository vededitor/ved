module crashreporting

import sync.arc
import modules.foundation.utilpaths

// An exclusive mutable server borrow is the V equivalent of holding the source
// mutexes. One complete SetTags message updates the map before the borrow ends.
pub struct CrashServer {
pub:
	shutdown       arc.Atomic[bool]
	has_connection arc.Atomic[bool]
	logs_dir       string
pub mut:
	initialization_params  ?InitCrashHandler
	panic_info             ?CrashPanic
	active_gpu             ?GpuSpecs
	tags                   map[string]string
	abort_message_location ?AbortMessageLocation
}

pub fn new_server(logs_dir string) CrashServer {
	return CrashServer{ logs_dir: logs_dir, shutdown: arc.new_atomic(false), has_connection: arc.new_atomic(false) }
}

pub struct TimeoutTask implements Owned {
pub:
	shutdown       arc.Atomic[bool]
	has_connection arc.Atomic[bool]
}

pub fn (task TimeoutTask) run() { if !task.has_connection.load() { task.shutdown.store(true) } }

pub struct ServerSession implements Owned {
pub mut:
	server        CrashServer
	timeout       ?TimeoutTask
	elapsed       u64
	last_activity u64
	active        bool = true
}

// The native server adapter polls this session. It owns the handler and the
// timeout task, rather than starting an unobservable thread in a test process.
pub fn crash_server(socket &string, logs_dir string, mut env Environment) ?ServerSession {
	if env.server_bind_error != '' {
		log(mut env, 'info', "Couldn't create socket, there may already be a running crash server")
		return none
	}
	env.events << 'bind:${*socket}'
	server := new_server(logs_dir)
	timeout := TimeoutTask{ shutdown: server.shutdown.clone(), has_connection: server.has_connection.clone() }
	env.events << 'spawn_thread:CrashServerTimeout:10000'
	env.events << 'server_run:60000'
	if env.server_run_error != '' { panic('failed to run server: ${env.server_run_error}') }
	return ServerSession{ server: server, timeout: timeout }
}

pub fn (mut session ServerSession) advance(milliseconds u64) {
	session.elapsed += milliseconds
	if session.elapsed >= crash_handler_connect_timeout_ms && session.has_timeout() {
		// The timeout's atomics may be borrowed while it is retained by the session.
		if !session.server.has_connection.load() { session.server.shutdown.store(true) }
		session.timeout = none
	}
	if session.server.shutdown.load() || (session.server.has_connection.load() && session.elapsed - session.last_activity >= crash_handler_ping_timeout_ms) {
		session.active = false
	}
}

pub fn (mut session ServerSession) connected() LoopAction {
	session.last_activity = session.elapsed
	return session.server.on_client_connected(1)
}

pub fn (mut session ServerSession) ping() { session.last_activity = session.elapsed }

pub fn (mut session ServerSession) disconnected() LoopAction {
	session.active = false
	return session.server.on_client_disconnected(0)
}

pub fn (server &CrashServer) create_minidump_file(mut env Environment) !CreatedFile {
	data := (server.initialization_params or { panic('Missing initialization data') }).clone()
	path := with_extension(join_path(&server.logs_dir, &data.session_id, env.platform), 'dmp', env.platform)
	file := env.adapters.create_file(&path, mut env)!
	return CreatedFile{ file: file, path: path }
}

pub fn (server &CrashServer) on_minidump_created(result DumpResult, mut env Environment) LoopAction {
	mut minidump_error := ?string(none)
	if result.failure != none {
		minidump_error = (result.failure or { panic('checked dump error') }).clone()
	} else {
		if file := result.file {
			env.adapters.flush_file(&file, mut env) or {}
			close_file(file, mut env)
		} else {
			panic('successful dump has no file')
		}
		// The source closes the writer before reopening it for zstd compression.
		original := env.adapters.open_file(&result.path, mut env) or { panic(err) }
		compressed_path := with_extension(result.path.clone(), 'zstd', env.platform)
		compressed := env.adapters.create_file(&compressed_path, mut env) or { panic(err) }
		env.adapters.compress_zstd(&original, &compressed, 0, mut env) or {}
		close_file(original, mut env)
		close_file(compressed, mut env)
		env.adapters.rename_file(&compressed_path, &result.path, mut env) or { panic(err) }
	}
	mut gpus := []GpuInfo{}
	if env.platform == .linux || env.platform == .freebsd {
		gpus = env.adapters.read_gpus(mut env) or {
			log(mut env, 'warning', 'Failed to collect GPU information for crash report: ${err}')
			[]GpuInfo{}
		}
	}
	mut abort_message := ?string(none)
	if env.platform == .linux {
		if location := server.abort_message_location {
			abort_message = read_abort_message(location, mut env)
		}
	}
	init_data := (server.initialization_params or { panic('not initialized') }).clone()
	panic_info := if server.panic_info != none {
		?CrashPanic((server.panic_info or { panic('checked panic info') }).clone())
	} else {
		none
	}
	active_gpu := if server.active_gpu != none {
		?GpuSpecs((server.active_gpu or { panic('checked GPU info') }).clone())
	} else {
		none
	}
	info := CrashInfo{ init: init_data, panic: panic_info, minidump_error: minidump_error, abort_message: abort_message, gpus: gpus, active_gpu: active_gpu, tags: server.tags.clone() }
	path := with_extension(join_path(&server.logs_dir, &info.init.session_id, env.platform), 'json', env.platform)
	env.adapters.write_file(&path, encode_crash_info(&info), mut env) or {}
	return .exit
}

pub fn (mut server CrashServer) on_message(_kind u32, buffer []u8) {
	message := decode_message(&buffer) or { panic('invalid init data: ${err}') }
	match message.kind {
		.init { server.initialization_params = message.init_data.clone() }
		.panic_info { server.panic_info = message.panic_data.clone() }
		.gpu_info { server.active_gpu = message.gpu.clone() }
		.abort_message_location { server.abort_message_location = message.location }
		.shutdown { server.shutdown.store(true) }
		.set_tags {
			for i in 0 .. message.updates.len {
				update := &message.updates[i]
				if update.value != none {
					server.tags[update.key.clone()] = (update.value or { panic('checked tag value') }).clone()
				} else {
					server.tags.delete(update.key)
				}
			}
		}
	}
}

pub fn (server &CrashServer) on_client_disconnected(_clients int) LoopAction { return .exit }

pub fn (server &CrashServer) on_client_connected(_clients int) LoopAction {
	server.has_connection.store(true)
	return .continue_loop
}

fn path_style(platform Platform) utilpaths.PathStyle {
	return if platform == .windows { .windows } else { .unix }
}

fn join_path(directory &string, name &string, platform Platform) string {
	style := path_style(platform)
	base := utilpaths.path(directory.clone(), style)
	child := utilpaths.path(name.clone(), style)
	joined := utilpaths.path_join(&base, &child)
	return joined.raw.clone()
}

fn with_extension(raw string, extension string, platform Platform) string {
	value := utilpaths.path(raw.clone(), path_style(platform))
	parts := utilpaths.components(&value)
	if parts.values.len == 0 || parts.values.last().kind != .normal { return raw }
	last := parts.values.last()
	mut end := last.end
	mut dot := -1
	for i in last.start .. last.end { if raw[i] == `.` { dot = i } }
	if dot > last.start { end = dot }
	if extension.len == 0 { return raw[..end].clone() }
	return raw[..end] + '.' + extension
}

fn (session &ServerSession) has_timeout() bool { return session.timeout != none }
