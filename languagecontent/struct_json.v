// SPDX-License-Identifier: GPL-3.0-or-later
// Derive expansions from pinned language.rs; see generate_types.py.
module languagecontent

import json2

pub fn modifiers_content_from_json(source &string) !ModifiersContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_modifiers_content(source, &path, mut context)
}
pub fn parse_modifiers_content(source &string) ParseResult[ModifiersContent] {
 clean := lenient_json(source) or { return ParseResult[ModifiersContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[ModifiersContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_modifiers_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[ModifiersContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[ModifiersContent]{payload: value, success: success, issues: context.issues}
}
fn decode_modifiers_content(source &string, path &string, mut context ParseContext) !ModifiersContent {
 fields := ['control', 'alt', 'shift', 'platform', 'function']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := ModifiersContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'control' { value.control = bool_json(raw)! }
 'alt' { value.alt = bool_json(raw)! }
 'shift' { value.shift = bool_json(raw)! }
 'platform' { value.platform = bool_json(raw)! }
 'function' { value.function = bool_json(raw)! }
else {}
}
}
return value
}
pub fn (value &ModifiersContent) to_json() string {
 mut fields := []string{}
 fields << '"control":' + value.control.str()
 fields << '"alt":' + value.alt.str()
 fields << '"shift":' + value.shift.str()
 fields << '"platform":' + value.platform.str()
 fields << '"function":' + value.function.str()
return '{' + fields.join(',') + '}'
}
pub fn all_language_settings_content_from_json(source &string) !AllLanguageSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_all_language_settings_content(source, &path, mut context)
}
pub fn parse_all_language_settings_content(source &string) ParseResult[AllLanguageSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[AllLanguageSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[AllLanguageSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_all_language_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[AllLanguageSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[AllLanguageSettingsContent]{payload: value, success: success, issues: context.issues}
}
pub fn edit_prediction_settings_content_from_json(source &string) !EditPredictionSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_edit_prediction_settings_content(source, &path, mut context)
}
pub fn parse_edit_prediction_settings_content(source &string) ParseResult[EditPredictionSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[EditPredictionSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[EditPredictionSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_edit_prediction_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[EditPredictionSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[EditPredictionSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_edit_prediction_settings_content(source &string, path &string, mut context ParseContext) !EditPredictionSettingsContent {
 fields := ['button', 'provider', 'disabled_globs', 'mode', 'copilot', 'codestral', 'ollama', 'open_ai_compatible_api', 'zed', 'mercury', 'allow_data_collection']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := EditPredictionSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'button' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.button = decoded
 }
 'provider' {
 if *raw == 'null' { continue }
 decoded := edit_prediction_provider_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.provider = decoded
 }
 'disabled_globs' {
 if *raw == 'null' { continue }
 decoded := splicing_vec_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.disabled_globs = decoded
 }
 'mode' {
 if *raw == 'null' { continue }
 decoded := edit_predictions_mode_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.mode = decoded
 }
 'copilot' {
 if *raw == 'null' { continue }
 decoded := decode_copilot_edit_prediction_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.copilot = decoded
 }
 'codestral' {
 if *raw == 'null' { continue }
 decoded := decode_codestral_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.codestral = decoded
 }
 'ollama' {
 if *raw == 'null' { continue }
 decoded := decode_ollama_edit_prediction_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.ollama = decoded
 }
 'open_ai_compatible_api' {
 if *raw == 'null' { continue }
 decoded := decode_custom_edit_prediction_provider_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.open_ai_compatible_api = decoded
 }
 'zed' {
 if *raw == 'null' { continue }
 decoded := decode_zed_edit_prediction_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.zed = decoded
 }
 'mercury' {
 if *raw == 'null' { continue }
 decoded := decode_mercury_edit_prediction_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.mercury = decoded
 }
 'allow_data_collection' {
 if *raw == 'null' { continue }
 decoded := edit_prediction_data_collection_choice_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.allow_data_collection = decoded
 }
else {}
}
}
return value
}
pub fn (value &EditPredictionSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.button { fields << '"button":' + field_value.str() }
 if field_value := value.provider { fields << '"provider":' + field_value.to_json() }
 if field_value := value.disabled_globs { fields << '"disabled_globs":' + field_value.to_json() }
 if field_value := value.mode { fields << '"mode":' + field_value.to_json() }
 if field_value := value.copilot { fields << '"copilot":' + field_value.to_json() }
 if field_value := value.codestral { fields << '"codestral":' + field_value.to_json() }
 if field_value := value.ollama { fields << '"ollama":' + field_value.to_json() }
 if field_value := value.open_ai_compatible_api { fields << '"open_ai_compatible_api":' + field_value.to_json() }
 if field_value := value.zed { fields << '"zed":' + field_value.to_json() }
 if field_value := value.mercury { fields << '"mercury":' + field_value.to_json() }
 if field_value := value.allow_data_collection { fields << '"allow_data_collection":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn custom_edit_prediction_provider_settings_content_from_json(source &string) !CustomEditPredictionProviderSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_custom_edit_prediction_provider_settings_content(source, &path, mut context)
}
pub fn parse_custom_edit_prediction_provider_settings_content(source &string) ParseResult[CustomEditPredictionProviderSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[CustomEditPredictionProviderSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[CustomEditPredictionProviderSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_custom_edit_prediction_provider_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[CustomEditPredictionProviderSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[CustomEditPredictionProviderSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_custom_edit_prediction_provider_settings_content(source &string, path &string, mut context ParseContext) !CustomEditPredictionProviderSettingsContent {
 fields := ['api_url', 'prompt_format', 'model', 'max_output_tokens', 'prediction_debounce']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := CustomEditPredictionProviderSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'api_url' {
 if *raw == 'null' { continue }
 decoded := json2.decode[string](*raw, strict: true) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.api_url = decoded
 }
 'prompt_format' {
 if *raw == 'null' { continue }
 decoded := edit_prediction_prompt_format_content_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prompt_format = decoded
 }
 'model' {
 if *raw == 'null' { continue }
 decoded := json2.decode[string](*raw, strict: true) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.model = decoded
 }
 'max_output_tokens' {
 if *raw == 'null' { continue }
 decoded := u32_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.max_output_tokens = decoded
 }
 'prediction_debounce' {
 if *raw == 'null' { continue }
 decoded := delay_ms_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prediction_debounce = decoded
 }
else {}
}
}
return value
}
pub fn (value &CustomEditPredictionProviderSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.api_url { fields << '"api_url":' + json2.encode(field_value) }
 if field_value := value.prompt_format { fields << '"prompt_format":' + field_value.to_json() }
 if field_value := value.model { fields << '"model":' + json2.encode(field_value) }
 if field_value := value.max_output_tokens { fields << '"max_output_tokens":' + field_value.str() }
 if field_value := value.prediction_debounce { fields << '"prediction_debounce":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn copilot_settings_content_from_json(source &string) !CopilotSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_copilot_settings_content(source, &path, mut context)
}
pub fn parse_copilot_settings_content(source &string) ParseResult[CopilotSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[CopilotSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[CopilotSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_copilot_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[CopilotSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[CopilotSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_copilot_settings_content(source &string, path &string, mut context ParseContext) !CopilotSettingsContent {
 fields := ['enterprise_uri']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := CopilotSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'enterprise_uri' {
 if *raw == 'null' { continue }
 decoded := json2.decode[string](*raw, strict: true) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.enterprise_uri = decoded
 }
else {}
}
}
return value
}
pub fn (value &CopilotSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.enterprise_uri { fields << '"enterprise_uri":' + json2.encode(field_value) }
return '{' + fields.join(',') + '}'
}
pub fn copilot_edit_prediction_settings_content_from_json(source &string) !CopilotEditPredictionSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_copilot_edit_prediction_settings_content(source, &path, mut context)
}
pub fn parse_copilot_edit_prediction_settings_content(source &string) ParseResult[CopilotEditPredictionSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[CopilotEditPredictionSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[CopilotEditPredictionSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_copilot_edit_prediction_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[CopilotEditPredictionSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[CopilotEditPredictionSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_copilot_edit_prediction_settings_content(source &string, path &string, mut context ParseContext) !CopilotEditPredictionSettingsContent {
 fields := ['proxy', 'proxy_no_verify', 'enable_next_edit_suggestions', 'prediction_debounce']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := CopilotEditPredictionSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'proxy' {
 if *raw == 'null' { continue }
 decoded := json2.decode[string](*raw, strict: true) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.proxy = decoded
 }
 'proxy_no_verify' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.proxy_no_verify = decoded
 }
 'enable_next_edit_suggestions' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.enable_next_edit_suggestions = decoded
 }
 'prediction_debounce' {
 if *raw == 'null' { continue }
 decoded := delay_ms_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prediction_debounce = decoded
 }
else {}
}
}
return value
}
pub fn (value &CopilotEditPredictionSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.proxy { fields << '"proxy":' + json2.encode(field_value) }
 if field_value := value.proxy_no_verify { fields << '"proxy_no_verify":' + field_value.str() }
 if field_value := value.enable_next_edit_suggestions { fields << '"enable_next_edit_suggestions":' + field_value.str() }
 if field_value := value.prediction_debounce { fields << '"prediction_debounce":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn codestral_settings_content_from_json(source &string) !CodestralSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_codestral_settings_content(source, &path, mut context)
}
pub fn parse_codestral_settings_content(source &string) ParseResult[CodestralSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[CodestralSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[CodestralSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_codestral_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[CodestralSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[CodestralSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_codestral_settings_content(source &string, path &string, mut context ParseContext) !CodestralSettingsContent {
 fields := ['model', 'max_tokens', 'api_url', 'prediction_debounce']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := CodestralSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'model' {
 if *raw == 'null' { continue }
 decoded := json2.decode[string](*raw, strict: true) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.model = decoded
 }
 'max_tokens' {
 if *raw == 'null' { continue }
 decoded := u32_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.max_tokens = decoded
 }
 'api_url' {
 if *raw == 'null' { continue }
 decoded := json2.decode[string](*raw, strict: true) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.api_url = decoded
 }
 'prediction_debounce' {
 if *raw == 'null' { continue }
 decoded := delay_ms_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prediction_debounce = decoded
 }
else {}
}
}
return value
}
pub fn (value &CodestralSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.model { fields << '"model":' + json2.encode(field_value) }
 if field_value := value.max_tokens { fields << '"max_tokens":' + field_value.str() }
 if field_value := value.api_url { fields << '"api_url":' + json2.encode(field_value) }
 if field_value := value.prediction_debounce { fields << '"prediction_debounce":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn zed_edit_prediction_settings_content_from_json(source &string) !ZedEditPredictionSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_zed_edit_prediction_settings_content(source, &path, mut context)
}
pub fn parse_zed_edit_prediction_settings_content(source &string) ParseResult[ZedEditPredictionSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[ZedEditPredictionSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[ZedEditPredictionSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_zed_edit_prediction_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[ZedEditPredictionSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[ZedEditPredictionSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_zed_edit_prediction_settings_content(source &string, path &string, mut context ParseContext) !ZedEditPredictionSettingsContent {
 fields := ['prediction_debounce']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := ZedEditPredictionSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'prediction_debounce' {
 if *raw == 'null' { continue }
 decoded := delay_ms_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prediction_debounce = decoded
 }
else {}
}
}
return value
}
pub fn (value &ZedEditPredictionSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.prediction_debounce { fields << '"prediction_debounce":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn mercury_edit_prediction_settings_content_from_json(source &string) !MercuryEditPredictionSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_mercury_edit_prediction_settings_content(source, &path, mut context)
}
pub fn parse_mercury_edit_prediction_settings_content(source &string) ParseResult[MercuryEditPredictionSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[MercuryEditPredictionSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[MercuryEditPredictionSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_mercury_edit_prediction_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[MercuryEditPredictionSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[MercuryEditPredictionSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_mercury_edit_prediction_settings_content(source &string, path &string, mut context ParseContext) !MercuryEditPredictionSettingsContent {
 fields := ['prediction_debounce']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := MercuryEditPredictionSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'prediction_debounce' {
 if *raw == 'null' { continue }
 decoded := delay_ms_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prediction_debounce = decoded
 }
else {}
}
}
return value
}
pub fn (value &MercuryEditPredictionSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.prediction_debounce { fields << '"prediction_debounce":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn ollama_edit_prediction_settings_content_from_json(source &string) !OllamaEditPredictionSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_ollama_edit_prediction_settings_content(source, &path, mut context)
}
pub fn parse_ollama_edit_prediction_settings_content(source &string) ParseResult[OllamaEditPredictionSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[OllamaEditPredictionSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[OllamaEditPredictionSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_ollama_edit_prediction_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[OllamaEditPredictionSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[OllamaEditPredictionSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_ollama_edit_prediction_settings_content(source &string, path &string, mut context ParseContext) !OllamaEditPredictionSettingsContent {
 fields := ['model', 'max_output_tokens', 'api_url', 'prompt_format', 'prediction_debounce']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := OllamaEditPredictionSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'model' {
 if *raw == 'null' { continue }
 decoded := ollama_model_name_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.model = decoded
 }
 'max_output_tokens' {
 if *raw == 'null' { continue }
 decoded := u32_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.max_output_tokens = decoded
 }
 'api_url' {
 if *raw == 'null' { continue }
 decoded := json2.decode[string](*raw, strict: true) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.api_url = decoded
 }
 'prompt_format' {
 if *raw == 'null' { continue }
 decoded := edit_prediction_prompt_format_content_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prompt_format = decoded
 }
 'prediction_debounce' {
 if *raw == 'null' { continue }
 decoded := delay_ms_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prediction_debounce = decoded
 }
else {}
}
}
return value
}
pub fn (value &OllamaEditPredictionSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.model { fields << '"model":' + field_value.to_json() }
 if field_value := value.max_output_tokens { fields << '"max_output_tokens":' + field_value.str() }
 if field_value := value.api_url { fields << '"api_url":' + json2.encode(field_value) }
 if field_value := value.prompt_format { fields << '"prompt_format":' + field_value.to_json() }
 if field_value := value.prediction_debounce { fields << '"prediction_debounce":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn language_settings_content_from_json(source &string) !LanguageSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_language_settings_content(source, &path, mut context)
}
pub fn parse_language_settings_content(source &string) ParseResult[LanguageSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[LanguageSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[LanguageSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_language_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[LanguageSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[LanguageSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_language_settings_content(source &string, path &string, mut context ParseContext) !LanguageSettingsContent {
 fields := ['tab_size', 'hard_tabs', 'soft_wrap', 'soft_wrap_indent', 'preferred_line_length', 'show_wrap_guides', 'wrap_guides', 'indent_guides', 'format_on_save', 'remove_trailing_whitespace_on_save', 'ensure_final_newline_on_save', 'line_ending', 'formatter', 'prettier', 'jsx_tag_auto_close', 'enable_language_server', 'language_servers', 'semantic_tokens', 'document_folding_ranges', 'document_symbols', 'allow_rewrap', 'show_edit_predictions', 'edit_predictions_disabled_in', 'show_whitespaces', 'whitespace_map', 'extend_comment_on_newline', 'extend_list_on_newline', 'indent_list_on_tab', 'inlay_hints', 'use_autoclose', 'use_auto_surround', 'always_treat_brackets_as_autoclosed', 'use_on_type_format', 'code_actions_on_format', 'linked_edits', 'auto_indent', 'auto_indent_on_paste', 'tasks', 'show_completions_on_input', 'show_completion_documentation', 'completions', 'debuggers', 'word_diff_enabled', 'colorize_brackets']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := LanguageSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'tab_size' {
 if *raw == 'null' { continue }
 decoded := non_zero_u32_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.tab_size = decoded
 }
 'hard_tabs' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.hard_tabs = decoded
 }
 'soft_wrap' {
 if *raw == 'null' { continue }
 decoded := soft_wrap_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.soft_wrap = decoded
 }
 'soft_wrap_indent' {
 if *raw == 'null' { continue }
 decoded := soft_wrap_indent_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.soft_wrap_indent = decoded
 }
 'preferred_line_length' {
 if *raw == 'null' { continue }
 decoded := u32_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.preferred_line_length = decoded
 }
 'show_wrap_guides' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_wrap_guides = decoded
 }
 'wrap_guides' {
 if *raw == 'null' { continue }
 decoded := u64s_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.wrap_guides = decoded
 }
 'indent_guides' {
 if *raw == 'null' { continue }
 decoded := decode_indent_guide_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.indent_guides = decoded
 }
 'format_on_save' {
 if *raw == 'null' { continue }
 decoded := format_on_save_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.format_on_save = decoded
 }
 'remove_trailing_whitespace_on_save' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.remove_trailing_whitespace_on_save = decoded
 }
 'ensure_final_newline_on_save' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.ensure_final_newline_on_save = decoded
 }
 'line_ending' {
 if *raw == 'null' { continue }
 decoded := line_ending_setting_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.line_ending = decoded
 }
 'formatter' {
 if *raw == 'null' { continue }
 decoded := formatter_list_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.formatter = decoded
 }
 'prettier' {
 if *raw == 'null' { continue }
 decoded := decode_prettier_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prettier = decoded
 }
 'jsx_tag_auto_close' {
 if *raw == 'null' { continue }
 decoded := decode_jsx_tag_auto_close_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.jsx_tag_auto_close = decoded
 }
 'enable_language_server' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.enable_language_server = decoded
 }
 'language_servers' {
 if *raw == 'null' { continue }
 decoded := servers_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.language_servers = decoded
 }
 'semantic_tokens' {
 if *raw == 'null' { continue }
 decoded := semantic_tokens_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.semantic_tokens = decoded
 }
 'document_folding_ranges' {
 if *raw == 'null' { continue }
 decoded := document_folding_ranges_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.document_folding_ranges = decoded
 }
 'document_symbols' {
 if *raw == 'null' { continue }
 decoded := document_symbols_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.document_symbols = decoded
 }
 'allow_rewrap' {
 if *raw == 'null' { continue }
 decoded := rewrap_behavior_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.allow_rewrap = decoded
 }
 'show_edit_predictions' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_edit_predictions = decoded
 }
 'edit_predictions_disabled_in' {
 if *raw == 'null' { continue }
 decoded := splicing_vec_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.edit_predictions_disabled_in = decoded
 }
 'show_whitespaces' {
 if *raw == 'null' { continue }
 decoded := show_whitespace_setting_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_whitespaces = decoded
 }
 'whitespace_map' {
 if *raw == 'null' { continue }
 decoded := decode_whitespace_map_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.whitespace_map = decoded
 }
 'extend_comment_on_newline' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.extend_comment_on_newline = decoded
 }
 'extend_list_on_newline' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.extend_list_on_newline = decoded
 }
 'indent_list_on_tab' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.indent_list_on_tab = decoded
 }
 'inlay_hints' {
 if *raw == 'null' { continue }
 decoded := decode_inlay_hint_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.inlay_hints = decoded
 }
 'use_autoclose' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.use_autoclose = decoded
 }
 'use_auto_surround' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.use_auto_surround = decoded
 }
 'always_treat_brackets_as_autoclosed' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.always_treat_brackets_as_autoclosed = decoded
 }
 'use_on_type_format' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.use_on_type_format = decoded
 }
 'code_actions_on_format' {
 if *raw == 'null' { continue }
 decoded := bool_map_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.code_actions_on_format = decoded
 }
 'linked_edits' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.linked_edits = decoded
 }
 'auto_indent' {
 if *raw == 'null' { continue }
 decoded := auto_indent_mode_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.auto_indent = decoded
 }
 'auto_indent_on_paste' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.auto_indent_on_paste = decoded
 }
 'tasks' {
 if *raw == 'null' { continue }
 decoded := decode_language_task_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.tasks = decoded
 }
 'show_completions_on_input' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_completions_on_input = decoded
 }
 'show_completion_documentation' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_completion_documentation = decoded
 }
 'completions' {
 if *raw == 'null' { continue }
 decoded := decode_completion_settings_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.completions = decoded
 }
 'debuggers' {
 if *raw == 'null' { continue }
 decoded := strings_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.debuggers = decoded
 }
 'word_diff_enabled' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.word_diff_enabled = decoded
 }
 'colorize_brackets' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.colorize_brackets = decoded
 }
else {}
}
}
return value
}
pub fn (value &LanguageSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.tab_size { fields << '"tab_size":' + field_value.to_json() }
 if field_value := value.hard_tabs { fields << '"hard_tabs":' + field_value.str() }
 if field_value := value.soft_wrap { fields << '"soft_wrap":' + field_value.to_json() }
 if field_value := value.soft_wrap_indent { fields << '"soft_wrap_indent":' + field_value.to_json() }
 if field_value := value.preferred_line_length { fields << '"preferred_line_length":' + field_value.str() }
 if field_value := value.show_wrap_guides { fields << '"show_wrap_guides":' + field_value.str() }
 if field_value := value.wrap_guides { fields << '"wrap_guides":' + json2.encode(field_value) }
 if field_value := value.indent_guides { fields << '"indent_guides":' + field_value.to_json() }
 if field_value := value.format_on_save { fields << '"format_on_save":' + field_value.to_json() }
 if field_value := value.remove_trailing_whitespace_on_save { fields << '"remove_trailing_whitespace_on_save":' + field_value.str() }
 if field_value := value.ensure_final_newline_on_save { fields << '"ensure_final_newline_on_save":' + field_value.str() }
 if field_value := value.line_ending { fields << '"line_ending":' + field_value.to_json() }
 if field_value := value.formatter { fields << '"formatter":' + field_value.to_json() }
 if field_value := value.prettier { fields << '"prettier":' + field_value.to_json() }
 if field_value := value.jsx_tag_auto_close { fields << '"jsx_tag_auto_close":' + field_value.to_json() }
 if field_value := value.enable_language_server { fields << '"enable_language_server":' + field_value.str() }
 if field_value := value.language_servers { fields << '"language_servers":' + servers_to_json(&field_value) }
 if field_value := value.semantic_tokens { fields << '"semantic_tokens":' + field_value.to_json() }
 if field_value := value.document_folding_ranges { fields << '"document_folding_ranges":' + field_value.to_json() }
 if field_value := value.document_symbols { fields << '"document_symbols":' + field_value.to_json() }
 if field_value := value.allow_rewrap { fields << '"allow_rewrap":' + field_value.to_json() }
 if field_value := value.show_edit_predictions { fields << '"show_edit_predictions":' + field_value.str() }
 if field_value := value.edit_predictions_disabled_in { fields << '"edit_predictions_disabled_in":' + field_value.to_json() }
 if field_value := value.show_whitespaces { fields << '"show_whitespaces":' + field_value.to_json() }
 if field_value := value.whitespace_map { fields << '"whitespace_map":' + field_value.to_json() }
 if field_value := value.extend_comment_on_newline { fields << '"extend_comment_on_newline":' + field_value.str() }
 if field_value := value.extend_list_on_newline { fields << '"extend_list_on_newline":' + field_value.str() }
 if field_value := value.indent_list_on_tab { fields << '"indent_list_on_tab":' + field_value.str() }
 if field_value := value.inlay_hints { fields << '"inlay_hints":' + field_value.to_json() }
 if field_value := value.use_autoclose { fields << '"use_autoclose":' + field_value.str() }
 if field_value := value.use_auto_surround { fields << '"use_auto_surround":' + field_value.str() }
 if field_value := value.always_treat_brackets_as_autoclosed { fields << '"always_treat_brackets_as_autoclosed":' + field_value.str() }
 if field_value := value.use_on_type_format { fields << '"use_on_type_format":' + field_value.str() }
 if field_value := value.code_actions_on_format { fields << '"code_actions_on_format":' + json2.encode(field_value) }
 if field_value := value.linked_edits { fields << '"linked_edits":' + field_value.str() }
 if field_value := value.auto_indent { fields << '"auto_indent":' + field_value.to_json() }
 if field_value := value.auto_indent_on_paste { fields << '"auto_indent_on_paste":' + field_value.str() }
 if field_value := value.tasks { fields << '"tasks":' + field_value.to_json() }
 if field_value := value.show_completions_on_input { fields << '"show_completions_on_input":' + field_value.str() }
 if field_value := value.show_completion_documentation { fields << '"show_completion_documentation":' + field_value.str() }
 if field_value := value.completions { fields << '"completions":' + field_value.to_json() }
 if field_value := value.debuggers { fields << '"debuggers":' + json2.encode(field_value) }
 if field_value := value.word_diff_enabled { fields << '"word_diff_enabled":' + field_value.str() }
 if field_value := value.colorize_brackets { fields << '"colorize_brackets":' + field_value.str() }
return '{' + fields.join(',') + '}'
}
pub fn whitespace_map_content_from_json(source &string) !WhitespaceMapContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_whitespace_map_content(source, &path, mut context)
}
pub fn parse_whitespace_map_content(source &string) ParseResult[WhitespaceMapContent] {
 clean := lenient_json(source) or { return ParseResult[WhitespaceMapContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[WhitespaceMapContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_whitespace_map_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[WhitespaceMapContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[WhitespaceMapContent]{payload: value, success: success, issues: context.issues}
}
fn decode_whitespace_map_content(source &string, path &string, mut context ParseContext) !WhitespaceMapContent {
 fields := ['space', 'tab']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := WhitespaceMapContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'space' {
 if *raw == 'null' { continue }
 decoded := rune_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.space = decoded
 }
 'tab' {
 if *raw == 'null' { continue }
 decoded := rune_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.tab = decoded
 }
else {}
}
}
return value
}
pub fn (value &WhitespaceMapContent) to_json() string {
 mut fields := []string{}
 if field_value := value.space { fields << '"space":' + json2.encode(field_value.str()) }
 if field_value := value.tab { fields << '"tab":' + json2.encode(field_value.str()) }
return '{' + fields.join(',') + '}'
}
pub fn jsx_tag_auto_close_settings_content_from_json(source &string) !JsxTagAutoCloseSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_jsx_tag_auto_close_settings_content(source, &path, mut context)
}
pub fn parse_jsx_tag_auto_close_settings_content(source &string) ParseResult[JsxTagAutoCloseSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[JsxTagAutoCloseSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[JsxTagAutoCloseSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_jsx_tag_auto_close_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[JsxTagAutoCloseSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[JsxTagAutoCloseSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_jsx_tag_auto_close_settings_content(source &string, path &string, mut context ParseContext) !JsxTagAutoCloseSettingsContent {
 fields := ['enabled']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := JsxTagAutoCloseSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'enabled' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.enabled = decoded
 }
else {}
}
}
return value
}
pub fn (value &JsxTagAutoCloseSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
return '{' + fields.join(',') + '}'
}
pub fn inlay_hint_settings_content_from_json(source &string) !InlayHintSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_inlay_hint_settings_content(source, &path, mut context)
}
pub fn parse_inlay_hint_settings_content(source &string) ParseResult[InlayHintSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[InlayHintSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[InlayHintSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_inlay_hint_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[InlayHintSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[InlayHintSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_inlay_hint_settings_content(source &string, path &string, mut context ParseContext) !InlayHintSettingsContent {
 fields := ['enabled', 'show_value_hints', 'show_type_hints', 'show_parameter_hints', 'show_other_hints', 'show_background', 'edit_debounce_ms', 'scroll_debounce_ms', 'toggle_on_modifiers_press']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := InlayHintSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'enabled' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.enabled = decoded
 }
 'show_value_hints' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_value_hints = decoded
 }
 'show_type_hints' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_type_hints = decoded
 }
 'show_parameter_hints' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_parameter_hints = decoded
 }
 'show_other_hints' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_other_hints = decoded
 }
 'show_background' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.show_background = decoded
 }
 'edit_debounce_ms' {
 if *raw == 'null' { continue }
 decoded := u64_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.edit_debounce_ms = decoded
 }
 'scroll_debounce_ms' {
 if *raw == 'null' { continue }
 decoded := u64_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.scroll_debounce_ms = decoded
 }
 'toggle_on_modifiers_press' {
 if *raw == 'null' { continue }
 decoded := decode_modifiers_content(raw, &child_path, mut context) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.toggle_on_modifiers_press = decoded
 }
else {}
}
}
return value
}
pub fn (value &InlayHintSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
 if field_value := value.show_value_hints { fields << '"show_value_hints":' + field_value.str() }
 if field_value := value.show_type_hints { fields << '"show_type_hints":' + field_value.str() }
 if field_value := value.show_parameter_hints { fields << '"show_parameter_hints":' + field_value.str() }
 if field_value := value.show_other_hints { fields << '"show_other_hints":' + field_value.str() }
 if field_value := value.show_background { fields << '"show_background":' + field_value.str() }
 if field_value := value.edit_debounce_ms { fields << '"edit_debounce_ms":' + field_value.str() }
 if field_value := value.scroll_debounce_ms { fields << '"scroll_debounce_ms":' + field_value.str() }
 if field_value := value.toggle_on_modifiers_press { fields << '"toggle_on_modifiers_press":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn completion_settings_content_from_json(source &string) !CompletionSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_completion_settings_content(source, &path, mut context)
}
pub fn parse_completion_settings_content(source &string) ParseResult[CompletionSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[CompletionSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[CompletionSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_completion_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[CompletionSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[CompletionSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_completion_settings_content(source &string, path &string, mut context ParseContext) !CompletionSettingsContent {
 fields := ['words', 'words_min_length', 'lsp', 'lsp_fetch_timeout_ms', 'lsp_insert_mode']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := CompletionSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'words' {
 if *raw == 'null' { continue }
 decoded := words_completion_mode_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.words = decoded
 }
 'words_min_length' {
 if *raw == 'null' { continue }
 decoded := u32_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.words_min_length = decoded
 }
 'lsp' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.lsp = decoded
 }
 'lsp_fetch_timeout_ms' {
 if *raw == 'null' { continue }
 decoded := u64_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.lsp_fetch_timeout_ms = decoded
 }
 'lsp_insert_mode' {
 if *raw == 'null' { continue }
 decoded := lsp_insert_mode_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.lsp_insert_mode = decoded
 }
else {}
}
}
return value
}
pub fn (value &CompletionSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.words { fields << '"words":' + field_value.to_json() }
 if field_value := value.words_min_length { fields << '"words_min_length":' + field_value.str() }
 if field_value := value.lsp { fields << '"lsp":' + field_value.str() }
 if field_value := value.lsp_fetch_timeout_ms { fields << '"lsp_fetch_timeout_ms":' + field_value.str() }
 if field_value := value.lsp_insert_mode { fields << '"lsp_insert_mode":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn prettier_settings_content_from_json(source &string) !PrettierSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_prettier_settings_content(source, &path, mut context)
}
pub fn parse_prettier_settings_content(source &string) ParseResult[PrettierSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[PrettierSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[PrettierSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_prettier_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[PrettierSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[PrettierSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_prettier_settings_content(source &string, path &string, mut context ParseContext) !PrettierSettingsContent {
 fields := ['allowed', 'parser', 'plugins']
 normalized := source.clone()
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := PrettierSettingsContent{}
 mut options := map[string]JsonValue{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'allowed' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.allowed = decoded
 }
 'parser' {
 if *raw == 'null' { continue }
 decoded := json2.decode[string](*raw, strict: true) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.parser = decoded
 }
 'plugins' {
 if *raw == 'null' { continue }
 decoded := string_set_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.plugins = decoded
 }
else { options[member.name.clone()] = json_value_from_json(raw)! }
}
}
value.options = options
return value
}
pub fn (value &PrettierSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.allowed { fields << '"allowed":' + field_value.str() }
 if field_value := value.parser { fields << '"parser":' + json2.encode(field_value) }
 if field_value := value.plugins { fields << '"plugins":' + field_value.to_json() }
if options := value.options { for key, item in &options { fields << json2.encode(key) + ':' + item.to_json() } }
return '{' + fields.join(',') + '}'
}
pub fn indent_guide_settings_content_from_json(source &string) !IndentGuideSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_indent_guide_settings_content(source, &path, mut context)
}
pub fn parse_indent_guide_settings_content(source &string) ParseResult[IndentGuideSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[IndentGuideSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[IndentGuideSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_indent_guide_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[IndentGuideSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[IndentGuideSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_indent_guide_settings_content(source &string, path &string, mut context ParseContext) !IndentGuideSettingsContent {
 fields := ['enabled', 'line_width', 'active_line_width', 'coloring', 'background_coloring']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := IndentGuideSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'enabled' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.enabled = decoded
 }
 'line_width' {
 if *raw == 'null' { continue }
 decoded := u32_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.line_width = decoded
 }
 'active_line_width' {
 if *raw == 'null' { continue }
 decoded := u32_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.active_line_width = decoded
 }
 'coloring' {
 if *raw == 'null' { continue }
 decoded := indent_guide_coloring_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.coloring = decoded
 }
 'background_coloring' {
 if *raw == 'null' { continue }
 decoded := indent_guide_background_coloring_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.background_coloring = decoded
 }
else {}
}
}
return value
}
pub fn (value &IndentGuideSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
 if field_value := value.line_width { fields << '"line_width":' + field_value.str() }
 if field_value := value.active_line_width { fields << '"active_line_width":' + field_value.str() }
 if field_value := value.coloring { fields << '"coloring":' + field_value.to_json() }
 if field_value := value.background_coloring { fields << '"background_coloring":' + field_value.to_json() }
return '{' + fields.join(',') + '}'
}
pub fn language_task_settings_content_from_json(source &string) !LanguageTaskSettingsContent {
 json_validate(source)!
 mut context := ParseContext{}
 path := ''
 return decode_language_task_settings_content(source, &path, mut context)
}
pub fn parse_language_task_settings_content(source &string) ParseResult[LanguageTaskSettingsContent] {
 clean := lenient_json(source) or { return ParseResult[LanguageTaskSettingsContent]{issues: [err.msg()]} }
 json_validate(&clean) or { return ParseResult[LanguageTaskSettingsContent]{issues: [err.msg()]} }
 mut context := ParseContext{recover: true}
 path := ''
 value := decode_language_task_settings_content(&clean, &path, mut context) or {
  context.issues << err.msg()
  return ParseResult[LanguageTaskSettingsContent]{issues: context.issues}
 }
 success := context.issues.len == 0
 return ParseResult[LanguageTaskSettingsContent]{payload: value, success: success, issues: context.issues}
}
fn decode_language_task_settings_content(source &string, path &string, mut context ParseContext) !LanguageTaskSettingsContent {
 fields := ['variables', 'enabled', 'prefer_lsp']
 normalized := json_struct_text(source, &fields)!
 members := json_members(&normalized, json_root_span(&normalized)!)!
 reject_known_duplicates(&members, &fields)!
 mut value := LanguageTaskSettingsContent{}
 for member in &members {
 raw := &normalized[member.value.start..member.value.end]
 child_path := if path.len == 0 { member.name.clone() } else { *path + '.' + member.name }
 match member.name {
 'variables' {
 if *raw == 'null' { continue }
 decoded := string_map_from_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.variables = decoded
 }
 'enabled' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.enabled = decoded
 }
 'prefer_lsp' {
 if *raw == 'null' { continue }
 decoded := bool_json(raw) or {
 message := child_path + ': ' + err.msg()
 if !context.recover { return error(message) }
 context.issues << message
 continue
 }
 value.prefer_lsp = decoded
 }
else {}
}
}
return value
}
pub fn (value &LanguageTaskSettingsContent) to_json() string {
 mut fields := []string{}
 if field_value := value.variables { fields << '"variables":' + json2.encode(field_value) }
 if field_value := value.enabled { fields << '"enabled":' + field_value.str() }
 if field_value := value.prefer_lsp { fields << '"prefer_lsp":' + field_value.str() }
return '{' + fields.join(',') + '}'
}
