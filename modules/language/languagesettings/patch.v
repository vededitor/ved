module languagesettings

import modules.settings.settingsjson

pub struct LanguageSettingsPatch implements IClone {
pub:
	tab_size ?u32
	hard_tabs ?bool
	soft_wrap ?string
	soft_wrap_indent ?string
	preferred_line_length ?u32
	show_wrap_guides ?bool
	wrap_guides ?[]int
	indent_guides ?IndentGuideSettingsPatch
	format_on_save ?string
	remove_trailing_whitespace_on_save ?bool
	ensure_final_newline_on_save ?bool
	line_ending ?LineEndingSetting
	formatter ?[]string
	prettier ?PrettierSettingsPatch
	jsx_tag_auto_close ?bool
	enable_language_server ?bool
	language_servers ?[]ConfiguredLanguageServer
	semantic_tokens ?string
	document_folding_ranges ?string
	document_symbols ?string
	allow_rewrap ?string
	show_edit_predictions ?bool
	edit_predictions_disabled_in ?[]string
	show_whitespaces ?ShowWhitespaceSetting
	whitespace_map ?WhitespaceMapPatch
	extend_comment_on_newline ?bool
	extend_list_on_newline ?bool
	indent_list_on_tab ?bool
	inlay_hints ?InlayHintSettingsPatch
	use_autoclose ?bool
	use_auto_surround ?bool
	use_on_type_format ?bool
	auto_indent ?AutoIndentMode
	auto_indent_on_paste ?bool
	always_treat_brackets_as_autoclosed ?bool
	code_actions_on_format ?map[string]bool
	linked_edits ?bool
	tasks ?LanguageTaskSettingsPatch
	show_completions_on_input ?bool
	show_completion_documentation ?bool
	completions ?CompletionSettingsPatch
	debuggers ?[]string
	word_diff_enabled ?bool
	colorize_brackets ?bool
}

pub fn (patch &LanguageSettingsPatch) apply(mut settings LanguageSettings) {
	if value := patch.tab_size { settings.tab_size = value }
	if value := patch.hard_tabs { settings.hard_tabs = value }
	if value := patch.soft_wrap { settings.soft_wrap = value.clone() }
	if value := patch.soft_wrap_indent { settings.soft_wrap_indent = value.clone() }
	if value := patch.preferred_line_length { settings.preferred_line_length = value }
	if value := patch.show_wrap_guides { settings.show_wrap_guides = value }
	if value := patch.wrap_guides { settings.wrap_guides = value.clone() }
	if value := patch.indent_guides { value.apply(mut settings.indent_guides) }
	if value := patch.format_on_save { settings.format_on_save = value.clone() }
	if value := patch.remove_trailing_whitespace_on_save { settings.remove_trailing_whitespace_on_save = value }
	if value := patch.ensure_final_newline_on_save { settings.ensure_final_newline_on_save = value }
	if value := patch.line_ending { settings.line_ending = value }
	if value := patch.formatter { settings.formatter = value.clone() }
	if value := patch.prettier { value.apply(mut settings.prettier) }
	if value := patch.jsx_tag_auto_close { settings.jsx_tag_auto_close = value }
	if value := patch.enable_language_server { settings.enable_language_server = value }
	if value := patch.language_servers { settings.language_servers = value.clone() }
	if value := patch.semantic_tokens { settings.semantic_tokens = value.clone() }
	if value := patch.document_folding_ranges { settings.document_folding_ranges = value.clone() }
	if value := patch.document_symbols { settings.document_symbols = value.clone() }
	if value := patch.allow_rewrap { settings.allow_rewrap = value.clone() }
	if value := patch.show_edit_predictions { settings.show_edit_predictions = value }
	if value := patch.edit_predictions_disabled_in { settings.edit_predictions_disabled_in = extend_scopes(&settings.edit_predictions_disabled_in, &value) }
	if value := patch.show_whitespaces { settings.show_whitespaces = value }
	if value := patch.whitespace_map { value.apply(mut settings.whitespace_map) }
	if value := patch.extend_comment_on_newline { settings.extend_comment_on_newline = value }
	if value := patch.extend_list_on_newline { settings.extend_list_on_newline = value }
	if value := patch.indent_list_on_tab { settings.indent_list_on_tab = value }
	if value := patch.inlay_hints { value.apply(mut settings.inlay_hints) }
	if value := patch.use_autoclose { settings.use_autoclose = value }
	if value := patch.use_auto_surround { settings.use_auto_surround = value }
	if value := patch.use_on_type_format { settings.use_on_type_format = value }
	if value := patch.auto_indent { settings.auto_indent = value }
	if value := patch.auto_indent_on_paste { settings.auto_indent_on_paste = value }
	if value := patch.always_treat_brackets_as_autoclosed { settings.always_treat_brackets_as_autoclosed = value }
	if value := patch.code_actions_on_format { for key, item in value { settings.code_actions_on_format[key] = item } }
	if value := patch.linked_edits { settings.linked_edits = value }
	if value := patch.tasks { value.apply(mut settings.tasks) }
	if value := patch.show_completions_on_input { settings.show_completions_on_input = value }
	if value := patch.show_completion_documentation { settings.show_completion_documentation = value }
	if value := patch.completions { value.apply(mut settings.completions) }
	if value := patch.debuggers { settings.debuggers = value.clone() }
	if value := patch.word_diff_enabled { settings.word_diff_enabled = value }
	if value := patch.colorize_brackets { settings.colorize_brackets = value }
}

pub struct IndentGuideSettingsPatch implements IClone {
pub:
	enabled ?bool
	line_width ?u32
	active_line_width ?u32
	coloring ?string
	background_coloring ?string
}

pub fn (patch &IndentGuideSettingsPatch) apply(mut settings IndentGuideSettings) {
	if value := patch.enabled { settings.enabled = value }
	if value := patch.line_width { settings.line_width = value }
	if value := patch.active_line_width { settings.active_line_width = value }
	if value := patch.coloring { settings.coloring = value.clone() }
	if value := patch.background_coloring { settings.background_coloring = value.clone() }
}

pub struct PrettierSettingsPatch implements IClone {
pub:
	allowed ?bool
	parser ?string
	plugins ?[]string
	options ?map[string]string
}

pub fn (patch &PrettierSettingsPatch) apply(mut settings PrettierSettings) {
	if value := patch.allowed { settings.allowed = value }
	if value := patch.parser { settings.parser = value.clone() }
	if value := patch.plugins { for plugin in value { if plugin !in settings.plugins { settings.plugins << plugin.clone() } } }
	if value := patch.options { for key, item in value { if key in settings.options { settings.options[key] = merge_json_option(settings.options[key].clone(), item.clone()) } else { settings.options[key] = item.clone() } } }
}

pub struct WhitespaceMapPatch implements IClone {
pub:
	space ?string
	tab ?string
}

pub fn (patch &WhitespaceMapPatch) apply(mut settings WhitespaceMap) {
	if value := patch.space { settings.space = value.clone() }
	if value := patch.tab { settings.tab = value.clone() }
}

pub struct InlayHintSettingsPatch implements IClone {
pub:
	enabled ?bool
	show_value_hints ?bool
	show_type_hints ?bool
	show_parameter_hints ?bool
	show_other_hints ?bool
	show_background ?bool
	edit_debounce_ms ?u64
	scroll_debounce_ms ?u64
	toggle_on_modifiers_press ?Modifiers
}

pub fn (patch &InlayHintSettingsPatch) apply(mut settings InlayHintSettings) {
	if value := patch.enabled { settings.enabled = value }
	if value := patch.show_value_hints { settings.show_value_hints = value }
	if value := patch.show_type_hints { settings.show_type_hints = value }
	if value := patch.show_parameter_hints { settings.show_parameter_hints = value }
	if value := patch.show_other_hints { settings.show_other_hints = value }
	if value := patch.show_background { settings.show_background = value }
	if value := patch.edit_debounce_ms { settings.edit_debounce_ms = value }
	if value := patch.scroll_debounce_ms { settings.scroll_debounce_ms = value }
	if value := patch.toggle_on_modifiers_press { settings.toggle_on_modifiers_press = value }
}

pub struct LanguageTaskSettingsPatch implements IClone {
pub:
	variables ?map[string]string
	enabled ?bool
	prefer_lsp ?bool
}

pub fn (patch &LanguageTaskSettingsPatch) apply(mut settings LanguageTaskSettings) {
	if value := patch.variables { for key, item in value { settings.variables[key] = item.clone() } }
	if value := patch.enabled { settings.enabled = value }
	if value := patch.prefer_lsp { settings.prefer_lsp = value }
}

pub struct CompletionSettingsPatch implements IClone {
pub:
	words ?string
	words_min_length ?int
	lsp ?bool
	lsp_fetch_timeout_ms ?u64
	lsp_insert_mode ?string
}

pub fn (patch &CompletionSettingsPatch) apply(mut settings CompletionSettings) {
	if value := patch.words { settings.words = value.clone() }
	if value := patch.words_min_length { settings.words_min_length = value }
	if value := patch.lsp { settings.lsp = value }
	if value := patch.lsp_fetch_timeout_ms { settings.lsp_fetch_timeout_ms = value }
	if value := patch.lsp_insert_mode { settings.lsp_insert_mode = value.clone() }
}

fn extend_scopes(inherited &[]string, configured &[]string) []string {
    mut result := []string{}
    for value in configured {
        if *value == '...' { for old in inherited { if *old !in result { result << old.clone() } } }
        else if *value !in result { result << value.clone() }
    }
    return result
}
fn merge_json_option(old string, next string) string {
    mut previous := settingsjson.parse_json_with_comments(&old) or { panic('invalid JSON settings value: ${err}') }
    value := settingsjson.parse_json_with_comments(&next) or { panic('invalid JSON settings value: ${err}') }
    merge_json_tree(mut previous, &value)
    return previous.str()
}
fn merge_json_tree(mut old settingsjson.JsonValue, next &settingsjson.JsonValue) {
    if old.kind == .object_value && next.kind == .object_value {
        for index, key in next.keys {
            found := old.key_index(&key)
            if found >= 0 { merge_json_tree(mut old.children[found], &next.children[index]) }
            else { old.put(key.clone(), next.children[index].clone()) }
        }
    } else { old = next.clone() }
}
