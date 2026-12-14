// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module writefiletool

import sync.arc

__global (
	calls         []string
	fail_create   bool
	fail_process  bool
	fail_finalize bool
	released      int
)

struct SequenceSource implements Drop {
mut:
	events []InputEvent
}

@[markused]
fn (mut source SequenceSource) drop() {
	for source.events.len > 0 { drop_owned(source.events.pop()) }
	unsafe { source.events.free() }
}

fn (mut source SequenceSource) select_next(_ &EventStream) !InputEvent {
	if source.events.len == 0 {
		return error('transport ended')
	}
	return source.events.pop_left()
}

fn create_fixture(path &string, _ &EditSessionContext, _ &EventStream) !u64 {
	calls << 'create:' + *path
	if fail_create {
		return error('create failed')
	}
	return 42
}

fn process_fixture(id u64, present bool, text &string) ! {
	assert id == 42
	if present {
		calls << 'write:' + *text
	} else {
		calls << 'write:none'
	}
	if fail_process {
		return error('process failed')
	}
}

fn finalize_fixture(id u64, text &string) ! {
	assert id == 42
	calls << 'finalize:' + *text
	if fail_finalize {
		return error('finalize failed')
	}
}

fn release_fixture(id u64) {
	assert id == 42
	released++
}

fn finish_fixture(result SessionResult, _ &EventStream) !EditSessionOutput {
	return EditSessionOutput{
		success:       result.completed
		error_message: result.error_message.clone()
		input_path:    if result.session.active {
			?string(result.session.input_path.clone())
		} else {
			none
		}
	}
}

fn replay_fixture(output EditSessionOutput, _ &EventStream) ! {
	calls << 'replay:' + output.error_message
}

fn title_fixture(path &string, _ &string) string {
	return 'Writing ' + *path
}

fn log_fixture(message &string) {
	calls << 'log:' + *message
}

fn fixture_tool() WriteFileTool {
	owner := arc.new(ThreadState{ id: 2 })
	return new(arc.new(Project{ id: 1 }), owner.downgrade(), arc.new(ActionLog{ id: 3 }),
		arc.new(LanguageRegistry{ id: 4 }), SessionServices{
			create:         create_fixture
			process_write:  process_fixture
			finalize_write: finalize_fixture
			finish:         finish_fixture
			replay:         replay_fixture
			initial_title:  title_fixture
			release:        release_fixture
			log_error:      log_fixture
		})
}

fn reset_fixture() {
	calls = []string{}
	fail_create = false
	fail_process = false
	fail_finalize = false
	released = 0
}

fn test_streaming_waits_for_repeated_path_then_finalizes_existing_session() {
	reset_fixture()
	{
		tool := fixture_tool()
		mut source := InputSource(SequenceSource{
			events: [
				InputEvent(PartialJson{ json: '{"path":"repo/a","content":"a"}' }),
				InputEvent(PartialJson{ json: '{"path":"repo/a","content":"ab"}' }),
				InputEvent(PartialJson{ json: '{"path":"repo/b"}' }),
				InputEvent(FullInput{ input: Input{ path: 'repo/b'.to_owned(), content: 'complete'.to_owned() } }),
			]
		})
		events := EventStream{}
		defer { drop_owned(source) }
		result := tool.process_streaming_writes(mut source, &events)
		assert result.completed
		assert result.session.is_active()
		assert result.session.input_path == 'repo/a'
		assert calls == ['create:repo/a', 'write:ab', 'write:none', 'finalize:complete']
		assert released == 0
	}
	assert released == 1
}

fn test_invalid_partial_is_ignored_and_absent_path_resets_stability() {
	reset_fixture()
	tool := fixture_tool()
	mut source := InputSource(SequenceSource{
		events: [
			InputEvent(PartialJson{ json: '{"path":"repo/a"}' }),
			InputEvent(PartialJson{ json: '{"path":7}' }),
			InputEvent(PartialJson{ json: '{"content":"x"}' }),
			InputEvent(PartialJson{ json: '{"path":"repo/a"}' }),
			InputEvent(Cancelled{}),
		]
	})
	events := EventStream{}
	defer { drop_owned(source) }
	result := tool.process_streaming_writes(mut source, &events)
	assert !result.completed
	assert !result.session.is_active()
	assert result.error_message == 'Write cancelled by user'
	assert calls.len == 0
}

fn test_full_input_creates_and_run_transfers_session_to_finisher() {
	reset_fixture()
	tool := arc.new(fixture_tool())
	result := run(tool, SequenceSource{
		events: [
			InputEvent(FullInput{ input: Input{ path: 'repo/a'.to_owned(), content: 'new'.to_owned() } }),
		]
	}, EventStream{}) or { panic(err) }
	assert result.success
	got_path := result.input_path or { '' }
	assert got_path == 'repo/a'
	assert calls == ['create:repo/a', 'finalize:new']
	assert released == 1
}

fn test_failure_retains_existing_session_and_creation_failure_has_none() {
	reset_fixture()
	fail_create = true
	{
		tool := fixture_tool()
		mut source := InputSource(SequenceSource{
			events: [
				InputEvent(FullInput{ input: Input{ path: 'repo/a'.to_owned(), content: 'new'.to_owned() } }),
			]
		})
		events := EventStream{}
		defer { drop_owned(source) }
		result := tool.process_streaming_writes(mut source, &events)
		assert !result.session.is_active()
		assert result.error_message == 'create failed'
	}
	assert released == 0
	reset_fixture()
	fail_process = true
	{
		tool := fixture_tool()
		mut source := InputSource(SequenceSource{
			events: [
				InputEvent(PartialJson{ json: '{"path":"repo/a"}' }),
				InputEvent(PartialJson{ json: '{"path":"repo/a","content":"new"}' }),
			]
		})
		events := EventStream{}
		defer { drop_owned(source) }
		result := tool.process_streaming_writes(mut source, &events)
		assert result.session.is_active()
		assert result.error_message == 'process failed'
	}
	assert released == 1
	reset_fixture()
	fail_finalize = true
	{
		tool := fixture_tool()
		mut source := InputSource(SequenceSource{
			events: [
				InputEvent(FullInput{ input: Input{ path: 'repo/a'.to_owned(), content: 'new'.to_owned() } }),
			]
		})
		events := EventStream{}
		defer { drop_owned(source) }
		result := tool.process_streaming_writes(mut source, &events)
		assert result.session.is_active()
		assert result.error_message == 'finalize failed'
	}
	assert released == 1
}

fn test_invalid_json_transport_cancellation_and_titles() {
	reset_fixture()
	tool := fixture_tool()
	mut invalid := InputSource(SequenceSource{
		events: [
			InputEvent(InvalidJson{ error_message: 'invalid input'.to_owned() }),
		]
	})
	events := EventStream{}
	defer { drop_owned(invalid) }
	result := tool.process_streaming_writes(mut invalid, &events)
	assert result.error_message == 'invalid input'
	mut ended := InputSource(SequenceSource{})
	defer { drop_owned(ended) }
	transport := tool.process_streaming_writes(mut ended, &events)
	assert transport.error_message == 'transport ended'
	title := TitleInput(PartialJson{ json: '{"path":"  repo/a  "}' })
	assert tool.initial_title(&title) == 'Writing repo/a'
	empty := TitleInput(PartialJson{ json: '{"path":"  "}' })
	assert tool.initial_title(&empty) == 'Writing file'
	complete := TitleInput(FullInput{ input: Input{ path: '  repo/a  '.to_owned(), content: '' } })
	assert tool.initial_title(&complete) == 'Writing   repo/a  '
	assert supports_input_streaming()
	assert kind() == .edit
	tool.replay(Input{}, EditSessionOutput{ error_message: 'recorded'.to_owned() }, EventStream{}) or { panic(err) }
	assert calls.last() == 'replay:recorded'
}
