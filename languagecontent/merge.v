// SPDX-License-Identifier: GPL-3.0-or-later
// Derive expansions from pinned language.rs; see generate_types.py.
module languagecontent

pub fn (mut value ModifiersContent) merge_from(other &ModifiersContent) {
 value.control = other.control
 value.alt = other.alt
 value.shift = other.shift
 value.platform = other.platform
 value.function = other.function
}
pub fn (mut value EditPredictionSettingsContent) merge_from(other &EditPredictionSettingsContent) {
 if incoming := other.button {
 value.button = incoming
 }
 if incoming := other.provider {
 value.provider = incoming
 }
 if incoming := other.disabled_globs {
 if existing := value.disabled_globs {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.disabled_globs = combined
 } else { value.disabled_globs = incoming.clone() }
 }
 if incoming := other.mode {
 value.mode = incoming
 }
 if incoming := other.copilot {
 if existing := value.copilot {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.copilot = combined
 } else { value.copilot = incoming.clone() }
 }
 if incoming := other.codestral {
 if existing := value.codestral {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.codestral = combined
 } else { value.codestral = incoming.clone() }
 }
 if incoming := other.ollama {
 if existing := value.ollama {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.ollama = combined
 } else { value.ollama = incoming.clone() }
 }
 if incoming := other.open_ai_compatible_api {
 if existing := value.open_ai_compatible_api {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.open_ai_compatible_api = combined
 } else { value.open_ai_compatible_api = incoming.clone() }
 }
 if incoming := other.zed {
 if existing := value.zed {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.zed = combined
 } else { value.zed = incoming.clone() }
 }
 if incoming := other.mercury {
 if existing := value.mercury {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.mercury = combined
 } else { value.mercury = incoming.clone() }
 }
 if incoming := other.allow_data_collection {
 value.allow_data_collection = incoming
 }
}
pub fn (mut value CustomEditPredictionProviderSettingsContent) merge_from(other &CustomEditPredictionProviderSettingsContent) {
 if incoming := other.api_url {
 value.api_url = incoming.clone()
 }
 if incoming := other.prompt_format {
 value.prompt_format = incoming
 }
 if incoming := other.model {
 value.model = incoming.clone()
 }
 if incoming := other.max_output_tokens {
 value.max_output_tokens = incoming
 }
 if incoming := other.prediction_debounce {
 value.prediction_debounce = incoming
 }
}
pub fn (mut value CopilotSettingsContent) merge_from(other &CopilotSettingsContent) {
 if incoming := other.enterprise_uri {
 value.enterprise_uri = incoming.clone()
 }
}
pub fn (mut value CopilotEditPredictionSettingsContent) merge_from(other &CopilotEditPredictionSettingsContent) {
 if incoming := other.proxy {
 value.proxy = incoming.clone()
 }
 if incoming := other.proxy_no_verify {
 value.proxy_no_verify = incoming
 }
 if incoming := other.enable_next_edit_suggestions {
 value.enable_next_edit_suggestions = incoming
 }
 if incoming := other.prediction_debounce {
 value.prediction_debounce = incoming
 }
}
pub fn (mut value CodestralSettingsContent) merge_from(other &CodestralSettingsContent) {
 if incoming := other.model {
 value.model = incoming.clone()
 }
 if incoming := other.max_tokens {
 value.max_tokens = incoming
 }
 if incoming := other.api_url {
 value.api_url = incoming.clone()
 }
 if incoming := other.prediction_debounce {
 value.prediction_debounce = incoming
 }
}
pub fn (mut value ZedEditPredictionSettingsContent) merge_from(other &ZedEditPredictionSettingsContent) {
 if incoming := other.prediction_debounce {
 value.prediction_debounce = incoming
 }
}
pub fn (mut value MercuryEditPredictionSettingsContent) merge_from(other &MercuryEditPredictionSettingsContent) {
 if incoming := other.prediction_debounce {
 value.prediction_debounce = incoming
 }
}
pub fn (mut value OllamaEditPredictionSettingsContent) merge_from(other &OllamaEditPredictionSettingsContent) {
 if incoming := other.model {
 value.model = incoming.clone()
 }
 if incoming := other.max_output_tokens {
 value.max_output_tokens = incoming
 }
 if incoming := other.api_url {
 value.api_url = incoming.clone()
 }
 if incoming := other.prompt_format {
 value.prompt_format = incoming
 }
 if incoming := other.prediction_debounce {
 value.prediction_debounce = incoming
 }
}
pub fn (mut value LanguageSettingsContent) merge_from(other &LanguageSettingsContent) {
 if incoming := other.tab_size {
 value.tab_size = incoming
 }
 if incoming := other.hard_tabs {
 value.hard_tabs = incoming
 }
 if incoming := other.soft_wrap {
 value.soft_wrap = incoming
 }
 if incoming := other.soft_wrap_indent {
 value.soft_wrap_indent = incoming
 }
 if incoming := other.preferred_line_length {
 value.preferred_line_length = incoming
 }
 if incoming := other.show_wrap_guides {
 value.show_wrap_guides = incoming
 }
 if incoming := other.wrap_guides {
 value.wrap_guides = incoming.clone()
 }
 if incoming := other.indent_guides {
 if existing := value.indent_guides {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.indent_guides = combined
 } else { value.indent_guides = incoming.clone() }
 }
 if incoming := other.format_on_save {
 value.format_on_save = incoming
 }
 if incoming := other.remove_trailing_whitespace_on_save {
 value.remove_trailing_whitespace_on_save = incoming
 }
 if incoming := other.ensure_final_newline_on_save {
 value.ensure_final_newline_on_save = incoming
 }
 if incoming := other.line_ending {
 value.line_ending = incoming
 }
 if incoming := other.formatter {
 value.formatter = incoming.clone()
 }
 if incoming := other.prettier {
 if existing := value.prettier {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.prettier = combined
 } else { value.prettier = incoming.clone() }
 }
 if incoming := other.jsx_tag_auto_close {
 if existing := value.jsx_tag_auto_close {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.jsx_tag_auto_close = combined
 } else { value.jsx_tag_auto_close = incoming.clone() }
 }
 if incoming := other.enable_language_server {
 value.enable_language_server = incoming
 }
 if incoming := other.language_servers {
 value.language_servers = incoming.clone()
 }
 if incoming := other.semantic_tokens {
 value.semantic_tokens = incoming
 }
 if incoming := other.document_folding_ranges {
 value.document_folding_ranges = incoming
 }
 if incoming := other.document_symbols {
 value.document_symbols = incoming
 }
 if incoming := other.allow_rewrap {
 value.allow_rewrap = incoming
 }
 if incoming := other.show_edit_predictions {
 value.show_edit_predictions = incoming
 }
 if incoming := other.edit_predictions_disabled_in {
 if existing := value.edit_predictions_disabled_in {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.edit_predictions_disabled_in = combined
 } else { value.edit_predictions_disabled_in = incoming.clone() }
 }
 if incoming := other.show_whitespaces {
 value.show_whitespaces = incoming
 }
 if incoming := other.whitespace_map {
 if existing := value.whitespace_map {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.whitespace_map = combined
 } else { value.whitespace_map = incoming.clone() }
 }
 if incoming := other.extend_comment_on_newline {
 value.extend_comment_on_newline = incoming
 }
 if incoming := other.extend_list_on_newline {
 value.extend_list_on_newline = incoming
 }
 if incoming := other.indent_list_on_tab {
 value.indent_list_on_tab = incoming
 }
 if incoming := other.inlay_hints {
 if existing := value.inlay_hints {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.inlay_hints = combined
 } else { value.inlay_hints = incoming.clone() }
 }
 if incoming := other.use_autoclose {
 value.use_autoclose = incoming
 }
 if incoming := other.use_auto_surround {
 value.use_auto_surround = incoming
 }
 if incoming := other.always_treat_brackets_as_autoclosed {
 value.always_treat_brackets_as_autoclosed = incoming
 }
 if incoming := other.use_on_type_format {
 value.use_on_type_format = incoming
 }
 if incoming := other.code_actions_on_format {
 if existing := value.code_actions_on_format {
 mut combined := existing.clone()
 for key, item in &incoming {
 combined[key.clone()] = item
 }
 value.code_actions_on_format = combined
 } else { value.code_actions_on_format = incoming.clone() }
 }
 if incoming := other.linked_edits {
 value.linked_edits = incoming
 }
 if incoming := other.auto_indent {
 value.auto_indent = incoming
 }
 if incoming := other.auto_indent_on_paste {
 value.auto_indent_on_paste = incoming
 }
 if incoming := other.tasks {
 if existing := value.tasks {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.tasks = combined
 } else { value.tasks = incoming.clone() }
 }
 if incoming := other.show_completions_on_input {
 value.show_completions_on_input = incoming
 }
 if incoming := other.show_completion_documentation {
 value.show_completion_documentation = incoming
 }
 if incoming := other.completions {
 if existing := value.completions {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.completions = combined
 } else { value.completions = incoming.clone() }
 }
 if incoming := other.debuggers {
 value.debuggers = incoming.clone()
 }
 if incoming := other.word_diff_enabled {
 value.word_diff_enabled = incoming
 }
 if incoming := other.colorize_brackets {
 value.colorize_brackets = incoming
 }
}
pub fn (mut value WhitespaceMapContent) merge_from(other &WhitespaceMapContent) {
 if incoming := other.space {
 value.space = incoming
 }
 if incoming := other.tab {
 value.tab = incoming
 }
}
pub fn (mut value JsxTagAutoCloseSettingsContent) merge_from(other &JsxTagAutoCloseSettingsContent) {
 if incoming := other.enabled {
 value.enabled = incoming
 }
}
pub fn (mut value InlayHintSettingsContent) merge_from(other &InlayHintSettingsContent) {
 if incoming := other.enabled {
 value.enabled = incoming
 }
 if incoming := other.show_value_hints {
 value.show_value_hints = incoming
 }
 if incoming := other.show_type_hints {
 value.show_type_hints = incoming
 }
 if incoming := other.show_parameter_hints {
 value.show_parameter_hints = incoming
 }
 if incoming := other.show_other_hints {
 value.show_other_hints = incoming
 }
 if incoming := other.show_background {
 value.show_background = incoming
 }
 if incoming := other.edit_debounce_ms {
 value.edit_debounce_ms = incoming
 }
 if incoming := other.scroll_debounce_ms {
 value.scroll_debounce_ms = incoming
 }
 if incoming := other.toggle_on_modifiers_press {
 if existing := value.toggle_on_modifiers_press {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.toggle_on_modifiers_press = combined
 } else { value.toggle_on_modifiers_press = incoming.clone() }
 }
}
pub fn (mut value CompletionSettingsContent) merge_from(other &CompletionSettingsContent) {
 if incoming := other.words {
 value.words = incoming
 }
 if incoming := other.words_min_length {
 value.words_min_length = incoming
 }
 if incoming := other.lsp {
 value.lsp = incoming
 }
 if incoming := other.lsp_fetch_timeout_ms {
 value.lsp_fetch_timeout_ms = incoming
 }
 if incoming := other.lsp_insert_mode {
 value.lsp_insert_mode = incoming
 }
}
pub fn (mut value PrettierSettingsContent) merge_from(other &PrettierSettingsContent) {
 if incoming := other.allowed {
 value.allowed = incoming
 }
 if incoming := other.parser {
 value.parser = incoming.clone()
 }
 if incoming := other.plugins {
 if existing := value.plugins {
 mut combined := existing.clone()
 combined.merge_from(&incoming)
 value.plugins = combined
 } else { value.plugins = incoming.clone() }
 }
 if incoming := other.options {
 if existing := value.options {
 mut combined := existing.clone()
 for key, item in &incoming {
 if previous := combined[key] { mut merged := previous.clone(); merged.merge_from(item); combined[key.clone()] = merged } else { combined[key.clone()] = item.clone() }
 }
 value.options = combined
 } else { value.options = incoming.clone() }
 }
}
pub fn (mut value IndentGuideSettingsContent) merge_from(other &IndentGuideSettingsContent) {
 if incoming := other.enabled {
 value.enabled = incoming
 }
 if incoming := other.line_width {
 value.line_width = incoming
 }
 if incoming := other.active_line_width {
 value.active_line_width = incoming
 }
 if incoming := other.coloring {
 value.coloring = incoming
 }
 if incoming := other.background_coloring {
 value.background_coloring = incoming
 }
}
pub fn (mut value LanguageTaskSettingsContent) merge_from(other &LanguageTaskSettingsContent) {
 if incoming := other.variables {
 if existing := value.variables {
 mut combined := existing.clone()
 for key, item in &incoming {
 combined[key.clone()] = item.clone()
 }
 value.variables = combined
 } else { value.variables = incoming.clone() }
 }
 if incoming := other.enabled {
 value.enabled = incoming
 }
 if incoming := other.prefer_lsp {
 value.prefer_lsp = incoming
 }
}
