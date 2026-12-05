// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of edit_prediction_provider_setup.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb, top400 rank 392.
module predictionsetup

pub enum NodeKind {
	div
	column
	row
	section_header
	label
	button_link
	dropdown
	configured_api_card
	input
	native_view
	external
}

pub enum Icon {
	none
	inception
	ai_mistral
	ai_ollama
	ai_open_ai_compat
	zed_predict
	copilot
}

// Spacing values name the source UI spacing scale (1.5 means gap_1p5).
pub struct Style implements Copy {
pub:
	min_width_zero    bool
	full_size         bool
	full_width        bool
	max_half_width    bool
	padding_x         int
	padding_bottom    int
	padding_top       f32
	gap               f32
	margin_top        int
	border_top        bool
	border_variant    bool
	justify_between   bool
	wrap              bool
	overflow_y_scroll bool
	no_padding        bool
}

pub struct ProviderEntry implements Owned {
pub:
	label         string
	toggled       bool
	icon_at_start bool
	provider      Provider
	filesystem    Handle
}

pub fn (entry &ProviderEntry) activate(mut runtime Runtime) {
	runtime.set_completion_provider(entry.filesystem.clone(), entry.provider)
}

pub struct Node implements Owned {
pub:
	kind                NodeKind
	id                  string
	text                string
	icon                Icon
	style               Style
	children            []Node
	small_label         bool
	muted_label         bool
	url                 string
	no_icon             bool
	button_label        string
	tab_index           int = -1
	disabled            bool
	tooltip             string
	placeholder         string
	aria_label          string
	dropdown_outlined   bool
	anchor_bottom_right bool
	entries             []ProviderEntry
	key_callbacks       []WriteKeyCallback
	native_handles      []Handle
	indexed_fields      []IndexedSettingItem
}

pub fn (node &Node) activate(mut runtime Runtime) {
	if node.disabled || node.kind != .configured_api_card { return }
	for index in 0 .. node.key_callbacks.len {
		node.key_callbacks[index].write(none, mut runtime)
	}
}

pub fn (node &Node) confirm(value ?string, mut runtime Runtime) {
	if node.disabled || node.kind != .input || node.key_callbacks.len == 0 { return }
	node.key_callbacks[0].confirm(value, mut runtime)
}

pub struct LinkDocs implements Owned {
pub:
	dashboard_url string
}

pub struct CustomDocs implements Owned {
pub:
	message string
}

pub type ApiKeyDocs = LinkDocs | CustomDocs

fn small_muted(text string) Node {
	return Node{ kind: .label, text: text, small_label: true, muted_label: true }
}

fn section_header(title string, icon Icon) Node {
	return Node{ kind: .section_header, text: title, icon: icon, style: Style{ no_padding: true } }
}

struct FieldQueue implements Owned {
mut:
	items []SettingItem
}

fn render_fields(page &Handle, fields []SettingItem, mut runtime Runtime) Node {
	mut remaining := FieldQueue{ items: fields }
	mut indexed := []IndexedSettingItem{}
	mut index := 0
	for remaining.items.len > 0 {
		indexed << IndexedSettingItem{ index: index, item: remaining.items.pop_left() }
		index++
	}
	return runtime.render_sub_page_items_section(page, indexed, true)
}

pub fn render_edit_prediction_setup_page(page &Handle, scroll_handle &Handle,
	mut window WindowState, mut runtime Runtime) Node {
	window.begin_frame()
	mut providers := []Node{}
	providers << render_provider_dropdown(mut runtime)
	providers << render_zed_provider(page, mut runtime)
	if copilot := render_github_copilot_provider(page, mut window, mut runtime) {
		providers << copilot
	}
	mercury_state := runtime.api_key_state(.mercury)
	mercury_fields := render_fields(page, mercury_settings(), mut runtime)
	providers << render_api_key_provider(.inception, 'Mercury',
		LinkDocs{ dashboard_url: 'https://platform.inceptionlabs.ai/dashboard/api-keys' },
		mercury_state, mercury_url, mercury_fields, page, mut window, mut runtime)
	codestral_state := runtime.api_key_state(.codestral)
	codestral_fields := render_fields(page, codestral_settings(), mut runtime)
	providers << render_api_key_provider(.ai_mistral, 'Codestral',
		LinkDocs{ dashboard_url: 'https://console.mistral.ai/codestral' },
		codestral_state, codestral_url, codestral_fields, page, mut window, mut runtime)
	providers << render_ollama_provider(page, mut runtime)
	open_ai_state := runtime.api_key_state(.open_ai_compatible)
	open_ai_fields := render_fields(page, open_ai_compatible_settings(), mut runtime)
	providers << render_api_key_provider(.ai_open_ai_compat, 'OpenAI Compatible API',
		CustomDocs{ message: 'The API key sent as Authorization: Bearer {key}.' },
		open_ai_state, open_ai_compatible_url, open_ai_fields, page, mut window, mut runtime)
	window.end_frame()
	return Node{
		kind:     .div
		style:    Style{ full_size: true }
		children: [Node{
			kind:           .column
			id:             'ep-setup-page'
			style:          Style{
				min_width_zero:    true
				full_size:         true
				padding_x:         8
				padding_bottom:    16
				overflow_y_scroll: true
			}
			native_handles: [scroll_handle.clone()]
			children:       providers
		}]
	}
}

pub fn render_provider_dropdown(mut runtime Runtime) Node {
	current_provider := runtime.current_provider()
	current_name := current_provider.display_name() or { 'No provider set' }
	available := runtime.available_providers()
	mut filesystem := runtime.global_filesystem()
	mut entries := []ProviderEntry{}
	for provider in available {
		name := provider.display_name() or { continue }
		entries << ProviderEntry{
			label:         name
			toggled:       provider == current_provider
			icon_at_start: true
			provider:      provider
			filesystem:    filesystem.clone()
		}
	}
	filesystem.drop()
	return Node{
		kind:     .column
		id:       'provider-selector'
		style:    Style{ min_width_zero: true, gap: 1.5 }
		children: [
			section_header('Active Provider', .none),
			Node{
				kind:     .row
				style:    Style{
					padding_top:     2.5
					full_width:      true
					min_width_zero:  true
					justify_between: true
				}
				children: [
					Node{
						kind:     .column
						style:    Style{
							full_width:     true
							min_width_zero: true
							max_half_width: true
						}
						children: [Node{ kind: .label, text: 'Provider' },
							small_muted('Select which provider to use for edit predictions.')]
					},
					Node{
						kind:                .dropdown
						id:                  'provider-dropdown'
						text:                current_name
						tab_index:           0
						dropdown_outlined:   true
						anchor_bottom_right: true
						entries:             entries
					},
				]
			},
		]
	}
}

pub fn render_api_key_provider(icon Icon, title string, docs ApiKeyDocs,
	api_key_state Handle, current_url CurrentUrl, additional_fields ?Node,
	page &Handle, mut window WindowState, mut runtime Runtime) Node {
	weak_page := page.downgrade()
	mut credentials := runtime.global_credentials_provider()
	key := current_url(mut runtime)
	window.use_keyed_load(key, &api_key_state, current_url, &credentials, weak_page, mut runtime)
	credentials.drop()
	state := runtime.api_key_snapshot(&api_key_state)
	writer := new_key_writer(api_key_state, current_url)
	description := match docs {
		CustomDocs {
			Node{
				kind:     .div
				style:    Style{ min_width_zero: true, full_width: true }
				children: [small_muted(docs.message)]
			}
		}
		LinkDocs {
			Node{
				kind:     .row
				style:    Style{
					full_width:     true
					min_width_zero: true
					wrap:           true
					gap:            0.5
				}
				children: [small_muted('Visit the'), Node{
					kind:        .button_link
					text:        '${title} dashboard'
					url:         docs.dashboard_url
					no_icon:     true
					small_label: true
					muted_label: true
				}, small_muted('to generate an API key.')]
			}
		}
	}
	configured_label := if state.from_environment {
		'API Key Set in Environment Variable'
	} else {
		'API Key Configured'
	}
	mut children := []Node{}
	children << section_header(title.clone(), icon)
	if state.has_key {
		tooltip := if state.from_environment {
			'To reset your API key, unset the ${state.env_var_name} environment variable.'
		} else {
			''
		}
		children << Node{
			kind:          .configured_api_card
			id:            '${title}-reset-key'
			text:          configured_label
			button_label:  'Reset Key'
			tab_index:     0
			disabled:      state.from_environment
			tooltip:       tooltip
			key_callbacks: [writer]
		}
	} else {
		children << Node{
			kind:     .row
			style:    Style{
				padding_top:     2.5
				full_width:      true
				min_width_zero:  true
				justify_between: true
			}
			children: [
				Node{
					kind:     .column
					style:    Style{
						full_width:     true
						min_width_zero: true
						max_half_width: true
						gap:            0.5
					}
					children: [
						Node{ kind: .label, text: 'API Key' },
						description,
						small_muted('Or set the ${state.env_var_name} env var and restart Zed.'),
					]
				},
				Node{
					kind:          .input
					id:            '${title}-api-key-input'
					tab_index:     0
					placeholder:   'xxxxxxxxxxxxxxxxxxxx'
					aria_label:    '${title} API Key'
					key_callbacks: [writer]
				},
			]
		}
	}
	if fields := additional_fields {
		children << Node{
			kind:     .div
			style:    Style{
				margin_top:     if state.has_key { 1 } else { 4 }
				padding_x:      -8
				border_top:     true
				border_variant: true
			}
			children: [fields]
		}
	}
	return Node{
		kind:     .column
		id:       title
		style:    Style{
			min_width_zero: true
			padding_top:    8
			gap:            1.5
		}
		children: children
	}
}

pub fn render_ollama_provider(page &Handle, mut runtime Runtime) Node {
	additional_fields := render_fields(page, ollama_settings(), mut runtime)
	return Node{
		kind:     .column
		id:       'ollama'
		style:    Style{
			min_width_zero: true
			padding_top:    8
			gap:            1.5
		}
		children: [section_header('Ollama', .ai_ollama),
			Node{ kind: .div, style: Style{ padding_x: -8 }, children: [additional_fields] }]
	}
}

pub fn render_zed_provider(page &Handle, mut runtime Runtime) Node {
	additional_fields := render_fields(page, zed_settings(), mut runtime)
	return Node{
		kind:     .column
		id:       'zed'
		style:    Style{
			min_width_zero: true
			padding_top:    8
			gap:            1.5
		}
		children: [section_header('Zed Predictions', .zed_predict),
			Node{ kind: .div, style: Style{ padding_x: -8 }, children: [additional_fields] }]
	}
}

pub fn render_github_copilot_provider(page &Handle, mut window WindowState, mut runtime Runtime) ?Node {
	configuration_view := window.copilot_view(mut runtime)
	additional_fields := render_fields(page, copilot_settings(), mut runtime)
	return Node{
		kind:     .column
		id:       'github-copilot'
		style:    Style{
			min_width_zero: true
			padding_top:    8
			gap:            1.5
		}
		children: [section_header('GitHub Copilot', .copilot),
			Node{ kind: .native_view, native_handles: [configuration_view] },
			Node{ kind: .div, style: Style{ padding_x: -8 }, children: [additional_fields] }]
	}
}
