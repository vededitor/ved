module etwtracing

#include "@VMODROOT/modules/telemetry/etwtracing/ownership_checks/wpr_counters.h"

fn C.zed_wpr_reset()
fn C.zed_wpr_bump(slot int) int
fn C.zed_wpr_count(slot int) int
fn C.zed_wpr_release(id u64)
fn C.zed_wpr_release_count(id u64) int

enum WprFailure {
	none
	create
	builtin
	add
	heap_xml
	heap_add
	start
	cancel
	save
	coinit
	connect
	initial_send
	final_send
	receive
	parse
	initial_flush
}

enum WprFormatting {
	missing
	full
	no_line
}

struct WprMock implements Owned, Drop {
	failure    WprFailure
	formatting WprFormatting
	save       bool
}

fn (mut _ WprMock) drop() { C.zed_wpr_bump(8) }

fn (_ &WprMock) supported() bool { return true }

fn (_ &WprMock) release_resource(_ ResourceKind, id u64) { C.zed_wpr_release(id) }

fn (_ &WprMock) remove_file(_ &string) ! { panic('unused WPR adapter') }

fn (_ &WprMock) temp_dir() string { panic('unused WPR adapter') }

fn (_ &WprMock) path_join(_ &string, _ &string) string { panic('unused WPR adapter') }

fn (_ &WprMock) debug_string(_ &string) string { panic('unused WPR adapter') }

fn (_ &WprMock) process_id() u32 { return 72 }

fn (_ &WprMock) current_exe() !string { panic('unused WPR adapter') }

fn (_ &WprMock) bind_socket(_ &string) !u64 { panic('unused WPR adapter') }

fn (_ &WprMock) accept_socket(_ u64) !u64 { panic('unused WPR adapter') }

fn (_ &WprMock) split_socket(_ u64) SplitIds { panic('unused WPR adapter') }

fn (mock &WprMock) connect_socket(path &string) !u64 {
	assert *path == 'parent.sock'
	C.zed_wpr_bump(12)
	if mock.failure == .connect { return error('connect failed') }
	return 400
}

fn (_ &WprMock) launch_elevated(_ &string, _ &string, _ &string, _ bool) u64 {
	panic('unused WPR adapter')
}

fn (mock &WprMock) co_initialize_multithreaded() ! {
	C.zed_wpr_bump(13)
	if mock.failure == .coinit { return error('COM failed') }
}

fn (mock &WprMock) create_instance(name &string, class ClassId, context u32) !u64 {
	assert *name == 'Zed' && context == 1
	C.zed_wpr_bump(11)
	if mock.failure == .create { return error('class failed') }
	return match class {
		.profile_collection { u64(100) }
		.profile { u64(200 + C.zed_wpr_bump(0)) }
		.control_manager { u64(300) }
	}
}

fn wpr_failed_call() ComCall { return ComCall{ failure: HResult{ code: -1, display: 'E_FAIL' } } }

fn (mock &WprMock) profile_load_file(profile u64, name &string, context &string) ComCall {
	assert profile >= 201 && profile <= 204
	assert *name == builtin_profiles[int(profile - 201)] && *context == ''
	C.zed_wpr_bump(14)
	if mock.failure == .builtin && profile == 202 { return wpr_failed_call() }
	return ComCall{}
}

fn (mock &WprMock) profile_load_string(profile u64, xml &string) ComCall {
	assert profile == 205 && xml.contains('ZedHeap.Verbose.Memory')
	C.zed_wpr_bump(15)
	if mock.failure == .heap_xml { return wpr_failed_call() }
	return ComCall{}
}

fn (mock &WprMock) collection_add(collection u64, profile u64, variant_bool i16) ComCall {
	assert collection == 100 && variant_bool == 0
	C.zed_wpr_bump(16)
	if (mock.failure == .add && profile == 202) || (mock.failure == .heap_add && profile == 205) {
		return wpr_failed_call()
	}
	return ComCall{}
}

fn (mock &WprMock) control_start(control u64, collection u64) ComCall {
	assert control == 300 && collection == 100 && C.zed_wpr_count(1) == 1
	C.zed_wpr_bump(4)
	if mock.failure == .start { return wpr_failed_call() }
	return ComCall{}
}

fn (mock &WprMock) control_cancel(control u64) ComCall {
	assert control == 300
	count := C.zed_wpr_bump(1)
	if mock.failure == .cancel && count == 2 { return wpr_failed_call() }
	return ComCall{}
}

fn (mock &WprMock) control_save(control u64, path &string, collection u64) ComCall {
	assert control == 300 && collection == 100 && *path == 'trace.etl'
	C.zed_wpr_bump(5)
	if mock.failure == .save { return wpr_failed_call() }
	return ComCall{}
}

fn (mock &WprMock) cast(source u64, kind ResourceKind) ?u64 {
	if kind == .unknown { return source + 1000 }
	if mock.formatting == .missing { return none }
	if source == 50 {
		return match kind {
			.parsing_error_info { u64(51) }
			.control_error_info { u64(52) }
			.error_info { u64(56) }
			else { return none }
		}
	}
	if source == 53 && kind == .control_error_info { return 54 }
	return none
}

fn (mock &WprMock) format_error(_ i32, source u64) ?FormattedError {
	C.zed_wpr_bump(10)
	if mock.formatting == .missing { return none }
	assert source == 50
	return FormattedError{ message: 'message', description: 'formatted', detail: 'detail' }
}

fn (mock &WprMock) parsing_line(source u64) ?u32 {
	assert source == 51
	if mock.formatting == .no_line { return none }
	return 12
}

fn (_ &WprMock) parsing_column(source u64) ?u32 {
	assert source == 51
	C.zed_wpr_bump(9)
	return 7
}

fn (_ &WprMock) info_string(source u64, field InfoString) ?string {
	if source == 51 {
		return match field {
			.element_type { 'Profile' }
			.element_id { '' }
			.description { 'parse' }
		}
	}
	if source == 52 && field == .description { return 'outer' }
	if source == 54 && field == .description { return '' }
	if source == 56 && field == .description { return 'automation' }
	return none
}

fn (_ &WprMock) control_object_type(source u64) ?ObjectType {
	if source == 52 { return .profile }
	if source == 54 { return .unknown }
	return none
}

fn (_ &WprMock) control_hresult(source u64) ?HResult {
	if source == 52 { return HResult{ code: 2, display: 'E_OUTER' } }
	return none
}

fn (_ &WprMock) inner_error(source u64) ?u64 {
	if source == 52 { return 53 }
	if source == 54 { return 55 }
	return none
}

fn (_ &WprMock) serialize(message &WireMessage) !string {
	assert message.domain == .status
	C.zed_wpr_bump(20 + int(message.status))
	if message.status == .stopped {
		assert message.output_path == 'trace.etl'
	}
	if message.status == .error {
		assert message.message.len > 0
	}
	return match message.status {
		.started { '{"type":"Started"}' }
		.stopped { '{"type":"Stopped","output_path":"trace.etl"}' }
		.cancelled { '{"type":"Cancelled"}' }
		.error { '{"type":"Error","message":"recording failed"}' }
	}
}

fn (mock &WprMock) deserialize(line &string, domain MessageDomain) !WireMessage {
	assert domain == .command && *line == '{"type":"Cancel"}'
	if mock.failure == .parse { return error('invalid command') }
	return WireMessage{ domain: .command, command: if mock.save {
		CommandKind.save
	} else {
		CommandKind.cancel
	}, output_path: 'trace.etl' }
}

fn (mock &WprMock) write_all(writer u64, text &string) ! {
	assert writer == 400 && text.ends_with('\n')
	count := C.zed_wpr_bump(2)
	if (mock.failure == .initial_send && count == 1) || (mock.failure == .final_send && count == 2) {
		return error('write failed')
	}
}

fn (mock &WprMock) flush(writer u64) ! {
	assert writer == 400
	count := C.zed_wpr_bump(3)
	if mock.failure == .initial_flush && count == 1 { return error('flush failed') }
}

fn (mock &WprMock) read_line(reader u64) !string {
	assert reader == 400
	C.zed_wpr_bump(6)
	if mock.failure == .receive { return error('read failed') }
	return '{"type":"Cancel"}\n'
}

fn (_ &WprMock) log_error(message &string) {
	assert message.len > 0
	C.zed_wpr_bump(7)
}

fn test_wpr_recursive_error_context_preserves_labels_order_and_empty_omissions() {
	C.zed_wpr_reset()
	runtime := unsafe { native_runtime(WprMock{ formatting: .full }) }
	source := resource(&runtime, .unknown, 50)
	actual := wpr_error_context(&HResult{ code: 1, display: 'E_TOP' }, &source)
	assert actual == 'HRESULT: E_TOP\n  Message: message\n  Description: formatted\n  Detail: detail\n  Parse error at line: 12, column: 7\n  Element type: Profile\n  Description: parse\n  Object type: Profile\n  Inner HRESULT: E_OUTER\n  Description: outer\n  Caused by:\n  Object type: Unknown\n  Caused by:\n  IErrorInfo: automation'
	assert C.zed_wpr_count(9) == 1
	for id in [u64(51), 52, 53, 54, 55, 56] {
		assert C.zed_wpr_release_count(id) == 1
	}
	drop_owned(source)
	drop_owned(runtime)
	assert C.zed_wpr_release_count(50) == 1 && C.zed_wpr_count(8) == 1
}

fn test_wpr_missing_parse_line_skips_column_and_generic_result_transfers_ownership() {
	C.zed_wpr_reset()
	runtime := unsafe { native_runtime(WprMock{ formatting: .no_line }) }
	source := resource(&runtime, .unknown, 50)
	actual := wpr_error_context(&HResult{ display: 'H' }, &source)
	assert !actual.contains('Parse error at line') && C.zed_wpr_count(9) == 0
	drop_owned(source)
	drop_owned(runtime)
	C.zed_wpr_reset()
	minimal := unsafe { native_runtime(WprMock{}) }
	original := resource(&minimal, .profile, 800)
	assert wpr_context[int](ComResult[int]{ value: 17 }, &original)! == 17
	owner := resource(&minimal, .profile, 801)
	result := wpr_context[Resource](ComResult[Resource]{ value: owner }, &original)!
	assert result.id() == 801 && C.zed_wpr_release_count(801) == 0
	drop_owned(result)
	assert C.zed_wpr_release_count(801) == 1
	if _ := wpr_context[int](ComResult[int]{ failure: HResult{ code: -2, display: 'E_CAST' } }, &original) {
		assert false
	} else {
		assert err.msg() == 'HRESULT: E_CAST'
	}
	assert C.zed_wpr_release_count(1800) == 1
	drop_owned(original)
	drop_owned(minimal)
	assert C.zed_wpr_count(8) == 1
}

fn wpr_profile_case(failure WprFailure, expected string) {
	C.zed_wpr_reset()
	runtime := unsafe { native_runtime(WprMock{ failure: failure }) }
	if collection := build_profile_collection(?u32(72), &runtime) {
		assert failure == .none && collection.id() == 100
		assert C.zed_wpr_count(14) == 4 && C.zed_wpr_count(15) == 1 && C.zed_wpr_count(16) == 5
		for id in u64(201) .. 206 {
			assert C.zed_wpr_release_count(id) == 1
		}
		drop_owned(collection)
	} else {
		assert err.msg().starts_with(expected)
	}
	if failure != .create {
		assert C.zed_wpr_release_count(100) == 1
	}
	for offset in 1 .. C.zed_wpr_count(0) + 1 {
		assert C.zed_wpr_release_count(u64(200 + offset)) == 1
	}
	drop_owned(runtime)
	assert C.zed_wpr_count(8) == 1
}

fn test_wpr_profile_collection_order_false_variant_and_failure_contexts() {
	wpr_profile_case(.none, '')
	wpr_profile_case(.create, 'WPRCCreateInstance failed: class failed')
	wpr_profile_case(.builtin, "Load built-in profile 'GPU.Light.Memory': HRESULT: E_FAIL")
	wpr_profile_case(.add, "Add profile 'GPU.Light.Memory' to collection: HRESULT: E_FAIL")
	wpr_profile_case(.heap_xml, 'Load profile from XML string: HRESULT: E_FAIL')
	wpr_profile_case(.heap_add, 'Add ZedHeap profile to collection: HRESULT: E_FAIL')
}

fn wpr_record_case(failure WprFailure, save bool, expected string, cancellations int) {
	C.zed_wpr_reset()
	runtime := unsafe { native_runtime(WprMock{ failure: failure, save: save }) }
	path := 'parent.sock'
	if _ := record_etw_trace(none, &path, &runtime) {
		assert failure == .none || failure == .final_send
		assert C.zed_wpr_count(if save { 21 } else { 22 }) == 1
	} else {
		assert err.msg().starts_with(expected)
	}
	assert C.zed_wpr_count(1) == cancellations
	if failure == .coinit {
		assert C.zed_wpr_count(12) == 0
	}
	if failure != .coinit && failure != .connect {
		assert C.zed_wpr_release_count(400) == 1
		assert C.zed_wpr_release_count(100) == 1 && C.zed_wpr_release_count(300) == 1
	}
	if failure == .final_send {
		assert C.zed_wpr_count(7) == 1 && C.zed_wpr_count(23) == 0
	}
	if expected.len > 0 && failure != .coinit && failure != .connect {
		assert C.zed_wpr_count(23) == 1
	}
	drop_owned(runtime)
	assert C.zed_wpr_count(8) == 1
}

fn test_wpr_recording_save_cancel_and_terminal_send_failure_disarm_cleanup() {
	wpr_record_case(.none, false, '', 2)
	wpr_record_case(.none, true, '', 1)
	wpr_record_case(.final_send, false, '', 2)
	wpr_record_case(.final_send, true, '', 1)
}

fn test_wpr_recording_early_errors_report_context_and_cancel_only_started_sessions() {
	wpr_record_case(.coinit, false, 'COM initialization failed: COM failed', 0)
	wpr_record_case(.connect, false, 'Connect to parent socket: connect failed', 0)
	wpr_record_case(.start, false, 'Start WPR recording: HRESULT: E_FAIL', 1)
	wpr_record_case(.initial_send, false, 'Write to socket: write failed', 2)
	wpr_record_case(.initial_flush, false, 'Flush socket: flush failed', 2)
	wpr_record_case(.receive, false, 'Receive command from Zed: Read from socket: read failed', 2)
	wpr_record_case(.parse, false, 'Receive command from Zed: Parse message: invalid command', 2)
	wpr_record_case(.cancel, false, 'Cancel WPR recording: HRESULT: E_FAIL', 3)
	wpr_record_case(.save, true, 'Stop WPR recording: HRESULT: E_FAIL', 2)
}
