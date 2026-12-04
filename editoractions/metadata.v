// SPDX-License-Identifier: GPL-3.0-or-later
module editoractions

// Action macro expansion: names, aliases, registration, docs and serde field rules.
pub fn all_action_definitions() []ActionDefinition {
	return [
		ActionDefinition{
			kind: .select_next
			rust_type: 'SelectNext'
			name: 'editor::SelectNext'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Selects the next occurrence of the current selection.'
			fields: [
				ActionField{name: 'replace_newest', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .select_previous
			rust_type: 'SelectPrevious'
			name: 'editor::SelectPrevious'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Selects the previous occurrence of the current selection.'
			fields: [
				ActionField{name: 'replace_newest', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .move_to_beginning_of_line
			rust_type: 'MoveToBeginningOfLine'
			name: 'editor::MoveToBeginningOfLine'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Moves the cursor to the beginning of the current line.'
			fields: [
				ActionField{name: 'stop_at_soft_wraps', kind: .boolean, default_json: 'true', skipped: false}
				ActionField{name: 'stop_at_indent', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .select_to_beginning_of_line
			rust_type: 'SelectToBeginningOfLine'
			name: 'editor::SelectToBeginningOfLine'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Selects from the cursor to the beginning of the current line.'
			fields: [
				ActionField{name: 'stop_at_soft_wraps', kind: .boolean, default_json: 'false', skipped: false}
				ActionField{name: 'stop_at_indent', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .delete_to_beginning_of_line
			rust_type: 'DeleteToBeginningOfLine'
			name: 'editor::DeleteToBeginningOfLine'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Deletes from the cursor to the beginning of the current line.'
			fields: [
				ActionField{name: 'stop_at_indent', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .move_page_up
			rust_type: 'MovePageUp'
			name: 'editor::MovePageUp'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Moves the cursor up by one page.'
			fields: [
				ActionField{name: 'center_cursor', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .move_page_down
			rust_type: 'MovePageDown'
			name: 'editor::MovePageDown'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Moves the cursor down by one page.'
			fields: [
				ActionField{name: 'center_cursor', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .move_to_end_of_line
			rust_type: 'MoveToEndOfLine'
			name: 'editor::MoveToEndOfLine'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Moves the cursor to the end of the current line.'
			fields: [
				ActionField{name: 'stop_at_soft_wraps', kind: .boolean, default_json: 'true', skipped: false}
			]
		}
		ActionDefinition{
			kind: .select_to_end_of_line
			rust_type: 'SelectToEndOfLine'
			name: 'editor::SelectToEndOfLine'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Selects from the cursor to the end of the current line.'
			fields: [
				ActionField{name: 'stop_at_soft_wraps', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .toggle_code_actions
			rust_type: 'ToggleCodeActions'
			name: 'editor::ToggleCodeActions'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Toggles the display of available code actions at the cursor position.'
			fields: [
				ActionField{name: 'deployed_from', kind: .native_only, default_json: 'null', skipped: true}
				ActionField{name: 'quick_launch', kind: .boolean, default_json: 'false', skipped: true}
			]
		}
		ActionDefinition{
			kind: .confirm_completion
			rust_type: 'ConfirmCompletion'
			name: 'editor::ConfirmCompletion'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Confirms and accepts the currently selected completion suggestion.'
			fields: [
				ActionField{name: 'item_ix', kind: .optional_uint64, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .compose_completion
			rust_type: 'ComposeCompletion'
			name: 'editor::ComposeCompletion'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Composes multiple completion suggestions into a single completion.'
			fields: [
				ActionField{name: 'item_ix', kind: .optional_uint64, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .confirm_code_action
			rust_type: 'ConfirmCodeAction'
			name: 'editor::ConfirmCodeAction'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Confirms and applies the currently selected code action.'
			fields: [
				ActionField{name: 'item_ix', kind: .optional_uint64, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .toggle_comments
			rust_type: 'ToggleComments'
			name: 'editor::ToggleComments'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Toggles comment markers for the selected lines.'
			fields: [
				ActionField{name: 'advance_downwards', kind: .boolean, default_json: 'false', skipped: false}
				ActionField{name: 'ignore_indent', kind: .boolean, default_json: 'false', skipped: false}
				ActionField{name: 'comment_empty_lines', kind: .boolean, default_json: 'true', skipped: false}
			]
		}
		ActionDefinition{
			kind: .toggle_block_comments
			rust_type: 'ToggleBlockComments'
			name: 'editor::ToggleBlockComments'
			registered: true
			json: true
			deny: true
			shape: .unit
			documentation: 'Toggles block comment markers for the selected text.'
		}
		ActionDefinition{
			kind: .move_up_by_lines
			rust_type: 'MoveUpByLines'
			name: 'editor::MoveUpByLines'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Moves the cursor up by a specified number of lines.'
			fields: [
				ActionField{name: 'lines', kind: .uint32, default_json: '0', skipped: false}
			]
		}
		ActionDefinition{
			kind: .move_down_by_lines
			rust_type: 'MoveDownByLines'
			name: 'editor::MoveDownByLines'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Moves the cursor down by a specified number of lines.'
			fields: [
				ActionField{name: 'lines', kind: .uint32, default_json: '0', skipped: false}
			]
		}
		ActionDefinition{
			kind: .select_up_by_lines
			rust_type: 'SelectUpByLines'
			name: 'editor::SelectUpByLines'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Extends selection up by a specified number of lines.'
			fields: [
				ActionField{name: 'lines', kind: .uint32, default_json: '0', skipped: false}
			]
		}
		ActionDefinition{
			kind: .select_down_by_lines
			rust_type: 'SelectDownByLines'
			name: 'editor::SelectDownByLines'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Extends selection down by a specified number of lines.'
			fields: [
				ActionField{name: 'lines', kind: .uint32, default_json: '0', skipped: false}
			]
		}
		ActionDefinition{
			kind: .expand_excerpts
			rust_type: 'ExpandExcerpts'
			name: 'editor::ExpandExcerpts'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Expands all excerpts with selections.'
			fields: [
				ActionField{name: 'lines', kind: .uint32, default_json: '0', skipped: false}
			]
		}
		ActionDefinition{
			kind: .expand_excerpts_up
			rust_type: 'ExpandExcerptsUp'
			name: 'editor::ExpandExcerptsUp'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Expands excerpts above the current position.'
			fields: [
				ActionField{name: 'lines', kind: .uint32, default_json: '0', skipped: false}
			]
		}
		ActionDefinition{
			kind: .expand_excerpts_down
			rust_type: 'ExpandExcerptsDown'
			name: 'editor::ExpandExcerptsDown'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Expands excerpts below the current position.'
			fields: [
				ActionField{name: 'lines', kind: .uint32, default_json: '0', skipped: false}
			]
		}
		ActionDefinition{
			kind: .handle_input
			rust_type: 'HandleInput'
			name: 'editor::HandleInput'
			registered: true
			json: true
			deny: false
			shape: .newtype
			documentation: 'Handles text input in the editor.'
			fields: [
				ActionField{name: 'value', kind: .text, default_json: '', skipped: false}
			]
		}
		ActionDefinition{
			kind: .delete_to_next_word_end
			rust_type: 'DeleteToNextWordEnd'
			name: 'editor::DeleteToNextWordEnd'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Deletes from the cursor to the end of the next word.\nStops before the end of the next word, if whitespace sequences of length >= 2 are encountered.'
			fields: [
				ActionField{name: 'ignore_newlines', kind: .boolean, default_json: 'false', skipped: false}
				ActionField{name: 'ignore_brackets', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .delete_to_previous_word_start
			rust_type: 'DeleteToPreviousWordStart'
			name: 'editor::DeleteToPreviousWordStart'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Deletes from the cursor to the start of the previous word.\nStops before the start of the previous word, if whitespace sequences of length >= 2 are encountered.'
			fields: [
				ActionField{name: 'ignore_newlines', kind: .boolean, default_json: 'false', skipped: false}
				ActionField{name: 'ignore_brackets', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .delete_to_next_subword_end
			rust_type: 'DeleteToNextSubwordEnd'
			name: 'editor::DeleteToNextSubwordEnd'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Deletes from the cursor to the end of the next subword.\nStops before the end of the next subword, if whitespace sequences of length >= 2 are encountered.'
			fields: [
				ActionField{name: 'ignore_newlines', kind: .boolean, default_json: 'false', skipped: false}
				ActionField{name: 'ignore_brackets', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .delete_to_previous_subword_start
			rust_type: 'DeleteToPreviousSubwordStart'
			name: 'editor::DeleteToPreviousSubwordStart'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Deletes from the cursor to the start of the previous subword.\nStops before the start of the previous subword, if whitespace sequences of length >= 2 are encountered.'
			fields: [
				ActionField{name: 'ignore_newlines', kind: .boolean, default_json: 'false', skipped: false}
				ActionField{name: 'ignore_brackets', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .cut_to_end_of_line
			rust_type: 'CutToEndOfLine'
			name: 'editor::CutToEndOfLine'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Cuts from cursor to end of line.'
			fields: [
				ActionField{name: 'stop_at_newlines', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .fold_at_level
			rust_type: 'FoldAtLevel'
			name: 'editor::FoldAtLevel'
			registered: true
			json: true
			deny: false
			shape: .newtype
			documentation: 'Folds all code blocks at the specified indentation level.'
			fields: [
				ActionField{name: 'value', kind: .uint32, default_json: '', skipped: false}
			]
		}
		ActionDefinition{
			kind: .spawn_nearest_task
			rust_type: 'SpawnNearestTask'
			name: 'editor::SpawnNearestTask'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Spawns the nearest available task from the current cursor position.'
			fields: [
				ActionField{name: 'reveal', kind: .reveal, default_json: '"always"', skipped: false}
			]
		}
		ActionDefinition{
			kind: .diff_clipboard_with_selection_data
			rust_type: 'DiffClipboardWithSelectionData'
			name: 'DiffClipboardWithSelectionData'
			registered: false
			json: false
			deny: false
			shape: .record
			documentation: ''
			fields: [
				ActionField{name: 'clipboard_text', kind: .text, default_json: '', skipped: false}
				ActionField{name: 'editor', kind: .native_only, default_json: '', skipped: false}
			]
		}
		ActionDefinition{
			kind: .split_selection_into_lines
			rust_type: 'SplitSelectionIntoLines'
			name: 'editor::SplitSelectionIntoLines'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Splits selection into individual lines.'
			fields: [
				ActionField{name: 'keep_selections', kind: .boolean, default_json: 'false', skipped: false}
			]
		}
		ActionDefinition{
			kind: .go_to_diagnostic
			rust_type: 'GoToDiagnostic'
			name: 'editor::GoToDiagnostic'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Expands the diagnostic under the cursor, if any, in case diagnostics are not\nyet active. Otherwise, goes to the next diagnostic in the file.'
			fields: [
				ActionField{name: 'severity', kind: .severity, default_json: '{"min":"hint","max":"error"}', skipped: false}
			]
		}
		ActionDefinition{
			kind: .go_to_previous_diagnostic
			rust_type: 'GoToPreviousDiagnostic'
			name: 'editor::GoToPreviousDiagnostic'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Expands the diagnostic under the cursor, if any, in case diagnostics are not\nyet active. Otherwise, goes to the previous diagnostic in the file.'
			fields: [
				ActionField{name: 'severity', kind: .severity, default_json: '{"min":"hint","max":"error"}', skipped: false}
			]
		}
		ActionDefinition{
			kind: .add_selection_above
			rust_type: 'AddSelectionAbove'
			name: 'editor::AddSelectionAbove'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Adds a cursor above the current selection.'
			fields: [
				ActionField{name: 'skip_soft_wrap', kind: .boolean, default_json: 'true', skipped: false}
			]
		}
		ActionDefinition{
			kind: .add_selection_below
			rust_type: 'AddSelectionBelow'
			name: 'editor::AddSelectionBelow'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Adds a cursor below the current selection.'
			fields: [
				ActionField{name: 'skip_soft_wrap', kind: .boolean, default_json: 'true', skipped: false}
			]
		}
		ActionDefinition{
			kind: .insert_snippet
			rust_type: 'InsertSnippet'
			name: 'editor::InsertSnippet'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Inserts a snippet at the cursor.'
			fields: [
				ActionField{name: 'language', kind: .optional_text, default_json: 'null', skipped: false}
				ActionField{name: 'name', kind: .optional_text, default_json: 'null', skipped: false}
				ActionField{name: 'snippet', kind: .optional_text, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .go_to_definition
			rust_type: 'GoToDefinition'
			name: 'editor::GoToDefinition'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Goes to the definition of the symbol at cursor.'
			fields: [
				ActionField{name: 'open_results_in', kind: .optional_results, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .go_to_declaration
			rust_type: 'GoToDeclaration'
			name: 'editor::GoToDeclaration'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Goes to the declaration of the symbol at cursor.'
			fields: [
				ActionField{name: 'open_results_in', kind: .optional_results, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .go_to_implementation
			rust_type: 'GoToImplementation'
			name: 'editor::GoToImplementation'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Goes to the implementation of the symbol at cursor.'
			fields: [
				ActionField{name: 'open_results_in', kind: .optional_results, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .go_to_type_definition
			rust_type: 'GoToTypeDefinition'
			name: 'editor::GoToTypeDefinition'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Goes to the type definition of the symbol at cursor.'
			fields: [
				ActionField{name: 'open_results_in', kind: .optional_results, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .find_all_references
			rust_type: 'FindAllReferences'
			name: 'editor::FindAllReferences'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Finds all references to the symbol at cursor.'
			fields: [
				ActionField{name: 'always_open_multibuffer', kind: .boolean, default_json: 'true', skipped: false}
				ActionField{name: 'open_results_in', kind: .optional_results, default_json: 'null', skipped: false}
			]
		}
		ActionDefinition{
			kind: .edit_review_comment
			rust_type: 'EditReviewComment'
			name: 'editor::EditReviewComment'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Edits a stored review comment inline.'
			fields: [
				ActionField{name: 'id', kind: .uint64, default_json: '', skipped: false}
			]
		}
		ActionDefinition{
			kind: .delete_review_comment
			rust_type: 'DeleteReviewComment'
			name: 'editor::DeleteReviewComment'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Deletes a stored review comment.'
			fields: [
				ActionField{name: 'id', kind: .uint64, default_json: '', skipped: false}
			]
		}
		ActionDefinition{
			kind: .confirm_edit_review_comment
			rust_type: 'ConfirmEditReviewComment'
			name: 'editor::ConfirmEditReviewComment'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Confirms an inline edit of a review comment.'
			fields: [
				ActionField{name: 'id', kind: .uint64, default_json: '', skipped: false}
			]
		}
		ActionDefinition{
			kind: .cancel_edit_review_comment
			rust_type: 'CancelEditReviewComment'
			name: 'editor::CancelEditReviewComment'
			registered: true
			json: true
			deny: true
			shape: .record
			documentation: 'Cancels an inline edit of a review comment.'
			fields: [
				ActionField{name: 'id', kind: .uint64, default_json: '', skipped: false}
			]
		}
		ActionDefinition{
			kind: .run_to_cursor
			rust_type: 'RunToCursor'
			name: 'debugger::RunToCursor'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Runs program execution to the current cursor position.'
		}
		ActionDefinition{
			kind: .evaluate_selected_text
			rust_type: 'EvaluateSelectedText'
			name: 'debugger::EvaluateSelectedText'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Evaluates the selected text in the debugger context.'
		}
		ActionDefinition{
			kind: .toggle_go_to_line
			rust_type: 'ToggleGoToLine'
			name: 'go_to_line::Toggle'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles the go to line dialog.'
		}
		ActionDefinition{
			kind: .toggle_block_quote
			rust_type: 'ToggleBlockQuote'
			name: 'markdown::ToggleBlockQuote'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles a block quote (`> `) prefix on the selected lines (or the\ncurrent line) while in Markdown files.'
		}
		ActionDefinition{
			kind: .accept_edit_prediction
			rust_type: 'AcceptEditPrediction'
			name: 'editor::AcceptEditPrediction'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Accepts the full edit prediction.'
		}
		ActionDefinition{
			kind: .accept_inlay_hint
			rust_type: 'AcceptInlayHint'
			name: 'editor::AcceptInlayHint'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Amends the editor text with hint\'s edit (if sent).'
		}
		ActionDefinition{
			kind: .accept_next_word_edit_prediction
			rust_type: 'AcceptNextWordEditPrediction'
			name: 'editor::AcceptNextWordEditPrediction'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Accepts a partial edit prediction.'
			aliases: ['editor::AcceptPartialCopilotSuggestion']
		}
		ActionDefinition{
			kind: .accept_next_line_edit_prediction
			rust_type: 'AcceptNextLineEditPrediction'
			name: 'editor::AcceptNextLineEditPrediction'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: ''
		}
		ActionDefinition{
			kind: .apply_all_diff_hunks
			rust_type: 'ApplyAllDiffHunks'
			name: 'editor::ApplyAllDiffHunks'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Applies all diff hunks in the editor.'
		}
		ActionDefinition{
			kind: .apply_diff_hunk
			rust_type: 'ApplyDiffHunk'
			name: 'editor::ApplyDiffHunk'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Applies the diff hunk at the current position.'
		}
		ActionDefinition{
			kind: .backspace
			rust_type: 'Backspace'
			name: 'editor::Backspace'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Deletes the character before the cursor.'
		}
		ActionDefinition{
			kind: .blame_hover
			rust_type: 'BlameHover'
			name: 'editor::BlameHover'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Shows git blame information for the current line.'
		}
		ActionDefinition{
			kind: .cancel
			rust_type: 'Cancel'
			name: 'editor::Cancel'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Cancels the current operation.'
		}
		ActionDefinition{
			kind: .cancel_flycheck
			rust_type: 'CancelFlycheck'
			name: 'editor::CancelFlycheck'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Cancels the running flycheck operation.'
		}
		ActionDefinition{
			kind: .cancel_language_server_work
			rust_type: 'CancelLanguageServerWork'
			name: 'editor::CancelLanguageServerWork'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Cancels pending language server work.'
		}
		ActionDefinition{
			kind: .clear_flycheck
			rust_type: 'ClearFlycheck'
			name: 'editor::ClearFlycheck'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Clears flycheck results.'
		}
		ActionDefinition{
			kind: .confirm_rename
			rust_type: 'ConfirmRename'
			name: 'editor::ConfirmRename'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Confirms the rename operation.'
		}
		ActionDefinition{
			kind: .confirm_completion_insert
			rust_type: 'ConfirmCompletionInsert'
			name: 'editor::ConfirmCompletionInsert'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Confirms completion by inserting at cursor.'
		}
		ActionDefinition{
			kind: .confirm_completion_replace
			rust_type: 'ConfirmCompletionReplace'
			name: 'editor::ConfirmCompletionReplace'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Confirms completion by replacing existing text.'
		}
		ActionDefinition{
			kind: .context_menu_first
			rust_type: 'ContextMenuFirst'
			name: 'editor::ContextMenuFirst'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Navigates to the first item in the context menu.'
		}
		ActionDefinition{
			kind: .context_menu_last
			rust_type: 'ContextMenuLast'
			name: 'editor::ContextMenuLast'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Navigates to the last item in the context menu.'
		}
		ActionDefinition{
			kind: .context_menu_next
			rust_type: 'ContextMenuNext'
			name: 'editor::ContextMenuNext'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Navigates to the next item in the context menu.'
		}
		ActionDefinition{
			kind: .context_menu_previous
			rust_type: 'ContextMenuPrevious'
			name: 'editor::ContextMenuPrevious'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Navigates to the previous item in the context menu.'
		}
		ActionDefinition{
			kind: .convert_indentation_to_spaces
			rust_type: 'ConvertIndentationToSpaces'
			name: 'editor::ConvertIndentationToSpaces'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts indentation from tabs to spaces.'
		}
		ActionDefinition{
			kind: .convert_indentation_to_tabs
			rust_type: 'ConvertIndentationToTabs'
			name: 'editor::ConvertIndentationToTabs'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts indentation from spaces to tabs.'
		}
		ActionDefinition{
			kind: .convert_to_kebab_case
			rust_type: 'ConvertToKebabCase'
			name: 'editor::ConvertToKebabCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts selected text to kebab-case.'
		}
		ActionDefinition{
			kind: .convert_to_lower_camel_case
			rust_type: 'ConvertToLowerCamelCase'
			name: 'editor::ConvertToLowerCamelCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts selected text to lowerCamelCase.'
		}
		ActionDefinition{
			kind: .convert_to_lower_case
			rust_type: 'ConvertToLowerCase'
			name: 'editor::ConvertToLowerCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts selected text to lowercase.'
		}
		ActionDefinition{
			kind: .convert_to_opposite_case
			rust_type: 'ConvertToOppositeCase'
			name: 'editor::ConvertToOppositeCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles the case of selected text.'
		}
		ActionDefinition{
			kind: .convert_to_sentence_case
			rust_type: 'ConvertToSentenceCase'
			name: 'editor::ConvertToSentenceCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts selected text to sentence case.'
		}
		ActionDefinition{
			kind: .convert_to_snake_case
			rust_type: 'ConvertToSnakeCase'
			name: 'editor::ConvertToSnakeCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts selected text to snake_case.'
		}
		ActionDefinition{
			kind: .convert_to_title_case
			rust_type: 'ConvertToTitleCase'
			name: 'editor::ConvertToTitleCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts selected text to Title Case.'
		}
		ActionDefinition{
			kind: .convert_to_upper_camel_case
			rust_type: 'ConvertToUpperCamelCase'
			name: 'editor::ConvertToUpperCamelCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts selected text to UpperCamelCase.'
		}
		ActionDefinition{
			kind: .convert_to_upper_case
			rust_type: 'ConvertToUpperCase'
			name: 'editor::ConvertToUpperCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Converts selected text to UPPERCASE.'
		}
		ActionDefinition{
			kind: .convert_to_rot13
			rust_type: 'ConvertToRot13'
			name: 'editor::ConvertToRot13'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Applies ROT13 cipher to selected text.'
		}
		ActionDefinition{
			kind: .convert_to_rot47
			rust_type: 'ConvertToRot47'
			name: 'editor::ConvertToRot47'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Applies ROT47 cipher to selected text.'
		}
		ActionDefinition{
			kind: .convert_to_base64
			rust_type: 'ConvertToBase64'
			name: 'editor::ConvertToBase64'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Base64-encodes the selected text or word under cursor.'
		}
		ActionDefinition{
			kind: .convert_from_base64
			rust_type: 'ConvertFromBase64'
			name: 'editor::ConvertFromBase64'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Base64-decodes the selected text or word under cursor.'
		}
		ActionDefinition{
			kind: .copy
			rust_type: 'Copy'
			name: 'editor::Copy'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Copies selected text to the clipboard.'
		}
		ActionDefinition{
			kind: .copy_and_trim
			rust_type: 'CopyAndTrim'
			name: 'editor::CopyAndTrim'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Copies selected text to the clipboard with leading/trailing whitespace trimmed.'
		}
		ActionDefinition{
			kind: .copy_file_location
			rust_type: 'CopyFileLocation'
			name: 'editor::CopyFileLocation'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Copies the current file location to the clipboard.'
		}
		ActionDefinition{
			kind: .copy_highlight_json
			rust_type: 'CopyHighlightJson'
			name: 'editor::CopyHighlightJson'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Copies the highlighted text as JSON.'
		}
		ActionDefinition{
			kind: .copy_file_name
			rust_type: 'CopyFileName'
			name: 'editor::CopyFileName'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Copies the current file name to the clipboard.'
		}
		ActionDefinition{
			kind: .copy_file_name_without_extension
			rust_type: 'CopyFileNameWithoutExtension'
			name: 'editor::CopyFileNameWithoutExtension'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Copies the file name without extension to the clipboard.'
		}
		ActionDefinition{
			kind: .copy_permalink_to_line
			rust_type: 'CopyPermalinkToLine'
			name: 'editor::CopyPermalinkToLine'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Copies a permalink to the current line or selection.'
		}
		ActionDefinition{
			kind: .cut
			rust_type: 'Cut'
			name: 'editor::Cut'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Cuts selected text to the clipboard.'
		}
		ActionDefinition{
			kind: .delete
			rust_type: 'Delete'
			name: 'editor::Delete'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Deletes the character after the cursor.'
		}
		ActionDefinition{
			kind: .delete_line
			rust_type: 'DeleteLine'
			name: 'editor::DeleteLine'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Deletes the current line.'
		}
		ActionDefinition{
			kind: .delete_to_end_of_line
			rust_type: 'DeleteToEndOfLine'
			name: 'editor::DeleteToEndOfLine'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Deletes from cursor to end of line.'
		}
		ActionDefinition{
			kind: .diff_clipboard_with_selection
			rust_type: 'DiffClipboardWithSelection'
			name: 'editor::DiffClipboardWithSelection'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Diffs the text stored in the clipboard against the current selection.'
		}
		ActionDefinition{
			kind: .display_cursor_names
			rust_type: 'DisplayCursorNames'
			name: 'editor::DisplayCursorNames'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Displays names of all active cursors.'
		}
		ActionDefinition{
			kind: .duplicate_line_down
			rust_type: 'DuplicateLineDown'
			name: 'editor::DuplicateLineDown'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Duplicates the current line below.'
		}
		ActionDefinition{
			kind: .duplicate_line_up
			rust_type: 'DuplicateLineUp'
			name: 'editor::DuplicateLineUp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Duplicates the current line above.'
		}
		ActionDefinition{
			kind: .duplicate_selection
			rust_type: 'DuplicateSelection'
			name: 'editor::DuplicateSelection'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Duplicates the current selection.'
		}
		ActionDefinition{
			kind: .expand_all_diff_hunks
			rust_type: 'ExpandAllDiffHunks'
			name: 'editor::ExpandAllDiffHunks'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Expands all diff hunks in the editor.'
			aliases: ['editor::ExpandAllHunkDiffs']
		}
		ActionDefinition{
			kind: .collapse_all_diff_hunks
			rust_type: 'CollapseAllDiffHunks'
			name: 'editor::CollapseAllDiffHunks'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Collapses all diff hunks in the editor.'
		}
		ActionDefinition{
			kind: .toggle_all_diff_hunks
			rust_type: 'ToggleAllDiffHunks'
			name: 'editor::ToggleAllDiffHunks'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles all diff hunks in the editor. Collapses all hunks if any are\ncurrently expanded, otherwise expands all hunks.'
		}
		ActionDefinition{
			kind: .expand_macro_recursively
			rust_type: 'ExpandMacroRecursively'
			name: 'editor::ExpandMacroRecursively'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Expands macros recursively at cursor position.'
		}
		ActionDefinition{
			kind: .find_next_match
			rust_type: 'FindNextMatch'
			name: 'editor::FindNextMatch'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Finds the next match in the search.'
		}
		ActionDefinition{
			kind: .find_previous_match
			rust_type: 'FindPreviousMatch'
			name: 'editor::FindPreviousMatch'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Finds the previous match in the search.'
		}
		ActionDefinition{
			kind: .fold
			rust_type: 'Fold'
			name: 'editor::Fold'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds the current code block.'
		}
		ActionDefinition{
			kind: .fold_all
			rust_type: 'FoldAll'
			name: 'editor::FoldAll'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all foldable regions in the editor.'
		}
		ActionDefinition{
			kind: .fold_at_level1
			rust_type: 'FoldAtLevel1'
			name: 'editor::FoldAtLevel_1'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 1.'
		}
		ActionDefinition{
			kind: .fold_at_level2
			rust_type: 'FoldAtLevel2'
			name: 'editor::FoldAtLevel_2'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 2.'
		}
		ActionDefinition{
			kind: .fold_at_level3
			rust_type: 'FoldAtLevel3'
			name: 'editor::FoldAtLevel_3'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 3.'
		}
		ActionDefinition{
			kind: .fold_at_level4
			rust_type: 'FoldAtLevel4'
			name: 'editor::FoldAtLevel_4'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 4.'
		}
		ActionDefinition{
			kind: .fold_at_level5
			rust_type: 'FoldAtLevel5'
			name: 'editor::FoldAtLevel_5'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 5.'
		}
		ActionDefinition{
			kind: .fold_at_level6
			rust_type: 'FoldAtLevel6'
			name: 'editor::FoldAtLevel_6'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 6.'
		}
		ActionDefinition{
			kind: .fold_at_level7
			rust_type: 'FoldAtLevel7'
			name: 'editor::FoldAtLevel_7'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 7.'
		}
		ActionDefinition{
			kind: .fold_at_level8
			rust_type: 'FoldAtLevel8'
			name: 'editor::FoldAtLevel_8'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 8.'
		}
		ActionDefinition{
			kind: .fold_at_level9
			rust_type: 'FoldAtLevel9'
			name: 'editor::FoldAtLevel_9'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at indentation level 9.'
		}
		ActionDefinition{
			kind: .fold_at_current_indentation_level
			rust_type: 'FoldAtCurrentIndentationLevel'
			name: 'editor::FoldAtCurrentIndentationLevel'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all code blocks at the same indentation level of the current\nline.'
		}
		ActionDefinition{
			kind: .fold_function_bodies
			rust_type: 'FoldFunctionBodies'
			name: 'editor::FoldFunctionBodies'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds all function bodies in the editor.'
		}
		ActionDefinition{
			kind: .fold_recursive
			rust_type: 'FoldRecursive'
			name: 'editor::FoldRecursive'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds the current code block and all its children.'
		}
		ActionDefinition{
			kind: .fold_selected_ranges
			rust_type: 'FoldSelectedRanges'
			name: 'editor::FoldSelectedRanges'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Folds the selected ranges.'
		}
		ActionDefinition{
			kind: .toggle_focus
			rust_type: 'ToggleFocus'
			name: 'editor::ToggleFocus'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles focus back to the last active buffer.'
		}
		ActionDefinition{
			kind: .toggle_fold
			rust_type: 'ToggleFold'
			name: 'editor::ToggleFold'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles folding at the current position.'
		}
		ActionDefinition{
			kind: .toggle_fold_recursive
			rust_type: 'ToggleFoldRecursive'
			name: 'editor::ToggleFoldRecursive'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles recursive folding at the current position.'
		}
		ActionDefinition{
			kind: .toggle_fold_all
			rust_type: 'ToggleFoldAll'
			name: 'editor::ToggleFoldAll'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles all folds in a buffer or all excerpts in multibuffer.'
		}
		ActionDefinition{
			kind: .format
			rust_type: 'Format'
			name: 'editor::Format'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Formats the entire document.'
		}
		ActionDefinition{
			kind: .format_selections
			rust_type: 'FormatSelections'
			name: 'editor::FormatSelections'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Formats only the selected text.\n\nThis action is only available when the active formatter can format ranges.\nWhen using a language server, this sends an LSP range formatting request for each\nselection, and is hidden when the selected buffer\'s configured language server does\nnot advertise range-formatting support. When using Prettier, Prettier\'s own range\nformatting is used to format the encompassing range of all selections, and resulting\nedits outside the selected ranges are discarded. External command formatters do not\nsupport range formatting and are skipped.'
		}
		ActionDefinition{
			kind: .go_to_declaration_split
			rust_type: 'GoToDeclarationSplit'
			name: 'editor::GoToDeclarationSplit'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to declaration in a split pane.'
		}
		ActionDefinition{
			kind: .go_to_definition_split
			rust_type: 'GoToDefinitionSplit'
			name: 'editor::GoToDefinitionSplit'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to definition in a split pane.'
		}
		ActionDefinition{
			kind: .go_to_hunk
			rust_type: 'GoToHunk'
			name: 'editor::GoToHunk'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the next diff hunk.'
		}
		ActionDefinition{
			kind: .go_to_previous_hunk
			rust_type: 'GoToPreviousHunk'
			name: 'editor::GoToPreviousHunk'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the previous diff hunk.'
		}
		ActionDefinition{
			kind: .go_to_implementation_split
			rust_type: 'GoToImplementationSplit'
			name: 'editor::GoToImplementationSplit'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to implementation in a split pane.'
		}
		ActionDefinition{
			kind: .go_to_next_bookmark
			rust_type: 'GoToNextBookmark'
			name: 'editor::GoToNextBookmark'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the next bookmark in the file.'
		}
		ActionDefinition{
			kind: .go_to_next_change
			rust_type: 'GoToNextChange'
			name: 'editor::GoToNextChange'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the next change in the file.'
		}
		ActionDefinition{
			kind: .go_to_parent_module
			rust_type: 'GoToParentModule'
			name: 'editor::GoToParentModule'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the parent module of the current file.'
		}
		ActionDefinition{
			kind: .go_to_previous_bookmark
			rust_type: 'GoToPreviousBookmark'
			name: 'editor::GoToPreviousBookmark'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the previous bookmark in the file.'
		}
		ActionDefinition{
			kind: .go_to_previous_change
			rust_type: 'GoToPreviousChange'
			name: 'editor::GoToPreviousChange'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the previous change in the file.'
		}
		ActionDefinition{
			kind: .go_to_next_symbol
			rust_type: 'GoToNextSymbol'
			name: 'editor::GoToNextSymbol'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the next symbol.'
		}
		ActionDefinition{
			kind: .go_to_previous_symbol
			rust_type: 'GoToPreviousSymbol'
			name: 'editor::GoToPreviousSymbol'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the previous symbol.'
		}
		ActionDefinition{
			kind: .go_to_next_reference
			rust_type: 'GoToNextReference'
			name: 'editor::GoToNextReference'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the next reference to the symbol under the cursor.'
		}
		ActionDefinition{
			kind: .go_to_previous_reference
			rust_type: 'GoToPreviousReference'
			name: 'editor::GoToPreviousReference'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the previous reference to the symbol under the cursor.'
		}
		ActionDefinition{
			kind: .go_to_type_definition_split
			rust_type: 'GoToTypeDefinitionSplit'
			name: 'editor::GoToTypeDefinitionSplit'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to type definition in a split pane.'
		}
		ActionDefinition{
			kind: .go_to_next_document_highlight
			rust_type: 'GoToNextDocumentHighlight'
			name: 'editor::GoToNextDocumentHighlight'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the next document highlight.'
		}
		ActionDefinition{
			kind: .go_to_previous_document_highlight
			rust_type: 'GoToPreviousDocumentHighlight'
			name: 'editor::GoToPreviousDocumentHighlight'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the previous document highlight.'
		}
		ActionDefinition{
			kind: .half_page_down
			rust_type: 'HalfPageDown'
			name: 'editor::HalfPageDown'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Scrolls down by half a page.'
		}
		ActionDefinition{
			kind: .half_page_up
			rust_type: 'HalfPageUp'
			name: 'editor::HalfPageUp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Scrolls up by half a page.'
		}
		ActionDefinition{
			kind: .hover
			rust_type: 'Hover'
			name: 'editor::Hover'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Shows hover information for the symbol at cursor.'
		}
		ActionDefinition{
			kind: .debugger_hover_expand_selected
			rust_type: 'DebuggerHoverExpandSelected'
			name: 'editor::DebuggerHoverExpandSelected'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Expands the selected debugger hover entry.'
		}
		ActionDefinition{
			kind: .debugger_hover_collapse_selected
			rust_type: 'DebuggerHoverCollapseSelected'
			name: 'editor::DebuggerHoverCollapseSelected'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Collapses the selected debugger hover entry.'
		}
		ActionDefinition{
			kind: .debugger_hover_select_next
			rust_type: 'DebuggerHoverSelectNext'
			name: 'editor::DebuggerHoverSelectNext'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the next debugger hover entry.'
		}
		ActionDefinition{
			kind: .debugger_hover_select_previous
			rust_type: 'DebuggerHoverSelectPrevious'
			name: 'editor::DebuggerHoverSelectPrevious'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the previous debugger hover entry.'
		}
		ActionDefinition{
			kind: .indent
			rust_type: 'Indent'
			name: 'editor::Indent'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Increases indentation of selected lines.'
		}
		ActionDefinition{
			kind: .insert_uuid_v4
			rust_type: 'InsertUuidV4'
			name: 'editor::InsertUuidV4'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Inserts a UUID v4 at cursor position.'
		}
		ActionDefinition{
			kind: .insert_uuid_v7
			rust_type: 'InsertUuidV7'
			name: 'editor::InsertUuidV7'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Inserts a UUID v7 at cursor position.'
		}
		ActionDefinition{
			kind: .join_lines
			rust_type: 'JoinLines'
			name: 'editor::JoinLines'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Joins the current line with the next line.'
		}
		ActionDefinition{
			kind: .kill_ring_cut
			rust_type: 'KillRingCut'
			name: 'editor::KillRingCut'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Cuts to kill ring (Emacs-style).'
		}
		ActionDefinition{
			kind: .kill_ring_yank
			rust_type: 'KillRingYank'
			name: 'editor::KillRingYank'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Yanks from kill ring (Emacs-style).'
		}
		ActionDefinition{
			kind: .line_down
			rust_type: 'LineDown'
			name: 'editor::LineDown'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor down one line.'
		}
		ActionDefinition{
			kind: .line_up
			rust_type: 'LineUp'
			name: 'editor::LineUp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor up one line.'
		}
		ActionDefinition{
			kind: .move_left
			rust_type: 'MoveLeft'
			name: 'editor::MoveLeft'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor left.'
		}
		ActionDefinition{
			kind: .move_line_down
			rust_type: 'MoveLineDown'
			name: 'editor::MoveLineDown'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves the current line down.'
		}
		ActionDefinition{
			kind: .move_line_up
			rust_type: 'MoveLineUp'
			name: 'editor::MoveLineUp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves the current line up.'
		}
		ActionDefinition{
			kind: .move_right
			rust_type: 'MoveRight'
			name: 'editor::MoveRight'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor right.'
		}
		ActionDefinition{
			kind: .move_to_beginning
			rust_type: 'MoveToBeginning'
			name: 'editor::MoveToBeginning'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the beginning of the document.'
		}
		ActionDefinition{
			kind: .move_to_enclosing_bracket
			rust_type: 'MoveToEnclosingBracket'
			name: 'editor::MoveToEnclosingBracket'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the enclosing bracket.'
		}
		ActionDefinition{
			kind: .select_inside_delimiters
			rust_type: 'SelectInsideDelimiters'
			name: 'editor::SelectInsideDelimiters'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the content within the nearest enclosing delimiters\n(brackets, braces, parentheses, or quotes), excluding the\ndelimiters.\nRepeating the action expands the selection to the next enclosing\npair.'
		}
		ActionDefinition{
			kind: .select_around_delimiters
			rust_type: 'SelectAroundDelimiters'
			name: 'editor::SelectAroundDelimiters'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the nearest enclosing delimiters (brackets, braces,\nparentheses, or quotes) together with the content between them.\nRepeating the action expands the selection to the next enclosing\npair.'
		}
		ActionDefinition{
			kind: .move_to_end
			rust_type: 'MoveToEnd'
			name: 'editor::MoveToEnd'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the end of the document.'
		}
		ActionDefinition{
			kind: .move_to_end_of_paragraph
			rust_type: 'MoveToEndOfParagraph'
			name: 'editor::MoveToEndOfParagraph'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the end of the paragraph.'
		}
		ActionDefinition{
			kind: .move_to_next_comment_paragraph
			rust_type: 'MoveToNextCommentParagraph'
			name: 'editor::MoveToNextCommentParagraph'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the start of the next comment paragraph.'
		}
		ActionDefinition{
			kind: .move_to_next_subword_end
			rust_type: 'MoveToNextSubwordEnd'
			name: 'editor::MoveToNextSubwordEnd'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the end of the next subword.'
		}
		ActionDefinition{
			kind: .move_to_next_word_end
			rust_type: 'MoveToNextWordEnd'
			name: 'editor::MoveToNextWordEnd'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the end of the next word.'
		}
		ActionDefinition{
			kind: .move_to_previous_comment_paragraph
			rust_type: 'MoveToPreviousCommentParagraph'
			name: 'editor::MoveToPreviousCommentParagraph'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the start of the previous comment paragraph.'
		}
		ActionDefinition{
			kind: .move_to_previous_subword_start
			rust_type: 'MoveToPreviousSubwordStart'
			name: 'editor::MoveToPreviousSubwordStart'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the start of the previous subword.'
		}
		ActionDefinition{
			kind: .move_to_previous_word_start
			rust_type: 'MoveToPreviousWordStart'
			name: 'editor::MoveToPreviousWordStart'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the start of the previous word.'
		}
		ActionDefinition{
			kind: .move_to_start_of_paragraph
			rust_type: 'MoveToStartOfParagraph'
			name: 'editor::MoveToStartOfParagraph'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the start of the paragraph.'
		}
		ActionDefinition{
			kind: .move_to_start_of_excerpt
			rust_type: 'MoveToStartOfExcerpt'
			name: 'editor::MoveToStartOfExcerpt'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the start of the current excerpt.'
		}
		ActionDefinition{
			kind: .move_to_start_of_next_excerpt
			rust_type: 'MoveToStartOfNextExcerpt'
			name: 'editor::MoveToStartOfNextExcerpt'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the start of the next excerpt.'
		}
		ActionDefinition{
			kind: .move_to_end_of_excerpt
			rust_type: 'MoveToEndOfExcerpt'
			name: 'editor::MoveToEndOfExcerpt'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the end of the current excerpt.'
		}
		ActionDefinition{
			kind: .move_to_end_of_previous_excerpt
			rust_type: 'MoveToEndOfPreviousExcerpt'
			name: 'editor::MoveToEndOfPreviousExcerpt'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the end of the previous excerpt.'
		}
		ActionDefinition{
			kind: .move_to_start_of_larger_syntax_node
			rust_type: 'MoveToStartOfLargerSyntaxNode'
			name: 'editor::MoveToStartOfLargerSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the start of the next larger syntax node.'
		}
		ActionDefinition{
			kind: .move_to_end_of_larger_syntax_node
			rust_type: 'MoveToEndOfLargerSyntaxNode'
			name: 'editor::MoveToEndOfLargerSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Moves cursor to the end of the next larger syntax node.'
		}
		ActionDefinition{
			kind: .newline
			rust_type: 'Newline'
			name: 'editor::Newline'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Inserts a new line and moves cursor to it.'
		}
		ActionDefinition{
			kind: .newline_above
			rust_type: 'NewlineAbove'
			name: 'editor::NewlineAbove'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Inserts a new line above the current line.'
		}
		ActionDefinition{
			kind: .newline_below
			rust_type: 'NewlineBelow'
			name: 'editor::NewlineBelow'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Inserts a new line below the current line.'
		}
		ActionDefinition{
			kind: .next_edit_prediction
			rust_type: 'NextEditPrediction'
			name: 'editor::NextEditPrediction'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Navigates to the next edit prediction.'
		}
		ActionDefinition{
			kind: .next_screen
			rust_type: 'NextScreen'
			name: 'editor::NextScreen'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Scrolls to the next screen.'
		}
		ActionDefinition{
			kind: .next_snippet_tabstop
			rust_type: 'NextSnippetTabstop'
			name: 'editor::NextSnippetTabstop'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the next snippet tabstop if one exists.'
		}
		ActionDefinition{
			kind: .view_bookmarks
			rust_type: 'ViewBookmarks'
			name: 'editor::ViewBookmarks'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens a view of all bookmarks in the project.'
		}
		ActionDefinition{
			kind: .open_context_menu
			rust_type: 'OpenContextMenu'
			name: 'editor::OpenContextMenu'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens the context menu at cursor position.'
		}
		ActionDefinition{
			kind: .open_excerpts
			rust_type: 'OpenExcerpts'
			name: 'editor::OpenExcerpts'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens excerpts from the current file.'
		}
		ActionDefinition{
			kind: .open_excerpts_split
			rust_type: 'OpenExcerptsSplit'
			name: 'editor::OpenExcerptsSplit'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens excerpts in a split pane.'
		}
		ActionDefinition{
			kind: .open_proposed_changes_editor
			rust_type: 'OpenProposedChangesEditor'
			name: 'editor::OpenProposedChangesEditor'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens the proposed changes editor.'
		}
		ActionDefinition{
			kind: .open_docs
			rust_type: 'OpenDocs'
			name: 'editor::OpenDocs'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens documentation for the symbol at cursor.'
		}
		ActionDefinition{
			kind: .open_permalink_to_line
			rust_type: 'OpenPermalinkToLine'
			name: 'editor::OpenPermalinkToLine'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens a permalink to the current line or selection.'
		}
		ActionDefinition{
			kind: .open_selected_filename
			rust_type: 'OpenSelectedFilename'
			name: 'editor::OpenSelectedFilename'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens the file whose name is selected in the editor.'
			aliases: ['editor::OpenFile']
		}
		ActionDefinition{
			kind: .open_selections_in_multibuffer
			rust_type: 'OpenSelectionsInMultibuffer'
			name: 'editor::OpenSelectionsInMultibuffer'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens all selections in a multibuffer.'
		}
		ActionDefinition{
			kind: .open_url
			rust_type: 'OpenUrl'
			name: 'editor::OpenUrl'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens the URL at cursor position.'
		}
		ActionDefinition{
			kind: .organize_imports
			rust_type: 'OrganizeImports'
			name: 'editor::OrganizeImports'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Organizes import statements.'
		}
		ActionDefinition{
			kind: .outdent
			rust_type: 'Outdent'
			name: 'editor::Outdent'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Decreases indentation of selected lines.'
		}
		ActionDefinition{
			kind: .auto_indent
			rust_type: 'AutoIndent'
			name: 'editor::AutoIndent'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Automatically adjusts indentation based on context.'
		}
		ActionDefinition{
			kind: .page_down
			rust_type: 'PageDown'
			name: 'editor::PageDown'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Scrolls down by one page.'
		}
		ActionDefinition{
			kind: .page_up
			rust_type: 'PageUp'
			name: 'editor::PageUp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Scrolls up by one page.'
		}
		ActionDefinition{
			kind: .paste
			rust_type: 'Paste'
			name: 'editor::Paste'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Pastes from clipboard.'
		}
		ActionDefinition{
			kind: .previous_edit_prediction
			rust_type: 'PreviousEditPrediction'
			name: 'editor::PreviousEditPrediction'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Navigates to the previous edit prediction.'
		}
		ActionDefinition{
			kind: .previous_snippet_tabstop
			rust_type: 'PreviousSnippetTabstop'
			name: 'editor::PreviousSnippetTabstop'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Goes to the previous snippet tabstop if one exists.'
		}
		ActionDefinition{
			kind: .redo
			rust_type: 'Redo'
			name: 'editor::Redo'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Redoes the last undone edit.'
		}
		ActionDefinition{
			kind: .redo_selection
			rust_type: 'RedoSelection'
			name: 'editor::RedoSelection'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Redoes the last selection change.'
		}
		ActionDefinition{
			kind: .rename
			rust_type: 'Rename'
			name: 'editor::Rename'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Renames the symbol at cursor.'
		}
		ActionDefinition{
			kind: .restart_language_server
			rust_type: 'RestartLanguageServer'
			name: 'editor::RestartLanguageServer'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Restarts the language server for the current file.'
		}
		ActionDefinition{
			kind: .reverse_lines
			rust_type: 'ReverseLines'
			name: 'editor::ReverseLines'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Reverses the order of selected lines.'
		}
		ActionDefinition{
			kind: .reload_file
			rust_type: 'ReloadFile'
			name: 'editor::ReloadFile'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Reloads the file from disk.'
		}
		ActionDefinition{
			kind: .rewrap
			rust_type: 'Rewrap'
			name: 'editor::Rewrap'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Rewraps text to fit within the preferred line length.'
		}
		ActionDefinition{
			kind: .rotate_selections_backward
			rust_type: 'RotateSelectionsBackward'
			name: 'editor::RotateSelectionsBackward'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Rotates selections or lines backward.'
		}
		ActionDefinition{
			kind: .rotate_selections_forward
			rust_type: 'RotateSelectionsForward'
			name: 'editor::RotateSelectionsForward'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Rotates selections or lines forward.'
		}
		ActionDefinition{
			kind: .run_flycheck
			rust_type: 'RunFlycheck'
			name: 'editor::RunFlycheck'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Runs flycheck diagnostics.'
		}
		ActionDefinition{
			kind: .scroll_cursor_bottom
			rust_type: 'ScrollCursorBottom'
			name: 'editor::ScrollCursorBottom'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Scrolls the cursor to the bottom of the viewport.'
		}
		ActionDefinition{
			kind: .scroll_cursor_center
			rust_type: 'ScrollCursorCenter'
			name: 'editor::ScrollCursorCenter'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Scrolls the cursor to the center of the viewport.'
		}
		ActionDefinition{
			kind: .scroll_cursor_center_top_bottom
			rust_type: 'ScrollCursorCenterTopBottom'
			name: 'editor::ScrollCursorCenterTopBottom'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Cycles cursor position between center, top, and bottom.'
		}
		ActionDefinition{
			kind: .scroll_cursor_top
			rust_type: 'ScrollCursorTop'
			name: 'editor::ScrollCursorTop'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Scrolls the cursor to the top of the viewport.'
		}
		ActionDefinition{
			kind: .select_all
			rust_type: 'SelectAll'
			name: 'editor::SelectAll'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects all text in the editor.'
		}
		ActionDefinition{
			kind: .select_all_matches
			rust_type: 'SelectAllMatches'
			name: 'editor::SelectAllMatches'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects all matches of the current selection.'
		}
		ActionDefinition{
			kind: .select_to_start_of_excerpt
			rust_type: 'SelectToStartOfExcerpt'
			name: 'editor::SelectToStartOfExcerpt'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the start of the current excerpt.'
		}
		ActionDefinition{
			kind: .select_to_start_of_next_excerpt
			rust_type: 'SelectToStartOfNextExcerpt'
			name: 'editor::SelectToStartOfNextExcerpt'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the start of the next excerpt.'
		}
		ActionDefinition{
			kind: .select_to_end_of_excerpt
			rust_type: 'SelectToEndOfExcerpt'
			name: 'editor::SelectToEndOfExcerpt'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the end of the current excerpt.'
		}
		ActionDefinition{
			kind: .select_to_end_of_previous_excerpt
			rust_type: 'SelectToEndOfPreviousExcerpt'
			name: 'editor::SelectToEndOfPreviousExcerpt'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the end of the previous excerpt.'
		}
		ActionDefinition{
			kind: .select_down
			rust_type: 'SelectDown'
			name: 'editor::SelectDown'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Extends selection down.'
		}
		ActionDefinition{
			kind: .select_enclosing_symbol
			rust_type: 'SelectEnclosingSymbol'
			name: 'editor::SelectEnclosingSymbol'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the enclosing symbol.'
		}
		ActionDefinition{
			kind: .select_to_start_of_larger_syntax_node
			rust_type: 'SelectToStartOfLargerSyntaxNode'
			name: 'editor::SelectToStartOfLargerSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the start of the next larger syntax node.'
		}
		ActionDefinition{
			kind: .select_to_end_of_larger_syntax_node
			rust_type: 'SelectToEndOfLargerSyntaxNode'
			name: 'editor::SelectToEndOfLargerSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the end of the next larger syntax node.'
		}
		ActionDefinition{
			kind: .select_larger_syntax_node
			rust_type: 'SelectLargerSyntaxNode'
			name: 'editor::SelectLargerSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the next larger syntax node.'
		}
		ActionDefinition{
			kind: .select_next_syntax_node
			rust_type: 'SelectNextSyntaxNode'
			name: 'editor::SelectNextSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the next syntax node sibling.'
		}
		ActionDefinition{
			kind: .select_previous_syntax_node
			rust_type: 'SelectPreviousSyntaxNode'
			name: 'editor::SelectPreviousSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the previous syntax node sibling.'
		}
		ActionDefinition{
			kind: .select_left
			rust_type: 'SelectLeft'
			name: 'editor::SelectLeft'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Extends selection left.'
		}
		ActionDefinition{
			kind: .select_line
			rust_type: 'SelectLine'
			name: 'editor::SelectLine'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the current line.'
		}
		ActionDefinition{
			kind: .select_page_down
			rust_type: 'SelectPageDown'
			name: 'editor::SelectPageDown'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Extends selection down by one page.'
		}
		ActionDefinition{
			kind: .select_page_up
			rust_type: 'SelectPageUp'
			name: 'editor::SelectPageUp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Extends selection up by one page.'
		}
		ActionDefinition{
			kind: .select_right
			rust_type: 'SelectRight'
			name: 'editor::SelectRight'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Extends selection right.'
		}
		ActionDefinition{
			kind: .select_smaller_syntax_node
			rust_type: 'SelectSmallerSyntaxNode'
			name: 'editor::SelectSmallerSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects the next smaller syntax node.'
		}
		ActionDefinition{
			kind: .select_to_beginning
			rust_type: 'SelectToBeginning'
			name: 'editor::SelectToBeginning'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the beginning of the document.'
		}
		ActionDefinition{
			kind: .select_to_end
			rust_type: 'SelectToEnd'
			name: 'editor::SelectToEnd'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the end of the document.'
		}
		ActionDefinition{
			kind: .select_to_end_of_paragraph
			rust_type: 'SelectToEndOfParagraph'
			name: 'editor::SelectToEndOfParagraph'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the end of the paragraph.'
		}
		ActionDefinition{
			kind: .select_to_next_subword_end
			rust_type: 'SelectToNextSubwordEnd'
			name: 'editor::SelectToNextSubwordEnd'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the end of the next subword.'
		}
		ActionDefinition{
			kind: .select_to_next_word_end
			rust_type: 'SelectToNextWordEnd'
			name: 'editor::SelectToNextWordEnd'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the end of the next word.'
		}
		ActionDefinition{
			kind: .select_to_previous_subword_start
			rust_type: 'SelectToPreviousSubwordStart'
			name: 'editor::SelectToPreviousSubwordStart'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the start of the previous subword.'
		}
		ActionDefinition{
			kind: .select_to_previous_word_start
			rust_type: 'SelectToPreviousWordStart'
			name: 'editor::SelectToPreviousWordStart'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the start of the previous word.'
		}
		ActionDefinition{
			kind: .select_to_start_of_paragraph
			rust_type: 'SelectToStartOfParagraph'
			name: 'editor::SelectToStartOfParagraph'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Selects to the start of the paragraph.'
		}
		ActionDefinition{
			kind: .select_up
			rust_type: 'SelectUp'
			name: 'editor::SelectUp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Extends selection up.'
		}
		ActionDefinition{
			kind: .show_completions
			rust_type: 'ShowCompletions'
			name: 'editor::ShowCompletions'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Shows code completion suggestions at the cursor position.'
		}
		ActionDefinition{
			kind: .show_character_palette
			rust_type: 'ShowCharacterPalette'
			name: 'editor::ShowCharacterPalette'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Shows the system character palette.'
		}
		ActionDefinition{
			kind: .show_edit_prediction
			rust_type: 'ShowEditPrediction'
			name: 'editor::ShowEditPrediction'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Shows edit prediction at cursor.'
		}
		ActionDefinition{
			kind: .show_signature_help
			rust_type: 'ShowSignatureHelp'
			name: 'editor::ShowSignatureHelp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Shows signature help for the current function.'
		}
		ActionDefinition{
			kind: .show_word_completions
			rust_type: 'ShowWordCompletions'
			name: 'editor::ShowWordCompletions'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Shows word completions.'
		}
		ActionDefinition{
			kind: .shuffle_lines
			rust_type: 'ShuffleLines'
			name: 'editor::ShuffleLines'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Randomly shuffles selected lines.'
		}
		ActionDefinition{
			kind: .signature_help_next
			rust_type: 'SignatureHelpNext'
			name: 'editor::SignatureHelpNext'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Navigates to the next signature in the signature help popup.'
		}
		ActionDefinition{
			kind: .signature_help_previous
			rust_type: 'SignatureHelpPrevious'
			name: 'editor::SignatureHelpPrevious'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Navigates to the previous signature in the signature help popup.'
		}
		ActionDefinition{
			kind: .sort_lines_by_length
			rust_type: 'SortLinesByLength'
			name: 'editor::SortLinesByLength'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Sorts selected lines by length.'
		}
		ActionDefinition{
			kind: .sort_lines_case_insensitive
			rust_type: 'SortLinesCaseInsensitive'
			name: 'editor::SortLinesCaseInsensitive'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Sorts selected lines case-insensitively.'
		}
		ActionDefinition{
			kind: .sort_lines_case_sensitive
			rust_type: 'SortLinesCaseSensitive'
			name: 'editor::SortLinesCaseSensitive'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Sorts selected lines case-sensitively.'
		}
		ActionDefinition{
			kind: .stop_language_server
			rust_type: 'StopLanguageServer'
			name: 'editor::StopLanguageServer'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Stops the language server for the current file.'
		}
		ActionDefinition{
			kind: .switch_source_header
			rust_type: 'SwitchSourceHeader'
			name: 'editor::SwitchSourceHeader'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Switches between source and header files.'
		}
		ActionDefinition{
			kind: .tab
			rust_type: 'Tab'
			name: 'editor::Tab'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Inserts a tab character or indents.'
		}
		ActionDefinition{
			kind: .backtab
			rust_type: 'Backtab'
			name: 'editor::Backtab'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Removes a tab character or outdents.'
		}
		ActionDefinition{
			kind: .toggle_bookmark
			rust_type: 'ToggleBookmark'
			name: 'editor::ToggleBookmark'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles a bookmark at the current line.'
		}
		ActionDefinition{
			kind: .toggle_bookmark_with_label
			rust_type: 'ToggleBookmarkWithLabel'
			name: 'editor::ToggleBookmarkWithLabel'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles a bookmark at the current line, prompting for a label when adding one.'
		}
		ActionDefinition{
			kind: .edit_bookmark
			rust_type: 'EditBookmark'
			name: 'editor::EditBookmark'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Edits the bookmark\'s label at the current line.'
		}
		ActionDefinition{
			kind: .toggle_breakpoint
			rust_type: 'ToggleBreakpoint'
			name: 'editor::ToggleBreakpoint'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles a breakpoint at the current line.'
		}
		ActionDefinition{
			kind: .toggle_case
			rust_type: 'ToggleCase'
			name: 'editor::ToggleCase'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles the case of selected text.'
		}
		ActionDefinition{
			kind: .disable_breakpoint
			rust_type: 'DisableBreakpoint'
			name: 'editor::DisableBreakpoint'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Disables the breakpoint at the current line.'
		}
		ActionDefinition{
			kind: .enable_breakpoint
			rust_type: 'EnableBreakpoint'
			name: 'editor::EnableBreakpoint'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Enables the breakpoint at the current line.'
		}
		ActionDefinition{
			kind: .edit_log_breakpoint
			rust_type: 'EditLogBreakpoint'
			name: 'editor::EditLogBreakpoint'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Edits the log message for a breakpoint.'
		}
		ActionDefinition{
			kind: .toggle_auto_signature_help
			rust_type: 'ToggleAutoSignatureHelp'
			name: 'editor::ToggleAutoSignatureHelp'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles automatic signature help.'
		}
		ActionDefinition{
			kind: .toggle_git_blame_inline
			rust_type: 'ToggleGitBlameInline'
			name: 'editor::ToggleGitBlameInline'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles inline git blame display.'
		}
		ActionDefinition{
			kind: .open_git_blame_commit
			rust_type: 'OpenGitBlameCommit'
			name: 'editor::OpenGitBlameCommit'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens the git commit for the blame at cursor.'
		}
		ActionDefinition{
			kind: .blame_revision
			rust_type: 'BlameRevision'
			name: 'editor::BlameRevision'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens a blame of the file at the revision of the blame entry at cursor.'
		}
		ActionDefinition{
			kind: .blame_previous_revision
			rust_type: 'BlamePreviousRevision'
			name: 'editor::BlamePreviousRevision'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Opens a blame of the file at the revision preceding the blame entry at cursor.'
		}
		ActionDefinition{
			kind: .toggle_diagnostics
			rust_type: 'ToggleDiagnostics'
			name: 'editor::ToggleDiagnostics'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles the diagnostics panel.'
		}
		ActionDefinition{
			kind: .toggle_indent_guides
			rust_type: 'ToggleIndentGuides'
			name: 'editor::ToggleIndentGuides'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles indent guides display.'
		}
		ActionDefinition{
			kind: .toggle_inlay_hints
			rust_type: 'ToggleInlayHints'
			name: 'editor::ToggleInlayHints'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles inlay hints display.'
		}
		ActionDefinition{
			kind: .toggle_code_lens
			rust_type: 'ToggleCodeLens'
			name: 'editor::ToggleCodeLens'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles code lens display.'
		}
		ActionDefinition{
			kind: .toggle_semantic_highlights
			rust_type: 'ToggleSemanticHighlights'
			name: 'editor::ToggleSemanticHighlights'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles semantic highlights display.'
		}
		ActionDefinition{
			kind: .toggle_inline_values
			rust_type: 'ToggleInlineValues'
			name: 'editor::ToggleInlineValues'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles inline values display.'
		}
		ActionDefinition{
			kind: .toggle_inline_diagnostics
			rust_type: 'ToggleInlineDiagnostics'
			name: 'editor::ToggleInlineDiagnostics'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles inline diagnostics display.'
		}
		ActionDefinition{
			kind: .toggle_edit_prediction
			rust_type: 'ToggleEditPrediction'
			name: 'editor::ToggleEditPrediction'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles edit prediction feature.'
		}
		ActionDefinition{
			kind: .toggle_line_numbers
			rust_type: 'ToggleLineNumbers'
			name: 'editor::ToggleLineNumbers'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles line numbers display.'
		}
		ActionDefinition{
			kind: .toggle_minimap
			rust_type: 'ToggleMinimap'
			name: 'editor::ToggleMinimap'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles the minimap display.'
		}
		ActionDefinition{
			kind: .swap_selection_ends
			rust_type: 'SwapSelectionEnds'
			name: 'editor::SwapSelectionEnds'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Swaps the start and end of the current selection.'
		}
		ActionDefinition{
			kind: .set_mark
			rust_type: 'SetMark'
			name: 'editor::SetMark'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Sets a mark at the current position.'
		}
		ActionDefinition{
			kind: .toggle_relative_line_numbers
			rust_type: 'ToggleRelativeLineNumbers'
			name: 'editor::ToggleRelativeLineNumbers'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles relative line numbers display.'
		}
		ActionDefinition{
			kind: .toggle_selected_diff_hunks
			rust_type: 'ToggleSelectedDiffHunks'
			name: 'editor::ToggleSelectedDiffHunks'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles diff display for selected hunks.'
			aliases: ['editor::ToggleHunkDiff']
		}
		ActionDefinition{
			kind: .submit_diff_review_comment
			rust_type: 'SubmitDiffReviewComment'
			name: 'editor::SubmitDiffReviewComment'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Stores the diff review comment locally (for later batch submission).'
		}
		ActionDefinition{
			kind: .toggle_review_comments_expanded
			rust_type: 'ToggleReviewCommentsExpanded'
			name: 'editor::ToggleReviewCommentsExpanded'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles the expanded state of the comments section in the overlay.'
		}
		ActionDefinition{
			kind: .send_review_to_agent
			rust_type: 'SendReviewToAgent'
			name: 'editor::SendReviewToAgent'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Sends all stored review comments to the Agent panel.'
		}
		ActionDefinition{
			kind: .toggle_selection_menu
			rust_type: 'ToggleSelectionMenu'
			name: 'editor::ToggleSelectionMenu'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles the selection menu.'
		}
		ActionDefinition{
			kind: .toggle_soft_wrap
			rust_type: 'ToggleSoftWrap'
			name: 'editor::ToggleSoftWrap'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles soft wrap mode.'
		}
		ActionDefinition{
			kind: .toggle_tab_bar
			rust_type: 'ToggleTabBar'
			name: 'editor::ToggleTabBar'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles the tab bar display.'
		}
		ActionDefinition{
			kind: .transpose
			rust_type: 'Transpose'
			name: 'editor::Transpose'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Transposes characters around cursor.'
		}
		ActionDefinition{
			kind: .undo
			rust_type: 'Undo'
			name: 'editor::Undo'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Undoes the last edit.'
		}
		ActionDefinition{
			kind: .undo_selection
			rust_type: 'UndoSelection'
			name: 'editor::UndoSelection'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Undoes the last selection change.'
		}
		ActionDefinition{
			kind: .unfold_all
			rust_type: 'UnfoldAll'
			name: 'editor::UnfoldAll'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Unfolds all folded regions.'
		}
		ActionDefinition{
			kind: .unfold_lines
			rust_type: 'UnfoldLines'
			name: 'editor::UnfoldLines'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Unfolds lines at cursor.'
		}
		ActionDefinition{
			kind: .unfold_recursive
			rust_type: 'UnfoldRecursive'
			name: 'editor::UnfoldRecursive'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Unfolds recursively at cursor.'
		}
		ActionDefinition{
			kind: .unique_lines_case_insensitive
			rust_type: 'UniqueLinesCaseInsensitive'
			name: 'editor::UniqueLinesCaseInsensitive'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Removes duplicate lines (case-insensitive).'
		}
		ActionDefinition{
			kind: .unique_lines_case_sensitive
			rust_type: 'UniqueLinesCaseSensitive'
			name: 'editor::UniqueLinesCaseSensitive'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Removes duplicate lines (case-sensitive).'
		}
		ActionDefinition{
			kind: .unwrap_syntax_node
			rust_type: 'UnwrapSyntaxNode'
			name: 'editor::UnwrapSyntaxNode'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Removes the surrounding syntax node (for example brackets, or closures)\nfrom the current selections.'
		}
		ActionDefinition{
			kind: .wrap_selections_in_tag
			rust_type: 'WrapSelectionsInTag'
			name: 'editor::WrapSelectionsInTag'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Wraps selections in tag specified by language.'
		}
		ActionDefinition{
			kind: .wrap_with_abbreviation
			rust_type: 'WrapWithAbbreviation'
			name: 'editor::WrapWithAbbreviation'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Wraps selections in an expanded Emmet abbreviation.'
		}
		ActionDefinition{
			kind: .align_selections
			rust_type: 'AlignSelections'
			name: 'editor::AlignSelections'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Aligns selections from different rows into the same column'
		}
		ActionDefinition{
			kind: .save_location
			rust_type: 'SaveLocation'
			name: 'editor::SaveLocation'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Saves the current location to navigation history.'
		}
		ActionDefinition{
			kind: .toggle_breadcrumb
			rust_type: 'ToggleBreadcrumb'
			name: 'editor::ToggleBreadcrumb'
			registered: true
			json: true
			deny: false
			shape: .unit
			documentation: 'Toggles breadcrumbs display.'
		}
	]
}
