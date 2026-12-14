// vtest vflags: -ownership
module predictionrepair

import modules.agent.edit_prediction.predictionscore

#include "@VMODROOT/modules/agent/edit_prediction/predictionrepair/fixture.h"
fn C.pr_reset()
fn C.pr_release(u64, int)
fn C.pr_drop_count(int) int
fn fixture_release(id u64, kind ResourceKind) { C.pr_release(id, int(kind)) }

struct FixtureHost {
	response ?GenerationResponse
	fail_parse bool
	fail_generate bool
	fail_parse_output bool
	pending []u64
mut:
	parsed int
	created []string
	requests []GenerationRequest
	synced int
	sleeps []u64
	logs []string
	statuses []string
	groups []string
	steps int
	pending_index int
	next_id u64 = 1
}
fn (_ &FixtureHost) prompt_asset(name &string) string { assert *name == 'repair.md'; return '{actual_patch_word_diff}\n{quality_feedback}\n{token_change_info}' }
fn (h &FixtureHost) parse_teacher(_ &Example, output &string) !ParseResult {
	if h.fail_parse { return error('bad teacher format') }
	return ParseResult{patch: 'parsed ${*output}', cursor: ActualCursor{path: 'src/main.v', row: 1, column: 2, offset: 40, editable_region_offset: 3}}
}
fn (mut h FixtureHost) run_parse_output(mut example Example) ! {
	h.parsed++
	if h.fail_parse_output { return error('parse output unavailable') }
	assert example.spec.name.len > 0
}
fn (mut h FixtureHost) resource(kind ResourceKind) NativeResource { id := h.next_id; h.next_id++; return NativeResource{id, kind, fixture_release} }
fn (mut h FixtureHost) create_client(backend BatchProvider, plain bool, cache_db &string) !NativeResource {
	assert *cache_db == 'cache.db'
	h.created << '${backend}:${plain}'
	return h.resource(.client)
}
fn (mut h FixtureHost) generate(client &NativeResource, _ BatchProvider, request GenerationRequest) !GenerationResult {
	assert client.kind == .client
	h.requests << request
	if h.fail_generate { return error('network failed') }
	return h.response_copy()
}
fn (h &FixtureHost) response_copy() GenerationResult {
	if response := h.response { return GenerationResult{response: response.clone()} }
	return GenerationResult{}
}
fn (mut h FixtureHost) start_group(name &string) NativeResource { h.groups << name.clone(); return h.resource(.progress_group) }
fn (mut h FixtureHost) start_repair(group &NativeResource) NativeResource { assert group.kind == .progress_group; h.steps++; return h.resource(.progress_step) }
fn (mut h FixtureHost) set_substatus(_ &NativeResource, status &string) { h.statuses << status.clone() }
fn (mut h FixtureHost) sync_client_batches(_ &NativeResource, _ BatchProvider) ! { h.synced++ }
fn (mut h FixtureHost) pending_client_batches(_ &NativeResource, _ BatchProvider) !u64 {
	if h.pending_index >= h.pending.len { return 0 }
	value := h.pending[h.pending_index]
	h.pending_index++
	return value
}
fn (mut h FixtureHost) sleep_seconds(seconds u64) { h.sleeps << seconds }
fn (mut h FixtureHost) stderr(text &string) { h.logs << text.clone() }

fn fixture_example() Example {
	mut result := new_example()
	result.spec.name = 'example'
	result.prompt_inputs = PromptInputs{serialized: '{}'}
	result.prompt = ExamplePrompt{input: 'original teacher prompt'}
	result.predictions = [ExamplePrediction{actual_output: 'original teacher response', actual_patch: '+old',
		actual_cursor: ActualCursor{path: 'a', row: 3, column: 4, offset: 100, editable_region_offset: 12}}]
	result.qa = [QaEntry{value: Qa{reasoning: 'wrong', reverts_edits: true, confidence: 1}}]
	return result
}

fn test_qa_priority_thresholds_and_score_fallback() {
	mut sample := fixture_example()
	assert needs_repair(&sample, 2)
	sample.qa = [QaEntry{value: Qa{reverts_edits: false, confidence: 5}}]
	sample.score = [predictionscore.PredictionScore{reversal_ratio: 1, wrong_editable_region: true}]
	assert !needs_repair(&sample, 2)
	sample.qa = [QaEntry{}]
	assert needs_repair(&sample, 2)
	sample.score = [predictionscore.PredictionScore{reversal_ratio: 0.9}]
	assert !needs_repair(&sample, 2)
	sample.qa = [QaEntry{value: Qa{confidence: 2}}]
	assert needs_repair(&sample, 2)
}

fn test_feedback_defaults_and_speculative_signal_does_not_change_eligibility() {
	mut sample := fixture_example()
	sample.qa = [QaEntry{value: Qa{}}]
	qa := build_qa_feedback(&sample) or { panic('QA absent') }
	assert qa == '- **Reverts user edits**: unknown\n- **Confidence score**: unknown/5\n- **Reasoning**: No reasoning provided'
	sample.qa = []QaEntry{}
	sample.score = [predictionscore.PredictionScore{discarded_chars: 81, exact_lines_fp: 6}]
	feedback := build_score_feedback(&sample) or { panic('score absent') }
	assert feedback.contains('too large or speculative')
	assert feedback.contains('\n            In general,')
	assert !needs_repair(&sample, 2)
}

fn test_repair_message_requires_prediction_patch_and_feedback() {
	host := FixtureHost{}
	mut sample := new_example()
	if _ := build_repair_message(&sample, &host) { assert false } else { assert err.msg() == 'no predictions available' }
	sample.predictions = [ExamplePrediction{}]
	if _ := build_repair_message(&sample, &host) { assert false } else { assert err.msg().contains('no actual_patch') }
	sample.predictions = [ExamplePrediction{actual_patch: ''}]
	if _ := build_repair_message(&sample, &host) { assert false } else { assert err.msg().contains('no quality feedback') }
}

fn test_prompt_replacements_and_large_token_note() {
	host := FixtureHost{}
	mut sample := fixture_example()
	mut words := []string{}
	for i in 0 .. 110 { words << 'value${i}' }
	sample.predictions = [ExamplePrediction{actual_patch: '+${words.join(" ")}\n'}]
	message := build_repair_message(&sample, &host) or { panic(err) }
	assert !message.contains('{quality_feedback}')
	assert message.contains('{+value0 value1 ') && message.contains('value109+}')
	assert message.contains('## Token Change Statistics')
	assert message.contains('token change count is high')
}

fn test_keep_previous_sentinel_clones_patch_and_cursor() {
	host := FixtureHost{fail_parse: true}
	mut sample := fixture_example()
	response := 'Some explanation KEEP_PREVIOUS trailing text'
	result := parse(&sample, &response, &host) or { panic(err) }
	assert result.patch == '+old'
	cursor := result.cursor or { panic('cursor missing') }
	assert cursor.path == 'a' && cursor.row == 3 && cursor.column == 4
	assert cursor.offset == 100 && (cursor.editable_region_offset or { 0 }) == 12
	sample.predictions = [ExamplePrediction{}]
	empty := parse(&sample, &response, &host) or { panic(err) }
	assert empty.patch == '' && empty.cursor == none
}

fn run_cached_repairs() {
	mut host := FixtureHost{response: GenerationResponse{anthropic_content: [
		ContentPart{kind: .text, text: 'KEEP_'}, ContentPart{kind: .other, text: 'ignored'}, ContentPart{kind: .text, text: 'PREVIOUS'}]}}
	mut runtime := Runtime{cache_db: 'cache.db'}
	name := 'group'
	group := host.start_group(&name)
	mut first := fixture_example()
	mut second := fixture_example()
	runtime.run_repair(mut first, &RepairArgs{}, &group, mut host) or { panic(err) }
	runtime.run_repair(mut first, &RepairArgs{}, &group, mut host) or { panic(err) }
	runtime.run_repair(mut second, &RepairArgs{}, &group, mut host) or { panic(err) }
	assert first.predictions.len == 2 && second.predictions.len == 2
	assert first.predictions[1].actual_patch or { '' } == '+old'
	assert host.created == ['anthropic:false']
	assert host.requests.len == 2
	assert host.parsed == 2 && host.steps == 2
	assert_request(&host.requests)
}
fn assert_request(requests &[]GenerationRequest) {
	request := &(*requests)[0]
	assert request.model == 'claude-sonnet-4-6' && request.max_tokens == 16384
	assert request.seed == none && !request.cache_only
	assert request.messages.len == 3
	assert request.messages[0].role == .user && request.messages[1].role == .assistant && request.messages[2].role == .user
	assert request.messages[0].text == 'original teacher prompt'
	assert request.messages[1].text == 'original teacher response'
	assert request.messages[1].tool_calls.len == 0
	assert request.messages[0].cache_control == none
}
fn test_client_cache_progress_and_shared_resource_cleanup() {
	C.pr_reset()
	run_cached_repairs()
	assert C.pr_drop_count(int(ResourceKind.client)) == 1
	assert C.pr_drop_count(int(ResourceKind.progress_group)) == 1
	assert C.pr_drop_count(int(ResourceKind.progress_step)) == 2
}

fn test_openai_collects_only_assistant_text_in_choice_order() {
	mut host := FixtureHost{response: GenerationResponse{openai_choices: [
		ResponseMessage{role: .user, content: MessageContent{plain: 'ignored'}},
		ResponseMessage{role: .assistant, content: MessageContent{plain: 'one'}},
		ResponseMessage{role: .assistant, content: MessageContent{kind: .multipart, parts: [ContentPart{kind: .other, text: 'ignored'}, ContentPart{kind: .text, text: 'two'}]}}
	]}}
	mut runtime := Runtime{cache_db: 'cache.db'}
	name := 'test'
	group := host.start_group(&name)
	mut sample := fixture_example()
	runtime.run_repair(mut sample, &RepairArgs{backend: .openai, no_batch: true}, &group, mut host) or { panic(err) }
	assert host.created == ['openai:true']
	assert host.requests[0].model == 'gpt-5.2'
	assert sample.predictions[1].actual_output == 'onetwo'
	assert sample.predictions[1].actual_patch or { '' } == 'parsed onetwo'
	parsed_cursor := clone_actual_cursor(&sample.predictions[1]) or { panic('parsed cursor missing') }
	assert parsed_cursor.offset == 40 && (parsed_cursor.editable_region_offset or { 0 }) == 3
}

fn test_deferred_response_adds_no_prediction_and_parse_error_is_recorded() {
	mut runtime := Runtime{cache_db: 'cache.db'}
	mut deferred := FixtureHost{}
	name := 'test'
	group := deferred.start_group(&name)
	mut sample := fixture_example()
	before_deferred := C.pr_drop_count(int(ResourceKind.progress_step))
	runtime.run_repair(mut sample, &RepairArgs{}, &group, mut deferred) or { panic(err) }
	assert sample.predictions.len == 1
	assert C.pr_drop_count(int(ResourceKind.progress_step)) == before_deferred + 1
	mut failed := FixtureHost{fail_generate: true}
	mut rejected := false
	runtime.run_repair(mut sample, &RepairArgs{}, &group, mut failed) or { rejected = true; assert err.msg() == 'network failed' }
	assert rejected && sample.predictions.len == 1
	assert C.pr_drop_count(int(ResourceKind.progress_step)) == before_deferred + 2
	mut bad := FixtureHost{fail_parse: true, response: GenerationResponse{anthropic_content: [ContentPart{kind: .text, text: 'bad'}]}}
	runtime.run_repair(mut sample, &RepairArgs{}, &group, mut bad) or { panic(err) }
	assert sample.predictions.len == 2
	assert sample.predictions[1].actual_patch == none
	assert sample.predictions[1].error or { '' } == 'Failed to parse repair response: bad teacher format'
	assert !has_successful_repair(&sample)
	assert C.pr_drop_count(int(ResourceKind.progress_step)) == before_deferred + 3
}

fn test_run_validation_errors_preserve_order() {
	mut runtime := Runtime{cache_db: 'cache.db'}
	mut host := FixtureHost{}
	name := 'test'
	group := host.start_group(&name)
	mut sample := fixture_example()
	sample.prompt_inputs = none
	mut missing_inputs := false
	runtime.run_repair(mut sample, &RepairArgs{}, &group, mut host) or { missing_inputs = true; assert err.msg().contains('prompt_inputs missing') }
	assert missing_inputs
	assert host.parsed == 1 && host.steps == 0
	sample.prompt_inputs = PromptInputs{}
	sample.prompt = none
	mut missing_prompt := false
	runtime.run_repair(mut sample, &RepairArgs{}, &group, mut host) or { missing_prompt = true; assert err.msg().contains('prompt missing') }
	assert missing_prompt
}

fn test_wait_sync_poll_and_plain_short_circuit() {
	mut runtime := Runtime{cache_db: 'cache.db'}
	mut host := FixtureHost{pending: [u64(2), 1, 0]}
	runtime.wait_for_batches(&RepairArgs{}, mut host) or { panic(err) }
	assert host.sleeps == [u64(30), 30]
	assert host.synced == 2
	assert host.created.len == 1
	assert host.logs.len == 2
	runtime.wait_for_batches(&RepairArgs{no_batch: true}, mut host) or { panic(err) }
	runtime.sync_batches(&RepairArgs{no_batch: true}, mut host) or { panic(err) }
	assert host.synced == 2
}

fn test_reprocessing_and_report_counts() {
	mut runtime := Runtime{cache_db: 'cache.db'}
	mut host := FixtureHost{response: GenerationResponse{anthropic_content: [ContentPart{kind: .text, text: 'KEEP_PREVIOUS'}]}}
	mut samples := [fixture_example(), fixture_example()]
	samples[1].qa = [QaEntry{value: Qa{confidence: 5}}]
	runtime.reprocess_after_batch_wait(mut samples, &RepairArgs{}, mut host) or { panic(err) }
	assert samples[0].predictions.len == 2 && samples[1].predictions.len == 1
	assert host.groups == ['example']
	assert host.logs[0] == 'Reprocessed 1 example(s) with batch results\n'
	print_report(&samples, 2, mut host)
	assert host.logs[1].contains('1/2 didn\'t need repair')
	assert host.logs[1].contains('1 repaired successfully')
}
