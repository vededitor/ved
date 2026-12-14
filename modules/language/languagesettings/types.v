// SPDX-License-Identifier: GPL-3.0-or-later
module languagesettings

pub struct WhitespaceMap implements IClone {
pub mut:
	space string
	tab string
}

pub struct LanguageSettings implements IClone {
pub mut:
	tab_size u32
	hard_tabs bool
	soft_wrap string
	soft_wrap_indent string
	preferred_line_length u32
	show_wrap_guides bool
	wrap_guides []int
	indent_guides IndentGuideSettings
	format_on_save string
	remove_trailing_whitespace_on_save bool
	ensure_final_newline_on_save bool
	line_ending LineEndingSetting
	formatter []string
	prettier PrettierSettings
	jsx_tag_auto_close bool
	enable_language_server bool
	language_servers []ConfiguredLanguageServer
	semantic_tokens string
	document_folding_ranges string
	document_symbols string
	allow_rewrap string
	show_edit_predictions bool
	edit_predictions_disabled_in []string
	show_whitespaces ShowWhitespaceSetting
	whitespace_map WhitespaceMap
	extend_comment_on_newline bool
	extend_list_on_newline bool
	indent_list_on_tab bool
	inlay_hints InlayHintSettings
	use_autoclose bool
	use_auto_surround bool
	use_on_type_format bool
	auto_indent AutoIndentMode
	auto_indent_on_paste bool
	always_treat_brackets_as_autoclosed bool
	code_actions_on_format map[string]bool
	linked_edits bool
	tasks LanguageTaskSettings
	show_completions_on_input bool
	show_completion_documentation bool
	completions CompletionSettings
	debuggers []string
	word_diff_enabled bool
	colorize_brackets bool
}

pub struct CompletionSettings implements IClone {
pub mut:
	words string
	words_min_length int
	lsp bool
	lsp_fetch_timeout_ms u64
	lsp_insert_mode string
}

pub struct IndentGuideSettings implements IClone {
pub mut:
	enabled bool
	line_width u32
	active_line_width u32
	coloring string
	background_coloring string
}

pub struct LanguageTaskSettings implements IClone {
pub mut:
	variables map[string]string
	enabled bool
	prefer_lsp bool
}

pub struct PrettierSettings implements IClone {
pub mut:
	allowed bool
	parser ?string
	plugins []string
	options map[string]string
}

pub struct InlayHintSettings implements IClone {
pub mut:
	enabled bool
	show_value_hints bool
	show_type_hints bool
	show_parameter_hints bool
	show_other_hints bool
	show_background bool
	edit_debounce_ms u64
	scroll_debounce_ms u64
	toggle_on_modifiers_press ?Modifiers
}

pub struct EditPredictionSettings implements IClone {
pub mut:
	button bool
	provider EditPredictionProvider
	disabled_globs []DisabledGlob
	mode string
	copilot CopilotEditPredictionSettings
	codestral CodestralSettings
	ollama ?OpenAiCompatibleEditPredictionSettings
	open_ai_compatible_api ?OpenAiCompatibleEditPredictionSettings
	zed ZedEditPredictionSettings
	mercury MercuryEditPredictionSettings
	allow_data_collection string
}

pub struct CopilotEditPredictionSettings implements IClone {
pub mut:
	proxy ?string
	proxy_no_verify ?bool
	enable_next_edit_suggestions ?bool
	prediction_debounce u64
}

pub struct CodestralSettings implements IClone {
pub mut:
	model ?string
	max_tokens ?u32
	api_url ?string
	prediction_debounce u64
}

pub struct ZedEditPredictionSettings implements IClone {
pub mut:
	prediction_debounce u64
}

pub struct MercuryEditPredictionSettings implements IClone {
pub mut:
	prediction_debounce u64
}

pub struct OpenAiCompatibleEditPredictionSettings implements IClone {
pub mut:
	model string
	max_output_tokens u32
	api_url string
	prompt_format EditPredictionPromptFormat
	prediction_debounce u64
}
