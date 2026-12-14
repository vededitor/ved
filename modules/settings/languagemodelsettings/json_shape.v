module languagemodelsettings
import json2
struct JsonField {name string kind string required bool}
fn json_fields(name &string) []JsonField {return match *name {
 'AllLanguageModelSettingsContent' { [JsonField{name:'anthropic',kind:'?AnthropicSettingsContent',required:false},JsonField{name:'anthropic_compatible',kind:'?map:AnthropicCompatibleSettingsContent',required:false},JsonField{name:'bedrock',kind:'?AmazonBedrockSettingsContent',required:false},JsonField{name:'deepseek',kind:'?DeepseekSettingsContent',required:false},JsonField{name:'google',kind:'?GoogleSettingsContent',required:false},JsonField{name:'llama.cpp',kind:'?LlamaCppSettingsContent',required:false},JsonField{name:'lmstudio',kind:'?LmStudioSettingsContent',required:false},JsonField{name:'mistral',kind:'?MistralSettingsContent',required:false},JsonField{name:'ollama',kind:'?OllamaSettingsContent',required:false},JsonField{name:'opencode',kind:'?OpenCodeSettingsContent',required:false},JsonField{name:'open_router',kind:'?OpenRouterSettingsContent',required:false},JsonField{name:'openai',kind:'?OpenAiSettingsContent',required:false},JsonField{name:'openai_compatible',kind:'?map:OpenAiCompatibleSettingsContent',required:false},JsonField{name:'vercel_ai_gateway',kind:'?VercelAiGatewaySettingsContent',required:false},JsonField{name:'x_ai',kind:'?XAiSettingsContent',required:false},JsonField{name:'zed.dev',kind:'?ZedDotDevSettingsContent',required:false}] }
 'AnthropicSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]AnthropicAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'AnthropicCompatibleSettingsContent' { [JsonField{name:'api_url',kind:'String',required:true},JsonField{name:'available_models',kind:'[]AnthropicCompatibleAvailableModel',required:true},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'AnthropicCompatibleAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'tool_override',kind:'?String',required:false},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'default_temperature',kind:'?f32',required:false},JsonField{name:'extra_beta_headers',kind:'[]String',required:false},JsonField{name:'mode',kind:'?ModelMode',required:false},JsonField{name:'capabilities',kind:'AnthropicCompatibleModelCapabilities',required:false}] }
 'AnthropicCompatibleModelCapabilities' { [JsonField{name:'tools',kind:'bool',required:true},JsonField{name:'images',kind:'bool',required:true},JsonField{name:'prompt_caching',kind:'bool',required:true}] }
 'AnthropicAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'tool_override',kind:'?String',required:false},JsonField{name:'cache_configuration',kind:'?LanguageModelCacheConfiguration',required:false},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'default_temperature',kind:'?f32',required:false},JsonField{name:'extra_beta_headers',kind:'[]String',required:false},JsonField{name:'supports_fast_mode',kind:'?bool',required:false},JsonField{name:'mode',kind:'?ModelMode',required:false}] }
 'AmazonBedrockSettingsContent' { [JsonField{name:'available_models',kind:'?[]BedrockAvailableModel',required:false},JsonField{name:'mantle_available_models',kind:'?[]BedrockMantleAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false},JsonField{name:'endpoint_url',kind:'?String',required:false},JsonField{name:'region',kind:'?String',required:false},JsonField{name:'profile',kind:'?String',required:false},JsonField{name:'authentication_method',kind:'?BedrockAuthMethodContent',required:false},JsonField{name:'allow_global',kind:'?bool',required:false},JsonField{name:'guardrail_identifier',kind:'?String',required:false},JsonField{name:'guardrail_version',kind:'?String',required:false}] }
 'BedrockAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'cache_configuration',kind:'?LanguageModelCacheConfiguration',required:false},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'default_temperature',kind:'?f32',required:false},JsonField{name:'supports_tools',kind:'?bool',required:false},JsonField{name:'supports_images',kind:'?bool',required:false},JsonField{name:'thinking',kind:'?BedrockThinkingSettings',required:false}] }
 'BedrockThinkingConfigSettings' { [JsonField{name:'adaptive',kind:'?bool',required:false},JsonField{name:'has_xhigh',kind:'?bool',required:false},JsonField{name:'budget_tokens',kind:'?u64',required:false}] }
 'BedrockMantleAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'protocol',kind:'BedrockMantleProtocolContent',required:true},JsonField{name:'supports_tools',kind:'?bool',required:false},JsonField{name:'supports_images',kind:'?bool',required:false},JsonField{name:'supports_thinking',kind:'?bool',required:false}] }
 'OllamaSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'auto_discover',kind:'?bool',required:false},JsonField{name:'available_models',kind:'?[]OllamaAvailableModel',required:false},JsonField{name:'context_window',kind:'?u64',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'OllamaAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'keep_alive',kind:'?KeepAlive',required:false},JsonField{name:'supports_tools',kind:'?bool',required:false},JsonField{name:'supports_images',kind:'?bool',required:false},JsonField{name:'supports_thinking',kind:'?bool',required:false}] }
 'OpenCodeSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]OpenCodeAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false},JsonField{name:'show_zen_models',kind:'?bool',required:false},JsonField{name:'show_go_models',kind:'?bool',required:false}] }
 'OpenCodeAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'protocol',kind:'?OpenCodeApiProtocol',required:false},JsonField{name:'subscription',kind:'?OpenCodeModelSubscription',required:false},JsonField{name:'custom_model_api_url',kind:'?String',required:false},JsonField{name:'reasoning_effort_levels',kind:'?[]ReasoningEffort',required:false},JsonField{name:'interleaved_reasoning',kind:'bool',required:false}] }
 'LmStudioSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'api_key',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]LmStudioAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'LmStudioAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'supports_tool_calls',kind:'bool',required:true},JsonField{name:'supports_images',kind:'bool',required:true}] }
 'LlamaCppSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'auto_discover',kind:'?bool',required:false},JsonField{name:'available_models',kind:'?[]LlamaCppAvailableModel',required:false},JsonField{name:'context_window',kind:'?u64',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'LlamaCppAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'supports_tools',kind:'?bool',required:false},JsonField{name:'supports_images',kind:'?bool',required:false},JsonField{name:'supports_thinking',kind:'?bool',required:false}] }
 'DeepseekSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]DeepseekAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'DeepseekAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false}] }
 'MistralSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]MistralAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'MistralAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'max_completion_tokens',kind:'?u64',required:false},JsonField{name:'supports_tools',kind:'?bool',required:false},JsonField{name:'supports_images',kind:'?bool',required:false},JsonField{name:'supports_thinking',kind:'?bool',required:false}] }
 'OpenAiSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]OpenAiAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'OpenAiAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'max_completion_tokens',kind:'?u64',required:false},JsonField{name:'reasoning_effort',kind:'?OpenAiReasoningEffort',required:false},JsonField{name:'capabilities',kind:'OpenAiModelCapabilities',required:false}] }
 'OpenAiCompatibleSettingsContent' { [JsonField{name:'api_url',kind:'String',required:true},JsonField{name:'available_models',kind:'[]OpenAiCompatibleAvailableModel',required:true},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'OpenAiModelCapabilities' { [JsonField{name:'chat_completions',kind:'bool',required:false},JsonField{name:'images',kind:'bool',required:false}] }
 'OpenAiCompatibleAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'max_completion_tokens',kind:'?u64',required:false},JsonField{name:'reasoning_effort',kind:'?OpenAiReasoningEffort',required:false},JsonField{name:'capabilities',kind:'OpenAiCompatibleModelCapabilities',required:false}] }
 'OpenAiCompatibleModelCapabilities' { [JsonField{name:'tools',kind:'bool',required:true},JsonField{name:'images',kind:'bool',required:true},JsonField{name:'parallel_tool_calls',kind:'bool',required:true},JsonField{name:'prompt_cache_key',kind:'bool',required:true},JsonField{name:'chat_completions',kind:'bool',required:false},JsonField{name:'interleaved_reasoning',kind:'bool',required:false},JsonField{name:'max_tokens_parameter',kind:'bool',required:false}] }
 'VercelAiGatewaySettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]VercelAiGatewayAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'VercelAiGatewayAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'max_completion_tokens',kind:'?u64',required:false},JsonField{name:'capabilities',kind:'OpenAiCompatibleModelCapabilities',required:false}] }
 'GoogleSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]GoogleAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'GoogleAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'mode',kind:'?ModelMode',required:false}] }
 'XAiSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]XaiAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'XaiAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'max_completion_tokens',kind:'?u64',required:false},JsonField{name:'supports_images',kind:'?bool',required:false},JsonField{name:'supports_tools',kind:'?bool',required:false},JsonField{name:'parallel_tool_calls',kind:'?bool',required:false}] }
 'ZedDotDevSettingsContent' { [JsonField{name:'available_models',kind:'?[]ZedDotDevAvailableModel',required:false}] }
 'ZedDotDevAvailableModel' { [JsonField{name:'provider',kind:'ZedDotDevAvailableProvider',required:true},JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'usize',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'max_completion_tokens',kind:'?u64',required:false},JsonField{name:'tool_override',kind:'?String',required:false},JsonField{name:'cache_configuration',kind:'?LanguageModelCacheConfiguration',required:false},JsonField{name:'default_temperature',kind:'?f32',required:false},JsonField{name:'extra_beta_headers',kind:'[]String',required:false},JsonField{name:'mode',kind:'?ModelMode',required:false}] }
 'OpenRouterSettingsContent' { [JsonField{name:'api_url',kind:'?String',required:false},JsonField{name:'available_models',kind:'?[]OpenRouterAvailableModel',required:false},JsonField{name:'custom_headers',kind:'?map:String',required:false}] }
 'OpenRouterAvailableModel' { [JsonField{name:'name',kind:'String',required:true},JsonField{name:'display_name',kind:'?String',required:false},JsonField{name:'max_tokens',kind:'u64',required:true},JsonField{name:'max_output_tokens',kind:'?u64',required:false},JsonField{name:'max_completion_tokens',kind:'?u64',required:false},JsonField{name:'supports_tools',kind:'?bool',required:false},JsonField{name:'supports_images',kind:'?bool',required:false},JsonField{name:'mode',kind:'?ModelMode',required:false},JsonField{name:'reasoning_effort',kind:'?ReasoningEffort',required:false},JsonField{name:'provider',kind:'?OpenRouterProvider',required:false}] }
 'OpenRouterProvider' { [JsonField{name:'order',kind:'?[]String',required:false},JsonField{name:'allow_fallbacks',kind:'bool',required:false},JsonField{name:'require_parameters',kind:'bool',required:false},JsonField{name:'data_collection',kind:'DataCollection',required:false},JsonField{name:'only',kind:'?[]String',required:false},JsonField{name:'ignore',kind:'?[]String',required:false},JsonField{name:'quantizations',kind:'?[]String',required:false},JsonField{name:'sort',kind:'?String',required:false}] }
 'LanguageModelCacheConfiguration' { [JsonField{name:'max_cache_anchors',kind:'usize',required:true},JsonField{name:'should_speculate',kind:'bool',required:true},JsonField{name:'min_total_token',kind:'u64',required:true}] }
 'ModelMode' { [JsonField{name:'type',kind:'String',required:true},JsonField{name:'budget_tokens',kind:'?u32'}] }
 else { []JsonField{} }
}}

// Rust Serde requires non-optional fields without a default; V's generic
// decoder defaults missing fields, so check the same recursive shape first.
fn validate_settings_shape(value &json2.Any,kind string) ! {
 if kind.starts_with('?'){if value is json2.Null{return};validate_settings_shape(value,kind[1..])!;return}
 if kind.starts_with('[]'){if value is []json2.Any{for item in value{validate_settings_shape(&item,kind[2..])!}};return}
 if kind.starts_with('map:'){if value is map[string]json2.Any{for _,item in value{validate_settings_shape(&item,kind[4..])!}};return}
 if kind=='BedrockThinkingSettings'{if value is map[string]json2.Any{validate_settings_shape(value,'BedrockThinkingConfigSettings')!};return}
 fields:=json_fields(&kind)
 if fields.len==0{return}
 if value is map[string]json2.Any{
  for field in fields{
   if item:=value[field.name]{validate_settings_shape(&item,field.kind.clone())!}
   else if field.required{return error('missing field `${field.name}` in ${kind}')}
  }
 }
}

struct ShapeKey {start int end int name string}
// Current upstream json2 interprets `_type` inside dynamic Any objects as a
// V sum discriminator. Shape checking must still accept arbitrary JSON keys.
// Rename that key only in this inspection copy; typed decoding uses the
// original text and therefore preserves provider and custom-header keys.
fn shape_json(text &string) !string {
 mut keys:=[]ShapeKey{}
 mut names:=map[string]bool{}
 mut index:=0
 mut reserved:=false
 for index<text.len {
  if (*text)[index]!=`"`{index++;continue}
  start:=index;index++
  for index<text.len {
   if (*text)[index]==`\\`{index+=2;continue}
   if (*text)[index]==`"`{break}
   index++
  }
  if index>=text.len{return text.clone()}
  index++
  end:=index
  mut next:=end
  for next<text.len&&(*text)[next] in [u8(9),10,13,32]{next++}
  if next<text.len&&(*text)[next]==`:` {
   name:=json2.decode[string]((*text)[start..end],strict:true)!
   if name=='_type'{reserved=true}
   names[name]=true
   keys<<ShapeKey{start:start,end:end,name:name.clone()}
  }
 }
 if !reserved{return text.clone()}
 mut replacement:='@zed_shape_type'.to_owned()
 for (replacement in names){replacement+='#'}
 token:=json2.encode(replacement)
 mut output:=''
 mut start:=0
 for key in keys{if key.name=='_type'{output+=(*text)[start..key.start];output+=token;start=key.end}}
 output+=(*text)[start..]
 return output
}
