// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprediction

import sync.arc

pub struct PredictionStore {
pub:
	entity               arc.Arc[NativeHandle]
	client               arc.Arc[NativeHandle]
	llm_token            arc.Arc[NativeHandle]
	raw_config           ?RawConfig
	preferred_experiment ?string
}

pub struct ModelInput {
pub:
	buffer                  arc.Arc[NativeHandle]
	snapshot                arc.Arc[Snapshot]
	position                Anchor
	related_files           []RelatedFile
	editable_context        ?arc.Arc[NativeHandle]
	events                  []arc.Arc[Event]
	debug_tx                ?arc.Arc[NativeHandle]
	mode                    string
	trigger                 string
	project                 arc.Arc[NativeHandle]
	diagnostic_search_range PointRange
	can_collect_data        bool
	is_open_source          bool
	allow_jump              bool
}

fn (input &ModelInput) clone_editable_task() ?arc.Arc[NativeHandle] {
	if input.editable_context != none { return input.editable_context.clone() }
	return none
}

fn (input &ModelInput) clone_debug_channel() ?arc.Arc[NativeHandle] {
	if input.debug_tx != none { return input.debug_tx.clone() }
	return none
}

pub struct Auth {
pub:
	client          arc.Arc[NativeHandle]
	llm_token       arc.Arc[NativeHandle]
	organization_id ?string
	app_version     string
}

pub fn (value &Auth) clone() Auth {
	return Auth{ client: value.client.clone(), llm_token: value.llm_token.clone(), organization_id: clone_optional(value.organization_id), app_version: value.app_version.clone() }
}

pub struct PredictionTask {
pub:
	native arc.Arc[NativeHandle]
}

pub struct BackgroundRequest {
	input                ModelInput
	provider             Provider
	custom_settings      ?CustomSettings
	raw_config           ?RawConfig
	preferred_experiment ?string
	api_key              ?arc.Arc[NativeHandle]
	http_client          arc.Arc[NativeHandle]
	auth                 Auth
	excerpt_path         arc.Arc[string]
	repo_url             ?string
}

pub struct FinishContext {
	store                   arc.Weak[NativeHandle]
	project                 arc.Arc[NativeHandle]
	context_task            ?arc.Arc[NativeHandle]
	prompt_history_boundary ?string
	trigger                 string
	request_start_nanos     u64
}

pub struct PredictionJob {
	request BackgroundRequest
	finish  FinishContext
}

pub struct ResolvedPrediction {
pub:
	inputs                   arc.Arc[PredictionInputs]
	buffer                   arc.Arc[NativeHandle]
	snapshot                 arc.Arc[Snapshot]
	edits                    []Edit
	cursor_position          ?PredictedCursorPosition
	editable_range_in_buffer ?ByteRange
}

pub struct PatchPrediction {
pub:
	inputs   arc.Arc[PredictionInputs]
	project  arc.Arc[NativeHandle]
	buffer   arc.Arc[NativeHandle]
	snapshot arc.Arc[Snapshot]
	patch    string
}

pub type PendingPrediction = ResolvedPrediction | PatchPrediction

pub struct PendingResponse {
pub:
	present       bool
	request_id    string
	predictions   []PendingPrediction
	model_version ?string
}

pub struct RequestCompletion {
	context  FinishContext
	response ApiResponse[PendingResponse]
}

pub struct V3Response {
pub:
	request_id     string
	output         string
	editable_range ByteRange
	cursor_offset  ?int
	model_version  ?string
	usage          ?Usage
}

pub struct V4Response {
pub:
	request_id    string
	patch         string
	model_version ?string
	usage         ?Usage
}

pub struct RawCompletionRequest {
pub:
	model       string
	prompt      string
	temperature ?f64
	stop        []string
	max_tokens  ?u64
	environment ?string
}

pub struct RawResponse {
pub:
	id      string
	choices []string
	usage   ?Usage
}

pub struct CustomResponse {
pub:
	text       string
	request_id string
}

pub struct CustomRequest {
pub:
	provider    Provider
	settings    CustomSettings
	prompt      string
	max_tokens  u64
	stop_tokens []string
	api_key     ?arc.Arc[NativeHandle]
	http_client arc.Arc[NativeHandle]
}

pub enum DebugKind {
	started
	finished
}

pub struct DebugEvent {
pub:
	kind         DebugKind
	buffer       arc.Weak[NativeHandle]
	position     Anchor
	prompt       ?string
	model_output ?string
}

pub struct PatchApplied {
pub:
	buffer          arc.Arc[NativeHandle]
	snapshot        arc.Arc[Snapshot]
	edits           []Edit
	cursor_position ?PredictedCursorPosition
}

pub struct ResultBuild {
pub:
	id                     string
	buffer                 arc.Arc[NativeHandle]
	snapshot               arc.Arc[Snapshot]
	edits                  arc.Arc[[]Edit]
	cursor_position        ?PredictedCursorPosition
	editable_range         ?AnchorRange
	inputs                 arc.Arc[PredictionInputs]
	model_version          ?string
	trigger                string
	request_duration_nanos u64
}

pub enum RejectReason {
	patch_apply_failed
}

pub struct PredictionResult {
pub:
	prediction   ResultBuild
	edit_preview ?arc.Arc[NativeHandle]
	rejected     ?RejectReason
}

pub struct SettledData {
pub:
	request_id              string
	project                 arc.Arc[NativeHandle]
	buffer                  arc.Arc[NativeHandle]
	snapshot                arc.Arc[Snapshot]
	editable_range          ByteRange
	edit_preview            ?arc.Arc[NativeHandle]
	context_task            ?arc.Arc[NativeHandle]
	prompt_history_boundary ?string
	model_version           ?string
	request_duration_nanos  u64
}

pub struct SettledJob {
	store arc.Weak[NativeHandle]
	data  SettledData
}

pub interface SetupHost {
mut:
	settings() Settings
	http_client() arc.Arc[NativeHandle]
	now_nanos() u64
	load_api_key(provider Provider) ?arc.Arc[NativeHandle]
	buffer_path_with_id_fallback(snapshot &Snapshot) arc.Arc[string]
	organization_id() ?string
	app_version() string
}

// The executor owns these jobs. It runs the background stage on its background
// executor, the completion on the app executor, and keeps detached jobs alive.
pub interface PredictionExecutor {
mut:
	spawn_prediction(job PredictionJob) PredictionTask
	spawn_settled(job SettledJob)
	spawn_accept(job AcceptJob)
}

pub interface BackgroundHost {
	PromptHost
	TextDiffHost
mut:
	default_zeta_version() ZetaVersion
	default_zeta_format() ZetaFormat
	format_display(format &ZetaFormat) string
	await_editable_context(task &arc.Arc[NativeHandle]) !EditableContext
	format_zeta_prompt(prompt &Zeta2PromptInput, format &ZetaFormat) ?string
	get_prefill(prompt &Zeta2PromptInput, format &ZetaFormat) string
	stop_tokens_for_format(format &ZetaFormat) []string
	format_zeta1(prompt &Zeta2PromptInput, editable ByteRange, context ByteRange) string
	editable_region_end_marker() string
	clean_zeta1_model_output(output &string) ?string
	parse_zeta2_model_output(output &string, format &ZetaFormat, prompt &Zeta2PromptInput) !ParsedOutput
	excerpt_ranges_for_format(format &ZetaFormat, ranges &ExcerptRanges) (ByteRange, ByteRange)
	send_custom_server_request(request CustomRequest) !CustomResponse
	send_raw_llm_request(request RawCompletionRequest, auth Auth) !RawResponse
	send_v3_request(prompt &Zeta2PromptInput, experiment ?string, auth Auth, trigger &string, mode &string) !V3Response
	send_v4_request(prompt &Zeta3PromptInput, experiment ?string, auth Auth, trigger &string, mode &string) !V4Response
	emit_debug(channel &arc.Arc[NativeHandle], event DebugEvent) !
	trace(message &string)
}

pub interface AppHost {
	PredictionExecutor
mut:
	now_nanos() u64
	update_edit_prediction_usage(store &NativeHandle, usage Usage)
	back_off_requests_after_timeout(store &NativeHandle)
	set_update_required(store &NativeHandle)
	show_update_required_notification(notification UpdateRequiredError)
	prediction_edits_for_single_file_diff(patch &string, project &arc.Arc[NativeHandle]) !PatchOutcome
	new_prediction_result(build ResultBuild) PredictionResult
	new_rejected_prediction_result(build ResultBuild, reason RejectReason) PredictionResult
	log_patch_error(message &string)
	enqueue_settled_prediction(store &NativeHandle, data SettledData)
}

pub struct PatchOutcome {
pub:
	values []PatchApplied
}

pub struct PredictionOutcome {
pub:
	values []PredictionResult
}
