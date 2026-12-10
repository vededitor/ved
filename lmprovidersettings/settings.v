// SPDX-License-Identifier: GPL-3.0-or-later
module lmprovidersettings

import languagemodelsettings as content

pub const preserved_keys = ['version']
pub const anthropic_reserved = ['X-Api-Key', 'Anthropic-Version', 'Anthropic-Beta']
pub const bedrock_reserved = ['host', 'x-amz-date', 'x-amz-security-token', 'x-amz-content-sha256', 'amz-sdk-invocation-id', 'amz-sdk-request']
pub const mistral_reserved = ['x-affinity']
pub const opencode_reserved = ['x-opencode-session']
pub const openrouter_reserved = ['HTTP-Referer', 'X-Title']
pub const empty_reserved = []string{}

pub struct CustomHeaders implements IClone {
pub:
 values map[string]string
}

// The provider module owns environment interpolation, validation, warnings, and
// reserved-header policy. This typed adapter keeps that dependency explicit.
pub interface HeaderResolver {
 resolve_custom_headers(provider_name &string, raw &map[string]string, reserved &[]string) CustomHeaders
}

pub struct UnavailableHeaderResolver {}
pub fn (_ &UnavailableHeaderResolver) resolve_custom_headers(provider_name &string, raw &map[string]string, reserved &[]string) CustomHeaders {
 panic('provider.resolve_custom_headers adapter is not connected for ${*provider_name}')
}

pub fn custom_headers_from(provider_name &string, raw ?map[string]string, reserved &[]string, resolver &HeaderResolver) CustomHeaders {
 if headers := raw {
  if headers.len > 0 { return resolver.resolve_custom_headers(provider_name, &headers, reserved) }
 }
 return CustomHeaders{}
}

// Output payloads retain each provider's exact typed model settings. Provider
// modules can adapt these data records without losing model-specific fields.
pub struct ProviderSettings[T] {
pub:
 api_url string
 available_models []T
 custom_headers CustomHeaders
 auto_discover bool
 context_window ?u64
 show_zen_models bool
 show_go_models bool
}

pub struct BedrockSettings {
pub:
 available_models []content.BedrockAvailableModel
 mantle_available_models []content.BedrockMantleAvailableModel
 custom_headers CustomHeaders
 region ?string
 endpoint ?string
 profile_name ?string
 role_arn ?string
 authentication_method ?content.BedrockAuthMethodContent
 allow_global ?bool
 guardrail_identifier ?string
 guardrail_version ?string
}

pub struct CloudSettings {
pub:
 available_models []content.ZedDotDevAvailableModel
}

pub struct SettingsContent {
pub:
 language_models ?content.AllLanguageModelSettingsContent
}

pub struct AllLanguageModelSettings {
pub:
 anthropic ProviderSettings[content.AnthropicAvailableModel]
 deepseek ProviderSettings[content.DeepseekAvailableModel]
 google ProviderSettings[content.GoogleAvailableModel]
 llama_cpp ProviderSettings[content.LlamaCppAvailableModel]
 lmstudio ProviderSettings[content.LmStudioAvailableModel]
 mistral ProviderSettings[content.MistralAvailableModel]
 ollama ProviderSettings[content.OllamaAvailableModel]
 opencode ProviderSettings[content.OpenCodeAvailableModel]
 open_router ProviderSettings[content.OpenRouterAvailableModel]
 openai ProviderSettings[content.OpenAiAvailableModel]
 vercel_ai_gateway ProviderSettings[content.VercelAiGatewayAvailableModel]
 x_ai ProviderSettings[content.XaiAvailableModel]
 bedrock BedrockSettings
 anthropic_compatible map[string]ProviderSettings[content.AnthropicCompatibleAvailableModel]
 openai_compatible map[string]ProviderSettings[content.OpenAiCompatibleAvailableModel]
 zed_dot_dev CloudSettings
}

pub fn from_settings(settings &SettingsContent, resolver &HeaderResolver) AllLanguageModelSettings {
 source := settings.language_models or { panic('language_models not resolved') }
 language_models := source.clone()
 anthropic := language_models.anthropic or { panic("anthropic not resolved") }
 deepseek := language_models.deepseek or { panic("deepseek not resolved") }
 google := language_models.google or { panic("google not resolved") }
 llama_cpp := language_models.llama_cpp or { panic("llama_cpp not resolved") }
 lmstudio := language_models.lmstudio or { panic("lmstudio not resolved") }
 mistral := language_models.mistral or { panic("mistral not resolved") }
 ollama := language_models.ollama or { panic("ollama not resolved") }
 opencode := language_models.opencode or { panic("opencode not resolved") }
 open_router := language_models.open_router or { panic("open_router not resolved") }
 openai := language_models.openai or { panic("openai not resolved") }
 vercel_ai_gateway := language_models.vercel_ai_gateway or { panic("vercel_ai_gateway not resolved") }
 x_ai := language_models.x_ai or { panic("x_ai not resolved") }
 bedrock := language_models.bedrock or { panic("bedrock not resolved") }
 anthropic_compatible := (language_models.anthropic_compatible or { panic("anthropic_compatible not resolved") }).clone()
 openai_compatible := (language_models.openai_compatible or { panic("openai_compatible not resolved") }).clone()
 zed_dot_dev := language_models.zed_dot_dev or { panic("zed_dot_dev not resolved") }
 mut anthropic_map := map[string]ProviderSettings[content.AnthropicCompatibleAvailableModel]{}
 for key, value in anthropic_compatible {
  label := 'Anthropic Compatible (${key})'
  anthropic_map[key.clone()] = ProviderSettings[content.AnthropicCompatibleAvailableModel]{
   api_url: value.api_url.clone()
   available_models: value.available_models.clone()
   custom_headers: custom_headers_from(&label, value.custom_headers, &anthropic_reserved, resolver)
  }
 }
 mut openai_map := map[string]ProviderSettings[content.OpenAiCompatibleAvailableModel]{}
 for key, value in openai_compatible {
  label := 'OpenAI Compatible (${key})'
  openai_map[key.clone()] = ProviderSettings[content.OpenAiCompatibleAvailableModel]{
   api_url: value.api_url.clone()
   available_models: value.available_models.clone()
   custom_headers: custom_headers_from(&label, value.custom_headers, &empty_reserved, resolver)
  }
 }
 provider_label_0 := 'Anthropic'
 provider_label_1 := 'DeepSeek'
 provider_label_2 := 'Google AI'
 provider_label_3 := 'llama.cpp'
 provider_label_4 := 'LM Studio'
 provider_label_5 := 'Mistral'
 provider_label_6 := 'Ollama'
 provider_label_7 := 'OpenCode'
 provider_label_8 := 'OpenRouter'
 provider_label_9 := 'OpenAI'
 provider_label_10 := 'Vercel AI Gateway'
 provider_label_11 := 'xAI'
 provider_label_12 := 'Amazon Bedrock'
 return AllLanguageModelSettings{
  anthropic: ProviderSettings[content.AnthropicAvailableModel]{
   api_url: anthropic.api_url or { panic('anthropic.api_url not resolved') }
   available_models: anthropic.available_models or { []content.AnthropicAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_0, anthropic.custom_headers, &anthropic_reserved, resolver)
  }
  deepseek: ProviderSettings[content.DeepseekAvailableModel]{
   api_url: deepseek.api_url or { panic('deepseek.api_url not resolved') }
   available_models: deepseek.available_models or { []content.DeepseekAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_1, deepseek.custom_headers, &empty_reserved, resolver)
  }
  google: ProviderSettings[content.GoogleAvailableModel]{
   api_url: google.api_url or { panic('google.api_url not resolved') }
   available_models: google.available_models or { []content.GoogleAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_2, google.custom_headers, &empty_reserved, resolver)
  }
  llama_cpp: ProviderSettings[content.LlamaCppAvailableModel]{
   api_url: llama_cpp.api_url or { panic('llama_cpp.api_url not resolved') }
   available_models: llama_cpp.available_models or { []content.LlamaCppAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_3, llama_cpp.custom_headers, &empty_reserved, resolver)
   auto_discover: llama_cpp.auto_discover or { true }
   context_window: llama_cpp.context_window
  }
  lmstudio: ProviderSettings[content.LmStudioAvailableModel]{
   api_url: lmstudio.api_url or { panic('lmstudio.api_url not resolved') }
   available_models: lmstudio.available_models or { []content.LmStudioAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_4, lmstudio.custom_headers, &empty_reserved, resolver)
  }
  mistral: ProviderSettings[content.MistralAvailableModel]{
   api_url: mistral.api_url or { panic('mistral.api_url not resolved') }
   available_models: mistral.available_models or { []content.MistralAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_5, mistral.custom_headers, &mistral_reserved, resolver)
  }
  ollama: ProviderSettings[content.OllamaAvailableModel]{
   api_url: ollama.api_url or { panic('ollama.api_url not resolved') }
   available_models: ollama.available_models or { []content.OllamaAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_6, ollama.custom_headers, &empty_reserved, resolver)
   auto_discover: ollama.auto_discover or { true }
   context_window: ollama.context_window
  }
  opencode: ProviderSettings[content.OpenCodeAvailableModel]{
   api_url: opencode.api_url or { panic('opencode.api_url not resolved') }
   available_models: opencode.available_models or { []content.OpenCodeAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_7, opencode.custom_headers, &opencode_reserved, resolver)
   show_zen_models: opencode.show_zen_models or { true }
   show_go_models: opencode.show_go_models or { true }
  }
  open_router: ProviderSettings[content.OpenRouterAvailableModel]{
   api_url: open_router.api_url or { panic('open_router.api_url not resolved') }
   available_models: open_router.available_models or { []content.OpenRouterAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_8, open_router.custom_headers, &openrouter_reserved, resolver)
  }
  openai: ProviderSettings[content.OpenAiAvailableModel]{
   api_url: openai.api_url or { panic('openai.api_url not resolved') }
   available_models: openai.available_models or { []content.OpenAiAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_9, openai.custom_headers, &empty_reserved, resolver)
  }
  vercel_ai_gateway: ProviderSettings[content.VercelAiGatewayAvailableModel]{
   api_url: vercel_ai_gateway.api_url or { panic('vercel_ai_gateway.api_url not resolved') }
   available_models: vercel_ai_gateway.available_models or { []content.VercelAiGatewayAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_10, vercel_ai_gateway.custom_headers, &empty_reserved, resolver)
  }
  x_ai: ProviderSettings[content.XaiAvailableModel]{
   api_url: x_ai.api_url or { panic('x_ai.api_url not resolved') }
   available_models: x_ai.available_models or { []content.XaiAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_11, x_ai.custom_headers, &empty_reserved, resolver)
  }
  bedrock: BedrockSettings{
   available_models: bedrock.available_models or { []content.BedrockAvailableModel{} }
   mantle_available_models: bedrock.mantle_available_models or { []content.BedrockMantleAvailableModel{} }
   custom_headers: custom_headers_from(&provider_label_12, bedrock.custom_headers, &bedrock_reserved, resolver)
   region: bedrock.region
   endpoint: bedrock.endpoint_url // todo(should be api_url)
   profile_name: bedrock.profile
   role_arn: none // todo(was never a setting for this...)
   authentication_method: bedrock.authentication_method
   allow_global: bedrock.allow_global
   guardrail_identifier: bedrock.guardrail_identifier
   guardrail_version: bedrock.guardrail_version
  }
  anthropic_compatible: anthropic_map
  openai_compatible: openai_map
  zed_dot_dev: CloudSettings{available_models: zed_dot_dev.available_models or { []content.ZedDotDevAvailableModel{} }}
 }
}
