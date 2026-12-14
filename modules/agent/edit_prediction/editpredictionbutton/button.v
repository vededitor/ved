// SPDX-License-Identifier: GPL-3.0-or-later
module editpredictionbutton

import sync.arc

pub fn new_button(host arc.Arc[Backend], project_owner &arc.Arc[Project], mut runtime Runtime) EditPredictionButton {
	mut result := EditPredictionButton{ backend: host, project: project_owner.downgrade() }
	if runtime.store.exists {
		copilot := result.backend.get().start_copilot(project_owner.get().id) or {
			runtime.errors << err.msg()
			CopilotStart{}
		}
		if id := copilot.id { result.observe('copilot', id, mut runtime) }
	}
	result.observe('SettingsStore', 0, mut runtime)
	result.observe('EditPredictionStore', 0, mut runtime)
	result.observe('UserStore', 0, mut runtime)
	load_provider_credentials(&result.backend, mut runtime)
	for source in ['mercury_api_token', 'open_ai_compatible_api_token', 'codestral_api_key'] {
		result.observe(source, 0, mut runtime)
	}
	return result
}

fn (mut button EditPredictionButton) observe(source string, target u64, mut runtime Runtime) {
	lease := button.backend.get().observe(&ObserveRequest{ source: source, target: target }) or {
		runtime.errors << err.msg()
		return
	}
	button.subscriptions << lease
}

pub fn (button &EditPredictionButton) observed_change(source &string, mut runtime Runtime) {
	if *source == 'SettingsStore' { load_provider_credentials(&button.backend, mut runtime) }
	notify(&button.backend, mut runtime)
}

fn (button &EditPredictionButton) icons() Icons {
	snapshot := button.selection.clone()
	owned := snapshot.delegate
	if delegate := owned { return delegate.icons.clone() }
	return Icons{}
}

pub fn (button &EditPredictionButton) render(runtime &Runtime) ButtonRender {
	// Return empty div if AI is disabled
	if runtime.settings.disable_ai || !runtime.settings.button {
		return ButtonRender{ hidden: true }
	}
	p := runtime.settings.provider
	match p {
		.none { return ButtonRender{ hidden: true } }
		.copilot {
			if !runtime.store.exists || runtime.store.copilot_status == .unavailable {
				return ButtonRender{ hidden: true }
			}
			project_owner := button.project.upgrade() or { return ButtonRender{ hidden: true } }
			_ = project_owner.get().id
			enabled := button.editor_enabled or { false }
			status := runtime.store.copilot_status
			icon := if status == .error {
				'CopilotError'
			} else if status == .authorized {
				if enabled { 'Copilot' } else { 'CopilotDisabled' }
			} else {
				'CopilotInit'
			}
			if status == .error {
				return ButtonRender{ id: 'copilot-error', icon: icon, small_icon: true, aria_label: 'GitHub Copilot', tooltip: 'GitHub Copilot Edit Predictions', tooltip_action: true, action: Action{ kind: .copilot_error, value: runtime.store.copilot_error.clone() } }
			}
			return ButtonRender{ id: 'copilot-icon', icon: icon, aria_label: 'GitHub Copilot', tooltip: 'GitHub Copilot Edit Predictions', tooltip_action: true, anchor: 'BottomRight', menu_provider: p, open_telemetry: 'copilot' }
		}
		.codestral {
			enabled := button.editor_enabled or { true }
			key := runtime.store.codestral_key
			return ButtonRender{
				id:               'codestral-icon'
				icon:             'AiMistral'
				square:           true
				aria_label:       'Edit Prediction'
				tooltip:          'Edit Prediction'
				tooltip_action:   true
				tooltip_meta:     if key {
					'Powered by Codestral'
				} else {
					'Missing API key for Codestral'
				}
				indicator:        if !key {
					.error
				} else if !enabled {
					.ignored
				} else {
					Color.none
				}
				indicator_border: 'status_bar_background'
				anchor:           'BottomRight'
				menu_provider:    p
				open_telemetry:   'codestral'
			}
		}
		.open_ai_compatible_api {
			enabled := button.editor_enabled or { true }
			return ButtonRender{
				id:               'openai-compatible-api-icon'
				icon:             'AiOpenAiCompat'
				square:           true
				aria_label:       'Edit Prediction'
				indicator:        if enabled {
					Color.none
				} else {
					.ignored
				}
				indicator_border: 'status_bar_background'
				anchor:           'BottomRight'
				menu_provider:    p
			}
		}
		.ollama {
			enabled := button.editor_enabled or { true }
			mut meta := 'Ollama model not configured — configure a model before use'
			settings_snapshot := runtime.settings.clone()
			model_option := settings_snapshot.ollama_model
			if model := model_option {
				if rust_trim(&model).len > 0 { meta = 'Powered by Ollama (${model})' }
			}
			return ButtonRender{
				id:               'ollama-icon'
				icon:             'AiOllama'
				square:           true
				aria_label:       'Edit Prediction'
				tooltip:          'Edit Prediction'
				tooltip_action:   true
				tooltip_meta:     meta
				indicator:        if enabled {
					Color.none
				} else {
					.ignored
				}
				indicator_border: 'status_bar_background'
				anchor:           'BottomRight'
				menu_provider:    p
			}
		}
		.zed, .mercury {
			if runtime.user.off_for_plan { return ButtonRender{ hidden: true } }
			enabled := button.editor_enabled or { true }
			icons := button.icons()
			icon := if enabled { icons.base.clone() } else { icons.disabled.clone() }
			missing := p == .mercury && runtime.store.exists && !runtime.store.mercury_key
			payment := p == .mercury && runtime.store.exists && runtime.store.mercury_payment_required
			base_meta := if p == .mercury {
				if missing {
					'Missing API key for Mercury'
				} else if payment {
					'Mercury free tier limit reached'
				} else {
					'Powered by Mercury'
				}
			} else {
				'Powered by Zeta'
			}
			if runtime.upsell_modal {
				return ButtonRender{
					id:               'zed-predict-pending-button'
					icon:             icon
					square:           true
					aria_label:       'Edit Predictions'
					indicator:        .muted
					indicator_border: 'status_bar_background'
					tooltip:          'Edit Predictions'
					tooltip_meta:     if runtime.user.signed_in {
						'Choose a Plan'
					} else {
						'Configure a Provider'
					}
					action:           Action{ kind: .onboarding }
				}
			}
			selection_snapshot := button.selection.clone()
			delegate_option := selection_snapshot.delegate
			mut over_limit := false
			mut refreshing := false
			if delegate := delegate_option {
				if usage := delegate.usage { over_limit = usage.over_limit() }
				refreshing = delegate.refreshing
			}
			no_subscription := p == .zed && runtime.user.no_active_subscription
			needs_sign_in := p == .zed && !runtime.user.signed_in
			unavailable := missing || payment || no_subscription || needs_sign_in
			indicator := if missing || payment || no_subscription {
				Color.error
			} else if runtime.user.excluded_from_plan {
				Color.muted
			} else if enabled && (!button.editor_show_predictions || over_limit) {
				if over_limit { Color.error } else { Color.muted }
			} else {
				Color.none
			}
			description := if !enabled {
				'Disabled For This File'
			} else if needs_sign_in {
				'Sign In Or Configure a Provider'
			} else if no_subscription {
				'This organization has no active subscription'
			} else if runtime.user.excluded_from_plan {
				'Configure a Provider'
			} else if unavailable || button.editor_show_predictions {
				base_meta
			} else {
				'Enable to Use'
			}
			return ButtonRender{
				id:               'zed-predict-pending-button'
				icon:             icon
				square:           true
				aria_label:       'Edit Prediction'
				indicator:        indicator
				indicator_border: 'status_bar_background'
				tooltip:          if runtime.popover_deployed {
					''
				} else {
					'Edit Prediction'
				}
				tooltip_meta:     if runtime.popover_deployed { '' } else { description }
				tooltip_action:   !runtime.popover_deployed
				menu_provider:    p
				anchor:           'BottomRight'
				open_telemetry:   if p == .zed {
					'zed'
				} else {
					'unknown'
				}
				animation:        if refreshing {
					?Animation(Animation{ duration_seconds: 2, min_alpha: 0.2, max_alpha: 1, repeat: true })
				} else {
					none
				}
			}
		}
	}
}

pub fn (mut button EditPredictionButton) update_enabled(editor &EditorSnapshot, mut runtime Runtime) {
	editor_snapshot := editor.clone()
	owned_file := editor_snapshot.file
	button.editor_enabled = if file := owned_file { file.enabled } else { true }
	button.editor_show_predictions = editor.show_predictions
	snapshot := editor.clone()
	button.selection = SelectionContext{ delegate: snapshot.delegate, language: snapshot.language, file: snapshot.file }
	button.editor_focus_handle = editor.focus_id
	notify(&button.backend, mut runtime)
}

pub fn (mut button EditPredictionButton) set_active_pane_item(editor ?EditorSnapshot, mut runtime Runtime) {
	if active := editor {
		button.editor_subscription.clear()
		lease := button.backend.get().observe(&ObserveRequest{ source: 'editor', target: active.id }) or {
			runtime.errors << err.msg()
			button.editor_id = active.id
			button.update_enabled(&active, mut runtime)
			notify(&button.backend, mut runtime)
			return
		}
		button.editor_subscription << lease
		button.editor_id = active.id
		button.update_enabled(&active, mut runtime)
	} else {
		snapshot := button.selection.clone()
		button.selection = SelectionContext{ file: snapshot.file, delegate: snapshot.delegate }
		button.editor_subscription.clear()
		button.editor_id = none
		button.editor_enabled = none
	}
	notify(&button.backend, mut runtime)
}

pub fn hide_setting(mut settings Settings) { settings.button = false }

pub fn (button &EditPredictionButton) menu(provider Provider, mut runtime Runtime) ?Menu {
	if provider == .copilot {
		if !runtime.store.exists || runtime.store.copilot_status == .unavailable { return none }
		owner := button.project.upgrade() or { return none }
		_ = owner.get().id
		if runtime.store.copilot_status == .authorized {
			return button.build_copilot_context_menu(runtime)
		}
		return button.build_copilot_start_menu(runtime)
	}
	if provider == .codestral { return button.build_codestral_context_menu(runtime) }
	return button.build_edit_prediction_context_menu(provider, mut runtime)
}

pub fn (button &EditPredictionButton) opened(provider &string, mut runtime Runtime) {
	emit_edit_prediction_menu_opened(provider, button.selection.clone(), &button.project, &button.backend, mut runtime)
}
