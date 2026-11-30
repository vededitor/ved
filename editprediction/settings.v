// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

pub fn jumps_enabled_for_staff() bool { return false }

pub fn action_names() []string { return ['ResetOnboarding', 'ClearHistory'] }

pub fn register_jumps_feature(mut host Host) {
	emit(mut host, Effect{ kind: .register_feature_flag, text: 'edit_prediction_jumps', value: some_string('presence;staff=false') })
}

pub fn try_global(globals &Globals) StoreOwners {
	if globals.stores.len == 0 { return StoreOwners{} }
	return StoreOwners{ values: [globals.stores[0].clone()] }
}

pub fn global(mut globals Globals, client &NativeHandle, user_store &NativeHandle, mut host Host) !StoreRef {
	if globals.stores.len == 0 {
		globals.stores << share_store(new_store(clone_native(client), clone_native(user_store), mut host)!)
	}
	return globals.stores[0].clone()
}

pub fn new_store(client NativeHandle, user_store NativeHandle, mut host Host) !EditPredictionStore {
	identity := host.api.create(.store, 0)!
	token := host.api.create(.llm_token, 0)!
	credentials := host.api.create(.credentials, 0)!
	mercury := host.api.create(.mercury, 0)!
	reject_channel := host.api.create(.channel, 0)!
	settled_channel := host.api.create(.channel, 0)!
	subscription := host.api.subscribe(SubscriptionRequest{ kind: .user_changed, target_user: user_store.id, weak_store: [downgrade_native(&identity)] })!
	return EditPredictionStore{ identity: retained(&identity), client: retained(&client), user_store: retained(&user_store), llm_token: retained(&token), credentials: retained(&credentials), mercury: retained(&mercury), user_store_subscription: retained(&subscription), raw_config: raw_config_from_env(&host.api), legacy_data_collection_enabled: load_legacy_data_collection_enabled(mut host), rejection_worker: RejectionWorker{ channel: retained(&reject_channel), client: retained(&client), token: retained(&token), app_version: host.app_version.clone() }, settlement_worker: SettlementWorker{ channel: retained(&settled_channel), store: [downgrade_native(&identity)], client: retained(&client), token: retained(&token), app_version: host.app_version.clone() } }
}

pub fn raw_config_from_env(api &NativeApi) []Zeta2RawConfig {
	format := api.environment('ZED_ZETA_FORMAT')
	if !format.present { return []Zeta2RawConfig{} }
	parsed := parse_zeta_format(format.value) or { return []Zeta2RawConfig{} }
	return [Zeta2RawConfig{ model_id: api.environment('ZED_ZETA_MODEL'), environment: api.environment('ZED_ZETA_ENVIRONMENT'), format: parsed }]
}

pub fn parse_zeta_format(name string) !string {
	variants := ['V0112MiddleAtEnd', 'V0113Ordered', 'V0114180EditableRegion', 'V0120GitMergeMarkers',
		'V0131GitMergeMarkersPrefix', 'V0211Prefill', 'V0211SeedCoder', 'V0331SeedCoderModelPy',
		'v0226Hashline', 'V0304VariableEdit', 'V0304SeedNoEdits', 'V0306SeedMultiRegions',
		'V0316SeedMultiRegions', 'V0317SeedMultiRegions', 'V0318SeedMultiRegions', 'V0327SingleFile',
		'V0420Diagnostics', 'V0608QwenMultiRegions', 'V0615HashRegions']
	lower := name.to_lower()
	for variant in variants { if variant.to_lower() == lower { return variant.clone() } }
	mut matches := []string{}
	for variant in variants { if variant.to_lower().contains(lower) { matches << variant.clone() } }
	if matches.len == 1 { return matches[0].clone() }
	mut options := ''
	for variant in variants { options += '- ${variant}\n' }
	if matches.len == 0 { return error('`${name}` did not match any of:\n${options}') }
	return error('`${name}` matched more than one of:\n${options}')
}

pub fn set_edit_prediction_model(mut store EditPredictionStore, model EditPredictionModel) {
	store.model = model
}

pub fn set_zeta2_raw_config(mut store EditPredictionStore, configs []Zeta2RawConfig) {
	assert configs.len <= 1
	store.raw_config = configs.clone()
}

pub fn zeta2_raw_config(store &EditPredictionStore) []Zeta2RawConfig {
	return store.raw_config.clone()
}

pub fn back_off_requests_after_timeout(mut store EditPredictionStore, mut host Host) {
	store.request_backoff_until = host.now_ns + request_timeout_backoff_ns
	emit(mut host, Effect{ kind: .log_info, text: 'Backing off edit prediction requests for 10s after Cloud timeout' })
}

pub fn request_backoff_active(mut store EditPredictionStore, now u64) bool {
	if until := store.request_backoff_until {
		if now < until { return true }
		store.request_backoff_until = none
	}
	return false
}

pub fn preferred_experiment(store &EditPredictionStore) OptionalString {
	return store.preferred_experiment.clone()
}

pub fn set_preferred_experiment(mut store EditPredictionStore, value OptionalString) {
	store.preferred_experiment = value
}

pub fn available_experiments(store &EditPredictionStore) []string {
	return store.available_experiments.clone()
}

pub fn active_experiment(store &EditPredictionStore) OptionalString {
	if store.preferred_experiment.present { return store.preferred_experiment.clone() }
	for prediction in store.rateable_predictions {
		if !prediction.model_version.present { continue }
		if prediction.model_version.value.starts_with('zeta2:') {
			return some_string(prediction.model_version.value[6..].clone())
		}
		return OptionalString{}
	}
	return OptionalString{}
}

pub struct Icons implements IClone {
pub:
	active   string
	disabled OptionalString
	up       OptionalString
	down     OptionalString
	error    OptionalString
}

pub fn icons(store &EditPredictionStore, settings &Settings) Icons {
	return match store.model.kind {
		.mercury { Icons{ active: 'Inception' } }
		.zeta {
			Icons{ active: 'ZedPredict', disabled: some_string('ZedPredictDisabled'), up: some_string('ZedPredictUp'), down: some_string('ZedPredictDown'), error: some_string('ZedPredictError') }
		}
		.fim, .sweep_prompt {
			Icons{ active: if settings.provider == .ollama { 'AiOllama' } else { 'AiOpenAiCompat' } }
		}
	}
}

pub fn has_mercury_api_token(host &Host) bool { return host.mercury_has_token }

pub fn mercury_has_payment_required_error(host &Host) bool { return host.mercury_payment_required }

pub fn usage(store &EditPredictionStore, user &UserState) ?Usage {
	if store.model.kind != .zeta || user.usage.len == 0 { return none }
	return user.usage[0]
}

pub fn is_ep_store_provider(provider Provider) bool {
	return provider in [.zed, .mercury, .ollama, .open_ai]
}

pub fn is_data_collection_allowed_by_organization(user &UserState) bool {
	return !user.organization_configuration_present || user.feedback_enabled
}

pub fn is_data_collection_enabled(store &EditPredictionStore, host &Host) bool {
	if !is_data_collection_allowed_by_organization(&host.user) { return false }
	if host.user.staff { return true }
	return match host.settings.data_collection {
		.enabled { true }
		.disabled { false }
		.default_choice { store.legacy_data_collection_enabled }
	}
}

pub fn load_legacy_data_collection_enabled(mut host Host) bool {
	value := host.api.kvp_read(legacy_consent_key) or {
		log_error(mut host, err.msg())
		return false
	}
	return value.present && value.value == 'true'
}

pub fn is_upsell_dismissed(mut host Host) bool {
	legacy := host.api.kvp_read(legacy_consent_key) or {
		log_error(mut host, err.msg())
		OptionalString{}
	}
	if legacy.present { return true }
	upsell := host.api.kvp_read('dismissed-edit-predict-upsell') or {
		log_error(mut host, err.msg())
		OptionalString{}
	}
	return upsell.present
}

pub fn upsell_dismissed(mut host Host) bool { return is_upsell_dismissed(mut host) }

pub fn should_show_upsell_modal(mut host Host) bool { return !is_upsell_dismissed(mut host) }

pub fn zed_edit_predictions_excluded_from_plan(user &UserState, settings &Settings) bool {
	return settings.provider == .zed && user.excluded_from_plan
}

pub fn zed_edit_predictions_off_for_plan(user &UserState, settings &Settings) bool {
	return !settings.provider_explicit && zed_edit_predictions_excluded_from_plan(user, settings)
}

pub fn show_free_plan_edit_predictions_ended_notice_once(mut host Host) {
	has_accepted := host.user.usage.len > 0 && host.user.usage[0].amount > 0
	if host.settings.disable_ai || !has_accepted || !zed_edit_predictions_excluded_from_plan(&host.user, &host.settings) || host.free_notice_dismissed {
		return
	}
	host.free_notice_dismissed = true
	emit(mut host, Effect{ kind: .mark_dismissed, text: 'free-plan-edit-predictions-ended-notice', value: some_string('true') })
	emit(mut host, Effect{ kind: .telemetry, text: 'Free Plan Edit Predictions Ended Notice Shown' })
	emit(mut host, Effect{ kind: .show_notice, text: 'Edit predictions are no longer included in the Free plan. Upgrade to Pro for unlimited edit predictions.', value: some_string('Upgrade'), suppress_button: false })
}

pub enum UserStoreEvent {
	private_user_info_updated
	other
}

pub fn handle_user_store_event(event UserStoreEvent, mut host Host) {
	if event == .private_user_info_updated {
		show_free_plan_edit_predictions_ended_notice_once(mut host)
	}
}

pub fn free_plan_notice_upgrade_clicked(mut host Host) {
	emit(mut host, Effect{ kind: .telemetry, text: 'Upgrade To Pro Clicked', value: some_string('free-plan-edit-predictions-ended') })
	url := host.api.app_upgrade_url()
	emit(mut host, Effect{ kind: .open_url, text: url })
}

pub fn init(mut host Host) ! {
	register_jumps_feature(mut host)
	host.detached_subscriptions.values << host.api.subscribe(SubscriptionRequest{ kind: .workspace_created })!
}

pub fn workspace_created(workspace u64, mut host Host) {
	for action in ['OpenZedPredictOnboarding', 'ResetOnboarding', 'Reinstall'] {
		emit(mut host, Effect{ kind: .register_action, target: workspace, text: action.clone() })
	}
}

pub fn reset_onboarding(mut host Host) {
	host.settings.provider = .none
	host.settings.provider_explicit = true
	emit(mut host, Effect{ kind: .update_provider_setting, text: 'None' })
}

pub fn open_onboarding(workspace u64, mut host Host) {
	emit(mut host, Effect{ kind: .toggle_onboarding, target: workspace })
}

pub fn is_zed_industries_repo(url string) bool {
	for prefix in ['https://github.com/zed-industries/', 'http://github.com/zed-industries/',
		'git@github.com:zed-industries/', 'ssh://git@github.com/zed-industries/'] {
		if url.starts_with(prefix) { return url.len > prefix.len }
	}
	return false
}

pub fn currently_following(project_id u64, host &Host) bool {
	if !host.app_state_present { return false }
	for workspace in host.workspaces {
		if workspace.alive && workspace.project_id == project_id && workspace.active_pane_has_leader {
			return true
		}
	}
	return false
}

pub fn predict_edits_request_trigger_from_editor_trigger(trigger EditorTrigger) Trigger {
	return match trigger {
		.diagnostic_navigation { .diagnostic_navigation }
		.explicit { .explicit }
		.buffer_edit { .buffer_edit }
		.lsp_completion_accepted { .lsp_completion_accepted }
		.prediction_accepted { .prediction_accepted }
		.prediction_partially_accepted { .prediction_partially_accepted }
		.editor_created { .editor_created }
		.provider_changed { .provider_changed }
		.user_info_changed { .user_info_changed }
		.vim_mode_changed { .vim_mode_changed }
		.settings_changed { .settings_changed }
		.other { .other }
	}
}
