// SPDX-License-Identifier: GPL-3.0-or-later
module mercuryprediction

import encoding.utf8
import json2
import sync.arc

pub fn new_mercury(mut app App) Mercury {
	return Mercury{api_token: mercury_api_token(mut app), payment_required_error: arc.new_atomic(false)}
}

pub fn (mercury &Mercury) has_payment_required_error() bool { return mercury.payment_required_error.load() }
pub fn (mercury &Mercury) set_payment_required_error(value bool) { mercury.payment_required_error.store(value) }

pub fn mercury_api_token(mut app App) arc.Arc[ApiKeyState] {
	if app.global_key.len > 0 { return app.global_key[0].clone() }
	entity := arc.new(ApiKeyState{})
	app.global_key << entity.clone()
	return entity
}

pub fn load_mercury_api_token(mut app App, provider &CredentialsProvider) ! {
	url := mercury_credentials_url
	environment := mercury_token_env_var
	provider.load_cached(mercury_api_token(mut app), &url, &environment)!
}

pub fn (mercury &Mercury) request_prediction(input ModelInput, provider &CredentialsProvider, http arc.Arc[SharedHttpClient], mut services Services) ?PredictionTask {
	url := mercury_credentials_url
	environment := mercury_token_env_var
	provider.load_cached(mercury.api_token.clone(), &url, &environment) or {}
	key := api_key(&mercury.api_token) or { return none }
	return PredictionTask{input: input, api_token: key, http: http, payment_required: mercury.payment_required_error.clone(), request_start: services.now_ns()}
}

pub fn (task PredictionTask) run(mut services Services) !PredictionResult {
	result := task.execute(mut services) or {
		payment_required := is_mercury_payment_required_error(err)
		task.payment_required.store(payment_required)
		services.notify()
		return MercuryPredictionError{message: 'Mercury edit prediction failed: ${err.msg()}', payment_required: payment_required}
	}
	task.payment_required.store(false)
	services.notify()
	return result
}

fn (task &PredictionTask) execute(mut services Services) !PredictionResult {
	input := &task.input
	snapshot := &input.snapshot
	full_path := if path := snapshot.file_path { path.clone() } else { 'untitled' }
	excerpt := services.compute_cursor_excerpt(snapshot, input.position)!
	if excerpt.offset_range.start < 0 || excerpt.offset_range.end > snapshot.text.get().len || excerpt.offset_range.end < excerpt.offset_range.start { return error('Invalid cursor excerpt range') }
	related_files := services.filter_redundant_excerpts(input.related_files.clone(), &full_path, excerpt.start_row, excerpt.end_row)
	cursor_excerpt := snapshot.text.get()[excerpt.offset_range.start..excerpt.offset_range.end]
	syntax_ranges := services.compute_syntax_ranges(snapshot, input.position, excerpt.offset_range)
	editable := services.compute_legacy_editable_range(&cursor_excerpt, excerpt.cursor_offset, &syntax_ranges)
	editable_offset_range := ByteRange{start: excerpt.offset_range.start + editable.start, end: excerpt.offset_range.start + editable.end}
	inputs := PromptInput{
		events: input.events.clone()
		related_files: related_files
		cursor_path: arc.new(full_path)
		cursor_excerpt: arc.new(cursor_excerpt)
		cursor_offset_in_excerpt: input.position - excerpt.offset_range.start
		excerpt_start_row: excerpt.start_row
		editable_350: editable
		syntax_ranges: syntax_ranges
	}
	prompt := build_prompt(&inputs, mut services)!
	if input.debug { services.debug_event(DebugEvent{kind: .started, buffer: input.buffer.downgrade(), text: prompt.clone(), position: input.position}) }
	body := '{"model":"mercury-coder","messages":[{"role":"user","content":${json2.encode(prompt)}}],"stream":false,"stop":[],"tools":[]}'
	response := task.http.get().client.send(HttpRequest{
		url: mercury_api_url
		headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer ${task.api_token}', 'Connection': 'keep-alive'}
		body: body
	}) or { return error('Failed to send request: ${err.msg()}') }
	if response.status < 200 || response.status >= 300 {
		if response.status == 402 { return MercuryPaymentRequiredError{message: mercury_payment_required_message(&response.body)} }
		return error('Request failed with status: ${response.status}\nBody: ${utf8_lossy(&response.body)}')
	}
	response_body := response.body.bytestr()
	parsed := json2.decode[CompletionResponse](response_body, strict: true) or { return error('Failed to parse response: ${err.msg()}') }
	id := parsed.id.clone()
	output := services.text_from_response(parsed) or { '' }
	if input.debug { services.debug_event(DebugEvent{kind: .finished, buffer: input.buffer.downgrade(), text: output.clone(), position: input.position}) }
	response_text := output.trim_string_left('```\n').trim_string_right('\n```')
	mut edits := []Edit{}
	if response_text != 'None' {
		if editable_offset_range.start < 0 || editable_offset_range.end > snapshot.text.get().len || editable_offset_range.end < editable_offset_range.start { return error('Invalid editable range') }
		old_text := snapshot.text.get()[editable_offset_range.start..editable_offset_range.end]
		edits = services.compute_edits(old_text, &response_text, editable_offset_range.start, snapshot)
	}
	anchored_range := services.anchor_range_inside(snapshot, editable_offset_range)
	path_copy := if path := snapshot.file_path { ?string(path.clone()) } else { ?string(none) }
	return PredictionResult{
		id: id
		buffer: input.buffer.clone()
		old_snapshot: Snapshot{text: snapshot.text.clone(), file_path: path_copy, version: snapshot.version}
		edits: edits
		inputs: inputs
		editable_range: anchored_range
		trigger: input.trigger.clone()
		elapsed_ns: services.now_ns() - task.request_start
	}
}

pub fn push_delimited(prompt &string, start &string, end &string, body &string) string {
	return '${*prompt}${*start}${*body}\n${*end}'
}

pub fn build_prompt(input &PromptInput, mut services Services) !string {
	mut prompt := ''
	mut snippets := ''
	for file in input.related_files {
		for excerpt in file.excerpts {
			body := 'code_snippet_file_path: ${file.path}\n${excerpt.text}'
			start := '<|recently_viewed_code_snippet|>\n'
			end := '<|/recently_viewed_code_snippet|>\n'
			snippets = push_delimited(&snippets, &start, &end, &body)
		}
	}
	snippets_start := '<|recently_viewed_code_snippets|>\n'
	snippets_end := '<|/recently_viewed_code_snippets|>\n'
	prompt = push_delimited(&prompt, &snippets_start, &snippets_end, &snippets)
	excerpt := input.cursor_excerpt.get()
	range := input.editable_350
	cursor := input.cursor_offset_in_excerpt
	if range.start < 0 || cursor < range.start || range.end < cursor || range.end > excerpt.len { return error('Invalid editable prompt range') }
	mut current := 'current_file_path: ${*input.cursor_path.get()}\n${excerpt[..range.start]}'
	editable := '${excerpt[range.start..cursor]}<|cursor|>${excerpt[cursor..range.end]}'
	code_start := '<|code_to_edit|>\n'
	code_end := '<|/code_to_edit|>\n'
	current = push_delimited(&current, &code_start, &code_end, &editable)
	current += excerpt[range.end..]
	current_start := '<|current_file_content|>\n'
	current_end := '<|/current_file_content|>\n'
	prompt = push_delimited(&prompt, &current_start, &current_end, &current)
	mut history := ''
	for event in input.events { history += services.write_event(&event) }
	history_start := '<|edit_diff_history|>\n'
	history_end := '<|/edit_diff_history|>\n'
	prompt = push_delimited(&prompt, &history_start, &history_end, &history)
	return prompt
}

pub fn is_mercury_payment_required_error(failure IError) bool {
	if failure is MercuryPaymentRequiredError { return true }
	if failure is MercuryPredictionError { return failure.payment_required }
	return false
}

struct ErrorMessage { message string @[required] }
struct ErrorResponse { error ErrorMessage @[required] }

pub fn mercury_payment_required_message(body &[]u8) string {
	raw := body.bytestr()
	parsed := json2.decode[ErrorResponse](raw, strict: true) or { return utf8_lossy(body).trim_space() }
	return parsed.error.message.clone()
}

// Rust from_utf8_lossy groups the longest invalid prefix into one replacement.
fn utf8_lossy(bytes &[]u8) string {
	mut output := []u8{}
	mut index := 0
	for index < bytes.len {
		first := bytes[index]
		if first < 0x80 { output << first; index++; continue }
		width := if first >= 0xc2 && first <= 0xdf { 2 } else if first >= 0xe0 && first <= 0xef { 3 } else if first >= 0xf0 && first <= 0xf4 { 4 } else { 0 }
		if width > 0 && index + width <= bytes.len {
			candidate := bytes[index..index + width].bytestr()
			if utf8.validate_str(candidate) { output << bytes[index..index + width]; index += width; continue }
		}
		output << [u8(0xef), 0xbf, 0xbd]
		mut consumed := 1
		if width > 0 {
			for consumed < width && index + consumed < bytes.len {
				next := bytes[index + consumed]
				if next < 0x80 || next > 0xbf { break }
				if consumed == 1 && ((first == 0xe0 && next < 0xa0) || (first == 0xed && next >= 0xa0) || (first == 0xf0 && next < 0x90) || (first == 0xf4 && next >= 0x90)) { break }
				consumed++
			}
		}
		index += consumed
	}
	return output.bytestr()
}

pub fn edit_prediction_accepted(prediction_id string, http arc.Arc[SharedHttpClient], version &string, mut executor FeedbackExecutor) {
	send_feedback(prediction_id, .accept, http, version, mut executor)
}

pub fn edit_prediction_rejected(prediction_id string, was_shown bool, reason RejectReason, http arc.Arc[SharedHttpClient], version &string, mut executor FeedbackExecutor) {
	if !was_shown { return }
	action := match reason { .rejected { MercuryUserAction.reject } .discarded { MercuryUserAction.ignore } .other { return } }
	send_feedback(prediction_id, action, http, version, mut executor)
}

pub fn send_feedback(prediction_id string, action MercuryUserAction, http arc.Arc[SharedHttpClient], version &string, mut executor FeedbackExecutor) {
	executor.spawn(FeedbackTask{request: FeedbackRequest{request_id: prediction_id, user_action: action.str(), provider_version: version.clone()}, http: http})
}

pub fn (task FeedbackTask) run(mut executor FeedbackExecutor) ! {
	response := task.http.get().client.send(HttpRequest{url: feedback_api_url, headers: {'Content-Type': 'application/json'}, body: json2.encode(&task.request)})!
	if response.status < 200 || response.status >= 300 { return error('Feedback API returned status: ${response.status}') }
	log := 'Mercury feedback sent: request_id=${task.request.request_id}, action=${task.request.user_action}'
	executor.debug(&log)
}
