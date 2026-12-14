// vtest vflags: -ownership
module mercuryprediction

import sync.arc

struct Provider { key ?string }
fn (provider &Provider) load_cached(entity arc.Arc[ApiKeyState], url &string, environment &string) ! {
	assert *url == mercury_credentials_url
	assert *environment == 'MERCURY_AI_TOKEN'
	if key := provider.key { set_api_key(&entity, &key) }
}

struct Client {
	status int = 200
	body string = '{"id":"request-1","choices":[{"message":{"content":"updated"}}]}'
	calls arc.Atomic[int]
}
fn (client &Client) send(request HttpRequest) !HttpResponse {
	client.calls.add(1)
	assert request.method == 'POST'
	if request.url == mercury_api_url {
		assert request.headers['Authorization'] == 'Bearer token'
		assert request.body.contains('mercury-coder')
		assert request.body.contains('<|cursor|>')
	} else {
		assert request.url == feedback_api_url
		assert request.body.contains('"provider_name":"zed"')
	}
	return HttpResponse{status: client.status, body: client.body.bytes()}
}

struct Service {
mut:
	clock u64
	notifications int
	edits int
	debug_events []DebugEvent
}
fn (mut service Service) now_ns() u64 { service.clock += 100; return service.clock }
fn (mut service Service) compute_cursor_excerpt(snapshot &Snapshot, position int) !CursorExcerpt {
	return CursorExcerpt{start_row: 0, end_row: 0, offset_range: ByteRange{end: snapshot.text.get().len}, cursor_offset: position}
}
fn (mut service Service) filter_redundant_excerpts(files []RelatedFile, path &string, start u32, end u32) []RelatedFile { return files }
fn (mut service Service) compute_syntax_ranges(snapshot &Snapshot, position int, excerpt ByteRange) []ByteRange { return [excerpt] }
fn (mut service Service) compute_legacy_editable_range(excerpt &string, cursor int, syntax &[]ByteRange) ByteRange { return ByteRange{end: excerpt.len} }
fn (mut service Service) write_event(event &Event) string { return event.serialized.clone() }
fn (mut service Service) text_from_response(response CompletionResponse) ?string {
	if response.choices.len == 0 { return none }
	if text := response.choices[0].message.content { return text.clone() }
	return none
}
fn (mut service Service) compute_edits(old string, new_text &string, start int, snapshot &Snapshot) []Edit {
	service.edits++
	return [Edit{range: ByteRange{start: start, end: start + old.len}, text: new_text.clone()}]
}
fn (mut service Service) anchor_range_inside(snapshot &Snapshot, range ByteRange) ByteRange { return range }
fn (mut service Service) debug_event(event DebugEvent) { service.debug_events << event }
fn (mut service Service) notify() { service.notifications++ }

fn model_input() ModelInput {
	return ModelInput{buffer: arc.new(Buffer{id: 7}), snapshot: Snapshot{text: arc.new('old'.to_owned()), file_path: 'main.v', version: 2}, position: 1, debug: true, trigger: 'typing'}
}

fn client(status int, body string, calls &arc.Atomic[int]) arc.Arc[SharedHttpClient] {
	return arc.new(SharedHttpClient{client: Client{status: status, body: body, calls: calls.clone()}})
}

fn test_shared_global_credentials_and_missing_key() {
	mut app := App{}
	first := mercury_api_token(mut app)
	second := mercury_api_token(mut app)
	assert arc.ptr_eq(&first, &second)
	token := 'token'
	set_api_key(&first, &token)
	assert (api_key(&second) or { '' }) == 'token'
	clear_api_key(&first)
	mercury := new_mercury(mut app)
	mut service := Service{}
	provider := CredentialsProvider(Provider{})
	calls := arc.new_atomic(0)
	assert mercury.request_prediction(model_input(), &provider, client(200, '{}', &calls), mut service) == none
	assert calls.load() == 0 && service.notifications == 0
}

fn test_prompt_delimiters_paths_events_and_cursor_bytes() {
	mut service := Service{}
	input := PromptInput{cursor_path: arc.new('src/main.v'.to_owned()), cursor_excerpt: arc.new('abcdef'.to_owned()), cursor_offset_in_excerpt: 3, editable_350: ByteRange{start: 1, end: 5}, related_files: [RelatedFile{path: 'other.v', excerpts: [RelatedExcerpt{text: 'code'}]}], events: [Event{serialized: 'diff'}]}
	prompt := build_prompt(&input, mut service) or { panic(err) }
	assert prompt == '<|recently_viewed_code_snippets|>\n<|recently_viewed_code_snippet|>\ncode_snippet_file_path: other.v\ncode\n<|/recently_viewed_code_snippet|>\n\n<|/recently_viewed_code_snippets|>\n<|current_file_content|>\ncurrent_file_path: src/main.v\na<|code_to_edit|>\nbc<|cursor|>de\n<|/code_to_edit|>\nf\n<|/current_file_content|>\n<|edit_diff_history|>\ndiff\n<|/edit_diff_history|>\n'
}

fn test_prediction_success_retains_buffer_and_emits_debug() {
	mut app := App{}
	mercury := new_mercury(mut app)
	provider := CredentialsProvider(Provider{key: 'token'})
	mut service := Service{}
	calls := arc.new_atomic(0)
	task := mercury.request_prediction(model_input(), &provider, client(200, '{"id":"p","choices":[{"message":{"content":"```\\nnew\\n```"}}]}', &calls), mut service) or { panic('missing task') }
	result := task.run(mut service) or { panic(err) }
	assert result.id == 'p' && result.edits[0].text == 'new'
	assert result.old_snapshot.version == 2 && result.buffer.get().id == 7
	assert result.elapsed_ns == 100
	assert service.notifications == 1 && service.debug_events.len == 2
	assert !mercury.has_payment_required_error()
	assert service.debug_events[0].buffer.upgrade() != none
}

fn test_none_output_and_payment_error_state() {
	mut app := App{}
	mercury := new_mercury(mut app)
	provider := CredentialsProvider(Provider{key: 'token'})
	mut service := Service{}
	calls := arc.new_atomic(0)
	failed := mercury.request_prediction(model_input(), &provider, client(402, '{"error":{"message":"buy credits"}}', &calls), mut service) or { panic('task') }
	failed.run(mut service) or { assert is_mercury_payment_required_error(err); assert err.msg().contains('buy credits') }
	assert mercury.has_payment_required_error()
	clear := mercury.request_prediction(model_input(), &provider, client(200, '{"id":"none","choices":[{"message":{"content":"None"}}]}', &calls), mut service) or { panic('task') }
	result := clear.run(mut service) or { panic(err) }
	assert result.edits.len == 0 && service.edits == 0
	assert !mercury.has_payment_required_error() && service.notifications == 2
}

fn test_payment_body_fallback_and_nonpayment_failure() {
	raw := [u8(32), 0xff, 0xe2, 0x82, 32]
	assert mercury_payment_required_message(&raw) == '��'
	mut app := App{}
	mercury := new_mercury(mut app)
	mercury.set_payment_required_error(true)
	provider := CredentialsProvider(Provider{key: 'token'})
	mut service := Service{}
	calls := arc.new_atomic(0)
	task := mercury.request_prediction(model_input(), &provider, client(500, 'failed', &calls), mut service) or { panic('task') }
	task.run(mut service) or { assert !is_mercury_payment_required_error(err); assert err.msg().contains('500') }
	assert !mercury.has_payment_required_error()
}

struct Executor {
mut:
	tasks []FeedbackTask
	logs []string
}
fn (mut executor Executor) spawn(task FeedbackTask) { executor.tasks << task }
fn (mut executor Executor) debug(message &string) { executor.logs << message.clone() }

fn test_feedback_visibility_reason_and_retained_client() {
	mut executor := Executor{}
	calls := arc.new_atomic(0)
	http := client(200, '{}', &calls)
	version := '1.0'
	edit_prediction_rejected('a', false, .rejected, http.clone(), &version, mut executor)
	edit_prediction_rejected('b', true, .other, http.clone(), &version, mut executor)
	assert executor.tasks.len == 0
	edit_prediction_accepted('c', http.clone(), &version, mut executor)
	edit_prediction_rejected('d', true, .rejected, http.clone(), &version, mut executor)
	edit_prediction_rejected('e', true, .discarded, http.clone(), &version, mut executor)
	assert executor.tasks.len == 3
	assert executor.tasks[2].request.user_action == 'ignore'
	for executor.tasks.len > 0 { task := executor.tasks.pop(); task.run(mut executor) or { panic(err) } }
	assert calls.load() == 3 && executor.logs.len == 3
}
