module lspextcommand

import modules.project.lspcommand
import modules.tasks.tasktemplate
import json2

fn no_release(_ u64) {}
fn make_buffer() lspcommand.BufferHandle {
	return lspcommand.new_buffer(lspcommand.Snapshot{id:17,generation:2,text:'a🙂b\nsecond'.to_owned()},0,no_release) or {panic(err)}
}
fn test_command_request_anchor_and_utf16_roundtrips() {
	buffer := make_buffer()
	path := '/tmp/hello world.rs'
	for kind in [Kind.expand_macro,.open_docs,.parent_module,.switch_source_header] {
		command := Command{kind:kind,position:lspcommand.Point{0,3},server_id:7}
		assert command.check_capabilities()
		assert command.language_server_to_query() == 7
		request := command.to_lsp(&path,&buffer)!
		assert request.params.contains('file:///tmp/hello%20world.rs')
		proto := command.to_proto(3,&buffer)
		assert proto.project_id==3 && proto.buffer_id==17
		decoded := from_proto(proto,&buffer)!
		assert decoded.kind==kind && decoded.server_id==7
		if kind != .switch_source_header {assert decoded.position == lspcommand.Point{0,3}; assert request.params.contains('"character":3')}
	}
	bad := 'relative.rs'
	command := Command{kind:.expand_macro}
	if _ := command.to_lsp(&bad,&buffer) {assert false}
	if _ := from_proto(ProtoRequest{kind:.expand_macro},&buffer) {assert false}
	if _ := buffer_id_from_proto(&ProtoRequest{}) {assert false}
}
fn test_optional_runnable_position_and_missing_anchor() {
	buffer := make_buffer()
	path := '/tmp/a.rs'
	command := Command{kind:.runnables,buffer_id:17,server_id:4}
	request := command.to_lsp(&path,&buffer)!
	assert request.method=='experimental/runnables'
	proto := command.to_proto(1,&buffer)
	assert proto.position==none
	decoded := from_proto(proto,&buffer)!
	assert decoded.anchor==none && decoded.buffer_id==17
	anchor := buffer.view().snapshot.anchor_before(lspcommand.Point{0,3})
	with_position := Command{kind:.runnables,anchor:anchor}
	assert with_position.to_lsp(&path,&buffer)!.params.contains('"character":3')
}
fn test_default_and_owned_responses() {
	buffer := make_buffer()
	host := lspcommand.new_host(lspcommand.HostAdapters{})
	macro_command := Command{kind:.expand_macro}
	response := macro_command.response_from_lsp(MissingResponse{},&host,&buffer,7)!
	if response is ExpandedMacro {assert response.is_empty()} else {assert false}
	docs_command := Command{kind:.open_docs}
	docs := docs_command.response_from_lsp(DocsUrls{web:'https://example.org'.to_owned()},&host,&buffer,7)!
	if docs is DocsUrls {assert !docs.is_empty()} else {assert false}
	proto := response_to_proto(ExpandedMacro{name:'m'.to_owned(),expansion:'let x=1;'.to_owned()},&host,0)
	receive := Command{kind:.expand_macro}
	decoded := receive.response_from_proto(proto,&host)!
	if decoded is ExpandedMacro {assert decoded.name=='m' && decoded.expansion=='let x=1;'} else {assert false}
	assert !DocsUrls{web:''}.is_empty()
	assert !ExpandedMacro{name:'m'}.is_empty()
}
fn test_cargo_override_order_workspace_and_shell_quoting() {
	args := CargoRunnableArgs{cwd:'/cwd',workspace_root:'/workspace',override_cargo:'env  cargo',cargo_args:['test','--lib'],executable_args:['X<T>::new','single quote\''],environment:{'A':'B'}}
	template := runnable_to_task_template_with_shell('test'.to_owned(),args,.posix)
	assert template.command=='env'
	assert template.args[..5] == ['', 'cargo', 'test', '--lib', '--']
	assert template.args[5]=="'X<T>::new'"
	assert template.cwd or {panic('cwd')} == '/workspace'
	assert template.env['A']=='B'
	shell := runnable_to_task_template_with_shell('shell',ShellRunnableArgs{cwd:'/c',program:'cargo',args:['nextest','run']},.powershell)
	assert shell.command=='cargo' && shell.args==['nextest','run']
}
fn test_json_discriminator_and_camel_case_location() {
	shell_json := '{"label":"test","kind":"shell","args":{"cwd":"/p","program":"cargo","args":["nextest","run"]}}'
	shell := runnable_from_json(&shell_json)!
	assert shell.args is ShellRunnableArgs
	cargo_json := '{"label":"test","kind":"cargo","args":{"cwd":"/p","cargoArgs":["test"],"executableArgs":["X<T>::new"]},"location":{"targetUri":"file:///p/a.rs","targetRange":{"start":{"line":2,"character":4},"end":{"line":2,"character":9}},"targetSelectionRange":{"start":{"line":2,"character":4},"end":{"line":2,"character":6}}}}'
	cargo := runnable_from_json(&cargo_json)!
	assert cargo.args is CargoRunnableArgs
	location := cargo.location or {panic('location')}
	assert location.target_uri=='file:///p/a.rs'
	assert location.target_selection_range.end == lspcommand.Point{2,6}
	bad := '{"label":"bad","kind":"other","args":{}}'
	if _ := runnable_from_json(&bad) {assert false}
}
fn test_proto_runnables_roundtrip_and_error_context() {
	host := lspcommand.new_host(lspcommand.HostAdapters{})
	response := LspRunnables{runnables:[RunnableTask{task:tasktemplate.TaskTemplate{label:'owned'.to_owned(),command:'cargo',args:['test'],env:{'A':'B'},cwd:'/p'}}]}
	proto := response_to_proto(response,&host,0)
	c := Command{kind:.runnables}
	decoded := c.response_from_proto(proto,&host)!
	if decoded is LspRunnables {assert decoded.runnables.len==1;assert decoded.runnables[0].task.label=='owned';assert decoded.runnables[0].task.env['A']=='B'} else {assert false}
	bad_command := Command{kind:.runnables}
	bad := ProtoRunnables{runnables:[ProtoRunnable{task_template:'not json'.bytes()}]}
	if _ := bad_command.response_from_proto(bad,&host) {assert false} else {assert err.msg().contains('deserializing task template from proto')}
	assert json2.encode(RunFlycheckParams{}).contains('textDocument')
}
fn test_async_execution_retains_handles_and_consumes_command() {
	buffer := make_buffer()
	host := lspcommand.new_host(lspcommand.HostAdapters{})
	job := execution(Command{kind:.open_docs},host.clone(),buffer.clone(),7)
	assert job.buffer_view().snapshot.text=='a🙂b\nsecond'
	result := job.finish(DocsUrls{local:'file:///docs/index.html'})!
	if result is DocsUrls {assert result.local or {panic('local')}=='file:///docs/index.html'} else {assert false}
	assert buffer.id()==17
}

fn test_runnable_serialization_flattens_tag_and_omits_absent_location() {
	source := '{"label":"cargo test","kind":"cargo","args":{"cwd":"/p"}}'
	runnable := runnable_from_json(&source)!
	encoded := runnable.to_json()
	assert !encoded.contains('_type')
	assert !encoded.contains('"location"')
	assert !encoded.contains('"workspaceRoot"')
	assert !encoded.contains('"environment"')
	assert encoded.contains('"kind":"cargo"')
	assert encoded.contains('"overrideCargo":null')
	assert encoded.contains('"cargoArgs":[]')
	assert encoded.contains('"executableArgs":[]')
	again := runnable_from_json(&encoded)!
	assert again.label == 'cargo test'
	assert again.args is CargoRunnableArgs
	assert runnable.label == 'cargo test'
	args_json := runnable.args.to_json()
	assert args_json.starts_with('{"kind":"cargo","args":{')
	assert !args_json.contains('_type')
}

fn test_runnable_serialization_roundtrips_location_and_shell_payload() {
	source := '{"label":"shell","kind":"shell","args":{"cwd":"/p","program":"echo","args":["hello"],"environment":{"A":"B"}},"location":{"originSelectionRange":{"start":{"line":0,"character":1},"end":{"line":0,"character":2}},"targetUri":"file:///p/a.rs","targetRange":{"start":{"line":2,"character":4},"end":{"line":3,"character":9}},"targetSelectionRange":{"start":{"line":2,"character":4},"end":{"line":2,"character":6}}}}'
	runnable := runnable_from_json(&source)!
	encoded := runnable.to_json()
	assert encoded.contains('"originSelectionRange"')
	assert encoded.contains('"targetSelectionRange"')
	assert encoded.contains('"targetUri":"file:///p/a.rs"')
	assert !encoded.contains('target_uri')
	assert !encoded.contains('_type')
	again := runnable_from_json(&encoded)!
	assert again.label == 'shell'
	shell_args := &again.args
	if shell_args is ShellRunnableArgs {
		assert shell_args.program == 'echo'
		assert shell_args.args == ['hello']
		assert shell_args.environment['A'] == 'B'
	}
	location := again.location or { panic('missing location') }
	assert location.target_range.end == lspcommand.Point{3, 9}
	assert (location.origin_selection_range or { panic('missing origin') }).start == lspcommand.Point{0, 1}
}

fn test_runnable_missing_required_fields_are_rejected() {
	for source in [
		'{"kind":"cargo","args":{"cwd":"/p"}}',
		'{"label":"a","args":{"cwd":"/p"}}',
		'{"label":"a","kind":"cargo"}',
		'{"label":"a","kind":"cargo","args":{}}',
		'{"label":"a","kind":"shell","args":{"cwd":"/p"}}',
		'{"label":"a","kind":"shell","args":{"program":"echo"}}',
		'{"label":null,"kind":"cargo","args":{"cwd":"/p"}}',
		'{"label":"a","kind":"cargo","args":null}',
		'{"label":"a","kind":"cargo","args":{"cwd":null}}',
		'{"label":"a","kind":"shell","args":{"cwd":"/p","program":null}}',
	] {
		if _ := runnable_from_json(&source) { assert false, 'unexpectedly accepted ${source}' }
	}
}

fn test_runnable_defaults_accept_absence_but_reject_null_collections() {
	empty := '{"label":"","kind":"shell","args":{"cwd":"","program":"","future":42}}'
	runnable := runnable_from_json(&empty)!
	assert runnable.label == ''
	default_shell := &runnable.args
	if default_shell is ShellRunnableArgs {
		assert default_shell.cwd == '' && default_shell.program == ''
		assert default_shell.args.len == 0 && default_shell.environment.len == 0
	}
	for source in [
		'{"label":"a","kind":"cargo","args":{"cwd":"/p","cargoArgs":null}}',
		'{"label":"a","kind":"cargo","args":{"cwd":"/p","executableArgs":[null]}}',
		'{"label":"a","kind":"shell","args":{"cwd":"/p","program":"echo","args":[3]}}',
		'{"label":"a","kind":"cargo","args":{"cwd":"/p","environment":null}}',
		'{"label":"a","kind":"cargo","args":{"cwd":"/p","environment":{"A":null}}}',
	] {
		if _ := runnable_from_json(&source) { assert false, 'unexpectedly accepted ${source}' }
	}
	cargo_source := '{"label":"cargo","kind":"cargo","args":{"cwd":"/p","overrideCargo":null,"workspaceRoot":null}}'
	cargo := runnable_from_json(&cargo_source)!
	default_cargo := &cargo.args
	if default_cargo is CargoRunnableArgs {
		assert default_cargo.override_cargo == none && default_cargo.workspace_root == none
		assert default_cargo.cargo_args.len == 0 && default_cargo.executable_args.len == 0
	}
}

fn test_runnable_locations_require_complete_lsp_ranges() {
	for location in [
		'{}',
		'{"targetUri":"file:///p/a.rs"}',
		'{"targetUri":"file:///p/a.rs","targetRange":{},"targetSelectionRange":{}}',
		'{"targetUri":"file:///p/a.rs","targetRange":{"start":{"line":0},"end":{"line":0,"character":0}},"targetSelectionRange":{"start":{"line":0,"character":0},"end":{"line":0,"character":0}}}',
	] {
		source := '{"label":"a","kind":"cargo","args":{"cwd":"/p"},"location":${location}}'
		if _ := runnable_from_json(&source) { assert false, 'unexpectedly accepted ${location}' }
	}
}
