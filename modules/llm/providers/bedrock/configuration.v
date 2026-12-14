// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

pub struct UiElement implements IClone {
pub mut:
	kind     string
	id       string
	text     string
	url      string
	color    string
	size     string
	styles   []string
	disabled bool
	tooltip  ?string
	action   string
	children []UiElement
}

pub struct InputField implements IClone {
pub mut:
	label       string
	placeholder string
	text        string
	tab_index   int
	tab_stop    bool = true
}

pub struct ConfigurationView implements Owned {
pub mut:
	access_key_id_editor     InputField
	secret_access_key_editor InputField
	session_token_editor     InputField
	bearer_token_editor      InputField
	focus_index              int
mut:
	state       StateHandle
	loading     bool
	load_ticket TaskTicket
}

pub const settings_description = 'Configure authentication in settings or enter static credentials. Zed lists inference profiles in your Region. If AWS listing is unavailable, Zed keeps earlier results or offers models from models.dev. A custom endpoint uses the models.dev list and your settings.'

pub fn (provider &BedrockLanguageModelProvider) settings_view(now i64) ConfigurationView {
	return new_configuration_view(provider.state.clone(), now)
}

pub fn new_configuration_view(state StateHandle, now i64) ConfigurationView {
	ticket := state.update[TaskTicket](fn [now] (mut value State) TaskTicket {
		return value.authenticate(now)
	})
	return ConfigurationView{
		access_key_id_editor:     InputField{ label: 'Access Key ID', placeholder: 'XXXXXXXXXXXXXXXX', tab_index: 0 }
		secret_access_key_editor: InputField{ label: 'Secret Access Key', placeholder: 'XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX', tab_index: 1 }
		session_token_editor:     InputField{ label: 'Session Token (Optional)', placeholder: 'XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX', tab_index: 2 }
		bearer_token_editor:      InputField{ label: 'Bedrock API Key', placeholder: 'XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX', tab_index: 3 }
		state:                    state
		loading:                  ticket.id != 0
		load_ticket:              ticket
	}
}

pub fn (mut view ConfigurationView) poll_loading() {
	id := view.load_ticket.id
	view.loading = !view.state.update[bool](fn [id] (mut state State) bool {
		return state.credential_result(id) != none
	})
	// Not signed in is an expected error; the view does not log it.
}

pub fn (mut view ConfigurationView) save_credentials(now i64) TaskTicket {
	access := view.access_key_id_editor.text.trim_space().clone()
	secret := view.secret_access_key_editor.text.trim_space().clone()
	session := view.session_token_editor.text.trim_space().clone()
	bearer := view.bearer_token_editor.text.trim_space().clone()
	return view.state.set_static_credentials(Credentials{ access_key_id: access, secret_access_key: secret, session_token: if session.len > 0 {
		?string(session.clone())
	} else {
		none
	}, bearer_token: if bearer.len > 0 { ?string(bearer.clone()) } else { none } }, now)
}

pub fn (mut view ConfigurationView) reset_credentials(now i64) TaskTicket {
	view.access_key_id_editor.text = ''
	view.secret_access_key_editor.text = ''
	view.session_token_editor.text = ''
	view.bearer_token_editor.text = ''
	return view.state.reset_auth(now)
}

pub fn (mut view ConfigurationView) on_tab() { view.focus_index = (view.focus_index + 1) % 4 }

pub fn (mut view ConfigurationView) on_tab_prev() { view.focus_index = (view.focus_index + 3) % 4 }

fn label(text string, color string) UiElement {
	return UiElement{ kind: 'label', text: text, color: color }
}

fn link(text string, url string) UiElement {
	return UiElement{ kind: 'button_link', text: text, url: url, action: 'open_url' }
}

fn bullet(text string, children []UiElement) UiElement {
	return UiElement{ kind: 'list_bullet', text: text, children: children }
}

fn input_element(field &InputField) UiElement {
	return UiElement{ kind: 'input', id: 'bedrock-input-${field.tab_index}', text: field.label.clone(), tooltip: field.placeholder.clone(), styles: [
		'tab_stop',
		'tab_index:${field.tab_index}',
	], action: 'edit_field' }
}

pub fn (mut view ConfigurationView) render() UiElement {
	view.poll_loading()
	if view.loading {
		return UiElement{ kind: 'div', children: [label('Loading credentials...', '')] }
	}
	state := view.state.snapshot()
	env := state.credentials_from_env
	mut configured_label := 'Not authenticated'
	if auth := state.auth {
		configured_label = match auth.kind {
			.automatic { 'Using automatic credentials (AWS default chain)' }
			.named_profile { 'Using AWS profile: ${auth.profile_name}' }
			.single_sign_on { 'Using AWS SSO profile: ${auth.profile_name}' }
			.iam_credentials {
				if env {
					'Using IAM credentials from ZED_ACCESS_KEY_ID and ZED_SECRET_ACCESS_KEY environment variables'
				} else {
					'Using IAM credentials'
				}
			}
			.api_key {
				if env {
					'Using Bedrock API Key from ZED_BEDROCK_BEARER_TOKEN environment variable'
				} else {
					'Using Bedrock API Key'
				}
			}
		}
	}
	method := state.settings.authentication_method or { AuthMethod.api_key }
	settings_derived := method in [.automatic, .named_profile, .single_sign_on]
	mut tooltip := ?string(none)
	if env {
		tooltip = 'To reset your credentials, unset the ZED_ACCESS_KEY_ID, ZED_SECRET_ACCESS_KEY, and ZED_SESSION_TOKEN or ZED_BEDROCK_BEARER_TOKEN environment variables.'
	} else if settings_derived {
		tooltip = 'Authentication method is configured in settings. Edit settings.json to change.'
	}
	control := if state.auth != none {
		UiElement{ kind: 'configured_api_card', id: 'bedrock-reset', text: configured_label, disabled: env || settings_derived, tooltip: tooltip, action: 'reset_credentials' }
	} else {
		view.render_static_credentials_ui()
	}
	mut children := [
		UiElement{ kind: 'headline', text: 'Amazon Bedrock', size: 'small' },
		label("To use Zed's agent with Bedrock, you can set a custom authentication strategy through your settings file or use static credentials.", 'muted'),
		label('But first, to access models on AWS, you need to:', 'muted'),
		UiElement{
			kind:     'list'
			children: [
				bullet('', [
					label("Grant permissions to the strategy you'll use according to the:", 'muted'),
					link('Prerequisites', 'https://docs.aws.amazon.com/bedrock/latest/userguide/inference-prereq.html'),
				]),
				bullet('', [
					label('Select the models you would like access to:', 'muted'),
					link('Bedrock Model Catalog', 'https://us-east-1.console.aws.amazon.com/bedrock/home?region=us-east-1#/model-catalog'),
				]),
			]
		},
		control,
	]
	if message := state.credential_delete_error { children << label(message.clone(), 'error') }
	listing := view.state.update[ListingMessage](fn (mut value State) ListingMessage {
		return value.listing_message() or { ListingMessage{} }
	})
	if listing.text.len > 0 {
		children << UiElement{ kind: 'label', text: listing.text.clone(), size: 'small', color: if listing.warning {
			'warning'
		} else {
			'muted'
		} }
	}
	if message := state.last_capability_catalog_error {
		children << UiElement{ kind: 'label', text: 'Could not load model limits and capabilities from models.dev: ${message}', size: 'small', color: 'warning' }
	}
	return UiElement{ kind: 'v_flex', styles: ['min_w:0', 'width:full', 'track_focus', 'gap:1'], action: 'Tab:on_tab;TabPrev:on_tab_prev;Confirm:save_credentials', children: children }
}

pub fn (view &ConfigurationView) render_static_credentials_ui() UiElement {
	return UiElement{
		kind:     'v_flex'
		styles:   ['margin_y:2', 'tab_group', 'gap:1.5']
		children: [
			UiElement{ kind: 'divider' },
			label('Static Credentials', ''),
			label('This method uses your AWS access key ID and secret access key, or a Bedrock API Key.', 'muted'),
			UiElement{
				kind:     'list'
				children: [
					bullet('', [
						label('For access keys: Create an IAM user in the AWS console with programmatic access', 'muted'),
						link('IAM Console', 'https://us-east-1.console.aws.amazon.com/iam/home?region=us-east-1#/users'),
					]),
					bullet('', [
						label('For Bedrock API Keys: Generate an API key from the', 'muted'),
						link('Bedrock Console', 'https://docs.aws.amazon.com/bedrock/latest/userguide/api-keys-use.html'),
					]),
					bullet('', [
						label('Attach the necessary Bedrock permissions to', 'muted'),
						link('this user', 'https://docs.aws.amazon.com/bedrock/latest/userguide/inference-prereq.html'),
					]),
					bullet('Enter either access keys OR a Bedrock API Key below (not both)', []),
				]
			},
			UiElement{ kind: 'v_flex', styles: ['gap:1'], children: [
				input_element(&view.access_key_id_editor),
				input_element(&view.secret_access_key_editor),
				input_element(&view.session_token_editor),
			] },
			UiElement{ kind: 'label', size: 'small', color: 'muted', text: 'You can also set the ZED_ACCESS_KEY_ID, ZED_SECRET_ACCESS_KEY and ZED_AWS_REGION environment variables (or ZED_BEDROCK_BEARER_TOKEN for Bedrock API Key authentication) and restart Zed.' },
			UiElement{ kind: 'label', size: 'small', color: 'muted', text: 'Set profile and endpoint_url in settings.json for an AWS profile or custom Converse endpoint. For temporary credentials, set ZED_SESSION_TOKEN.', styles: [
				'margin_top:1',
				'margin_bottom:2.5',
			] },
			UiElement{ kind: 'divider' },
			label('Using the API key', ''),
			input_element(&view.bearer_token_editor),
			UiElement{ kind: 'label', size: 'small', color: 'muted', text: 'Region is configured via ZED_AWS_REGION environment variable or settings.json (defaults to us-east-1).' },
		]
	}
}
