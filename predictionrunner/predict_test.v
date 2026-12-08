module predictionrunner
import sync.arc

fn test_existing_predictions_skip_without_provider_and_empty_errors_require_provider() {
	mut runner := Runner{services: arc.new(Services{})}
	mut example := Example{name: 'a', predictions: [Prediction{actual_output: 'existing'}]}
	run_prediction(mut example, &PredictArgs{}, mut runner) or { panic(err) }
	assert example.predictions.len == 1
	mut empty := Example{name: 'empty'}
	run_prediction(mut empty, &PredictArgs{}, mut runner) or {
		assert err.msg().contains('No existing predictions')
		return
	}
	assert false
}

fn test_teacher_preserves_invalid_output_and_batches_multiple_repetitions() {
	mut runner := Runner{services: arc.new(Services{
		init_client: fn (api string, batched bool) ! { assert api == 'anthropic'; assert batched }
		generate: fn (request GenerateRequest) !GenerationResult {
			assert request.max_tokens == 16384
			assert request.seed != none
			return GenerationResult{value: Generation{content: [Part{is_text: true, text: 'bad'}, Part{is_text: false, text: 'ignored'}, Part{is_text: true, text: 'edit'}]}}
		}
		parse: fn (_ &Example, output string, provider Provider) !ParseResult {
			assert output == 'bad\nedit'
			assert provider.jumps()
			return error('invalid edit span')
		}
	})}
	mut example := Example{name: 'a', prompt: Prompt{input: 'question', provider: Provider{kind: .teacher_jumps}}}
	predict_anthropic(mut example, .sonnet45, true, 2, true, mut runner) or { panic(err) }
	assert example.prompt != none
	assert example.predictions.len == 2
	assert example.predictions[1].error or { '' } == 'invalid edit span'
	assert example.predictions[1].actual_output == 'bad\nedit'
	assert example.predictions[1].actual_patch == none
}

fn test_openai_filters_nonassistant_choices_and_concatenates_text_parts() {
	mut runner := Runner{services: arc.new(Services{
		init_client: fn (_ string, _ bool) ! {}
		generate: fn (_ GenerateRequest) !GenerationResult {
			return GenerationResult{value: Generation{choices: [Choice{assistant: false, plain: 'ignored'}, Choice{assistant: true, parts: [Part{is_text: true, text: 'a'}, Part{is_text: false, text: 'image'}, Part{is_text: true, text: 'b'}]}, Choice{assistant: true, plain: 'c'}]}}
		}
		parse: fn (_ &Example, output string, provider Provider) !ParseResult {
			assert output == 'ab\nc'
			assert provider.kind == .teacher_non_batching
			return ParseResult{patch: '+line', cursor: 7}
		}
	})}
	mut example := Example{name: 'b', prompt: Prompt{input: 'q', provider: Provider{kind: .teacher}}}
	predict_openai(mut example, .gpt54, false, 1, false, mut runner) or { panic(err) }
	assert example.predictions[0].actual_cursor or { -1 } == 7
	assert example.predictions[0].actual_patch or { '' } == '+line'
}

fn test_baseten_request_prefill_and_parse_provider() {
	runner := Runner{services: arc.new(Services{
		format_name: fn (format Format) string { assert format.id == 2; return 'V0131GitMergeMarkersPrefix' }
		env: fn (key string) ?string { return if key == 'ZED_ZETA_MODEL' { 'model42' } else { 'secret' } }
		http: fn (request HttpRequest) !HttpResponse {
			assert request.url.contains('/environments/v0131gitmergemarkersprefix/')
			assert request.headers['Authorization'] == 'Api-Key secret'
			assert request.body.contains('2048')
			return HttpResponse{status: 200, body: '{"choices":[{"text":"completion"}]}' }
		}
		parse: fn (_ &Example, output string, provider Provider) !ParseResult {
			assert output == 'prefixcompletion'
			assert provider.kind == .zeta2
			return ParseResult{patch: 'patch'}
		}
	})}
	mut example := Example{name: 'c', prompt: Prompt{input: 'q', prefill: 'prefix'}}
	predict_baseten(mut example, Format{id: 2}, &runner) or { panic(err) }
	assert example.prompt != none
	assert example.predictions[0].provider.kind == .baseten
	assert example.predictions[0].actual_output == 'prefixcompletion'
}

fn test_batched_cache_miss_preserves_empty_predictions_and_nonbatch_count_is_zero() {
	mut runner := Runner{services: arc.new(Services{
		init_client: fn (_ string, _ bool) ! {}
		generate: fn (_ GenerateRequest) !GenerationResult { return GenerationResult{} }
	})}
	mut example := Example{name: 'd', prompt: Prompt{input: 'q'}}
	predict_teacher(mut example, .gpt55, true, 1, true, mut runner) or { panic(err) }
	assert example.predictions.len == 0
	assert pending_batch_count(Provider{kind: .teacher_non_batching}, mut runner) or { -1 } == 0
}
