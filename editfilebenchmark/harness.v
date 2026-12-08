module editfilebenchmark

import sync.arc

pub struct BenchmarkHarness implements Owned, Drop {
	host arc.Arc[Host]
mut:
	cx ?Handle
	edit_tool ?Handle
	thread ?Handle
	partial_payloads []Payload
	final_payload Payload
	expected_file_text string
	editor ?Handle
	window ?Handle
	// Keeps the LSP buffer-registration handle and the fake language server alive
	// for the lifetime of the benchmark so `didChange`/diagnostics keep flowing
	// while edits are applied.
	keep_alive []Handle
	released bool
}

pub fn (mut harness BenchmarkHarness) drop() {
	if harness.released { return }
	harness.released=true
	// Release our handles to the entities first.
	harness.edit_tool=none
	harness.thread=none
	harness.editor=none
	harness.keep_alive.clear()
	if context:=harness.cx {
		// Close the editor window so the editor entity and the buffer handles
		// it holds are released, then pump the executor so cancelled editor /
		// action-log background tasks drop their captured handles before the
		// leak detector runs on `TestAppContext` drop.
		if window:=harness.window {
			invoke_discard(&harness.host,Request{operation:.remove_window,handles:[context.id(),window.id()]})
			drop_owned(window)
			harness.window=none
		}
		invoke_discard(&harness.host,Request{operation:.update_context,handles:[context.id()]})
		{
			if executor:=one(&harness.host,Request{operation:.get_executor,handles:[context.id()]},.executor) {
				invoke_discard(&harness.host,Request{operation:.run_until_parked,handles:[executor.id()]})
				drop_owned(executor)
			}
		}
		invoke_discard(&harness.host,Request{operation:.quit_context,handles:[context.id()]})
		drop_owned(context)
		harness.cx=none
	}
	// V custom destructors explicitly finish the field drops Rust performs
	// after Drop::drop, and release owners moved out of Option fields above.
	drop_owned(harness.partial_payloads)
	drop_owned(harness.final_payload)
	unsafe { harness.expected_file_text.free() }
	unsafe { harness.keep_alive.free() }
	harness.host.drop()
}

pub struct HarnessParts implements Owned, IClone {
pub:
	edit_tool Handle
	thread Handle
	editor Handle
	window Handle
	keep_alive []Handle
	released bool
}

pub fn setup_harness(fixture EditFixture,shared &arc.Arc[Host]) !BenchmarkHarness {
	context:=init_context(shared)!
	executor:=one(shared,Request{operation:.get_executor,handles:[context.id()]},.executor)!
	mut setup:=SetupFuture{context:context.clone(),file_text:fixture.old_file_text.clone(),host:shared.clone()}
	block_on_executor(&executor,mut setup,poll_setup,shared)!
	parts:=setup.parts or { return error('setup future completed without harness parts') }
	// Let the LSP handshake, initial parse, and first layout settle before timing.
	_:=invoke(shared,Request{operation:.run_until_parked,handles:[executor.id()]})!
	return BenchmarkHarness{host:shared.clone(),cx:context,edit_tool:parts.edit_tool.clone(),thread:parts.thread.clone(),editor:parts.editor.clone(),window:parts.window.clone(),keep_alive:parts.keep_alive.clone(),partial_payloads:streamed_partial_payloads(&fixture.edits),final_payload:complete_payload(&fixture.edits),expected_file_text:fixture.expected_file_text.clone()}
}

struct SetupFuture implements Owned {
	context Handle
	file_text string
	host arc.Arc[Host]
mut:
	parts ?HarnessParts
}
fn poll_setup(mut future SetupFuture) !bool {
	future.parts=setup_editor_and_tool(&future.context,future.file_text.clone(),&future.host)!
	return true
}

pub fn init_context(shared &arc.Arc[Host]) !Handle {
	context:=one(shared,Request{operation:.create_context},.context)!
	store:=one(shared,Request{operation:.create_settings_store,handles:[context.id()]},.other)!
	_:=invoke(shared,Request{operation:.set_settings_global,handles:[context.id(),store.id()]})!
	_:=invoke(shared,Request{operation:.load_test_fonts,handles:[context.id()]})!
	_:=invoke(shared,Request{operation:.init_base_theme,handles:[context.id()]})!
	_:=invoke(shared,Request{operation:.init_editor,handles:[context.id()]})!
	_:=invoke(shared,Request{operation:.update_language_defaults,handles:[context.id(),store.id()],flag:false,second_flag:true})!
	_:=invoke(shared,Request{operation:.allow_edit_file_tool,handles:[context.id()],text:'edit_file',flag:true})!
	return context
}

/// Builds a project + edit tool, opens the target buffer in an editor view inside
/// a window, and attaches a fake Rust language server. This mirrors the real app:
/// the edited file is open in a pane with a language server, so each buffer edit
/// drives the editor's observer cascade (matching brackets, code actions, outline,
/// bracket colorization), a tree-sitter reparse, and an LSP `didChange` +
/// diagnostics round-trip — the costs that dominate a real agent edit.
pub fn setup_editor_and_tool(context &Handle,file_text string,shared &arc.Arc[Host]) !HarnessParts {
	executor:=one(shared,Request{operation:.get_executor,handles:[context.id()]},.executor)!
	fs:=one(shared,Request{operation:.create_fake_fs,handles:[executor.id()]},.fs)!
	_:=invoke(shared,Request{operation:.insert_tree,handles:[fs.id()],path:'/root',text:'{"src":{"workspace_snapshot.rs":'+quote(&file_text)+'}}'})!
	project:=one(shared,Request{operation:.create_project,handles:[fs.id(),context.id()],path:'/root'},.project)!
	registry:=one(shared,Request{operation:.project_languages,handles:[project.id(),context.id()]},.language_registry)!
	_:=invoke(shared,Request{operation:.add_rust_language,handles:[registry.id()]})!
	servers:=one(shared,Request{operation:.register_fake_lsp,handles:[registry.id()],text:'Rust',flag:true},.fake_server_stream)!
	store:=one(shared,Request{operation:.context_server_store,handles:[project.id(),context.id()]},.context_server_store)!
	context_servers:=one(shared,Request{operation:.create_context_server_registry,handles:[store.id(),context.id()]},.context_server_registry)!
	model:=one(shared,Request{operation:.test_model,handles:[context.id()],text:'fake'},.model)!
	project_context:=one(shared,Request{operation:.create_project_context,handles:[context.id()]},.project_context)!
	templates:=one(shared,Request{operation:.create_templates},.templates)!
	chat_thread:=one(shared,Request{operation:.create_thread,handles:[project.id(),project_context.id(),context_servers.id(),templates.id(),model.id(),context.id()]},.thread)!
	action_log:=one(shared,Request{operation:.action_log,handles:[chat_thread.id(),context.id()]},.action_log)!
	weak_thread:=one(shared,Request{operation:.downgrade_thread,handles:[chat_thread.id()]},.weak_thread)!
	edit_tool:=one(shared,Request{operation:.create_edit_tool,handles:[project.id(),weak_thread.id(),action_log.id(),registry.id()]},.edit_tool)!
	// Open the same buffer the tool will edit and register it with the language
	// servers so edits produce `didChange` notifications.
	buffer:=one(shared,Request{operation:.open_local_buffer,handles:[project.id(),context.id()],path:file_abs_path},.buffer)!
	lsp:=one(shared,Request{operation:.register_buffer,handles:[project.id(),buffer.id(),context.id()]},.lsp_registration)!
	server:=one(shared,Request{operation:.next_fake_server,handles:[servers.id()]},.fake_server)!
	// Publish diagnostics on every edit, mirroring a real server reacting to
	// `didChange`, so the editor's diagnostics path runs per edit.
	shared.get().register_diagnostic_handler(&server,publish_diagnostic)!
	// Attach an editor view in a window and lay it out once so the viewport-gated
	// observers (bracket colorization, selection highlights) have a visible range.
	window:=one(shared,Request{operation:.create_window,handles:[context.id()]},.window)!
	editor:=one(shared,Request{operation:.create_editor,handles:[buffer.id(),project.id(),window.id(),context.id()]},.editor)!
	_:=invoke(shared,Request{operation:.set_editor_style,handles:[editor.id(),window.id(),context.id()]})!
	_:=invoke(shared,Request{operation:.focus_editor,handles:[editor.id(),window.id(),context.id()]})!
	root:=one(shared,Request{operation:.window_root,handles:[window.id(),context.id(),editor.id()]},.editor)!
	// Lay out and paint a real frame so the editor establishes a viewport (this
	// is what makes the viewport-gated observers like bracket colorization run).
	_:=invoke(shared,Request{operation:.draw_frame,handles:[window.id(),context.id(),root.id()],width:1024,height:768})!
	return HarnessParts{edit_tool:edit_tool,thread:chat_thread,editor:root,window:window,keep_alive:[lsp,server,servers,buffer]}
}

pub fn publish_diagnostic(change &ChangeNotification) Diagnostic { return Diagnostic{uri:change.uri.clone(),version:change.version} }

struct EditFuture implements Owned {
	task Handle
	host arc.Arc[Host]
mut:
	output ?EditOutput
}
fn poll_edit(mut future EditFuture) !bool {
	result:=future.host.get().poll_edit(&future.task)!
	if result.ready { future.output=if output:=result.output { output.clone() } else { return error('edit task completed without output') } }
	return result.ready
}

pub fn run_streamed_edit(mut harness BenchmarkHarness) !EditOutput {
	inputs:=invoke(&harness.host,Request{operation:.create_input})!
	if inputs.handles.len!=2 { return error('ToolInput::test must return sender and input') }
	sender:=inputs.handles[0].clone()
	input:=inputs.handles[1].clone()
	for payload in harness.partial_payloads { _:=invoke(&harness.host,Request{operation:.send_partial,handles:[sender.id()],text:payload.json()})! }
	_:=invoke(&harness.host,Request{operation:.send_full,handles:[sender.id()],text:harness.final_payload.json()})!
	events:=invoke(&harness.host,Request{operation:.create_event_stream})!
	if events.handles.len!=2 { return error('ToolCallEventStream::test must return stream and receiver') }
	context:=harness.cx or { return error('benchmark harness should have a cx') }
	tool:=harness.edit_tool or { return error('benchmark harness should have an edit tool') }
	task:=one(&harness.host,Request{operation:.run_edit_tool,handles:[tool.id(),input.id(),events.handles[0].id(),context.id()]},.task)!
	executor:=one(&harness.host,Request{operation:.get_executor,handles:[context.id()]},.executor)!
	mut future:=EditFuture{task:task,host:harness.host.clone()}
	block_on_executor(&executor,mut future,poll_edit,&harness.host)!
	output:=future.output or { return error('edit task completed without output') }
	return output.clone()
}

pub fn block_on_executor[T](executor &Handle,mut future T,poll fn(mut T)!bool,shared &arc.Arc[Host]) ! {
	for _ in 0..10_000 {
		if poll(mut future)! { return }
		_:=invoke(shared,Request{operation:.run_until_parked,handles:[executor.id()]})!
	}
	panic('future did not complete while running edit_file_tool benchmark')
}

fn invoke_discard(shared &arc.Arc[Host],request Request) { if reply:=invoke(shared,request) { drop_owned(reply) } }
fn invoke(shared &arc.Arc[Host],request Request) !Reply { return shared.get().call(&request) }
fn one(shared &arc.Arc[Host],request Request,expected HandleKind) !Handle {
	reply:=invoke(shared,request)!
	if reply.handles.len!=1 || reply.handles[0].kind()!=expected { return error('host returned an unexpected handle kind/count') }
	return reply.handles[0].clone()
}

pub struct BenchmarkRegistration implements Owned {
pub:
	group string = 'edit_file_tool_streaming'
	sample_size int = 10
	batch_small_input bool = true
	fixture EditFixture
	input_bytes u64
	throughput_bytes u64
	host arc.Arc[Host]
}
pub struct BenchmarkRun implements Owned {
pub:
	output EditOutput
	harness BenchmarkHarness
}
pub fn (registration &BenchmarkRegistration) setup() !BenchmarkHarness { return setup_harness(registration.fixture.clone(),&registration.host) }
pub fn (registration &BenchmarkRegistration) measure(harness BenchmarkHarness) !BenchmarkRun {
	mut current:=harness
	output:=run_streamed_edit(mut current)!
	if !output.success { panic('expected edit_file tool to succeed') }
	assert output.new_text==current.expected_file_text
	// Return the harness as part of the output so its teardown (which has
	// to pump the executor to release `Entity<Buffer>` handles captured by
	// background tasks) runs in criterion's drop phase after the timer has
	// stopped, rather than inside the timed region.
	return BenchmarkRun{output:output,harness:current}
}

pub fn edit_file_tool_streaming(shared &arc.Arc[Host],generators &Generators) ! {
	values:=fixtures(generators)!
	for fixture in values {
		mut bytes:=u64(0)
		for edit in fixture.edits { bytes+=u64(edit.new_text.len) }
		registration:=BenchmarkRegistration{fixture:fixture.clone(),input_bytes:u64(fixture.old_file_text.len),throughput_bytes:bytes,host:shared.clone()}
		shared.get().benchmark(registration)!
	}
	_:=invoke(shared,Request{operation:.finish_benchmark})!
}
