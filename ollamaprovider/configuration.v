// SPDX-License-Identifier: GPL-3.0-or-later
module ollamaprovider

import strconv
import sync.arc

// GPUI's rendering boundary is an owning element tree. The native adapter
// renders the specified properties and routes action IDs to dispatch_action.
pub struct Element implements IClone {
pub:
	kind string
	id string
	text string
	style string
	action string
	url string
	tooltip string
	disabled bool
	children []Element
}

pub struct ConfigurationView implements Owned, Drop {
pub mut:
	api_key_editor string
	api_url_editor string
	context_window_editor string
	state StateHandle
	observation []arc.Arc[Resource]
}
@[markused]
pub fn (mut view ConfigurationView) drop() {
	view.state.drop()
	for view.observation.len > 0 { mut owner := view.observation.pop(); owner.drop() }
	unsafe { view.observation.free(); view.api_key_editor.free(); view.api_url_editor.free(); view.context_window_editor.free() }
}

pub fn new_configuration_view(state StateHandle, configured &OllamaSettings, mut host Host) ConfigurationView {
	mut context_text := ''
	if n := configured.context_window { context_text = n.str() }
	observation := host.observe_configuration_state(state.downgrade())
	return ConfigurationView{ state: state, api_url_editor: api_url(configured), context_window_editor: context_text, observation: [observation] }
}

pub struct ProviderSettingsView implements Owned {
pub:
	description string
	state StateHandle
}
pub fn (provider &OllamaLanguageModelProvider) settings_view() ProviderSettingsView {
	return ProviderSettingsView{ description: 'Run local models on your machine with Ollama.', state: provider.state.clone() }
}
pub fn (view &ProviderSettingsView) create(configured &OllamaSettings, mut host Host) ConfigurationView {
	return new_configuration_view(view.state.clone(), configured, mut host)
}

fn (view &ConfigurationView) notify(mut host Host) {
	mut guard := view.state.read()
	id := guard.get().id
	guard.drop()
	host.notify(id)
}

pub fn (mut view ConfigurationView) retry_connection(mut host Host) {
	configured := host.settings()
	mut guard := view.state.read()
	has_key := guard.get().api_key != none
	guard.drop()
	if !has_custom_url(&configured) { view.save_api_url(mut host) }
	if !has_key { view.save_api_key(mut host) }
	restart_fetch_models_task(&view.state, mut host)
}
pub fn (mut view ConfigurationView) save_api_key(mut host Host) {
	key := view.api_key_editor.trim_space().to_owned()
	if key.len == 0 { return }
	// url changes can cause the editor to be displayed again
	view.api_key_editor = ''
	host.detach(set_api_key(&view.state, key, mut host))
}
pub fn (mut view ConfigurationView) reset_api_key(mut host Host) {
	view.api_key_editor = ''
	host.detach(set_api_key(&view.state, none, mut host))
	view.notify(mut host)
}
pub fn (view &ConfigurationView) save_api_url(mut host Host) {
	url := view.api_url_editor.trim_space().to_owned()
	mut configured := host.settings()
	current := api_url(&configured)
	if url.len > 0 && url != current {
		configured.api_url = url
		host.write_settings(configured)
	}
}
pub fn (mut view ConfigurationView) reset_api_url(mut host Host) {
	view.api_url_editor = ''
	mut configured := host.settings()
	configured.api_url = ollama_api_url
	host.write_settings(configured)
	view.notify(mut host)
}
pub fn (mut view ConfigurationView) save_context_window(mut host Host) {
	text := view.context_window_editor.trim_space().to_owned()
	mut configured := host.settings()
	if n := strconv.parse_uint(text, 10, 64) {
		if configured.context_window == none || (configured.context_window or { 0 }) != n {
			configured.context_window = n
			host.write_settings(configured)
		}
	} else if text.len == 0 && configured.context_window != none {
		configured.context_window = none
		host.write_settings(configured)
	}
}
pub fn (mut view ConfigurationView) reset_context_window(mut host Host) {
	view.context_window_editor = ''
	mut configured := host.settings()
	configured.context_window = none
	host.write_settings(configured)
	view.notify(mut host)
}

pub fn render_instructions() Element {
	return Element{ kind: 'v_flex', style: 'gap_2', children: [
		Element{ kind: 'label', text: 'Run LLMs locally on your machine with Ollama, or connect to an Ollama server. Can provide access to Llama, Mistral, Gemma, and hundreds of other models.', style: 'muted' },
		Element{ kind: 'label', text: 'To use local Ollama:', style: 'muted' },
		Element{ kind: 'list', children: [
			Element{ kind: 'bullet', text: 'Download and install Ollama from', style: 'muted', children: [Element{ kind: 'link', text: 'ollama.com', url: ollama_download_url, action: 'open_url' }] },
			Element{ kind: 'bullet', text: 'Start Ollama and download a model:', style: 'muted', children: [Element{ kind: 'label', text: 'ollama run gpt-oss:20b', style: 'inline_code' }] },
			Element{ kind: 'bullet', text: "Click 'Connect' below to start using Ollama in Zed", style: 'muted' },
		] },
		Element{ kind: 'label', text: 'Alternatively, you can connect to an Ollama server by specifying its URL and API key (may not be required):', style: 'muted' },
	] }
}
pub fn (view &ConfigurationView) render_api_key_editor() Element {
	mut guard := view.state.read()
	state := guard.get()
	env_set := state.api_key_from_environment
	mut control := Element{ kind: 'input', id: 'api_key_editor', text: view.api_key_editor.clone(), style: 'label:API key;placeholder:63e02e...' }
	if state.api_key != none {
		control = Element{ kind: 'configured_api_card', id: 'ollama-reset-key', action: 'reset_api_key', disabled: env_set
			text: if env_set { 'API key set in ${api_key_env_var_name} environment variable.' } else { 'API key configured' }
			tooltip: if env_set { 'To reset your API key, unset the ${api_key_env_var_name} environment variable.' } else { '' } }
	}
	guard.drop()
	return Element{ kind: 'v_flex', style: 'gap_1p5;mb_2', action: 'save_api_key', children: [control,
		Element{ kind: 'label', text: 'You can also set the ${api_key_env_var_name} environment variable and restart Zed.', style: 'small;muted' }] }
}
pub fn (view &ConfigurationView) render_context_window_editor(configured &OllamaSettings) Element {
	if n := configured.context_window {
		return Element{ kind: 'h_flex', style: 'p_1;justify_between;rounded_md;border_1;border_variant;background:0.5', children: [
			Element{ kind: 'h_flex', style: 'gap_1', children: [Element{ kind: 'icon', text: 'Check', style: 'success' }, Element{ kind: 'label', text: 'Context Window: ${n}' }] },
			Element{ kind: 'button', id: 'reset-context-window', text: 'Reset', style: 'outlined;small;start_icon:Undo', action: 'reset_context_window' },
		] }
	}
	return Element{ kind: 'v_flex', style: 'gap_1p5', action: 'save_context_window', children: [
		Element{ kind: 'input', id: 'context_window_editor', text: view.context_window_editor.clone(), style: 'label:Context Window;placeholder:8192' },
		Element{ kind: 'label', text: 'Default: Model specific', style: 'small;muted' },
	] }
}
pub fn (view &ConfigurationView) render_api_url_editor(configured &OllamaSettings) Element {
	url := api_url(configured)
	if url != ollama_api_url {
		return Element{ kind: 'h_flex', style: 'p_1;justify_between;rounded_md;border_1;border_variant;background:0.5', children: [
			Element{ kind: 'h_flex', style: 'gap_1', children: [Element{ kind: 'icon', text: 'Check', style: 'success' }, Element{ kind: 'label', text: url }] },
			Element{ kind: 'button', id: 'reset-api-url', text: 'Reset API URL', style: 'outlined;small;start_icon:Undo', action: 'reset_api_url' },
		] }
	}
	return Element{ kind: 'v_flex', style: 'gap_2', action: 'save_api_url', children: [Element{ kind: 'input', id: 'api_url_editor', text: view.api_url_editor.clone(), style: 'label:API URL;placeholder:${ollama_api_url}' }] }
}
pub fn (view &ConfigurationView) render(configured &OllamaSettings) Element {
	mut guard := view.state.read()
	authenticated := guard.get().is_authenticated()
	guard.drop()
	site_button := if authenticated {
		Element{ kind: 'button', id: 'ollama-site', text: 'Ollama', url: ollama_site, action: 'open_url', style: 'outlined_ghost;medium;end_icon:ArrowUpRight:xsmall:muted' }
	} else {
		Element{ kind: 'button', id: 'download_ollama_button', text: 'Download Ollama', url: ollama_download_url, action: 'open_url', style: 'outlined_ghost;medium;end_icon:ArrowUpRight:xsmall:muted' }
	}
	connection := if authenticated {
		Element{ kind: 'button_like', id: 'connected', text: 'Connected', style: 'medium;icon:Check:success', children: [Element{ kind: 'icon_button', id: 'refresh-models', text: 'RotateCcw', style: 'small', tooltip: 'Refresh Models', action: 'refresh_models' }] }
	} else {
		Element{ kind: 'button', id: 'retry_ollama_models', text: 'Connect', style: 'outlined;medium;start_icon:PlayOutlined:xsmall', action: 'retry_connection' }
	}
	return Element{ kind: 'v_flex', style: 'gap_2', children: [
		Element{ kind: 'headline', text: 'Ollama', style: 'small' }, render_instructions(), view.render_api_url_editor(configured), view.render_context_window_editor(configured), view.render_api_key_editor(),
		Element{ kind: 'divider', style: 'horizontal' },
		Element{ kind: 'h_flex', style: 'pt_2;w_full;justify_between;gap_1', children: [Element{ kind: 'h_flex', style: 'w_full;gap_2', children: [site_button, Element{ kind: 'button', id: 'view-models', text: 'View All Models', style: 'outlined_ghost;medium;end_icon:ArrowUpRight:xsmall:muted', action: 'open_url', url: ollama_library_url }] }, connection] },
	] }
}
pub fn (mut view ConfigurationView) dispatch_action(action &string, url &string, mut host Host) ! {
	match *action {
		'save_api_key' { view.save_api_key(mut host) }
		'reset_api_key' { view.reset_api_key(mut host) }
		'save_api_url' { view.save_api_url(mut host); view.notify(mut host) }
		'reset_api_url' { view.reset_api_url(mut host) }
		'save_context_window' { view.save_context_window(mut host) }
		'reset_context_window' { view.reset_context_window(mut host) }
		'retry_connection' { view.retry_connection(mut host) }
		'refresh_models' {
			mut guard := view.state.read()
			mut state := unsafe { guard.get() }
			state.fetched_models.clear()
			guard.drop()
			view.retry_connection(mut host)
		}
		'open_url' { host.open_url(url) }
		else { return error('Unknown Ollama configuration action: ${*action}') }
	}
}
