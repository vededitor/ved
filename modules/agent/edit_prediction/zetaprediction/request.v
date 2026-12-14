// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprediction

import sync.arc

pub fn (value &CustomSettings) clone() CustomSettings {
	return CustomSettings{ prompt_format: value.prompt_format, zeta_version: value.zeta_version, model: value.model.clone(), max_output_tokens: value.max_output_tokens, encoded_fields: value.encoded_fields.clone() }
}

pub fn (value &ZetaFormat) clone() ZetaFormat { return ZetaFormat{ name: value.name.clone() } }

pub fn (value &RawConfig) clone() RawConfig {
	return RawConfig{ format: value.format.clone(), model_id: clone_optional(value.model_id), environment: clone_optional(value.environment) }
}

fn clone_events(events &[]arc.Arc[Event]) []arc.Arc[Event] {
	mut result := []arc.Arc[Event]{cap: events.len}
	for event in events { result << event.clone() }
	return result
}

fn ascii_lower(text &string) string {
	mut bytes := text.bytes()
	for mut byte in bytes { if byte >= `A` && byte <= `Z` { byte += 32 } }
	return bytes.bytestr()
}

fn local_version(custom ?CustomSettings, fallback ZetaVersion) ZetaVersion {
	if settings := custom {
		if settings.prompt_format == .zeta { return settings.zeta_version }
		if settings.prompt_format == .infer {
			return match ascii_lower(&settings.model) {
				'zeta', 'zeta1' { .zeta1 }
				'zeta2' { .zeta2 }
				'zeta2.1' { .zeta2_1 }
				else { fallback }
			}
		}
	}
	return fallback
}

pub fn request_prediction_with_zeta(store &PredictionStore, input ModelInput, context_task ?arc.Arc[NativeHandle], prompt_history_boundary ?string, repo_url ?string, mut setup SetupHost, mut executor PredictionExecutor) PredictionTask {
	settings := setup.settings()
	mut custom_settings := ?CustomSettings(none)
	match settings.provider {
		.ollama { custom_settings = clone_optional(settings.ollama) }
		.open_ai_compatible { custom_settings = clone_optional(settings.open_ai_compatible_api) }
		else {}
	}
	http_client := setup.http_client()
	request_start := setup.now_nanos()
	raw_config := clone_optional(store.raw_config)
	preferred_experiment := clone_optional(store.preferred_experiment)
	api_key := setup.load_api_key(settings.provider)
	excerpt_path := setup.buffer_path_with_id_fallback(input.snapshot.get())
	allowed_repo_url := if input.can_collect_data {
		clone_optional(repo_url)
	} else {
		?string(none)
	}
	auth := Auth{ client: store.client.clone(), llm_token: store.llm_token.clone(), organization_id: setup.organization_id(), app_version: setup.app_version() }
	finish := FinishContext{
		store:                   store.entity.downgrade()
		project:                 input.project.clone()
		context_task:            context_task
		prompt_history_boundary: prompt_history_boundary
		trigger:                 input.trigger.clone()
		request_start_nanos:     request_start
	}
	return executor.spawn_prediction(PredictionJob{
		request: BackgroundRequest{
			input:                input
			provider:             settings.provider
			custom_settings:      custom_settings
			raw_config:           raw_config
			preferred_experiment: preferred_experiment
			api_key:              api_key
			http_client:          http_client
			auth:                 auth
			excerpt_path:         excerpt_path
			repo_url:             allowed_repo_url
		}
		finish:  finish
	})
}

fn api_failure(err IError) ApiFailure {
	return ApiFailure{ kind: if err is ApiFailure { err.kind } else { .other }, message: err.msg(), error_code: err.code() }
}

pub fn (job PredictionJob) run_background(mut host BackgroundHost) RequestCompletion {
	response := execute_request(&job.request, mut host) or {
		ApiResponse[PendingResponse]{ data: PendingResponse{}, failure: api_failure(err) }
	}
	drop_owned(job.request)
	return RequestCompletion{ context: job.finish, response: response }
}

struct ModelResponse {
	present       bool
	request_id    string
	outputs       []ParsedOutput
	model_version ?string
	usage         ?Usage
}

fn dispatch_v3(request &BackgroundRequest, prompt &Zeta2PromptInput, formatted_prompt ?string, version ZetaVersion, format &ZetaFormat, mut host BackgroundHost) !ModelResponse {
	if settings := request.custom_settings {
		max_tokens := settings.max_output_tokens * 4
		if version == .zeta1 {
			editable := prompt.excerpt_ranges.editable_350.copy()
			text := host.format_zeta1(prompt, editable, prompt.excerpt_ranges.editable_350_context_150.copy())
			marker := host.editable_region_end_marker()
			response := host.send_custom_server_request(CustomRequest{
				provider:    request.provider
				settings:    settings.clone()
				prompt:      text
				max_tokens:  max_tokens
				stop_tokens: [marker.clone(), '${marker}\n', '${marker}\n\n', '${marker}\n\n\n']
				api_key:     clone_optional(request.api_key)
				http_client: request.http_client.clone()
			})!
			mut outputs := []ParsedOutput{}
			if output := host.clean_zeta1_model_output(&response.text) {
				outputs << ParsedOutput{ new_editable_region: output, range_in_excerpt: editable }
			}
			return ModelResponse{ present: true, request_id: response.request_id, outputs: outputs }
		}
		formatted := formatted_prompt or { return ModelResponse{} }
		prefill := host.get_prefill(prompt, format)
		response := host.send_custom_server_request(CustomRequest{
			provider:    request.provider
			settings:    settings.clone()
			prompt:      '${formatted}${prefill}'
			max_tokens:  max_tokens
			stop_tokens: host.stop_tokens_for_format(format)
			api_key:     clone_optional(request.api_key)
			http_client: request.http_client.clone()
		})!
		mut outputs := []ParsedOutput{}
		if response.text.len > 0 {
			text := '${prefill}${response.text}'
			outputs << host.parse_zeta2_model_output(&text, format, prompt)!
		}
		return ModelResponse{ present: true, request_id: response.request_id, outputs: outputs }
	}
	if config := request.raw_config {
		formatted := host.format_zeta_prompt(prompt, &config.format) or { return ModelResponse{} }
		prefill := host.get_prefill(prompt, &config.format)
		environment := if config.environment != none {
			clone_optional(config.environment)
		} else {
			?string(host.format_display(&config.format).to_lower())
		}
		response := host.send_raw_llm_request(RawCompletionRequest{
			model:       clone_optional(config.model_id) or { ''.to_owned() }
			prompt:      '${formatted}${prefill}'
			stop:        host.stop_tokens_for_format(&config.format)
			max_tokens:  u64(2048)
			environment: environment
		}, request.auth.clone())!
		mut outputs := []ParsedOutput{}
		if response.choices.len > 0 {
			text := '${prefill}${response.choices[response.choices.len - 1]}'
			outputs << host.parse_zeta2_model_output(&text, &config.format, prompt)!
		}
		return ModelResponse{ present: true, request_id: response.id, outputs: outputs, usage: response.usage }
	}
	response := host.send_v3_request(prompt, clone_optional(request.preferred_experiment), request.auth.clone(), &request.input.trigger, &request.input.mode)!
	return ModelResponse{
		present:       true
		request_id:    response.request_id
		outputs:       [ParsedOutput{ new_editable_region: response.output, range_in_excerpt: response.editable_range, cursor_offset_in_new_editable_region: response.cursor_offset }]
		model_version: response.model_version
		usage:         response.usage
	}
}

fn execute_request(request &BackgroundRequest, mut host BackgroundHost) !ApiResponse[PendingResponse] {
	version := local_version(clone_optional(request.custom_settings), host.default_zeta_version())
	format := if config := request.raw_config {
		config.format.clone()
	} else {
		match version {
			.zeta1 { host.default_zeta_format() }
			.zeta2 { ZetaFormat{ name: 'V0211SeedCoder' } }
			.zeta2_1 { ZetaFormat{ name: 'V0318SeedMultiRegions' } }
		}
	}
	input := &request.input
	snapshot := input.snapshot.get()
	cursor_offset := input.position.offset
	if input.allow_jump && request.custom_settings == none && request.raw_config == none {
		return execute_v4(request, mut host)
	}

	full_context_range, prompt := zeta2_prompt_input(snapshot, input.related_files.clone(), clone_events(&input.events), input.diagnostic_search_range.copy(), request.excerpt_path.clone(), cursor_offset, input.is_open_source, input.can_collect_data, clone_optional(request.repo_url), mut host)
	formatted_prompt := host.format_zeta_prompt(&prompt, &format)
	emit_request_debug(input, .started, clone_optional(formatted_prompt), none, mut host)
	sending := 'Sending edit prediction request'
	host.trace(&sending)
	response := dispatch_v3(request, &prompt, formatted_prompt, version, &format, mut host)!
	if !response.present { return ApiResponse[PendingResponse]{ data: PendingResponse{} } }
	received := 'Got edit prediction response'
	host.trace(&received)
	mut output_text := ?string(none)
	mut cursor_offset_in_output := ?int(none)
	mut editable_range_in_excerpt := ByteRange{}
	if response.outputs.len > 0 {
		output := &response.outputs[0]
		output_text = output.new_editable_region.clone()
		cursor_offset_in_output = if cursor := output.cursor_offset_in_new_editable_region {
			?int(cursor)
		} else {
			?int(none)
		}
		editable_range_in_excerpt = output.range_in_excerpt.copy()
	} else {
		editable, _ := host.excerpt_ranges_for_format(&format, &prompt.excerpt_ranges)
		editable_range_in_excerpt = editable
	}
	editable_range_in_buffer := ByteRange{ start: editable_range_in_excerpt.start + full_context_range.start, end: editable_range_in_excerpt.end + full_context_range.start }
	emit_request_debug(input, .finished, none, if output_text != none {
		?string(output_text.clone())
	} else {
		?string(none)
	}, mut host)
	edits, cursor_position := compute_model_output_edits(output_text, editable_range_in_buffer, cursor_offset_in_output, snapshot, mut host)
	pending := ResolvedPrediction{ inputs: arc.new(PredictionInputs(prompt)), buffer: input.buffer.clone(), snapshot: input.snapshot.clone(), edits: edits, cursor_position: cursor_position, editable_range_in_buffer: editable_range_in_buffer }
	return ApiResponse[PendingResponse]{ data: PendingResponse{ present: true, request_id: response.request_id, predictions: [PendingPrediction(pending)], model_version: response.model_version }, usage: response.usage }
}

fn terminated_text(text &string) string {
	if text.len > 0 && !text.ends_with('\n') { return text.clone() + '\n' }
	return text.clone()
}

fn compute_model_output_edits(output_text ?string, range ByteRange, cursor ?int, snapshot &Snapshot, mut host TextDiffHost) ([]Edit, ?PredictedCursorPosition) {
	text := output_text or { return []Edit{}, none }
	new_text := terminated_text(&text)
	old_slice := snapshot.text[range.start..range.end]
	old_text := terminated_text(&old_slice)
	return compute_edits_and_cursor_position(old_text, &new_text, range.start, cursor, snapshot, mut host)
}

fn execute_v4(request &BackgroundRequest, mut host BackgroundHost) !ApiResponse[PendingResponse] {
	input := &request.input
	snapshot := input.snapshot.get()
	cursor_offset := input.position.offset
	cursor_point := snapshot.offset_to_point(cursor_offset)
	editable_task := input.clone_editable_task() or { return error('missing editable context task') }
	editable_context := host.await_editable_context(&editable_task)!
	diagnostics := active_buffer_diagnostics(snapshot, input.diagnostic_search_range.copy(), cursor_point.row, active_buffer_diagnostic_additional_context_token_count, mut host)
	syntax_ranges := host.compute_syntax_ranges(snapshot, cursor_offset, ByteRange{ end: snapshot.len() })
	prompt := Zeta3PromptInput{
		cursor_path:               request.excerpt_path.clone()
		cursor_position:           cursor_point
		events:                    clone_events(&input.events)
		editable_context:          editable_context
		syntax_ranges:             syntax_ranges
		active_buffer_diagnostics: diagnostics
		in_open_source_repo:       input.is_open_source
		can_collect_data:          input.can_collect_data
		repo_url:                  clone_optional(request.repo_url)
	}
	emit_request_debug(input, .started, none, none, mut host)
	sending := 'Sending edit prediction request'
	host.trace(&sending)
	response := host.send_v4_request(&prompt, clone_optional(request.preferred_experiment), request.auth.clone(), &input.trigger, &input.mode)!
	pending := PatchPrediction{ inputs: arc.new(PredictionInputs(prompt)), project: input.project.clone(), buffer: input.buffer.clone(), snapshot: input.snapshot.clone(), patch: response.patch }
	return ApiResponse[PendingResponse]{ data: PendingResponse{ present: true, request_id: response.request_id, predictions: [PendingPrediction(pending)], model_version: response.model_version }, usage: response.usage }
}

fn emit_request_debug(input &ModelInput, kind DebugKind, prompt ?string, output ?string, mut host BackgroundHost) {
	channel := input.clone_debug_channel() or { return }
	host.emit_debug(&channel, DebugEvent{ kind: kind, buffer: input.buffer.downgrade(), position: input.position.copy(), prompt: prompt, model_output: output }) or {}
}
