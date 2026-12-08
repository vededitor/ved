module editfilebenchmark

import encoding.utf8
import sync.arc

fn rng_fixture(value u64) !RandomSource { return RandomSource{state:[value]} }
fn identifier_fixture(mut rng RandomSource,index int) !string { rng.state[0]++;return 'identifier_${index}_${rng.state[0]}' }
fn range_fixture(mut rng RandomSource,minimum int,maximum int) !int { assert maximum>minimum;rng.state[0]++;return minimum }
fn file_fixture(mut rng RandomSource,count int) ![]string { rng.state[0]++;return []string{len:count,init:'line_${index}'} }
fn generator_fixture() Generators { return Generators{seed_rng:rng_fixture,identifier:identifier_fixture,range:range_fixture,random_rust_file:file_fixture} }
fn ignore_release(_ HandleKind,_ u64) {}

fn test_streaming_preserves_completed_edits_and_utf8_boundaries() {
	old:='a'.repeat(511)+'éé'
	new:='🙂'.repeat(130)
	edits:=[EditOp{old_text:old.clone(),new_text:new.clone()},EditOp{old_text:'next',new_text:'done'}]
	payloads:=streamed_partial_payloads(&edits)
	assert !payloads[0].has_edits && !payloads[1].has_edits
	assert payloads[2].edits[0].old_text.len==511 && payloads[2].edits[0].new_text==none
	assert payloads[3].edits[0].old_text==old
	assert payloads[4].edits[0].new_text or { 'missing' }==''
	assert payloads[5].edits[0].new_text or { '' }.len==512
	assert payloads[6].edits[0].new_text or { '' }==new
	assert payloads[7].edits.len==2
	assert payloads[7].edits[0].old_text==old && payloads[7].edits[0].new_text or { '' }==new
	for payload in payloads {
		for edit in payload.edits {
			assert utf8.validate_str(edit.old_text.clone())
			if text:=edit.new_text { assert utf8.validate_str(text.clone()) }
		}
	}
	assert payloads[0].json()=='{"path":"root/src/workspace_snapshot.rs"}'
	assert !payloads[2].json().contains('new_text')
	assert payloads[4].json().contains('"new_text":""')
	assert edits[0].old_text==old
}
fn test_borrowed_chunk_iterator_and_empty_stream() {
	text:='αβγx'
	mut ends:=chunk_ends(&text,4)
	assert ends.next() or { 0 }==4
	assert ends.next() or { 0 }==7
	assert ends.next()==none
	assert text=='αβγx'
	empty:=[]EditOp{}
	assert streamed_partial_payloads(&empty).len==2
}
fn apply_edits(original &string,edits &[]EditOp) string {
	mut text:=original.clone()
	for edit in edits {
		index:=text.index(edit.old_text) or { panic('old text absent') }
		text=text[..index]+edit.new_text+text[index+edit.old_text.len..]
	}
	return text
}
fn test_all_five_fixtures_reconstruct_expected_file() {
	generators:=generator_fixture()
	values:=fixtures(&generators) or { panic(err) }
	assert values.len==5
	assert values[0].name=='tiny_function_rewrite' && values[4].name=='large_multi_edit'
	for fixture in values {
		assert apply_edits(&fixture.old_file_text,&fixture.edits)==fixture.expected_file_text
		assert fixture.old_file_text!=fixture.expected_file_text
	}
	assert values[4].edits.len==16
	assert values[4].edits[0].new_text.split_into_lines().len==35
}
fn test_rewrite_branches_modulo_rules_and_fixed_insertion_bound() {
	generators:=generator_fixture()
	mut rng:=rng_fixture(0) or { panic(err) }
	mut local:= ['x.saturating_add(2)','x.saturating_sub(2)','   ','unchanged']
	rewrite_local_block(mut local,mut rng,&generators) or { panic(err) }
	assert local[0].contains('checked_add(0)')
	assert local[1].contains('saturating_sub(8)')
	assert local[2].contains('value = 2')
	assert local[3].contains('// updated identifier_10003')
	mut many:= ['zero','one','two','','four','five']
	rewrite_many_small_lines(mut many,2,mut rng,&generators) or { panic(err) }
	assert many[0]=='zero' && many[2]=='two' && many[3]=='' && many[4]=='four'
	assert many[1].contains('// audited') && many[5].contains('// audited')
	mut inserted:= ['a','b','c','d','e']
	insert_helper_blocks(mut inserted,LineRange{start:0,end:5},2,mut rng,&generators) or { panic(err) }
	assert inserted.len==9 && inserted[2]=='a' && inserted[3]=='b' && inserted[6]=='c' && inserted[8]=='e'
	lines:= ['a','b','','']
	pattern:=EditPattern{kind:.localized_rewrite,start_line:0,line_count:4}
	assert edit_range(&lines,&pattern).end==2
}

struct PumpState { mut: polls int }
fn poll_three(mut state PumpState) !bool { state.polls++;return state.polls==3 }
fn pump_call(request &Request) !Reply { assert request.operation==.run_until_parked;return Reply{} }
fn test_executor_polling_and_diagnostic_projection() {
	executor:=native_handle(1,.executor,ignore_release)
	host:=shared_host(Host{call:pump_call})
	mut state:=PumpState{}
	block_on_executor(&executor,mut state,poll_three,&host) or { panic(err) }
	assert state.polls==3
	change:=ChangeNotification{uri:'file:///a.rs',version:9}
	diagnostic:=publish_diagnostic(&change)
	assert diagnostic.uri==change.uri && diagnostic.version==9
	assert diagnostic.start_line==0 && diagnostic.start_character==0 && diagnostic.end_line==0 && diagnostic.end_character==1
	assert diagnostic.severity=='warning' && diagnostic.message=='bench diagnostic'
}

fn test_drop_releases_entities_then_pumps_before_context_release() {
	counter:=arc.new_atomic(0)
	release_counter:=counter.clone()
	release:=fn [release_counter] (kind HandleKind,id u64) {
		assert release_counter.add(1)==int(id)-1
		assert kind in [.edit_tool,.thread,.editor,.buffer,.window,.executor,.context]
	}
	call_release:=release
	call:=fn [call_release] (request &Request) !Reply {
		if request.operation==.get_executor { return Reply{handles:[native_handle(6,.executor,call_release)]} }
		assert request.operation in [.remove_window,.update_context,.run_until_parked,.quit_context]
		return Reply{}
	}
	{
		mut harness:=BenchmarkHarness{host:shared_host(Host{call:call}),edit_tool:native_handle(1,.edit_tool,release),thread:native_handle(2,.thread,release),editor:native_handle(3,.editor,release),keep_alive:[native_handle(4,.buffer,release)],window:native_handle(5,.window,release),cx:native_handle(7,.context,release)}
		harness.drop()
		assert counter.load()==7
	}
	assert counter.load()==7
}

fn streamed_call(request &Request) !Reply {
	match request.operation {
		.create_input { return Reply{handles:[native_handle(10,.input_sender,ignore_release),native_handle(11,.input,ignore_release)]} }
		.create_event_stream { return Reply{handles:[native_handle(12,.event_stream,ignore_release),native_handle(13,.event_receiver,ignore_release)]} }
		.run_edit_tool { assert request.handles==[u64(1),11,12,2];return Reply{handles:[native_handle(14,.task,ignore_release)]} }
		.get_executor { return Reply{handles:[native_handle(15,.executor,ignore_release)]} }
		.send_partial { assert request.text.contains(file_project_path) }
		.send_full { assert request.text.contains('"new_text":"after"') }
		else {}
	}
	return Reply{}
}
fn streamed_poll(task &Handle) !EditPoll { assert task.id()==14;return EditPoll{ready:true,output:EditOutput{success:true,new_text:'after'}} }
fn test_streamed_tool_execution_retains_harness_for_criterion_drop_phase() {
	host:=shared_host(Host{call:streamed_call,poll_edit:streamed_poll})
	edits:=[EditOp{old_text:'before',new_text:'after'}]
	harness:=BenchmarkHarness{host:host.clone(),cx:native_handle(2,.context,ignore_release),edit_tool:native_handle(1,.edit_tool,ignore_release),partial_payloads:streamed_partial_payloads(&edits),final_payload:complete_payload(&edits),expected_file_text:'after'}
	registration:=BenchmarkRegistration{host:host.clone()}
	result:=registration.measure(harness) or { panic(err) }
	assert result.output.success && result.output.new_text=='after'
	assert result.harness.cx!=none && result.harness.edit_tool!=none
}
