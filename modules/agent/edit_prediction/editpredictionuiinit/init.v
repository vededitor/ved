// Zed crates/edit_prediction_ui/src/edit_prediction_ui.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module editpredictionuiinit

// V UI action IDs replace GPUI TypeId values; the host maps them to
// the existing edit prediction button, context view and modal modules.
pub enum Action {
	// Opens the edit prediction context view.
	open_edit_prediction_context_view
	// Opens the rate completions modal.
	rate_predictions
	reset_onboarding
	open_zed_predict_onboarding
	clear_history
	thumbs_up_active_prediction
	thumbs_down_active_prediction
	next_edit
	previous_edit
}
pub struct WorkspaceServices {
pub:
	project u64
	client u64
	user_store u64
}
pub interface UiHost {
	disable_ai() bool
	has_rate_predictions_flag() bool
	workspace_services(workspace u64) WorkspaceServices
mut:
	hide_action_types(actions &[]Action)
	show_action_types(actions &[]Action)
	observe_new_workspaces()
	observe_settings()
	observe_rate_predictions_flag()
	register_action(workspace u64, action Action)
	register_action_renderer(workspace u64, action Action)
	toggle_rate_predictions_modal(workspace u64)
	split_context_view_right(workspace u64, services WorkspaceServices)
}
pub fn init(mut host UiHost) {
	feature_gate_predict_edits_actions(mut host)
	host.observe_new_workspaces()
}
pub fn register_workspace(workspace u64, mut host UiHost) {
	host.register_action(workspace, .rate_predictions)
	host.register_action_renderer(workspace, .open_edit_prediction_context_view)
}
pub fn dispatch(workspace u64, action Action, mut host UiHost) {
	match action {
		.rate_predictions {
			if host.has_rate_predictions_flag() { host.toggle_rate_predictions_modal(workspace) }
		}
		.open_edit_prediction_context_view {
			services := host.workspace_services(workspace)
			host.split_context_view_right(workspace, services)
		}
		else {}
	}
}
pub fn feature_gate_predict_edits_actions(mut host UiHost) {
	initial := [Action.rate_predictions, .reset_onboarding, .open_zed_predict_onboarding]
	host.hide_action_types(&initial)
	host.observe_settings()
	host.observe_rate_predictions_flag()
}
pub fn settings_changed(mut host UiHost) {
	rate := [Action.rate_predictions]
	if host.disable_ai() {
		all := [Action.rate_predictions, .reset_onboarding, .open_zed_predict_onboarding, .clear_history, .thumbs_up_active_prediction, .thumbs_down_active_prediction, .next_edit, .previous_edit]
		host.hide_action_types(&all)
	} else if host.has_rate_predictions_flag() {
		host.show_action_types(&rate)
	} else {
		host.hide_action_types(&rate)
	}
}
pub fn rate_predictions_flag_changed(value bool, mut host UiHost) {
	if !host.disable_ai() {
		rate := [Action.rate_predictions]
		if value { host.show_action_types(&rate) } else { host.hide_action_types(&rate) }
	}
}
