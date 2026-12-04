// SPDX-License-Identifier: GPL-3.0-or-later
module editoractions

import sync.arc

// Generated from the pinned declarations; native defaults differ from JSON defaults.
pub enum ActionKind {
	select_next
	select_previous
	move_to_beginning_of_line
	select_to_beginning_of_line
	delete_to_beginning_of_line
	move_page_up
	move_page_down
	move_to_end_of_line
	select_to_end_of_line
	toggle_code_actions
	confirm_completion
	compose_completion
	confirm_code_action
	toggle_comments
	toggle_block_comments
	move_up_by_lines
	move_down_by_lines
	select_up_by_lines
	select_down_by_lines
	expand_excerpts
	expand_excerpts_up
	expand_excerpts_down
	handle_input
	delete_to_next_word_end
	delete_to_previous_word_start
	delete_to_next_subword_end
	delete_to_previous_subword_start
	cut_to_end_of_line
	fold_at_level
	spawn_nearest_task
	diff_clipboard_with_selection_data
	split_selection_into_lines
	go_to_diagnostic
	go_to_previous_diagnostic
	add_selection_above
	add_selection_below
	insert_snippet
	go_to_definition
	go_to_declaration
	go_to_implementation
	go_to_type_definition
	find_all_references
	edit_review_comment
	delete_review_comment
	confirm_edit_review_comment
	cancel_edit_review_comment
	run_to_cursor
	evaluate_selected_text
	toggle_go_to_line
	toggle_block_quote
	accept_edit_prediction
	accept_inlay_hint
	accept_next_word_edit_prediction
	accept_next_line_edit_prediction
	apply_all_diff_hunks
	apply_diff_hunk
	backspace
	blame_hover
	cancel
	cancel_flycheck
	cancel_language_server_work
	clear_flycheck
	confirm_rename
	confirm_completion_insert
	confirm_completion_replace
	context_menu_first
	context_menu_last
	context_menu_next
	context_menu_previous
	convert_indentation_to_spaces
	convert_indentation_to_tabs
	convert_to_kebab_case
	convert_to_lower_camel_case
	convert_to_lower_case
	convert_to_opposite_case
	convert_to_sentence_case
	convert_to_snake_case
	convert_to_title_case
	convert_to_upper_camel_case
	convert_to_upper_case
	convert_to_rot13
	convert_to_rot47
	convert_to_base64
	convert_from_base64
	copy
	copy_and_trim
	copy_file_location
	copy_highlight_json
	copy_file_name
	copy_file_name_without_extension
	copy_permalink_to_line
	cut
	delete
	delete_line
	delete_to_end_of_line
	diff_clipboard_with_selection
	display_cursor_names
	duplicate_line_down
	duplicate_line_up
	duplicate_selection
	expand_all_diff_hunks
	collapse_all_diff_hunks
	toggle_all_diff_hunks
	expand_macro_recursively
	find_next_match
	find_previous_match
	fold
	fold_all
	fold_at_level1
	fold_at_level2
	fold_at_level3
	fold_at_level4
	fold_at_level5
	fold_at_level6
	fold_at_level7
	fold_at_level8
	fold_at_level9
	fold_at_current_indentation_level
	fold_function_bodies
	fold_recursive
	fold_selected_ranges
	toggle_focus
	toggle_fold
	toggle_fold_recursive
	toggle_fold_all
	format
	format_selections
	go_to_declaration_split
	go_to_definition_split
	go_to_hunk
	go_to_previous_hunk
	go_to_implementation_split
	go_to_next_bookmark
	go_to_next_change
	go_to_parent_module
	go_to_previous_bookmark
	go_to_previous_change
	go_to_next_symbol
	go_to_previous_symbol
	go_to_next_reference
	go_to_previous_reference
	go_to_type_definition_split
	go_to_next_document_highlight
	go_to_previous_document_highlight
	half_page_down
	half_page_up
	hover
	debugger_hover_expand_selected
	debugger_hover_collapse_selected
	debugger_hover_select_next
	debugger_hover_select_previous
	indent
	insert_uuid_v4
	insert_uuid_v7
	join_lines
	kill_ring_cut
	kill_ring_yank
	line_down
	line_up
	move_left
	move_line_down
	move_line_up
	move_right
	move_to_beginning
	move_to_enclosing_bracket
	select_inside_delimiters
	select_around_delimiters
	move_to_end
	move_to_end_of_paragraph
	move_to_next_comment_paragraph
	move_to_next_subword_end
	move_to_next_word_end
	move_to_previous_comment_paragraph
	move_to_previous_subword_start
	move_to_previous_word_start
	move_to_start_of_paragraph
	move_to_start_of_excerpt
	move_to_start_of_next_excerpt
	move_to_end_of_excerpt
	move_to_end_of_previous_excerpt
	move_to_start_of_larger_syntax_node
	move_to_end_of_larger_syntax_node
	newline
	newline_above
	newline_below
	next_edit_prediction
	next_screen
	next_snippet_tabstop
	view_bookmarks
	open_context_menu
	open_excerpts
	open_excerpts_split
	open_proposed_changes_editor
	open_docs
	open_permalink_to_line
	open_selected_filename
	open_selections_in_multibuffer
	open_url
	organize_imports
	outdent
	auto_indent
	page_down
	page_up
	paste
	previous_edit_prediction
	previous_snippet_tabstop
	redo
	redo_selection
	rename
	restart_language_server
	reverse_lines
	reload_file
	rewrap
	rotate_selections_backward
	rotate_selections_forward
	run_flycheck
	scroll_cursor_bottom
	scroll_cursor_center
	scroll_cursor_center_top_bottom
	scroll_cursor_top
	select_all
	select_all_matches
	select_to_start_of_excerpt
	select_to_start_of_next_excerpt
	select_to_end_of_excerpt
	select_to_end_of_previous_excerpt
	select_down
	select_enclosing_symbol
	select_to_start_of_larger_syntax_node
	select_to_end_of_larger_syntax_node
	select_larger_syntax_node
	select_next_syntax_node
	select_previous_syntax_node
	select_left
	select_line
	select_page_down
	select_page_up
	select_right
	select_smaller_syntax_node
	select_to_beginning
	select_to_end
	select_to_end_of_paragraph
	select_to_next_subword_end
	select_to_next_word_end
	select_to_previous_subword_start
	select_to_previous_word_start
	select_to_start_of_paragraph
	select_up
	show_completions
	show_character_palette
	show_edit_prediction
	show_signature_help
	show_word_completions
	shuffle_lines
	signature_help_next
	signature_help_previous
	sort_lines_by_length
	sort_lines_case_insensitive
	sort_lines_case_sensitive
	stop_language_server
	switch_source_header
	tab
	backtab
	toggle_bookmark
	toggle_bookmark_with_label
	edit_bookmark
	toggle_breakpoint
	toggle_case
	disable_breakpoint
	enable_breakpoint
	edit_log_breakpoint
	toggle_auto_signature_help
	toggle_git_blame_inline
	open_git_blame_commit
	blame_revision
	blame_previous_revision
	toggle_diagnostics
	toggle_indent_guides
	toggle_inlay_hints
	toggle_code_lens
	toggle_semantic_highlights
	toggle_inline_values
	toggle_inline_diagnostics
	toggle_edit_prediction
	toggle_line_numbers
	toggle_minimap
	swap_selection_ends
	set_mark
	toggle_relative_line_numbers
	toggle_selected_diff_hunks
	submit_diff_review_comment
	toggle_review_comments_expanded
	send_review_to_agent
	toggle_selection_menu
	toggle_soft_wrap
	toggle_tab_bar
	transpose
	undo
	undo_selection
	unfold_all
	unfold_lines
	unfold_recursive
	unique_lines_case_insensitive
	unique_lines_case_sensitive
	unwrap_syntax_node
	wrap_selections_in_tag
	wrap_with_abbreviation
	align_selections
	save_location
	toggle_breadcrumb
}

pub struct SelectNext {
pub mut:
	replace_newest bool
}

pub fn (action &SelectNext) name() string { return 'editor::SelectNext' }

pub fn (action &SelectNext) partial_eq(other &SelectNext) bool { return *action == *other }

pub fn default_select_next() SelectNext { return SelectNext{} }

pub struct SelectPrevious {
pub mut:
	replace_newest bool
}

pub fn (action &SelectPrevious) name() string { return 'editor::SelectPrevious' }

pub fn (action &SelectPrevious) partial_eq(other &SelectPrevious) bool { return *action == *other }

pub fn default_select_previous() SelectPrevious { return SelectPrevious{} }

pub struct MoveToBeginningOfLine {
pub mut:
	stop_at_soft_wraps bool
	stop_at_indent bool
}

pub fn (action &MoveToBeginningOfLine) name() string { return 'editor::MoveToBeginningOfLine' }

pub fn (action &MoveToBeginningOfLine) partial_eq(other &MoveToBeginningOfLine) bool { return *action == *other }

pub fn default_move_to_beginning_of_line() MoveToBeginningOfLine { return MoveToBeginningOfLine{} }

pub struct SelectToBeginningOfLine {
pub mut:
	stop_at_soft_wraps bool
	stop_at_indent bool
}

pub fn (action &SelectToBeginningOfLine) name() string { return 'editor::SelectToBeginningOfLine' }

pub fn (action &SelectToBeginningOfLine) partial_eq(other &SelectToBeginningOfLine) bool { return *action == *other }

pub fn default_select_to_beginning_of_line() SelectToBeginningOfLine { return SelectToBeginningOfLine{} }

pub struct DeleteToBeginningOfLine {
pub mut:
	stop_at_indent bool
}

pub fn (action &DeleteToBeginningOfLine) name() string { return 'editor::DeleteToBeginningOfLine' }

pub fn (action &DeleteToBeginningOfLine) partial_eq(other &DeleteToBeginningOfLine) bool { return *action == *other }

pub fn default_delete_to_beginning_of_line() DeleteToBeginningOfLine { return DeleteToBeginningOfLine{} }

pub struct MovePageUp {
pub mut:
	center_cursor bool
}

pub fn (action &MovePageUp) name() string { return 'editor::MovePageUp' }

pub fn (action &MovePageUp) partial_eq(other &MovePageUp) bool { return *action == *other }

pub fn default_move_page_up() MovePageUp { return MovePageUp{} }

pub struct MovePageDown {
pub mut:
	center_cursor bool
}

pub fn (action &MovePageDown) name() string { return 'editor::MovePageDown' }

pub fn (action &MovePageDown) partial_eq(other &MovePageDown) bool { return *action == *other }

pub fn default_move_page_down() MovePageDown { return MovePageDown{} }

pub struct MoveToEndOfLine {
pub mut:
	stop_at_soft_wraps bool
}

pub fn (action &MoveToEndOfLine) name() string { return 'editor::MoveToEndOfLine' }

pub fn (action &MoveToEndOfLine) partial_eq(other &MoveToEndOfLine) bool { return *action == *other }

pub fn default_move_to_end_of_line() MoveToEndOfLine { return MoveToEndOfLine{} }

pub struct SelectToEndOfLine {
pub mut:
	stop_at_soft_wraps bool
}

pub fn (action &SelectToEndOfLine) name() string { return 'editor::SelectToEndOfLine' }

pub fn (action &SelectToEndOfLine) partial_eq(other &SelectToEndOfLine) bool { return *action == *other }

pub fn default_select_to_end_of_line() SelectToEndOfLine { return SelectToEndOfLine{} }

pub struct ToggleCodeActions {
pub mut:
	deployed_from ?CodeActionSource
	quick_launch bool
}

pub fn (action &ToggleCodeActions) name() string { return 'editor::ToggleCodeActions' }

pub fn (action &ToggleCodeActions) partial_eq(other &ToggleCodeActions) bool { return action.quick_launch == other.quick_launch && code_action_sources_equal(action.deployed_from, other.deployed_from) }

pub fn default_toggle_code_actions() ToggleCodeActions { return ToggleCodeActions{} }

pub struct ConfirmCompletion {
pub mut:
	item_ix ?u64
}

pub fn (action &ConfirmCompletion) name() string { return 'editor::ConfirmCompletion' }

pub fn (action &ConfirmCompletion) partial_eq(other &ConfirmCompletion) bool { return *action == *other }

pub fn default_confirm_completion() ConfirmCompletion { return ConfirmCompletion{} }

pub struct ComposeCompletion {
pub mut:
	item_ix ?u64
}

pub fn (action &ComposeCompletion) name() string { return 'editor::ComposeCompletion' }

pub fn (action &ComposeCompletion) partial_eq(other &ComposeCompletion) bool { return *action == *other }

pub fn default_compose_completion() ComposeCompletion { return ComposeCompletion{} }

pub struct ConfirmCodeAction {
pub mut:
	item_ix ?u64
}

pub fn (action &ConfirmCodeAction) name() string { return 'editor::ConfirmCodeAction' }

pub fn (action &ConfirmCodeAction) partial_eq(other &ConfirmCodeAction) bool { return *action == *other }

pub fn default_confirm_code_action() ConfirmCodeAction { return ConfirmCodeAction{} }

pub struct ToggleComments {
pub mut:
	advance_downwards bool
	ignore_indent bool
	comment_empty_lines bool = true
}

pub fn (action &ToggleComments) name() string { return 'editor::ToggleComments' }

pub fn (action &ToggleComments) partial_eq(other &ToggleComments) bool { return *action == *other }

pub struct ToggleBlockComments {
}

pub fn (action &ToggleBlockComments) name() string { return 'editor::ToggleBlockComments' }

pub fn (action &ToggleBlockComments) partial_eq(other &ToggleBlockComments) bool { return *action == *other }

pub fn default_toggle_block_comments() ToggleBlockComments { return ToggleBlockComments{} }

pub struct MoveUpByLines {
pub mut:
	lines u32
}

pub fn (action &MoveUpByLines) name() string { return 'editor::MoveUpByLines' }

pub fn (action &MoveUpByLines) partial_eq(other &MoveUpByLines) bool { return *action == *other }

pub fn default_move_up_by_lines() MoveUpByLines { return MoveUpByLines{} }

pub struct MoveDownByLines {
pub mut:
	lines u32
}

pub fn (action &MoveDownByLines) name() string { return 'editor::MoveDownByLines' }

pub fn (action &MoveDownByLines) partial_eq(other &MoveDownByLines) bool { return *action == *other }

pub fn default_move_down_by_lines() MoveDownByLines { return MoveDownByLines{} }

pub struct SelectUpByLines {
pub mut:
	lines u32
}

pub fn (action &SelectUpByLines) name() string { return 'editor::SelectUpByLines' }

pub fn (action &SelectUpByLines) partial_eq(other &SelectUpByLines) bool { return *action == *other }

pub fn default_select_up_by_lines() SelectUpByLines { return SelectUpByLines{} }

pub struct SelectDownByLines {
pub mut:
	lines u32
}

pub fn (action &SelectDownByLines) name() string { return 'editor::SelectDownByLines' }

pub fn (action &SelectDownByLines) partial_eq(other &SelectDownByLines) bool { return *action == *other }

pub fn default_select_down_by_lines() SelectDownByLines { return SelectDownByLines{} }

pub struct ExpandExcerpts {
pub mut:
	lines u32
}

pub fn (action &ExpandExcerpts) name() string { return 'editor::ExpandExcerpts' }

pub fn (action &ExpandExcerpts) partial_eq(other &ExpandExcerpts) bool { return *action == *other }

pub fn default_expand_excerpts() ExpandExcerpts { return ExpandExcerpts{} }

pub struct ExpandExcerptsUp {
pub mut:
	lines u32
}

pub fn (action &ExpandExcerptsUp) name() string { return 'editor::ExpandExcerptsUp' }

pub fn (action &ExpandExcerptsUp) partial_eq(other &ExpandExcerptsUp) bool { return *action == *other }

pub fn default_expand_excerpts_up() ExpandExcerptsUp { return ExpandExcerptsUp{} }

pub struct ExpandExcerptsDown {
pub mut:
	lines u32
}

pub fn (action &ExpandExcerptsDown) name() string { return 'editor::ExpandExcerptsDown' }

pub fn (action &ExpandExcerptsDown) partial_eq(other &ExpandExcerptsDown) bool { return *action == *other }

pub fn default_expand_excerpts_down() ExpandExcerptsDown { return ExpandExcerptsDown{} }

pub struct HandleInput implements Owned, IClone {
pub mut:
	value string
}

pub fn (action &HandleInput) name() string { return 'editor::HandleInput' }

pub fn (action &HandleInput) partial_eq(other &HandleInput) bool { return *action == *other }

pub fn default_handle_input() HandleInput { return HandleInput{} }

pub struct DeleteToNextWordEnd {
pub mut:
	ignore_newlines bool
	ignore_brackets bool
}

pub fn (action &DeleteToNextWordEnd) name() string { return 'editor::DeleteToNextWordEnd' }

pub fn (action &DeleteToNextWordEnd) partial_eq(other &DeleteToNextWordEnd) bool { return *action == *other }

pub fn default_delete_to_next_word_end() DeleteToNextWordEnd { return DeleteToNextWordEnd{} }

pub struct DeleteToPreviousWordStart {
pub mut:
	ignore_newlines bool
	ignore_brackets bool
}

pub fn (action &DeleteToPreviousWordStart) name() string { return 'editor::DeleteToPreviousWordStart' }

pub fn (action &DeleteToPreviousWordStart) partial_eq(other &DeleteToPreviousWordStart) bool { return *action == *other }

pub fn default_delete_to_previous_word_start() DeleteToPreviousWordStart { return DeleteToPreviousWordStart{} }

pub struct DeleteToNextSubwordEnd {
pub mut:
	ignore_newlines bool
	ignore_brackets bool
}

pub fn (action &DeleteToNextSubwordEnd) name() string { return 'editor::DeleteToNextSubwordEnd' }

pub fn (action &DeleteToNextSubwordEnd) partial_eq(other &DeleteToNextSubwordEnd) bool { return *action == *other }

pub fn default_delete_to_next_subword_end() DeleteToNextSubwordEnd { return DeleteToNextSubwordEnd{} }

pub struct DeleteToPreviousSubwordStart {
pub mut:
	ignore_newlines bool
	ignore_brackets bool
}

pub fn (action &DeleteToPreviousSubwordStart) name() string { return 'editor::DeleteToPreviousSubwordStart' }

pub fn (action &DeleteToPreviousSubwordStart) partial_eq(other &DeleteToPreviousSubwordStart) bool { return *action == *other }

pub fn default_delete_to_previous_subword_start() DeleteToPreviousSubwordStart { return DeleteToPreviousSubwordStart{} }

pub struct CutToEndOfLine {
pub mut:
	stop_at_newlines bool
}

pub fn (action &CutToEndOfLine) name() string { return 'editor::CutToEndOfLine' }

pub fn (action &CutToEndOfLine) partial_eq(other &CutToEndOfLine) bool { return *action == *other }

pub fn default_cut_to_end_of_line() CutToEndOfLine { return CutToEndOfLine{} }

pub struct FoldAtLevel {
pub mut:
	value u32
}

pub fn (action &FoldAtLevel) name() string { return 'editor::FoldAtLevel' }

pub fn (action &FoldAtLevel) partial_eq(other &FoldAtLevel) bool { return *action == *other }

pub fn default_fold_at_level() FoldAtLevel { return FoldAtLevel{} }

pub struct SpawnNearestTask {
pub mut:
	reveal RevealStrategy
}

pub fn (action &SpawnNearestTask) name() string { return 'editor::SpawnNearestTask' }

pub fn (action &SpawnNearestTask) partial_eq(other &SpawnNearestTask) bool { return *action == *other }

pub fn default_spawn_nearest_task() SpawnNearestTask { return SpawnNearestTask{} }

pub struct DiffClipboardWithSelectionData implements Owned, IClone {
pub mut:
	clipboard_text string
	editor arc.Arc[EditorHandle]
}

pub fn (action &DiffClipboardWithSelectionData) name() string { return 'DiffClipboardWithSelectionData' }

pub struct SplitSelectionIntoLines {
pub mut:
	keep_selections bool
}

pub fn (action &SplitSelectionIntoLines) name() string { return 'editor::SplitSelectionIntoLines' }

pub fn (action &SplitSelectionIntoLines) partial_eq(other &SplitSelectionIntoLines) bool { return *action == *other }

pub fn default_split_selection_into_lines() SplitSelectionIntoLines { return SplitSelectionIntoLines{} }

pub struct GoToDiagnostic {
pub mut:
	severity DiagnosticSeverityFilter
}

pub fn (action &GoToDiagnostic) name() string { return 'editor::GoToDiagnostic' }

pub fn (action &GoToDiagnostic) partial_eq(other &GoToDiagnostic) bool { return *action == *other }

pub fn default_go_to_diagnostic() GoToDiagnostic { return GoToDiagnostic{} }

pub struct GoToPreviousDiagnostic {
pub mut:
	severity DiagnosticSeverityFilter
}

pub fn (action &GoToPreviousDiagnostic) name() string { return 'editor::GoToPreviousDiagnostic' }

pub fn (action &GoToPreviousDiagnostic) partial_eq(other &GoToPreviousDiagnostic) bool { return *action == *other }

pub fn default_go_to_previous_diagnostic() GoToPreviousDiagnostic { return GoToPreviousDiagnostic{} }

pub struct AddSelectionAbove {
pub mut:
	skip_soft_wrap bool
}

pub fn (action &AddSelectionAbove) name() string { return 'editor::AddSelectionAbove' }

pub fn (action &AddSelectionAbove) partial_eq(other &AddSelectionAbove) bool { return *action == *other }

pub fn default_add_selection_above() AddSelectionAbove { return AddSelectionAbove{} }

pub struct AddSelectionBelow {
pub mut:
	skip_soft_wrap bool
}

pub fn (action &AddSelectionBelow) name() string { return 'editor::AddSelectionBelow' }

pub fn (action &AddSelectionBelow) partial_eq(other &AddSelectionBelow) bool { return *action == *other }

pub fn default_add_selection_below() AddSelectionBelow { return AddSelectionBelow{} }

pub struct InsertSnippet implements Owned, IClone {
pub mut:
	language ?string
	name ?string
	snippet ?string
}

pub fn (action &InsertSnippet) name() string { return 'editor::InsertSnippet' }

pub fn (action &InsertSnippet) partial_eq(other &InsertSnippet) bool { return *action == *other }

pub fn default_insert_snippet() InsertSnippet { return InsertSnippet{} }

pub struct GoToDefinition {
pub mut:
	open_results_in ?OpenResultsIn
}

pub fn (action &GoToDefinition) name() string { return 'editor::GoToDefinition' }

pub fn (action &GoToDefinition) partial_eq(other &GoToDefinition) bool { return *action == *other }

pub fn default_go_to_definition() GoToDefinition { return GoToDefinition{} }

pub struct GoToDeclaration {
pub mut:
	open_results_in ?OpenResultsIn
}

pub fn (action &GoToDeclaration) name() string { return 'editor::GoToDeclaration' }

pub fn (action &GoToDeclaration) partial_eq(other &GoToDeclaration) bool { return *action == *other }

pub fn default_go_to_declaration() GoToDeclaration { return GoToDeclaration{} }

pub struct GoToImplementation {
pub mut:
	open_results_in ?OpenResultsIn
}

pub fn (action &GoToImplementation) name() string { return 'editor::GoToImplementation' }

pub fn (action &GoToImplementation) partial_eq(other &GoToImplementation) bool { return *action == *other }

pub fn default_go_to_implementation() GoToImplementation { return GoToImplementation{} }

pub struct GoToTypeDefinition {
pub mut:
	open_results_in ?OpenResultsIn
}

pub fn (action &GoToTypeDefinition) name() string { return 'editor::GoToTypeDefinition' }

pub fn (action &GoToTypeDefinition) partial_eq(other &GoToTypeDefinition) bool { return *action == *other }

pub fn default_go_to_type_definition() GoToTypeDefinition { return GoToTypeDefinition{} }

pub struct FindAllReferences {
pub mut:
	always_open_multibuffer bool = true
	open_results_in ?OpenResultsIn
}

pub fn (action &FindAllReferences) name() string { return 'editor::FindAllReferences' }

pub fn (action &FindAllReferences) partial_eq(other &FindAllReferences) bool { return *action == *other }

pub struct EditReviewComment {
pub mut:
	id u64
}

pub fn (action &EditReviewComment) name() string { return 'editor::EditReviewComment' }

pub fn (action &EditReviewComment) partial_eq(other &EditReviewComment) bool { return *action == *other }

pub struct DeleteReviewComment {
pub mut:
	id u64
}

pub fn (action &DeleteReviewComment) name() string { return 'editor::DeleteReviewComment' }

pub fn (action &DeleteReviewComment) partial_eq(other &DeleteReviewComment) bool { return *action == *other }

pub struct ConfirmEditReviewComment {
pub mut:
	id u64
}

pub fn (action &ConfirmEditReviewComment) name() string { return 'editor::ConfirmEditReviewComment' }

pub fn (action &ConfirmEditReviewComment) partial_eq(other &ConfirmEditReviewComment) bool { return *action == *other }

pub struct CancelEditReviewComment {
pub mut:
	id u64
}

pub fn (action &CancelEditReviewComment) name() string { return 'editor::CancelEditReviewComment' }

pub fn (action &CancelEditReviewComment) partial_eq(other &CancelEditReviewComment) bool { return *action == *other }

pub struct RunToCursor {
}

pub fn (action &RunToCursor) name() string { return 'debugger::RunToCursor' }

pub fn (action &RunToCursor) partial_eq(other &RunToCursor) bool { return *action == *other }

pub fn default_run_to_cursor() RunToCursor { return RunToCursor{} }

pub struct EvaluateSelectedText {
}

pub fn (action &EvaluateSelectedText) name() string { return 'debugger::EvaluateSelectedText' }

pub fn (action &EvaluateSelectedText) partial_eq(other &EvaluateSelectedText) bool { return *action == *other }

pub fn default_evaluate_selected_text() EvaluateSelectedText { return EvaluateSelectedText{} }

pub struct ToggleGoToLine {
}

pub fn (action &ToggleGoToLine) name() string { return 'go_to_line::Toggle' }

pub fn (action &ToggleGoToLine) partial_eq(other &ToggleGoToLine) bool { return *action == *other }

pub fn default_toggle_go_to_line() ToggleGoToLine { return ToggleGoToLine{} }

pub struct ToggleBlockQuote {
}

pub fn (action &ToggleBlockQuote) name() string { return 'markdown::ToggleBlockQuote' }

pub fn (action &ToggleBlockQuote) partial_eq(other &ToggleBlockQuote) bool { return *action == *other }

pub fn default_toggle_block_quote() ToggleBlockQuote { return ToggleBlockQuote{} }

pub struct AcceptEditPrediction {
}

pub fn (action &AcceptEditPrediction) name() string { return 'editor::AcceptEditPrediction' }

pub fn (action &AcceptEditPrediction) partial_eq(other &AcceptEditPrediction) bool { return *action == *other }

pub fn default_accept_edit_prediction() AcceptEditPrediction { return AcceptEditPrediction{} }

pub struct AcceptInlayHint {
}

pub fn (action &AcceptInlayHint) name() string { return 'editor::AcceptInlayHint' }

pub fn (action &AcceptInlayHint) partial_eq(other &AcceptInlayHint) bool { return *action == *other }

pub fn default_accept_inlay_hint() AcceptInlayHint { return AcceptInlayHint{} }

pub struct AcceptNextWordEditPrediction {
}

pub fn (action &AcceptNextWordEditPrediction) name() string { return 'editor::AcceptNextWordEditPrediction' }

pub fn (action &AcceptNextWordEditPrediction) partial_eq(other &AcceptNextWordEditPrediction) bool { return *action == *other }

pub fn default_accept_next_word_edit_prediction() AcceptNextWordEditPrediction { return AcceptNextWordEditPrediction{} }

pub struct AcceptNextLineEditPrediction {
}

pub fn (action &AcceptNextLineEditPrediction) name() string { return 'editor::AcceptNextLineEditPrediction' }

pub fn (action &AcceptNextLineEditPrediction) partial_eq(other &AcceptNextLineEditPrediction) bool { return *action == *other }

pub fn default_accept_next_line_edit_prediction() AcceptNextLineEditPrediction { return AcceptNextLineEditPrediction{} }

pub struct ApplyAllDiffHunks {
}

pub fn (action &ApplyAllDiffHunks) name() string { return 'editor::ApplyAllDiffHunks' }

pub fn (action &ApplyAllDiffHunks) partial_eq(other &ApplyAllDiffHunks) bool { return *action == *other }

pub fn default_apply_all_diff_hunks() ApplyAllDiffHunks { return ApplyAllDiffHunks{} }

pub struct ApplyDiffHunk {
}

pub fn (action &ApplyDiffHunk) name() string { return 'editor::ApplyDiffHunk' }

pub fn (action &ApplyDiffHunk) partial_eq(other &ApplyDiffHunk) bool { return *action == *other }

pub fn default_apply_diff_hunk() ApplyDiffHunk { return ApplyDiffHunk{} }

pub struct Backspace {
}

pub fn (action &Backspace) name() string { return 'editor::Backspace' }

pub fn (action &Backspace) partial_eq(other &Backspace) bool { return *action == *other }

pub fn default_backspace() Backspace { return Backspace{} }

pub struct BlameHover {
}

pub fn (action &BlameHover) name() string { return 'editor::BlameHover' }

pub fn (action &BlameHover) partial_eq(other &BlameHover) bool { return *action == *other }

pub fn default_blame_hover() BlameHover { return BlameHover{} }

pub struct Cancel {
}

pub fn (action &Cancel) name() string { return 'editor::Cancel' }

pub fn (action &Cancel) partial_eq(other &Cancel) bool { return *action == *other }

pub fn default_cancel() Cancel { return Cancel{} }

pub struct CancelFlycheck {
}

pub fn (action &CancelFlycheck) name() string { return 'editor::CancelFlycheck' }

pub fn (action &CancelFlycheck) partial_eq(other &CancelFlycheck) bool { return *action == *other }

pub fn default_cancel_flycheck() CancelFlycheck { return CancelFlycheck{} }

pub struct CancelLanguageServerWork {
}

pub fn (action &CancelLanguageServerWork) name() string { return 'editor::CancelLanguageServerWork' }

pub fn (action &CancelLanguageServerWork) partial_eq(other &CancelLanguageServerWork) bool { return *action == *other }

pub fn default_cancel_language_server_work() CancelLanguageServerWork { return CancelLanguageServerWork{} }

pub struct ClearFlycheck {
}

pub fn (action &ClearFlycheck) name() string { return 'editor::ClearFlycheck' }

pub fn (action &ClearFlycheck) partial_eq(other &ClearFlycheck) bool { return *action == *other }

pub fn default_clear_flycheck() ClearFlycheck { return ClearFlycheck{} }

pub struct ConfirmRename {
}

pub fn (action &ConfirmRename) name() string { return 'editor::ConfirmRename' }

pub fn (action &ConfirmRename) partial_eq(other &ConfirmRename) bool { return *action == *other }

pub fn default_confirm_rename() ConfirmRename { return ConfirmRename{} }

pub struct ConfirmCompletionInsert {
}

pub fn (action &ConfirmCompletionInsert) name() string { return 'editor::ConfirmCompletionInsert' }

pub fn (action &ConfirmCompletionInsert) partial_eq(other &ConfirmCompletionInsert) bool { return *action == *other }

pub fn default_confirm_completion_insert() ConfirmCompletionInsert { return ConfirmCompletionInsert{} }

pub struct ConfirmCompletionReplace {
}

pub fn (action &ConfirmCompletionReplace) name() string { return 'editor::ConfirmCompletionReplace' }

pub fn (action &ConfirmCompletionReplace) partial_eq(other &ConfirmCompletionReplace) bool { return *action == *other }

pub fn default_confirm_completion_replace() ConfirmCompletionReplace { return ConfirmCompletionReplace{} }

pub struct ContextMenuFirst {
}

pub fn (action &ContextMenuFirst) name() string { return 'editor::ContextMenuFirst' }

pub fn (action &ContextMenuFirst) partial_eq(other &ContextMenuFirst) bool { return *action == *other }

pub fn default_context_menu_first() ContextMenuFirst { return ContextMenuFirst{} }

pub struct ContextMenuLast {
}

pub fn (action &ContextMenuLast) name() string { return 'editor::ContextMenuLast' }

pub fn (action &ContextMenuLast) partial_eq(other &ContextMenuLast) bool { return *action == *other }

pub fn default_context_menu_last() ContextMenuLast { return ContextMenuLast{} }

pub struct ContextMenuNext {
}

pub fn (action &ContextMenuNext) name() string { return 'editor::ContextMenuNext' }

pub fn (action &ContextMenuNext) partial_eq(other &ContextMenuNext) bool { return *action == *other }

pub fn default_context_menu_next() ContextMenuNext { return ContextMenuNext{} }

pub struct ContextMenuPrevious {
}

pub fn (action &ContextMenuPrevious) name() string { return 'editor::ContextMenuPrevious' }

pub fn (action &ContextMenuPrevious) partial_eq(other &ContextMenuPrevious) bool { return *action == *other }

pub fn default_context_menu_previous() ContextMenuPrevious { return ContextMenuPrevious{} }

pub struct ConvertIndentationToSpaces {
}

pub fn (action &ConvertIndentationToSpaces) name() string { return 'editor::ConvertIndentationToSpaces' }

pub fn (action &ConvertIndentationToSpaces) partial_eq(other &ConvertIndentationToSpaces) bool { return *action == *other }

pub fn default_convert_indentation_to_spaces() ConvertIndentationToSpaces { return ConvertIndentationToSpaces{} }

pub struct ConvertIndentationToTabs {
}

pub fn (action &ConvertIndentationToTabs) name() string { return 'editor::ConvertIndentationToTabs' }

pub fn (action &ConvertIndentationToTabs) partial_eq(other &ConvertIndentationToTabs) bool { return *action == *other }

pub fn default_convert_indentation_to_tabs() ConvertIndentationToTabs { return ConvertIndentationToTabs{} }

pub struct ConvertToKebabCase {
}

pub fn (action &ConvertToKebabCase) name() string { return 'editor::ConvertToKebabCase' }

pub fn (action &ConvertToKebabCase) partial_eq(other &ConvertToKebabCase) bool { return *action == *other }

pub fn default_convert_to_kebab_case() ConvertToKebabCase { return ConvertToKebabCase{} }

pub struct ConvertToLowerCamelCase {
}

pub fn (action &ConvertToLowerCamelCase) name() string { return 'editor::ConvertToLowerCamelCase' }

pub fn (action &ConvertToLowerCamelCase) partial_eq(other &ConvertToLowerCamelCase) bool { return *action == *other }

pub fn default_convert_to_lower_camel_case() ConvertToLowerCamelCase { return ConvertToLowerCamelCase{} }

pub struct ConvertToLowerCase {
}

pub fn (action &ConvertToLowerCase) name() string { return 'editor::ConvertToLowerCase' }

pub fn (action &ConvertToLowerCase) partial_eq(other &ConvertToLowerCase) bool { return *action == *other }

pub fn default_convert_to_lower_case() ConvertToLowerCase { return ConvertToLowerCase{} }

pub struct ConvertToOppositeCase {
}

pub fn (action &ConvertToOppositeCase) name() string { return 'editor::ConvertToOppositeCase' }

pub fn (action &ConvertToOppositeCase) partial_eq(other &ConvertToOppositeCase) bool { return *action == *other }

pub fn default_convert_to_opposite_case() ConvertToOppositeCase { return ConvertToOppositeCase{} }

pub struct ConvertToSentenceCase {
}

pub fn (action &ConvertToSentenceCase) name() string { return 'editor::ConvertToSentenceCase' }

pub fn (action &ConvertToSentenceCase) partial_eq(other &ConvertToSentenceCase) bool { return *action == *other }

pub fn default_convert_to_sentence_case() ConvertToSentenceCase { return ConvertToSentenceCase{} }

pub struct ConvertToSnakeCase {
}

pub fn (action &ConvertToSnakeCase) name() string { return 'editor::ConvertToSnakeCase' }

pub fn (action &ConvertToSnakeCase) partial_eq(other &ConvertToSnakeCase) bool { return *action == *other }

pub fn default_convert_to_snake_case() ConvertToSnakeCase { return ConvertToSnakeCase{} }

pub struct ConvertToTitleCase {
}

pub fn (action &ConvertToTitleCase) name() string { return 'editor::ConvertToTitleCase' }

pub fn (action &ConvertToTitleCase) partial_eq(other &ConvertToTitleCase) bool { return *action == *other }

pub fn default_convert_to_title_case() ConvertToTitleCase { return ConvertToTitleCase{} }

pub struct ConvertToUpperCamelCase {
}

pub fn (action &ConvertToUpperCamelCase) name() string { return 'editor::ConvertToUpperCamelCase' }

pub fn (action &ConvertToUpperCamelCase) partial_eq(other &ConvertToUpperCamelCase) bool { return *action == *other }

pub fn default_convert_to_upper_camel_case() ConvertToUpperCamelCase { return ConvertToUpperCamelCase{} }

pub struct ConvertToUpperCase {
}

pub fn (action &ConvertToUpperCase) name() string { return 'editor::ConvertToUpperCase' }

pub fn (action &ConvertToUpperCase) partial_eq(other &ConvertToUpperCase) bool { return *action == *other }

pub fn default_convert_to_upper_case() ConvertToUpperCase { return ConvertToUpperCase{} }

pub struct ConvertToRot13 {
}

pub fn (action &ConvertToRot13) name() string { return 'editor::ConvertToRot13' }

pub fn (action &ConvertToRot13) partial_eq(other &ConvertToRot13) bool { return *action == *other }

pub fn default_convert_to_rot13() ConvertToRot13 { return ConvertToRot13{} }

pub struct ConvertToRot47 {
}

pub fn (action &ConvertToRot47) name() string { return 'editor::ConvertToRot47' }

pub fn (action &ConvertToRot47) partial_eq(other &ConvertToRot47) bool { return *action == *other }

pub fn default_convert_to_rot47() ConvertToRot47 { return ConvertToRot47{} }

pub struct ConvertToBase64 {
}

pub fn (action &ConvertToBase64) name() string { return 'editor::ConvertToBase64' }

pub fn (action &ConvertToBase64) partial_eq(other &ConvertToBase64) bool { return *action == *other }

pub fn default_convert_to_base64() ConvertToBase64 { return ConvertToBase64{} }

pub struct ConvertFromBase64 {
}

pub fn (action &ConvertFromBase64) name() string { return 'editor::ConvertFromBase64' }

pub fn (action &ConvertFromBase64) partial_eq(other &ConvertFromBase64) bool { return *action == *other }

pub fn default_convert_from_base64() ConvertFromBase64 { return ConvertFromBase64{} }

pub struct Copy {
}

pub fn (action &Copy) name() string { return 'editor::Copy' }

pub fn (action &Copy) partial_eq(other &Copy) bool { return *action == *other }

pub fn default_copy() Copy { return Copy{} }

pub struct CopyAndTrim {
}

pub fn (action &CopyAndTrim) name() string { return 'editor::CopyAndTrim' }

pub fn (action &CopyAndTrim) partial_eq(other &CopyAndTrim) bool { return *action == *other }

pub fn default_copy_and_trim() CopyAndTrim { return CopyAndTrim{} }

pub struct CopyFileLocation {
}

pub fn (action &CopyFileLocation) name() string { return 'editor::CopyFileLocation' }

pub fn (action &CopyFileLocation) partial_eq(other &CopyFileLocation) bool { return *action == *other }

pub fn default_copy_file_location() CopyFileLocation { return CopyFileLocation{} }

pub struct CopyHighlightJson {
}

pub fn (action &CopyHighlightJson) name() string { return 'editor::CopyHighlightJson' }

pub fn (action &CopyHighlightJson) partial_eq(other &CopyHighlightJson) bool { return *action == *other }

pub fn default_copy_highlight_json() CopyHighlightJson { return CopyHighlightJson{} }

pub struct CopyFileName {
}

pub fn (action &CopyFileName) name() string { return 'editor::CopyFileName' }

pub fn (action &CopyFileName) partial_eq(other &CopyFileName) bool { return *action == *other }

pub fn default_copy_file_name() CopyFileName { return CopyFileName{} }

pub struct CopyFileNameWithoutExtension {
}

pub fn (action &CopyFileNameWithoutExtension) name() string { return 'editor::CopyFileNameWithoutExtension' }

pub fn (action &CopyFileNameWithoutExtension) partial_eq(other &CopyFileNameWithoutExtension) bool { return *action == *other }

pub fn default_copy_file_name_without_extension() CopyFileNameWithoutExtension { return CopyFileNameWithoutExtension{} }

pub struct CopyPermalinkToLine {
}

pub fn (action &CopyPermalinkToLine) name() string { return 'editor::CopyPermalinkToLine' }

pub fn (action &CopyPermalinkToLine) partial_eq(other &CopyPermalinkToLine) bool { return *action == *other }

pub fn default_copy_permalink_to_line() CopyPermalinkToLine { return CopyPermalinkToLine{} }

pub struct Cut {
}

pub fn (action &Cut) name() string { return 'editor::Cut' }

pub fn (action &Cut) partial_eq(other &Cut) bool { return *action == *other }

pub fn default_cut() Cut { return Cut{} }

pub struct Delete {
}

pub fn (action &Delete) name() string { return 'editor::Delete' }

pub fn (action &Delete) partial_eq(other &Delete) bool { return *action == *other }

pub fn default_delete() Delete { return Delete{} }

pub struct DeleteLine {
}

pub fn (action &DeleteLine) name() string { return 'editor::DeleteLine' }

pub fn (action &DeleteLine) partial_eq(other &DeleteLine) bool { return *action == *other }

pub fn default_delete_line() DeleteLine { return DeleteLine{} }

pub struct DeleteToEndOfLine {
}

pub fn (action &DeleteToEndOfLine) name() string { return 'editor::DeleteToEndOfLine' }

pub fn (action &DeleteToEndOfLine) partial_eq(other &DeleteToEndOfLine) bool { return *action == *other }

pub fn default_delete_to_end_of_line() DeleteToEndOfLine { return DeleteToEndOfLine{} }

pub struct DiffClipboardWithSelection {
}

pub fn (action &DiffClipboardWithSelection) name() string { return 'editor::DiffClipboardWithSelection' }

pub fn (action &DiffClipboardWithSelection) partial_eq(other &DiffClipboardWithSelection) bool { return *action == *other }

pub fn default_diff_clipboard_with_selection() DiffClipboardWithSelection { return DiffClipboardWithSelection{} }

pub struct DisplayCursorNames {
}

pub fn (action &DisplayCursorNames) name() string { return 'editor::DisplayCursorNames' }

pub fn (action &DisplayCursorNames) partial_eq(other &DisplayCursorNames) bool { return *action == *other }

pub fn default_display_cursor_names() DisplayCursorNames { return DisplayCursorNames{} }

pub struct DuplicateLineDown {
}

pub fn (action &DuplicateLineDown) name() string { return 'editor::DuplicateLineDown' }

pub fn (action &DuplicateLineDown) partial_eq(other &DuplicateLineDown) bool { return *action == *other }

pub fn default_duplicate_line_down() DuplicateLineDown { return DuplicateLineDown{} }

pub struct DuplicateLineUp {
}

pub fn (action &DuplicateLineUp) name() string { return 'editor::DuplicateLineUp' }

pub fn (action &DuplicateLineUp) partial_eq(other &DuplicateLineUp) bool { return *action == *other }

pub fn default_duplicate_line_up() DuplicateLineUp { return DuplicateLineUp{} }

pub struct DuplicateSelection {
}

pub fn (action &DuplicateSelection) name() string { return 'editor::DuplicateSelection' }

pub fn (action &DuplicateSelection) partial_eq(other &DuplicateSelection) bool { return *action == *other }

pub fn default_duplicate_selection() DuplicateSelection { return DuplicateSelection{} }

pub struct ExpandAllDiffHunks {
}

pub fn (action &ExpandAllDiffHunks) name() string { return 'editor::ExpandAllDiffHunks' }

pub fn (action &ExpandAllDiffHunks) partial_eq(other &ExpandAllDiffHunks) bool { return *action == *other }

pub fn default_expand_all_diff_hunks() ExpandAllDiffHunks { return ExpandAllDiffHunks{} }

pub struct CollapseAllDiffHunks {
}

pub fn (action &CollapseAllDiffHunks) name() string { return 'editor::CollapseAllDiffHunks' }

pub fn (action &CollapseAllDiffHunks) partial_eq(other &CollapseAllDiffHunks) bool { return *action == *other }

pub fn default_collapse_all_diff_hunks() CollapseAllDiffHunks { return CollapseAllDiffHunks{} }

pub struct ToggleAllDiffHunks {
}

pub fn (action &ToggleAllDiffHunks) name() string { return 'editor::ToggleAllDiffHunks' }

pub fn (action &ToggleAllDiffHunks) partial_eq(other &ToggleAllDiffHunks) bool { return *action == *other }

pub fn default_toggle_all_diff_hunks() ToggleAllDiffHunks { return ToggleAllDiffHunks{} }

pub struct ExpandMacroRecursively {
}

pub fn (action &ExpandMacroRecursively) name() string { return 'editor::ExpandMacroRecursively' }

pub fn (action &ExpandMacroRecursively) partial_eq(other &ExpandMacroRecursively) bool { return *action == *other }

pub fn default_expand_macro_recursively() ExpandMacroRecursively { return ExpandMacroRecursively{} }

pub struct FindNextMatch {
}

pub fn (action &FindNextMatch) name() string { return 'editor::FindNextMatch' }

pub fn (action &FindNextMatch) partial_eq(other &FindNextMatch) bool { return *action == *other }

pub fn default_find_next_match() FindNextMatch { return FindNextMatch{} }

pub struct FindPreviousMatch {
}

pub fn (action &FindPreviousMatch) name() string { return 'editor::FindPreviousMatch' }

pub fn (action &FindPreviousMatch) partial_eq(other &FindPreviousMatch) bool { return *action == *other }

pub fn default_find_previous_match() FindPreviousMatch { return FindPreviousMatch{} }

pub struct Fold {
}

pub fn (action &Fold) name() string { return 'editor::Fold' }

pub fn (action &Fold) partial_eq(other &Fold) bool { return *action == *other }

pub fn default_fold() Fold { return Fold{} }

pub struct FoldAll {
}

pub fn (action &FoldAll) name() string { return 'editor::FoldAll' }

pub fn (action &FoldAll) partial_eq(other &FoldAll) bool { return *action == *other }

pub fn default_fold_all() FoldAll { return FoldAll{} }

pub struct FoldAtLevel1 {
}

pub fn (action &FoldAtLevel1) name() string { return 'editor::FoldAtLevel_1' }

pub fn (action &FoldAtLevel1) partial_eq(other &FoldAtLevel1) bool { return *action == *other }

pub fn default_fold_at_level1() FoldAtLevel1 { return FoldAtLevel1{} }

pub struct FoldAtLevel2 {
}

pub fn (action &FoldAtLevel2) name() string { return 'editor::FoldAtLevel_2' }

pub fn (action &FoldAtLevel2) partial_eq(other &FoldAtLevel2) bool { return *action == *other }

pub fn default_fold_at_level2() FoldAtLevel2 { return FoldAtLevel2{} }

pub struct FoldAtLevel3 {
}

pub fn (action &FoldAtLevel3) name() string { return 'editor::FoldAtLevel_3' }

pub fn (action &FoldAtLevel3) partial_eq(other &FoldAtLevel3) bool { return *action == *other }

pub fn default_fold_at_level3() FoldAtLevel3 { return FoldAtLevel3{} }

pub struct FoldAtLevel4 {
}

pub fn (action &FoldAtLevel4) name() string { return 'editor::FoldAtLevel_4' }

pub fn (action &FoldAtLevel4) partial_eq(other &FoldAtLevel4) bool { return *action == *other }

pub fn default_fold_at_level4() FoldAtLevel4 { return FoldAtLevel4{} }

pub struct FoldAtLevel5 {
}

pub fn (action &FoldAtLevel5) name() string { return 'editor::FoldAtLevel_5' }

pub fn (action &FoldAtLevel5) partial_eq(other &FoldAtLevel5) bool { return *action == *other }

pub fn default_fold_at_level5() FoldAtLevel5 { return FoldAtLevel5{} }

pub struct FoldAtLevel6 {
}

pub fn (action &FoldAtLevel6) name() string { return 'editor::FoldAtLevel_6' }

pub fn (action &FoldAtLevel6) partial_eq(other &FoldAtLevel6) bool { return *action == *other }

pub fn default_fold_at_level6() FoldAtLevel6 { return FoldAtLevel6{} }

pub struct FoldAtLevel7 {
}

pub fn (action &FoldAtLevel7) name() string { return 'editor::FoldAtLevel_7' }

pub fn (action &FoldAtLevel7) partial_eq(other &FoldAtLevel7) bool { return *action == *other }

pub fn default_fold_at_level7() FoldAtLevel7 { return FoldAtLevel7{} }

pub struct FoldAtLevel8 {
}

pub fn (action &FoldAtLevel8) name() string { return 'editor::FoldAtLevel_8' }

pub fn (action &FoldAtLevel8) partial_eq(other &FoldAtLevel8) bool { return *action == *other }

pub fn default_fold_at_level8() FoldAtLevel8 { return FoldAtLevel8{} }

pub struct FoldAtLevel9 {
}

pub fn (action &FoldAtLevel9) name() string { return 'editor::FoldAtLevel_9' }

pub fn (action &FoldAtLevel9) partial_eq(other &FoldAtLevel9) bool { return *action == *other }

pub fn default_fold_at_level9() FoldAtLevel9 { return FoldAtLevel9{} }

pub struct FoldAtCurrentIndentationLevel {
}

pub fn (action &FoldAtCurrentIndentationLevel) name() string { return 'editor::FoldAtCurrentIndentationLevel' }

pub fn (action &FoldAtCurrentIndentationLevel) partial_eq(other &FoldAtCurrentIndentationLevel) bool { return *action == *other }

pub fn default_fold_at_current_indentation_level() FoldAtCurrentIndentationLevel { return FoldAtCurrentIndentationLevel{} }

pub struct FoldFunctionBodies {
}

pub fn (action &FoldFunctionBodies) name() string { return 'editor::FoldFunctionBodies' }

pub fn (action &FoldFunctionBodies) partial_eq(other &FoldFunctionBodies) bool { return *action == *other }

pub fn default_fold_function_bodies() FoldFunctionBodies { return FoldFunctionBodies{} }

pub struct FoldRecursive {
}

pub fn (action &FoldRecursive) name() string { return 'editor::FoldRecursive' }

pub fn (action &FoldRecursive) partial_eq(other &FoldRecursive) bool { return *action == *other }

pub fn default_fold_recursive() FoldRecursive { return FoldRecursive{} }

pub struct FoldSelectedRanges {
}

pub fn (action &FoldSelectedRanges) name() string { return 'editor::FoldSelectedRanges' }

pub fn (action &FoldSelectedRanges) partial_eq(other &FoldSelectedRanges) bool { return *action == *other }

pub fn default_fold_selected_ranges() FoldSelectedRanges { return FoldSelectedRanges{} }

pub struct ToggleFocus {
}

pub fn (action &ToggleFocus) name() string { return 'editor::ToggleFocus' }

pub fn (action &ToggleFocus) partial_eq(other &ToggleFocus) bool { return *action == *other }

pub fn default_toggle_focus() ToggleFocus { return ToggleFocus{} }

pub struct ToggleFold {
}

pub fn (action &ToggleFold) name() string { return 'editor::ToggleFold' }

pub fn (action &ToggleFold) partial_eq(other &ToggleFold) bool { return *action == *other }

pub fn default_toggle_fold() ToggleFold { return ToggleFold{} }

pub struct ToggleFoldRecursive {
}

pub fn (action &ToggleFoldRecursive) name() string { return 'editor::ToggleFoldRecursive' }

pub fn (action &ToggleFoldRecursive) partial_eq(other &ToggleFoldRecursive) bool { return *action == *other }

pub fn default_toggle_fold_recursive() ToggleFoldRecursive { return ToggleFoldRecursive{} }

pub struct ToggleFoldAll {
}

pub fn (action &ToggleFoldAll) name() string { return 'editor::ToggleFoldAll' }

pub fn (action &ToggleFoldAll) partial_eq(other &ToggleFoldAll) bool { return *action == *other }

pub fn default_toggle_fold_all() ToggleFoldAll { return ToggleFoldAll{} }

pub struct Format {
}

pub fn (action &Format) name() string { return 'editor::Format' }

pub fn (action &Format) partial_eq(other &Format) bool { return *action == *other }

pub fn default_format() Format { return Format{} }

pub struct FormatSelections {
}

pub fn (action &FormatSelections) name() string { return 'editor::FormatSelections' }

pub fn (action &FormatSelections) partial_eq(other &FormatSelections) bool { return *action == *other }

pub fn default_format_selections() FormatSelections { return FormatSelections{} }

pub struct GoToDeclarationSplit {
}

pub fn (action &GoToDeclarationSplit) name() string { return 'editor::GoToDeclarationSplit' }

pub fn (action &GoToDeclarationSplit) partial_eq(other &GoToDeclarationSplit) bool { return *action == *other }

pub fn default_go_to_declaration_split() GoToDeclarationSplit { return GoToDeclarationSplit{} }

pub struct GoToDefinitionSplit {
}

pub fn (action &GoToDefinitionSplit) name() string { return 'editor::GoToDefinitionSplit' }

pub fn (action &GoToDefinitionSplit) partial_eq(other &GoToDefinitionSplit) bool { return *action == *other }

pub fn default_go_to_definition_split() GoToDefinitionSplit { return GoToDefinitionSplit{} }

pub struct GoToHunk {
}

pub fn (action &GoToHunk) name() string { return 'editor::GoToHunk' }

pub fn (action &GoToHunk) partial_eq(other &GoToHunk) bool { return *action == *other }

pub fn default_go_to_hunk() GoToHunk { return GoToHunk{} }

pub struct GoToPreviousHunk {
}

pub fn (action &GoToPreviousHunk) name() string { return 'editor::GoToPreviousHunk' }

pub fn (action &GoToPreviousHunk) partial_eq(other &GoToPreviousHunk) bool { return *action == *other }

pub fn default_go_to_previous_hunk() GoToPreviousHunk { return GoToPreviousHunk{} }

pub struct GoToImplementationSplit {
}

pub fn (action &GoToImplementationSplit) name() string { return 'editor::GoToImplementationSplit' }

pub fn (action &GoToImplementationSplit) partial_eq(other &GoToImplementationSplit) bool { return *action == *other }

pub fn default_go_to_implementation_split() GoToImplementationSplit { return GoToImplementationSplit{} }

pub struct GoToNextBookmark {
}

pub fn (action &GoToNextBookmark) name() string { return 'editor::GoToNextBookmark' }

pub fn (action &GoToNextBookmark) partial_eq(other &GoToNextBookmark) bool { return *action == *other }

pub fn default_go_to_next_bookmark() GoToNextBookmark { return GoToNextBookmark{} }

pub struct GoToNextChange {
}

pub fn (action &GoToNextChange) name() string { return 'editor::GoToNextChange' }

pub fn (action &GoToNextChange) partial_eq(other &GoToNextChange) bool { return *action == *other }

pub fn default_go_to_next_change() GoToNextChange { return GoToNextChange{} }

pub struct GoToParentModule {
}

pub fn (action &GoToParentModule) name() string { return 'editor::GoToParentModule' }

pub fn (action &GoToParentModule) partial_eq(other &GoToParentModule) bool { return *action == *other }

pub fn default_go_to_parent_module() GoToParentModule { return GoToParentModule{} }

pub struct GoToPreviousBookmark {
}

pub fn (action &GoToPreviousBookmark) name() string { return 'editor::GoToPreviousBookmark' }

pub fn (action &GoToPreviousBookmark) partial_eq(other &GoToPreviousBookmark) bool { return *action == *other }

pub fn default_go_to_previous_bookmark() GoToPreviousBookmark { return GoToPreviousBookmark{} }

pub struct GoToPreviousChange {
}

pub fn (action &GoToPreviousChange) name() string { return 'editor::GoToPreviousChange' }

pub fn (action &GoToPreviousChange) partial_eq(other &GoToPreviousChange) bool { return *action == *other }

pub fn default_go_to_previous_change() GoToPreviousChange { return GoToPreviousChange{} }

pub struct GoToNextSymbol {
}

pub fn (action &GoToNextSymbol) name() string { return 'editor::GoToNextSymbol' }

pub fn (action &GoToNextSymbol) partial_eq(other &GoToNextSymbol) bool { return *action == *other }

pub fn default_go_to_next_symbol() GoToNextSymbol { return GoToNextSymbol{} }

pub struct GoToPreviousSymbol {
}

pub fn (action &GoToPreviousSymbol) name() string { return 'editor::GoToPreviousSymbol' }

pub fn (action &GoToPreviousSymbol) partial_eq(other &GoToPreviousSymbol) bool { return *action == *other }

pub fn default_go_to_previous_symbol() GoToPreviousSymbol { return GoToPreviousSymbol{} }

pub struct GoToNextReference {
}

pub fn (action &GoToNextReference) name() string { return 'editor::GoToNextReference' }

pub fn (action &GoToNextReference) partial_eq(other &GoToNextReference) bool { return *action == *other }

pub fn default_go_to_next_reference() GoToNextReference { return GoToNextReference{} }

pub struct GoToPreviousReference {
}

pub fn (action &GoToPreviousReference) name() string { return 'editor::GoToPreviousReference' }

pub fn (action &GoToPreviousReference) partial_eq(other &GoToPreviousReference) bool { return *action == *other }

pub fn default_go_to_previous_reference() GoToPreviousReference { return GoToPreviousReference{} }

pub struct GoToTypeDefinitionSplit {
}

pub fn (action &GoToTypeDefinitionSplit) name() string { return 'editor::GoToTypeDefinitionSplit' }

pub fn (action &GoToTypeDefinitionSplit) partial_eq(other &GoToTypeDefinitionSplit) bool { return *action == *other }

pub fn default_go_to_type_definition_split() GoToTypeDefinitionSplit { return GoToTypeDefinitionSplit{} }

pub struct GoToNextDocumentHighlight {
}

pub fn (action &GoToNextDocumentHighlight) name() string { return 'editor::GoToNextDocumentHighlight' }

pub fn (action &GoToNextDocumentHighlight) partial_eq(other &GoToNextDocumentHighlight) bool { return *action == *other }

pub fn default_go_to_next_document_highlight() GoToNextDocumentHighlight { return GoToNextDocumentHighlight{} }

pub struct GoToPreviousDocumentHighlight {
}

pub fn (action &GoToPreviousDocumentHighlight) name() string { return 'editor::GoToPreviousDocumentHighlight' }

pub fn (action &GoToPreviousDocumentHighlight) partial_eq(other &GoToPreviousDocumentHighlight) bool { return *action == *other }

pub fn default_go_to_previous_document_highlight() GoToPreviousDocumentHighlight { return GoToPreviousDocumentHighlight{} }

pub struct HalfPageDown {
}

pub fn (action &HalfPageDown) name() string { return 'editor::HalfPageDown' }

pub fn (action &HalfPageDown) partial_eq(other &HalfPageDown) bool { return *action == *other }

pub fn default_half_page_down() HalfPageDown { return HalfPageDown{} }

pub struct HalfPageUp {
}

pub fn (action &HalfPageUp) name() string { return 'editor::HalfPageUp' }

pub fn (action &HalfPageUp) partial_eq(other &HalfPageUp) bool { return *action == *other }

pub fn default_half_page_up() HalfPageUp { return HalfPageUp{} }

pub struct Hover {
}

pub fn (action &Hover) name() string { return 'editor::Hover' }

pub fn (action &Hover) partial_eq(other &Hover) bool { return *action == *other }

pub fn default_hover() Hover { return Hover{} }

pub struct DebuggerHoverExpandSelected {
}

pub fn (action &DebuggerHoverExpandSelected) name() string { return 'editor::DebuggerHoverExpandSelected' }

pub fn (action &DebuggerHoverExpandSelected) partial_eq(other &DebuggerHoverExpandSelected) bool { return *action == *other }

pub fn default_debugger_hover_expand_selected() DebuggerHoverExpandSelected { return DebuggerHoverExpandSelected{} }

pub struct DebuggerHoverCollapseSelected {
}

pub fn (action &DebuggerHoverCollapseSelected) name() string { return 'editor::DebuggerHoverCollapseSelected' }

pub fn (action &DebuggerHoverCollapseSelected) partial_eq(other &DebuggerHoverCollapseSelected) bool { return *action == *other }

pub fn default_debugger_hover_collapse_selected() DebuggerHoverCollapseSelected { return DebuggerHoverCollapseSelected{} }

pub struct DebuggerHoverSelectNext {
}

pub fn (action &DebuggerHoverSelectNext) name() string { return 'editor::DebuggerHoverSelectNext' }

pub fn (action &DebuggerHoverSelectNext) partial_eq(other &DebuggerHoverSelectNext) bool { return *action == *other }

pub fn default_debugger_hover_select_next() DebuggerHoverSelectNext { return DebuggerHoverSelectNext{} }

pub struct DebuggerHoverSelectPrevious {
}

pub fn (action &DebuggerHoverSelectPrevious) name() string { return 'editor::DebuggerHoverSelectPrevious' }

pub fn (action &DebuggerHoverSelectPrevious) partial_eq(other &DebuggerHoverSelectPrevious) bool { return *action == *other }

pub fn default_debugger_hover_select_previous() DebuggerHoverSelectPrevious { return DebuggerHoverSelectPrevious{} }

pub struct Indent {
}

pub fn (action &Indent) name() string { return 'editor::Indent' }

pub fn (action &Indent) partial_eq(other &Indent) bool { return *action == *other }

pub fn default_indent() Indent { return Indent{} }

pub struct InsertUuidV4 {
}

pub fn (action &InsertUuidV4) name() string { return 'editor::InsertUuidV4' }

pub fn (action &InsertUuidV4) partial_eq(other &InsertUuidV4) bool { return *action == *other }

pub fn default_insert_uuid_v4() InsertUuidV4 { return InsertUuidV4{} }

pub struct InsertUuidV7 {
}

pub fn (action &InsertUuidV7) name() string { return 'editor::InsertUuidV7' }

pub fn (action &InsertUuidV7) partial_eq(other &InsertUuidV7) bool { return *action == *other }

pub fn default_insert_uuid_v7() InsertUuidV7 { return InsertUuidV7{} }

pub struct JoinLines {
}

pub fn (action &JoinLines) name() string { return 'editor::JoinLines' }

pub fn (action &JoinLines) partial_eq(other &JoinLines) bool { return *action == *other }

pub fn default_join_lines() JoinLines { return JoinLines{} }

pub struct KillRingCut {
}

pub fn (action &KillRingCut) name() string { return 'editor::KillRingCut' }

pub fn (action &KillRingCut) partial_eq(other &KillRingCut) bool { return *action == *other }

pub fn default_kill_ring_cut() KillRingCut { return KillRingCut{} }

pub struct KillRingYank {
}

pub fn (action &KillRingYank) name() string { return 'editor::KillRingYank' }

pub fn (action &KillRingYank) partial_eq(other &KillRingYank) bool { return *action == *other }

pub fn default_kill_ring_yank() KillRingYank { return KillRingYank{} }

pub struct LineDown {
}

pub fn (action &LineDown) name() string { return 'editor::LineDown' }

pub fn (action &LineDown) partial_eq(other &LineDown) bool { return *action == *other }

pub fn default_line_down() LineDown { return LineDown{} }

pub struct LineUp {
}

pub fn (action &LineUp) name() string { return 'editor::LineUp' }

pub fn (action &LineUp) partial_eq(other &LineUp) bool { return *action == *other }

pub fn default_line_up() LineUp { return LineUp{} }

pub struct MoveLeft {
}

pub fn (action &MoveLeft) name() string { return 'editor::MoveLeft' }

pub fn (action &MoveLeft) partial_eq(other &MoveLeft) bool { return *action == *other }

pub fn default_move_left() MoveLeft { return MoveLeft{} }

pub struct MoveLineDown {
}

pub fn (action &MoveLineDown) name() string { return 'editor::MoveLineDown' }

pub fn (action &MoveLineDown) partial_eq(other &MoveLineDown) bool { return *action == *other }

pub fn default_move_line_down() MoveLineDown { return MoveLineDown{} }

pub struct MoveLineUp {
}

pub fn (action &MoveLineUp) name() string { return 'editor::MoveLineUp' }

pub fn (action &MoveLineUp) partial_eq(other &MoveLineUp) bool { return *action == *other }

pub fn default_move_line_up() MoveLineUp { return MoveLineUp{} }

pub struct MoveRight {
}

pub fn (action &MoveRight) name() string { return 'editor::MoveRight' }

pub fn (action &MoveRight) partial_eq(other &MoveRight) bool { return *action == *other }

pub fn default_move_right() MoveRight { return MoveRight{} }

pub struct MoveToBeginning {
}

pub fn (action &MoveToBeginning) name() string { return 'editor::MoveToBeginning' }

pub fn (action &MoveToBeginning) partial_eq(other &MoveToBeginning) bool { return *action == *other }

pub fn default_move_to_beginning() MoveToBeginning { return MoveToBeginning{} }

pub struct MoveToEnclosingBracket {
}

pub fn (action &MoveToEnclosingBracket) name() string { return 'editor::MoveToEnclosingBracket' }

pub fn (action &MoveToEnclosingBracket) partial_eq(other &MoveToEnclosingBracket) bool { return *action == *other }

pub fn default_move_to_enclosing_bracket() MoveToEnclosingBracket { return MoveToEnclosingBracket{} }

pub struct SelectInsideDelimiters {
}

pub fn (action &SelectInsideDelimiters) name() string { return 'editor::SelectInsideDelimiters' }

pub fn (action &SelectInsideDelimiters) partial_eq(other &SelectInsideDelimiters) bool { return *action == *other }

pub fn default_select_inside_delimiters() SelectInsideDelimiters { return SelectInsideDelimiters{} }

pub struct SelectAroundDelimiters {
}

pub fn (action &SelectAroundDelimiters) name() string { return 'editor::SelectAroundDelimiters' }

pub fn (action &SelectAroundDelimiters) partial_eq(other &SelectAroundDelimiters) bool { return *action == *other }

pub fn default_select_around_delimiters() SelectAroundDelimiters { return SelectAroundDelimiters{} }

pub struct MoveToEnd {
}

pub fn (action &MoveToEnd) name() string { return 'editor::MoveToEnd' }

pub fn (action &MoveToEnd) partial_eq(other &MoveToEnd) bool { return *action == *other }

pub fn default_move_to_end() MoveToEnd { return MoveToEnd{} }

pub struct MoveToEndOfParagraph {
}

pub fn (action &MoveToEndOfParagraph) name() string { return 'editor::MoveToEndOfParagraph' }

pub fn (action &MoveToEndOfParagraph) partial_eq(other &MoveToEndOfParagraph) bool { return *action == *other }

pub fn default_move_to_end_of_paragraph() MoveToEndOfParagraph { return MoveToEndOfParagraph{} }

pub struct MoveToNextCommentParagraph {
}

pub fn (action &MoveToNextCommentParagraph) name() string { return 'editor::MoveToNextCommentParagraph' }

pub fn (action &MoveToNextCommentParagraph) partial_eq(other &MoveToNextCommentParagraph) bool { return *action == *other }

pub fn default_move_to_next_comment_paragraph() MoveToNextCommentParagraph { return MoveToNextCommentParagraph{} }

pub struct MoveToNextSubwordEnd {
}

pub fn (action &MoveToNextSubwordEnd) name() string { return 'editor::MoveToNextSubwordEnd' }

pub fn (action &MoveToNextSubwordEnd) partial_eq(other &MoveToNextSubwordEnd) bool { return *action == *other }

pub fn default_move_to_next_subword_end() MoveToNextSubwordEnd { return MoveToNextSubwordEnd{} }

pub struct MoveToNextWordEnd {
}

pub fn (action &MoveToNextWordEnd) name() string { return 'editor::MoveToNextWordEnd' }

pub fn (action &MoveToNextWordEnd) partial_eq(other &MoveToNextWordEnd) bool { return *action == *other }

pub fn default_move_to_next_word_end() MoveToNextWordEnd { return MoveToNextWordEnd{} }

pub struct MoveToPreviousCommentParagraph {
}

pub fn (action &MoveToPreviousCommentParagraph) name() string { return 'editor::MoveToPreviousCommentParagraph' }

pub fn (action &MoveToPreviousCommentParagraph) partial_eq(other &MoveToPreviousCommentParagraph) bool { return *action == *other }

pub fn default_move_to_previous_comment_paragraph() MoveToPreviousCommentParagraph { return MoveToPreviousCommentParagraph{} }

pub struct MoveToPreviousSubwordStart {
}

pub fn (action &MoveToPreviousSubwordStart) name() string { return 'editor::MoveToPreviousSubwordStart' }

pub fn (action &MoveToPreviousSubwordStart) partial_eq(other &MoveToPreviousSubwordStart) bool { return *action == *other }

pub fn default_move_to_previous_subword_start() MoveToPreviousSubwordStart { return MoveToPreviousSubwordStart{} }

pub struct MoveToPreviousWordStart {
}

pub fn (action &MoveToPreviousWordStart) name() string { return 'editor::MoveToPreviousWordStart' }

pub fn (action &MoveToPreviousWordStart) partial_eq(other &MoveToPreviousWordStart) bool { return *action == *other }

pub fn default_move_to_previous_word_start() MoveToPreviousWordStart { return MoveToPreviousWordStart{} }

pub struct MoveToStartOfParagraph {
}

pub fn (action &MoveToStartOfParagraph) name() string { return 'editor::MoveToStartOfParagraph' }

pub fn (action &MoveToStartOfParagraph) partial_eq(other &MoveToStartOfParagraph) bool { return *action == *other }

pub fn default_move_to_start_of_paragraph() MoveToStartOfParagraph { return MoveToStartOfParagraph{} }

pub struct MoveToStartOfExcerpt {
}

pub fn (action &MoveToStartOfExcerpt) name() string { return 'editor::MoveToStartOfExcerpt' }

pub fn (action &MoveToStartOfExcerpt) partial_eq(other &MoveToStartOfExcerpt) bool { return *action == *other }

pub fn default_move_to_start_of_excerpt() MoveToStartOfExcerpt { return MoveToStartOfExcerpt{} }

pub struct MoveToStartOfNextExcerpt {
}

pub fn (action &MoveToStartOfNextExcerpt) name() string { return 'editor::MoveToStartOfNextExcerpt' }

pub fn (action &MoveToStartOfNextExcerpt) partial_eq(other &MoveToStartOfNextExcerpt) bool { return *action == *other }

pub fn default_move_to_start_of_next_excerpt() MoveToStartOfNextExcerpt { return MoveToStartOfNextExcerpt{} }

pub struct MoveToEndOfExcerpt {
}

pub fn (action &MoveToEndOfExcerpt) name() string { return 'editor::MoveToEndOfExcerpt' }

pub fn (action &MoveToEndOfExcerpt) partial_eq(other &MoveToEndOfExcerpt) bool { return *action == *other }

pub fn default_move_to_end_of_excerpt() MoveToEndOfExcerpt { return MoveToEndOfExcerpt{} }

pub struct MoveToEndOfPreviousExcerpt {
}

pub fn (action &MoveToEndOfPreviousExcerpt) name() string { return 'editor::MoveToEndOfPreviousExcerpt' }

pub fn (action &MoveToEndOfPreviousExcerpt) partial_eq(other &MoveToEndOfPreviousExcerpt) bool { return *action == *other }

pub fn default_move_to_end_of_previous_excerpt() MoveToEndOfPreviousExcerpt { return MoveToEndOfPreviousExcerpt{} }

pub struct MoveToStartOfLargerSyntaxNode {
}

pub fn (action &MoveToStartOfLargerSyntaxNode) name() string { return 'editor::MoveToStartOfLargerSyntaxNode' }

pub fn (action &MoveToStartOfLargerSyntaxNode) partial_eq(other &MoveToStartOfLargerSyntaxNode) bool { return *action == *other }

pub fn default_move_to_start_of_larger_syntax_node() MoveToStartOfLargerSyntaxNode { return MoveToStartOfLargerSyntaxNode{} }

pub struct MoveToEndOfLargerSyntaxNode {
}

pub fn (action &MoveToEndOfLargerSyntaxNode) name() string { return 'editor::MoveToEndOfLargerSyntaxNode' }

pub fn (action &MoveToEndOfLargerSyntaxNode) partial_eq(other &MoveToEndOfLargerSyntaxNode) bool { return *action == *other }

pub fn default_move_to_end_of_larger_syntax_node() MoveToEndOfLargerSyntaxNode { return MoveToEndOfLargerSyntaxNode{} }

pub struct Newline {
}

pub fn (action &Newline) name() string { return 'editor::Newline' }

pub fn (action &Newline) partial_eq(other &Newline) bool { return *action == *other }

pub fn default_newline() Newline { return Newline{} }

pub struct NewlineAbove {
}

pub fn (action &NewlineAbove) name() string { return 'editor::NewlineAbove' }

pub fn (action &NewlineAbove) partial_eq(other &NewlineAbove) bool { return *action == *other }

pub fn default_newline_above() NewlineAbove { return NewlineAbove{} }

pub struct NewlineBelow {
}

pub fn (action &NewlineBelow) name() string { return 'editor::NewlineBelow' }

pub fn (action &NewlineBelow) partial_eq(other &NewlineBelow) bool { return *action == *other }

pub fn default_newline_below() NewlineBelow { return NewlineBelow{} }

pub struct NextEditPrediction {
}

pub fn (action &NextEditPrediction) name() string { return 'editor::NextEditPrediction' }

pub fn (action &NextEditPrediction) partial_eq(other &NextEditPrediction) bool { return *action == *other }

pub fn default_next_edit_prediction() NextEditPrediction { return NextEditPrediction{} }

pub struct NextScreen {
}

pub fn (action &NextScreen) name() string { return 'editor::NextScreen' }

pub fn (action &NextScreen) partial_eq(other &NextScreen) bool { return *action == *other }

pub fn default_next_screen() NextScreen { return NextScreen{} }

pub struct NextSnippetTabstop {
}

pub fn (action &NextSnippetTabstop) name() string { return 'editor::NextSnippetTabstop' }

pub fn (action &NextSnippetTabstop) partial_eq(other &NextSnippetTabstop) bool { return *action == *other }

pub fn default_next_snippet_tabstop() NextSnippetTabstop { return NextSnippetTabstop{} }

pub struct ViewBookmarks {
}

pub fn (action &ViewBookmarks) name() string { return 'editor::ViewBookmarks' }

pub fn (action &ViewBookmarks) partial_eq(other &ViewBookmarks) bool { return *action == *other }

pub fn default_view_bookmarks() ViewBookmarks { return ViewBookmarks{} }

pub struct OpenContextMenu {
}

pub fn (action &OpenContextMenu) name() string { return 'editor::OpenContextMenu' }

pub fn (action &OpenContextMenu) partial_eq(other &OpenContextMenu) bool { return *action == *other }

pub fn default_open_context_menu() OpenContextMenu { return OpenContextMenu{} }

pub struct OpenExcerpts {
}

pub fn (action &OpenExcerpts) name() string { return 'editor::OpenExcerpts' }

pub fn (action &OpenExcerpts) partial_eq(other &OpenExcerpts) bool { return *action == *other }

pub fn default_open_excerpts() OpenExcerpts { return OpenExcerpts{} }

pub struct OpenExcerptsSplit {
}

pub fn (action &OpenExcerptsSplit) name() string { return 'editor::OpenExcerptsSplit' }

pub fn (action &OpenExcerptsSplit) partial_eq(other &OpenExcerptsSplit) bool { return *action == *other }

pub fn default_open_excerpts_split() OpenExcerptsSplit { return OpenExcerptsSplit{} }

pub struct OpenProposedChangesEditor {
}

pub fn (action &OpenProposedChangesEditor) name() string { return 'editor::OpenProposedChangesEditor' }

pub fn (action &OpenProposedChangesEditor) partial_eq(other &OpenProposedChangesEditor) bool { return *action == *other }

pub fn default_open_proposed_changes_editor() OpenProposedChangesEditor { return OpenProposedChangesEditor{} }

pub struct OpenDocs {
}

pub fn (action &OpenDocs) name() string { return 'editor::OpenDocs' }

pub fn (action &OpenDocs) partial_eq(other &OpenDocs) bool { return *action == *other }

pub fn default_open_docs() OpenDocs { return OpenDocs{} }

pub struct OpenPermalinkToLine {
}

pub fn (action &OpenPermalinkToLine) name() string { return 'editor::OpenPermalinkToLine' }

pub fn (action &OpenPermalinkToLine) partial_eq(other &OpenPermalinkToLine) bool { return *action == *other }

pub fn default_open_permalink_to_line() OpenPermalinkToLine { return OpenPermalinkToLine{} }

pub struct OpenSelectedFilename {
}

pub fn (action &OpenSelectedFilename) name() string { return 'editor::OpenSelectedFilename' }

pub fn (action &OpenSelectedFilename) partial_eq(other &OpenSelectedFilename) bool { return *action == *other }

pub fn default_open_selected_filename() OpenSelectedFilename { return OpenSelectedFilename{} }

pub struct OpenSelectionsInMultibuffer {
}

pub fn (action &OpenSelectionsInMultibuffer) name() string { return 'editor::OpenSelectionsInMultibuffer' }

pub fn (action &OpenSelectionsInMultibuffer) partial_eq(other &OpenSelectionsInMultibuffer) bool { return *action == *other }

pub fn default_open_selections_in_multibuffer() OpenSelectionsInMultibuffer { return OpenSelectionsInMultibuffer{} }

pub struct OpenUrl {
}

pub fn (action &OpenUrl) name() string { return 'editor::OpenUrl' }

pub fn (action &OpenUrl) partial_eq(other &OpenUrl) bool { return *action == *other }

pub fn default_open_url() OpenUrl { return OpenUrl{} }

pub struct OrganizeImports {
}

pub fn (action &OrganizeImports) name() string { return 'editor::OrganizeImports' }

pub fn (action &OrganizeImports) partial_eq(other &OrganizeImports) bool { return *action == *other }

pub fn default_organize_imports() OrganizeImports { return OrganizeImports{} }

pub struct Outdent {
}

pub fn (action &Outdent) name() string { return 'editor::Outdent' }

pub fn (action &Outdent) partial_eq(other &Outdent) bool { return *action == *other }

pub fn default_outdent() Outdent { return Outdent{} }

pub struct AutoIndent {
}

pub fn (action &AutoIndent) name() string { return 'editor::AutoIndent' }

pub fn (action &AutoIndent) partial_eq(other &AutoIndent) bool { return *action == *other }

pub fn default_auto_indent() AutoIndent { return AutoIndent{} }

pub struct PageDown {
}

pub fn (action &PageDown) name() string { return 'editor::PageDown' }

pub fn (action &PageDown) partial_eq(other &PageDown) bool { return *action == *other }

pub fn default_page_down() PageDown { return PageDown{} }

pub struct PageUp {
}

pub fn (action &PageUp) name() string { return 'editor::PageUp' }

pub fn (action &PageUp) partial_eq(other &PageUp) bool { return *action == *other }

pub fn default_page_up() PageUp { return PageUp{} }

pub struct Paste {
}

pub fn (action &Paste) name() string { return 'editor::Paste' }

pub fn (action &Paste) partial_eq(other &Paste) bool { return *action == *other }

pub fn default_paste() Paste { return Paste{} }

pub struct PreviousEditPrediction {
}

pub fn (action &PreviousEditPrediction) name() string { return 'editor::PreviousEditPrediction' }

pub fn (action &PreviousEditPrediction) partial_eq(other &PreviousEditPrediction) bool { return *action == *other }

pub fn default_previous_edit_prediction() PreviousEditPrediction { return PreviousEditPrediction{} }

pub struct PreviousSnippetTabstop {
}

pub fn (action &PreviousSnippetTabstop) name() string { return 'editor::PreviousSnippetTabstop' }

pub fn (action &PreviousSnippetTabstop) partial_eq(other &PreviousSnippetTabstop) bool { return *action == *other }

pub fn default_previous_snippet_tabstop() PreviousSnippetTabstop { return PreviousSnippetTabstop{} }

pub struct Redo {
}

pub fn (action &Redo) name() string { return 'editor::Redo' }

pub fn (action &Redo) partial_eq(other &Redo) bool { return *action == *other }

pub fn default_redo() Redo { return Redo{} }

pub struct RedoSelection {
}

pub fn (action &RedoSelection) name() string { return 'editor::RedoSelection' }

pub fn (action &RedoSelection) partial_eq(other &RedoSelection) bool { return *action == *other }

pub fn default_redo_selection() RedoSelection { return RedoSelection{} }

pub struct Rename {
}

pub fn (action &Rename) name() string { return 'editor::Rename' }

pub fn (action &Rename) partial_eq(other &Rename) bool { return *action == *other }

pub fn default_rename() Rename { return Rename{} }

pub struct RestartLanguageServer {
}

pub fn (action &RestartLanguageServer) name() string { return 'editor::RestartLanguageServer' }

pub fn (action &RestartLanguageServer) partial_eq(other &RestartLanguageServer) bool { return *action == *other }

pub fn default_restart_language_server() RestartLanguageServer { return RestartLanguageServer{} }

pub struct ReverseLines {
}

pub fn (action &ReverseLines) name() string { return 'editor::ReverseLines' }

pub fn (action &ReverseLines) partial_eq(other &ReverseLines) bool { return *action == *other }

pub fn default_reverse_lines() ReverseLines { return ReverseLines{} }

pub struct ReloadFile {
}

pub fn (action &ReloadFile) name() string { return 'editor::ReloadFile' }

pub fn (action &ReloadFile) partial_eq(other &ReloadFile) bool { return *action == *other }

pub fn default_reload_file() ReloadFile { return ReloadFile{} }

pub struct Rewrap {
}

pub fn (action &Rewrap) name() string { return 'editor::Rewrap' }

pub fn (action &Rewrap) partial_eq(other &Rewrap) bool { return *action == *other }

pub fn default_rewrap() Rewrap { return Rewrap{} }

pub struct RotateSelectionsBackward {
}

pub fn (action &RotateSelectionsBackward) name() string { return 'editor::RotateSelectionsBackward' }

pub fn (action &RotateSelectionsBackward) partial_eq(other &RotateSelectionsBackward) bool { return *action == *other }

pub fn default_rotate_selections_backward() RotateSelectionsBackward { return RotateSelectionsBackward{} }

pub struct RotateSelectionsForward {
}

pub fn (action &RotateSelectionsForward) name() string { return 'editor::RotateSelectionsForward' }

pub fn (action &RotateSelectionsForward) partial_eq(other &RotateSelectionsForward) bool { return *action == *other }

pub fn default_rotate_selections_forward() RotateSelectionsForward { return RotateSelectionsForward{} }

pub struct RunFlycheck {
}

pub fn (action &RunFlycheck) name() string { return 'editor::RunFlycheck' }

pub fn (action &RunFlycheck) partial_eq(other &RunFlycheck) bool { return *action == *other }

pub fn default_run_flycheck() RunFlycheck { return RunFlycheck{} }

pub struct ScrollCursorBottom {
}

pub fn (action &ScrollCursorBottom) name() string { return 'editor::ScrollCursorBottom' }

pub fn (action &ScrollCursorBottom) partial_eq(other &ScrollCursorBottom) bool { return *action == *other }

pub fn default_scroll_cursor_bottom() ScrollCursorBottom { return ScrollCursorBottom{} }

pub struct ScrollCursorCenter {
}

pub fn (action &ScrollCursorCenter) name() string { return 'editor::ScrollCursorCenter' }

pub fn (action &ScrollCursorCenter) partial_eq(other &ScrollCursorCenter) bool { return *action == *other }

pub fn default_scroll_cursor_center() ScrollCursorCenter { return ScrollCursorCenter{} }

pub struct ScrollCursorCenterTopBottom {
}

pub fn (action &ScrollCursorCenterTopBottom) name() string { return 'editor::ScrollCursorCenterTopBottom' }

pub fn (action &ScrollCursorCenterTopBottom) partial_eq(other &ScrollCursorCenterTopBottom) bool { return *action == *other }

pub fn default_scroll_cursor_center_top_bottom() ScrollCursorCenterTopBottom { return ScrollCursorCenterTopBottom{} }

pub struct ScrollCursorTop {
}

pub fn (action &ScrollCursorTop) name() string { return 'editor::ScrollCursorTop' }

pub fn (action &ScrollCursorTop) partial_eq(other &ScrollCursorTop) bool { return *action == *other }

pub fn default_scroll_cursor_top() ScrollCursorTop { return ScrollCursorTop{} }

pub struct SelectAll {
}

pub fn (action &SelectAll) name() string { return 'editor::SelectAll' }

pub fn (action &SelectAll) partial_eq(other &SelectAll) bool { return *action == *other }

pub fn default_select_all() SelectAll { return SelectAll{} }

pub struct SelectAllMatches {
}

pub fn (action &SelectAllMatches) name() string { return 'editor::SelectAllMatches' }

pub fn (action &SelectAllMatches) partial_eq(other &SelectAllMatches) bool { return *action == *other }

pub fn default_select_all_matches() SelectAllMatches { return SelectAllMatches{} }

pub struct SelectToStartOfExcerpt {
}

pub fn (action &SelectToStartOfExcerpt) name() string { return 'editor::SelectToStartOfExcerpt' }

pub fn (action &SelectToStartOfExcerpt) partial_eq(other &SelectToStartOfExcerpt) bool { return *action == *other }

pub fn default_select_to_start_of_excerpt() SelectToStartOfExcerpt { return SelectToStartOfExcerpt{} }

pub struct SelectToStartOfNextExcerpt {
}

pub fn (action &SelectToStartOfNextExcerpt) name() string { return 'editor::SelectToStartOfNextExcerpt' }

pub fn (action &SelectToStartOfNextExcerpt) partial_eq(other &SelectToStartOfNextExcerpt) bool { return *action == *other }

pub fn default_select_to_start_of_next_excerpt() SelectToStartOfNextExcerpt { return SelectToStartOfNextExcerpt{} }

pub struct SelectToEndOfExcerpt {
}

pub fn (action &SelectToEndOfExcerpt) name() string { return 'editor::SelectToEndOfExcerpt' }

pub fn (action &SelectToEndOfExcerpt) partial_eq(other &SelectToEndOfExcerpt) bool { return *action == *other }

pub fn default_select_to_end_of_excerpt() SelectToEndOfExcerpt { return SelectToEndOfExcerpt{} }

pub struct SelectToEndOfPreviousExcerpt {
}

pub fn (action &SelectToEndOfPreviousExcerpt) name() string { return 'editor::SelectToEndOfPreviousExcerpt' }

pub fn (action &SelectToEndOfPreviousExcerpt) partial_eq(other &SelectToEndOfPreviousExcerpt) bool { return *action == *other }

pub fn default_select_to_end_of_previous_excerpt() SelectToEndOfPreviousExcerpt { return SelectToEndOfPreviousExcerpt{} }

pub struct SelectDown {
}

pub fn (action &SelectDown) name() string { return 'editor::SelectDown' }

pub fn (action &SelectDown) partial_eq(other &SelectDown) bool { return *action == *other }

pub fn default_select_down() SelectDown { return SelectDown{} }

pub struct SelectEnclosingSymbol {
}

pub fn (action &SelectEnclosingSymbol) name() string { return 'editor::SelectEnclosingSymbol' }

pub fn (action &SelectEnclosingSymbol) partial_eq(other &SelectEnclosingSymbol) bool { return *action == *other }

pub fn default_select_enclosing_symbol() SelectEnclosingSymbol { return SelectEnclosingSymbol{} }

pub struct SelectToStartOfLargerSyntaxNode {
}

pub fn (action &SelectToStartOfLargerSyntaxNode) name() string { return 'editor::SelectToStartOfLargerSyntaxNode' }

pub fn (action &SelectToStartOfLargerSyntaxNode) partial_eq(other &SelectToStartOfLargerSyntaxNode) bool { return *action == *other }

pub fn default_select_to_start_of_larger_syntax_node() SelectToStartOfLargerSyntaxNode { return SelectToStartOfLargerSyntaxNode{} }

pub struct SelectToEndOfLargerSyntaxNode {
}

pub fn (action &SelectToEndOfLargerSyntaxNode) name() string { return 'editor::SelectToEndOfLargerSyntaxNode' }

pub fn (action &SelectToEndOfLargerSyntaxNode) partial_eq(other &SelectToEndOfLargerSyntaxNode) bool { return *action == *other }

pub fn default_select_to_end_of_larger_syntax_node() SelectToEndOfLargerSyntaxNode { return SelectToEndOfLargerSyntaxNode{} }

pub struct SelectLargerSyntaxNode {
}

pub fn (action &SelectLargerSyntaxNode) name() string { return 'editor::SelectLargerSyntaxNode' }

pub fn (action &SelectLargerSyntaxNode) partial_eq(other &SelectLargerSyntaxNode) bool { return *action == *other }

pub fn default_select_larger_syntax_node() SelectLargerSyntaxNode { return SelectLargerSyntaxNode{} }

pub struct SelectNextSyntaxNode {
}

pub fn (action &SelectNextSyntaxNode) name() string { return 'editor::SelectNextSyntaxNode' }

pub fn (action &SelectNextSyntaxNode) partial_eq(other &SelectNextSyntaxNode) bool { return *action == *other }

pub fn default_select_next_syntax_node() SelectNextSyntaxNode { return SelectNextSyntaxNode{} }

pub struct SelectPreviousSyntaxNode {
}

pub fn (action &SelectPreviousSyntaxNode) name() string { return 'editor::SelectPreviousSyntaxNode' }

pub fn (action &SelectPreviousSyntaxNode) partial_eq(other &SelectPreviousSyntaxNode) bool { return *action == *other }

pub fn default_select_previous_syntax_node() SelectPreviousSyntaxNode { return SelectPreviousSyntaxNode{} }

pub struct SelectLeft {
}

pub fn (action &SelectLeft) name() string { return 'editor::SelectLeft' }

pub fn (action &SelectLeft) partial_eq(other &SelectLeft) bool { return *action == *other }

pub fn default_select_left() SelectLeft { return SelectLeft{} }

pub struct SelectLine {
}

pub fn (action &SelectLine) name() string { return 'editor::SelectLine' }

pub fn (action &SelectLine) partial_eq(other &SelectLine) bool { return *action == *other }

pub fn default_select_line() SelectLine { return SelectLine{} }

pub struct SelectPageDown {
}

pub fn (action &SelectPageDown) name() string { return 'editor::SelectPageDown' }

pub fn (action &SelectPageDown) partial_eq(other &SelectPageDown) bool { return *action == *other }

pub fn default_select_page_down() SelectPageDown { return SelectPageDown{} }

pub struct SelectPageUp {
}

pub fn (action &SelectPageUp) name() string { return 'editor::SelectPageUp' }

pub fn (action &SelectPageUp) partial_eq(other &SelectPageUp) bool { return *action == *other }

pub fn default_select_page_up() SelectPageUp { return SelectPageUp{} }

pub struct SelectRight {
}

pub fn (action &SelectRight) name() string { return 'editor::SelectRight' }

pub fn (action &SelectRight) partial_eq(other &SelectRight) bool { return *action == *other }

pub fn default_select_right() SelectRight { return SelectRight{} }

pub struct SelectSmallerSyntaxNode {
}

pub fn (action &SelectSmallerSyntaxNode) name() string { return 'editor::SelectSmallerSyntaxNode' }

pub fn (action &SelectSmallerSyntaxNode) partial_eq(other &SelectSmallerSyntaxNode) bool { return *action == *other }

pub fn default_select_smaller_syntax_node() SelectSmallerSyntaxNode { return SelectSmallerSyntaxNode{} }

pub struct SelectToBeginning {
}

pub fn (action &SelectToBeginning) name() string { return 'editor::SelectToBeginning' }

pub fn (action &SelectToBeginning) partial_eq(other &SelectToBeginning) bool { return *action == *other }

pub fn default_select_to_beginning() SelectToBeginning { return SelectToBeginning{} }

pub struct SelectToEnd {
}

pub fn (action &SelectToEnd) name() string { return 'editor::SelectToEnd' }

pub fn (action &SelectToEnd) partial_eq(other &SelectToEnd) bool { return *action == *other }

pub fn default_select_to_end() SelectToEnd { return SelectToEnd{} }

pub struct SelectToEndOfParagraph {
}

pub fn (action &SelectToEndOfParagraph) name() string { return 'editor::SelectToEndOfParagraph' }

pub fn (action &SelectToEndOfParagraph) partial_eq(other &SelectToEndOfParagraph) bool { return *action == *other }

pub fn default_select_to_end_of_paragraph() SelectToEndOfParagraph { return SelectToEndOfParagraph{} }

pub struct SelectToNextSubwordEnd {
}

pub fn (action &SelectToNextSubwordEnd) name() string { return 'editor::SelectToNextSubwordEnd' }

pub fn (action &SelectToNextSubwordEnd) partial_eq(other &SelectToNextSubwordEnd) bool { return *action == *other }

pub fn default_select_to_next_subword_end() SelectToNextSubwordEnd { return SelectToNextSubwordEnd{} }

pub struct SelectToNextWordEnd {
}

pub fn (action &SelectToNextWordEnd) name() string { return 'editor::SelectToNextWordEnd' }

pub fn (action &SelectToNextWordEnd) partial_eq(other &SelectToNextWordEnd) bool { return *action == *other }

pub fn default_select_to_next_word_end() SelectToNextWordEnd { return SelectToNextWordEnd{} }

pub struct SelectToPreviousSubwordStart {
}

pub fn (action &SelectToPreviousSubwordStart) name() string { return 'editor::SelectToPreviousSubwordStart' }

pub fn (action &SelectToPreviousSubwordStart) partial_eq(other &SelectToPreviousSubwordStart) bool { return *action == *other }

pub fn default_select_to_previous_subword_start() SelectToPreviousSubwordStart { return SelectToPreviousSubwordStart{} }

pub struct SelectToPreviousWordStart {
}

pub fn (action &SelectToPreviousWordStart) name() string { return 'editor::SelectToPreviousWordStart' }

pub fn (action &SelectToPreviousWordStart) partial_eq(other &SelectToPreviousWordStart) bool { return *action == *other }

pub fn default_select_to_previous_word_start() SelectToPreviousWordStart { return SelectToPreviousWordStart{} }

pub struct SelectToStartOfParagraph {
}

pub fn (action &SelectToStartOfParagraph) name() string { return 'editor::SelectToStartOfParagraph' }

pub fn (action &SelectToStartOfParagraph) partial_eq(other &SelectToStartOfParagraph) bool { return *action == *other }

pub fn default_select_to_start_of_paragraph() SelectToStartOfParagraph { return SelectToStartOfParagraph{} }

pub struct SelectUp {
}

pub fn (action &SelectUp) name() string { return 'editor::SelectUp' }

pub fn (action &SelectUp) partial_eq(other &SelectUp) bool { return *action == *other }

pub fn default_select_up() SelectUp { return SelectUp{} }

pub struct ShowCompletions {
}

pub fn (action &ShowCompletions) name() string { return 'editor::ShowCompletions' }

pub fn (action &ShowCompletions) partial_eq(other &ShowCompletions) bool { return *action == *other }

pub fn default_show_completions() ShowCompletions { return ShowCompletions{} }

pub struct ShowCharacterPalette {
}

pub fn (action &ShowCharacterPalette) name() string { return 'editor::ShowCharacterPalette' }

pub fn (action &ShowCharacterPalette) partial_eq(other &ShowCharacterPalette) bool { return *action == *other }

pub fn default_show_character_palette() ShowCharacterPalette { return ShowCharacterPalette{} }

pub struct ShowEditPrediction {
}

pub fn (action &ShowEditPrediction) name() string { return 'editor::ShowEditPrediction' }

pub fn (action &ShowEditPrediction) partial_eq(other &ShowEditPrediction) bool { return *action == *other }

pub fn default_show_edit_prediction() ShowEditPrediction { return ShowEditPrediction{} }

pub struct ShowSignatureHelp {
}

pub fn (action &ShowSignatureHelp) name() string { return 'editor::ShowSignatureHelp' }

pub fn (action &ShowSignatureHelp) partial_eq(other &ShowSignatureHelp) bool { return *action == *other }

pub fn default_show_signature_help() ShowSignatureHelp { return ShowSignatureHelp{} }

pub struct ShowWordCompletions {
}

pub fn (action &ShowWordCompletions) name() string { return 'editor::ShowWordCompletions' }

pub fn (action &ShowWordCompletions) partial_eq(other &ShowWordCompletions) bool { return *action == *other }

pub fn default_show_word_completions() ShowWordCompletions { return ShowWordCompletions{} }

pub struct ShuffleLines {
}

pub fn (action &ShuffleLines) name() string { return 'editor::ShuffleLines' }

pub fn (action &ShuffleLines) partial_eq(other &ShuffleLines) bool { return *action == *other }

pub fn default_shuffle_lines() ShuffleLines { return ShuffleLines{} }

pub struct SignatureHelpNext {
}

pub fn (action &SignatureHelpNext) name() string { return 'editor::SignatureHelpNext' }

pub fn (action &SignatureHelpNext) partial_eq(other &SignatureHelpNext) bool { return *action == *other }

pub fn default_signature_help_next() SignatureHelpNext { return SignatureHelpNext{} }

pub struct SignatureHelpPrevious {
}

pub fn (action &SignatureHelpPrevious) name() string { return 'editor::SignatureHelpPrevious' }

pub fn (action &SignatureHelpPrevious) partial_eq(other &SignatureHelpPrevious) bool { return *action == *other }

pub fn default_signature_help_previous() SignatureHelpPrevious { return SignatureHelpPrevious{} }

pub struct SortLinesByLength {
}

pub fn (action &SortLinesByLength) name() string { return 'editor::SortLinesByLength' }

pub fn (action &SortLinesByLength) partial_eq(other &SortLinesByLength) bool { return *action == *other }

pub fn default_sort_lines_by_length() SortLinesByLength { return SortLinesByLength{} }

pub struct SortLinesCaseInsensitive {
}

pub fn (action &SortLinesCaseInsensitive) name() string { return 'editor::SortLinesCaseInsensitive' }

pub fn (action &SortLinesCaseInsensitive) partial_eq(other &SortLinesCaseInsensitive) bool { return *action == *other }

pub fn default_sort_lines_case_insensitive() SortLinesCaseInsensitive { return SortLinesCaseInsensitive{} }

pub struct SortLinesCaseSensitive {
}

pub fn (action &SortLinesCaseSensitive) name() string { return 'editor::SortLinesCaseSensitive' }

pub fn (action &SortLinesCaseSensitive) partial_eq(other &SortLinesCaseSensitive) bool { return *action == *other }

pub fn default_sort_lines_case_sensitive() SortLinesCaseSensitive { return SortLinesCaseSensitive{} }

pub struct StopLanguageServer {
}

pub fn (action &StopLanguageServer) name() string { return 'editor::StopLanguageServer' }

pub fn (action &StopLanguageServer) partial_eq(other &StopLanguageServer) bool { return *action == *other }

pub fn default_stop_language_server() StopLanguageServer { return StopLanguageServer{} }

pub struct SwitchSourceHeader {
}

pub fn (action &SwitchSourceHeader) name() string { return 'editor::SwitchSourceHeader' }

pub fn (action &SwitchSourceHeader) partial_eq(other &SwitchSourceHeader) bool { return *action == *other }

pub fn default_switch_source_header() SwitchSourceHeader { return SwitchSourceHeader{} }

pub struct Tab {
}

pub fn (action &Tab) name() string { return 'editor::Tab' }

pub fn (action &Tab) partial_eq(other &Tab) bool { return *action == *other }

pub fn default_tab() Tab { return Tab{} }

pub struct Backtab {
}

pub fn (action &Backtab) name() string { return 'editor::Backtab' }

pub fn (action &Backtab) partial_eq(other &Backtab) bool { return *action == *other }

pub fn default_backtab() Backtab { return Backtab{} }

pub struct ToggleBookmark {
}

pub fn (action &ToggleBookmark) name() string { return 'editor::ToggleBookmark' }

pub fn (action &ToggleBookmark) partial_eq(other &ToggleBookmark) bool { return *action == *other }

pub fn default_toggle_bookmark() ToggleBookmark { return ToggleBookmark{} }

pub struct ToggleBookmarkWithLabel {
}

pub fn (action &ToggleBookmarkWithLabel) name() string { return 'editor::ToggleBookmarkWithLabel' }

pub fn (action &ToggleBookmarkWithLabel) partial_eq(other &ToggleBookmarkWithLabel) bool { return *action == *other }

pub fn default_toggle_bookmark_with_label() ToggleBookmarkWithLabel { return ToggleBookmarkWithLabel{} }

pub struct EditBookmark {
}

pub fn (action &EditBookmark) name() string { return 'editor::EditBookmark' }

pub fn (action &EditBookmark) partial_eq(other &EditBookmark) bool { return *action == *other }

pub fn default_edit_bookmark() EditBookmark { return EditBookmark{} }

pub struct ToggleBreakpoint {
}

pub fn (action &ToggleBreakpoint) name() string { return 'editor::ToggleBreakpoint' }

pub fn (action &ToggleBreakpoint) partial_eq(other &ToggleBreakpoint) bool { return *action == *other }

pub fn default_toggle_breakpoint() ToggleBreakpoint { return ToggleBreakpoint{} }

pub struct ToggleCase {
}

pub fn (action &ToggleCase) name() string { return 'editor::ToggleCase' }

pub fn (action &ToggleCase) partial_eq(other &ToggleCase) bool { return *action == *other }

pub fn default_toggle_case() ToggleCase { return ToggleCase{} }

pub struct DisableBreakpoint {
}

pub fn (action &DisableBreakpoint) name() string { return 'editor::DisableBreakpoint' }

pub fn (action &DisableBreakpoint) partial_eq(other &DisableBreakpoint) bool { return *action == *other }

pub fn default_disable_breakpoint() DisableBreakpoint { return DisableBreakpoint{} }

pub struct EnableBreakpoint {
}

pub fn (action &EnableBreakpoint) name() string { return 'editor::EnableBreakpoint' }

pub fn (action &EnableBreakpoint) partial_eq(other &EnableBreakpoint) bool { return *action == *other }

pub fn default_enable_breakpoint() EnableBreakpoint { return EnableBreakpoint{} }

pub struct EditLogBreakpoint {
}

pub fn (action &EditLogBreakpoint) name() string { return 'editor::EditLogBreakpoint' }

pub fn (action &EditLogBreakpoint) partial_eq(other &EditLogBreakpoint) bool { return *action == *other }

pub fn default_edit_log_breakpoint() EditLogBreakpoint { return EditLogBreakpoint{} }

pub struct ToggleAutoSignatureHelp {
}

pub fn (action &ToggleAutoSignatureHelp) name() string { return 'editor::ToggleAutoSignatureHelp' }

pub fn (action &ToggleAutoSignatureHelp) partial_eq(other &ToggleAutoSignatureHelp) bool { return *action == *other }

pub fn default_toggle_auto_signature_help() ToggleAutoSignatureHelp { return ToggleAutoSignatureHelp{} }

pub struct ToggleGitBlameInline {
}

pub fn (action &ToggleGitBlameInline) name() string { return 'editor::ToggleGitBlameInline' }

pub fn (action &ToggleGitBlameInline) partial_eq(other &ToggleGitBlameInline) bool { return *action == *other }

pub fn default_toggle_git_blame_inline() ToggleGitBlameInline { return ToggleGitBlameInline{} }

pub struct OpenGitBlameCommit {
}

pub fn (action &OpenGitBlameCommit) name() string { return 'editor::OpenGitBlameCommit' }

pub fn (action &OpenGitBlameCommit) partial_eq(other &OpenGitBlameCommit) bool { return *action == *other }

pub fn default_open_git_blame_commit() OpenGitBlameCommit { return OpenGitBlameCommit{} }

pub struct BlameRevision {
}

pub fn (action &BlameRevision) name() string { return 'editor::BlameRevision' }

pub fn (action &BlameRevision) partial_eq(other &BlameRevision) bool { return *action == *other }

pub fn default_blame_revision() BlameRevision { return BlameRevision{} }

pub struct BlamePreviousRevision {
}

pub fn (action &BlamePreviousRevision) name() string { return 'editor::BlamePreviousRevision' }

pub fn (action &BlamePreviousRevision) partial_eq(other &BlamePreviousRevision) bool { return *action == *other }

pub fn default_blame_previous_revision() BlamePreviousRevision { return BlamePreviousRevision{} }

pub struct ToggleDiagnostics {
}

pub fn (action &ToggleDiagnostics) name() string { return 'editor::ToggleDiagnostics' }

pub fn (action &ToggleDiagnostics) partial_eq(other &ToggleDiagnostics) bool { return *action == *other }

pub fn default_toggle_diagnostics() ToggleDiagnostics { return ToggleDiagnostics{} }

pub struct ToggleIndentGuides {
}

pub fn (action &ToggleIndentGuides) name() string { return 'editor::ToggleIndentGuides' }

pub fn (action &ToggleIndentGuides) partial_eq(other &ToggleIndentGuides) bool { return *action == *other }

pub fn default_toggle_indent_guides() ToggleIndentGuides { return ToggleIndentGuides{} }

pub struct ToggleInlayHints {
}

pub fn (action &ToggleInlayHints) name() string { return 'editor::ToggleInlayHints' }

pub fn (action &ToggleInlayHints) partial_eq(other &ToggleInlayHints) bool { return *action == *other }

pub fn default_toggle_inlay_hints() ToggleInlayHints { return ToggleInlayHints{} }

pub struct ToggleCodeLens {
}

pub fn (action &ToggleCodeLens) name() string { return 'editor::ToggleCodeLens' }

pub fn (action &ToggleCodeLens) partial_eq(other &ToggleCodeLens) bool { return *action == *other }

pub fn default_toggle_code_lens() ToggleCodeLens { return ToggleCodeLens{} }

pub struct ToggleSemanticHighlights {
}

pub fn (action &ToggleSemanticHighlights) name() string { return 'editor::ToggleSemanticHighlights' }

pub fn (action &ToggleSemanticHighlights) partial_eq(other &ToggleSemanticHighlights) bool { return *action == *other }

pub fn default_toggle_semantic_highlights() ToggleSemanticHighlights { return ToggleSemanticHighlights{} }

pub struct ToggleInlineValues {
}

pub fn (action &ToggleInlineValues) name() string { return 'editor::ToggleInlineValues' }

pub fn (action &ToggleInlineValues) partial_eq(other &ToggleInlineValues) bool { return *action == *other }

pub fn default_toggle_inline_values() ToggleInlineValues { return ToggleInlineValues{} }

pub struct ToggleInlineDiagnostics {
}

pub fn (action &ToggleInlineDiagnostics) name() string { return 'editor::ToggleInlineDiagnostics' }

pub fn (action &ToggleInlineDiagnostics) partial_eq(other &ToggleInlineDiagnostics) bool { return *action == *other }

pub fn default_toggle_inline_diagnostics() ToggleInlineDiagnostics { return ToggleInlineDiagnostics{} }

pub struct ToggleEditPrediction {
}

pub fn (action &ToggleEditPrediction) name() string { return 'editor::ToggleEditPrediction' }

pub fn (action &ToggleEditPrediction) partial_eq(other &ToggleEditPrediction) bool { return *action == *other }

pub fn default_toggle_edit_prediction() ToggleEditPrediction { return ToggleEditPrediction{} }

pub struct ToggleLineNumbers {
}

pub fn (action &ToggleLineNumbers) name() string { return 'editor::ToggleLineNumbers' }

pub fn (action &ToggleLineNumbers) partial_eq(other &ToggleLineNumbers) bool { return *action == *other }

pub fn default_toggle_line_numbers() ToggleLineNumbers { return ToggleLineNumbers{} }

pub struct ToggleMinimap {
}

pub fn (action &ToggleMinimap) name() string { return 'editor::ToggleMinimap' }

pub fn (action &ToggleMinimap) partial_eq(other &ToggleMinimap) bool { return *action == *other }

pub fn default_toggle_minimap() ToggleMinimap { return ToggleMinimap{} }

pub struct SwapSelectionEnds {
}

pub fn (action &SwapSelectionEnds) name() string { return 'editor::SwapSelectionEnds' }

pub fn (action &SwapSelectionEnds) partial_eq(other &SwapSelectionEnds) bool { return *action == *other }

pub fn default_swap_selection_ends() SwapSelectionEnds { return SwapSelectionEnds{} }

pub struct SetMark {
}

pub fn (action &SetMark) name() string { return 'editor::SetMark' }

pub fn (action &SetMark) partial_eq(other &SetMark) bool { return *action == *other }

pub fn default_set_mark() SetMark { return SetMark{} }

pub struct ToggleRelativeLineNumbers {
}

pub fn (action &ToggleRelativeLineNumbers) name() string { return 'editor::ToggleRelativeLineNumbers' }

pub fn (action &ToggleRelativeLineNumbers) partial_eq(other &ToggleRelativeLineNumbers) bool { return *action == *other }

pub fn default_toggle_relative_line_numbers() ToggleRelativeLineNumbers { return ToggleRelativeLineNumbers{} }

pub struct ToggleSelectedDiffHunks {
}

pub fn (action &ToggleSelectedDiffHunks) name() string { return 'editor::ToggleSelectedDiffHunks' }

pub fn (action &ToggleSelectedDiffHunks) partial_eq(other &ToggleSelectedDiffHunks) bool { return *action == *other }

pub fn default_toggle_selected_diff_hunks() ToggleSelectedDiffHunks { return ToggleSelectedDiffHunks{} }

pub struct SubmitDiffReviewComment {
}

pub fn (action &SubmitDiffReviewComment) name() string { return 'editor::SubmitDiffReviewComment' }

pub fn (action &SubmitDiffReviewComment) partial_eq(other &SubmitDiffReviewComment) bool { return *action == *other }

pub fn default_submit_diff_review_comment() SubmitDiffReviewComment { return SubmitDiffReviewComment{} }

pub struct ToggleReviewCommentsExpanded {
}

pub fn (action &ToggleReviewCommentsExpanded) name() string { return 'editor::ToggleReviewCommentsExpanded' }

pub fn (action &ToggleReviewCommentsExpanded) partial_eq(other &ToggleReviewCommentsExpanded) bool { return *action == *other }

pub fn default_toggle_review_comments_expanded() ToggleReviewCommentsExpanded { return ToggleReviewCommentsExpanded{} }

pub struct SendReviewToAgent {
}

pub fn (action &SendReviewToAgent) name() string { return 'editor::SendReviewToAgent' }

pub fn (action &SendReviewToAgent) partial_eq(other &SendReviewToAgent) bool { return *action == *other }

pub fn default_send_review_to_agent() SendReviewToAgent { return SendReviewToAgent{} }

pub struct ToggleSelectionMenu {
}

pub fn (action &ToggleSelectionMenu) name() string { return 'editor::ToggleSelectionMenu' }

pub fn (action &ToggleSelectionMenu) partial_eq(other &ToggleSelectionMenu) bool { return *action == *other }

pub fn default_toggle_selection_menu() ToggleSelectionMenu { return ToggleSelectionMenu{} }

pub struct ToggleSoftWrap {
}

pub fn (action &ToggleSoftWrap) name() string { return 'editor::ToggleSoftWrap' }

pub fn (action &ToggleSoftWrap) partial_eq(other &ToggleSoftWrap) bool { return *action == *other }

pub fn default_toggle_soft_wrap() ToggleSoftWrap { return ToggleSoftWrap{} }

pub struct ToggleTabBar {
}

pub fn (action &ToggleTabBar) name() string { return 'editor::ToggleTabBar' }

pub fn (action &ToggleTabBar) partial_eq(other &ToggleTabBar) bool { return *action == *other }

pub fn default_toggle_tab_bar() ToggleTabBar { return ToggleTabBar{} }

pub struct Transpose {
}

pub fn (action &Transpose) name() string { return 'editor::Transpose' }

pub fn (action &Transpose) partial_eq(other &Transpose) bool { return *action == *other }

pub fn default_transpose() Transpose { return Transpose{} }

pub struct Undo {
}

pub fn (action &Undo) name() string { return 'editor::Undo' }

pub fn (action &Undo) partial_eq(other &Undo) bool { return *action == *other }

pub fn default_undo() Undo { return Undo{} }

pub struct UndoSelection {
}

pub fn (action &UndoSelection) name() string { return 'editor::UndoSelection' }

pub fn (action &UndoSelection) partial_eq(other &UndoSelection) bool { return *action == *other }

pub fn default_undo_selection() UndoSelection { return UndoSelection{} }

pub struct UnfoldAll {
}

pub fn (action &UnfoldAll) name() string { return 'editor::UnfoldAll' }

pub fn (action &UnfoldAll) partial_eq(other &UnfoldAll) bool { return *action == *other }

pub fn default_unfold_all() UnfoldAll { return UnfoldAll{} }

pub struct UnfoldLines {
}

pub fn (action &UnfoldLines) name() string { return 'editor::UnfoldLines' }

pub fn (action &UnfoldLines) partial_eq(other &UnfoldLines) bool { return *action == *other }

pub fn default_unfold_lines() UnfoldLines { return UnfoldLines{} }

pub struct UnfoldRecursive {
}

pub fn (action &UnfoldRecursive) name() string { return 'editor::UnfoldRecursive' }

pub fn (action &UnfoldRecursive) partial_eq(other &UnfoldRecursive) bool { return *action == *other }

pub fn default_unfold_recursive() UnfoldRecursive { return UnfoldRecursive{} }

pub struct UniqueLinesCaseInsensitive {
}

pub fn (action &UniqueLinesCaseInsensitive) name() string { return 'editor::UniqueLinesCaseInsensitive' }

pub fn (action &UniqueLinesCaseInsensitive) partial_eq(other &UniqueLinesCaseInsensitive) bool { return *action == *other }

pub fn default_unique_lines_case_insensitive() UniqueLinesCaseInsensitive { return UniqueLinesCaseInsensitive{} }

pub struct UniqueLinesCaseSensitive {
}

pub fn (action &UniqueLinesCaseSensitive) name() string { return 'editor::UniqueLinesCaseSensitive' }

pub fn (action &UniqueLinesCaseSensitive) partial_eq(other &UniqueLinesCaseSensitive) bool { return *action == *other }

pub fn default_unique_lines_case_sensitive() UniqueLinesCaseSensitive { return UniqueLinesCaseSensitive{} }

pub struct UnwrapSyntaxNode {
}

pub fn (action &UnwrapSyntaxNode) name() string { return 'editor::UnwrapSyntaxNode' }

pub fn (action &UnwrapSyntaxNode) partial_eq(other &UnwrapSyntaxNode) bool { return *action == *other }

pub fn default_unwrap_syntax_node() UnwrapSyntaxNode { return UnwrapSyntaxNode{} }

pub struct WrapSelectionsInTag {
}

pub fn (action &WrapSelectionsInTag) name() string { return 'editor::WrapSelectionsInTag' }

pub fn (action &WrapSelectionsInTag) partial_eq(other &WrapSelectionsInTag) bool { return *action == *other }

pub fn default_wrap_selections_in_tag() WrapSelectionsInTag { return WrapSelectionsInTag{} }

pub struct WrapWithAbbreviation {
}

pub fn (action &WrapWithAbbreviation) name() string { return 'editor::WrapWithAbbreviation' }

pub fn (action &WrapWithAbbreviation) partial_eq(other &WrapWithAbbreviation) bool { return *action == *other }

pub fn default_wrap_with_abbreviation() WrapWithAbbreviation { return WrapWithAbbreviation{} }

pub struct AlignSelections {
}

pub fn (action &AlignSelections) name() string { return 'editor::AlignSelections' }

pub fn (action &AlignSelections) partial_eq(other &AlignSelections) bool { return *action == *other }

pub fn default_align_selections() AlignSelections { return AlignSelections{} }

pub struct SaveLocation {
}

pub fn (action &SaveLocation) name() string { return 'editor::SaveLocation' }

pub fn (action &SaveLocation) partial_eq(other &SaveLocation) bool { return *action == *other }

pub fn default_save_location() SaveLocation { return SaveLocation{} }

pub struct ToggleBreadcrumb {
}

pub fn (action &ToggleBreadcrumb) name() string { return 'editor::ToggleBreadcrumb' }

pub fn (action &ToggleBreadcrumb) partial_eq(other &ToggleBreadcrumb) bool { return *action == *other }

pub fn default_toggle_breadcrumb() ToggleBreadcrumb { return ToggleBreadcrumb{} }

pub fn default_toggle_comments() ToggleComments { return ToggleComments{advance_downwards: false, ignore_indent: false, comment_empty_lines: true} }

pub fn default_find_all_references() FindAllReferences { return FindAllReferences{always_open_multibuffer: true, open_results_in: none} }
