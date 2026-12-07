module languagemodelsettings
fn test_capabilities_defaults_and_keep_alive() {
 a := anthropic_capabilities_default()
 assert a.tools && !a.images && !a.prompt_caching
 b := openai_capabilities_default()
 assert b.chat_completions && b.images
 c := compatible_capabilities_default()
 assert c.tools && c.chat_completions && !c.max_tokens_parameter && !c.interleaved_reasoning
 value := keep_alive_default()
 assert value is i64 && value == i64(-1)
}
fn test_merge_retains_absent_fields_and_recurses() {
 mut target := AllLanguageModelSettingsContent{openai:OpenAiSettingsContent{api_url:'first',custom_headers:{'A':'a'}}}
 source := AllLanguageModelSettingsContent{openai:OpenAiSettingsContent{api_url:'second'}}
 target.merge_from(&source)
 model := target.openai or {panic('settings')}
 assert model.api_url or {''} == 'second'
 headers := (model.custom_headers or {map[string]string{}}).clone()
 assert headers['A'] == 'a'
 assert source.openai != none
}
fn test_settings_json_keys_and_nested_capability_defaults() {
 input := '{"llama.cpp":{"auto_discover":false,"context_window":8192},"zed.dev":{"available_models":[]},"openai":{"available_models":[{"name":"example","max_tokens":4096}]}}'
 settings := decode_settings(&input) or {panic(err)}
 llama := settings.llama_cpp or {panic('llama.cpp')}
 assert llama.context_window or {u64(0)} == 8192
 assert llama.auto_discover or {true} == false
 openai := settings.openai or {panic('openai')}
 models := openai.available_models or {panic('models')}
 assert models[0].capabilities.images
 assert models[0].capabilities.chat_completions
 encoded := encode_settings(&settings)
 assert encoded.contains('"llama.cpp"') && encoded.contains('"zed.dev"')
}
fn test_clone_and_scalar_merge_are_independent() {
 original := OpenAiCompatibleSettingsContent{api_url:'https://example.test',available_models:[OpenAiCompatibleAvailableModel{name:'one',max_tokens:100}]}
 mut copy := original.clone()
 copy.api_url = 'other'.to_owned()
 assert original.api_url == 'https://example.test'
 mut effort := ReasoningEffort.low
 high := ReasoningEffort.high
 effort.merge_from(&high)
 assert effort == .high
 mut mode := ModelMode{kind:.thinking,budget_tokens:20}
 mode.merge_from(&ModelMode{kind:.adaptive})
 assert mode.kind == .adaptive && mode.budget_tokens == none
}
fn test_recursive_provider_map_merge_and_header_extension() {
 mut target := AllLanguageModelSettingsContent{openai_compatible:{'provider':OpenAiCompatibleSettingsContent{api_url:'old',available_models:[],custom_headers:{'keep':'yes','replace':'old'}}}}
 source := AllLanguageModelSettingsContent{openai_compatible:{'provider':OpenAiCompatibleSettingsContent{api_url:'new',available_models:[],custom_headers:{'replace':'new'}}}}
 target.merge_from(&source)
 providers := (target.openai_compatible or {panic('providers')}).clone()
 provider := providers['provider']
 headers := (provider.custom_headers or {panic('headers')}).clone()
 assert headers['keep']=='yes' && headers['replace']=='new'
}
fn test_wire_aliases_and_temperature_precision() {
 input := '{"opencode":{"available_models":[{"name":"example","max_tokens":1,"protocol":"open_ai_chat"}]},"bedrock":{"authentication_method":"sso"},"anthropic":{"available_models":[{"name":"example","max_tokens":1,"default_temperature":0.126}]}}'
 settings := decode_settings(&input) or {panic(err)}
 opencode := settings.opencode or {panic('opencode')}
 models := opencode.available_models or {panic('models')}
 assert models[0].protocol==?OpenCodeApiProtocol(.openai_chat)
 bedrock := settings.bedrock or {panic('bedrock')}
 assert bedrock.authentication_method==?BedrockAuthMethodContent(.single_sign_on)
 encoded := encode_settings(&settings)
 assert encoded.contains('"default_temperature":0.13')
}

fn test_required_fields_strict_types_and_model_mode_wire_shape() {
 missing := '{"openai":{"available_models":[{"name":"missing token limit"}]}}'
 if _:=decode_settings(&missing){assert false}
 invalid := '{"llama.cpp":{"context_window":"8192"}}'
 if _:=decode_settings(&invalid){assert false}
 source := '{"anthropic":{"available_models":[{"name":"reasoner","max_tokens":100,"mode":{"type":"thinking","budget_tokens":16}}]}}'
 settings := decode_settings(&source) or {panic(err)}
 anthropic:=settings.anthropic or {panic('provider')}
 models:=anthropic.available_models or {panic('models')}
 mode:=models[0].mode or {panic('mode')}
 assert mode.kind==.thinking && mode.budget_tokens==?u32(16)
 encoded:=encode_settings(&settings)
 assert encoded.contains('"type":"thinking"') && !encoded.contains('"kind"')
}

fn test_bedrock_untagged_thinking_configuration_roundtrip() {
 source:='{"bedrock":{"custom_headers":{"_type":"BedrockThinkingConfigSettings"},"available_models":[{"name":"reasoner","max_tokens":100,"thinking":{"adaptive":true,"budget_tokens":123}},{"name":"plain","max_tokens":50,"thinking":false}]}}'
 settings:=decode_settings(&source) or {panic(err)}
 encoded:=encode_settings(&settings)
 assert encoded.count('"_type"')==1&&encoded.contains('"thinking":false')
 restored:=decode_settings(&encoded) or {panic(err)}
 assert restored==settings
}

fn test_keep_alive_string_clone_retains_original() {
 original:=KeepAlive('ten minutes'.to_owned())
 copied:=original.clone()
 assert copied==original
}
