// SPDX-License-Identifier: GPL-3.0-or-later
module editoractions

// Typed GPUI Action::build adapters. Unit actions ignore their input Value.
pub fn build_select_next(input &string) !SelectNext {
	definition := definition_for_kind(.select_next)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_replace_newest := decoded.object['replace_newest'] or { return error('normalized field missing') }
	return SelectNext{
		replace_newest: read_bool(&raw_replace_newest)!
	}
}

pub fn build_select_previous(input &string) !SelectPrevious {
	definition := definition_for_kind(.select_previous)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_replace_newest := decoded.object['replace_newest'] or { return error('normalized field missing') }
	return SelectPrevious{
		replace_newest: read_bool(&raw_replace_newest)!
	}
}

pub fn build_move_to_beginning_of_line(input &string) !MoveToBeginningOfLine {
	definition := definition_for_kind(.move_to_beginning_of_line)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_stop_at_soft_wraps := decoded.object['stop_at_soft_wraps'] or { return error('normalized field missing') }
	raw_stop_at_indent := decoded.object['stop_at_indent'] or { return error('normalized field missing') }
	return MoveToBeginningOfLine{
		stop_at_soft_wraps: read_bool(&raw_stop_at_soft_wraps)!
		stop_at_indent: read_bool(&raw_stop_at_indent)!
	}
}

pub fn build_select_to_beginning_of_line(input &string) !SelectToBeginningOfLine {
	definition := definition_for_kind(.select_to_beginning_of_line)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_stop_at_soft_wraps := decoded.object['stop_at_soft_wraps'] or { return error('normalized field missing') }
	raw_stop_at_indent := decoded.object['stop_at_indent'] or { return error('normalized field missing') }
	return SelectToBeginningOfLine{
		stop_at_soft_wraps: read_bool(&raw_stop_at_soft_wraps)!
		stop_at_indent: read_bool(&raw_stop_at_indent)!
	}
}

pub fn build_delete_to_beginning_of_line(input &string) !DeleteToBeginningOfLine {
	definition := definition_for_kind(.delete_to_beginning_of_line)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_stop_at_indent := decoded.object['stop_at_indent'] or { return error('normalized field missing') }
	return DeleteToBeginningOfLine{
		stop_at_indent: read_bool(&raw_stop_at_indent)!
	}
}

pub fn build_move_page_up(input &string) !MovePageUp {
	definition := definition_for_kind(.move_page_up)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_center_cursor := decoded.object['center_cursor'] or { return error('normalized field missing') }
	return MovePageUp{
		center_cursor: read_bool(&raw_center_cursor)!
	}
}

pub fn build_move_page_down(input &string) !MovePageDown {
	definition := definition_for_kind(.move_page_down)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_center_cursor := decoded.object['center_cursor'] or { return error('normalized field missing') }
	return MovePageDown{
		center_cursor: read_bool(&raw_center_cursor)!
	}
}

pub fn build_move_to_end_of_line(input &string) !MoveToEndOfLine {
	definition := definition_for_kind(.move_to_end_of_line)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_stop_at_soft_wraps := decoded.object['stop_at_soft_wraps'] or { return error('normalized field missing') }
	return MoveToEndOfLine{
		stop_at_soft_wraps: read_bool(&raw_stop_at_soft_wraps)!
	}
}

pub fn build_select_to_end_of_line(input &string) !SelectToEndOfLine {
	definition := definition_for_kind(.select_to_end_of_line)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_stop_at_soft_wraps := decoded.object['stop_at_soft_wraps'] or { return error('normalized field missing') }
	return SelectToEndOfLine{
		stop_at_soft_wraps: read_bool(&raw_stop_at_soft_wraps)!
	}
}

pub fn build_toggle_code_actions(input &string) !ToggleCodeActions {
	definition := definition_for_kind(.toggle_code_actions)
	normalized := normalize_input(&definition, input)!
	_ = normalized
	return ToggleCodeActions{
	}
}

pub fn build_confirm_completion(input &string) !ConfirmCompletion {
	definition := definition_for_kind(.confirm_completion)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_item_ix := decoded.object['item_ix'] or { return error('normalized field missing') }
	return ConfirmCompletion{
		item_ix: read_optional_u64(&raw_item_ix)
	}
}

pub fn build_compose_completion(input &string) !ComposeCompletion {
	definition := definition_for_kind(.compose_completion)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_item_ix := decoded.object['item_ix'] or { return error('normalized field missing') }
	return ComposeCompletion{
		item_ix: read_optional_u64(&raw_item_ix)
	}
}

pub fn build_confirm_code_action(input &string) !ConfirmCodeAction {
	definition := definition_for_kind(.confirm_code_action)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_item_ix := decoded.object['item_ix'] or { return error('normalized field missing') }
	return ConfirmCodeAction{
		item_ix: read_optional_u64(&raw_item_ix)
	}
}

pub fn build_toggle_comments(input &string) !ToggleComments {
	definition := definition_for_kind(.toggle_comments)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_advance_downwards := decoded.object['advance_downwards'] or { return error('normalized field missing') }
	raw_ignore_indent := decoded.object['ignore_indent'] or { return error('normalized field missing') }
	raw_comment_empty_lines := decoded.object['comment_empty_lines'] or { return error('normalized field missing') }
	return ToggleComments{
		advance_downwards: read_bool(&raw_advance_downwards)!
		ignore_indent: read_bool(&raw_ignore_indent)!
		comment_empty_lines: read_bool(&raw_comment_empty_lines)!
	}
}

pub fn build_toggle_block_comments(input &string) !ToggleBlockComments {
	validate_json(input)!
	return ToggleBlockComments{}
}

pub fn build_move_up_by_lines(input &string) !MoveUpByLines {
	definition := definition_for_kind(.move_up_by_lines)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_lines := decoded.object['lines'] or { return error('normalized field missing') }
	return MoveUpByLines{
		lines: read_u32(&raw_lines)!
	}
}

pub fn build_move_down_by_lines(input &string) !MoveDownByLines {
	definition := definition_for_kind(.move_down_by_lines)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_lines := decoded.object['lines'] or { return error('normalized field missing') }
	return MoveDownByLines{
		lines: read_u32(&raw_lines)!
	}
}

pub fn build_select_up_by_lines(input &string) !SelectUpByLines {
	definition := definition_for_kind(.select_up_by_lines)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_lines := decoded.object['lines'] or { return error('normalized field missing') }
	return SelectUpByLines{
		lines: read_u32(&raw_lines)!
	}
}

pub fn build_select_down_by_lines(input &string) !SelectDownByLines {
	definition := definition_for_kind(.select_down_by_lines)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_lines := decoded.object['lines'] or { return error('normalized field missing') }
	return SelectDownByLines{
		lines: read_u32(&raw_lines)!
	}
}

pub fn build_expand_excerpts(input &string) !ExpandExcerpts {
	definition := definition_for_kind(.expand_excerpts)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_lines := decoded.object['lines'] or { return error('normalized field missing') }
	return ExpandExcerpts{
		lines: read_u32(&raw_lines)!
	}
}

pub fn build_expand_excerpts_up(input &string) !ExpandExcerptsUp {
	definition := definition_for_kind(.expand_excerpts_up)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_lines := decoded.object['lines'] or { return error('normalized field missing') }
	return ExpandExcerptsUp{
		lines: read_u32(&raw_lines)!
	}
}

pub fn build_expand_excerpts_down(input &string) !ExpandExcerptsDown {
	definition := definition_for_kind(.expand_excerpts_down)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_lines := decoded.object['lines'] or { return error('normalized field missing') }
	return ExpandExcerptsDown{
		lines: read_u32(&raw_lines)!
	}
}

pub fn build_handle_input(input &string) !HandleInput {
	definition := definition_for_kind(.handle_input)
	normalized := normalize_input(&definition, input)!
	value := parse_json_value(&normalized)!
	return HandleInput{
		value: read_string(&value)!
	}
}

pub fn build_delete_to_next_word_end(input &string) !DeleteToNextWordEnd {
	definition := definition_for_kind(.delete_to_next_word_end)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_ignore_newlines := decoded.object['ignore_newlines'] or { return error('normalized field missing') }
	raw_ignore_brackets := decoded.object['ignore_brackets'] or { return error('normalized field missing') }
	return DeleteToNextWordEnd{
		ignore_newlines: read_bool(&raw_ignore_newlines)!
		ignore_brackets: read_bool(&raw_ignore_brackets)!
	}
}

pub fn build_delete_to_previous_word_start(input &string) !DeleteToPreviousWordStart {
	definition := definition_for_kind(.delete_to_previous_word_start)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_ignore_newlines := decoded.object['ignore_newlines'] or { return error('normalized field missing') }
	raw_ignore_brackets := decoded.object['ignore_brackets'] or { return error('normalized field missing') }
	return DeleteToPreviousWordStart{
		ignore_newlines: read_bool(&raw_ignore_newlines)!
		ignore_brackets: read_bool(&raw_ignore_brackets)!
	}
}

pub fn build_delete_to_next_subword_end(input &string) !DeleteToNextSubwordEnd {
	definition := definition_for_kind(.delete_to_next_subword_end)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_ignore_newlines := decoded.object['ignore_newlines'] or { return error('normalized field missing') }
	raw_ignore_brackets := decoded.object['ignore_brackets'] or { return error('normalized field missing') }
	return DeleteToNextSubwordEnd{
		ignore_newlines: read_bool(&raw_ignore_newlines)!
		ignore_brackets: read_bool(&raw_ignore_brackets)!
	}
}

pub fn build_delete_to_previous_subword_start(input &string) !DeleteToPreviousSubwordStart {
	definition := definition_for_kind(.delete_to_previous_subword_start)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_ignore_newlines := decoded.object['ignore_newlines'] or { return error('normalized field missing') }
	raw_ignore_brackets := decoded.object['ignore_brackets'] or { return error('normalized field missing') }
	return DeleteToPreviousSubwordStart{
		ignore_newlines: read_bool(&raw_ignore_newlines)!
		ignore_brackets: read_bool(&raw_ignore_brackets)!
	}
}

pub fn build_cut_to_end_of_line(input &string) !CutToEndOfLine {
	definition := definition_for_kind(.cut_to_end_of_line)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_stop_at_newlines := decoded.object['stop_at_newlines'] or { return error('normalized field missing') }
	return CutToEndOfLine{
		stop_at_newlines: read_bool(&raw_stop_at_newlines)!
	}
}

pub fn build_fold_at_level(input &string) !FoldAtLevel {
	definition := definition_for_kind(.fold_at_level)
	normalized := normalize_input(&definition, input)!
	value := parse_json_value(&normalized)!
	return FoldAtLevel{
		value: read_u32(&value)!
	}
}

pub fn build_spawn_nearest_task(input &string) !SpawnNearestTask {
	definition := definition_for_kind(.spawn_nearest_task)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_reveal := decoded.object['reveal'] or { return error('normalized field missing') }
	return SpawnNearestTask{
		reveal: read_reveal(&raw_reveal)!
	}
}

pub fn build_diff_clipboard_with_selection_data(input &string) !DiffClipboardWithSelectionData { return error('DiffClipboardWithSelectionData cannot be built from JSON') }

pub fn build_split_selection_into_lines(input &string) !SplitSelectionIntoLines {
	definition := definition_for_kind(.split_selection_into_lines)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_keep_selections := decoded.object['keep_selections'] or { return error('normalized field missing') }
	return SplitSelectionIntoLines{
		keep_selections: read_bool(&raw_keep_selections)!
	}
}

pub fn build_go_to_diagnostic(input &string) !GoToDiagnostic {
	definition := definition_for_kind(.go_to_diagnostic)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_severity := decoded.object['severity'] or { return error('normalized field missing') }
	return GoToDiagnostic{
		severity: read_severity(&raw_severity)!
	}
}

pub fn build_go_to_previous_diagnostic(input &string) !GoToPreviousDiagnostic {
	definition := definition_for_kind(.go_to_previous_diagnostic)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_severity := decoded.object['severity'] or { return error('normalized field missing') }
	return GoToPreviousDiagnostic{
		severity: read_severity(&raw_severity)!
	}
}

pub fn build_add_selection_above(input &string) !AddSelectionAbove {
	definition := definition_for_kind(.add_selection_above)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_skip_soft_wrap := decoded.object['skip_soft_wrap'] or { return error('normalized field missing') }
	return AddSelectionAbove{
		skip_soft_wrap: read_bool(&raw_skip_soft_wrap)!
	}
}

pub fn build_add_selection_below(input &string) !AddSelectionBelow {
	definition := definition_for_kind(.add_selection_below)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_skip_soft_wrap := decoded.object['skip_soft_wrap'] or { return error('normalized field missing') }
	return AddSelectionBelow{
		skip_soft_wrap: read_bool(&raw_skip_soft_wrap)!
	}
}

pub fn build_insert_snippet(input &string) !InsertSnippet {
	definition := definition_for_kind(.insert_snippet)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_language := decoded.object['language'] or { return error('normalized field missing') }
	raw_name := decoded.object['name'] or { return error('normalized field missing') }
	raw_snippet := decoded.object['snippet'] or { return error('normalized field missing') }
	return InsertSnippet{
		language: read_optional_string(&raw_language)
		name: read_optional_string(&raw_name)
		snippet: read_optional_string(&raw_snippet)
	}
}

pub fn build_go_to_definition(input &string) !GoToDefinition {
	definition := definition_for_kind(.go_to_definition)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_open_results_in := decoded.object['open_results_in'] or { return error('normalized field missing') }
	return GoToDefinition{
		open_results_in: read_optional_results(&raw_open_results_in)
	}
}

pub fn build_go_to_declaration(input &string) !GoToDeclaration {
	definition := definition_for_kind(.go_to_declaration)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_open_results_in := decoded.object['open_results_in'] or { return error('normalized field missing') }
	return GoToDeclaration{
		open_results_in: read_optional_results(&raw_open_results_in)
	}
}

pub fn build_go_to_implementation(input &string) !GoToImplementation {
	definition := definition_for_kind(.go_to_implementation)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_open_results_in := decoded.object['open_results_in'] or { return error('normalized field missing') }
	return GoToImplementation{
		open_results_in: read_optional_results(&raw_open_results_in)
	}
}

pub fn build_go_to_type_definition(input &string) !GoToTypeDefinition {
	definition := definition_for_kind(.go_to_type_definition)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_open_results_in := decoded.object['open_results_in'] or { return error('normalized field missing') }
	return GoToTypeDefinition{
		open_results_in: read_optional_results(&raw_open_results_in)
	}
}

pub fn build_find_all_references(input &string) !FindAllReferences {
	definition := definition_for_kind(.find_all_references)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_always_open_multibuffer := decoded.object['always_open_multibuffer'] or { return error('normalized field missing') }
	raw_open_results_in := decoded.object['open_results_in'] or { return error('normalized field missing') }
	return FindAllReferences{
		always_open_multibuffer: read_bool(&raw_always_open_multibuffer)!
		open_results_in: read_optional_results(&raw_open_results_in)
	}
}

pub fn build_edit_review_comment(input &string) !EditReviewComment {
	definition := definition_for_kind(.edit_review_comment)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_id := decoded.object['id'] or { return error('normalized field missing') }
	return EditReviewComment{
		id: read_u64(&raw_id)!
	}
}

pub fn build_delete_review_comment(input &string) !DeleteReviewComment {
	definition := definition_for_kind(.delete_review_comment)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_id := decoded.object['id'] or { return error('normalized field missing') }
	return DeleteReviewComment{
		id: read_u64(&raw_id)!
	}
}

pub fn build_confirm_edit_review_comment(input &string) !ConfirmEditReviewComment {
	definition := definition_for_kind(.confirm_edit_review_comment)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_id := decoded.object['id'] or { return error('normalized field missing') }
	return ConfirmEditReviewComment{
		id: read_u64(&raw_id)!
	}
}

pub fn build_cancel_edit_review_comment(input &string) !CancelEditReviewComment {
	definition := definition_for_kind(.cancel_edit_review_comment)
	normalized := normalize_input(&definition, input)!
	decoded := parse_json_value(&normalized)!
	raw_id := decoded.object['id'] or { return error('normalized field missing') }
	return CancelEditReviewComment{
		id: read_u64(&raw_id)!
	}
}

pub fn build_run_to_cursor(input &string) !RunToCursor {
	validate_json(input)!
	return RunToCursor{}
}

pub fn build_evaluate_selected_text(input &string) !EvaluateSelectedText {
	validate_json(input)!
	return EvaluateSelectedText{}
}

pub fn build_toggle_go_to_line(input &string) !ToggleGoToLine {
	validate_json(input)!
	return ToggleGoToLine{}
}

pub fn build_toggle_block_quote(input &string) !ToggleBlockQuote {
	validate_json(input)!
	return ToggleBlockQuote{}
}

pub fn build_accept_edit_prediction(input &string) !AcceptEditPrediction {
	validate_json(input)!
	return AcceptEditPrediction{}
}

pub fn build_accept_inlay_hint(input &string) !AcceptInlayHint {
	validate_json(input)!
	return AcceptInlayHint{}
}

pub fn build_accept_next_word_edit_prediction(input &string) !AcceptNextWordEditPrediction {
	validate_json(input)!
	return AcceptNextWordEditPrediction{}
}

pub fn build_accept_next_line_edit_prediction(input &string) !AcceptNextLineEditPrediction {
	validate_json(input)!
	return AcceptNextLineEditPrediction{}
}

pub fn build_apply_all_diff_hunks(input &string) !ApplyAllDiffHunks {
	validate_json(input)!
	return ApplyAllDiffHunks{}
}

pub fn build_apply_diff_hunk(input &string) !ApplyDiffHunk {
	validate_json(input)!
	return ApplyDiffHunk{}
}

pub fn build_backspace(input &string) !Backspace {
	validate_json(input)!
	return Backspace{}
}

pub fn build_blame_hover(input &string) !BlameHover {
	validate_json(input)!
	return BlameHover{}
}

pub fn build_cancel(input &string) !Cancel {
	validate_json(input)!
	return Cancel{}
}

pub fn build_cancel_flycheck(input &string) !CancelFlycheck {
	validate_json(input)!
	return CancelFlycheck{}
}

pub fn build_cancel_language_server_work(input &string) !CancelLanguageServerWork {
	validate_json(input)!
	return CancelLanguageServerWork{}
}

pub fn build_clear_flycheck(input &string) !ClearFlycheck {
	validate_json(input)!
	return ClearFlycheck{}
}

pub fn build_confirm_rename(input &string) !ConfirmRename {
	validate_json(input)!
	return ConfirmRename{}
}

pub fn build_confirm_completion_insert(input &string) !ConfirmCompletionInsert {
	validate_json(input)!
	return ConfirmCompletionInsert{}
}

pub fn build_confirm_completion_replace(input &string) !ConfirmCompletionReplace {
	validate_json(input)!
	return ConfirmCompletionReplace{}
}

pub fn build_context_menu_first(input &string) !ContextMenuFirst {
	validate_json(input)!
	return ContextMenuFirst{}
}

pub fn build_context_menu_last(input &string) !ContextMenuLast {
	validate_json(input)!
	return ContextMenuLast{}
}

pub fn build_context_menu_next(input &string) !ContextMenuNext {
	validate_json(input)!
	return ContextMenuNext{}
}

pub fn build_context_menu_previous(input &string) !ContextMenuPrevious {
	validate_json(input)!
	return ContextMenuPrevious{}
}

pub fn build_convert_indentation_to_spaces(input &string) !ConvertIndentationToSpaces {
	validate_json(input)!
	return ConvertIndentationToSpaces{}
}

pub fn build_convert_indentation_to_tabs(input &string) !ConvertIndentationToTabs {
	validate_json(input)!
	return ConvertIndentationToTabs{}
}

pub fn build_convert_to_kebab_case(input &string) !ConvertToKebabCase {
	validate_json(input)!
	return ConvertToKebabCase{}
}

pub fn build_convert_to_lower_camel_case(input &string) !ConvertToLowerCamelCase {
	validate_json(input)!
	return ConvertToLowerCamelCase{}
}

pub fn build_convert_to_lower_case(input &string) !ConvertToLowerCase {
	validate_json(input)!
	return ConvertToLowerCase{}
}

pub fn build_convert_to_opposite_case(input &string) !ConvertToOppositeCase {
	validate_json(input)!
	return ConvertToOppositeCase{}
}

pub fn build_convert_to_sentence_case(input &string) !ConvertToSentenceCase {
	validate_json(input)!
	return ConvertToSentenceCase{}
}

pub fn build_convert_to_snake_case(input &string) !ConvertToSnakeCase {
	validate_json(input)!
	return ConvertToSnakeCase{}
}

pub fn build_convert_to_title_case(input &string) !ConvertToTitleCase {
	validate_json(input)!
	return ConvertToTitleCase{}
}

pub fn build_convert_to_upper_camel_case(input &string) !ConvertToUpperCamelCase {
	validate_json(input)!
	return ConvertToUpperCamelCase{}
}

pub fn build_convert_to_upper_case(input &string) !ConvertToUpperCase {
	validate_json(input)!
	return ConvertToUpperCase{}
}

pub fn build_convert_to_rot13(input &string) !ConvertToRot13 {
	validate_json(input)!
	return ConvertToRot13{}
}

pub fn build_convert_to_rot47(input &string) !ConvertToRot47 {
	validate_json(input)!
	return ConvertToRot47{}
}

pub fn build_convert_to_base64(input &string) !ConvertToBase64 {
	validate_json(input)!
	return ConvertToBase64{}
}

pub fn build_convert_from_base64(input &string) !ConvertFromBase64 {
	validate_json(input)!
	return ConvertFromBase64{}
}

pub fn build_copy(input &string) !Copy {
	validate_json(input)!
	return Copy{}
}

pub fn build_copy_and_trim(input &string) !CopyAndTrim {
	validate_json(input)!
	return CopyAndTrim{}
}

pub fn build_copy_file_location(input &string) !CopyFileLocation {
	validate_json(input)!
	return CopyFileLocation{}
}

pub fn build_copy_highlight_json(input &string) !CopyHighlightJson {
	validate_json(input)!
	return CopyHighlightJson{}
}

pub fn build_copy_file_name(input &string) !CopyFileName {
	validate_json(input)!
	return CopyFileName{}
}

pub fn build_copy_file_name_without_extension(input &string) !CopyFileNameWithoutExtension {
	validate_json(input)!
	return CopyFileNameWithoutExtension{}
}

pub fn build_copy_permalink_to_line(input &string) !CopyPermalinkToLine {
	validate_json(input)!
	return CopyPermalinkToLine{}
}

pub fn build_cut(input &string) !Cut {
	validate_json(input)!
	return Cut{}
}

pub fn build_delete(input &string) !Delete {
	validate_json(input)!
	return Delete{}
}

pub fn build_delete_line(input &string) !DeleteLine {
	validate_json(input)!
	return DeleteLine{}
}

pub fn build_delete_to_end_of_line(input &string) !DeleteToEndOfLine {
	validate_json(input)!
	return DeleteToEndOfLine{}
}

pub fn build_diff_clipboard_with_selection(input &string) !DiffClipboardWithSelection {
	validate_json(input)!
	return DiffClipboardWithSelection{}
}

pub fn build_display_cursor_names(input &string) !DisplayCursorNames {
	validate_json(input)!
	return DisplayCursorNames{}
}

pub fn build_duplicate_line_down(input &string) !DuplicateLineDown {
	validate_json(input)!
	return DuplicateLineDown{}
}

pub fn build_duplicate_line_up(input &string) !DuplicateLineUp {
	validate_json(input)!
	return DuplicateLineUp{}
}

pub fn build_duplicate_selection(input &string) !DuplicateSelection {
	validate_json(input)!
	return DuplicateSelection{}
}

pub fn build_expand_all_diff_hunks(input &string) !ExpandAllDiffHunks {
	validate_json(input)!
	return ExpandAllDiffHunks{}
}

pub fn build_collapse_all_diff_hunks(input &string) !CollapseAllDiffHunks {
	validate_json(input)!
	return CollapseAllDiffHunks{}
}

pub fn build_toggle_all_diff_hunks(input &string) !ToggleAllDiffHunks {
	validate_json(input)!
	return ToggleAllDiffHunks{}
}

pub fn build_expand_macro_recursively(input &string) !ExpandMacroRecursively {
	validate_json(input)!
	return ExpandMacroRecursively{}
}

pub fn build_find_next_match(input &string) !FindNextMatch {
	validate_json(input)!
	return FindNextMatch{}
}

pub fn build_find_previous_match(input &string) !FindPreviousMatch {
	validate_json(input)!
	return FindPreviousMatch{}
}

pub fn build_fold(input &string) !Fold {
	validate_json(input)!
	return Fold{}
}

pub fn build_fold_all(input &string) !FoldAll {
	validate_json(input)!
	return FoldAll{}
}

pub fn build_fold_at_level1(input &string) !FoldAtLevel1 {
	validate_json(input)!
	return FoldAtLevel1{}
}

pub fn build_fold_at_level2(input &string) !FoldAtLevel2 {
	validate_json(input)!
	return FoldAtLevel2{}
}

pub fn build_fold_at_level3(input &string) !FoldAtLevel3 {
	validate_json(input)!
	return FoldAtLevel3{}
}

pub fn build_fold_at_level4(input &string) !FoldAtLevel4 {
	validate_json(input)!
	return FoldAtLevel4{}
}

pub fn build_fold_at_level5(input &string) !FoldAtLevel5 {
	validate_json(input)!
	return FoldAtLevel5{}
}

pub fn build_fold_at_level6(input &string) !FoldAtLevel6 {
	validate_json(input)!
	return FoldAtLevel6{}
}

pub fn build_fold_at_level7(input &string) !FoldAtLevel7 {
	validate_json(input)!
	return FoldAtLevel7{}
}

pub fn build_fold_at_level8(input &string) !FoldAtLevel8 {
	validate_json(input)!
	return FoldAtLevel8{}
}

pub fn build_fold_at_level9(input &string) !FoldAtLevel9 {
	validate_json(input)!
	return FoldAtLevel9{}
}

pub fn build_fold_at_current_indentation_level(input &string) !FoldAtCurrentIndentationLevel {
	validate_json(input)!
	return FoldAtCurrentIndentationLevel{}
}

pub fn build_fold_function_bodies(input &string) !FoldFunctionBodies {
	validate_json(input)!
	return FoldFunctionBodies{}
}

pub fn build_fold_recursive(input &string) !FoldRecursive {
	validate_json(input)!
	return FoldRecursive{}
}

pub fn build_fold_selected_ranges(input &string) !FoldSelectedRanges {
	validate_json(input)!
	return FoldSelectedRanges{}
}

pub fn build_toggle_focus(input &string) !ToggleFocus {
	validate_json(input)!
	return ToggleFocus{}
}

pub fn build_toggle_fold(input &string) !ToggleFold {
	validate_json(input)!
	return ToggleFold{}
}

pub fn build_toggle_fold_recursive(input &string) !ToggleFoldRecursive {
	validate_json(input)!
	return ToggleFoldRecursive{}
}

pub fn build_toggle_fold_all(input &string) !ToggleFoldAll {
	validate_json(input)!
	return ToggleFoldAll{}
}

pub fn build_format(input &string) !Format {
	validate_json(input)!
	return Format{}
}

pub fn build_format_selections(input &string) !FormatSelections {
	validate_json(input)!
	return FormatSelections{}
}

pub fn build_go_to_declaration_split(input &string) !GoToDeclarationSplit {
	validate_json(input)!
	return GoToDeclarationSplit{}
}

pub fn build_go_to_definition_split(input &string) !GoToDefinitionSplit {
	validate_json(input)!
	return GoToDefinitionSplit{}
}

pub fn build_go_to_hunk(input &string) !GoToHunk {
	validate_json(input)!
	return GoToHunk{}
}

pub fn build_go_to_previous_hunk(input &string) !GoToPreviousHunk {
	validate_json(input)!
	return GoToPreviousHunk{}
}

pub fn build_go_to_implementation_split(input &string) !GoToImplementationSplit {
	validate_json(input)!
	return GoToImplementationSplit{}
}

pub fn build_go_to_next_bookmark(input &string) !GoToNextBookmark {
	validate_json(input)!
	return GoToNextBookmark{}
}

pub fn build_go_to_next_change(input &string) !GoToNextChange {
	validate_json(input)!
	return GoToNextChange{}
}

pub fn build_go_to_parent_module(input &string) !GoToParentModule {
	validate_json(input)!
	return GoToParentModule{}
}

pub fn build_go_to_previous_bookmark(input &string) !GoToPreviousBookmark {
	validate_json(input)!
	return GoToPreviousBookmark{}
}

pub fn build_go_to_previous_change(input &string) !GoToPreviousChange {
	validate_json(input)!
	return GoToPreviousChange{}
}

pub fn build_go_to_next_symbol(input &string) !GoToNextSymbol {
	validate_json(input)!
	return GoToNextSymbol{}
}

pub fn build_go_to_previous_symbol(input &string) !GoToPreviousSymbol {
	validate_json(input)!
	return GoToPreviousSymbol{}
}

pub fn build_go_to_next_reference(input &string) !GoToNextReference {
	validate_json(input)!
	return GoToNextReference{}
}

pub fn build_go_to_previous_reference(input &string) !GoToPreviousReference {
	validate_json(input)!
	return GoToPreviousReference{}
}

pub fn build_go_to_type_definition_split(input &string) !GoToTypeDefinitionSplit {
	validate_json(input)!
	return GoToTypeDefinitionSplit{}
}

pub fn build_go_to_next_document_highlight(input &string) !GoToNextDocumentHighlight {
	validate_json(input)!
	return GoToNextDocumentHighlight{}
}

pub fn build_go_to_previous_document_highlight(input &string) !GoToPreviousDocumentHighlight {
	validate_json(input)!
	return GoToPreviousDocumentHighlight{}
}

pub fn build_half_page_down(input &string) !HalfPageDown {
	validate_json(input)!
	return HalfPageDown{}
}

pub fn build_half_page_up(input &string) !HalfPageUp {
	validate_json(input)!
	return HalfPageUp{}
}

pub fn build_hover(input &string) !Hover {
	validate_json(input)!
	return Hover{}
}

pub fn build_debugger_hover_expand_selected(input &string) !DebuggerHoverExpandSelected {
	validate_json(input)!
	return DebuggerHoverExpandSelected{}
}

pub fn build_debugger_hover_collapse_selected(input &string) !DebuggerHoverCollapseSelected {
	validate_json(input)!
	return DebuggerHoverCollapseSelected{}
}

pub fn build_debugger_hover_select_next(input &string) !DebuggerHoverSelectNext {
	validate_json(input)!
	return DebuggerHoverSelectNext{}
}

pub fn build_debugger_hover_select_previous(input &string) !DebuggerHoverSelectPrevious {
	validate_json(input)!
	return DebuggerHoverSelectPrevious{}
}

pub fn build_indent(input &string) !Indent {
	validate_json(input)!
	return Indent{}
}

pub fn build_insert_uuid_v4(input &string) !InsertUuidV4 {
	validate_json(input)!
	return InsertUuidV4{}
}

pub fn build_insert_uuid_v7(input &string) !InsertUuidV7 {
	validate_json(input)!
	return InsertUuidV7{}
}

pub fn build_join_lines(input &string) !JoinLines {
	validate_json(input)!
	return JoinLines{}
}

pub fn build_kill_ring_cut(input &string) !KillRingCut {
	validate_json(input)!
	return KillRingCut{}
}

pub fn build_kill_ring_yank(input &string) !KillRingYank {
	validate_json(input)!
	return KillRingYank{}
}

pub fn build_line_down(input &string) !LineDown {
	validate_json(input)!
	return LineDown{}
}

pub fn build_line_up(input &string) !LineUp {
	validate_json(input)!
	return LineUp{}
}

pub fn build_move_left(input &string) !MoveLeft {
	validate_json(input)!
	return MoveLeft{}
}

pub fn build_move_line_down(input &string) !MoveLineDown {
	validate_json(input)!
	return MoveLineDown{}
}

pub fn build_move_line_up(input &string) !MoveLineUp {
	validate_json(input)!
	return MoveLineUp{}
}

pub fn build_move_right(input &string) !MoveRight {
	validate_json(input)!
	return MoveRight{}
}

pub fn build_move_to_beginning(input &string) !MoveToBeginning {
	validate_json(input)!
	return MoveToBeginning{}
}

pub fn build_move_to_enclosing_bracket(input &string) !MoveToEnclosingBracket {
	validate_json(input)!
	return MoveToEnclosingBracket{}
}

pub fn build_select_inside_delimiters(input &string) !SelectInsideDelimiters {
	validate_json(input)!
	return SelectInsideDelimiters{}
}

pub fn build_select_around_delimiters(input &string) !SelectAroundDelimiters {
	validate_json(input)!
	return SelectAroundDelimiters{}
}

pub fn build_move_to_end(input &string) !MoveToEnd {
	validate_json(input)!
	return MoveToEnd{}
}

pub fn build_move_to_end_of_paragraph(input &string) !MoveToEndOfParagraph {
	validate_json(input)!
	return MoveToEndOfParagraph{}
}

pub fn build_move_to_next_comment_paragraph(input &string) !MoveToNextCommentParagraph {
	validate_json(input)!
	return MoveToNextCommentParagraph{}
}

pub fn build_move_to_next_subword_end(input &string) !MoveToNextSubwordEnd {
	validate_json(input)!
	return MoveToNextSubwordEnd{}
}

pub fn build_move_to_next_word_end(input &string) !MoveToNextWordEnd {
	validate_json(input)!
	return MoveToNextWordEnd{}
}

pub fn build_move_to_previous_comment_paragraph(input &string) !MoveToPreviousCommentParagraph {
	validate_json(input)!
	return MoveToPreviousCommentParagraph{}
}

pub fn build_move_to_previous_subword_start(input &string) !MoveToPreviousSubwordStart {
	validate_json(input)!
	return MoveToPreviousSubwordStart{}
}

pub fn build_move_to_previous_word_start(input &string) !MoveToPreviousWordStart {
	validate_json(input)!
	return MoveToPreviousWordStart{}
}

pub fn build_move_to_start_of_paragraph(input &string) !MoveToStartOfParagraph {
	validate_json(input)!
	return MoveToStartOfParagraph{}
}

pub fn build_move_to_start_of_excerpt(input &string) !MoveToStartOfExcerpt {
	validate_json(input)!
	return MoveToStartOfExcerpt{}
}

pub fn build_move_to_start_of_next_excerpt(input &string) !MoveToStartOfNextExcerpt {
	validate_json(input)!
	return MoveToStartOfNextExcerpt{}
}

pub fn build_move_to_end_of_excerpt(input &string) !MoveToEndOfExcerpt {
	validate_json(input)!
	return MoveToEndOfExcerpt{}
}

pub fn build_move_to_end_of_previous_excerpt(input &string) !MoveToEndOfPreviousExcerpt {
	validate_json(input)!
	return MoveToEndOfPreviousExcerpt{}
}

pub fn build_move_to_start_of_larger_syntax_node(input &string) !MoveToStartOfLargerSyntaxNode {
	validate_json(input)!
	return MoveToStartOfLargerSyntaxNode{}
}

pub fn build_move_to_end_of_larger_syntax_node(input &string) !MoveToEndOfLargerSyntaxNode {
	validate_json(input)!
	return MoveToEndOfLargerSyntaxNode{}
}

pub fn build_newline(input &string) !Newline {
	validate_json(input)!
	return Newline{}
}

pub fn build_newline_above(input &string) !NewlineAbove {
	validate_json(input)!
	return NewlineAbove{}
}

pub fn build_newline_below(input &string) !NewlineBelow {
	validate_json(input)!
	return NewlineBelow{}
}

pub fn build_next_edit_prediction(input &string) !NextEditPrediction {
	validate_json(input)!
	return NextEditPrediction{}
}

pub fn build_next_screen(input &string) !NextScreen {
	validate_json(input)!
	return NextScreen{}
}

pub fn build_next_snippet_tabstop(input &string) !NextSnippetTabstop {
	validate_json(input)!
	return NextSnippetTabstop{}
}

pub fn build_view_bookmarks(input &string) !ViewBookmarks {
	validate_json(input)!
	return ViewBookmarks{}
}

pub fn build_open_context_menu(input &string) !OpenContextMenu {
	validate_json(input)!
	return OpenContextMenu{}
}

pub fn build_open_excerpts(input &string) !OpenExcerpts {
	validate_json(input)!
	return OpenExcerpts{}
}

pub fn build_open_excerpts_split(input &string) !OpenExcerptsSplit {
	validate_json(input)!
	return OpenExcerptsSplit{}
}

pub fn build_open_proposed_changes_editor(input &string) !OpenProposedChangesEditor {
	validate_json(input)!
	return OpenProposedChangesEditor{}
}

pub fn build_open_docs(input &string) !OpenDocs {
	validate_json(input)!
	return OpenDocs{}
}

pub fn build_open_permalink_to_line(input &string) !OpenPermalinkToLine {
	validate_json(input)!
	return OpenPermalinkToLine{}
}

pub fn build_open_selected_filename(input &string) !OpenSelectedFilename {
	validate_json(input)!
	return OpenSelectedFilename{}
}

pub fn build_open_selections_in_multibuffer(input &string) !OpenSelectionsInMultibuffer {
	validate_json(input)!
	return OpenSelectionsInMultibuffer{}
}

pub fn build_open_url(input &string) !OpenUrl {
	validate_json(input)!
	return OpenUrl{}
}

pub fn build_organize_imports(input &string) !OrganizeImports {
	validate_json(input)!
	return OrganizeImports{}
}

pub fn build_outdent(input &string) !Outdent {
	validate_json(input)!
	return Outdent{}
}

pub fn build_auto_indent(input &string) !AutoIndent {
	validate_json(input)!
	return AutoIndent{}
}

pub fn build_page_down(input &string) !PageDown {
	validate_json(input)!
	return PageDown{}
}

pub fn build_page_up(input &string) !PageUp {
	validate_json(input)!
	return PageUp{}
}

pub fn build_paste(input &string) !Paste {
	validate_json(input)!
	return Paste{}
}

pub fn build_previous_edit_prediction(input &string) !PreviousEditPrediction {
	validate_json(input)!
	return PreviousEditPrediction{}
}

pub fn build_previous_snippet_tabstop(input &string) !PreviousSnippetTabstop {
	validate_json(input)!
	return PreviousSnippetTabstop{}
}

pub fn build_redo(input &string) !Redo {
	validate_json(input)!
	return Redo{}
}

pub fn build_redo_selection(input &string) !RedoSelection {
	validate_json(input)!
	return RedoSelection{}
}

pub fn build_rename(input &string) !Rename {
	validate_json(input)!
	return Rename{}
}

pub fn build_restart_language_server(input &string) !RestartLanguageServer {
	validate_json(input)!
	return RestartLanguageServer{}
}

pub fn build_reverse_lines(input &string) !ReverseLines {
	validate_json(input)!
	return ReverseLines{}
}

pub fn build_reload_file(input &string) !ReloadFile {
	validate_json(input)!
	return ReloadFile{}
}

pub fn build_rewrap(input &string) !Rewrap {
	validate_json(input)!
	return Rewrap{}
}

pub fn build_rotate_selections_backward(input &string) !RotateSelectionsBackward {
	validate_json(input)!
	return RotateSelectionsBackward{}
}

pub fn build_rotate_selections_forward(input &string) !RotateSelectionsForward {
	validate_json(input)!
	return RotateSelectionsForward{}
}

pub fn build_run_flycheck(input &string) !RunFlycheck {
	validate_json(input)!
	return RunFlycheck{}
}

pub fn build_scroll_cursor_bottom(input &string) !ScrollCursorBottom {
	validate_json(input)!
	return ScrollCursorBottom{}
}

pub fn build_scroll_cursor_center(input &string) !ScrollCursorCenter {
	validate_json(input)!
	return ScrollCursorCenter{}
}

pub fn build_scroll_cursor_center_top_bottom(input &string) !ScrollCursorCenterTopBottom {
	validate_json(input)!
	return ScrollCursorCenterTopBottom{}
}

pub fn build_scroll_cursor_top(input &string) !ScrollCursorTop {
	validate_json(input)!
	return ScrollCursorTop{}
}

pub fn build_select_all(input &string) !SelectAll {
	validate_json(input)!
	return SelectAll{}
}

pub fn build_select_all_matches(input &string) !SelectAllMatches {
	validate_json(input)!
	return SelectAllMatches{}
}

pub fn build_select_to_start_of_excerpt(input &string) !SelectToStartOfExcerpt {
	validate_json(input)!
	return SelectToStartOfExcerpt{}
}

pub fn build_select_to_start_of_next_excerpt(input &string) !SelectToStartOfNextExcerpt {
	validate_json(input)!
	return SelectToStartOfNextExcerpt{}
}

pub fn build_select_to_end_of_excerpt(input &string) !SelectToEndOfExcerpt {
	validate_json(input)!
	return SelectToEndOfExcerpt{}
}

pub fn build_select_to_end_of_previous_excerpt(input &string) !SelectToEndOfPreviousExcerpt {
	validate_json(input)!
	return SelectToEndOfPreviousExcerpt{}
}

pub fn build_select_down(input &string) !SelectDown {
	validate_json(input)!
	return SelectDown{}
}

pub fn build_select_enclosing_symbol(input &string) !SelectEnclosingSymbol {
	validate_json(input)!
	return SelectEnclosingSymbol{}
}

pub fn build_select_to_start_of_larger_syntax_node(input &string) !SelectToStartOfLargerSyntaxNode {
	validate_json(input)!
	return SelectToStartOfLargerSyntaxNode{}
}

pub fn build_select_to_end_of_larger_syntax_node(input &string) !SelectToEndOfLargerSyntaxNode {
	validate_json(input)!
	return SelectToEndOfLargerSyntaxNode{}
}

pub fn build_select_larger_syntax_node(input &string) !SelectLargerSyntaxNode {
	validate_json(input)!
	return SelectLargerSyntaxNode{}
}

pub fn build_select_next_syntax_node(input &string) !SelectNextSyntaxNode {
	validate_json(input)!
	return SelectNextSyntaxNode{}
}

pub fn build_select_previous_syntax_node(input &string) !SelectPreviousSyntaxNode {
	validate_json(input)!
	return SelectPreviousSyntaxNode{}
}

pub fn build_select_left(input &string) !SelectLeft {
	validate_json(input)!
	return SelectLeft{}
}

pub fn build_select_line(input &string) !SelectLine {
	validate_json(input)!
	return SelectLine{}
}

pub fn build_select_page_down(input &string) !SelectPageDown {
	validate_json(input)!
	return SelectPageDown{}
}

pub fn build_select_page_up(input &string) !SelectPageUp {
	validate_json(input)!
	return SelectPageUp{}
}

pub fn build_select_right(input &string) !SelectRight {
	validate_json(input)!
	return SelectRight{}
}

pub fn build_select_smaller_syntax_node(input &string) !SelectSmallerSyntaxNode {
	validate_json(input)!
	return SelectSmallerSyntaxNode{}
}

pub fn build_select_to_beginning(input &string) !SelectToBeginning {
	validate_json(input)!
	return SelectToBeginning{}
}

pub fn build_select_to_end(input &string) !SelectToEnd {
	validate_json(input)!
	return SelectToEnd{}
}

pub fn build_select_to_end_of_paragraph(input &string) !SelectToEndOfParagraph {
	validate_json(input)!
	return SelectToEndOfParagraph{}
}

pub fn build_select_to_next_subword_end(input &string) !SelectToNextSubwordEnd {
	validate_json(input)!
	return SelectToNextSubwordEnd{}
}

pub fn build_select_to_next_word_end(input &string) !SelectToNextWordEnd {
	validate_json(input)!
	return SelectToNextWordEnd{}
}

pub fn build_select_to_previous_subword_start(input &string) !SelectToPreviousSubwordStart {
	validate_json(input)!
	return SelectToPreviousSubwordStart{}
}

pub fn build_select_to_previous_word_start(input &string) !SelectToPreviousWordStart {
	validate_json(input)!
	return SelectToPreviousWordStart{}
}

pub fn build_select_to_start_of_paragraph(input &string) !SelectToStartOfParagraph {
	validate_json(input)!
	return SelectToStartOfParagraph{}
}

pub fn build_select_up(input &string) !SelectUp {
	validate_json(input)!
	return SelectUp{}
}

pub fn build_show_completions(input &string) !ShowCompletions {
	validate_json(input)!
	return ShowCompletions{}
}

pub fn build_show_character_palette(input &string) !ShowCharacterPalette {
	validate_json(input)!
	return ShowCharacterPalette{}
}

pub fn build_show_edit_prediction(input &string) !ShowEditPrediction {
	validate_json(input)!
	return ShowEditPrediction{}
}

pub fn build_show_signature_help(input &string) !ShowSignatureHelp {
	validate_json(input)!
	return ShowSignatureHelp{}
}

pub fn build_show_word_completions(input &string) !ShowWordCompletions {
	validate_json(input)!
	return ShowWordCompletions{}
}

pub fn build_shuffle_lines(input &string) !ShuffleLines {
	validate_json(input)!
	return ShuffleLines{}
}

pub fn build_signature_help_next(input &string) !SignatureHelpNext {
	validate_json(input)!
	return SignatureHelpNext{}
}

pub fn build_signature_help_previous(input &string) !SignatureHelpPrevious {
	validate_json(input)!
	return SignatureHelpPrevious{}
}

pub fn build_sort_lines_by_length(input &string) !SortLinesByLength {
	validate_json(input)!
	return SortLinesByLength{}
}

pub fn build_sort_lines_case_insensitive(input &string) !SortLinesCaseInsensitive {
	validate_json(input)!
	return SortLinesCaseInsensitive{}
}

pub fn build_sort_lines_case_sensitive(input &string) !SortLinesCaseSensitive {
	validate_json(input)!
	return SortLinesCaseSensitive{}
}

pub fn build_stop_language_server(input &string) !StopLanguageServer {
	validate_json(input)!
	return StopLanguageServer{}
}

pub fn build_switch_source_header(input &string) !SwitchSourceHeader {
	validate_json(input)!
	return SwitchSourceHeader{}
}

pub fn build_tab(input &string) !Tab {
	validate_json(input)!
	return Tab{}
}

pub fn build_backtab(input &string) !Backtab {
	validate_json(input)!
	return Backtab{}
}

pub fn build_toggle_bookmark(input &string) !ToggleBookmark {
	validate_json(input)!
	return ToggleBookmark{}
}

pub fn build_toggle_bookmark_with_label(input &string) !ToggleBookmarkWithLabel {
	validate_json(input)!
	return ToggleBookmarkWithLabel{}
}

pub fn build_edit_bookmark(input &string) !EditBookmark {
	validate_json(input)!
	return EditBookmark{}
}

pub fn build_toggle_breakpoint(input &string) !ToggleBreakpoint {
	validate_json(input)!
	return ToggleBreakpoint{}
}

pub fn build_toggle_case(input &string) !ToggleCase {
	validate_json(input)!
	return ToggleCase{}
}

pub fn build_disable_breakpoint(input &string) !DisableBreakpoint {
	validate_json(input)!
	return DisableBreakpoint{}
}

pub fn build_enable_breakpoint(input &string) !EnableBreakpoint {
	validate_json(input)!
	return EnableBreakpoint{}
}

pub fn build_edit_log_breakpoint(input &string) !EditLogBreakpoint {
	validate_json(input)!
	return EditLogBreakpoint{}
}

pub fn build_toggle_auto_signature_help(input &string) !ToggleAutoSignatureHelp {
	validate_json(input)!
	return ToggleAutoSignatureHelp{}
}

pub fn build_toggle_git_blame_inline(input &string) !ToggleGitBlameInline {
	validate_json(input)!
	return ToggleGitBlameInline{}
}

pub fn build_open_git_blame_commit(input &string) !OpenGitBlameCommit {
	validate_json(input)!
	return OpenGitBlameCommit{}
}

pub fn build_blame_revision(input &string) !BlameRevision {
	validate_json(input)!
	return BlameRevision{}
}

pub fn build_blame_previous_revision(input &string) !BlamePreviousRevision {
	validate_json(input)!
	return BlamePreviousRevision{}
}

pub fn build_toggle_diagnostics(input &string) !ToggleDiagnostics {
	validate_json(input)!
	return ToggleDiagnostics{}
}

pub fn build_toggle_indent_guides(input &string) !ToggleIndentGuides {
	validate_json(input)!
	return ToggleIndentGuides{}
}

pub fn build_toggle_inlay_hints(input &string) !ToggleInlayHints {
	validate_json(input)!
	return ToggleInlayHints{}
}

pub fn build_toggle_code_lens(input &string) !ToggleCodeLens {
	validate_json(input)!
	return ToggleCodeLens{}
}

pub fn build_toggle_semantic_highlights(input &string) !ToggleSemanticHighlights {
	validate_json(input)!
	return ToggleSemanticHighlights{}
}

pub fn build_toggle_inline_values(input &string) !ToggleInlineValues {
	validate_json(input)!
	return ToggleInlineValues{}
}

pub fn build_toggle_inline_diagnostics(input &string) !ToggleInlineDiagnostics {
	validate_json(input)!
	return ToggleInlineDiagnostics{}
}

pub fn build_toggle_edit_prediction(input &string) !ToggleEditPrediction {
	validate_json(input)!
	return ToggleEditPrediction{}
}

pub fn build_toggle_line_numbers(input &string) !ToggleLineNumbers {
	validate_json(input)!
	return ToggleLineNumbers{}
}

pub fn build_toggle_minimap(input &string) !ToggleMinimap {
	validate_json(input)!
	return ToggleMinimap{}
}

pub fn build_swap_selection_ends(input &string) !SwapSelectionEnds {
	validate_json(input)!
	return SwapSelectionEnds{}
}

pub fn build_set_mark(input &string) !SetMark {
	validate_json(input)!
	return SetMark{}
}

pub fn build_toggle_relative_line_numbers(input &string) !ToggleRelativeLineNumbers {
	validate_json(input)!
	return ToggleRelativeLineNumbers{}
}

pub fn build_toggle_selected_diff_hunks(input &string) !ToggleSelectedDiffHunks {
	validate_json(input)!
	return ToggleSelectedDiffHunks{}
}

pub fn build_submit_diff_review_comment(input &string) !SubmitDiffReviewComment {
	validate_json(input)!
	return SubmitDiffReviewComment{}
}

pub fn build_toggle_review_comments_expanded(input &string) !ToggleReviewCommentsExpanded {
	validate_json(input)!
	return ToggleReviewCommentsExpanded{}
}

pub fn build_send_review_to_agent(input &string) !SendReviewToAgent {
	validate_json(input)!
	return SendReviewToAgent{}
}

pub fn build_toggle_selection_menu(input &string) !ToggleSelectionMenu {
	validate_json(input)!
	return ToggleSelectionMenu{}
}

pub fn build_toggle_soft_wrap(input &string) !ToggleSoftWrap {
	validate_json(input)!
	return ToggleSoftWrap{}
}

pub fn build_toggle_tab_bar(input &string) !ToggleTabBar {
	validate_json(input)!
	return ToggleTabBar{}
}

pub fn build_transpose(input &string) !Transpose {
	validate_json(input)!
	return Transpose{}
}

pub fn build_undo(input &string) !Undo {
	validate_json(input)!
	return Undo{}
}

pub fn build_undo_selection(input &string) !UndoSelection {
	validate_json(input)!
	return UndoSelection{}
}

pub fn build_unfold_all(input &string) !UnfoldAll {
	validate_json(input)!
	return UnfoldAll{}
}

pub fn build_unfold_lines(input &string) !UnfoldLines {
	validate_json(input)!
	return UnfoldLines{}
}

pub fn build_unfold_recursive(input &string) !UnfoldRecursive {
	validate_json(input)!
	return UnfoldRecursive{}
}

pub fn build_unique_lines_case_insensitive(input &string) !UniqueLinesCaseInsensitive {
	validate_json(input)!
	return UniqueLinesCaseInsensitive{}
}

pub fn build_unique_lines_case_sensitive(input &string) !UniqueLinesCaseSensitive {
	validate_json(input)!
	return UniqueLinesCaseSensitive{}
}

pub fn build_unwrap_syntax_node(input &string) !UnwrapSyntaxNode {
	validate_json(input)!
	return UnwrapSyntaxNode{}
}

pub fn build_wrap_selections_in_tag(input &string) !WrapSelectionsInTag {
	validate_json(input)!
	return WrapSelectionsInTag{}
}

pub fn build_wrap_with_abbreviation(input &string) !WrapWithAbbreviation {
	validate_json(input)!
	return WrapWithAbbreviation{}
}

pub fn build_align_selections(input &string) !AlignSelections {
	validate_json(input)!
	return AlignSelections{}
}

pub fn build_save_location(input &string) !SaveLocation {
	validate_json(input)!
	return SaveLocation{}
}

pub fn build_toggle_breadcrumb(input &string) !ToggleBreadcrumb {
	validate_json(input)!
	return ToggleBreadcrumb{}
}

