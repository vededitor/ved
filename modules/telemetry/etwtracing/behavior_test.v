module etwtracing

#include "@VMODROOT/modules/telemetry/etwtracing/ownership_checks/flow_counters.h"

fn C.etwf_reset()
fn C.etwf_event(int, int)
fn C.etwf_count() int
fn C.etwf_code(int) int
fn C.etwf_arg(int) int
fn C.etwf_drop(int)
fn C.etwf_drop_count(int) int
fn C.etwf_fail(int)
fn C.etwf_failure() int
fn C.etwf_read() int
fn C.etwf_write(&u8, int) int
fn C.etwf_written(int) &char
fn C.etwf_writes_count() int
fn C.etwf_wait(int) int

fn flow_written(index int) string { return unsafe { C.etwf_written(index).vstring().clone() } }

fn flow_codes() []int {
	mut codes := []int{}
	for i in 0 .. C.etwf_count() { codes << C.etwf_code(i) }
	return codes
}

fn flow_failure(code int) bool { return C.etwf_failure() == code }

struct FlowNative implements Owned, Drop {
	windows        bool = true
	block_read     bool
	elevation_code u64 = 33
mut:
	incoming []string
	released bool
}

fn (mut api FlowNative) drop() {
	if api.released { return }
	api.released = true
	unsafe { api.incoming.free() }
	C.etwf_drop(1000)
}

fn (api &FlowNative) supported() bool { return api.windows }

fn (_ &FlowNative) release_resource(_ ResourceKind, id u64) { C.etwf_drop(int(id)) }

fn (_ &FlowNative) remove_file(path &string) ! {
	assert *path == '/tmp/zed-etw-42.sock'
	C.etwf_event(1, 0)
	if flow_failure(1) { return error('remove failure') }
}

fn (_ &FlowNative) temp_dir() string { return '/tmp'.to_owned() }

fn (_ &FlowNative) process_id() u32 { return 42 }

fn (_ &FlowNative) current_exe() !string {
	C.etwf_event(3, 0)
	if flow_failure(3) { return error('exe failure') }
	return '/app/zed.exe'.to_owned()
}

fn (_ &FlowNative) bind_socket(path &string) !u64 {
	assert *path == '/tmp/zed-etw-42.sock'
	C.etwf_event(2, 0)
	if flow_failure(2) { return error('bind failure') }
	return 10
}

fn (_ &FlowNative) accept_socket(listener u64) !u64 {
	assert listener == 10
	C.etwf_event(5, 0)
	if flow_failure(5) { return error('accept failure') }
	return 11
}

fn (_ &FlowNative) split_socket(socket u64) SplitIds {
	assert socket == 11
	C.etwf_event(6, 0)
	return SplitIds{12, 13}
}

fn (api &FlowNative) launch_elevated(operation &string, file &string, args &string, hidden bool) u64 {
	assert *operation == 'runas' && *file == '/app/zed.exe' && hidden
	assert *args == '--record-etw-trace --etw-socket "/tmp/zed-etw-42.sock"' || *args == '--record-etw-trace --etw-zed-pid 42 --etw-socket "/tmp/zed-etw-42.sock"'
	C.etwf_event(4, 0)
	return api.elevation_code
}

fn (_ &FlowNative) write_all(_ u64, text &string) ! {
	C.etwf_event(21, 0)
	if flow_failure(21) { return error('write failure') }
	assert C.etwf_write(text.str, text.len) == 1
}

fn (_ &FlowNative) flush(_ u64) ! {
	C.etwf_event(22, 0)
	if flow_failure(22) { return error('flush failure') }
}

fn (api &FlowNative) read_line(_ u64) !string {
	index := C.etwf_read()
	if flow_failure(30) { return error('read failure') }
	if api.block_read && C.etwf_wait(1) == 0 {
		return error('timed out waiting for concurrent write')
	}
	if index >= api.incoming.len { return ''.to_owned() }
	return api.incoming[index].clone()
}

fn (_ &FlowNative) log_error(_ &string) { C.etwf_event(40, 0) }

fn (_ &FlowNative) path_join(base &string, name &string) string {
	assert *base == '/tmp' && *name == 'zed-etw-42.sock'
	return '/tmp/zed-etw-42.sock'.to_owned()
}

fn (_ &FlowNative) debug_string(value &string) string {
	if *value == 'control\x1b.etl' { return '"control\\u{1b}.etl"'.to_owned() }
	return '"${*value}"'
}

fn (_ &FlowNative) serialize(message &WireMessage) !string {
	C.etwf_event(20, 0)
	if flow_failure(20) { return error('serialize failure') }
	if message.domain == .command {
		if message.command == .save {
			return '{"type":"Save","output_path":"${message.output_path}"}'
		}
		return '{"type":"Cancel"}'.to_owned()
	}
	return match message.status {
		.started { '{"type":"Started"}'.to_owned() }
		.cancelled { '{"type":"Cancelled"}'.to_owned() }
		.stopped { '{"type":"Stopped","output_path":"${message.output_path}"}' }
		.error { '{"type":"Error","message":"${message.message}"}' }
	}
}

fn (_ &FlowNative) deserialize(line &string, domain MessageDomain) !WireMessage {
	C.etwf_event(31, 0)
	if flow_failure(31) { return error('deserialize failure') }
	if domain == .command {
		return match *line {
			'{"type":"Cancel"}' { WireMessage{ domain: .command, command: .cancel } }
			'{"type":"Save","output_path":"trace.etl"}' {
				WireMessage{ domain: .command, command: .save, output_path: 'trace.etl' }
			}
			else { return error('invalid command') }
		}
	}
	return match *line {
		'{"type":"Started"}' { WireMessage{ domain: .status, status: .started } }
		'{"type":"Cancelled"}' { WireMessage{ domain: .status, status: .cancelled } }
		'{"type":"Stopped","output_path":"trace.etl"}' {
			WireMessage{ domain: .status, status: .stopped, output_path: 'trace.etl' }
		}
		'control-path' { WireMessage{ domain: .status, status: .stopped, output_path: 'control\x1b.etl' } }
		'{"type":"Error","message":"failed"}' {
			WireMessage{ domain: .status, status: .error, message: 'failed' }
		}
		else { return error('invalid status') }
	}
}

fn (_ &FlowNative) connect_socket(_ &string) !u64 {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) co_initialize_multithreaded() ! {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) create_instance(_ &string, _ ClassId, _ u32) !u64 {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) profile_load_file(_ u64, _ &string, _ &string) ComCall {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) profile_load_string(_ u64, _ &string) ComCall {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) collection_add(_ u64, _ u64, _ i16) ComCall {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) control_start(_ u64, _ u64) ComCall {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) control_cancel(_ u64) ComCall { panic('unexpected WPR method in workflow test') }

fn (_ &FlowNative) control_save(_ u64, _ &string, _ u64) ComCall {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) cast(_ u64, _ ResourceKind) ?u64 {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) format_error(_ i32, _ u64) ?FormattedError {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) parsing_line(_ u64) ?u32 { panic('unexpected WPR method in workflow test') }

fn (_ &FlowNative) parsing_column(_ u64) ?u32 { panic('unexpected WPR method in workflow test') }

fn (_ &FlowNative) info_string(_ u64, _ InfoString) ?string {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) control_object_type(_ u64) ?ObjectType {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) control_hresult(_ u64) ?HResult {
	panic('unexpected WPR method in workflow test')
}

fn (_ &FlowNative) inner_error(_ u64) ?u64 { panic('unexpected WPR method in workflow test') }

struct FlowUi implements Owned, Drop {
mut:
	runtime    Runtime
	notes      []Notification
	starts     []StartJob
	monitors   []MonitorJob
	dialogs    []SaveDialogJob
	actions    []Action
	revealed   []string
	dismissals int
	released   bool
}

fn (mut ui FlowUi) drop() {
	if ui.released { return }
	ui.released = true
	for ui.notes.len > 0 { drop_owned(ui.notes.pop()) }
	for ui.starts.len > 0 { drop_owned(ui.starts.pop()) }
	for ui.monitors.len > 0 { drop_owned(ui.monitors.pop()) }
	for ui.dialogs.len > 0 { drop_owned(ui.dialogs.pop()) }
	unsafe {
		ui.notes.free()
		ui.starts.free()
		ui.monitors.free()
		ui.dialogs.free()
		ui.actions.free()
		ui.revealed.free()
	}
	ui.runtime.drop()
}

fn (mut ui FlowUi) register_action(action Action) { ui.actions << action }

fn (mut ui FlowUi) show_notification(note Notification) {
	C.etwf_event(60, C.etwf_drop_count(13))
	ui.notes << note
}

fn (mut ui FlowUi) prompt_for_new_path(initial &string, suggested &string) Resource {
	assert *initial == '' && *suggested == 'zed-trace.etl'
	C.etwf_event(61, 0)
	return resource(&ui.runtime, .dialog, 500)
}

fn (mut ui FlowUi) spawn_start(job StartJob) { ui.starts << job }

fn (mut ui FlowUi) spawn_monitor(job MonitorJob) { ui.monitors << job }

fn (mut ui FlowUi) spawn_save_dialog(job SaveDialogJob) { ui.dialogs << job }

fn (mut ui FlowUi) reveal_path(path &string) { ui.revealed << path.clone() }

fn (mut ui FlowUi) emit_dismiss() { ui.dismissals++ }

fn (mut ui FlowUi) take_start() StartJob { return ui.starts.pop() }

fn (mut ui FlowUi) take_monitor() MonitorJob { return ui.monitors.pop() }

fn (mut ui FlowUi) take_dialog() SaveDialogJob { return ui.dialogs.pop() }

fn (mut ui FlowUi) take_note() Notification { return ui.notes.pop() }

fn (ui &FlowUi) message() string { return ui.notes[ui.notes.len - 1].message.clone() }

fn flow_runtime(api FlowNative) Runtime { return unsafe { native_runtime(api) } }

fn flow_install(mut app AppState, runtime &Runtime) {
	mut session := launch_etw_recording(runtime, none) or { panic(err) }
	defer { session.drop() }
	app.sessions << session.take_handle()
	drop_owned(session.take_reader())
}

fn test_profile_xml_and_portable_init() {
	without := heap_tracing_profile(none)
	with := heap_tracing_profile(u32(42))
	assert !without.contains('<HeapProcessId')
	assert with.contains('<HeapProcessId Value="42"/>')
	assert with.contains('<FileCompression Value="true"/>')
	assert with.contains('ZedHeap.Verbose.Memory')
	C.etwf_reset()
	mut runtime := flow_runtime(FlowNative{ windows: false })
	mut app := new_app_state()
	mut ui := FlowUi{ runtime: runtime.clone() }
	init(mut app, mut ui, false)
	assert ui.actions.len == 0 && !app.active()
	launch_etw_recording(&runtime, none) or { assert err.msg() == 'ETW tracing is only available on Windows' }
	assert flow_codes().len == 0
	init(mut app, mut ui, true)
	assert ui.actions == [Action.record, .record_with_heap, .save, .cancel]
	ui.drop()
	app.drop()
	runtime.drop()
	assert C.etwf_drop_count(1000) == 1
}

fn test_launch_order_retained_handles_and_failure_cleanup() {
	for heap in [false, true] {
		C.etwf_reset()
		mut runtime := flow_runtime(FlowNative{ incoming: ['{"type":"Started"}\n'] })
		mut session := launch_etw_recording(&runtime, if heap { ?u32(42) } else { ?u32(none) }) or { panic(err) }
		assert flow_codes()[..8] == [1, 2, 3, 4, 5, 6, 30, 31]
		assert C.etwf_drop_count(11) == 1
		assert C.etwf_drop_count(10) == 0 && C.etwf_drop_count(12) == 0 && C.etwf_drop_count(13) == 0
		session.drop()
		assert C.etwf_drop_count(10) == 1 && C.etwf_drop_count(12) == 1 && C.etwf_drop_count(13) == 1
		codes := flow_codes()
		assert codes[codes.len - 3..] == [1, 90, 90]
		runtime.drop()
		assert C.etwf_drop_count(1000) == 1
	}
	for stage in [1, 2, 3, 5, 30, 31] {
		C.etwf_reset()
		C.etwf_fail(stage)
		mut runtime := flow_runtime(FlowNative{ incoming: ['{"type":"Started"}\n'] })
		if stage == 1 {
			mut session := launch_etw_recording(&runtime, none) or { panic(err) }
			session.drop()
		} else {
			launch_etw_recording(&runtime, none) or { assert err.msg().len > 0 }
			assert flow_codes().filter(it == 1).len == 1
			assert C.etwf_drop_count(10) == if stage == 2 { 0 } else { 1 }
			assert C.etwf_drop_count(11) == if stage in [30, 31] { 1 } else { 0 }
		}
		runtime.drop()
		assert C.etwf_drop_count(1000) == 1
	}
}

fn test_launch_rejects_elevation_and_unexpected_handshakes() {
	for code in [u64(0), u64(32)] {
		C.etwf_reset()
		mut runtime := flow_runtime(FlowNative{ elevation_code: code })
		launch_etw_recording(&runtime, none) or { assert err.msg() == 'ShellExecuteW failed to launch elevated process (code: ${code})' }
		assert flow_codes() == [1, 2, 3, 4, 90]
		assert C.etwf_drop_count(10) == 1
		runtime.drop()
		assert C.etwf_drop_count(1000) == 1
	}
	messages := ['{"type":"Error","message":"failed"}\n', '{"type":"Cancelled"}\n', 'control-path',
		'']
	expected := ['Subprocess reported error during start: failed',
		'Unexpected status from subprocess: Cancelled',
		'Unexpected status from subprocess: Stopped { output_path: "control\\u{1b}.etl" }',
		'Wait for Started status: Socket closed before a message was received']
	for i, input in messages {
		C.etwf_reset()
		mut runtime := flow_runtime(FlowNative{ incoming: [input.clone()] })
		launch_etw_recording(&runtime, none) or { assert err.msg() == expected[i] }
		assert flow_codes().filter(it == 1).len == 1
		for id in [10, 11, 12, 13] {
			assert C.etwf_drop_count(id) == 1
		}
		runtime.drop()
		assert C.etwf_drop_count(1000) == 1
	}
}

fn test_wire_newline_flush_error_contexts_and_unicode_trim() {
	for stage in [0, 20, 21, 22] {
		C.etwf_reset()
		C.etwf_fail(stage)
		mut runtime := flow_runtime(FlowNative{})
		mut writer := resource(&runtime, .write_half, 13)
		message := WireMessage{ domain: .command, command: .cancel }
		send_json(&writer, &message) or {
			expected := match stage {
				20 { 'Serialize message: serialize failure' }
				21 { 'Write to socket: write failure' }
				else { 'Flush socket: flush failure' }
			}
			assert err.msg() == expected
		}
		assert flow_codes() == match stage {
			20 { [20] }
			21 { [20, 21] }
			else { [20, 21, 22] }
		}
		if stage in [0, 22] {
			assert flow_written(0) == '{"type":"Cancel"}\n'
		} else {
			assert C.etwf_writes_count() == 0
		}
		writer.drop()
		runtime.drop()
		assert C.etwf_drop_count(13) == 1 && C.etwf_drop_count(1000) == 1
	}
	inputs := ['\u00a0\u3000{"type":"Cancelled"}\r\n\u0085', '', '\u00a0\u3000', 'invalid']
	for i, input in inputs {
		C.etwf_reset()
		mut runtime := flow_runtime(FlowNative{ incoming: [input.clone()] })
		mut reader := resource(&runtime, .read_half, 12)
		if result := recv_json(&reader, .status) {
			assert i == 0 && result.status == .cancelled
		} else {
			assert i > 0
			assert err.msg() == if i == 1 {
				'Socket closed before a message was received'
			} else {
				'Parse message: invalid status'
			}
		}
		assert flow_codes() == if i == 1 { [30] } else { [30, 31] }
		reader.drop()
		runtime.drop()
		assert C.etwf_drop_count(12) == 1 && C.etwf_drop_count(1000) == 1
	}
	C.etwf_reset()
	C.etwf_fail(30)
	mut runtime := flow_runtime(FlowNative{})
	mut reader := resource(&runtime, .read_half, 12)
	recv_json(&reader, .status) or { assert err.msg() == 'Read from socket: read failure' }
	assert flow_codes() == [30]
	reader.drop()
	runtime.drop()
}

fn flow_read_in_background(reader Resource) bool {
	mut owner := reader
	defer { owner.drop() }
	message := recv_json(&owner, .status) or { return false }
	return message.status == .cancelled
}

fn test_blocked_status_read_allows_concurrent_command_write() {
	C.etwf_reset()
	mut runtime := flow_runtime(FlowNative{ block_read: true, incoming: ['{"type":"Cancelled"}\n'] })
	mut reader := resource(&runtime, .read_half, 12)
	mut writer := resource(&runtime, .write_half, 13)
	task := spawn flow_read_in_background(reader.clone())
	assert C.etwf_wait(0) == 1
	message := WireMessage{ domain: .command, command: .cancel }
	send_json(&writer, &message) or { panic(err) }
	completed := task.wait()
	assert completed
	assert flow_written(0) == '{"type":"Cancel"}\n'
	reader.drop()
	writer.drop()
	runtime.drop()
	assert C.etwf_drop_count(12) == 1 && C.etwf_drop_count(13) == 1 && C.etwf_drop_count(1000) == 1
}

fn test_action_launch_jobs_and_final_status_clear_before_notification() {
	for final_line in ['{"type":"Stopped","output_path":"trace.etl"}\n', '{"type":"Cancelled"}\n',
		'{"type":"Error","message":"failed"}\n', '{"type":"Started"}\n', ''] {
		C.etwf_reset()
		mut runtime := flow_runtime(FlowNative{ incoming: ['{"type":"Started"}\n', final_line.clone()] })
		mut app := new_app_state()
		mut ui := FlowUi{ runtime: runtime.clone() }
		dispatch_action(.record_with_heap, mut app, &runtime, mut ui)
		dispatch_action(.record, mut app, &runtime, mut ui)
		assert ui.starts.len == 2 && !app.active()
		drop_owned(ui.take_start())
		job := ui.take_start()
		job.execute(mut app, mut ui)
		assert flow_state(&app) == .recording && ui.monitors.len == 1
		assert ui.message() == 'ETW recording started'
		dispatch_action(.record, mut app, &runtime, mut ui)
		assert ui.starts.len == 0 && ui.message() == 'ETW recording is already in progress'
		monitor := ui.take_monitor()
		monitor.execute(mut app, mut ui)
		assert !app.active()
		message := ui.message()
		if final_line.contains('Stopped') {
			assert message == 'ETW trace saved to trace.etl'
		} else if final_line.contains('Cancelled') {
			assert message == 'ETW recording cancelled'
		} else if final_line.contains('Error') {
			assert message == 'ETW recording failed: failed'
		} else if final_line.contains('Started') {
			assert message == 'ETW recording ended unexpectedly'
		} else {
			assert message == 'Failed to complete ETW recording: Receive status from subprocess: Socket closed before a message was received'
		}
		assert C.etwf_code(C.etwf_count() - 1) == 60 && C.etwf_arg(C.etwf_count() - 1) == 1
		events := flow_codes()
		assert events[events.len - 5..] == [90, 1, 90, 90, 60]
		for id in [10, 11, 12, 13] {
			assert C.etwf_drop_count(id) == 1
		}
		if final_line.contains('Stopped') {
			mut note := ui.take_note()
			assert (note.primary_label() or { panic('missing primary action') }) == 'Show in File Manager'
			assert note.click(mut ui) && note.click(mut ui)
			assert ui.revealed == ['trace.etl', 'trace.etl'] && ui.dismissals == 2
			note.drop()
		}
		ui.drop()
		app.drop()
		runtime.drop()
		assert C.etwf_drop_count(1000) == 1
	}
	C.etwf_reset()
	C.etwf_fail(2)
	mut runtime := flow_runtime(FlowNative{})
	mut app := new_app_state()
	mut ui := FlowUi{ runtime: runtime.clone() }
	start_etw_recording(&app, none, &runtime, mut ui)
	job := ui.take_start()
	job.execute(mut app, mut ui)
	assert !app.active() && ui.monitors.len == 0
	assert ui.message() == 'Failed to start ETW recording: Bind Unix socket for ETW IPC: bind failure'
	ui.drop()
	app.drop()
	runtime.drop()
	assert C.etwf_drop_count(1000) == 1
}

fn test_ui_dialog_resume_save_failures_and_late_completion() {
	for outcome in [DialogKind.cancelled, .channel_dropped, .error, .picked] {
		C.etwf_reset()
		mut runtime := flow_runtime(FlowNative{ incoming: ['{"type":"Started"}\n'] })
		mut app := new_app_state()
		mut ui := FlowUi{ runtime: runtime.clone() }
		flow_install(mut app, &runtime)
		save_etw_recording('ignored.etl'.to_owned(), mut app, mut ui)
		assert flow_state(&app) == .recording && C.etwf_writes_count() == 0
		prompt_for_etw_output_path(mut app, mut ui)
		assert flow_state(&app) == .choosing_output_path && ui.dialogs.len == 1
		prompt_for_etw_output_path(mut app, mut ui)
		assert ui.dialogs.len == 1 && ui.message() == 'ETW recording is already waiting for a save location'
		job := ui.take_dialog()
		job.complete(DialogOutcome{ kind: outcome, output_path: 'trace.etl', message: 'dialog failed' }, mut app, mut ui)
		assert C.etwf_drop_count(500) == 1
		if outcome == .picked {
			assert flow_state(&app) == .stopping && ui.message() == 'Stopping ETW recording...'
			assert flow_written(0) == '{"type":"Save","output_path":"trace.etl"}\n'
			resume_etw_recording(mut app)
			assert flow_state(&app) == .stopping
			prompt_for_etw_output_path(mut app, mut ui)
			assert ui.message() == 'ETW recording is already stopping'
		} else {
			assert flow_state(&app) == .recording && C.etwf_writes_count() == 0
			if outcome == .error {
				assert ui.message() == 'Failed to pick save location: dialog failed'
			}
		}
		ui.drop()
		app.drop()
		runtime.drop()
		assert C.etwf_drop_count(1000) == 1
	}
	for stage in [20, 21, 22] {
		C.etwf_reset()
		mut runtime := flow_runtime(FlowNative{ incoming: ['{"type":"Started"}\n'] })
		mut app := new_app_state()
		mut ui := FlowUi{ runtime: runtime.clone() }
		flow_install(mut app, &runtime)
		prompt_for_etw_output_path(mut app, mut ui)
		C.etwf_fail(stage)
		job := ui.take_dialog()
		job.complete(DialogOutcome{ kind: .picked, output_path: 'trace.etl' }, mut app, mut ui)
		assert flow_state(&app) == .recording && ui.message().starts_with('Failed to stop ETW recording: ')
		ui.drop()
		app.drop()
		runtime.drop()
		assert C.etwf_drop_count(1000) == 1
	}
}

fn test_cancel_states_failures_and_late_dialog_do_not_resume_stopping() {
	for outcome in [DialogKind.cancelled, .channel_dropped, .error, .picked] {
		C.etwf_reset()
		mut runtime := flow_runtime(FlowNative{ incoming: ['{"type":"Started"}\n'] })
		mut app := new_app_state()
		mut ui := FlowUi{ runtime: runtime.clone() }
		flow_install(mut app, &runtime)
		prompt_for_etw_output_path(mut app, mut ui)
		cancel_etw_recording(mut app, mut ui)
		assert flow_state(&app) == .stopping && ui.message() == 'Cancelling ETW recording...'
		assert flow_written(0) == '{"type":"Cancel"}\n'
		job := ui.take_dialog()
		job.complete(DialogOutcome{ kind: outcome, output_path: 'too-late.etl', message: 'late error' }, mut app, mut ui)
		assert flow_state(&app) == .stopping && C.etwf_writes_count() == 1 && C.etwf_drop_count(500) == 1
		cancel_etw_recording(mut app, mut ui)
		assert ui.message() == 'ETW recording is already stopping' && C.etwf_writes_count() == 1
		ui.drop()
		app.drop()
		runtime.drop()
		assert C.etwf_drop_count(1000) == 1
	}
	for choosing in [false, true] {
		for stage in [0, 20, 21, 22] {
			C.etwf_reset()
			mut runtime := flow_runtime(FlowNative{ incoming: ['{"type":"Started"}\n'] })
			mut app := new_app_state()
			mut ui := FlowUi{ runtime: runtime.clone() }
			flow_install(mut app, &runtime)
			if choosing { prompt_for_etw_output_path(mut app, mut ui) }
			C.etwf_fail(stage)
			cancel_etw_recording(mut app, mut ui)
			if stage == 0 {
				assert flow_state(&app) == .stopping
			} else {
				assert flow_state(&app) == .recording && ui.message().starts_with('Failed to cancel ETW recording: ')
			}
			ui.drop()
			app.drop()
			runtime.drop()
			assert C.etwf_drop_count(500) == if choosing { 1 } else { 0 }
			assert C.etwf_drop_count(1000) == 1
		}
	}
}

fn test_empty_app_notification_click_and_abandoned_jobs_release() {
	C.etwf_reset()
	mut runtime := flow_runtime(FlowNative{})
	mut app := new_app_state()
	mut ui := FlowUi{ runtime: runtime.clone() }
	prompt_for_etw_output_path(mut app, mut ui)
	assert ui.message() == 'No active ETW recording to stop'
	cancel_etw_recording(mut app, mut ui)
	assert ui.message() == 'No active ETW recording to cancel'
	save_etw_recording('ignored'.to_owned(), mut app, mut ui)
	resume_etw_recording(mut app)
	mut note := ui.take_note()
	assert note.primary_label() == none && !note.click(mut ui) && ui.dismissals == 0
	note.drop()
	start_etw_recording(&app, none, &runtime, mut ui)
	start_etw_recording(&app, u32(42), &runtime, mut ui)
	assert runtime.strong_count() == 4
	ui.drop()
	assert runtime.strong_count() == 1
	app.drop()
	runtime.drop()
	assert C.etwf_drop_count(1000) == 1
	C.etwf_reset()
	mut runtime2 := flow_runtime(FlowNative{ incoming: ['{"type":"Started"}\n'] })
	mut app2 := new_app_state()
	mut ui2 := FlowUi{ runtime: runtime2.clone() }
	start_etw_recording(&app2, none, &runtime2, mut ui2)
	job := ui2.take_start()
	job.execute(mut app2, mut ui2)
	prompt_for_etw_output_path(mut app2, mut ui2)
	assert C.etwf_drop_count(12) == 0 && C.etwf_drop_count(500) == 0
	ui2.drop()
	assert C.etwf_drop_count(12) == 1 && C.etwf_drop_count(500) == 1
	assert C.etwf_drop_count(10) == 0 && C.etwf_drop_count(13) == 0
	app2.drop()
	runtime2.drop()
	for id in [10, 11, 12, 13, 500, 1000] {
		assert C.etwf_drop_count(id) == 1
	}
}

fn flow_state(app &AppState) SessionState { return app.state() or { panic('missing session') } }
