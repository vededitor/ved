module etwtracing

pub struct EtwSessionHandle implements Owned, Drop {
mut:
	writer      Resource
	listener    Resource
	socket_path string
	state       SessionState
	runtime     Runtime
	released    bool
}

pub fn (mut handle EtwSessionHandle) drop() {
	if handle.released { return }
	handle.released = true
	handle.runtime.native_remove_file(&handle.socket_path) or {}
	handle.writer.drop()
	handle.listener.drop()
	handle.runtime.drop()
	unsafe { handle.socket_path.free() }
}

pub struct EtwSession implements Owned, Drop {
mut:
	readers  []Resource
	handles  []EtwSessionHandle
	released bool
}

pub fn (mut session EtwSession) drop() {
	if session.released { return }
	session.released = true
	for session.readers.len > 0 { drop_owned(session.readers.pop()) }
	for session.handles.len > 0 { drop_owned(session.handles.pop()) }
	unsafe {
		session.readers.free()
		session.handles.free()
	}
}

fn (mut session EtwSession) take_handle() EtwSessionHandle { return session.handles.pop() }

fn (mut session EtwSession) take_reader() Resource { return session.readers.pop() }

fn status_debug(status &StatusMessage, runtime &Runtime) string {
	return match status.kind {
		.started { 'Started'.to_owned() }
		.cancelled { 'Cancelled'.to_owned() }
		.stopped { 'Stopped { output_path: ${runtime.native_debug_string(&status.output_path)} }' }
		.error { 'Error { message: ${runtime.native_debug_string(&status.message)} }' }
	}
}

pub fn launch_etw_recording(runtime &Runtime, heap_pid ?u32) !EtwSession {
	if !runtime.native_supported() { return error('ETW tracing is only available on Windows') }
	temporary := runtime.native_temp_dir()
	socket_name := 'zed-etw-${runtime.native_process_id()}.sock'
	socket_path := runtime.native_path_join(&temporary, &socket_name)
	runtime.native_remove_file(&socket_path) or {}
	listener_id := runtime.native_bind_socket(&socket_path) or { return error('Bind Unix socket for ETW IPC: ${err.msg()}') }
	mut listener := resource(runtime, .listener, listener_id)
	defer { listener.drop() }
	executable := runtime.native_current_exe() or { return error('Failed to get current exe path: ${err.msg()}') }
	mut heap_argument := ''
	if pid := heap_pid { heap_argument = ' --etw-zed-pid ${pid}' }
	launch_arguments := '--record-etw-trace${heap_argument} --etw-socket "${socket_path}"'
	operation := 'runas'
	code := runtime.native_launch_elevated(&operation, &executable, &launch_arguments, true)
	if code <= 32 {
		return error('ShellExecuteW failed to launch elevated process (code: ${code})')
	}
	stream_id := runtime.native_accept_socket(listener.id()) or { return error('Accept subprocess connection: ${err.msg()}') }
	mut stream := resource(runtime, .socket, stream_id)
	defer { stream.drop() }
	halves := runtime.native_split_socket(stream.id())
	mut reader := resource(runtime, .read_half, halves.reader)
	defer { reader.drop() }
	mut writer := resource(runtime, .write_half, halves.writer)
	defer { writer.drop() }
	message := recv_json(&reader, .status) or { return error('Wait for Started status: ${err.msg()}') }
	status := decoded_status(message)
	match status.kind {
		.started {}
		.error { return error('Subprocess reported error during start: ${status.message}') }
		else { return error('Unexpected status from subprocess: ${status_debug(&status, runtime)}') }
	}
	handle := EtwSessionHandle{ writer: writer.clone(), listener: listener.clone(), socket_path: socket_path.clone(), state: .recording, runtime: runtime.clone() }
	return EtwSession{ readers: [reader.clone()], handles: [handle] }
}

pub struct AppState implements Owned, Drop {
mut:
	sessions []EtwSessionHandle
	released bool
}

pub fn new_app_state() AppState { return AppState{} }

pub fn (app &AppState) active() bool { return app.sessions.len > 0 }

pub fn (app &AppState) state() ?SessionState {
	if app.sessions.len == 0 { return none }
	return app.sessions[0].state
}

fn (mut app AppState) clear_session() {
	for app.sessions.len > 0 { drop_owned(app.sessions.pop()) }
}

pub fn (mut app AppState) drop() {
	if app.released { return }
	app.released = true
	app.clear_session()
	unsafe { app.sessions.free() }
}

fn send_to_session(app &AppState, command &Command) ! {
	wire := command_message(command)
	send_json(&app.sessions[0].writer, &wire)!
}

pub struct StartJob implements Owned, Drop {
	heap_pid ?u32
mut:
	runtime  Runtime
	released bool
}

pub fn (mut job StartJob) drop() {
	if job.released { return }
	job.released = true
	job.runtime.drop()
}

pub fn (job StartJob) execute(mut app AppState, mut ui UiApi) {
	mut owner := job
	defer { owner.drop() }
	mut session := launch_etw_recording(&owner.runtime, owner.heap_pid) or {
		show_etw_notification('Failed to start ETW recording: ${err.msg()}', mut ui)
		return
	}
	defer { session.drop() }
	app.clear_session()
	app.sessions << session.take_handle()
	show_etw_notification('ETW recording started'.to_owned(), mut ui)
	ui.spawn_monitor(MonitorJob{ reader: session.take_reader() })
}

pub struct MonitorJob implements Owned, Drop {
mut:
	reader   Resource
	released bool
}

pub fn (mut job MonitorJob) drop() {
	if job.released { return }
	job.released = true
	job.reader.drop()
}

pub fn (job MonitorJob) execute(mut app AppState, mut ui UiApi) {
	mut owner := job
	defer { owner.drop() }
	result := recv_json(&owner.reader, .status) or {
		message := 'Receive status from subprocess: ${err.msg()}'
		owner.drop()
		app.clear_session()
		show_etw_status_notification(StatusOutcome{ error: message }, mut ui)
		return
	}
	owner.drop()
	app.clear_session()
	show_etw_status_notification(StatusOutcome{ status: decoded_status(result) }, mut ui)
}
