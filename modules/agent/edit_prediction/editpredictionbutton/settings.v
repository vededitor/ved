// SPDX-License-Identifier: GPL-3.0-or-later
module editpredictionbutton

import math
import sync.arc
import modules.settings.settingsjson

pub const privacy_docs = 'https://zed.dev/docs/ai/privacy-and-security'

pub fn initialize_disabled_globs_setting(mut settings Settings) {
	if settings.disabled_globs == none { settings.disabled_globs = ['...'] }
}

fn is_rust_whitespace(ch rune) bool {
	return ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)
}

fn trimmed_range(text &string) ByteRange {
	chars := text.runes()
	mut left := 0
	for left < chars.len && is_rust_whitespace(chars[left]) { left++ }
	mut right := chars.len
	for right > left && is_rust_whitespace(chars[right - 1]) { right-- }
	mut start := 0
	mut end := 0
	for i, ch in chars {
		if i < left { start += ch.length_in_bytes() }
		if i < right { end += ch.length_in_bytes() }
	}
	return ByteRange{ start: start, end: end }
}

fn rust_trim(text &string) string {
	r := trimmed_range(text)
	return text[r.start..r.end].clone()
}

pub fn disabled_globs_content_range(text &string) ?ByteRange {
	path := ['edit_predictions', 'disabled_globs']
	r := settingsjson.find_value_range_in_json_text(text, &path) or { return none }
	if r.start < 0 || r.end > text.len || r.end - r.start < 2 || (*text)[r.start] != `[` || (*text)[r.end - 1] != `]` {
		return none
	}
	content := text[r.start + 1..r.end - 1].clone()
	trim := trimmed_range(&content)
	return ByteRange{ start: r.start + 1 + trim.start, end: r.start + 1 + trim.end }
}

pub struct OpenSettingsTask implements Owned {
pub:
	backend arc.Arc[Backend]
	job     Lease
pub mut:
	completed bool
}

pub fn open_disabled_globs_setting_in_editor(host arc.Arc[Backend], workspace_id u64) !OpenSettingsTask {
	lease := host.get().open_settings(workspace_id)!
	return OpenSettingsTask{ backend: host, job: lease }
}

// Polling preserves the source await boundary and keeps the native job owner alive.
pub fn (mut task OpenSettingsTask) poll(mut runtime Runtime) !bool {
	if task.completed { return true }
	result := task.backend.get().poll_settings(&task.job.id)!
	if !result.pending {
		document := result.document.clone()
		edits := task.backend.get().initialize_globs_edits(&document.text) or {
			runtime.errors << err.msg()
			task.completed = true
			return true
		}
		updated := if edits.len > 0 {
			task.backend.get().edit_document(&document, &edits)!
		} else {
			document.clone()
		}
		if range := disabled_globs_content_range(&updated.text) {
			task.backend.get().perform(&Operation{ kind: .select_range, target: updated.id, range: range, text: 'newest-autoscroll' })!
		}
		task.completed = true
		return true
	}
	return false
}

fn save_settings(host &arc.Arc[Backend], settings Settings, path string, mut runtime Runtime) {
	host.get().perform(&Operation{ kind: .write_settings, text: path, settings: settings.clone() }) or {
		runtime.errors << err.msg()
		return
	}
	runtime.settings = settings
}

pub fn set_completion_provider(host &arc.Arc[Backend], provider Provider, mut runtime Runtime) {
	mut settings := runtime.settings.clone()
	settings.provider = provider
	save_settings(host, settings, 'edit_predictions.provider', mut runtime)
}

pub fn get_available_providers(runtime &Runtime) []Provider {
	mut providers := [Provider.zed]
	if runtime.store.copilot_authenticated { providers << Provider.copilot }
	if runtime.store.codestral_key { providers << Provider.codestral }
	if runtime.settings.ollama_model != none { providers << Provider.ollama }
	if runtime.settings.open_ai_configured { providers << Provider.open_ai_compatible_api }
	if runtime.store.mercury_key { providers << Provider.mercury }
	return providers
}

pub fn toggle_show_edit_predictions_for_language(host &arc.Arc[Backend], language &string, mut runtime Runtime) {
	current := if *language in runtime.settings.languages {
		runtime.settings.languages[*language]
	} else {
		runtime.settings.globally_enabled
	}
	mut settings := runtime.settings.clone()
	settings.languages[language.clone()] = !current
	save_settings(host, settings, 'languages.${*language}.show_edit_predictions', mut runtime)
}

pub fn hide_copilot(host &arc.Arc[Backend], mut runtime Runtime) {
	set_completion_provider(host, .none, mut runtime)
}

pub fn toggle_edit_prediction_mode(host &arc.Arc[Backend], mode Mode, mut runtime Runtime) {
	if runtime.settings.mode == mode { return }
	mut settings := runtime.settings.clone()
	settings.mode = mode
	save_settings(host, settings, 'edit_predictions.mode', mut runtime)
}

pub fn render_zeta_tab_animation(delta f32) TabAnimation {
	mut left := []f32{}
	mut right := []f32{}
	for inverted in [true, false] {
		for n in 0 .. 5 {
			offset := if inverted { f32(0.2) * (4 - f32(n)) } else { f32(0.2) * f32(n) }
			phase := f32(math.fmod(delta - offset + 1, 1))
			pulse := if phase < 0.6 {
				f32(1) - f32(math.abs(0.5 - phase / 0.6)) * 2
			} else {
				f32(0)
			}
			eased := if pulse < 0.5 {
				2 * pulse * pulse
			} else {
				x := -2 * pulse + 2
				f32(1) - x * x / 2
			}
			opacity := f32(0.1) + f32(0.5) * eased
			if inverted { left << opacity } else { right << opacity }
		}
	}
	return TabAnimation{ left: left, right: right, icon: 'ZedPredict' }
}

fn file_extension(name &string) ?string {
	mut basename := name.clone()
	$if windows {
		basename = basename.replace('\\', '/')
	}
	parts := basename.split('/')
	last := parts.last()
	if last == '.' || last == '..' { return none }
	dot := last.last_index('.') or { return none }
	if dot == 0 { return none }
	return last[dot + 1..].clone()
}

pub fn emit_edit_prediction_menu_opened(provider &string, context SelectionContext, project_owner &arc.Weak[Project], host &arc.Arc[Backend], mut runtime Runtime) {
	mut fields := {
		'name':     'Edit Predictions'
		'provider': provider.clone()
	}
	owned_file := context.file
	if f := owned_file {
		if extension := file_extension(&f.name) { fields['file_extension'] = extension }
	}
	owned_language := context.language
	mut enabled := runtime.settings.globally_enabled
	if l := owned_language {
		enabled = if l.name in runtime.settings.languages {
			runtime.settings.languages[l.name]
		} else {
			runtime.settings.globally_enabled
		}
	}
	fields['edit_predictions_enabled_for_language'] = enabled.str()
	mut via_ssh := false
	if p := project_owner.upgrade() { via_ssh = p.get().via_ssh }
	fields['is_via_ssh'] = via_ssh.str()
	telemetry(host, 'Toolbar Menu Opened', fields, mut runtime)
}

pub fn load_provider_credentials(host &arc.Arc[Backend], mut runtime Runtime) {
	for provider in [Provider.mercury, Provider.open_ai_compatible_api, Provider.codestral] {
		perform(host, Operation{ kind: .load_credentials, provider: provider }, mut runtime)
	}
}

pub fn copilot_settings_url(enterprise_uri ?string) string {
	if uri := enterprise_uri { return uri.trim_right('/') + '/settings/copilot' }
	return 'https://github.com/settings/copilot'
}

// Toggles the edit prediction menu.
pub fn (menu &Menu) activate(action &Action, mut runtime Runtime) ![]OpenSettingsTask {
	host := &menu.backend
	match action.kind {
		.none {}
		.configure_providers {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action': 'configure_providers'
			}, mut runtime)
			perform(host, Operation{
				kind:   .dispatch_action
				text:   'OpenSettingsAt'
				values: {
					'path': 'edit_predictions.providers'
				}
			}, mut runtime)
		}
		.sign_in_copilot {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action':   'sign_in'
				'provider': 'copilot'
			}, mut runtime)
			if runtime.store.exists {
				if p := menu.project.upgrade() {
					copilot := host.get().start_copilot(p.get().id)!
					if id := copilot.id {
						perform(host, Operation{ kind: .sign_in_copilot, target: id }, mut runtime)
					}
				}
			}
		}
		.disable_copilot {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action':   'disable_provider'
				'provider': 'copilot'
			}, mut runtime)
			hide_copilot(host, mut runtime)
		}
		.set_provider { set_completion_provider(host, action.provider, mut runtime) }
		.toggle_buffer {
			perform(host, Operation{ kind: .dispatch_action, target: action.focus_id, text: 'editor.ToggleEditPrediction' }, mut runtime)
		}
		.toggle_language {
			telemetry(host, 'Edit Prediction Setting Changed', {
				'setting':  'language'
				'language': action.language.clone()
				'enabled':  action.enabled.str()
			}, mut runtime)
			toggle_show_edit_predictions_for_language(host, &action.language, mut runtime)
		}
		.toggle_all {
			perform(host, Operation{ kind: .dispatch_action, text: 'workspace.ToggleEditPrediction' }, mut runtime)
		}
		.set_mode {
			telemetry(host, 'Edit Prediction Setting Changed', {
				'setting': 'mode'
				'value':   action.mode.str()
			}, mut runtime)
			toggle_edit_prediction_mode(host, action.mode, mut runtime)
		}
		.toggle_data {
			perform(host, Operation{ kind: .toggle_data, target: action.delegate_id }, mut runtime)
			telemetry(host, if action.enabled {
				'Data Collection Disabled'
			} else {
				'Data Collection Enabled'
			}, {
				'source': 'Edit Prediction Status Menu'
			}, mut runtime)
		}
		.configure_excluded {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action': 'configure_excluded_files'
			}, mut runtime)
			if runtime.workspace_available {
				task := open_disabled_globs_setting_in_editor(menu.backend.clone(), runtime.workspace_id)!
				return [task]
			}
		}
		.view_privacy {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action': 'view_docs'
			}, mut runtime)
			perform(host, Operation{ kind: .open_url, text: privacy_docs }, mut runtime)
		}
		.predict_at_cursor {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action': 'predict_at_cursor'
			}, mut runtime)
			perform(host, Operation{ kind: .dispatch_action, target: action.focus_id, text: 'ShowEditPrediction' }, mut runtime)
		}
		.rate_predictions {
			perform(host, Operation{ kind: .dispatch_action, target: action.focus_id, text: 'RatePredictions' }, mut runtime)
		}
		.copilot_next_edits {
			mut settings := runtime.settings.clone()
			settings.copilot_next_edits = action.enabled
			save_settings(host, settings, 'edit_predictions.copilot.enable_next_edit_suggestions', mut runtime)
		}
		.open_url {
			perform(host, Operation{ kind: .open_url, text: action.value.clone() }, mut runtime)
		}
		.sign_out_copilot {
			if runtime.store.copilot_auth_available {
				perform(host, Operation{ kind: .sign_out_copilot }, mut runtime)
			}
		}
		.sign_in_zed {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action':   'sign_in'
				'provider': 'zed'
			}, mut runtime)
			perform(host, Operation{ kind: .sign_in_zed, enabled: true }, mut runtime)
		}
		.learn_more {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action': 'view_docs'
				'source': 'upsell'
			}, mut runtime)
			perform(host, Operation{ kind: .open_url, text: action.value.clone() }, mut runtime)
		}
		.upgrade_excluded {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action': 'upsell_clicked'
				'reason': 'excluded_from_plan'
			}, mut runtime)
			perform(host, Operation{ kind: .open_url, text: runtime.upgrade_url.clone() }, mut runtime)
		}
		.account {
			perform(host, Operation{ kind: .open_url, text: runtime.account_url.clone() }, mut runtime)
		}
		.subscribe_limit {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action': 'upsell_clicked'
				'reason': 'usage_limit'
			}, mut runtime)
			perform(host, Operation{ kind: .open_url, text: runtime.account_url.clone() }, mut runtime)
		}
		.upgrade_age {
			telemetry(host, 'Edit Prediction Menu Action', {
				'action': 'upsell_clicked'
				'reason': 'account_age'
			}, mut runtime)
			perform(host, Operation{ kind: .open_url, text: runtime.account_url.clone() }, mut runtime)
		}
		.experiment {
			if runtime.store.exists {
				perform(host, Operation{ kind: .set_experiment, text: action.value.clone(), enabled: action.value.len > 0 }, mut runtime)
			}
		}
		.onboarding {
			telemetry(host, 'Pending ToS Clicked', {
				'source': 'Edit Prediction Status Button'
			}, mut runtime)
			perform(host, Operation{ kind: .dispatch_action, text: 'OpenZedPredictOnboarding' }, mut runtime)
		}
		.copilot_error {
			if runtime.workspace_available {
				perform(host, Operation{
					kind:   .toast
					text:   "Copilot Edit Predictions can't be started: ${action.value}"
					values: {
						'button': 'Reinstall Copilot Edit Predictions'
						'action': 'reinstall_copilot'
					}
				}, mut runtime)
			}
		}
		.reinstall_copilot { perform(host, Operation{ kind: .reinstall_copilot }, mut runtime) }
	}
	return []OpenSettingsTask{}
}
