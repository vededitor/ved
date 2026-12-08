module spawnagenttool

import json2
import sync.arc

pub const name = 'spawn_agent'

pub struct SpawnAgentToolInput implements IClone {
pub:
	label string @[required]
	message string @[required]
	session_id ?string
	model ?string
}

struct WireInput {
	label string @[required]
	message string @[required]
	session_id ?json2.Any
	model ?string
}

pub struct OptionalSessionId { pub: value ?string }

pub fn deserialize_session_id(value ?json2.Any) !OptionalSessionId {
	if v := value {
		if v is json2.Null { return OptionalSessionId{} }
		if v is string { return OptionalSessionId{value: if whitespace_only(&v) { none } else { v.clone() }} }
		return error('invalid type for session_id: expected a string')
	}
	return OptionalSessionId{}
}

fn whitespace_only(value &string) bool {
	for ch in value.runes() {
		if !(ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680), rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)) { return false }
	}
	return true
}

pub fn decode_input(text string) !SpawnAgentToolInput {
	wire := json2.decode[WireInput](text, strict: true)!
	return SpawnAgentToolInput{label: wire.label.clone(), message: wire.message.clone(), session_id: deserialize_session_id(wire.session_id)!.value, model: if model := wire.model { model.clone() } else { none }}
}

pub fn (input &SpawnAgentToolInput) json() string {
	mut fields := map[string]json2.Any{}
	fields['label'] = input.label.clone()
	fields['message'] = input.message.clone()
	fields['session_id'] = if id := input.session_id { json2.Any(id.clone()) } else { json2.Any(json2.Null{}) }
	if model := input.model { fields['model'] = model.clone() }
	return json2.encode(fields)
}

pub struct SessionInfo implements IClone {
pub:
	session_id string @[required]
	message_start_index u64 @[required]
	message_end_index ?u64
}

pub enum OutputKind { success failure }
pub struct SpawnAgentToolOutput {
pub:
	kind OutputKind
	session_id ?string
	output string
	error string
	session_info []SessionInfo
}

fn info_value(info &SessionInfo) json2.Any {
	return json2.Any({'session_id': json2.Any(info.session_id.clone()), 'message_start_index': json2.Any(info.message_start_index), 'message_end_index': if end := info.message_end_index { json2.Any(end) } else { json2.Any(json2.Null{}) }})
}

pub fn (output &SpawnAgentToolOutput) json() string {
	mut fields := map[string]json2.Any{}
	if id := output.session_id { fields['session_id'] = id.clone() }
	if output.kind == .success { fields['output'] = output.output.clone() }
	else { fields['error'] = output.error.clone() }
	fields['session_info'] = if output.session_info.len > 0 { info_value(&output.session_info[0]) } else { json2.Any(json2.Null{}) }
	return json2.encode(fields)
}

pub fn result_content(output SpawnAgentToolOutput) string {
	// Don't show this to the model
	mut fields := map[string]json2.Any{}
	fields['session_id'] = if id := output.session_id { json2.Any(id.clone()) } else { json2.Any(json2.Null{}) }
	if output.kind == .success { fields['output'] = output.output.clone() }
	else { fields['error'] = output.error.clone() }
	return json2.encode(fields)
}

struct SuccessWire {
	session_id string @[required]
	output string @[required]
	session_info SessionInfo @[required]
}
struct ErrorWire {
	session_id ?string
	error string @[required]
	session_info ?SessionInfo
}
pub fn decode_output(text string) !SpawnAgentToolOutput {
	if success := json2.decode[SuccessWire](text, strict: true) {
		return SpawnAgentToolOutput{kind: .success, session_id: success.session_id.clone(), output: success.output.clone(), session_info: [success.session_info]}
	}
	failure := json2.decode[ErrorWire](text, strict: true)!
	return SpawnAgentToolOutput{kind: .failure, session_id: if id := failure.session_id { id.clone() } else { none }, error: failure.error.clone(), session_info: if info := failure.session_info { [info] } else { []SessionInfo{} }}
}

// Rust Rc<dyn ThreadEnvironment> remains shared across tasks. Atomic Arc is used
// for counted ownership, but native environment access stays on its GPUI thread.
pub struct Environment implements Drop {
pub:
	id u64
	release fn (u64) = empty_release
}
fn empty_release(_ u64) {}
pub fn (mut environment Environment) drop() { environment.release(environment.id) }

pub struct SpawnAgentTool { environment arc.Arc[Environment] }
pub fn new(environment arc.Arc[Environment]) SpawnAgentTool { return SpawnAgentTool{environment: environment} }
pub fn kind() string { return 'other' }

pub fn (_ &SpawnAgentTool) initial_title(input ?SpawnAgentToolInput, raw &json2.Any) string {
	if value := input { return value.label.clone() }
	if raw is map[string]json2.Any {
		if label := raw['label'] { if label is string { return label.clone() } }
	}
	return 'Spawning agent'
}

pub struct ToolInput { pub: id string }
pub struct EventStream { pub: id string }
pub struct Subagent { pub: session_id string native_handle u64 }
pub struct SpawnTask {
	tool arc.Arc[SpawnAgentTool]
	input ToolInput
	stream EventStream
}

pub interface Host {
mut:
	receive(input ToolInput) !SpawnAgentToolInput
	create_subagent(environment &Environment, label string, model ?string) !Subagent
	resume_subagent(environment &Environment, session_id string) !Subagent
	num_entries(agent &Subagent) u64
	send(agent &Subagent, message string) !string
	update_metadata(stream &EventStream, info SessionInfo)
	update_content(stream &EventStream, content string, info []SessionInfo)
	telemetry_completed(session_id string, status string)
}

pub struct MissingHost {}
pub fn (mut _ MissingHost) receive(_ ToolInput) !SpawnAgentToolInput { return error('missing ToolInput receiver') }
pub fn (mut _ MissingHost) create_subagent(_ &Environment, _ string, _ ?string) !Subagent { return error('missing ThreadEnvironment.create_subagent') }
pub fn (mut _ MissingHost) resume_subagent(_ &Environment, _ string) !Subagent { return error('missing ThreadEnvironment.resume_subagent') }
pub fn (mut _ MissingHost) num_entries(_ &Subagent) u64 { panic('missing native subagent entry count') }
pub fn (mut _ MissingHost) send(_ &Subagent, _ string) !string { return error('missing native subagent send') }
pub fn (mut _ MissingHost) update_metadata(_ &EventStream, _ SessionInfo) { panic('missing event metadata adapter') }
pub fn (mut _ MissingHost) update_content(_ &EventStream, _ string, _ []SessionInfo) { panic('missing event content adapter') }
pub fn (mut _ MissingHost) telemetry_completed(_ string, _ string) { panic('missing telemetry adapter') }

pub fn run(tool arc.Arc[SpawnAgentTool], input ToolInput, stream EventStream) SpawnTask {
	return SpawnTask{tool: tool, input: input, stream: stream}
}

pub fn execute(task SpawnTask, mut host Host) SpawnAgentToolOutput {
	input := host.receive(task.input) or { return failed(err.msg()) }
	if input.session_id != none && input.model != none { return failed('model cannot be changed when resuming a subagent session') }
	agent := if id := input.session_id {
		host.resume_subagent(task.tool.get().environment.get(), id.clone()) or { return failed(err.msg()) }
	} else {
		host.create_subagent(task.tool.get().environment.get(), input.label.clone(), if model := input.model { model.clone() } else { none }) or { return failed(err.msg()) }
	}
	start := host.num_entries(&agent)
	host.update_metadata(&task.stream, SessionInfo{session_id: agent.session_id.clone(), message_start_index: start})
	mut send_error := ''
	mut send_ok := true
	response := host.send(&agent, input.message.clone()) or { send_ok = false; send_error = err.msg(); '' }
	host.telemetry_completed(agent.session_id.clone(), if send_ok { 'completed' } else { 'error' })
	count := host.num_entries(&agent)
	info := SessionInfo{session_id: agent.session_id.clone(), message_start_index: start, message_end_index: if count == 0 { u64(0) } else { count - 1 }}
	content := if send_ok { response.clone() } else { send_error.clone() }
	host.update_content(&task.stream, content, [info.clone()])
	if send_ok { return SpawnAgentToolOutput{kind: .success, session_id: agent.session_id.clone(), output: response, session_info: [info]} }
	return SpawnAgentToolOutput{kind: .failure, session_id: agent.session_id.clone(), error: send_error, session_info: [info]}
}

pub fn (_ &SpawnAgentTool) replay(_ SpawnAgentToolInput, output SpawnAgentToolOutput,
	stream EventStream, mut host Host) {
	content := if output.kind == .success { output.output.clone() } else { output.error.clone() }
	host.update_content(&stream, content, output.session_info)
}

fn failed(message string) SpawnAgentToolOutput { return SpawnAgentToolOutput{kind: .failure, error: message} }
