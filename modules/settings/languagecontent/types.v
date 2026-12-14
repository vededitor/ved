// SPDX-License-Identifier: GPL-3.0-or-later
// Derive expansions from pinned language.rs; see generate_types.py.
module languagecontent

pub enum EditPredictionProvider {
	copilot
	none_
	zed
	codestral
	ollama
	open_ai_compatible_api
	mercury
}
pub fn (mut value EditPredictionProvider) merge_from(other &EditPredictionProvider) { value = *other }
pub fn edit_prediction_provider_variants() []EditPredictionProvider { return [EditPredictionProvider.none_, EditPredictionProvider.copilot, EditPredictionProvider.zed, EditPredictionProvider.codestral, EditPredictionProvider.ollama, EditPredictionProvider.open_ai_compatible_api, EditPredictionProvider.mercury] }
pub fn edit_prediction_provider_variant_names() []string { return ['None', 'Copilot', 'Zed', 'Codestral', 'Ollama', 'OpenAiCompatibleApi', 'Mercury'] }
pub enum EditPredictionPromptFormatContent {
	infer
	zeta
	zeta2
	zeta2_1
	code_llama
	star_coder
	deepseek_coder
	qwen
	code_gemma
	codestral
	glm
	sweep
}
pub fn (mut value EditPredictionPromptFormatContent) merge_from(other &EditPredictionPromptFormatContent) { value = *other }
pub fn edit_prediction_prompt_format_content_variants() []EditPredictionPromptFormatContent { return [EditPredictionPromptFormatContent.infer, EditPredictionPromptFormatContent.zeta, EditPredictionPromptFormatContent.zeta2, EditPredictionPromptFormatContent.zeta2_1, EditPredictionPromptFormatContent.code_llama, EditPredictionPromptFormatContent.star_coder, EditPredictionPromptFormatContent.deepseek_coder, EditPredictionPromptFormatContent.qwen, EditPredictionPromptFormatContent.code_gemma, EditPredictionPromptFormatContent.codestral, EditPredictionPromptFormatContent.glm, EditPredictionPromptFormatContent.sweep] }
pub fn edit_prediction_prompt_format_content_variant_names() []string { return ['Infer', 'Zeta', 'Zeta2', 'Zeta2_1', 'CodeLlama', 'StarCoder', 'DeepseekCoder', 'Qwen', 'CodeGemma', 'Codestral', 'Glm', 'Sweep'] }
pub enum EditPredictionDataCollectionChoice {
	default_
	yes
	no
}
pub fn (mut value EditPredictionDataCollectionChoice) merge_from(other &EditPredictionDataCollectionChoice) { value = *other }
pub fn edit_prediction_data_collection_choice_variants() []EditPredictionDataCollectionChoice { return [EditPredictionDataCollectionChoice.default_, EditPredictionDataCollectionChoice.yes, EditPredictionDataCollectionChoice.no] }
pub fn edit_prediction_data_collection_choice_variant_names() []string { return ['Default', 'Yes', 'No'] }
pub enum EditPredictionsMode {
	eager
	subtle
}
pub fn (mut value EditPredictionsMode) merge_from(other &EditPredictionsMode) { value = *other }
pub fn edit_predictions_mode_variants() []EditPredictionsMode { return [EditPredictionsMode.subtle, EditPredictionsMode.eager] }
pub fn edit_predictions_mode_variant_names() []string { return ['Subtle', 'Eager'] }
pub enum AutoIndentMode {
	syntax_aware
	preserve_indent
	none_
}
pub fn (mut value AutoIndentMode) merge_from(other &AutoIndentMode) { value = *other }
pub fn auto_indent_mode_variants() []AutoIndentMode { return [AutoIndentMode.syntax_aware, AutoIndentMode.preserve_indent, AutoIndentMode.none_] }
pub fn auto_indent_mode_variant_names() []string { return ['SyntaxAware', 'PreserveIndent', 'None'] }
pub enum SoftWrap {
	none_
	prefer_line
	editor_width
	bounded
}
pub fn (mut value SoftWrap) merge_from(other &SoftWrap) { value = *other }
pub fn soft_wrap_variants() []SoftWrap { return [SoftWrap.none_, SoftWrap.prefer_line, SoftWrap.editor_width, SoftWrap.bounded] }
pub fn soft_wrap_variant_names() []string { return ['None', 'PreferLine', 'EditorWidth', 'Bounded'] }
pub enum SoftWrapIndent {
	same
	none_
	extra_one
	extra_two
}
pub fn (mut value SoftWrapIndent) merge_from(other &SoftWrapIndent) { value = *other }
pub fn soft_wrap_indent_variants() []SoftWrapIndent { return [SoftWrapIndent.none_, SoftWrapIndent.same, SoftWrapIndent.extra_one, SoftWrapIndent.extra_two] }
pub fn soft_wrap_indent_variant_names() []string { return ['None', 'Same', 'ExtraOne', 'ExtraTwo'] }
pub enum ShowWhitespaceSetting {
	selection
	none_
	all
	boundary
	trailing
}
pub fn (mut value ShowWhitespaceSetting) merge_from(other &ShowWhitespaceSetting) { value = *other }
pub fn show_whitespace_setting_variants() []ShowWhitespaceSetting { return [ShowWhitespaceSetting.selection, ShowWhitespaceSetting.none_, ShowWhitespaceSetting.all, ShowWhitespaceSetting.boundary, ShowWhitespaceSetting.trailing] }
pub fn show_whitespace_setting_variant_names() []string { return ['Selection', 'None', 'All', 'Boundary', 'Trailing'] }
pub enum RewrapBehavior {
	in_comments
	in_selections
	anywhere
}
pub fn (mut value RewrapBehavior) merge_from(other &RewrapBehavior) { value = *other }
pub fn rewrap_behavior_variants() []RewrapBehavior { return [RewrapBehavior.in_comments, RewrapBehavior.in_selections, RewrapBehavior.anywhere] }
pub fn rewrap_behavior_variant_names() []string { return ['InComments', 'InSelections', 'Anywhere'] }
pub enum InlayHintKind {
	type_hint
	parameter
}
pub fn (mut value InlayHintKind) merge_from(other &InlayHintKind) { value = *other }
pub fn inlay_hint_kind_variants() []InlayHintKind { return [InlayHintKind.type_hint, InlayHintKind.parameter] }
pub fn inlay_hint_kind_variant_names() []string { return ['Type', 'Parameter'] }
pub enum LspInsertMode {
	insert
	replace
	replace_subsequence
	replace_suffix
}
pub fn (mut value LspInsertMode) merge_from(other &LspInsertMode) { value = *other }
pub fn lsp_insert_mode_variants() []LspInsertMode { return [LspInsertMode.insert, LspInsertMode.replace, LspInsertMode.replace_subsequence, LspInsertMode.replace_suffix] }
pub fn lsp_insert_mode_variant_names() []string { return ['Insert', 'Replace', 'ReplaceSubsequence', 'ReplaceSuffix'] }
pub enum WordsCompletionMode {
	enabled
	fallback
	disabled
}
pub fn (mut value WordsCompletionMode) merge_from(other &WordsCompletionMode) { value = *other }
pub fn words_completion_mode_variants() []WordsCompletionMode { return [WordsCompletionMode.enabled, WordsCompletionMode.fallback, WordsCompletionMode.disabled] }
pub fn words_completion_mode_variant_names() []string { return ['Enabled', 'Fallback', 'Disabled'] }
pub enum FormatOnSave {
	on
	off
	modifications
	modifications_if_available
}
pub fn (mut value FormatOnSave) merge_from(other &FormatOnSave) { value = *other }
pub fn format_on_save_variants() []FormatOnSave { return [FormatOnSave.on, FormatOnSave.off, FormatOnSave.modifications, FormatOnSave.modifications_if_available] }
pub fn format_on_save_variant_names() []string { return ['On', 'Off', 'Modifications', 'ModificationsIfAvailable'] }
pub enum LineEndingSetting {
	detect
	prefer_lf
	prefer_crlf
	enforce_lf
	enforce_crlf
}
pub fn (mut value LineEndingSetting) merge_from(other &LineEndingSetting) { value = *other }
pub fn line_ending_setting_variants() []LineEndingSetting { return [LineEndingSetting.detect, LineEndingSetting.prefer_lf, LineEndingSetting.prefer_crlf, LineEndingSetting.enforce_lf, LineEndingSetting.enforce_crlf] }
pub fn line_ending_setting_variant_names() []string { return ['Detect', 'Prefer LF', 'Prefer CRLF', 'Enforce LF', 'Enforce CRLF'] }
pub enum IndentGuideColoring {
	fixed
	disabled
	indent_aware
}
pub fn (mut value IndentGuideColoring) merge_from(other &IndentGuideColoring) { value = *other }
pub fn indent_guide_coloring_variants() []IndentGuideColoring { return [IndentGuideColoring.disabled, IndentGuideColoring.fixed, IndentGuideColoring.indent_aware] }
pub fn indent_guide_coloring_variant_names() []string { return ['Disabled', 'Fixed', 'IndentAware'] }
pub enum IndentGuideBackgroundColoring {
	disabled
	indent_aware
}
pub fn (mut value IndentGuideBackgroundColoring) merge_from(other &IndentGuideBackgroundColoring) { value = *other }
pub fn indent_guide_background_coloring_variants() []IndentGuideBackgroundColoring { return [IndentGuideBackgroundColoring.disabled, IndentGuideBackgroundColoring.indent_aware] }
pub fn indent_guide_background_coloring_variant_names() []string { return ['Disabled', 'IndentAware'] }
pub enum SemanticTokens {
	off
	combined
	full
}
pub fn (mut value SemanticTokens) merge_from(other &SemanticTokens) { value = *other }
pub fn semantic_tokens_variants() []SemanticTokens { return [SemanticTokens.off, SemanticTokens.combined, SemanticTokens.full] }
pub fn semantic_tokens_variant_names() []string { return ['Off', 'Combined', 'Full'] }
pub enum DocumentFoldingRanges {
	off
	on
}
pub fn (mut value DocumentFoldingRanges) merge_from(other &DocumentFoldingRanges) { value = *other }
pub fn document_folding_ranges_variants() []DocumentFoldingRanges { return [DocumentFoldingRanges.off, DocumentFoldingRanges.on] }
pub fn document_folding_ranges_variant_names() []string { return ['Off', 'On'] }
pub enum DocumentSymbols {
	off
	on
}
pub fn (mut value DocumentSymbols) merge_from(other &DocumentSymbols) { value = *other }
pub fn document_symbols_variants() []DocumentSymbols { return [DocumentSymbols.off, DocumentSymbols.on] }
pub fn document_symbols_variant_names() []string { return ['Off', 'On'] }
pub struct ModifiersContent implements IClone {
pub mut:
	control bool
	alt bool
	shift bool
	platform bool
	function bool
}
pub struct AllLanguageSettingsContent implements IClone {
pub mut:
	edit_predictions ?EditPredictionSettingsContent
	defaults LanguageSettingsContent
	languages LanguageToSettingsMap
	file_types ?FileTypeMap
}
pub struct EditPredictionSettingsContent implements IClone {
pub mut:
	button ?bool
	provider ?EditPredictionProvider
	disabled_globs ?SplicingVec
	mode ?EditPredictionsMode
	copilot ?CopilotEditPredictionSettingsContent
	codestral ?CodestralSettingsContent
	ollama ?OllamaEditPredictionSettingsContent
	open_ai_compatible_api ?CustomEditPredictionProviderSettingsContent
	zed ?ZedEditPredictionSettingsContent
	mercury ?MercuryEditPredictionSettingsContent
	allow_data_collection ?EditPredictionDataCollectionChoice
}
pub struct CustomEditPredictionProviderSettingsContent implements IClone {
pub mut:
	api_url ?string
	prompt_format ?EditPredictionPromptFormatContent
	model ?string
	max_output_tokens ?u32
	prediction_debounce ?DelayMs
}
pub struct CopilotSettingsContent implements IClone {
pub mut:
	enterprise_uri ?string
}
pub struct CopilotEditPredictionSettingsContent implements IClone {
pub mut:
	proxy ?string
	proxy_no_verify ?bool
	enable_next_edit_suggestions ?bool
	prediction_debounce ?DelayMs
}
pub struct CodestralSettingsContent implements IClone {
pub mut:
	model ?string
	max_tokens ?u32
	api_url ?string
	prediction_debounce ?DelayMs
}
pub struct ZedEditPredictionSettingsContent implements IClone {
pub mut:
	prediction_debounce ?DelayMs
}
pub struct MercuryEditPredictionSettingsContent implements IClone {
pub mut:
	prediction_debounce ?DelayMs
}
pub struct OllamaEditPredictionSettingsContent implements IClone {
pub mut:
	model ?OllamaModelName
	max_output_tokens ?u32
	api_url ?string
	prompt_format ?EditPredictionPromptFormatContent
	prediction_debounce ?DelayMs
}
pub struct LanguageSettingsContent implements IClone {
pub mut:
	tab_size ?NonZeroU32
	hard_tabs ?bool
	soft_wrap ?SoftWrap
	soft_wrap_indent ?SoftWrapIndent
	preferred_line_length ?u32
	show_wrap_guides ?bool
	wrap_guides ?[]u64
	indent_guides ?IndentGuideSettingsContent
	format_on_save ?FormatOnSave
	remove_trailing_whitespace_on_save ?bool
	ensure_final_newline_on_save ?bool
	line_ending ?LineEndingSetting
	formatter ?FormatterList
	prettier ?PrettierSettingsContent
	jsx_tag_auto_close ?JsxTagAutoCloseSettingsContent
	enable_language_server ?bool
	language_servers ?[]ConfiguredLanguageServer
	semantic_tokens ?SemanticTokens
	document_folding_ranges ?DocumentFoldingRanges
	document_symbols ?DocumentSymbols
	allow_rewrap ?RewrapBehavior
	show_edit_predictions ?bool
	edit_predictions_disabled_in ?SplicingVec
	show_whitespaces ?ShowWhitespaceSetting
	whitespace_map ?WhitespaceMapContent
	extend_comment_on_newline ?bool
	extend_list_on_newline ?bool
	indent_list_on_tab ?bool
	inlay_hints ?InlayHintSettingsContent
	use_autoclose ?bool
	use_auto_surround ?bool
	always_treat_brackets_as_autoclosed ?bool
	use_on_type_format ?bool
	code_actions_on_format ?map[string]bool
	linked_edits ?bool
	auto_indent ?AutoIndentMode
	auto_indent_on_paste ?bool
	tasks ?LanguageTaskSettingsContent
	show_completions_on_input ?bool
	show_completion_documentation ?bool
	completions ?CompletionSettingsContent
	debuggers ?[]string
	word_diff_enabled ?bool
	colorize_brackets ?bool
}
pub struct WhitespaceMapContent implements IClone {
pub mut:
	space ?rune
	tab ?rune
}
pub struct JsxTagAutoCloseSettingsContent implements IClone {
pub mut:
	enabled ?bool
}
pub struct InlayHintSettingsContent implements IClone {
pub mut:
	enabled ?bool
	show_value_hints ?bool
	show_type_hints ?bool
	show_parameter_hints ?bool
	show_other_hints ?bool
	show_background ?bool
	edit_debounce_ms ?u64
	scroll_debounce_ms ?u64
	toggle_on_modifiers_press ?ModifiersContent
}
pub struct CompletionSettingsContent implements IClone {
pub mut:
	words ?WordsCompletionMode
	words_min_length ?u32
	lsp ?bool
	lsp_fetch_timeout_ms ?u64
	lsp_insert_mode ?LspInsertMode
}
pub struct PrettierSettingsContent implements IClone {
pub mut:
	allowed ?bool
	parser ?string
	plugins ?StringSet
	options ?map[string]JsonValue
}
pub struct IndentGuideSettingsContent implements IClone {
pub mut:
	enabled ?bool
	line_width ?u32
	active_line_width ?u32
	coloring ?IndentGuideColoring
	background_coloring ?IndentGuideBackgroundColoring
}
pub struct LanguageTaskSettingsContent implements IClone {
pub mut:
	variables ?map[string]string
	enabled ?bool
	prefer_lsp ?bool
}
