// vtest vflags: -ownership
module lmprovidersettings

import modules.settings.languagemodelsettings as content

struct RecordingResolver {}
fn (_ &RecordingResolver) resolve_custom_headers(provider_name &string, raw &map[string]string, reserved &[]string) CustomHeaders {
	mut values := (*raw).clone()
	values['provider'] = provider_name.clone()
	values['reserved'] = reserved.join(',')
	return CustomHeaders{values: values}
}

fn settings_content() SettingsContent {
	return SettingsContent{language_models: content.AllLanguageModelSettingsContent{
		anthropic: content.AnthropicSettingsContent{api_url: 'a', custom_headers: {'custom': 'a'}}
		anthropic_compatible: {'compat': content.AnthropicCompatibleSettingsContent{api_url: 'ac', available_models: [content.AnthropicCompatibleAvailableModel{name: 'custom', max_tokens: 128}], custom_headers: {'custom': 'ac'}}}
		bedrock: content.AmazonBedrockSettingsContent{region: 'west', endpoint_url: 'endpoint', profile: 'dev', authentication_method: .single_sign_on, guardrail_identifier: 'guard', guardrail_version: '2', allow_global: false, custom_headers: {'custom': 'b'}}
		deepseek: content.DeepseekSettingsContent{api_url: 'd'}
		google: content.GoogleSettingsContent{api_url: 'g'}
		llama_cpp: content.LlamaCppSettingsContent{api_url: 'l', context_window: u64(4096)}
		lmstudio: content.LmStudioSettingsContent{api_url: 'ls'}
		mistral: content.MistralSettingsContent{api_url: 'm', custom_headers: {'custom': 'm'}}
		ollama: content.OllamaSettingsContent{api_url: 'o', auto_discover: false, context_window: u64(8192)}
		opencode: content.OpenCodeSettingsContent{api_url: 'oc', show_zen_models: false, custom_headers: {'custom': 'oc'}}
		open_router: content.OpenRouterSettingsContent{api_url: 'or', custom_headers: {'custom': 'or'}}
		openai: content.OpenAiSettingsContent{api_url: 'oa', available_models: [content.OpenAiAvailableModel{name: 'model', max_tokens: 100}]}
		openai_compatible: {'local': content.OpenAiCompatibleSettingsContent{api_url: 'local-api', custom_headers: {'custom': 'local'}}}
		vercel_ai_gateway: content.VercelAiGatewaySettingsContent{api_url: 'v'}
		x_ai: content.XAiSettingsContent{api_url: 'x'}
		zed_dot_dev: content.ZedDotDevSettingsContent{}
	}}
}

fn test_provider_mapping_defaults_and_reserved_header_dispatch() {
	source := settings_content()
	resolver := RecordingResolver{}
	settings := from_settings(&source, &resolver)
	assert settings.anthropic.custom_headers.values['provider'] == 'Anthropic'
	assert settings.anthropic.custom_headers.values['reserved'] == 'X-Api-Key,Anthropic-Version,Anthropic-Beta'
	assert settings.bedrock.endpoint or { '' } == 'endpoint'
	assert settings.bedrock.profile_name or { '' } == 'dev'
	assert settings.bedrock.role_arn == none
	assert (settings.bedrock.authentication_method or { content.BedrockAuthMethodContent.automatic }) == .single_sign_on
	assert settings.bedrock.mantle_available_models.len == 0
	assert settings.llama_cpp.auto_discover
	assert !settings.ollama.auto_discover
	assert !settings.opencode.show_zen_models && settings.opencode.show_go_models
	assert settings.mistral.custom_headers.values['reserved'] == 'x-affinity'
	assert settings.opencode.custom_headers.values['reserved'] == 'x-opencode-session'
	assert settings.open_router.custom_headers.values['reserved'] == 'HTTP-Referer,X-Title'
	assert settings.openai.available_models[0].name == 'model'
	assert settings.anthropic_compatible['compat'].available_models[0].max_tokens == 128
	assert settings.anthropic_compatible['compat'].custom_headers.values['provider'] == 'Anthropic Compatible (compat)'
	assert settings.openai_compatible['local'].custom_headers.values['provider'] == 'OpenAI Compatible (local)'
	assert settings.zed_dot_dev.available_models.len == 0
	assert (source.language_models or { panic('source moved') }).openai != none
	assert preserved_keys == ['version']
}

fn test_empty_headers_skip_the_unavailable_external_resolver() {
	resolver := UnavailableHeaderResolver{}
	name := 'provider'.to_owned()
	assert custom_headers_from(&name, none, &empty_reserved, &resolver).values.len == 0
	assert custom_headers_from(&name, map[string]string{}, &empty_reserved, &resolver).values.len == 0
	assert name == 'provider'
}

fn test_reserved_headers_are_exact_case_insensitive_matches() {
	resolver := ProviderHeaderResolver{}
	name := 'Anthropic'
	headers := custom_headers_from(&name, {
		'authorization': 'blocked'
		'CONTENT-TYPE': 'blocked'
		'Accept': 'blocked'
		'x-API-key': 'blocked'
		'Authorization-Forwarded': 'ok'
		'X-Api-Key-Trace': 'trace'
	}, &anthropic_reserved, &resolver)
	assert headers.values == {'authorization-forwarded': 'ok', 'x-api-key-trace': 'trace'}
}

fn test_invalid_headers_do_not_drop_valid_neighbors() {
	resolver := ProviderHeaderResolver{}
	name := 'Test'
	headers := custom_headers_from(&name, {
		'Bad Name': 'bad'
		'': 'bad'
		'X:Colon': 'bad'
		'X-Newline': 'line1\nline2'
		'X-Delete': '\x7f'
		'X-Allowed': 'a\tb'
		'X-Empty': ''
	}, &empty_reserved, &resolver)
	assert headers.values == {'x-allowed': 'a\tb', 'x-empty': ''}
}

fn test_provider_settings_resolve_real_headers() {
	source := settings_content()
	resolver := ProviderHeaderResolver{}
	settings := from_settings(&source, &resolver)
	assert settings.anthropic_compatible['compat'].custom_headers.values['custom'] == 'ac'
	assert settings.openai_compatible['local'].custom_headers.values['custom'] == 'local'
	assert settings.bedrock.custom_headers.values['custom'] == 'b'
	assert settings.google.custom_headers.values.len == 0
}
