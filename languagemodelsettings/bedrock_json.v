module languagemodelsettings
import json2

// Serde's untagged bool-or-config enum has no V struct-variant discriminator.
// The wire projection also keeps arbitrary custom-header keys untouched.
struct BedrockWireModel {
 name string
 display_name ?string
 max_tokens u64
 cache_configuration ?LanguageModelCacheConfiguration
 max_output_tokens ?u64
 default_temperature ?Temperature
 supports_tools ?bool
 supports_images ?bool
 thinking ?json2.Any
}
pub fn (model BedrockAvailableModel) to_json() string {
 mut thinking:=?json2.Any(none)
 if value:=model.thinking {
  match value {
   bool {thinking=json2.Any(value)}
   BedrockThinkingConfigSettings {
    mut config:=map[string]json2.Any{}
    if adaptive:=value.adaptive{config['adaptive']=adaptive}
    if xhigh:=value.has_xhigh{config['has_xhigh']=xhigh}
    if budget:=value.budget_tokens{config['budget_tokens']=budget}
    thinking=json2.Any(config)
   }
  }
 }
 return json2.encode(BedrockWireModel{name:model.name,display_name:model.display_name,max_tokens:model.max_tokens,cache_configuration:model.cache_configuration,max_output_tokens:model.max_output_tokens,default_temperature:model.default_temperature,supports_tools:model.supports_tools,supports_images:model.supports_images,thinking:thinking})
}
