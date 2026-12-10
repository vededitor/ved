// vtest vflags: -ownership
module predictionfim

import sync.arc

struct TestHost {
	provider Provider = .ollama
	completion string = 'new<fim_suffix>ignored'
mut:
	prompt string
	stops []string
	api_loaded bool
	finished bool
	logs []string
}
fn (host &TestHost) settings() Settings { return Settings{provider: host.provider, ollama: ServerSettings{api_url: 'server', model: 'qwen', max_output_tokens: 20}} }
fn (_ &TestHost) http_client() arc.Arc[HttpClient] { return arc.new(HttpClient{id: 4}) }
fn (_ &TestHost) now_ns() i64 { return 10 }
fn (_ &TestHost) position_to_point(position Anchor, snapshot &BufferSnapshot) Point { return Point{column: position.offset} }
fn (_ &TestHost) point_to_offset(point Point, snapshot &BufferSnapshot) int { return point.column }
fn (_ &TestHost) compute_cursor_excerpt(snapshot &BufferSnapshot, offset int) CursorExcerpt { return CursorExcerpt{point_range: PointRange{end: Point{column: snapshot.text.len}}, offset_range: Range{end: snapshot.text.len}, cursor_offset_in_excerpt: offset} }
fn (_ &TestHost) text_for_range(snapshot &BufferSnapshot, range PointRange) string { return snapshot.text[range.start.column..range.end.column] }
fn (_ &TestHost) compute_syntax_ranges(snapshot &BufferSnapshot, offset int, excerpt &Range) []Range { return []Range{} }
fn (_ &TestHost) compute_editable_and_context_ranges(text &string, offset int, syntax &[]Range, tokens int, suffix int) (Range, Range) { assert tokens == 512 && suffix == 0; return Range{end: text.len}, Range{} }
fn (_ &TestHost) anchor_after(snapshot &BufferSnapshot, offset int) Anchor { return Anchor{offset: offset, after: true} }
fn (_ &TestHost) anchor_range_inside(snapshot &BufferSnapshot, range Range) AnchorRange { return AnchorRange{start: Anchor{offset: range.start}, end: Anchor{offset: range.end}} }
fn (mut host TestHost) load_api_key(provider Provider) ?string { host.api_loaded = true; return 'secret'.to_owned() }
fn (mut host TestHost) send_custom_server_request(provider Provider, settings &ServerSettings, prompt string, max_tokens u64, stops []string, api_key ?string, client &arc.Arc[HttpClient]) !Response {
	assert provider == .ollama && settings.model == 'qwen' && max_tokens == 20
	assert client.get().id == 4
	assert api_key or { '' } == 'secret'
	host.prompt = prompt
	host.stops = stops
	return Response{text: host.completion.clone(), request_id: 'request-1'.to_owned()}
}
fn (mut host TestHost) debug(message &string) { host.logs << message.clone() }
fn (mut host TestHost) finish_prediction(result PredictionResult) !PredictionResult { host.finished = true; return result }

fn model_input() ModelInput { return ModelInput{buffer: arc.new(Buffer{id: 12}), snapshot: BufferSnapshot{text: 'beforeafter'.to_owned()}, position: Anchor{offset: 6}, events: [Event{description: 'edit'}], trigger: Trigger{name: 'typing'}} }

fn test_prompt_formats_model_inference_and_stop_limits() {
	pairs := {'codellama:7b': PromptFormat.code_llama, 'qwen2.5-coder:3b': .qwen, 'glm-4:9b': .glm, 'my-SWEEP-NEXT-EDIT-v1': .sweep, 'zeta2.1': .zeta2_1}
	for name, format in pairs { assert infer_prompt_format(&name) or { panic('not inferred') } == format }
	unknown := 'QWEN'.to_owned()
	assert infer_prompt_format(&unknown) == none
	prefix := 'a'.to_owned()
	suffix := 'b'.to_owned()
	assert format_fim_prompt(.code_llama, &prefix, &suffix) == '<PRE> a <SUF>b <MID>'
	assert format_fim_prompt(.codestral, &prefix, &suffix) == '[SUFFIX]b[PREFIX]a'
	assert format_fim_prompt(.deepseek_coder, &prefix, &suffix) == '<｜fim▁begin｜>a<｜fim▁hole｜>b<｜fim▁end｜>'
	for format in [PromptFormat.code_llama, .star_coder, .deepseek_coder, .qwen, .code_gemma, .codestral, .glm] { assert fim_stop_tokens(format).len in 1 .. 5 }
	response := 'prefix<SUF>later<|endoftext|>trailer'.to_owned()
	assert clean_fim_completion(&response) == 'prefix'
	assert response.contains('trailer')
}

fn test_prediction_pipeline_moves_input_and_preserves_prompt_metadata() {
	mut host := TestHost{}
	task := request_prediction(model_input(), .qwen, mut host)
	assert host.api_loaded
	result := task.run(mut host) or { panic(err) }
	assert host.finished && host.logs.len == 1
	assert host.prompt == '<|fim_prefix|>before<|fim_suffix|>after<|fim_middle|>'
	assert host.stops.len == 4
	assert result.request_id == 'request-1'
	assert result.edits.len == 1 && result.edits[0].range.start.offset == 6
	assert result.edits[0].range.start.after
	assert *result.edits[0].text.get() == 'new'
	assert *result.inputs.cursor_path.get() == 'untitled'
	assert result.inputs.cursor_offset_in_excerpt == 6
	assert result.inputs.events[0].description == 'edit'
	assert result.inputs.related_files != none
	assert !result.inputs.can_collect_data && !result.inputs.in_open_source_repo
	assert result.buffer.get().id == 12 && result.trigger.name == 'typing'
}

fn test_empty_completions_and_unsupported_provider() {
	mut empty_host := TestHost{completion: '<|fim_pad|>garbage'}
	empty_task := request_prediction(model_input(), .star_coder, mut empty_host)
	result := empty_task.run(mut empty_host) or { panic(err) }
	assert result.edits.len == 0
	mut bad_host := TestHost{provider: .unsupported}
	bad_task := request_prediction(model_input(), .qwen, mut bad_host)
	assert !bad_host.api_loaded
	bad_task.run(mut bad_host) or { assert err.msg() == 'Unsupported edit prediction provider for FIM'; return }
	assert false
}
