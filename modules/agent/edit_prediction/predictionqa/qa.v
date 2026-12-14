// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/edit_prediction_cli/src/qa.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module predictionqa

import json2
import modules.agent.edit_prediction.predictionworddiff
import strconv

// Quality assessment of predictions using LLM-as-a-judge. The provider client
// owns batching and caching; this module owns orchestration and response parsing.
pub enum BatchProvider { anthropic openai }
// Arguments for the QA command.
pub struct QaArgs implements Copy {
pub:
	// Use the synchronous API instead of batches.
	no_batch bool
	// Which LLM provider to use (anthropic or openai).
	backend BatchProvider = .openai
}
pub fn model_for_backend(backend BatchProvider) string {
	return match backend { .anthropic { 'claude-sonnet-4-5' } .openai { 'gpt-5.2' } }
}
// Result of QA evaluation for a single prediction.
pub struct QaResult implements IClone {
pub:
	// Free-form reasoning from the judge.
	reasoning ?string
	// Whether the prediction undoes intentional user edits.
	reverts_edits ?bool
	// User acceptance confidence, described by the prompt as 1–5. The parser
	// deliberately preserves the source's u64-to-u8 cast instead of clamping.
	confidence ?u8
	// Raw model response.
	response ?string
	// Parsing or request error text.
	error ?string
}
pub struct Prediction implements IClone { pub: actual_patch ?string }
pub struct BufferChange implements IClone { pub: path string old_path string diff string }
pub struct PromptInputs implements IClone { pub: events []BufferChange }
pub struct Example implements IClone {
pub mut:
	predictions []Prediction
	prompt_inputs ?PromptInputs
	qa []?QaResult
}
pub enum PartKind { text other }
pub struct ContentPart implements IClone { pub: kind PartKind text string }
pub struct PlainContent implements IClone { pub: text string }
pub struct MultipartContent implements IClone { pub: parts []ContentPart }
pub type MessageContent = PlainContent | MultipartContent
pub enum Role { assistant user system }
pub struct Choice implements IClone { pub: role Role content ?MessageContent }
pub struct QaResponse implements IClone {
pub:
	anthropic_content []ContentPart
	choices []Choice
}
pub struct QaRequest {
pub:
	model string
	max_tokens int = 1024
	// The one user message takes ownership of the completed prompt.
	prompt string
	stream bool
}
pub struct GeneratedResponse { pub: response ?QaResponse }
pub interface QaClient {
mut:
	generate(request QaRequest) !GeneratedResponse
	sync_batches() !
}
pub interface QaHost {
	extract_cursor_excerpt(example &Example) !string
	prompt_template() string
mut:
	run_parse_output(mut example Example) !
	create_client(backend BatchProvider, no_batch bool) !QaClient
	start_progress() u64
	set_substatus(progress u64, text &string)
	finish_progress(progress u64)
}
pub struct MissingQaClient {}
pub fn (mut _ MissingQaClient) generate(_ QaRequest) !GeneratedResponse { return error('LLM client adapter is not connected') }
pub fn (mut _ MissingQaClient) sync_batches() ! { return error('LLM batch client adapter is not connected') }

struct ClientSlot {
	backend BatchProvider
	no_batch bool
mut:
	client QaClient
}
// One retained client for each provider/mode, corresponding to the four Rust
// OnceLocks. The application owns this runtime for the command's lifetime.
pub struct QaRuntime {
mut:
	clients []ClientSlot
}
fn (mut runtime QaRuntime) client_index(args &QaArgs, mut host QaHost) int {
	for ix in 0 .. runtime.clients.len {
		if runtime.clients[ix].backend == args.backend && runtime.clients[ix].no_batch == args.no_batch { return ix }
	}
	client := host.create_client(args.backend, args.no_batch) or {
		name := if args.backend == .anthropic { 'Anthropic' } else { 'OpenAI' }
		panic('Failed to create ${name} client: ${err.msg()}')
	}
	runtime.clients << ClientSlot{backend: args.backend, no_batch: args.no_batch, client: client}
	return runtime.clients.len - 1
}

// Build the assessment prompt for an example.
pub fn build_prompt(example &Example, host &QaHost) !string {
	if example.predictions.len == 0 { return error('no predictions available') }
	patch := example.predictions[0].actual_patch or { return error('no actual_patch available (run predict first)') }
	inputs := example.prompt_inputs or { return error('prompt_inputs missing (run context retrieval first)') }
	actual_diff := predictionworddiff.unified_to_word_diff(&patch)
	excerpt := host.extract_cursor_excerpt(example) or { return error('failed to extract cursor excerpt: ${err.msg()}') }
	mut history := ''
	for event in inputs.events {
		history += '--- a${event.old_path}\n'
		history += '+++ b${event.path}\n'
		history += predictionworddiff.unified_to_word_diff(&event.diff)
		history += '\n\n'
	}
	template := host.prompt_template()
	return template.replace('{edit_history}', history).replace('{cursor_excerpt}', excerpt).replace('{actual_patch_word_diff}', actual_diff)
}

pub fn extract_codeblock(response &string) ?string {
	lines := response.split_into_lines()
	for ix, line in lines {
		if !line.starts_with('```') { continue }
		for end in ix + 1 .. lines.len {
			if lines[end].starts_with('```') { return lines[ix + 1 .. end].join('\n') }
		}
		return lines[ix + 1 ..].join('\n')
	}
	return none
}

struct ParsedFields {
	reasoning json2.Any
	reverts_edits json2.Any
	confidence string @[raw]
}
fn parsed_result(text &string, response &string) ?QaResult {
	parsed := json2.decode_standard[json2.Any](*text) or { return none }
	mut reasoning := ?string(none)
	mut reverts := ?bool(none)
	mut confidence := ?u8(none)
	if parsed is map[string]json2.Any {
		if fields := json2.decode_standard[ParsedFields](*text) {
			if fields.reasoning is string { reasoning = fields.reasoning.clone() }
			if fields.reverts_edits is bool { reverts = fields.reverts_edits }
			// serde_json::Value::as_u64 accepts unsigned integer tokens only;
			// a float such as 4.0 is not a confidence even when integral.
			if fields.confidence.len > 0 && fields.confidence.bytes().all(it >= `0` && it <= `9`) {
				if value := strconv.atou64(fields.confidence) { confidence = u8(value) }
			}
		}
	}
	return QaResult{reasoning: reasoning, reverts_edits: reverts, confidence: confidence, response: response.clone()}
}

pub fn parse_response(response &string) QaResult {
	if codeblock := extract_codeblock(response) {
		if result := parsed_result(&codeblock, response) { return result }
	}
	trimmed := response.trim_space()
	if result := parsed_result(&trimmed, response) { return result }
	return QaResult{
		reasoning: response.clone()
		response: response.clone()
		error: 'Could not parse JSON from response'
	}
}

fn response_text(response &QaResponse, backend BatchProvider) string {
	mut text := ''
	if backend == .anthropic {
		for part in response.anthropic_content { if part.kind == .text { text += part.text } }
	} else {
		for choice in response.choices {
			if choice.role != .assistant { continue }
			if content := choice.content {
				match content {
					PlainContent { text += content.text }
					MultipartContent { for part in content.parts { if part.kind == .text { text += part.text } } }
				}
			}
		}
	}
	return text
}

// Borrow the cached result and project only the scalar used by the caller.
fn first_confidence(example &Example) ?u8 {
	if example.qa.len > 0 {
		return (example.qa[0] or { return none }).confidence
	}
	return none
}

// Evaluate one example. A pending batch returns none and leaves qa unchanged.
pub fn run_qa(mut example Example, args &QaArgs, mut runtime QaRuntime, mut host QaHost) ! {
	if first_confidence(&example) != none { return }
	host.run_parse_output(mut example) or { return error('Failed to execute run_parse_output: ${err.msg()}') }
	if example.prompt_inputs == none { return error('prompt_inputs missing (run context retrieval first)') }
	progress := host.start_progress()
	defer { host.finish_progress(progress) }
	model := model_for_backend(args.backend)
	prompt := build_prompt(&example, &host) or { return error('Failed to build QA prompt: ${err.msg()}') }
	status := 'generating'
	host.set_substatus(progress, &status)
	index := runtime.client_index(args, mut host)
	generated := runtime.clients[index].client.generate(QaRequest{model: model, prompt: prompt})!
	response := generated.response or { return }
	text := response_text(&response, args.backend)
	result := parse_response(&text)
	mut qa := []?QaResult{len: example.predictions.len, init: none}
	if qa.len > 0 { qa[0] = result }
	example.qa = qa
}

// Upload pending requests and download finished batch results.
pub fn sync_batches(args &QaArgs, mut runtime QaRuntime, mut host QaHost) ! {
	if args.no_batch { return }
	index := runtime.client_index(args, mut host)
	runtime.clients[index].client.sync_batches()!
}

// serde's skip_serializing_if(None) omits only absent values: Some(false) and
// Some(0) remain fields. Building the object explicitly preserves that rule.
pub fn (result &QaResult) to_json() string {
	mut fields := map[string]json2.Any{}
	if value := result.reasoning { fields['reasoning'] = value.clone() }
	if value := result.reverts_edits { fields['reverts_edits'] = value }
	if value := result.confidence { fields['confidence'] = value }
	if value := result.response { fields['response'] = value.clone() }
	if value := result.error { fields['error'] = value.clone() }
	return json2.encode(fields)
}
pub fn deserialize_result(text &string) !QaResult { return json2.decode_standard[QaResult](*text) }
