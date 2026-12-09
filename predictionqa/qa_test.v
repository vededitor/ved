// vtest vflags: -ownership
module predictionqa

import sync.arc

struct Client { calls arc.Atomic[int] }
fn (mut c Client) generate(request QaRequest) !GeneratedResponse {
	assert request.max_tokens == 1024 && !request.stream
	assert request.model == 'gpt-5.2'
	c.calls.add(1)
	return GeneratedResponse{response: QaResponse{choices: [Choice{role: .assistant, content: PlainContent{text: '{"confidence":4,"reasoning":"good"}'}}]}}
}
fn (mut c Client) sync_batches() ! { c.calls.add(10) }
struct Host {
	calls arc.Atomic[int]
mut:
	creates int
	parsed int
	started int
	finished int
}
fn (_ &Host) unified_to_word_diff(diff &string) string { return diff.clone() }
fn (_ &Host) extract_cursor_excerpt(_ &Example) !string { return 'cursor'.to_owned() }
fn (_ &Host) prompt_template() string { return '{edit_history}|{cursor_excerpt}|{actual_patch_word_diff}'.to_owned() }
fn (mut host Host) run_parse_output(mut _ Example) ! { host.parsed++ }
fn (mut host Host) create_client(_ BatchProvider, _ bool) !QaClient { host.creates++; return Client{calls: host.calls.clone()} }
fn (mut host Host) start_progress() u64 { host.started++; return u64(host.started) }
fn (mut host Host) set_substatus(_ u64, text &string) { assert *text == 'generating' }
fn (mut host Host) finish_progress(_ u64) { host.finished++ }

fn test_json_codeblock_fallback_types_and_truncating_confidence() {
	response := 'reason\n```json\n{"reasoning":"ok","confidence":260,"reverts_edits":false}\n```\n'
	result := parse_response(&response)
	assert result.reasoning? == 'ok'
	assert result.confidence? == 4
	assert !result.reverts_edits?
	bad := 'bad JSON'; assert parse_response(&bad).error? == 'Could not parse JSON from response'
	float := '{"confidence":4.0,"reasoning":5}'; parsed := parse_response(&float)
	assert parsed.confidence == none && parsed.reasoning == none && parsed.error == none
	array := '[1,2]'; assert parse_response(&array).error == none
	unclosed := '```\n{"confidence":5}'; assert parse_response(&unclosed).confidence? == 5
	maximum := '{"confidence":18446744073709551615}'; assert parse_response(&maximum).confidence? == 255
}

fn test_prompt_history_order_and_missing_inputs() {
	mut host := Host{calls: arc.new_atomic(0)}
	example := Example{predictions: [Prediction{actual_patch: 'patch'}], prompt_inputs: PromptInputs{events: [BufferChange{path: '/new', old_path: '/old', diff: 'diff'}]}}
	assert build_prompt(&example, &host)! == '--- a/old\n+++ b/new\ndiff\n\n|cursor|patch'
	empty := Example{}
	if _ := build_prompt(&empty, &host) { assert false } else { assert err.msg() == 'no predictions available' }
}

fn test_client_reuse_short_circuit_and_batch_sync() {
	mut host := Host{calls: arc.new_atomic(0)}
	mut runtime := QaRuntime{}
	mut example := Example{predictions: [Prediction{actual_patch: 'patch'}, Prediction{}], prompt_inputs: PromptInputs{}}
	args := QaArgs{}
	run_qa(mut example, &args, mut runtime, mut host)!
	assert example.qa.len == 2 && example.qa[1] == none
	assert host.creates == 1 && host.parsed == 1 && host.finished == 1
	run_qa(mut example, &args, mut runtime, mut host)!
	assert host.parsed == 1 && host.calls.load() == 1
	first := example.qa[0] or { panic('missing QA') }
	assert first.confidence? == 4
	sync_batches(&args, mut runtime, mut host)!
	assert host.creates == 1 && host.calls.load() == 11
	plain := QaArgs{no_batch: true}
	sync_batches(&plain, mut runtime, mut host)!
	assert host.creates == 1
}

fn test_result_serialization_keeps_false_and_zero_but_omits_none() {
	result := QaResult{confidence: u8(0), reverts_edits: false}
	encoded := result.to_json()
	assert !encoded.contains('reasoning') && !encoded.contains('response') && !encoded.contains('error')
	assert encoded.contains('"reverts_edits":false') && encoded.contains('"confidence":0')
	decoded := deserialize_result(&encoded)!
	assert decoded.confidence? == 0 && !decoded.reverts_edits?
}
