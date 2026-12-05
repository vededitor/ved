// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

pub enum EditPredictionProvider {
	none
	copilot
	zed
	codestral
	ollama
	open_ai_compatible_api
	mercury
}

pub enum PaletteAction {
	accept_edit_prediction
	accept_next_word_edit_prediction
	accept_next_line_edit_prediction
	show_edit_prediction
	next_edit_prediction
	previous_edit_prediction
	toggle_edit_prediction
	open_zed_predict_onboarding
	manage_skills
	open_skill_creator
	create_skill_from_url
}

pub enum ModelRole {
	default_model
	inline_assistant
	commit_message
	thread_summary
	compaction
}

pub struct ModelSelection implements Owned, IClone {
pub:
	provider string
	model    string
}

pub struct SelectedModel implements Owned, IClone {
pub:
	provider string
	model    string
}

pub struct AgentSettings implements Owned, IClone {
pub:
	enabled                bool
	sidebar_side           SidebarSide
	default_model          []ModelSelection
	inline_assistant_model []ModelSelection
	commit_message_model   []ModelSelection
	thread_summary_model   []ModelSelection
	compaction_model       []ModelSelection
	inline_alternatives    []ModelSelection
}

pub struct RawAgentSettings implements Owned {
pub:
	default_model []ModelSelection
}

pub struct RawUserSettings implements Owned {
pub:
	agent []RawAgentSettings
}

pub enum SettingsObserver {
	palette
	models
}

pub enum RegistryEvent {
	provider_state_changed
	added_provider
	removed_provider
	providers_changed
	other
}

pub struct RegistryObserver implements Copy {}

pub interface SettingsHost {
mut:
	disable_ai() bool
	agent_settings() AgentSettings
	edit_prediction_provider() EditPredictionProvider
	raw_user_settings() []RawUserSettings
	palette_namespace(name &string, visible bool)
	palette_actions(actions &[]PaletteAction, visible bool)
	select_model(role ModelRole, selection &[]SelectedModel)
	select_inline_alternatives(models []SelectedModel)
	set_should_use_fallback(value bool)
	refresh_fallback_model()
	observe_settings(observer SettingsObserver)
	subscribe_models(observer RegistryObserver)
}

const edit_prediction_actions = [PaletteAction.accept_edit_prediction,
	.accept_next_word_edit_prediction, .accept_next_line_edit_prediction, .show_edit_prediction,
	.next_edit_prediction, .previous_edit_prediction, .toggle_edit_prediction]
const onboarding_actions = [PaletteAction.open_zed_predict_onboarding]
const manage_skills_actions = [PaletteAction.manage_skills]
const skill_creator_actions = [PaletteAction.open_skill_creator, .create_skill_from_url]

pub fn update_command_palette_filter(mut host SettingsHost) {
	disable_ai := host.disable_ai()
	settings := host.agent_settings()
	agent_enabled := settings.enabled
	provider := host.edit_prediction_provider()
	if disable_ai {
		for namespace in ['agent', 'agents', 'assistant', 'copilot', 'zed_predict_onboarding',
			'edit_prediction'] {
			host.palette_namespace(&namespace, false)
		}
		host.palette_actions(&edit_prediction_actions, false)
		host.palette_actions(&onboarding_actions, false)
	} else {
		for namespace in ['agent', 'agents', 'assistant'] {
			host.palette_namespace(&namespace, agent_enabled)
		}
		match provider {
			.none {
				for namespace in ['edit_prediction', 'copilot'] {
					host.palette_namespace(&namespace, false)
				}
				host.palette_actions(&edit_prediction_actions, false)
			}
			.copilot {
				for namespace in ['edit_prediction', 'copilot'] {
					host.palette_namespace(&namespace, true)
				}
				host.palette_actions(&edit_prediction_actions, true)
			}
			.zed, .codestral, .ollama, .open_ai_compatible_api, .mercury {
				prediction := 'edit_prediction'
				copilot := 'copilot'
				host.palette_namespace(&prediction, true)
				host.palette_namespace(&copilot, false)
				host.palette_actions(&edit_prediction_actions, true)
			}
		}
		onboarding := 'zed_predict_onboarding'
		multi := 'multi_workspace'
		host.palette_namespace(&onboarding, true)
		host.palette_actions(&onboarding_actions, true)
		host.palette_namespace(&multi, true)
	}
	// Skills are surfaced through the settings UI now, so this command
	// should never appear in the palette.
	host.palette_actions(&manage_skills_actions, false)
	host.palette_actions(&skill_creator_actions, !disable_ai)
}

pub fn init_language_model_settings(mut host SettingsHost) {
	update_active_language_model_from_settings(mut host)
	host.observe_settings(.models)
	host.subscribe_models(RegistryObserver{})
}

pub fn (observer SettingsObserver) changed(mut host SettingsHost) {
	// When settings change, update the command palette filter
	match observer {
		.palette { update_command_palette_filter(mut host) }
		.models { update_active_language_model_from_settings(mut host) }
	}
}

pub fn (_ RegistryObserver) event(event RegistryEvent, mut host SettingsHost) {
	match event {
		.provider_state_changed, .added_provider, .removed_provider, .providers_changed {
			host.refresh_fallback_model()
			update_active_language_model_from_settings(mut host)
		}
		.other {}
	}
}

pub fn to_selected_model(selection &ModelSelection) SelectedModel {
	return SelectedModel{ provider: selection.provider.clone(), model: selection.model.clone() }
}

fn selected_optional(selection &[]ModelSelection) []SelectedModel {
	for item in selection { return [to_selected_model(item)] }
	return []SelectedModel{}
}

pub fn update_active_language_model_from_settings(mut host SettingsHost) {
	settings := host.agent_settings()
	raw := host.raw_user_settings()
	should_use_fallback := raw.len == 0 || raw[0].agent.len == 0 || raw[0].agent[0].default_model.len == 0
	default_model := selected_optional(&settings.default_model)
	inline_assistant := selected_optional(&settings.inline_assistant_model)
	commit_message := selected_optional(&settings.commit_message_model)
	thread_summary := selected_optional(&settings.thread_summary_model)
	compaction := selected_optional(&settings.compaction_model)
	mut alternatives := []SelectedModel{}
	for selection in &settings.inline_alternatives { alternatives << to_selected_model(selection) }
	host.select_model(.default_model, &default_model)
	host.select_model(.inline_assistant, &inline_assistant)
	host.select_model(.commit_message, &commit_message)
	host.select_model(.thread_summary, &thread_summary)
	host.select_model(.compaction, &compaction)
	host.select_inline_alternatives(alternatives)
	host.set_should_use_fallback(should_use_fallback)
}
