// SPDX-License-Identifier: GPL-3.0-or-later
module editpredictionbutton

fn (button &EditPredictionButton) empty_menu() Menu {
	return Menu{ backend: button.backend.clone(), project: button.project.clone() }
}

fn separator() MenuItem { return MenuItem{ kind: .separator } }

fn header(title string) MenuItem { return MenuItem{ kind: .header, title: title } }

fn entry(title string, action Action) MenuItem { return MenuItem{ title: title, action: action } }

fn unavailable_item(title string) MenuItem { return MenuItem{ title: title, disabled: true } }

pub fn (provider Provider) display_name() ?string {
	return match provider {
		.none { none }
		.zed { 'Zed AI' }
		.copilot { 'GitHub Copilot' }
		.codestral { 'Codestral' }
		.mercury { 'Mercury' }
		.ollama { 'Ollama' }
		.open_ai_compatible_api { 'OpenAI-Compatible API' }
	}
}

pub fn (button &EditPredictionButton) add_provider_switching_section(mut menu Menu, current Provider, runtime &Runtime) {
	providers := get_available_providers(runtime)
	if providers.len > 0 {
		menu.items << separator()
		menu.items << header('Providers')
		for provider in providers {
			if provider == .none { continue }
			name := provider.display_name() or { continue }
			disabled := provider == .zed && runtime.user.organization_disables_zed
			// Zed stays selected in settings, but checking it would imply predictions are
			// working when the user still needs to sign in or upgrade.
			unavailable := provider == .zed && (!runtime.user.signed_in || runtime.user.excluded_from_plan)
			menu.items << MenuItem{
				title:         name
				checked:       provider == current && !disabled && !unavailable
				disabled:      disabled
				documentation: if disabled {
					'Edit predictions are disabled for this organization.'
				} else {
					''
				}
				action:        Action{ kind: .set_provider, provider: provider }
			}
		}
	}
}

pub fn (button &EditPredictionButton) add_configure_providers_item(mut menu Menu) {
	menu.items << separator()
	menu.items << MenuItem{ title: 'Configure Providers', icon: 'Settings', color: .muted, action: Action{ kind: .configure_providers } }
}

pub fn (button &EditPredictionButton) build_copilot_start_menu(runtime &Runtime) Menu {
	mut menu := button.empty_menu()
	defer { menu.drop() }
	menu.items << entry('Sign In to Copilot Edit Predictions', Action{ kind: .sign_in_copilot })
	menu.items << entry('Disable Copilot Edit Predictions', Action{ kind: .disable_copilot })
	button.add_provider_switching_section(mut menu, .copilot, runtime)
	button.add_configure_providers_item(mut menu)
	return menu.clone()
}

pub fn (button &EditPredictionButton) build_language_settings_menu(mut menu Menu, runtime &Runtime) {
	menu.items << header('Show Edit Predictions For')
	language_snapshot := button.selection.clone()
	language_option := language_snapshot.language
	mut language_enabled := true
	mut language_name := ''
	mut has_language := false
	if language := language_option {
		language_enabled = if language.name in runtime.settings.languages {
			runtime.settings.languages[language.name]
		} else {
			runtime.settings.globally_enabled
		}
		language_name = language.name.clone()
		has_language = true
	}
	if focus := button.editor_focus_handle {
		menu.items << MenuItem{
			title:         'This Buffer'
			checked:       button.editor_show_predictions
			disabled:      has_language && !language_enabled
			documentation: if has_language && !language_enabled {
				'Edit predictions are disabled for ${language_name}'
			} else {
				''
			}
			action:        Action{ kind: .toggle_buffer, focus_id: focus }
		}
	}
	if has_language {
		menu.items << MenuItem{ title: language_name.clone(), checked: language_enabled, action: Action{ kind: .toggle_language, language: language_name.clone(), enabled: !language_enabled } }
	}
	menu.items << MenuItem{ title: 'All Files', checked: runtime.settings.globally_enabled, action: Action{ kind: .toggle_all } }
	menu.items << separator()
	menu.items << header('Display Modes')
	menu.items << MenuItem{ title: 'Eager', checked: runtime.settings.mode == .eager, documentation: 'Display predictions inline when there are no language server completions available.', action: Action{ kind: .set_mode, mode: .eager } }
	menu.items << MenuItem{ title: 'Subtle', checked: runtime.settings.mode == .subtle, documentation: 'Display predictions inline only when holding a modifier key (${runtime.alt_key} by default).', action: Action{ kind: .set_mode, mode: .subtle } }
	menu.items << separator()
	menu.items << header('Privacy')
	delegate_snapshot := button.selection.clone()
	delegate_option := delegate_snapshot.delegate
	if runtime.settings.provider == .zed {
		if delegate := delegate_option {
			data := delegate.data
			if data.supported {
				message := if data.project_open_source {
					if data.enabled {
						"Project identified as open source, and you're sharing data."
					} else {
						"Project identified as open source, but you're not sharing data."
					}
				} else {
					if data.enabled {
						'Project not identified as open source. No data captured.'
					} else {
						'Project not identified as open source, and setting turned off.'
					}
				}
				menu.items << MenuItem{
					title:                'Training Data Collection'
					checked:              data.enabled
					icon:                 'Check'
					color:                if data.project_open_source && data.enabled {
						.success
					} else {
						.accent
					}
					disabled:             !data.can_toggle
					documentation:        'Help us improve our open dataset model by sharing data from open source repositories. Zed must detect a license file in your repo for this setting to take effect. Files with sensitive data and secrets are excluded by default.'
					documentation_status: message
					documentation_icon:   if data.project_open_source && data.enabled {
						'Check'
					} else {
						'Close'
					}
					documentation_color:  if data.project_open_source && data.enabled {
						.success
					} else {
						.muted
					}
					action:               Action{ kind: .toggle_data, delegate_id: delegate.id, enabled: data.enabled }
				}
				if data.enabled && !data.project_open_source {
					menu.items << MenuItem{ title: 'No data captured.', disabled: true, icon: 'Close', color: .error, compact: true }
				}
			}
		}
	}
	menu.items << MenuItem{ title: 'Configure Excluded Files', icon: 'Lock', color: .muted, documentation: 'Open your settings to add sensitive paths for which Zed will never predict edits.', action: Action{ kind: .configure_excluded } }
	menu.items << MenuItem{ title: 'View Docs', icon: 'FileGeneric', color: .muted, action: Action{ kind: .view_privacy } }
	if !(button.editor_enabled or { true }) {
		icons := button.icons()
		menu.items << MenuItem{ title: 'This file is excluded.', disabled: true, icon: icons.disabled.clone(), compact: true }
	}
	if focus := button.editor_focus_handle {
		menu.items << separator()
		menu.items << header('Actions')
		menu.items << MenuItem{ title: 'Predict Edit at Cursor', disabled: runtime.settings.provider == .zed && runtime.user.no_active_subscription, action: Action{ kind: .predict_at_cursor, focus_id: focus } }
		menu.context = focus
		if runtime.rate_predictions_flag {
			menu.items << entry('Rate Predictions', Action{ kind: .rate_predictions, focus_id: focus })
		}
	}
}

pub fn (button &EditPredictionButton) build_copilot_context_menu(runtime &Runtime) Menu {
	mut menu := button.empty_menu()
	defer { menu.drop() }
	button.build_language_settings_menu(mut menu, runtime)
	button.add_provider_switching_section(mut menu, .copilot, runtime)
	button.add_configure_providers_item(mut menu)
	next_edits := runtime.settings.copilot_next_edits or { true }
	menu.items << separator()
	menu.items << MenuItem{ title: 'Copilot: Next Edit Suggestions', checked: next_edits, action: Action{ kind: .copilot_next_edits, enabled: !next_edits } }
	menu.items << separator()
	settings_snapshot := runtime.settings.clone()
	menu.items << entry('Go to Copilot Settings', Action{ kind: .open_url, value: copilot_settings_url(settings_snapshot.enterprise_uri) })
	menu.items << entry('Sign Out', Action{ kind: .sign_out_copilot })
	return menu.clone()
}

pub fn (button &EditPredictionButton) build_codestral_context_menu(runtime &Runtime) Menu {
	mut menu := button.empty_menu()
	defer { menu.drop() }
	button.build_language_settings_menu(mut menu, runtime)
	button.add_provider_switching_section(mut menu, .codestral, runtime)
	button.add_configure_providers_item(mut menu)
	return menu.clone()
}

pub fn (button &EditPredictionButton) build_edit_prediction_context_menu(provider Provider, mut runtime Runtime) Menu {
	mut menu := button.empty_menu()
	defer { menu.drop() }
	needs_sign_in := !runtime.user.signed_in && provider in [.none, .zed]
	if needs_sign_in {
		menu.items << MenuItem{ kind: .custom, title: 'Edit Prediction', documentation: 'Suggestions at every keystroke, powered by Zeta, our open-source, open-data model. Included with Zed Pro and the Pro trial.', icon: 'zeta-tab-animation' }
		menu.items << separator()
		menu.items << entry('Sign In', Action{ kind: .sign_in_zed })
		menu.items << entry('Learn More', Action{ kind: .learn_more, value: runtime.prediction_docs_url.clone() })
		menu.items << separator()
	} else {
		if provider == .mercury && runtime.store.exists && runtime.store.mercury_payment_required {
			menu.items << header('Mercury')
			menu.items << unavailable_item('Free tier limit reached')
			menu.items << unavailable_item('Upgrade to a paid plan to continue using the service')
			menu.items << separator()
		}
		delegate_snapshot := button.selection.clone()
		delegate_option := delegate_snapshot.delegate
		mut usage_values := []Usage{}
		if delegate := delegate_option {
			if usage := delegate.usage { usage_values << usage }
		}
		if provider == .zed && runtime.user.no_active_subscription {
			menu.items << header('Zed AI')
			menu.items << unavailable_item('This organization has no active subscription')
			menu.items << unavailable_item('Switch organizations or configure another provider to use edit predictions')
			menu.items << separator()
		} else if runtime.user.excluded_from_plan {
			menu.items << MenuItem{ kind: .custom, title: "Zed's edit predictions not included in the Free plan.", compact: true, color: .muted, action: Action{ kind: .open_url, value: runtime.upgrade_url.clone() } }
			menu.items << entry('Upgrade to Pro', Action{ kind: .upgrade_excluded })
			menu.items << separator()
		} else if usage_values.len > 0 {
			usage := usage_values[0]
			menu.items << header('Usage')
			if limit := usage.limit {
				menu.items << MenuItem{ kind: .custom, title: '${usage.amount} / ${limit}', usage_percent: (f32(usage.amount) / f32(limit)) * 100, compact: true, color: .muted, action: Action{ kind: .account } }
			} else {
				menu.items << MenuItem{ kind: .custom, title: '${usage.amount} / ∞', compact: true, color: .muted, action: Action{ kind: .account } }
			}
			if usage.over_limit() {
				menu.items << entry('Subscribe to increase your limit', Action{ kind: .subscribe_limit })
			}
			menu.items << separator()
		} else if runtime.user.account_too_young {
			menu.items << MenuItem{ kind: .custom, title: 'Your GitHub account is less than 30 days old.', compact: true, color: .warning, action: Action{ kind: .account } }
			menu.items << entry('Upgrade to Zed Pro or contact us.', Action{ kind: .upgrade_age })
			menu.items << separator()
		} else if runtime.user.overdue_invoices {
			menu.items << MenuItem{ kind: .custom, title: 'You have an outstanding invoice', compact: true, color: .warning, action: Action{ kind: .account } }
			menu.items << entry('Check your payment status or contact us at billing-support@zed.dev to continue using this feature.', Action{ kind: .account })
			menu.items << separator()
		}
	}
	if !needs_sign_in { button.build_language_settings_menu(mut menu, runtime) }
	button.add_provider_switching_section(mut menu, provider, runtime)
	if runtime.store.staff && runtime.store.exists {
		perform(&button.backend, Operation{ kind: .refresh_experiments }, mut runtime)
		store_snapshot := runtime.store.clone()
		preferred := store_snapshot.preferred_experiment
		active := store_snapshot.active_experiment
		mut experiments := []MenuItem{}
		experiments << MenuItem{ title: 'Default', checked: preferred == none, action: Action{ kind: .experiment } }
		for experiment in runtime.store.experiments {
			experiments << MenuItem{ title: experiment.clone(), checked: active == ?string(experiment) || preferred == ?string(experiment), action: Action{ kind: .experiment, value: experiment.clone() } }
		}
		menu.items << separator()
		menu.items << MenuItem{ kind: .submenu, title: 'Experiment', children: experiments }
	}
	button.add_configure_providers_item(mut menu)
	return menu.clone()
}
