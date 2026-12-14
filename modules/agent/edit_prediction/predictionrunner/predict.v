module predictionrunner

import json2
import sync.arc

// Translation of crates/edit_prediction_cli/src/predict.rs. The application
// retains one Runner so its authentication and client caches have OnceLock
// lifetime; external async/filesystem/HTTP operations use typed adapters.
pub enum ProviderKind { zeta1 zeta2 mercury teacher teacher_non_batching teacher_jumps teacher_jumps_non_batching baseten repair }
pub enum TeacherBackend { sonnet45 sonnet46 gpt52 gpt54 gpt55 }
pub struct Format {
pub:
	id int
}
pub struct Provider {
pub:
	kind ProviderKind
	backend TeacherBackend
	format Format
}
pub fn (provider Provider) teacher() bool { return provider.kind in [.teacher, .teacher_non_batching, .teacher_jumps, .teacher_jumps_non_batching] }
pub fn (provider Provider) batched() bool { return provider.kind in [.teacher, .teacher_jumps] }
pub fn (provider Provider) jumps() bool { return provider.kind in [.teacher_jumps, .teacher_jumps_non_batching] }
pub fn (backend TeacherBackend) model_name() string {
	return match backend { .sonnet45 { 'claude-sonnet-4-5' } .sonnet46 { 'claude-sonnet-4-6' } .gpt52 { 'gpt-5.2' } .gpt54 { 'gpt-5.4' } .gpt55 { 'gpt-5.5' } }
}
pub struct PredictArgs {
pub:
	provider ?Provider
	repetitions int = 1
	cache_only bool
}
pub struct Prompt implements IClone {
pub:
	input string
	provider Provider
	prefill ?string
}
pub struct Prediction implements IClone {
pub mut:
	actual_patch ?string
	actual_output string
	actual_cursor ?int
	error ?string
	provider Provider
	cumulative_logprob ?f64
	avg_logprob ?f64
}
pub struct Example implements IClone {
pub:
	name string
pub mut:
	prompt ?Prompt
	predictions []Prediction
	state_ready bool
}
pub struct GenerateRequest {
pub:
	api string
	model string
	max_tokens int = 16384
	input string
	seed ?int
	cache_only bool
	batched bool
}
pub struct Part {
pub:
	is_text bool
	text string
}
pub struct Choice {
pub:
	assistant bool
	plain ?string
	parts []Part
}
pub struct GenerationResult {
pub:
	value ?Generation
}
pub struct Generation {
pub:
	content []Part
	choices []Choice
}
pub struct ParseResult {
pub:
	patch string
	cursor ?int
}
pub enum DebugKind { started finished other }
pub struct DebugEvent {
pub:
	kind DebugKind
	prompt ?string
	output ?string
}
pub struct StoreResult {
pub:
	patch ?string
	events []DebugEvent
}
pub struct RawConfig {
pub:
	model_id ?string
	environment ?string
	format Format
}
pub struct HttpRequest {
pub:
	url string
	method string = 'POST'
	headers map[string]string
	body string
}
pub struct HttpResponse {
pub:
	status int
	body string
}
pub struct CompletionChoice {
pub:
	text string
}
pub struct CompletionResponse {
pub:
	choices []CompletionChoice
}
pub struct CompletionRequest {
pub:
	model string
	prompt string
	max_tokens int = 2048
	temperature f64
	stop []string
	environment ?string
}

pub struct Services {
pub:
	format_name fn (Format) string = fn (_ Format) string { panic('ZetaFormat display adapter unavailable') }
	load_project fn (mut Example) ! = fn (mut _ Example) ! { return error('project loader adapter unavailable') }
	retrieve_lsp fn (mut Example) ! = fn (mut _ Example) ! { return error('LSP retrieval adapter unavailable') }
	format_prompt fn (mut Example, Provider) ! = fn (mut _ Example, _ Provider) ! { return error('prompt formatter adapter unavailable') }
	authenticate fn () ! = fn () ! { return error('authentication adapter unavailable') }
	configure_store fn (Provider, ?RawConfig) ! = fn (_ Provider, _ ?RawConfig) ! { return error('prediction store adapter unavailable') }
	request_prediction fn (&Example, Provider, int) !StoreResult = fn (_ &Example, _ Provider, _ int) !StoreResult { return error('prediction store adapter unavailable') }
	remove_project fn (&Example) = fn (_ &Example) {}
	init_client fn (string, bool) ! = fn (_ string, _ bool) ! { return error('LLM client adapter unavailable') }
	generate fn (GenerateRequest) !GenerationResult = fn (_ GenerateRequest) !GenerationResult { return error('LLM generation adapter unavailable') }
	parse fn (&Example, string, Provider) !ParseResult = fn (_ &Example, _ string, _ Provider) !ParseResult { return error('prediction parser adapter unavailable') }
	http fn (HttpRequest) !HttpResponse = fn (_ HttpRequest) !HttpResponse { return error('HTTP adapter unavailable') }
	env fn (string) ?string = fn (_ string) ?string { return none }
	prepare_run fn (string) ! = fn (_ string) ! { return error('run-directory/symlink adapter unavailable') }
	write fn (string, string) ! = fn (_ string, _ string) ! { return error('artifact writer adapter unavailable') }
	sync_batches fn (string) ! = fn (_ string) ! { return error('batch synchronization adapter unavailable') }
	pending_count fn (string) !int = fn (_ string) !int { return error('batch cache adapter unavailable') }
	wait_seconds fn (int) = fn (_ int) {}
	report fn (string, bool) = fn (_ string, _ bool) {}
}
pub struct Runner {
pub:
	services arc.Arc[Services]
	run_directory string = 'run'
mut:
	authenticated bool
	anthropic_initialized bool
	openai_initialized bool
	anthropic_batched bool
	openai_batched bool
}

fn (mut runner Runner) client(api string, batched bool) !bool {
	initialized := if api == 'anthropic' { runner.anthropic_initialized } else { runner.openai_initialized }
	if !initialized {
		runner.services.get().init_client(api.clone(), batched)!
		if api == 'anthropic' { runner.anthropic_initialized = true; runner.anthropic_batched = batched }
		else { runner.openai_initialized = true; runner.openai_batched = batched }
	}
	return if api == 'anthropic' { runner.anthropic_batched } else { runner.openai_batched }
}

fn (runner &Runner) progress(index int, count int) {
	runner.services.get().report(if count > 1 { 'running prediction ${index + 1}/${count}' } else { 'running prediction' }, false)
}

pub fn run_prediction(mut example Example, args &PredictArgs, mut runner Runner) ! {
	if example.predictions.len > 0 {
		first := &example.predictions[0]
		if first.actual_patch != none || first.actual_output != '' {
			if provider := args.provider {
				if first.provider == provider { return }
				example.predictions.clear()
			} else { return }
		}
	}
	provider := args.provider or { return error('No existing predictions found. Use --provider to specify which model to use for prediction.') }
	services := runner.services.get()
	if provider.teacher() {
		services.retrieve_lsp(mut example)!
		services.format_prompt(mut example, provider)!
		predict_teacher(mut example, provider.backend, provider.batched(), args.repetitions, args.cache_only, mut runner)!
		return
	}
	if provider.kind == .baseten {
		services.format_prompt(mut example, Provider{kind: .zeta2, format: provider.format})!
		predict_baseten(mut example, provider.format, &runner)!
		return
	}
	services.load_project(mut example)!
	services.retrieve_lsp(mut example)!
	if provider.kind in [.zeta1, .zeta2] && !runner.authenticated {
		services.report('authenticating', false)
		services.authenticate() or { services.report('Authentication failed: ${err}', true) }
		runner.authenticated = true
	}
	if provider.kind !in [.zeta1, .zeta2, .mercury] { return error('unsupported prediction provider') }
	mut config := ?RawConfig(none)
	if provider.kind == .zeta2 && provider.format != Format{} {
		config = RawConfig{model_id: services.env('ZED_ZETA_MODEL'), environment: services.env('ZED_ZETA_ENVIRONMENT'), format: provider.format}
	}
	services.configure_store(provider, config)!
	services.report('configuring model', false)
	if !example.state_ready { return error('state must be set') }
	mut updated := example.clone()
	for index in 0 .. args.repetitions {
		runner.progress(index, args.repetitions)
		base := '${runner.run_directory}/${example.name}'
		directory := if args.repetitions > 1 { '${base}/${index:03}' } else { base.clone() }
		services.prepare_run(directory.clone())!
		updated.predictions << Prediction{provider: provider}
		services.report('requesting prediction', false)
		prediction := services.request_prediction(example, provider, index)!
		for event in prediction.events {
			assert updated.predictions.len == index + 1
			match event.kind {
				.started {
					if prompt := event.prompt {
						services.write('${directory}/prediction_prompt.md', prompt.clone())!
						if provider.kind == .zeta2 && updated.prompt == none { updated.prompt = Prompt{input: prompt.clone(), provider: provider} }
					}
				}
				.finished {
					if output := event.output {
						services.write('${directory}/prediction_response.md', output.clone())!
						updated.predictions[updated.predictions.len - 1].actual_output = output.clone()
					}
				}
				.other {}
			}
		}
		updated.predictions[updated.predictions.len - 1].actual_patch = prediction.patch
		if index == args.repetitions - 1 {
			has_prediction := if patch := updated.predictions[index].actual_patch { patch.len > 0 } else { false }
			services.report(if has_prediction { 'predicted' } else { 'no prediction' }, !has_prediction)
		}
	}
	services.remove_project(example)
	example = updated
}

pub fn predict_teacher(mut example Example, backend TeacherBackend, batched bool, repetition_count int, cache_only bool, mut runner Runner) ! {
	if backend in [.sonnet45, .sonnet46] { predict_anthropic(mut example, backend, batched, repetition_count, cache_only, mut runner)! }
	else { predict_openai(mut example, backend, batched, repetition_count, cache_only, mut runner)! }
}

fn run_teacher_api(mut example Example, api string, backend TeacherBackend, batched bool, count int, cache_only bool, mut runner Runner) ! {
	client_batch := runner.client(api.clone(), batched)!
	prompt := example.prompt_snapshot() or { return error('Prompt is required') }
	for index in 0 .. count {
		runner.progress(index, count)
		seed := if count > 1 { ?int(index) } else { ?int(none) }
		response_opt := runner.services.get().generate(GenerateRequest{api: api.clone(), model: backend.model_name(), input: prompt.input.clone(), seed: seed, cache_only: cache_only, batched: client_batch})!
		response := response_opt.value or { continue }
		mut pieces := []string{}
		if api == 'anthropic' {
			for part in response.content { if part.is_text { pieces << part.text.clone() } }
		} else {
			for choice in response.choices {
				if !choice.assistant { continue }
				if plain := choice.plain { pieces << plain.clone() }
				else {
					mut parts := []string{}
					for part in choice.parts { if part.is_text { parts << part.text.clone() } }
					pieces << parts.join('')
				}
			}
		}
		output := pieces.join('\n')
		parser_provider := if batched { prompt.provider } else { Provider{kind: if prompt.provider.jumps() { .teacher_jumps_non_batching } else { .teacher_non_batching }, backend: backend} }
		prediction_provider := Provider{kind: if batched { if prompt.provider.kind == .teacher_jumps { ProviderKind.teacher_jumps } else { .teacher } } else { if prompt.provider.jumps() { ProviderKind.teacher_jumps_non_batching } else { .teacher_non_batching } }, backend: backend}
		mut prediction := Prediction{actual_output: output.clone(), provider: prediction_provider}
		// Invalid teacher edits are per-prediction failures; keep their raw
		// output so one paid-for response cannot abort the entire batch.
		if parsed := runner.services.get().parse(example, output, parser_provider) {
			prediction.actual_patch = parsed.patch
			prediction.actual_cursor = parsed.cursor
		} else { prediction.error = err.msg() }
		example.predictions << prediction
	}
}

pub fn predict_anthropic(mut example Example, backend TeacherBackend, batched bool, repetition_count int, cache_only bool, mut runner Runner) ! {
	run_teacher_api(mut example, 'anthropic', backend, batched, repetition_count, cache_only, mut runner)!
}
pub fn predict_openai(mut example Example, backend TeacherBackend, batched bool, repetition_count int, cache_only bool, mut runner Runner) ! {
	run_teacher_api(mut example, 'openai', backend, batched, repetition_count, cache_only, mut runner)!
}

pub fn predict_baseten(mut example Example, format Format, runner &Runner) ! {
	services := runner.services.get()
	model := services.env('ZED_ZETA_MODEL') or { return error('ZED_ZETA_MODEL environment variable required') }
	key := services.env('BASETEN_API_KEY') or { return error('BASETEN_API_KEY environment variable not set') }
	prompt := example.prompt_snapshot() or { return error('Prompt is required') }
	services.report('running prediction via baseten', false)
	environment := services.format_name(format).to_lower()
	request := HttpRequest{url: 'https://model-${model}.api.baseten.co/environments/${environment}/sync/v1/completions',
		headers: {'Content-Type': 'application/json', 'Authorization': 'Api-Key ${key}'},
		body: json2.encode(CompletionRequest{model: model.clone(), prompt: prompt.input.clone()})}
	response := services.http(request)!
	if response.status < 200 || response.status >= 300 { return error('Baseten API returned ${response.status}: ${response.body}') }
	completion := json2.decode[CompletionResponse](response.body) or { return error('Failed to parse Baseten response: ${err}') }
	first := if completion.choices.len > 0 { completion.choices[0].text.clone() } else { '' }
	output := '${prompt.prefill or { '' }}${first}'
	parsed := services.parse(example, output.clone(), Provider{kind: .zeta2, format: format})!
	example.predictions << Prediction{actual_patch: parsed.patch, actual_cursor: parsed.cursor, actual_output: output, provider: Provider{kind: .baseten, format: format}}
}

fn batch_api(provider ?Provider) ?string {
	value := provider or { return none }
	if !value.batched() { return none }
	return if value.backend in [.sonnet45, .sonnet46] { 'anthropic' } else { 'openai' }
}
pub fn sync_batches(provider ?Provider, mut runner Runner) ! {
	if api := batch_api(provider) {
		runner.client(api.clone(), true)!
		runner.services.get().sync_batches(api.clone()) or { return error('Failed to sync ${if api == 'anthropic' { 'Anthropic' } else { 'OpenAI' }} batches: ${err}') }
	}
}
pub fn pending_batch_count(provider ?Provider, mut runner Runner) !int {
	if api := batch_api(provider) { runner.client(api.clone(), true)!; return runner.services.get().pending_count(api)! }
	return 0
}
pub fn wait_for_batches(provider ?Provider, mut runner Runner) ! {
	for {
		pending := pending_batch_count(provider, mut runner)!
		if pending == 0 { break }
		runner.services.get().report('Waiting for ${pending} pending batch request(s) to complete... (polling every 30s)', false)
		runner.services.get().wait_seconds(30)
		sync_batches(provider, mut runner)!
	}
}
pub fn reprocess_after_batch_wait(mut examples []Example, args &PredictArgs, mut runner Runner) !int {
	provider := args.provider or { return 0 }
	if !provider.batched() { return 0 }
	mut reprocessed := 0
	for mut example in examples {
		mut has_prediction := false
		for prediction in example.predictions { if prediction.actual_patch != none || prediction.actual_output.len > 0 { has_prediction = true; break } }
		if has_prediction || example.prompt == none { continue }
		predict_teacher(mut example, provider.backend, true, args.repetitions, false, mut runner)!
		reprocessed++
	}
	if reprocessed > 0 { runner.services.get().report('Reprocessed ${reprocessed} example(s) with batch results', false) }
	return reprocessed
}

// Observing an optional prompt on a mutable Example must borrow before cloning.
fn (example &Example) prompt_snapshot() ?Prompt {
	if prompt := example.prompt { return prompt.clone() }
	return none
}
