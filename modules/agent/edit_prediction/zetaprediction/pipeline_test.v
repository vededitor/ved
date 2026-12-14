module zetaprediction

import sync.arc
import os

struct PipelineRelease implements Drop {}

fn (mut _ PipelineRelease) release(id u64) {
	os.setenv('ZETA_TEST_RELEASES', os.getenv('ZETA_TEST_RELEASES') + '${id},', true)
}

fn (mut _ PipelineRelease) drop() {}

fn pipeline_native(id u64) arc.Arc[NativeHandle] { return native_handle(id, PipelineRelease{}) }

struct PipelineSetup {
mut:
	configuration Settings
	key_calls     []Provider
}

fn (mut h PipelineSetup) settings() Settings {
	return Settings{ provider: h.configuration.provider, ollama: clone_optional(h.configuration.ollama), open_ai_compatible_api: clone_optional(h.configuration.open_ai_compatible_api) }
}

fn (mut _ PipelineSetup) http_client() arc.Arc[NativeHandle] { return pipeline_native(90) }

fn (mut _ PipelineSetup) now_nanos() u64 { return 100 }

fn (mut h PipelineSetup) load_api_key(provider Provider) ?arc.Arc[NativeHandle] {
	h.key_calls << provider
	return pipeline_native(91)
}

fn (mut _ PipelineSetup) buffer_path_with_id_fallback(snapshot &Snapshot) arc.Arc[string] {
	return arc.new(clone_optional(snapshot.file_path) or { 'buffer-${snapshot.buffer_id}' })
}

fn (mut _ PipelineSetup) organization_id() ?string { return 'organization'.to_owned() }

fn (mut _ PipelineSetup) app_version() string { return '1.2.3'.to_owned() }

struct PipelineRuntime {
mut:
	jobs                 []PredictionJob
	settled_jobs         []SettledJob
	accept_jobs          []AcceptJob
	settled_data         []SettledData
	debug                []DebugEvent
	traces               []string
	routes               []string
	formatted_formats    []string
	parsed_outputs       []string
	custom_prompts       []string
	custom_stop          [][]string
	custom_max           []u64
	custom_models        []string
	raw_requests         []RawCompletionRequest
	response_text        string    = 'replacement'
	parsed_text          string    = 'parsed'
	raw_choices          []string  = ['first', 'last']
	response_range       ByteRange = ByteRange{ end: 3 }
	response_cursor      ?int
	failure              ?FailureKind
	format_missing       bool
	clean_missing        bool
	parse_error          bool
	debug_error          bool
	patch_mode           int
	patch_calls          int
	editable_calls       int
	request_repo         ?string
	request_experiment   ?string
	request_trigger      string
	request_mode         string
	request_organization ?string
	request_version      string
	diff_old             string
	diff_new             string
	usage                []string
	backoffs             int
	updates              int
	notifications        []UpdateRequiredError
	patch_errors         []string
	accept_error         bool
	serialize_error      bool
	url_error            bool
	accept_logs          []string
	accept_ids           []string
	accept_millis        []Milliseconds
	accept_urls          []string
	accept_bodies        []string
}

fn (mut h PipelineRuntime) spawn_prediction(job PredictionJob) PredictionTask {
	h.jobs << job
	return PredictionTask{ native: pipeline_native(92) }
}

fn (mut h PipelineRuntime) spawn_settled(job SettledJob) { h.settled_jobs << job }

fn (mut h PipelineRuntime) spawn_accept(job AcceptJob) { h.accept_jobs << job }

fn (mut _ PipelineRuntime) now_nanos() u64 { return 175 }

fn (mut _ PipelineRuntime) diagnostics_in_range(_ &Snapshot, _ PointRange, _ bool) []DiagnosticEntry {
	return []DiagnosticEntry{}
}

fn (mut _ PipelineRuntime) expand_context(snapshot &Snapshot, _ PointRange, _ int) PointRange {
	return PointRange{ end: snapshot.max_point() }
}

fn (mut _ PipelineRuntime) clamp_text(text &string, _ int) string { return text.clone() }

fn (mut _ PipelineRuntime) compute_cursor_excerpt(snapshot &Snapshot, cursor int) CursorExcerpt {
	return CursorExcerpt{ points: PointRange{ end: snapshot.max_point() }, offsets: ByteRange{ end: snapshot.len() }, cursor_offset: cursor }
}

fn (mut _ PipelineRuntime) compute_syntax_ranges(_ &Snapshot, _ int, range ByteRange) SyntaxRanges {
	return SyntaxRanges{ encoded: '${range.start}:${range.end}' }
}

fn (mut _ PipelineRuntime) compute_legacy_excerpt_ranges(text &string, _ int, _ &SyntaxRanges) ExcerptRanges {
	return ExcerptRanges{ editable_350: ByteRange{ end: text.len }, editable_350_context_150: ByteRange{ end: text.len } }
}

fn (mut h PipelineRuntime) text_diff(old_text &string, new_text &string) []RawEdit {
	h.diff_old = old_text.clone()
	h.diff_new = new_text.clone()
	return [RawEdit{ range: ByteRange{ end: old_text.len }, text: new_text.clone() }]
}

fn (mut _ PipelineRuntime) default_zeta_version() ZetaVersion { return .zeta2 }

fn (mut _ PipelineRuntime) default_zeta_format() ZetaFormat { return ZetaFormat{ name: 'Default' } }

fn (mut _ PipelineRuntime) format_display(format &ZetaFormat) string { return format.name.clone() }

fn (mut h PipelineRuntime) await_editable_context(_ &arc.Arc[NativeHandle]) !EditableContext {
	h.editable_calls++
	return EditableContext{ encoded: 'editable' }
}

fn (mut h PipelineRuntime) format_zeta_prompt(_ &Zeta2PromptInput, format &ZetaFormat) ?string {
	h.formatted_formats << format.name.clone()
	if h.format_missing { return none }
	return 'formatted'.to_owned()
}

fn (mut _ PipelineRuntime) get_prefill(_ &Zeta2PromptInput, _ &ZetaFormat) string {
	return 'prefill'.to_owned()
}

fn (mut _ PipelineRuntime) stop_tokens_for_format(_ &ZetaFormat) []string { return ['stop'] }

fn (mut _ PipelineRuntime) format_zeta1(_ &Zeta2PromptInput, _ ByteRange, _ ByteRange) string {
	return 'zeta1-formatted'.to_owned()
}

fn (mut _ PipelineRuntime) editable_region_end_marker() string { return 'END'.to_owned() }

fn (mut h PipelineRuntime) clean_zeta1_model_output(output &string) ?string {
	if h.clean_missing { return none }
	return output.clone()
}

fn (mut h PipelineRuntime) parse_zeta2_model_output(output &string, _ &ZetaFormat, _ &Zeta2PromptInput) !ParsedOutput {
	if h.parse_error { return error('parse failure') }
	h.parsed_outputs << output.clone()
	return ParsedOutput{ new_editable_region: h.parsed_text.clone(), range_in_excerpt: h.response_range.copy(), cursor_offset_in_new_editable_region: if cursor := h.response_cursor {
		?int(cursor)
	} else {
		?int(none)
	} }
}

fn (mut _ PipelineRuntime) excerpt_ranges_for_format(_ &ZetaFormat, ranges &ExcerptRanges) (ByteRange, ByteRange) {
	return ranges.editable_350.copy(), ranges.editable_350_context_150.copy()
}

fn (mut h PipelineRuntime) check_failure() ! {
	if kind := h.failure {
		return ApiFailure{ kind: kind, message: 'request failed', error_code: 42 }
	}
}

fn (mut h PipelineRuntime) record_auth(auth Auth) {
	assert auth.client.get().id == 2 && auth.llm_token.get().id == 3
	h.request_organization = clone_optional(auth.organization_id)
	h.request_version = auth.app_version.clone()
	drop_owned(auth)
}

fn (mut h PipelineRuntime) send_custom_server_request(request CustomRequest) !CustomResponse {
	h.routes << 'custom'
	h.custom_prompts << request.prompt.clone()
	h.custom_stop << request.stop_tokens.clone()
	h.custom_max << request.max_tokens
	h.custom_models << request.settings.model.clone()
	assert request.http_client.get().id == 90
	drop_owned(request)
	h.check_failure()!
	return CustomResponse{ text: h.response_text.clone(), request_id: 'custom-id' }
}

fn (mut h PipelineRuntime) send_raw_llm_request(request RawCompletionRequest, auth Auth) !RawResponse {
	h.routes << 'raw'
	h.raw_requests << request
	h.record_auth(auth)
	h.check_failure()!
	return RawResponse{ id: 'raw-id', choices: h.raw_choices.clone(), usage: Usage{ encoded: 'raw-usage' } }
}

fn (mut h PipelineRuntime) send_v3_request(prompt &Zeta2PromptInput, experiment ?string, auth Auth, trigger &string, mode &string) !V3Response {
	h.routes << 'v3'
	h.request_repo = clone_optional(prompt.repo_url)
	h.request_experiment = experiment
	h.request_trigger = trigger.clone()
	h.request_mode = mode.clone()
	h.record_auth(auth)
	h.check_failure()!
	return V3Response{ request_id: 'v3-id', output: h.response_text.clone(), editable_range: h.response_range.copy(), cursor_offset: if cursor := h.response_cursor {
		?int(cursor)
	} else {
		?int(none)
	}, model_version: 'model-v3', usage: Usage{ encoded: 'v3-usage' } }
}

fn (mut h PipelineRuntime) send_v4_request(prompt &Zeta3PromptInput, experiment ?string, auth Auth, trigger &string, mode &string) !V4Response {
	h.routes << 'v4'
	h.request_repo = clone_optional(prompt.repo_url)
	h.request_experiment = experiment
	h.request_trigger = trigger.clone()
	h.request_mode = mode.clone()
	h.record_auth(auth)
	assert prompt.editable_context.encoded == 'editable'
	h.check_failure()!
	return V4Response{ request_id: 'v4-id', patch: 'patch', model_version: 'model-v4', usage: Usage{ encoded: 'v4-usage' } }
}

fn (mut h PipelineRuntime) emit_debug(_ &arc.Arc[NativeHandle], event DebugEvent) ! {
	h.debug << event
	if h.debug_error { return error('debug disconnected') }
}

fn (mut h PipelineRuntime) trace(message &string) { h.traces << message.clone() }

fn (mut h PipelineRuntime) update_edit_prediction_usage(_ &NativeHandle, usage Usage) {
	h.usage << usage.encoded
}

fn (mut h PipelineRuntime) back_off_requests_after_timeout(_ &NativeHandle) { h.backoffs++ }

fn (mut h PipelineRuntime) set_update_required(_ &NativeHandle) { h.updates++ }

fn (mut h PipelineRuntime) show_update_required_notification(notification UpdateRequiredError) {
	h.notifications << notification
}

fn (mut h PipelineRuntime) prediction_edits_for_single_file_diff(patch &string, project &arc.Arc[NativeHandle]) !PatchOutcome {
	h.patch_calls++
	assert *patch == 'patch' && project.get().id == 5
	if h.patch_mode == 1 { return PatchOutcome{} }
	if h.patch_mode == 2 { return error('cannot apply') }
	snapshot := arc.new(Snapshot{ id: 150, buffer_id: 150, text: 'abcdefghijkl' })
	return PatchOutcome{
		values: [PatchApplied{
			buffer:          pipeline_native(150)
			snapshot:        snapshot.clone()
			edits:           [
				Edit{ range: AnchorRange{ start: snapshot.get().anchor_after(2), end: snapshot.get().anchor_before(4) }, text: arc.new('A'.to_owned()) },
				Edit{ range: AnchorRange{ start: snapshot.get().anchor_after(8), end: snapshot.get().anchor_before(9) }, text: arc.new('B'.to_owned()) },
			]
			cursor_position: PredictedCursorPosition{ anchor: snapshot.get().anchor_after(5) }
		}]
	}
}

fn (mut _ PipelineRuntime) new_prediction_result(build ResultBuild) PredictionResult {
	return PredictionResult{ prediction: build, edit_preview: pipeline_native(66) }
}

fn (mut _ PipelineRuntime) new_rejected_prediction_result(build ResultBuild, reason RejectReason) PredictionResult {
	return PredictionResult{ prediction: build, rejected: reason }
}

fn (mut h PipelineRuntime) log_patch_error(message &string) { h.patch_errors << message.clone() }

fn (mut h PipelineRuntime) enqueue_settled_prediction(_ &NativeHandle, data SettledData) {
	h.settled_data << data
}

fn (mut h PipelineRuntime) serialize_accept_body(body &AcceptBody) !string {
	if h.serialize_error { return error('serialize failure') }
	h.accept_ids << body.request_id.clone()
	if milliseconds := body.e2e_latency_ms {
		h.accept_millis << Milliseconds{ high: milliseconds.high, low: milliseconds.low }
	}
	return 'serialized-body'.to_owned()
}

fn (mut h PipelineRuntime) build_zed_llm_url(_ &arc.Arc[NativeHandle], path &string) !string {
	assert *path == '/predict_edits/accept'
	if h.url_error { return error('url failure') }
	return 'https://example.invalid' + path.clone()
}

fn (mut h PipelineRuntime) send_accept_api_request(request &AcceptRequest, auth Auth) ! {
	h.record_auth(auth)
	first := request.build_request()
	second := request.build_request()
	h.accept_urls << first.url
	h.accept_bodies << first.body
	h.accept_urls << second.url
	h.accept_bodies << second.body
	if h.accept_error { return error('accept failure') }
}

fn (mut h PipelineRuntime) log_accept_error(message &string) { h.accept_logs << message.clone() }

fn pipeline_store(raw ?RawConfig) PredictionStore {
	return PredictionStore{ entity: pipeline_native(1), client: pipeline_native(2), llm_token: pipeline_native(3), raw_config: raw, preferred_experiment: 'experiment' }
}

fn pipeline_input(jump bool, collect bool, editable bool) ModelInput {
	mut task := ?arc.Arc[NativeHandle](none)
	if editable { task = pipeline_native(6) }
	return ModelInput{
		buffer:           pipeline_native(4)
		snapshot:         arc.new(Snapshot{ id: 4, buffer_id: 4, text: 'old' })
		position:         Anchor{ snapshot_id: 4, offset: 1 }
		project:          pipeline_native(5)
		editable_context: task
		debug_tx:         pipeline_native(7)
		mode:             'mode'
		trigger:          'trigger'
		can_collect_data: collect
		is_open_source:   true
		allow_jump:       jump
	}
}

fn run_pipeline(store &PredictionStore, mut setup PipelineSetup, mut runtime PipelineRuntime, jump bool, collect bool, editable bool) !PredictionOutcome {
	task := request_prediction_with_zeta(store, pipeline_input(jump, collect, editable), pipeline_native(8), 'history', 'https://repo.example', mut setup, mut runtime)
	assert task.native.get().id == 92
	job := runtime.jobs.pop()
	completion := job.run_background(mut runtime)
	return completion.finish(mut runtime)
}

fn test_cloud_v3_debug_privacy_usage_newlines_and_settled_job() {
	store := pipeline_store(none)
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{ debug_error: true, response_cursor: 2 }
	result := run_pipeline(&store, mut setup, mut runtime, false, false, false) or { panic(err) }
	assert result.values.len == 1 && runtime.routes == ['v3']
	assert runtime.request_repo == none && (runtime.request_organization or { '' }) == 'organization'
	assert runtime.request_version == '1.2.3' && (runtime.request_experiment or { '' }) == 'experiment'
	assert runtime.request_trigger == 'trigger' && runtime.request_mode == 'mode'
	assert runtime.usage == ['v3-usage'] && runtime.debug.len == 2
	assert runtime.debug[0].kind == .started && runtime.debug[1].kind == .finished
	assert (runtime.debug[1].model_output or { '' }) == 'replacement'
	assert runtime.diff_old == 'old\n' && runtime.diff_new == 'replacement\n'
	assert result.values[0].prediction.request_duration_nanos == 75
	assert result.values[0].prediction.edits.get().len == 1
	assert runtime.settled_jobs.len == 1
	settled := runtime.settled_jobs.pop()
	settled.run(mut runtime)
	assert runtime.settled_data.len == 1
	assert runtime.settled_data[0].editable_range == ByteRange{ end: 3 }
	assert runtime.settled_data[0].project.get().id == 5
	assert (runtime.settled_data[0].prompt_history_boundary or { '' }) == 'history'
}

fn test_v4_applies_patch_and_unions_editable_range() {
	store := pipeline_store(none)
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{}
	result := run_pipeline(&store, mut setup, mut runtime, true, true, true) or { panic(err) }
	assert runtime.routes == ['v4'] && runtime.editable_calls == 1
	assert (runtime.request_repo or { '' }) == 'https://repo.example'
	assert runtime.debug.len == 1 && runtime.debug[0].prompt == none
	assert runtime.traces == ['Sending edit prediction request']
	assert result.values[0].prediction.buffer.get().id == 150 && result.values[0].prediction.edits.get().len == 2
	range := result.values[0].prediction.editable_range or { panic('missing range') }
	assert range.start.offset == 2 && range.end.offset == 9
	settled := runtime.settled_jobs.pop()
	settled.run(mut runtime)
	assert runtime.settled_data[0].editable_range == ByteRange{ start: 2, end: 9 }
	buffer_weak := result.values[0].prediction.buffer.downgrade()
	drop_owned(result)
	settled_data := runtime.settled_data.pop()
	drop_owned(settled_data)
	assert buffer_weak.upgrade() == none
}

fn test_v4_missing_task_and_patch_fallback_paths() {
	store := pipeline_store(none)
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{}
	run_pipeline(&store, mut setup, mut runtime, true, true, false) or {
		assert err.msg() == 'missing editable context task'
		PredictionOutcome{}
	}
	assert runtime.routes.len == 0 && runtime.debug.len == 0
	for patch_mode in [1, 2] {
		mut fallback := PipelineRuntime{ patch_mode: patch_mode }
		result := run_pipeline(&store, mut setup, mut fallback, true, true, true) or { panic(err) }
		assert result.values.len == 1 && result.values[0].prediction.edits.get().len == 0
		assert result.values[0].prediction.buffer.get().id == 4
		assert fallback.settled_jobs.len == 0
		if patch_mode == 1 {
			assert result.values[0].rejected == none
		} else {
			assert (result.values[0].rejected or { panic('missing rejection') }) == .patch_apply_failed
			assert fallback.patch_errors == ['failed to apply edit prediction patch: cannot apply']
		}
	}
}

fn test_custom_zeta1_stop_tokens_and_version_inference() {
	store := pipeline_store(none)
	mut setup := PipelineSetup{ configuration: Settings{ provider: .ollama, ollama: CustomSettings{ prompt_format: .infer, model: 'ZeTa1', max_output_tokens: 23 } } }
	mut runtime := PipelineRuntime{ format_missing: true }
	result := run_pipeline(&store, mut setup, mut runtime, true, true, false) or { panic(err) }
	assert result.values.len == 1 && runtime.routes == ['custom'] && runtime.editable_calls == 0
	assert runtime.custom_prompts == ['zeta1-formatted'] && runtime.custom_max == [u64(92)]
	assert runtime.custom_stop[0] == ['END', 'END\n', 'END\n\n', 'END\n\n\n']
	assert runtime.formatted_formats == ['Default'] && runtime.parsed_outputs.len == 0
	assert runtime.usage.len == 0 && result.values[0].prediction.model_version == none
}

fn test_custom_zeta2_empty_and_missing_prompt_paths() {
	store := pipeline_store(none)
	mut setup := PipelineSetup{ configuration: Settings{ provider: .open_ai_compatible, open_ai_compatible_api: CustomSettings{ prompt_format: .infer, model: 'ZETA2.1', max_output_tokens: 10 } } }
	mut runtime := PipelineRuntime{}
	result := run_pipeline(&store, mut setup, mut runtime, true, true, false) or { panic(err) }
	assert result.values.len == 1 && runtime.custom_prompts == ['formattedprefill']
	assert runtime.formatted_formats == ['V0318SeedMultiRegions'] && runtime.parsed_outputs == ['prefillreplacement']
	assert runtime.custom_stop[0] == ['stop'] && runtime.custom_max == [u64(40)]
	mut empty := PipelineRuntime{ response_text: '' }
	empty_result := run_pipeline(&store, mut setup, mut empty, false, true, false) or { panic(err) }
	assert empty_result.values.len == 1 && empty_result.values[0].prediction.edits.get().len == 0
	assert empty.parsed_outputs.len == 0 && empty.debug[1].model_output == none
	mut missing := PipelineRuntime{ format_missing: true }
	missing_result := run_pipeline(&store, mut setup, mut missing, false, true, false) or { panic(err) }
	assert missing_result.values.len == 0 && missing.routes.len == 0 && missing.debug.len == 1
}

fn test_raw_route_uses_last_choice_and_format_environment() {
	store := pipeline_store(RawConfig{ format: ZetaFormat{ name: 'RAW_FORMAT' } })
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{}
	result := run_pipeline(&store, mut setup, mut runtime, true, true, false) or { panic(err) }
	assert result.values.len == 1 && runtime.routes == ['raw'] && runtime.editable_calls == 0
	assert runtime.formatted_formats == ['RAW_FORMAT', 'RAW_FORMAT']
	assert runtime.parsed_outputs == ['prefilllast'] && runtime.usage == ['raw-usage']
	request := &runtime.raw_requests[0]
	assert request.model == '' && request.prompt == 'formattedprefill' && request.temperature == none
	assert (request.environment or { '' }) == 'raw_format' && (request.max_tokens or { 0 }) == 2048
	mut empty := PipelineRuntime{ raw_choices: []string{} }
	empty_result := run_pipeline(&store, mut setup, mut empty, false, true, false) or { panic(err) }
	assert empty_result.values.len == 1 && empty_result.values[0].prediction.edits.get().len == 0
	assert empty.usage == ['raw-usage'] && empty.parsed_outputs.len == 0
}

fn test_error_categories_preserve_backoff_and_update_notification() {
	store := pipeline_store(none)
	mut setup := PipelineSetup{}
	for kind in [FailureKind.other, .cloud_timeout, .update_required] {
		mut runtime := PipelineRuntime{ failure: kind }
		result := run_pipeline(&store, mut setup, mut runtime, false, true, false) or {
			assert err.msg() == 'request failed' && err.code() == 42
			assert err is ApiFailure
			PredictionOutcome{}
		}
		assert result.values.len == 0 && runtime.usage.len == 0
		assert runtime.backoffs == if kind == .cloud_timeout { 1 } else { 0 }
		assert runtime.updates == if kind == .update_required { 1 } else { 0 }
		assert runtime.notifications.len == if kind == .update_required { 1 } else { 0 }
		if kind == .update_required {
			notification := &runtime.notifications[0]
			assert notification.primary_message() == 'request failed' && notification.severity() == .critical
			assert notification.primary_action() == ErrorAction{ label: 'Update Zed', url: 'https://zed.dev/releases' }
		}
	}
}

fn test_generic_api_response_and_expired_store() {
	owner := pipeline_native(1001)
	weak := owner.downgrade()
	mut runtime := PipelineRuntime{}
	assert (handle_api_response(&weak, ApiResponse[int]{ data: 17, usage: Usage{ encoded: 'used' } }, mut runtime) or { panic(err) }) == 17
	assert runtime.usage == ['used']
	drop_owned(owner)
	assert weak.upgrade() == none
	assert (handle_api_response(&weak, ApiResponse[int]{ data: 18, usage: Usage{ encoded: 'ignored' } }, mut runtime) or { panic(err) }) == 18
	assert runtime.usage == ['used']
	handle_api_response(&weak, ApiResponse[int]{ data: 0, failure: ApiFailure{ kind: .update_required, message: 'upgrade' } }, mut runtime) or {
		assert err.msg() == 'upgrade'
		0
	}
	assert runtime.updates == 0 && runtime.notifications.len == 1
	handle_api_response(&weak, ApiResponse[int]{ data: 0, failure: ApiFailure{ kind: .cloud_timeout, message: 'timeout' } }, mut runtime) or {
		assert err.msg() == 'timeout'
		0
	}
	assert runtime.backoffs == 0
}

fn test_cancelled_job_releases_captured_owners_once() {
	os.setenv('ZETA_TEST_RELEASES', '', true)
	store := pipeline_store(none)
	input := pipeline_input(false, true, true)
	buffer_weak := input.buffer.downgrade()
	project_weak := input.project.downgrade()
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{}
	_ := request_prediction_with_zeta(&store, input, pipeline_native(8), 'history', 'repo', mut setup, mut runtime)
	assert store.entity.strong_count() == 1 && store.client.strong_count() == 2
	job := runtime.jobs.pop()
	drop_owned(job)
	assert buffer_weak.upgrade() == none && project_weak.upgrade() == none
	assert store.client.strong_count() == 1 && store.llm_token.strong_count() == 1
	for id in ['4,', '5,', '6,', '7,', '8,', '90,', '91,'] {
		assert os.getenv('ZETA_TEST_RELEASES').count(id) == 1
	}
}

fn test_background_completion_retains_result_then_releases_detached_captures() {
	store := pipeline_store(none)
	input := pipeline_input(false, true, false)
	buffer_weak := input.buffer.downgrade()
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{}
	_ := request_prediction_with_zeta(&store, input, pipeline_native(8), 'history', 'repo', mut setup, mut runtime)
	job := runtime.jobs.pop()
	completion := job.run_background(mut runtime)
	assert store.client.strong_count() == 1 && store.llm_token.strong_count() == 1
	result := completion.finish(mut runtime) or { panic(err) }
	assert result.values.len == 1 && runtime.settled_jobs.len == 1
	drop_owned(result)
	retained := buffer_weak.upgrade() or { panic('result lost buffer') }
	drop_owned(retained)
	settled := runtime.settled_jobs.pop()
	drop_owned(settled)
	assert buffer_weak.upgrade() == none
}

fn test_expired_store_allows_result_but_skips_usage_and_settled_collection() {
	store := pipeline_store(none)
	input := pipeline_input(false, true, false)
	buffer_weak := input.buffer.downgrade()
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{}
	_ := request_prediction_with_zeta(&store, input, pipeline_native(8), 'history', 'repo', mut setup, mut runtime)
	drop_owned(store)
	job := runtime.jobs.pop()
	completion := job.run_background(mut runtime)
	result := completion.finish(mut runtime) or { panic(err) }
	assert result.values.len == 1 && runtime.usage.len == 0 && runtime.settled_jobs.len == 1
	drop_owned(result)
	settled := runtime.settled_jobs.pop()
	settled.run(mut runtime)
	assert runtime.settled_data.len == 0 && buffer_weak.upgrade() == none
}

fn test_acceptance_keeps_u128_latency_and_retry_body_ownership() {
	store := pipeline_store(none)
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{}
	mut outcome := run_pipeline(&store, mut setup, mut runtime, false, true, false) or { panic(err) }
	prediction := outcome.values.pop()
	edit_prediction_accepted(&store, CurrentPrediction{ prediction: prediction, e2e_latency_millis: Milliseconds{ high: 1, low: 5 } }, mut setup, mut runtime)
	assert runtime.accept_jobs.len == 1 && store.client.strong_count() == 2
	job := runtime.accept_jobs.pop()
	job.run(mut runtime)
	assert store.client.strong_count() == 1 && store.llm_token.strong_count() == 1
	assert runtime.accept_ids == ['v3-id'] && runtime.accept_millis == [Milliseconds{ high: 1, low: 5 }]
	assert runtime.accept_bodies == ['serialized-body', 'serialized-body']
	assert runtime.accept_urls == ['https://example.invalid/predict_edits/accept',
		'https://example.invalid/predict_edits/accept']
	assert runtime.accept_logs.len == 0
}

fn test_raw_predictions_skip_acceptance() {
	store := pipeline_store(RawConfig{ format: ZetaFormat{ name: 'Raw' } })
	mut setup := PipelineSetup{}
	mut runtime := PipelineRuntime{}
	mut outcome := run_pipeline(&store, mut setup, mut runtime, false, true, false) or { panic(err) }
	prediction := outcome.values.pop()
	edit_prediction_accepted(&store, CurrentPrediction{ prediction: prediction }, mut setup, mut runtime)
	assert runtime.accept_jobs.len == 0 && runtime.accept_ids.len == 0
	assert store.client.strong_count() == 1
}

fn test_detached_acceptance_logs_each_failure_and_releases_auth() {
	store := pipeline_store(none)
	for failure in 0 .. 3 {
		mut runtime := PipelineRuntime{ serialize_error: failure == 0, url_error: failure == 1, accept_error: failure == 2 }
		job := AcceptJob{ body: AcceptBody{ request_id: 'accepted' }, auth: Auth{ client: store.client.clone(), llm_token: store.llm_token.clone(), organization_id: 'organization', app_version: '1.2.3' } }
		job.run(mut runtime)
		assert runtime.accept_logs.len == 1
		assert runtime.accept_logs[0] == ['serialize failure', 'url failure', 'accept failure'][failure]
		assert store.client.strong_count() == 1 && store.llm_token.strong_count() == 1
	}
}

fn test_custom_settings_precedence_and_parse_failure() {
	store := pipeline_store(RawConfig{ format: ZetaFormat{ name: 'RawPreferred' }, model_id: 'raw-model', environment: 'explicit' })
	mut setup := PipelineSetup{ configuration: Settings{ provider: .ollama, ollama: CustomSettings{ prompt_format: .zeta, zeta_version: .zeta2, model: 'custom', max_output_tokens: 2 } } }
	mut runtime := PipelineRuntime{ parse_error: true }
	run_pipeline(&store, mut setup, mut runtime, true, true, true) or {
		assert err.msg() == 'parse failure'
		PredictionOutcome{}
	}
	assert runtime.routes == ['custom'] && runtime.formatted_formats == ['RawPreferred']
	assert runtime.editable_calls == 0 && runtime.debug.len == 1 && runtime.usage.len == 0
	mut raw_setup := PipelineSetup{}
	mut raw_runtime := PipelineRuntime{}
	_ := run_pipeline(&store, mut raw_setup, mut raw_runtime, false, true, false) or { panic(err) }
	assert raw_runtime.raw_requests[0].model == 'raw-model'
	assert (clone_optional(raw_runtime.raw_requests[0].environment) or { '' }) == 'explicit'
}
