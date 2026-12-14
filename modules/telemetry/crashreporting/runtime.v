module crashreporting

import sync.arc

pub struct InitCallbacks {
pub:
	socket_path fn (u32) string                     = default_socket_path
	wait_timer  fn (u64, mut Environment)           = default_wait
	spawn       fn (KeepaliveTask, mut Environment) = default_spawn_keepalive
}

fn default_socket_path(pid u32) string { return 'zed-crash-${pid}.sock' }

fn default_wait(ms u64, mut env Environment) { env.waits << ms }

fn default_spawn_keepalive(task KeepaliveTask, mut env Environment) { env.keepalives << task }

pub struct InitFuture implements Owned {
	crash_init InitCrashHandler
	callbacks  InitCallbacks
mut:
	started bool
	elapsed u64
	socket  string
	child   ?arc.Arc[NativeHandle]
}

pub struct InitPoll implements Owned {
pub:
	pending ?InitFuture
	client  ?arc.Arc[Client]
}

pub struct KeepaliveTask implements Owned {
pub:
	client     arc.Arc[Client]
	handler    NativeHandle
	child      arc.Arc[NativeHandle]
	wait_timer fn (u64, mut Environment) = default_wait
}

// Construction performs no native operation. Each poll executes until the next
// retry timer, making the caller's executor responsible for resuming the future.
pub fn init(crash_init InitCrashHandler, callbacks InitCallbacks) InitFuture {
	return connect_and_keepalive(crash_init, callbacks)
}

pub fn connect_and_keepalive(crash_init InitCrashHandler, callbacks InitCallbacks) InitFuture {
	return InitFuture{ crash_init: crash_init, callbacks: callbacks }
}

pub fn (future InitFuture) poll(mut env Environment) InitPoll {
	mut next := future
	if !next.started {
		exe := env.adapters.current_exe(&env) or { panic('unable to find ourselves: ${err}') }
		socket := next.callbacks.socket_path(env.pid)
		child := spawn_crash_handler(&exe, &socket, mut env)
		next.child = arc.new(child)
		next.socket = socket
		next.started = true
		log(mut env, 'info', 'spawning crash handler process')
	}
	client := env.adapters.connect(next.socket.clone(), mut env) or {
		next.elapsed += 100
		next.callbacks.wait_timer(100, mut env)
		return InitPoll{ pending: next }
	}
	log(mut env, 'info', 'connected to crash handler process after ${next.elapsed}ms')
	shared := arc.new(client)
	env.panic_client = shared.clone()
	log(mut env, 'info', 'panic handler registered')
	env.signal_client = shared.clone()
	handler := env.adapters.attach_handler(mut env) or { panic('failed to attach signal handler: ${err}') }
	log(mut env, 'info', 'crash signal handlers installed')
	send_crash_server_message(&shared, CrashServerMessage{ kind: .init, init_data: next.crash_init.clone() }, mut env)
	if env.platform == .linux && env.gnu {
		if address := abort_message_address(mut env) {
			send_crash_server_message(&shared, CrashServerMessage{ kind: .abort_message_location, location: AbortMessageLocation{ pid: env.pid, address: address } }, mut env)
		}
	}
	child := (next.child or { panic('started child missing') }).clone()
	if env.platform == .linux { env.events << 'set_ptracer:${child.get().id}' }
	log(mut env, 'info', 'crash handler registered')
	next.callbacks.spawn(KeepaliveTask{ client: shared.clone(), handler: handler, child: child, wait_timer: next.callbacks.wait_timer }, mut env)
	dispose_future(next)
	return InitPoll{ client: shared }
}

pub fn (outcome InitPoll) take_pending() !InitFuture {
	if pending := outcome.pending { return pending }
	return error('initialization already completed')
}

pub fn (outcome InitPoll) take_client() !arc.Arc[Client] {
	if client := outcome.client { return client }
	return error('initialization is pending')
}

pub fn keepalive_step(task KeepaliveTask, mut env Environment) ?KeepaliveTask {
	env.adapters.ping(task.client.get(), mut env) or {
		detail := if env.platform == .windows {
			'ping failed: ${err}'
		} else {
			'ping failed: ${err}, process exit status: ${env.client_status}'
		}
		log(mut env, 'error', detail)
		return none
	}
	task.wait_timer(10000, mut env)
	return task
}

pub fn poll_keepalive(mut env Environment) {
	if env.keepalives.len == 0 { return }
	task := env.keepalives.pop_left()
	if retained := keepalive_step(task, mut env) { env.keepalives << retained }
}

pub fn force_backtrace(mut env Environment) { env.force_backtrace_installed = true }

pub fn trigger_backtrace_hook(message &string, mut env Environment) {
	if !env.force_backtrace_installed {
		env.old_panic_hook(message, mut env)
		return
	}
	env.variables['RUST_BACKTRACE'] = '1'
	env.old_panic_hook(message, mut env)
	if env.platform == .macos { env.events << 'exit:1' }
}

pub fn handle_crash(context CrashContext, mut env Environment) bool {
	if !env.requested_dump.compare_and_swap(false, true) { return true }
	if env.platform == .macos { suspend_all_other_threads(mut env) }
	if env.signal_client == none { panic('signal handler not initialized') }
	// Retain an explicit local owner while native callbacks borrow Client.
	client := (env.signal_client or { panic('checked signal client') }).clone()
	env.adapters.ping(client.get(), mut env) or {}
	mut success := true
	env.adapters.request_dump(client.get(), context, mut env) or {
		log(mut env, 'stderr', 'failed to request dump: ${err}')
		success = false
	}
	if env.platform == .macos { resume_all_other_threads(mut env) }
	return success
}

pub fn panic_hook(crash_client arc.Arc[Client], message &string, location ?Location, mut env Environment) {
	redacted := strip_user_string_from_panic(message)
	span := if location != none {
		'${location.file}:${location.line}'
	} else {
		''
	}
	where := if location != none {
		'${location.file}:${location.line}:${location.column}'
	} else {
		'<unknown>'
	}
	thread_name := (env.thread_name or { '<unnamed>' }).clone()
	log(mut env, 'error', "thread '${thread_name}' panicked at ${where}:\n${redacted}...")
	send_crash_server_message(&crash_client, CrashServerMessage{ kind: .panic_info, panic_data: CrashPanic{ message: redacted, span: span } }, mut env)
	log(mut env, 'error', 'triggering a crash to generate a minidump...')
	if env.platform == .macos { set_panic_thread_id(mut env) }
	if env.platform == .windows { env.events << 'simulate_exception:234' }
	env.adapters.abort_process(mut env)
}

pub fn set_panic_thread_id(mut env Environment) {
	env.panic_thread_id.store(env.current_thread)
	env.events << 'panic_thread:${env.current_thread}'
}

pub fn suspend_all_other_threads(mut env Environment) {
	env.events << 'task_threads'
	for thread_id in env.threads {
		if thread_id != env.current_thread { env.events << 'thread_suspend:${thread_id}' }
	}
}

pub fn resume_all_other_threads(mut env Environment) {
	env.events << 'task_threads'
	for thread_id in env.threads {
		if thread_id != env.current_thread { env.events << 'thread_resume:${thread_id}' }
	}
}

pub fn spawn_crash_handler(exe &string, socket_name &string, mut env Environment) NativeHandle {
	request := SpawnRequest{
		executable:                       exe.clone()
		arguments:                        ['--crash-handler', socket_name.clone()]
		command_line_utf16:               if env.platform == .windows {
			utf16_command('"${*exe}" --crash-handler "${*socket_name}"')
		} else {
			[]u16{}
		}
		force_off_feedback:               env.platform == .windows
		close_process_and_thread_handles: env.platform == .windows
	}
	handle := env.adapters.spawn_process(&request, mut env) or { panic('unable to spawn server process: ${err}') }
	if env.platform == .windows {
		env.events << 'CloseHandle(process)'
		env.events << 'CloseHandle(thread)'
		dispose_handle(handle)
		return new_native_handle(0, external_release)
	}
	return handle
}

fn dispose_handle(handle NativeHandle) { _ = handle.id }

fn utf16_command(value string) []u16 {
	mut units := []u16{}
	for r in value.runes() {
		v := u32(r)
		if v <= 0xffff {
			units << u16(v)
		} else {
			c := v - 0x10000
			units << u16(0xd800 + (c >> 10))
			units << u16(0xdc00 + (c & 0x3ff))
		}
	}
	units << u16(0)
	return units
}

fn dispose_future(future InitFuture) { _ = future.started }
