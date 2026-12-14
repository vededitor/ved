// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

pub enum TaskStatus {
	pending
	ready
	failed
}

pub enum TaskKind {
	git_history
	editable_context
	captured_context
	prediction
	feedback
}

pub struct TaskTicket implements Owned, IClone {
pub:
	id     u64
	kind   TaskKind
	owners NativeOwners
}

pub struct TaskReply implements Owned, IClone {
pub:
	status           TaskStatus
	error_message    string
	git_file_sets    []GitChangedFileSets
	related_files    []RelatedFile
	captured_context []CapturedContext
	prediction       []PredictionResult
}

pub struct TaskRequest implements Owned {
pub:
	preferred_experiment OptionalString
	client               NativeOwners
	token                NativeOwners
	organization_id      OptionalString
	weak_store           []WeakHandle
	kind                 TaskKind
	project              NativeOwners
	buffer               []Buffer
	position             text.Anchor
	history              []EditHistoryContextEntry
	stored_events        []StoredEvent
	oracle_targets       []string
	sources              []string
	repository           []Repository
	paths                []string
	commit_limit         int
	repo_url             OptionalString
	revision             OptionalString
	context              []SharedTask
	model                EditPredictionModel
	model_input          []ModelInput
	prompt_boundary      []PromptHistoryBoundary
	credentials          NativeOwners
	raw_config           []Zeta2RawConfig
	feedback             []FeedbackBody
}

pub enum SubscriptionKind {
	user_changed
	project_events
	project_release
	excerpt_events
	buffer_edited
	buffer_release
	worktree_release
	workspace_created
}

pub struct SubscriptionRequest implements Owned {
pub:
	target_user  u64
	kind         SubscriptionKind
	project      u64
	buffer       u64
	worktree     u64
	weak_store   []WeakHandle
	weak_project []WeakHandle
	owners       NativeOwners
}

pub enum EffectKind {
	log_debug
	notify
	log_info
	log_error
	log_trace
	refresh_context
	send_debug
	mercury_accept
	mercury_reject
	zeta_accept
	register_action
	register_feature_flag
	update_provider_setting
	toggle_onboarding
	reinstall_copilot
	mark_dismissed
	telemetry
	show_notice
	open_url
}

pub struct Effect implements Owned {
pub:
	suppress_button bool
	kind            EffectKind
	target          u64
	text            string
	value           OptionalString
	position        text.Anchor
	request_id      string
	reason          RejectReason
	was_shown       bool
	model_version   OptionalString
	latency         ?Duration
	debug           []DebugEvent
	owners          NativeOwners
	prediction      []CurrentPrediction
}

pub struct DiffResult implements IClone {
pub:
	diff      string
	old_range text.ByteRange
	new_range text.ByteRange
}

pub struct Diffs implements Owned {
pub:
	values []DiffResult
}

pub struct ActiveBuffer implements Owned {
pub:
	buffer   []Buffer
	position ?text.Anchor
}

pub struct WorkspaceState implements Copy {
pub:
	project_id             u64
	alive                  bool
	active_pane_has_leader bool
}

pub struct NativeApi {
pub:
	create_copilot          fn (CopilotRequest) !NativeHandle                        = missing_copilot
	next_language_server_id fn (u64) u64                                             = missing_language_server_id
	prediction_diff         fn (&EditPrediction) OptionalString                      = missing_prediction_diff
	capture_context         fn (TaskRequest) !TaskTickets                            = missing_capture_context
	create                  fn (NativeKind, u64) !NativeHandle                       = missing_create
	subscribe               fn (SubscriptionRequest) !NativeHandle                   = missing_subscribe
	read_buffer             fn (u64) !Buffer                                         = missing_read_buffer
	read_project            fn (u64) !ProjectSnapshot                                = missing_read_project
	related_files           fn (u64) !RelatedFiles                                   = missing_related_files
	license_open_source     fn (u64) !bool                                           = missing_license
	start_task              fn (TaskRequest) !TaskTicket                             = missing_start_task
	poll_task               fn (&TaskTicket) TaskReply                               = missing_poll_task
	interpolate             fn (&EditPrediction, &text.TextSnapshot) EditList        = missing_interpolate
	unified_diff            fn (string, string, u32, u32) string                     = missing_unified_diff
	expand_locality         fn (&text.TextSnapshot, text.Anchor, u64) text.ByteRange = missing_locality
	preview_region          fn (&EditPrediction, text.AnchorRange) string            = missing_preview_region
	tree_sitter_errors      fn (&text.TextSnapshot, text.AnchorRange) u64            = missing_tree_sitter
	kept_rate               fn (string, string, string) KeptRate                     = missing_kept_rate
	effect                  fn (Effect) !                               = missing_effect
	kvp_read                fn (string) !OptionalString                 = missing_kvp
	kvp_exists              fn (string) !bool                           = missing_kvp_exists
	environment             fn (string) OptionalString                  = absent_environment
	file_mode               fn (&Buffer, PredictionMode) PredictionMode = default_file_mode
	build_url               fn (string) !string                         = missing_build_url
	uuid                    fn () string          = missing_uuid
	compress                fn ([]u8, int) !Bytes = missing_compress
	authenticate            fn (&NativeOwners, &NativeOwners, string) !AuthToken = missing_authenticate
	start_http              fn (HttpRequest) !HttpTicket                         = missing_start_http
	poll_http               fn (&HttpTicket) HttpReply               = missing_poll_http
	decode_response         fn (ResponseKind, []u8) !DecodedResponse = missing_decode_response
	parse_usage             fn (&[]Header) !Usage                    = missing_parse_usage
	app_upgrade_url         fn () string = missing_upgrade_url
}

pub struct RelatedFiles implements Owned, IClone {
pub:
	values []RelatedFile
}

pub struct Host implements Owned {
pub mut:
	api                      NativeApi
	settings                 Settings
	user                     UserState
	now_ns                   u64
	app_version              string
	feature_jumps            bool
	app_state_present        bool
	workspaces               []WorkspaceState
	mercury_has_token        bool
	mercury_payment_required bool
	upsell_dismissed         bool
	free_notice_dismissed    bool
	test_build               bool
	strong_globals           NativeOwners
	detached_subscriptions   NativeOwners
}

pub struct CopilotRequest implements Owned {
pub:
	language_server_id u64
	project            NativeOwners
	node_runtime       NativeOwners
	filesystem         NativeOwners
}

fn missing_copilot(_ CopilotRequest) !NativeHandle { return error('missing Copilot::new adapter') }

fn missing_language_server_id(_ u64) u64 {
	panic('missing project::next_language_server_id adapter')
}

fn missing_create(_ NativeKind, _ u64) !NativeHandle {
	return error('missing native resource adapter')
}

fn missing_subscribe(_ SubscriptionRequest) !NativeHandle {
	return error('missing GPUI subscription adapter')
}

fn missing_read_buffer(_ u64) !Buffer { return error('missing language Buffer adapter') }

fn missing_read_project(_ u64) !ProjectSnapshot { return error('missing Project adapter') }

fn missing_related_files(_ u64) !RelatedFiles {
	return error('missing RelatedExcerptStore adapter')
}

fn missing_license(_ u64) !bool { return error('missing LicenseDetectionWatcher adapter') }

fn missing_start_task(_ TaskRequest) !TaskTicket {
	return error('missing sibling asynchronous operation adapter')
}

fn missing_poll_task(_ &TaskTicket) TaskReply {
	return TaskReply{ status: .failed, error_message: 'missing sibling task polling adapter' }
}

fn missing_interpolate(_ &EditPrediction, _ &text.TextSnapshot) EditList {
	panic('missing prediction::interpolate_edits adapter')
}

fn missing_unified_diff(_ string, _ string, _ u32, _ u32) string {
	panic('missing udiff::unified_diff_with_offsets adapter')
}

fn missing_locality(_ &text.TextSnapshot, _ text.Anchor, _ u64) text.ByteRange {
	panic('missing cursor_excerpt locality adapter')
}

fn missing_preview_region(_ &EditPrediction, _ text.AnchorRange) string {
	panic('missing EditPreview result snapshot adapter')
}

fn missing_tree_sitter(_ &text.TextSnapshot, _ text.AnchorRange) u64 {
	panic('missing syntax layer error count adapter')
}

fn missing_kept_rate(_ string, _ string, _ string) KeptRate {
	panic('missing metrics::compute_kept_rate adapter')
}

fn missing_effect(_ Effect) ! { return error('missing GPUI/client/settings effect adapter') }

fn missing_kvp(_ string) !OptionalString { return error('missing KeyValueStore read adapter') }

fn missing_kvp_exists(_ string) !bool { return error('missing KeyValueStore exists adapter') }

fn absent_environment(_ string) OptionalString { return OptionalString{} }

fn default_file_mode(_ &Buffer, mode PredictionMode) PredictionMode { return mode }

fn missing_build_url(_ string) !string { return error('missing client HTTP base URL adapter') }

fn missing_uuid() string { panic('missing UUID v4 adapter') }

fn missing_compress(_ []u8, _ int) !Bytes { return error('missing zstd compression adapter') }

fn missing_authenticate(_ &NativeOwners, _ &NativeOwners, _ string) !AuthToken {
	return error('missing authenticated LLM request adapter')
}

fn missing_start_http(_ HttpRequest) !HttpTicket { return error('missing HTTP transport adapter') }

fn missing_poll_http(_ &HttpTicket) HttpReply {
	return HttpReply{ status: .failed, error_message: 'missing HTTP polling adapter' }
}

fn missing_decode_response(_ ResponseKind, _ []u8) !DecodedResponse {
	return error('missing external response deserializer adapter')
}

fn missing_parse_usage(_ &[]Header) !Usage {
	return error('missing client EditPredictionUsage header adapter')
}

fn missing_upgrade_url() string { panic('missing zed_urls upgrade URL adapter') }

fn emit(mut host Host, effect Effect) { host.api.effect(effect) or {} }

fn log_error(mut host Host, message string) {
	emit(mut host, Effect{ kind: .log_error, text: message })
}

fn notify(mut host Host, store &EditPredictionStore) {
	emit(mut host, Effect{ kind: .notify, target: owner_id(&store.identity) })
}

fn owner_id(owners &NativeOwners) u64 {
	return if owners.values.len > 0 { owners.values[0].id } else { 0 }
}

fn retained(handle &NativeHandle) NativeOwners {
	return NativeOwners{ values: [clone_native(handle)] }
}

fn project_path_equal(a &ProjectPath, b &ProjectPath) bool {
	return a.worktree_id == b.worktree_id && a.path == b.path
}

pub struct TaskTickets implements Owned {
pub:
	values []TaskTicket
}

fn missing_capture_context(_ TaskRequest) !TaskTickets {
	return error('missing data_collection::capture_prediction_context adapter')
}

fn missing_prediction_diff(_ &EditPrediction) OptionalString {
	panic('missing EditPreview unified_diff adapter')
}
