// SPDX-License-Identifier: Apache-2.0
module cloudllmclient

pub const zed_version_header_name = 'x-zed-version'
pub const preferred_experiment_header_name = 'x-zed-preferred-experiment'
pub const expired_llm_token_header_name = 'x-zed-expired-token'
pub const outdated_llm_token_header_name = 'x-zed-outdated-token'
pub const edit_predictions_usage_limit_header_name = 'x-zed-edit-predictions-usage-limit'
pub const edit_predictions_usage_amount_header_name = 'x-zed-edit-predictions-usage-amount'
pub const edit_predictions_resource_header_value = 'edit_predictions'
pub const minimum_required_version_header_name = 'x-zed-minimum-required-version'
pub const client_supports_status_messages_header_name = 'x-zed-client-supports-status-messages'
pub const client_supports_status_stream_ended_header_name = 'x-zed-client-supports-stream-ended-request-completion-status'
pub const server_supports_status_messages_header_name = 'x-zed-server-supports-status-messages'
pub const client_supports_x_ai_header_name = 'x-zed-client-supports-x-ai'
pub const max_edit_prediction_rejections_per_request = 100

pub enum LanguageModelProvider {
	anthropic
	open_ai
	google
	x_ai
}

pub enum PredictEditsRequestTrigger {
	testing @[json: 'Testing']
	diagnostics @[json: 'Diagnostics']
	diagnostic_navigation @[json: 'DiagnosticNavigation']
	cli @[json: 'Cli']
	explicit @[json: 'Explicit']
	buffer_edit @[json: 'BufferEdit']
	lsp_completion_accepted @[json: 'LSPCompletionAccepted']
	prediction_accepted @[json: 'PredictionAccepted']
	prediction_partially_accepted @[json: 'PredictionPartiallyAccepted']
	editor_created @[json: 'EditorCreated']
	provider_changed @[json: 'ProviderChanged']
	user_info_changed @[json: 'UserInfoChanged']
	vim_mode_changed @[json: 'VimModeChanged']
	settings_changed @[json: 'SettingsChanged']
	other @[json: 'Other']
}

pub enum EditPredictionRejectReason {
	canceled @[json: 'Canceled']
	empty @[json: 'Empty']
	interpolated_empty @[json: 'InterpolatedEmpty']
	interpolate_failed @[json: 'InterpolateFailed']
	patch_apply_failed @[json: 'PatchApplyFailed']
	replaced @[json: 'Replaced']
	current_preferred @[json: 'CurrentPreferred']
	discarded @[json: 'Discarded']
	rejected @[json: 'Rejected']
}
