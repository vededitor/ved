// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

pub const copilot_oauth_env_var = 'GH_COPILOT_TOKEN'
pub const github_copilot_oauth_env_var = 'GITHUB_COPILOT_TOKEN'
pub const copilot_api_version = '2026-08-01'
pub const default_api_endpoint = 'https://api.githubcopilot.com'

pub struct Configuration implements IClone {
pub:
	enterprise_uri ?string
}

pub fn (configuration &Configuration) oauth_domain() string {
	if uri := configuration.enterprise_uri { return parse_domain(&uri) }
	return 'github.com'
}

pub fn (configuration &Configuration) graphql_url() string {
	if uri := configuration.enterprise_uri { return 'https://api.${parse_domain(&uri)}/graphql' }
	return 'https://api.github.com/graphql'
}

pub fn (configuration &Configuration) credentials_url() string {
	return 'https://${configuration.oauth_domain()}/copilot-agent'
}

pub fn (_ &Configuration) chat_completions_url(endpoint &string) string {
	return '${*endpoint}/chat/completions'
}

pub fn (_ &Configuration) responses_url(endpoint &string) string { return '${*endpoint}/responses' }

pub fn (_ &Configuration) messages_url(endpoint &string) string {
	return '${*endpoint}/v1/messages'
}

pub fn (_ &Configuration) models_url(endpoint &string) string { return '${*endpoint}/models' }

pub fn (configuration &Configuration) device_code_url() string {
	return 'https://${configuration.oauth_domain()}/login/device/code'
}

pub fn (configuration &Configuration) access_token_url() string {
	return 'https://${configuration.oauth_domain()}/login/oauth/access_token'
}

pub fn parse_domain(uri &string) string {
	trimmed := uri.trim_right('/')
	stripped := if trimmed.starts_with('https://') {
		trimmed[8..].clone()
	} else if trimmed.starts_with('http://') {
		trimmed[7..].clone()
	} else {
		trimmed.clone()
	}
	return stripped.all_before('/').clone()
}

pub enum ChatLocation {
	panel
	editor
	editing_session
	terminal
	agent
	other
}

pub fn (location ChatLocation) to_intent_string() string {
	return match location {
		.panel { 'conversation-panel' }
		.editor { 'conversation-inline' }
		.editing_session { 'conversation-edits' }
		.terminal { 'conversation-terminal' }
		.agent { 'conversation-agent' }
		.other { 'conversation-other' }
	}
}
