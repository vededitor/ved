// SPDX-License-Identifier: GPL-3.0-or-later
module llamacpp

import encoding.utf8
import strconv

pub enum Action {
	none
	confirm_api_key
	reset_api_key
	confirm_api_url
	reset_api_url
	confirm_context_window
	reset_context_window
	retry_connection
	refresh_models
	open_webui
	open_download
	open_models
}

pub struct UiNode implements IClone {
pub:
	kind        string
	id          string
	label       string
	text        string
	placeholder string
	url         string
	tooltip     string
	action      Action
	disabled    bool
	properties  map[string]string
	children    []UiNode
}

pub struct ConfigurationView implements Owned {
pub:
	state SharedCell[State]
pub mut:
	api_key_text        string
	api_url_text        string
	context_window_text string
}

pub fn new_configuration_view(state SharedCell[State]) ConfigurationView {
	values := view_initial_values(&state)
	return ConfigurationView{ state: state, api_url_text: values[0].clone(), context_window_text: values[1].clone() }
}

fn view_initial_values(state &SharedCell[State]) []string {
	mut guard := read_recover(state)
	defer { guard.drop() }
	current := guard.get()
	return [api_url(&current.settings_value),
		if maximum := current.settings_value.context_window { maximum.str() } else { ''.to_owned() }]
}

fn view_settings(view &ConfigurationView) Settings {
	mut guard := read_recover(&view.state)
	defer { guard.drop() }
	return guard.get().settings_value.clone()
}

fn view_has_key(view &ConfigurationView) bool {
	mut guard := read_recover(&view.state)
	defer { guard.drop() }
	return guard.get().api_key_state.key != none
}

fn view_authenticated(view &ConfigurationView) bool {
	mut guard := read_recover(&view.state)
	defer { guard.drop() }
	return guard.get().is_authenticated()
}

pub fn (mut view ConfigurationView) retry_connection(host &Host) ! {
	current := view_settings(&view)
	url_set := has_custom_url(&current)
	key_set := view_has_key(&view)
	if !url_set { view.save_api_url(host)! }
	if !key_set { view.save_api_key(host) }
	mut guard := write_recover(&view.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.restart_fetch_models_task(host)
}

pub fn (mut view ConfigurationView) save_api_key(host &Host) {
	key := trim_unicode(&view.api_key_text)
	if key.len == 0 { return }
	view.api_key_text = ''
	mut guard := write_recover(&view.state)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	_ = state.set_api_key(key, host)
}

pub fn (mut view ConfigurationView) reset_api_key(host &Host) {
	view.api_key_text = ''
	reset_view_key(&view.state, host)
	host.notify()
}

fn reset_view_key(owner &SharedCell[State], host &Host) {
	mut guard := write_recover(owner)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	_ = state.set_api_key(none, host)
}

pub fn (view &ConfigurationView) save_api_url(host &Host) ! {
	url := trim_unicode(&view.api_url_text)
	current := view_settings(view)
	if url.len > 0 && url != api_url(&current) {
		host.update_settings(SettingsPatch{ kind: .api_url, create_missing: true, api_url: url })!
	}
}

pub fn (mut view ConfigurationView) reset_api_url(host &Host) ! {
	view.api_url_text = ''
	host.update_settings(SettingsPatch{ kind: .api_url, create_missing: false, api_url: api_url_default })!
	host.notify()
}

pub fn (mut view ConfigurationView) save_context_window(host &Host) ! {
	text := trim_unicode(&view.context_window_text)
	current := view_settings(&view)
	if maximum := rust_u64(&text) {
		if ?u64(maximum) != current.context_window {
			host.update_settings(SettingsPatch{ kind: .context_window, create_missing: true, context_window: maximum })!
		}
	} else if text.len == 0 && current.context_window != none {
		host.update_settings(SettingsPatch{ kind: .context_window, create_missing: true })!
	}
}

pub fn (mut view ConfigurationView) reset_context_window(host &Host) ! {
	view.context_window_text = ''
	host.update_settings(SettingsPatch{ kind: .context_window, create_missing: false })!
	host.notify()
}

fn trim_unicode(value &string) string {
	mut start := 0
	mut end := value.len
	for code in value.runes() {
		if !utf8.is_space(code) { break }
		start += code.str().len
	}
	for code in value.runes().reverse() {
		if !utf8.is_space(code) { break }
		end -= code.str().len
	}
	return value[start..if end < start { start } else { end }].clone()
}

fn rust_u64(value &string) !u64 {
	start := if value.starts_with('+') { 1 } else { 0 }
	if start == value.len { return error('invalid unsigned integer') }
	for ch in value[start..].bytes() {
		if ch < `0` || ch > `9` { return error('invalid unsigned integer') }
	}
	return strconv.parse_uint(value[start..].clone(), 10, 64)!
}

pub fn render_instructions() UiNode {
	mut children := []UiNode{}
	children << muted_label("Run open models locally with llama.cpp's built-in server, or connect to a remote llama.cpp server.")
	children << muted_label('To use a local llama.cpp server:')
	children << UiNode{
		kind:     'list'
		children: [
			UiNode{
				kind:     'bullet'
				children: [muted_label('Install llama.cpp from'),
					UiNode{ kind: 'link', label: 'llama.app', url: download_url, action: .open_download }]
			},
			UiNode{
				kind:     'bullet'
				children: [muted_label('Start the server in router mode:'), UiNode{
					kind:       'label'
					label:      'llama serve'
					properties: {
						'inline_code': 'true'
					}
				}]
			},
			UiNode{
				kind:       'bullet'
				label:      "Click 'Connect' below to start using llama.cpp in Zed"
				properties: {
					'color': 'muted'
				}
			},
		]
	}
	children << muted_label('Alternatively, you can connect to a remote llama.cpp server by specifying its URL and API key (set with --api-key, may not be required):')
	return UiNode{
		kind:       'v_flex'
		properties: {
			'gap': '2'
		}
		children:   children
	}
}

fn muted_label(text string) UiNode {
	return UiNode{
		kind:       'label'
		label:      text
		properties: {
			'color': 'muted'
		}
	}
}

fn hint(text string) UiNode {
	return UiNode{
		kind:       'label'
		label:      text
		properties: {
			'color': 'muted'
			'size':  'small'
		}
	}
}

fn input_node(id string, label string, placeholder string, text string) UiNode {
	return UiNode{ kind: 'input', id: id, label: label, placeholder: placeholder, text: text }
}

pub fn (view &ConfigurationView) render_api_key_editor() UiNode {
	mut guard := read_recover(&view.state)
	defer { guard.drop() }
	state := guard.get()
	from_env := state.api_key_state.from_env
	label := if from_env {
		'API key set in ${api_key_env_var_name} environment variable.'
	} else {
		'API key configured'.to_owned()
	}
	control := if state.api_key_state.key == none {
		input_node('api-key', 'API key', 'sk-...', view.api_key_text.clone())
	} else {
		UiNode{
			kind:     'configured_api_card'
			id:       'llama-cpp-reset-key'
			label:    label
			disabled: from_env
			action:   .reset_api_key
			tooltip:  if from_env {
				'To reset your API key, unset the ${api_key_env_var_name} environment variable.'
			} else {
				''.to_owned()
			}
		}
	}
	return UiNode{
		kind:       'v_flex'
		action:     .confirm_api_key
		properties: {
			'gap':           '1.5'
			'margin_bottom': '2'
		}
		children:   [control,
			hint('You can also set the ${api_key_env_var_name} environment variable and restart Zed.')]
	}
}

fn configured_row(label string, id string, button_label string, action Action) UiNode {
	return UiNode{
		kind:       'h_flex'
		properties: {
			'padding':      '1'
			'justify':      'between'
			'rounded':      'md'
			'border':       '1'
			'border_color': 'theme.border_variant'
			'background':   'theme.background@0.5'
		}
		children:   [
			UiNode{
				kind:       'h_flex'
				properties: {
					'gap': '1'
				}
				children:   [
					UiNode{
						kind:       'icon'
						label:      'Check'
						properties: {
							'color': 'success'
						}
					},
					UiNode{ kind: 'label', label: label },
				]
			},
			UiNode{
				kind:       'button'
				id:         id
				label:      button_label
				action:     action
				properties: {
					'style':      'outlined'
					'label_size': 'small'
					'start_icon': 'Undo'
					'icon_size':  'small'
				}
			},
		]
	}
}

pub fn (view &ConfigurationView) render_context_window_editor() UiNode {
	current := view_settings(view)
	if maximum := current.context_window {
		return configured_row('Context Window: ${maximum}', 'reset-context-window', 'Reset', .reset_context_window)
	}
	return UiNode{
		kind:       'v_flex'
		action:     .confirm_context_window
		properties: {
			'gap': '1.5'
		}
		children:   [
			input_node('context-window', 'Context Window', '8192', view.context_window_text.clone()),
			hint('Default: Discovered from the server'),
		]
	}
}

pub fn (view &ConfigurationView) render_api_url_editor() UiNode {
	current := view_settings(view)
	url := api_url(&current)
	if url != api_url_default {
		return configured_row(url, 'reset-api-url', 'Reset API URL', .reset_api_url)
	}
	return UiNode{
		kind:       'v_flex'
		action:     .confirm_api_url
		properties: {
			'gap': '1.5'
		}
		children:   [input_node('api-url', 'API URL', api_url_default, view.api_url_text.clone())]
	}
}

fn external_button(id string, label string, action Action) UiNode {
	return UiNode{
		kind:       'button'
		id:         id
		label:      label
		action:     action
		properties: {
			'style':      'outlined_ghost'
			'size':       'medium'
			'end_icon':   'ArrowUpRight'
			'icon_size':  'xsmall'
			'icon_color': 'muted'
		}
	}
}

pub fn (view &ConfigurationView) render() UiNode {
	authenticated := view_authenticated(view)
	mut links := []UiNode{}
	if authenticated {
		links << external_button('llama-cpp-webui', 'Open WebUI', .open_webui)
		links << external_button('llama-cpp-site', 'llama.cpp', .open_download)
	} else {
		links << external_button('download_llama_cpp_button', 'Get llama.cpp', .open_download)
	}
	links << external_button('view-models', 'Browse GGUF Models', .open_models)
	status := if authenticated {
		UiNode{
			kind:       'button_like'
			id:         'connected'
			properties: {
				'size': 'medium'
			}
			children:   [
				UiNode{
					kind:       'h_flex'
					properties: {
						'gap': '1'
					}
					children:   [
						UiNode{
							kind:       'icon'
							label:      'Check'
							properties: {
								'color': 'success'
							}
						},
						UiNode{ kind: 'label', label: 'Connected' },
					]
				},
				UiNode{
					kind:       'icon_button'
					id:         'refresh-models'
					label:      'RotateCcw'
					tooltip:    'Refresh Models'
					action:     .refresh_models
					properties: {
						'icon_size': 'small'
					}
				},
			]
		}
	} else {
		UiNode{
			kind:       'button'
			id:         'retry_llama_cpp_models'
			label:      'Connect'
			action:     .retry_connection
			properties: {
				'style':      'outlined'
				'size':       'medium'
				'start_icon': 'PlayOutlined'
				'icon_size':  'xsmall'
			}
		}
	}
	return UiNode{
		kind:       'v_flex'
		properties: {
			'gap': '2'
		}
		children:   [
			UiNode{
				kind:       'headline'
				label:      'llama.cpp'
				properties: {
					'size': 'small'
				}
			},
			render_instructions(),
			view.render_api_url_editor(),
			view.render_context_window_editor(),
			view.render_api_key_editor(),
			UiNode{
				kind:       'divider'
				properties: {
					'direction': 'horizontal'
				}
			},
			UiNode{
				kind:       'h_flex'
				properties: {
					'padding_top': '2'
					'width':       'full'
					'justify':     'between'
					'gap':         '2'
				}
				children:   [
					UiNode{
						kind:       'h_flex'
						properties: {
							'width': 'full'
							'gap':   '2'
						}
						children:   links
					},
					status,
				]
			},
		]
	}
}

pub fn (mut view ConfigurationView) invoke(action Action, host &Host) ! {
	match action {
		.none {}
		.confirm_api_key { view.save_api_key(host) }
		.reset_api_key { view.reset_api_key(host) }
		.confirm_api_url {
			view.save_api_url(host)!
			host.notify()
		}
		.reset_api_url { view.reset_api_url(host)! }
		.confirm_context_window { view.save_context_window(host)! }
		.reset_context_window { view.reset_context_window(host)! }
		.retry_connection { view.retry_connection(host)! }
		.refresh_models {
			clear_view_models(&view.state)
			view.retry_connection(host)!
		}
		.open_webui {
			current := view_settings(&view)
			url := api_url(&current)
			host.open_url(&url)!
		}
		.open_download {
			url := download_url
			host.open_url(&url)!
		}
		.open_models {
			url := models_url
			host.open_url(&url)!
		}
	}
}

fn clear_view_models(owner &SharedCell[State]) {
	mut guard := write_recover(owner)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.fetched_models = []Model{}
}
