module spawnagenttool

import json2
import sync.arc

struct TestHost {
mut:
	inputs []SpawnAgentToolInput
	error_on_receive string
	error_on_create string
	error_on_send string
	created []string
	resumed []string
	models []string
	messages []string
	infos []SessionInfo
	contents []string
	telemetry []string
	counts []u64 = [u64(4), 2]
	order []string
}
fn (mut h TestHost) receive(_ ToolInput) !SpawnAgentToolInput {
	if h.error_on_receive != '' { return error(h.error_on_receive.clone()) }
	return h.inputs.pop()
}
fn (mut h TestHost) create_subagent(_ &Environment,label string,model ?string) !Subagent {
	h.created << label
	if m := model { h.models << m.clone() }
	if h.error_on_create != '' { return error(h.error_on_create.clone()) }
	return Subagent{session_id: 'session/雪'}
}
fn (mut h TestHost) resume_subagent(_ &Environment,id string) !Subagent {
	h.resumed << id.clone()
	return Subagent{session_id: id}
}
fn (mut h TestHost) num_entries(_ &Subagent) u64 { return h.counts.pop() }
fn (mut h TestHost) send(_ &Subagent,message string) !string {
	h.order << 'send'
	h.messages << message
	if h.error_on_send != '' { return error(h.error_on_send.clone()) }
	return 'final answer'
}
fn (mut h TestHost) update_metadata(_ &EventStream,info SessionInfo) { h.order << 'metadata'; h.infos << info }
fn (mut h TestHost) update_content(_ &EventStream,content string,info []SessionInfo) { h.order << 'content'; h.contents << content; h.infos << info }
fn (mut h TestHost) telemetry_completed(_ string,status string) { h.order << 'telemetry'; h.telemetry << status }

fn task() SpawnTask { return run(arc.new(new(arc.new(Environment{}))),ToolInput{},EventStream{}) }
fn make_input_value() SpawnAgentToolInput { return SpawnAgentToolInput{label: 'Research', message: 'full context'} }

fn test_session_id_deserialization_and_roundtrip() {
	for id in ['null','""','"   "','"\\u00a0\\u3000"'] {
		v := decode_input('{"label":"label","message":"message","session_id":${id}}') or { panic(err) }
		assert v.session_id == none
	}
	legacy := '  session/雪:"quoted"\\opaque  '
	json := json2.encode({'label':'label','message':'message','session_id':legacy})
	v := decode_input(json) or { panic(err) }
	assert v.session_id or { '' } == legacy
	roundtrip := decode_input(v.json()) or { panic(err) }
	assert roundtrip.session_id or { '' } == legacy
	assert !(v.json().contains('model'))
	for bad in ['10','false','[]','{}'] { if _ := decode_input('{"label":"l","message":"m","session_id":${bad}}') { assert false } }
	if _ := decode_input('{}') { assert false }
}

fn test_new_session_success_events_metadata_and_model() {
	mut h := TestHost{inputs:[SpawnAgentToolInput{label:'label',message:'context',model:'exact-model'}]}
	out := execute(task(),mut h)
	assert out.kind == .success && out.output == 'final answer'
	assert h.created == ['label'] && h.models == ['exact-model'] && h.messages == ['context']
	assert h.infos[0].message_start_index == 2 && h.infos[0].message_end_index == none
	assert h.infos[1].message_end_index or { u64(99) } == 3
	assert h.order == ['metadata','send','telemetry','content']
	assert h.contents == ['final answer'] && h.telemetry == ['completed']
	assert !result_content(out).contains('session_info')
}

fn test_resume_and_send_failure_keep_created_session() {
	mut h := TestHost{inputs:[SpawnAgentToolInput{label:'ignored',message:'follow-up',session_id:'old'}],error_on_send:'failed',counts:[u64(0),7]}
	out := execute(task(),mut h)
	assert h.created.len == 0 && h.resumed == ['old']
	assert out.kind == .failure && out.error == 'failed'
	assert out.session_id or { '' } == 'old'
	assert out.session_info[0].message_start_index == 7
	assert out.session_info[0].message_end_index or { u64(99) } == 0
	assert h.contents == ['failed'] && h.telemetry == ['error']
	roundtrip := decode_output(out.json()) or { panic(err) }
	assert roundtrip.session_id or { '' } == 'old'
	assert !result_content(out).contains('session_info')
}

fn test_precreation_errors_have_no_events_and_shared_environment_is_released() {
	environment := arc.new(Environment{})
	tool := arc.new(new(environment.clone()))
	mut h := TestHost{inputs:[SpawnAgentToolInput{label:'label',message:'message',session_id:'old',model:''}]}
	out := execute(run(tool,ToolInput{},EventStream{}),mut h)
	assert environment.strong_count() == 1
	assert out.error == 'model cannot be changed when resuming a subagent session'
	assert out.session_id == none && out.session_info.len == 0
	assert h.order.len == 0 && h.created.len == 0 && h.resumed.len == 0
	mut receive := TestHost{error_on_receive:'input error'}
	assert execute(task(),mut receive).error == 'input error'
	mut create := TestHost{inputs:[make_input_value()],error_on_create:'create error'}
	assert execute(task(),mut create).error == 'create error'
	assert create.order.len == 0
}

fn test_titles_replay_and_model_error_json() {
	tool := new(arc.new(Environment{}))
	raw := json2.Any({'label':json2.Any('raw label')})
	assert tool.initial_title(none,&raw) == 'raw label'
	null := json2.Any(json2.Null{})
	assert tool.initial_title(none,&null) == 'Spawning agent'
	assert tool.initial_title(SpawnAgentToolInput{label:'',message:''},&raw) == ''
	mut host := TestHost{}
	out := decode_output('{"error":"old failure","session_info":null}') or { panic(err) }
	tool.replay(make_input_value(),out,EventStream{},mut host)
	assert host.contents == ['old failure'] && host.infos.len == 0
	text := result_content(SpawnAgentToolOutput{kind:.failure,error:'failed'})
	decoded := json2.decode[map[string]json2.Any](text) or { panic(err) }
	id_value := decoded['session_id'] or { panic('missing session_id') }
	assert id_value is json2.Null
	mut missing := MissingHost{}
	assert execute(task(),mut missing).error == 'missing ToolInput receiver'
}
