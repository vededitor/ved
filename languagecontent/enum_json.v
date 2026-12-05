// SPDX-License-Identifier: GPL-3.0-or-later
// Derive expansions from pinned language.rs; see generate_types.py.
module languagecontent

import json2

pub fn (value EditPredictionProvider) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value EditPredictionProvider) serde_name() string { return match value {
 .none_ { 'none' }
 .copilot { 'copilot' }
 .zed { 'zed' }
 .codestral { 'codestral' }
 .ollama { 'ollama' }
 .open_ai_compatible_api { 'open_ai_compatible_api' }
 .mercury { 'mercury' }
} }
pub fn edit_prediction_provider_from_json(source &string) !EditPredictionProvider {
 name := unit_variant(source)!
 return match name {
 'none' { .none_ }
 'copilot' { .copilot }
 'zed' { .zed }
 'codestral' { .codestral }
 'ollama' { .ollama }
 'open_ai_compatible_api' { .open_ai_compatible_api }
 'mercury' { .mercury }
 else { return error('unknown EditPredictionProvider variant') }
} }
pub fn (value EditPredictionPromptFormatContent) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value EditPredictionPromptFormatContent) serde_name() string { return match value {
 .infer { 'infer' }
 .zeta { 'zeta' }
 .zeta2 { 'zeta2' }
 .zeta2_1 { 'zeta2_1' }
 .code_llama { 'code_llama' }
 .star_coder { 'star_coder' }
 .deepseek_coder { 'deepseek_coder' }
 .qwen { 'qwen' }
 .code_gemma { 'code_gemma' }
 .codestral { 'codestral' }
 .glm { 'glm' }
 .sweep { 'sweep' }
} }
pub fn edit_prediction_prompt_format_content_from_json(source &string) !EditPredictionPromptFormatContent {
 name := unit_variant(source)!
 return match name {
 'infer' { .infer }
 'zeta' { .zeta }
 'zeta2' { .zeta2 }
 'zeta2_1' { .zeta2_1 }
 'code_llama' { .code_llama }
 'star_coder' { .star_coder }
 'deepseek_coder' { .deepseek_coder }
 'qwen' { .qwen }
 'code_gemma' { .code_gemma }
 'codestral' { .codestral }
 'glm' { .glm }
 'sweep' { .sweep }
 else { return error('unknown EditPredictionPromptFormatContent variant') }
} }
pub fn (value EditPredictionDataCollectionChoice) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value EditPredictionDataCollectionChoice) serde_name() string { return match value {
 .default_ { 'default' }
 .yes { 'yes' }
 .no { 'no' }
} }
pub fn edit_prediction_data_collection_choice_from_json(source &string) !EditPredictionDataCollectionChoice {
 name := unit_variant(source)!
 return match name {
 'default' { .default_ }
 'yes' { .yes }
 'no' { .no }
 else { return error('unknown EditPredictionDataCollectionChoice variant') }
} }
pub fn (value EditPredictionsMode) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value EditPredictionsMode) serde_name() string { return match value {
 .subtle { 'subtle' }
 .eager { 'eager' }
} }
pub fn edit_predictions_mode_from_json(source &string) !EditPredictionsMode {
 name := unit_variant(source)!
 return match name {
 'subtle' { .subtle }
 'eager' { .eager }
 'auto' { .subtle }
 'eager_preview' { .eager }
 else { return error('unknown EditPredictionsMode variant') }
} }
pub fn (value AutoIndentMode) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value AutoIndentMode) serde_name() string { return match value {
 .syntax_aware { 'syntax_aware' }
 .preserve_indent { 'preserve_indent' }
 .none_ { 'none' }
} }
pub fn auto_indent_mode_from_json(source &string) !AutoIndentMode {
 name := unit_variant(source)!
 return match name {
 'syntax_aware' { .syntax_aware }
 'preserve_indent' { .preserve_indent }
 'none' { .none_ }
 else { return error('unknown AutoIndentMode variant') }
} }
pub fn (value SoftWrap) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value SoftWrap) serde_name() string { return match value {
 .none_ { 'none' }
 .prefer_line { 'prefer_line' }
 .editor_width { 'editor_width' }
 .bounded { 'bounded' }
} }
pub fn soft_wrap_from_json(source &string) !SoftWrap {
 name := unit_variant(source)!
 return match name {
 'none' { .none_ }
 'prefer_line' { .prefer_line }
 'editor_width' { .editor_width }
 'bounded' { .bounded }
 'preferred_line_length' { .bounded }
 else { return error('unknown SoftWrap variant') }
} }
pub fn (value SoftWrapIndent) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value SoftWrapIndent) serde_name() string { return match value {
 .none_ { 'none' }
 .same { 'same' }
 .extra_one { 'extra_one' }
 .extra_two { 'extra_two' }
} }
pub fn soft_wrap_indent_from_json(source &string) !SoftWrapIndent {
 name := unit_variant(source)!
 return match name {
 'none' { .none_ }
 'same' { .same }
 'extra_one' { .extra_one }
 'extra_two' { .extra_two }
 else { return error('unknown SoftWrapIndent variant') }
} }
pub fn (value ShowWhitespaceSetting) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value ShowWhitespaceSetting) serde_name() string { return match value {
 .selection { 'selection' }
 .none_ { 'none' }
 .all { 'all' }
 .boundary { 'boundary' }
 .trailing { 'trailing' }
} }
pub fn show_whitespace_setting_from_json(source &string) !ShowWhitespaceSetting {
 name := unit_variant(source)!
 return match name {
 'selection' { .selection }
 'none' { .none_ }
 'all' { .all }
 'boundary' { .boundary }
 'trailing' { .trailing }
 else { return error('unknown ShowWhitespaceSetting variant') }
} }
pub fn (value RewrapBehavior) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value RewrapBehavior) serde_name() string { return match value {
 .in_comments { 'in_comments' }
 .in_selections { 'in_selections' }
 .anywhere { 'anywhere' }
} }
pub fn rewrap_behavior_from_json(source &string) !RewrapBehavior {
 name := unit_variant(source)!
 return match name {
 'in_comments' { .in_comments }
 'in_selections' { .in_selections }
 'anywhere' { .anywhere }
 else { return error('unknown RewrapBehavior variant') }
} }
pub fn (value InlayHintKind) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value InlayHintKind) serde_name() string { return match value {
 .type_hint { 'type' }
 .parameter { 'parameter' }
} }
pub fn inlay_hint_kind_from_json(source &string) !InlayHintKind {
 name := unit_variant(source)!
 return match name {
 'type' { .type_hint }
 'parameter' { .parameter }
 else { return error('unknown InlayHintKind variant') }
} }
pub fn (value LspInsertMode) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value LspInsertMode) serde_name() string { return match value {
 .insert { 'insert' }
 .replace { 'replace' }
 .replace_subsequence { 'replace_subsequence' }
 .replace_suffix { 'replace_suffix' }
} }
pub fn lsp_insert_mode_from_json(source &string) !LspInsertMode {
 name := unit_variant(source)!
 return match name {
 'insert' { .insert }
 'replace' { .replace }
 'replace_subsequence' { .replace_subsequence }
 'replace_suffix' { .replace_suffix }
 else { return error('unknown LspInsertMode variant') }
} }
pub fn (value WordsCompletionMode) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value WordsCompletionMode) serde_name() string { return match value {
 .enabled { 'enabled' }
 .fallback { 'fallback' }
 .disabled { 'disabled' }
} }
pub fn words_completion_mode_from_json(source &string) !WordsCompletionMode {
 name := unit_variant(source)!
 return match name {
 'enabled' { .enabled }
 'fallback' { .fallback }
 'disabled' { .disabled }
 else { return error('unknown WordsCompletionMode variant') }
} }
pub fn (value FormatOnSave) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value FormatOnSave) serde_name() string { return match value {
 .on { 'on' }
 .off { 'off' }
 .modifications { 'modifications' }
 .modifications_if_available { 'modifications_if_available' }
} }
pub fn format_on_save_from_json(source &string) !FormatOnSave {
 name := unit_variant(source)!
 return match name {
 'on' { .on }
 'off' { .off }
 'modifications' { .modifications }
 'modifications_if_available' { .modifications_if_available }
 else { return error('unknown FormatOnSave variant') }
} }
pub fn (value LineEndingSetting) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value LineEndingSetting) serde_name() string { return match value {
 .detect { 'detect' }
 .prefer_lf { 'prefer_lf' }
 .prefer_crlf { 'prefer_crlf' }
 .enforce_lf { 'enforce_lf' }
 .enforce_crlf { 'enforce_crlf' }
} }
pub fn line_ending_setting_from_json(source &string) !LineEndingSetting {
 name := unit_variant(source)!
 return match name {
 'detect' { .detect }
 'prefer_lf' { .prefer_lf }
 'prefer_crlf' { .prefer_crlf }
 'enforce_lf' { .enforce_lf }
 'enforce_crlf' { .enforce_crlf }
 else { return error('unknown LineEndingSetting variant') }
} }
pub fn (value IndentGuideColoring) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value IndentGuideColoring) serde_name() string { return match value {
 .disabled { 'disabled' }
 .fixed { 'fixed' }
 .indent_aware { 'indent_aware' }
} }
pub fn indent_guide_coloring_from_json(source &string) !IndentGuideColoring {
 name := unit_variant(source)!
 return match name {
 'disabled' { .disabled }
 'fixed' { .fixed }
 'indent_aware' { .indent_aware }
 else { return error('unknown IndentGuideColoring variant') }
} }
pub fn (value IndentGuideBackgroundColoring) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value IndentGuideBackgroundColoring) serde_name() string { return match value {
 .disabled { 'disabled' }
 .indent_aware { 'indent_aware' }
} }
pub fn indent_guide_background_coloring_from_json(source &string) !IndentGuideBackgroundColoring {
 name := unit_variant(source)!
 return match name {
 'disabled' { .disabled }
 'indent_aware' { .indent_aware }
 else { return error('unknown IndentGuideBackgroundColoring variant') }
} }
pub fn (value SemanticTokens) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value SemanticTokens) serde_name() string { return match value {
 .off { 'off' }
 .combined { 'combined' }
 .full { 'full' }
} }
pub fn semantic_tokens_from_json(source &string) !SemanticTokens {
 name := unit_variant(source)!
 return match name {
 'off' { .off }
 'combined' { .combined }
 'full' { .full }
 else { return error('unknown SemanticTokens variant') }
} }
pub fn (value DocumentFoldingRanges) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value DocumentFoldingRanges) serde_name() string { return match value {
 .off { 'off' }
 .on { 'on' }
} }
pub fn document_folding_ranges_from_json(source &string) !DocumentFoldingRanges {
 name := unit_variant(source)!
 return match name {
 'off' { .off }
 'on' { .on }
 else { return error('unknown DocumentFoldingRanges variant') }
} }
pub fn (value DocumentSymbols) to_json() string { return json2.encode(value.serde_name()) }
pub fn (value DocumentSymbols) serde_name() string { return match value {
 .off { 'off' }
 .on { 'on' }
} }
pub fn document_symbols_from_json(source &string) !DocumentSymbols {
 name := unit_variant(source)!
 return match name {
 'off' { .off }
 'on' { .on }
 else { return error('unknown DocumentSymbols variant') }
} }
