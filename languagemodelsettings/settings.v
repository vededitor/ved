// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelsettings

import json2
import strconv

// Owned strings represent immutable Rust Arc<str> map keys by value. Cloning a
// settings object creates independent mutable containers, preserving Rust Clone.
pub enum ReasoningEffort { none minimal low medium high xhigh max }
pub enum ModelModeKind { default_mode @[json: 'default'] thinking adaptive }
pub struct ModelMode implements IClone {
pub mut:
 kind ModelModeKind @[json: 'type']
 budget_tokens ?u32
}
pub type KeepAlive = i64 | string
pub type BedrockThinkingSettings = bool | BedrockThinkingConfigSettings

pub enum BedrockMantleProtocolContent {
 chat_completions
 responses
}

pub enum BedrockAuthMethodContent {
 named_profile
 single_sign_on @[json: 'sso']
 api_key
 automatic @[json: 'default']
}

pub enum OpenCodeApiProtocol {
 anthropic
 openai_responses
 openai_chat
 google
}

pub enum OpenCodeModelSubscription {
 zen
 go
}

pub enum ZedDotDevAvailableProvider {
 anthropic
 openai
 google
}

pub enum DataCollection {
 allow
 disallow
}

pub struct AllLanguageModelSettingsContent implements IClone {
pub mut:
 anthropic ?AnthropicSettingsContent
 anthropic_compatible ?map[string]AnthropicCompatibleSettingsContent
 bedrock ?AmazonBedrockSettingsContent
 deepseek ?DeepseekSettingsContent
 google ?GoogleSettingsContent
 llama_cpp ?LlamaCppSettingsContent @[json: 'llama.cpp']
 lmstudio ?LmStudioSettingsContent
 mistral ?MistralSettingsContent
 ollama ?OllamaSettingsContent
 opencode ?OpenCodeSettingsContent
 open_router ?OpenRouterSettingsContent
 openai ?OpenAiSettingsContent
 openai_compatible ?map[string]OpenAiCompatibleSettingsContent
 vercel_ai_gateway ?VercelAiGatewaySettingsContent
 x_ai ?XAiSettingsContent
 zed_dot_dev ?ZedDotDevSettingsContent @[json: 'zed.dev']
}

pub struct AnthropicSettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]AnthropicAvailableModel
 custom_headers ?map[string]string
}

pub struct AnthropicCompatibleSettingsContent implements IClone {
pub mut:
 api_url string
 available_models []AnthropicCompatibleAvailableModel
 custom_headers ?map[string]string
}

pub struct AnthropicCompatibleAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 tool_override ?string
 max_output_tokens ?u64
 default_temperature ?Temperature
 extra_beta_headers []string
 mode ?ModelMode
 capabilities AnthropicCompatibleModelCapabilities
}

pub struct AnthropicCompatibleModelCapabilities implements IClone {
pub mut:
 tools bool = true
 images bool
 prompt_caching bool
}

pub struct AnthropicAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 tool_override ?string
 cache_configuration ?LanguageModelCacheConfiguration
 max_output_tokens ?u64
 default_temperature ?Temperature
 extra_beta_headers []string
 supports_fast_mode ?bool
 mode ?ModelMode
}

pub struct AmazonBedrockSettingsContent implements IClone {
pub mut:
 available_models ?[]BedrockAvailableModel
 mantle_available_models ?[]BedrockMantleAvailableModel
 custom_headers ?map[string]string
 endpoint_url ?string
 region ?string
 profile ?string
 authentication_method ?BedrockAuthMethodContent
 allow_global ?bool
 guardrail_identifier ?string
 guardrail_version ?string
}

pub struct BedrockAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 cache_configuration ?LanguageModelCacheConfiguration
 max_output_tokens ?u64
 default_temperature ?Temperature
 supports_tools ?bool
 supports_images ?bool
 thinking ?BedrockThinkingSettings
}

pub struct BedrockThinkingConfigSettings implements IClone {
pub mut:
 adaptive ?bool
 has_xhigh ?bool
 budget_tokens ?u64
}

pub struct BedrockMantleAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 protocol BedrockMantleProtocolContent
 supports_tools ?bool
 supports_images ?bool
 supports_thinking ?bool
}

pub struct OllamaSettingsContent implements IClone {
pub mut:
 api_url ?string
 auto_discover ?bool
 available_models ?[]OllamaAvailableModel
 context_window ?u64
 custom_headers ?map[string]string
}

pub struct OllamaAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 keep_alive ?KeepAlive
 supports_tools ?bool
 supports_images ?bool
 supports_thinking ?bool
}

pub struct OpenCodeSettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]OpenCodeAvailableModel
 custom_headers ?map[string]string
 show_zen_models ?bool
 show_go_models ?bool
}

pub struct OpenCodeAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 protocol ?OpenCodeApiProtocol
 subscription ?OpenCodeModelSubscription
 custom_model_api_url ?string
 reasoning_effort_levels ?[]ReasoningEffort
 interleaved_reasoning bool
}

pub struct LmStudioSettingsContent implements IClone {
pub mut:
 api_url ?string
 api_key ?string
 available_models ?[]LmStudioAvailableModel
 custom_headers ?map[string]string
}

pub struct LmStudioAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 supports_tool_calls bool
 supports_images bool
}

pub struct LlamaCppSettingsContent implements IClone {
pub mut:
 api_url ?string
 auto_discover ?bool
 available_models ?[]LlamaCppAvailableModel
 context_window ?u64
 custom_headers ?map[string]string
}

pub struct LlamaCppAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 supports_tools ?bool
 supports_images ?bool
 supports_thinking ?bool
}

pub struct DeepseekSettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]DeepseekAvailableModel
 custom_headers ?map[string]string
}

pub struct DeepseekAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
}

pub struct MistralSettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]MistralAvailableModel
 custom_headers ?map[string]string
}

pub struct MistralAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 max_completion_tokens ?u64
 supports_tools ?bool
 supports_images ?bool
 supports_thinking ?bool
}

pub struct OpenAiSettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]OpenAiAvailableModel
 custom_headers ?map[string]string
}

pub struct OpenAiAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 max_completion_tokens ?u64
 reasoning_effort ?ReasoningEffort
 capabilities OpenAiModelCapabilities
}

pub struct OpenAiCompatibleSettingsContent implements IClone {
pub mut:
 api_url string
 available_models []OpenAiCompatibleAvailableModel
 custom_headers ?map[string]string
}

pub struct OpenAiModelCapabilities implements IClone {
pub mut:
 chat_completions bool = true
 images bool = true
}

pub struct OpenAiCompatibleAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 max_completion_tokens ?u64
 reasoning_effort ?ReasoningEffort
 capabilities OpenAiCompatibleModelCapabilities
}

pub struct OpenAiCompatibleModelCapabilities implements IClone {
pub mut:
 tools bool = true
 images bool
 parallel_tool_calls bool
 prompt_cache_key bool
 chat_completions bool = true
 interleaved_reasoning bool
 max_tokens_parameter bool
}

pub struct VercelAiGatewaySettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]VercelAiGatewayAvailableModel
 custom_headers ?map[string]string
}

pub struct VercelAiGatewayAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 max_completion_tokens ?u64
 capabilities OpenAiCompatibleModelCapabilities
}

pub struct GoogleSettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]GoogleAvailableModel
 custom_headers ?map[string]string
}

pub struct GoogleAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 mode ?ModelMode
}

pub struct XAiSettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]XaiAvailableModel
 custom_headers ?map[string]string
}

pub struct XaiAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 max_completion_tokens ?u64
 supports_images ?bool
 supports_tools ?bool
 parallel_tool_calls ?bool
}

pub struct ZedDotDevSettingsContent implements IClone {
pub mut:
 available_models ?[]ZedDotDevAvailableModel
}

pub struct ZedDotDevAvailableModel implements IClone {
pub mut:
 provider ZedDotDevAvailableProvider
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 max_completion_tokens ?u64
 tool_override ?string
 cache_configuration ?LanguageModelCacheConfiguration
 default_temperature ?Temperature
 extra_beta_headers []string
 mode ?ModelMode
}

pub struct OpenRouterSettingsContent implements IClone {
pub mut:
 api_url ?string
 available_models ?[]OpenRouterAvailableModel
 custom_headers ?map[string]string
}

pub struct OpenRouterAvailableModel implements IClone {
pub mut:
 name string
 display_name ?string
 max_tokens u64
 max_output_tokens ?u64
 max_completion_tokens ?u64
 supports_tools ?bool
 supports_images ?bool
 mode ?ModelMode
 reasoning_effort ?ReasoningEffort
 provider ?OpenRouterProvider
}

pub struct OpenRouterProvider implements IClone {
pub mut:
 order ?[]string
 allow_fallbacks bool = true
 require_parameters bool
 data_collection DataCollection
 only ?[]string
 ignore ?[]string
 quantizations ?[]string
 sort ?string
}

pub struct LanguageModelCacheConfiguration implements IClone {
pub mut:
 max_cache_anchors u64
 should_speculate bool
 min_total_token u64
}

pub fn anthropic_capabilities_default() AnthropicCompatibleModelCapabilities { return AnthropicCompatibleModelCapabilities{} }
pub fn keep_alive_indefinite() KeepAlive { return i64(-1) }
pub fn keep_alive_default() KeepAlive { return keep_alive_indefinite() }
pub fn openai_capabilities_default() OpenAiModelCapabilities { return OpenAiModelCapabilities{} }
pub fn compatible_capabilities_default() OpenAiCompatibleModelCapabilities { return OpenAiCompatibleModelCapabilities{} }
pub fn default_true() bool { return true }
pub fn (mut value ReasoningEffort) merge_from(other &ReasoningEffort) { value = *other }
pub fn (mut value ModelMode) merge_from(other &ModelMode) { value.kind = other.kind; value.budget_tokens = other.budget_tokens }

pub fn (mut target AllLanguageModelSettingsContent) merge_from(source &AllLanguageModelSettingsContent) {
 if incoming := source.anthropic {
  if old := target.anthropic {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.anthropic = merged
  } else { target.anthropic = incoming.clone() }
 }
 if incoming := source.anthropic_compatible {
  mut merged := if old := target.anthropic_compatible { old.clone() } else { map[string]AnthropicCompatibleSettingsContent{} }
  for key, value in incoming {
   if key in merged {
    mut entry := merged[key].clone()
    entry.merge_from(&value)
    merged[key] = entry
   } else { merged[key] = value.clone() }
  }
  target.anthropic_compatible = merged
 }
 if incoming := source.bedrock {
  if old := target.bedrock {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.bedrock = merged
  } else { target.bedrock = incoming.clone() }
 }
 if incoming := source.deepseek {
  if old := target.deepseek {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.deepseek = merged
  } else { target.deepseek = incoming.clone() }
 }
 if incoming := source.google {
  if old := target.google {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.google = merged
  } else { target.google = incoming.clone() }
 }
 if incoming := source.llama_cpp {
  if old := target.llama_cpp {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.llama_cpp = merged
  } else { target.llama_cpp = incoming.clone() }
 }
 if incoming := source.lmstudio {
  if old := target.lmstudio {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.lmstudio = merged
  } else { target.lmstudio = incoming.clone() }
 }
 if incoming := source.mistral {
  if old := target.mistral {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.mistral = merged
  } else { target.mistral = incoming.clone() }
 }
 if incoming := source.ollama {
  if old := target.ollama {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.ollama = merged
  } else { target.ollama = incoming.clone() }
 }
 if incoming := source.opencode {
  if old := target.opencode {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.opencode = merged
  } else { target.opencode = incoming.clone() }
 }
 if incoming := source.open_router {
  if old := target.open_router {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.open_router = merged
  } else { target.open_router = incoming.clone() }
 }
 if incoming := source.openai {
  if old := target.openai {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.openai = merged
  } else { target.openai = incoming.clone() }
 }
 if incoming := source.openai_compatible {
  mut merged := if old := target.openai_compatible { old.clone() } else { map[string]OpenAiCompatibleSettingsContent{} }
  for key, value in incoming {
   if key in merged {
    mut entry := merged[key].clone()
    entry.merge_from(&value)
    merged[key] = entry
   } else { merged[key] = value.clone() }
  }
  target.openai_compatible = merged
 }
 if incoming := source.vercel_ai_gateway {
  if old := target.vercel_ai_gateway {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.vercel_ai_gateway = merged
  } else { target.vercel_ai_gateway = incoming.clone() }
 }
 if incoming := source.x_ai {
  if old := target.x_ai {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.x_ai = merged
  } else { target.x_ai = incoming.clone() }
 }
 if incoming := source.zed_dot_dev {
  if old := target.zed_dot_dev {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.zed_dot_dev = merged
  } else { target.zed_dot_dev = incoming.clone() }
 }
}

pub fn (mut target AnthropicSettingsContent) merge_from(source &AnthropicSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target AnthropicCompatibleSettingsContent) merge_from(source &AnthropicCompatibleSettingsContent) {
 target.api_url = source.api_url.clone()
 target.available_models = source.available_models.clone()
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target AnthropicCompatibleAvailableModel) merge_from(source &AnthropicCompatibleAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.tool_override { target.tool_override = incoming.clone() }
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.default_temperature { target.default_temperature = incoming }
 target.extra_beta_headers = source.extra_beta_headers.clone()
 if incoming := source.mode { target.mode = incoming }
 target.capabilities.merge_from(&source.capabilities)
}

pub fn (mut target AnthropicCompatibleModelCapabilities) merge_from(source &AnthropicCompatibleModelCapabilities) {
 target.tools = source.tools
 target.images = source.images
 target.prompt_caching = source.prompt_caching
}

pub fn (mut target AnthropicAvailableModel) merge_from(source &AnthropicAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.tool_override { target.tool_override = incoming.clone() }
 if incoming := source.cache_configuration {
  if old := target.cache_configuration {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.cache_configuration = merged
  } else { target.cache_configuration = incoming.clone() }
 }
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.default_temperature { target.default_temperature = incoming }
 target.extra_beta_headers = source.extra_beta_headers.clone()
 if incoming := source.supports_fast_mode { target.supports_fast_mode = incoming }
 if incoming := source.mode { target.mode = incoming }
}

pub fn (mut target AmazonBedrockSettingsContent) merge_from(source &AmazonBedrockSettingsContent) {
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.mantle_available_models { target.mantle_available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
 if incoming := source.endpoint_url { target.endpoint_url = incoming.clone() }
 if incoming := source.region { target.region = incoming.clone() }
 if incoming := source.profile { target.profile = incoming.clone() }
 if incoming := source.authentication_method { target.authentication_method = incoming }
 if incoming := source.allow_global { target.allow_global = incoming }
 if incoming := source.guardrail_identifier { target.guardrail_identifier = incoming.clone() }
 if incoming := source.guardrail_version { target.guardrail_version = incoming.clone() }
}

pub fn (mut target BedrockAvailableModel) merge_from(source &BedrockAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.cache_configuration {
  if old := target.cache_configuration {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.cache_configuration = merged
  } else { target.cache_configuration = incoming.clone() }
 }
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.default_temperature { target.default_temperature = incoming }
 if incoming := source.supports_tools { target.supports_tools = incoming }
 if incoming := source.supports_images { target.supports_images = incoming }
 if incoming := source.thinking { target.thinking = incoming.clone() }
}

pub fn (mut target BedrockThinkingConfigSettings) merge_from(source &BedrockThinkingConfigSettings) {
 if incoming := source.adaptive { target.adaptive = incoming }
 if incoming := source.has_xhigh { target.has_xhigh = incoming }
 if incoming := source.budget_tokens { target.budget_tokens = incoming }
}

pub fn (mut target BedrockMantleAvailableModel) merge_from(source &BedrockMantleAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 target.protocol = source.protocol
 if incoming := source.supports_tools { target.supports_tools = incoming }
 if incoming := source.supports_images { target.supports_images = incoming }
 if incoming := source.supports_thinking { target.supports_thinking = incoming }
}

pub fn (mut target OllamaSettingsContent) merge_from(source &OllamaSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.auto_discover { target.auto_discover = incoming }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.context_window { target.context_window = incoming }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target OllamaAvailableModel) merge_from(source &OllamaAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.keep_alive { target.keep_alive = incoming.clone() }
 if incoming := source.supports_tools { target.supports_tools = incoming }
 if incoming := source.supports_images { target.supports_images = incoming }
 if incoming := source.supports_thinking { target.supports_thinking = incoming }
}

pub fn (mut target OpenCodeSettingsContent) merge_from(source &OpenCodeSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
 if incoming := source.show_zen_models { target.show_zen_models = incoming }
 if incoming := source.show_go_models { target.show_go_models = incoming }
}

pub fn (mut target OpenCodeAvailableModel) merge_from(source &OpenCodeAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.protocol { target.protocol = incoming }
 if incoming := source.subscription { target.subscription = incoming }
 if incoming := source.custom_model_api_url { target.custom_model_api_url = incoming.clone() }
 if incoming := source.reasoning_effort_levels { target.reasoning_effort_levels = incoming.clone() }
 target.interleaved_reasoning = source.interleaved_reasoning
}

pub fn (mut target LmStudioSettingsContent) merge_from(source &LmStudioSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.api_key { target.api_key = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target LmStudioAvailableModel) merge_from(source &LmStudioAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 target.supports_tool_calls = source.supports_tool_calls
 target.supports_images = source.supports_images
}

pub fn (mut target LlamaCppSettingsContent) merge_from(source &LlamaCppSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.auto_discover { target.auto_discover = incoming }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.context_window { target.context_window = incoming }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target LlamaCppAvailableModel) merge_from(source &LlamaCppAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.supports_tools { target.supports_tools = incoming }
 if incoming := source.supports_images { target.supports_images = incoming }
 if incoming := source.supports_thinking { target.supports_thinking = incoming }
}

pub fn (mut target DeepseekSettingsContent) merge_from(source &DeepseekSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target DeepseekAvailableModel) merge_from(source &DeepseekAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
}

pub fn (mut target MistralSettingsContent) merge_from(source &MistralSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target MistralAvailableModel) merge_from(source &MistralAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.max_completion_tokens { target.max_completion_tokens = incoming }
 if incoming := source.supports_tools { target.supports_tools = incoming }
 if incoming := source.supports_images { target.supports_images = incoming }
 if incoming := source.supports_thinking { target.supports_thinking = incoming }
}

pub fn (mut target OpenAiSettingsContent) merge_from(source &OpenAiSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target OpenAiAvailableModel) merge_from(source &OpenAiAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.max_completion_tokens { target.max_completion_tokens = incoming }
 if incoming := source.reasoning_effort { target.reasoning_effort = incoming }
 target.capabilities.merge_from(&source.capabilities)
}

pub fn (mut target OpenAiCompatibleSettingsContent) merge_from(source &OpenAiCompatibleSettingsContent) {
 target.api_url = source.api_url.clone()
 target.available_models = source.available_models.clone()
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target OpenAiModelCapabilities) merge_from(source &OpenAiModelCapabilities) {
 target.chat_completions = source.chat_completions
 target.images = source.images
}

pub fn (mut target OpenAiCompatibleAvailableModel) merge_from(source &OpenAiCompatibleAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.max_completion_tokens { target.max_completion_tokens = incoming }
 if incoming := source.reasoning_effort { target.reasoning_effort = incoming }
 target.capabilities.merge_from(&source.capabilities)
}

pub fn (mut target OpenAiCompatibleModelCapabilities) merge_from(source &OpenAiCompatibleModelCapabilities) {
 target.tools = source.tools
 target.images = source.images
 target.parallel_tool_calls = source.parallel_tool_calls
 target.prompt_cache_key = source.prompt_cache_key
 target.chat_completions = source.chat_completions
 target.interleaved_reasoning = source.interleaved_reasoning
 target.max_tokens_parameter = source.max_tokens_parameter
}

pub fn (mut target VercelAiGatewaySettingsContent) merge_from(source &VercelAiGatewaySettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target VercelAiGatewayAvailableModel) merge_from(source &VercelAiGatewayAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.max_completion_tokens { target.max_completion_tokens = incoming }
 target.capabilities.merge_from(&source.capabilities)
}

pub fn (mut target GoogleSettingsContent) merge_from(source &GoogleSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target GoogleAvailableModel) merge_from(source &GoogleAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.mode { target.mode = incoming }
}

pub fn (mut target XAiSettingsContent) merge_from(source &XAiSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target XaiAvailableModel) merge_from(source &XaiAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.max_completion_tokens { target.max_completion_tokens = incoming }
 if incoming := source.supports_images { target.supports_images = incoming }
 if incoming := source.supports_tools { target.supports_tools = incoming }
 if incoming := source.parallel_tool_calls { target.parallel_tool_calls = incoming }
}

pub fn (mut target ZedDotDevSettingsContent) merge_from(source &ZedDotDevSettingsContent) {
 if incoming := source.available_models { target.available_models = incoming.clone() }
}

pub fn (mut target ZedDotDevAvailableModel) merge_from(source &ZedDotDevAvailableModel) {
 target.provider = source.provider
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.max_completion_tokens { target.max_completion_tokens = incoming }
 if incoming := source.tool_override { target.tool_override = incoming.clone() }
 if incoming := source.cache_configuration {
  if old := target.cache_configuration {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.cache_configuration = merged
  } else { target.cache_configuration = incoming.clone() }
 }
 if incoming := source.default_temperature { target.default_temperature = incoming }
 target.extra_beta_headers = source.extra_beta_headers.clone()
 if incoming := source.mode { target.mode = incoming }
}

pub fn (mut target OpenRouterSettingsContent) merge_from(source &OpenRouterSettingsContent) {
 if incoming := source.api_url { target.api_url = incoming.clone() }
 if incoming := source.available_models { target.available_models = incoming.clone() }
 if incoming := source.custom_headers {
  mut merged := if old := target.custom_headers { old.clone() } else { map[string]string{} }
  for key, value in incoming {
   merged[key] = value.clone()
  }
  target.custom_headers = merged
 }
}

pub fn (mut target OpenRouterAvailableModel) merge_from(source &OpenRouterAvailableModel) {
 target.name = source.name.clone()
 if incoming := source.display_name { target.display_name = incoming.clone() }
 target.max_tokens = source.max_tokens
 if incoming := source.max_output_tokens { target.max_output_tokens = incoming }
 if incoming := source.max_completion_tokens { target.max_completion_tokens = incoming }
 if incoming := source.supports_tools { target.supports_tools = incoming }
 if incoming := source.supports_images { target.supports_images = incoming }
 if incoming := source.mode { target.mode = incoming }
 if incoming := source.reasoning_effort { target.reasoning_effort = incoming }
 if incoming := source.provider {
  if old := target.provider {
   mut merged := old.clone()
   merged.merge_from(&incoming)
   target.provider = merged
  } else { target.provider = incoming.clone() }
 }
}

pub fn (mut target OpenRouterProvider) merge_from(source &OpenRouterProvider) {
 if incoming := source.order { target.order = incoming.clone() }
 target.allow_fallbacks = source.allow_fallbacks
 target.require_parameters = source.require_parameters
 target.data_collection = source.data_collection
 if incoming := source.only { target.only = incoming.clone() }
 if incoming := source.ignore { target.ignore = incoming.clone() }
 if incoming := source.quantizations { target.quantizations = incoming.clone() }
 if incoming := source.sort { target.sort = incoming.clone() }
}

pub fn (mut target LanguageModelCacheConfiguration) merge_from(source &LanguageModelCacheConfiguration) {
 target.max_cache_anchors = source.max_cache_anchors
 target.should_speculate = source.should_speculate
 target.min_total_token = source.min_total_token
}

// Serde is an external-module integration boundary; these codecs use V JSON.
pub fn decode_settings(text &string) !AllLanguageModelSettingsContent { inspection:=shape_json(text)!;raw:=json2.decode[json2.Any](inspection,strict:true)!; validate_settings_shape(&raw,'AllLanguageModelSettingsContent')!;return json2.decode[AllLanguageModelSettingsContent](*text, strict:true) }
pub fn encode_settings(settings &AllLanguageModelSettingsContent) string { return round_temperature_tokens(json2.encode(*settings)) }

pub fn (value &KeepAlive) clone() KeepAlive { return match value { i64 { value } string { string(value).clone() } } }
pub fn (value &BedrockThinkingSettings) clone() BedrockThinkingSettings { return match value { bool { value } BedrockThinkingConfigSettings { BedrockThinkingConfigSettings{adaptive:value.adaptive,has_xhigh:value.has_xhigh,budget_tokens:value.budget_tokens} } } }

// The settings crate's optional-f32 serializer preserves two decimal places.
pub type Temperature = f32
pub fn (value Temperature) to_json() string { return '${f64(value):.2f}' }
pub fn (mut value Temperature) from_json_number(raw string) ! { value = Temperature(strconv.atof64(raw)!) }
// Legacy protocol spellings remain accepted without changing their canonical wire names.
pub fn (mut protocol OpenCodeApiProtocol) from_json_string(raw string) ! {
 protocol = match raw {
  'anthropic' { .anthropic }
  'openai_responses', 'open_ai_responses' { .openai_responses }
  'openai_chat', 'open_ai_chat' { .openai_chat }
  'google' { .google }
  else { return error('unknown OpenCode API protocol: ${raw}') }
 }
}

fn round_temperature_tokens(encoded string) string {
 marker := '"default_temperature":'
 parts := encoded.split(marker)
 mut result := parts[0].clone()
 for i in 1 .. parts.len {
  result += marker
  part := parts[i]
  mut end := 0
  for end < part.len && part[end] in [`-`, `+`, `.`, `e`, `E`, `0`, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9`] { end++ }
  if end > 0 { number := strconv.atof64(part[..end]) or { return encoded.clone() }; result += '${number:.2f}'+part[end..] }
  else { result += part }
 }
 return result
}

pub fn (mode ModelMode) to_json() string {
 match mode.kind {
  .default_mode { return '{"type":"default"}' }
  .adaptive { return '{"type":"adaptive"}' }
  .thinking { if budget:=mode.budget_tokens{return '{"type":"thinking","budget_tokens":${budget}}'};return '{"type":"thinking","budget_tokens":null}' }
 }
}
