// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module writefiletool

import sync.arc

#include <unistd.h>
#include <fcntl.h>
fn C.open(&char, int, ...) int
fn C.close(int) int
fn C.fcntl(int, int, ...) int

__global (
	native_fds []int
	native_capture_weaks []arc.Weak[InputCapture]
	native_context_weaks []arc.Weak[EditSessionContext]
	native_create_fails bool
	native_finish_fails bool
	native_replay_fails bool
	native_payload_drops int
	native_sessions int
)

struct InputCapture implements Drop {
	fd int
	text string
}

@[markused]
fn (mut capture InputCapture) drop() {
	assert C.close(capture.fd) == 0
	native_payload_drops++
	unsafe { capture.text.free() }
}

struct NativeInput implements Drop {
mut:
	events []InputEvent
	capture arc.Arc[InputCapture]
}

fn (mut input NativeInput) select_next(events &EventStream) !InputEvent {
	assert C.fcntl(int(events.id), 1) >= 0
	assert C.fcntl(input.capture.get().fd, 1) >= 0
	assert input.capture.get().text == 'captured receiver environment'
	if input.events.len == 0 { return error('native input closed') }
	return input.events.pop_left()
}

@[markused]
fn (mut input NativeInput) drop() {
	input.capture.drop()
	for input.events.len > 0 { drop_owned(input.events.pop()) }
	unsafe { input.events.free() }
}

fn native_fd() int {
	fd := C.open(c'/dev/null', 0)
	assert fd >= 0
	native_fds << fd
	return fd
}

fn native_release(id u64) { assert C.close(int(id)) == 0 }

fn native_input(events []InputEvent) InputSource {
	capture := arc.new(InputCapture{ fd: native_fd(), text: 'captured receiver environment'.clone() })
	native_capture_weaks << capture.downgrade()
	return NativeInput{ events: events, capture: capture }
}

fn native_events() EventStream {
	return EventStream{ id: u64(native_fd()), release: native_release }
}

fn native_create(path &string, context &EditSessionContext, events &EventStream) !u64 {
	assert C.fcntl(int(context.project.get().id), 1) >= 0
	assert C.fcntl(int(context.action_log.get().id), 1) >= 0
	assert C.fcntl(int(context.language_registry.get().id), 1) >= 0
	assert C.fcntl(int(events.id), 1) >= 0
	assert path.len > 0
	if native_create_fails { return error('native create failed') }
	native_sessions++
	return u64(native_fd())
}

fn native_process(id u64, _ bool, _ &string) ! {
	assert C.fcntl(int(id), 1) >= 0
}

fn native_finalize(id u64, content &string) ! {
	assert C.fcntl(int(id), 1) >= 0
	assert content.len > 0
}

fn native_finish(result SessionResult, events &EventStream) !EditSessionOutput {
	assert C.fcntl(int(events.id), 1) >= 0
	if result.session.is_active() {
		assert C.fcntl(int(result.session.id()), 1) >= 0
		assert result.session.path().len > 0
	}
	if native_finish_fails { return error('native finish failed') }
	return EditSessionOutput{
		success: result.completed
		error_message: result.error_message.clone()
		input_path: if result.session.active { ?string(result.session.input_path.clone()) } else { none }
	}
}

fn native_replay(output EditSessionOutput, events &EventStream) ! {
	assert C.fcntl(int(events.id), 1) >= 0
	assert output.old_text != none
	assert output.new_text == 'replayed text'
	drop_owned(output)
	if native_replay_fails { return error('native replay failed') }
}

fn native_log(_ &string) {}

fn native_tool() WriteFileTool {
	thread_owner := arc.new(ThreadState{ id: u64(native_fd()), release: native_release })
	tool := new(
		arc.new(Project{ id: u64(native_fd()), release: native_release }),
		thread_owner.downgrade(),
		arc.new(ActionLog{ id: u64(native_fd()), release: native_release }),
		arc.new(LanguageRegistry{ id: u64(native_fd()), release: native_release }),
		SessionServices{
			create: native_create
			process_write: native_process
			finalize_write: native_finalize
			finish: native_finish
			replay: native_replay
			release: native_release
			log_error: native_log
		})
	native_context_weaks << tool.session_context.downgrade()
	return tool
}

fn reset_native() {
	for native_capture_weaks.len > 0 { drop_owned(native_capture_weaks.pop()) }
	for native_context_weaks.len > 0 { drop_owned(native_context_weaks.pop()) }
	native_fds = []int{}
	native_create_fails = false
	native_finish_fails = false
	native_replay_fails = false
	native_payload_drops = 0
	native_sessions = 0
}

fn assert_native_released() {
	for fd in native_fds { assert C.fcntl(fd, 1) == -1 }
	for weak in native_capture_weaks { assert weak.upgrade() == none }
	for weak in native_context_weaks { assert weak.upgrade() == none }
}

fn test_session_retains_native_context_after_tool_drop_and_releases_it_with_result() {
	reset_native()
	mut retained := []SessionResult{}
	{
		tool := native_tool()
		assert tool.session_context.get().thread.upgrade() == none
		mut input := InputOwner{ sources: [native_input([InputEvent(FullInput{ input: Input{ path: 'repo/a'.clone(), content: 'new'.clone() } })])] }
		events := native_events()
		retained << tool.process_streaming_writes(mut input.sources[0], &events)
		assert retained[0].completed
	}
	assert native_payload_drops == 1
	assert C.fcntl(int(retained[0].session.id()), 1) >= 0
	assert C.fcntl(int(retained[0].session.contexts[0].get().project.get().id), 1) >= 0
	assert *retained[0].session.path() == 'repo/a'
	drop_owned(retained.pop())
	unsafe { retained.free() }
	assert_native_released()
}

fn test_failed_result_without_a_session_does_not_retain_native_context() {
	for fail_create in [false, true] {
		reset_native()
		native_create_fails = fail_create
		mut retained := []SessionResult{}
		{
			tool := native_tool()
			mut payloads := []InputEvent{}
			if fail_create {
				payloads << InputEvent(FullInput{ input: Input{ path: 'repo/a'.clone(), content: 'new'.clone() } })
			} else {
				payloads << InputEvent(Cancelled{})
			}
			mut input := InputOwner{ sources: [native_input(payloads)] }
			events := native_events()
			retained << tool.process_streaming_writes(mut input.sources[0], &events)
		}
		assert !retained[0].completed && !retained[0].session.is_active()
		assert native_payload_drops == 1 && native_sessions == 0
		assert_native_released()
		drop_owned(retained.pop())
		unsafe { retained.free() }
	}
}

fn test_run_releases_native_receiver_and_context_on_success_and_finisher_error() {
	for fail in [false, true] {
		reset_native()
		native_finish_fails = fail
		mut failed := false
		result := run(arc.new(native_tool()), native_input([
			InputEvent(FullInput{ input: Input{ path: 'repo/a'.clone(), content: 'new'.clone() } }),
			InputEvent(PartialJson{ json: '{"content":"unread"}'.clone() }),
		]), native_events()) or {
			assert err.msg() == 'native finish failed'
			failed = true
			EditSessionOutput{}
		}
		assert failed == fail
		assert result.success == !fail
		assert native_payload_drops == 1 && native_sessions == 1
		assert_native_released()
	}
}

fn test_cancellation_after_partial_write_releases_native_session_and_input_capture() {
	reset_native()
	result := run(arc.new(native_tool()), native_input([
		InputEvent(PartialJson{ json: '{"path":"repo/a"}'.clone() }),
		InputEvent(PartialJson{ json: '{"path":"repo/a","content":"part"}'.clone() }),
		InputEvent(Cancelled{}),
		InputEvent(FullInput{ input: Input{ path: 'repo/a'.clone(), content: 'unread'.clone() } }),
	]), native_events()) or { panic(err) }
	assert !result.success && result.error_message == 'Write cancelled by user'
	assert native_payload_drops == 1 && native_sessions == 1
	assert_native_released()
}

fn test_transport_and_create_errors_release_native_context_without_a_session() {
	for fail_create in [false, true] {
		reset_native()
		native_create_fails = fail_create
		mut events := []InputEvent{}
		if fail_create { events << InputEvent(FullInput{ input: Input{ path: 'repo/a'.clone(), content: 'new'.clone() } }) }
		result := run(arc.new(native_tool()), native_input(events), native_events()) or { panic(err) }
		assert !result.success
		assert result.error_message == if fail_create { 'native create failed' } else { 'native input closed' }
		assert native_payload_drops == 1 && native_sessions == 0
		assert_native_released()
	}
}

fn test_terminal_invalid_json_releases_retained_native_session() {
	reset_native()
	result := run(arc.new(native_tool()), native_input([
		InputEvent(PartialJson{ json: '{"path":"repo/a"}'.clone() }),
		InputEvent(PartialJson{ json: '{"path":"repo/a","content":"part"}'.clone() }),
		InputEvent(InvalidJson{ error_message: 'terminal invalid JSON'.clone() }),
	]), native_events()) or { panic(err) }
	assert !result.success && result.error_message == 'terminal invalid JSON'
	assert native_payload_drops == 1 && native_sessions == 1
	assert_native_released()
}

fn test_replay_consumes_shared_output_and_native_events_even_on_error() {
	for fail in [false, true] {
		reset_native()
		native_replay_fails = fail
		mut weak_text := []arc.Weak[string]{}
		{
			tool := native_tool()
			text := arc.new('recorded text'.clone())
			weak_text << text.downgrade()
			mut failed := false
			tool.replay(Input{ path: 'ignored'.clone(), content: 'ignored'.clone() },
				EditSessionOutput{ old_text: text, new_text: 'replayed text'.clone() }, native_events()) or {
				assert err.msg() == 'native replay failed'
				failed = true
			}
			assert failed == fail
		}
		assert weak_text[0].upgrade() == none
		assert_native_released()
	}
}
