// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Rust L381. Preserve source registration order and every availability gate.
// Editor method bodies and extension registrations belong to other modules.
pub fn (e &EditorElement) register_actions(mut cx ElementContext) {
	mut availability := cx.editor.availability.clone()
	availability.read_only = cx.editor.read_only
	availability.multibuffer = !cx.editor.singleton
	for action in cx.editor.custom_actions.clone() {
		cx.emit(HostEffect{ kind: 'editor.register_custom_action', editor_id: e.editor_id, action: action.clone() })
	}
	for extension in ['rust_analyzer_ext', 'clangd_ext', 'emmet_ext'] {
		cx.emit(HostEffect{ kind: 'extension.apply_related_actions', editor_id: e.editor_id, action: extension })
	}
	// Source L394.
	if availability.pending_inline_input {
		register_action(e.editor_id, ActionBinding{ action_type: 'menu.Confirm', handler: 'confirm_inline_input', policy: .direct }, mut cx)
	}
	// Source L399.
	register_action(e.editor_id, ActionBinding{ action_type: 'open_context_menu', handler: 'open_context_menu', policy: .direct }, mut cx)
	// Source L400.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_left', handler: 'move_left', policy: .direct }, mut cx)
	// Source L401.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_right', handler: 'move_right', policy: .direct }, mut cx)
	// Source L402.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_down', handler: 'move_down', policy: .direct }, mut cx)
	// Source L403.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_down_by_lines', handler: 'move_down_by_lines', policy: .direct }, mut cx)
	// Source L404.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_down_by_lines', handler: 'select_down_by_lines', policy: .direct }, mut cx)
	// Source L405.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_up', handler: 'move_up', policy: .direct }, mut cx)
	// Source L406.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_up_by_lines', handler: 'move_up_by_lines', policy: .direct }, mut cx)
	// Source L407.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_up_by_lines', handler: 'select_up_by_lines', policy: .direct }, mut cx)
	// Source L408.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_page_down', handler: 'select_page_down', policy: .direct }, mut cx)
	// Source L409.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_page_up', handler: 'select_page_up', policy: .direct }, mut cx)
	// Source L410.
	register_action(e.editor_id, ActionBinding{ action_type: 'cancel', handler: 'cancel', policy: .direct }, mut cx)
	// Source L411.
	register_action(e.editor_id, ActionBinding{ action_type: 'blame_hover', handler: 'blame_hover', policy: .direct }, mut cx)
	// Source L412.
	register_action(e.editor_id, ActionBinding{ action_type: 'debugger_hover_expand_selected', handler: 'debugger_hover_expand_selected', policy: .direct }, mut cx)
	// Source L413.
	register_action(e.editor_id, ActionBinding{ action_type: 'debugger_hover_collapse_selected', handler: 'debugger_hover_collapse_selected', policy: .direct }, mut cx)
	// Source L414.
	register_action(e.editor_id, ActionBinding{ action_type: 'debugger_hover_select_next', handler: 'debugger_hover_select_next', policy: .direct }, mut cx)
	// Source L415.
	register_action(e.editor_id, ActionBinding{ action_type: 'debugger_hover_select_previous', handler: 'debugger_hover_select_previous', policy: .direct }, mut cx)
	// Source L416.
	register_action(e.editor_id, ActionBinding{ action_type: 'next_snippet_tabstop', handler: 'next_snippet_tabstop', policy: .direct }, mut cx)
	// Source L417.
	register_action(e.editor_id, ActionBinding{ action_type: 'previous_snippet_tabstop', handler: 'previous_snippet_tabstop', policy: .direct }, mut cx)
	// Source L418.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy', handler: 'copy', policy: .direct }, mut cx)
	// Source L419.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy_and_trim', handler: 'copy_and_trim', policy: .direct }, mut cx)
	// Source L420.
	register_action(e.editor_id, ActionBinding{ action_type: 'diff_clipboard_with_selection', handler: 'diff_clipboard_with_selection', policy: .direct }, mut cx)
	// Source L421.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_page_up', handler: 'move_page_up', policy: .direct }, mut cx)
	// Source L422.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_page_down', handler: 'move_page_down', policy: .direct }, mut cx)
	// Source L423.
	register_action(e.editor_id, ActionBinding{ action_type: 'next_screen', handler: 'next_screen', policy: .direct }, mut cx)
	// Source L424.
	register_action(e.editor_id, ActionBinding{ action_type: 'scroll_cursor_top', handler: 'scroll_cursor_top', policy: .direct }, mut cx)
	// Source L425.
	register_action(e.editor_id, ActionBinding{ action_type: 'scroll_cursor_center', handler: 'scroll_cursor_center', policy: .direct }, mut cx)
	// Source L426.
	register_action(e.editor_id, ActionBinding{ action_type: 'scroll_cursor_bottom', handler: 'scroll_cursor_bottom', policy: .direct }, mut cx)
	// Source L427.
	register_action(e.editor_id, ActionBinding{ action_type: 'scroll_cursor_center_top_bottom', handler: 'scroll_cursor_center_top_bottom', policy: .direct }, mut cx)
	// Source L428.
	register_action(e.editor_id, ActionBinding{ action_type: 'LineDown', handler: 'scroll_screen_with_cursor_margin', policy: .scroll, scroll_unit: 'line', scroll_amount: 1.0 }, mut cx)
	// Source L431.
	register_action(e.editor_id, ActionBinding{ action_type: 'LineUp', handler: 'scroll_screen_with_cursor_margin', policy: .scroll, scroll_unit: 'line', scroll_amount: -1.0 }, mut cx)
	// Source L434.
	register_action(e.editor_id, ActionBinding{ action_type: 'HalfPageDown', handler: 'scroll_screen_with_cursor_margin', policy: .scroll, scroll_unit: 'page', scroll_amount: 0.5 }, mut cx)
	// Source L437.
	register_action(e.editor_id, ActionBinding{ action_type: 'HalfPageUp', handler: 'scroll_screen_with_cursor_margin', policy: .scroll, scroll_unit: 'page', scroll_amount: -0.5 }, mut cx)
	// Source L440.
	register_action(e.editor_id, ActionBinding{ action_type: 'PageDown', handler: 'scroll_screen_with_cursor_margin', policy: .scroll, scroll_unit: 'page', scroll_amount: 1.0 }, mut cx)
	// Source L443.
	register_action(e.editor_id, ActionBinding{ action_type: 'PageUp', handler: 'scroll_screen_with_cursor_margin', policy: .scroll, scroll_unit: 'page', scroll_amount: -1.0 }, mut cx)
	// Source L446.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_previous_word_start', handler: 'move_to_previous_word_start', policy: .direct }, mut cx)
	// Source L447.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_previous_subword_start', handler: 'move_to_previous_subword_start', policy: .direct }, mut cx)
	// Source L448.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_next_word_end', handler: 'move_to_next_word_end', policy: .direct }, mut cx)
	// Source L449.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_next_subword_end', handler: 'move_to_next_subword_end', policy: .direct }, mut cx)
	// Source L450.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_beginning_of_line', handler: 'move_to_beginning_of_line', policy: .direct }, mut cx)
	// Source L451.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_end_of_line', handler: 'move_to_end_of_line', policy: .direct }, mut cx)
	// Source L452.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_start_of_paragraph', handler: 'move_to_start_of_paragraph', policy: .direct }, mut cx)
	// Source L453.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_end_of_paragraph', handler: 'move_to_end_of_paragraph', policy: .direct }, mut cx)
	// Source L454.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_next_comment_paragraph', handler: 'move_to_next_comment_paragraph', policy: .direct }, mut cx)
	// Source L455.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_previous_comment_paragraph', handler: 'move_to_previous_comment_paragraph', policy: .direct }, mut cx)
	// Source L456.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_beginning', handler: 'move_to_beginning', policy: .direct }, mut cx)
	// Source L457.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_end', handler: 'move_to_end', policy: .direct }, mut cx)
	// Source L458.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_start_of_excerpt', handler: 'move_to_start_of_excerpt', policy: .direct }, mut cx)
	// Source L459.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_start_of_next_excerpt', handler: 'move_to_start_of_next_excerpt', policy: .direct }, mut cx)
	// Source L460.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_end_of_excerpt', handler: 'move_to_end_of_excerpt', policy: .direct }, mut cx)
	// Source L461.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_end_of_previous_excerpt', handler: 'move_to_end_of_previous_excerpt', policy: .direct }, mut cx)
	// Source L462.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_up', handler: 'select_up', policy: .direct }, mut cx)
	// Source L463.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_down', handler: 'select_down', policy: .direct }, mut cx)
	// Source L464.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_left', handler: 'select_left', policy: .direct }, mut cx)
	// Source L465.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_right', handler: 'select_right', policy: .direct }, mut cx)
	// Source L466.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_previous_word_start', handler: 'select_to_previous_word_start', policy: .direct }, mut cx)
	// Source L467.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_previous_subword_start', handler: 'select_to_previous_subword_start', policy: .direct }, mut cx)
	// Source L468.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_next_word_end', handler: 'select_to_next_word_end', policy: .direct }, mut cx)
	// Source L469.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_next_subword_end', handler: 'select_to_next_subword_end', policy: .direct }, mut cx)
	// Source L470.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_beginning_of_line', handler: 'select_to_beginning_of_line', policy: .direct }, mut cx)
	// Source L471.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_end_of_line', handler: 'select_to_end_of_line', policy: .direct }, mut cx)
	// Source L472.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_start_of_paragraph', handler: 'select_to_start_of_paragraph', policy: .direct }, mut cx)
	// Source L473.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_end_of_paragraph', handler: 'select_to_end_of_paragraph', policy: .direct }, mut cx)
	// Source L474.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_start_of_excerpt', handler: 'select_to_start_of_excerpt', policy: .direct }, mut cx)
	// Source L475.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_start_of_next_excerpt', handler: 'select_to_start_of_next_excerpt', policy: .direct }, mut cx)
	// Source L476.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_end_of_excerpt', handler: 'select_to_end_of_excerpt', policy: .direct }, mut cx)
	// Source L477.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_end_of_previous_excerpt', handler: 'select_to_end_of_previous_excerpt', policy: .direct }, mut cx)
	// Source L478.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_beginning', handler: 'select_to_beginning', policy: .direct }, mut cx)
	// Source L479.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_end', handler: 'select_to_end', policy: .direct }, mut cx)
	// Source L480.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_all', handler: 'select_all', policy: .direct }, mut cx)
	// Source L481.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_all_matches', handler: 'select_all_matches', policy: .log_error }, mut cx)
	// Source L484.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_line', handler: 'select_line', policy: .direct }, mut cx)
	// Source L485.
	register_action(e.editor_id, ActionBinding{ action_type: 'split_selection_into_lines', handler: 'split_selection_into_lines', policy: .direct }, mut cx)
	// Source L486.
	register_action(e.editor_id, ActionBinding{ action_type: 'add_selection_above', handler: 'add_selection_above', policy: .direct }, mut cx)
	// Source L487.
	register_action(e.editor_id, ActionBinding{ action_type: 'add_selection_below', handler: 'add_selection_below', policy: .direct }, mut cx)
	// Source L488.
	register_action(e.editor_id, ActionBinding{ action_type: 'insert_snippet_at_selections', handler: 'insert_snippet_at_selections', policy: .direct }, mut cx)
	// Source L489.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_next', handler: 'select_next', policy: .log_error }, mut cx)
	// Source L492.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_previous', handler: 'select_previous', policy: .log_error }, mut cx)
	// Source L495.
	register_action(e.editor_id, ActionBinding{ action_type: 'find_next_match', handler: 'find_next_match', policy: .log_error }, mut cx)
	// Source L498.
	register_action(e.editor_id, ActionBinding{ action_type: 'find_previous_match', handler: 'find_previous_match', policy: .log_error }, mut cx)
	// Source L501.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_larger_syntax_node', handler: 'select_larger_syntax_node', policy: .direct }, mut cx)
	// Source L502.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_smaller_syntax_node', handler: 'select_smaller_syntax_node', policy: .direct }, mut cx)
	// Source L503.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_next_syntax_node', handler: 'select_next_syntax_node', policy: .direct }, mut cx)
	// Source L504.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_prev_syntax_node', handler: 'select_prev_syntax_node', policy: .direct }, mut cx)
	// Source L505.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_start_of_larger_syntax_node', handler: 'select_to_start_of_larger_syntax_node', policy: .direct }, mut cx)
	// Source L510.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_to_end_of_larger_syntax_node', handler: 'select_to_end_of_larger_syntax_node', policy: .direct }, mut cx)
	// Source L511.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_start_of_larger_syntax_node', handler: 'move_to_start_of_larger_syntax_node', policy: .direct }, mut cx)
	// Source L512.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_end_of_larger_syntax_node', handler: 'move_to_end_of_larger_syntax_node', policy: .direct }, mut cx)
	// Source L513.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_enclosing_symbol', handler: 'select_enclosing_symbol', policy: .direct }, mut cx)
	// Source L514.
	register_action(e.editor_id, ActionBinding{ action_type: 'move_to_enclosing_bracket', handler: 'move_to_enclosing_bracket', policy: .direct }, mut cx)
	// Source L515.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_inside_delimiters', handler: 'select_inside_delimiters', policy: .direct }, mut cx)
	// Source L516.
	register_action(e.editor_id, ActionBinding{ action_type: 'select_around_delimiters', handler: 'select_around_delimiters', policy: .direct }, mut cx)
	// Source L517.
	register_action(e.editor_id, ActionBinding{ action_type: 'undo_selection', handler: 'undo_selection', policy: .direct }, mut cx)
	// Source L518.
	register_action(e.editor_id, ActionBinding{ action_type: 'redo_selection', handler: 'redo_selection', policy: .direct }, mut cx)
	// Source L520.
	if availability.multibuffer {
		register_action(e.editor_id, ActionBinding{ action_type: 'expand_excerpts', handler: 'expand_excerpts', policy: .direct }, mut cx)
	}
	// Source L521.
	if availability.multibuffer {
		register_action(e.editor_id, ActionBinding{ action_type: 'expand_excerpts_up', handler: 'expand_excerpts_up', policy: .direct }, mut cx)
	}
	// Source L522.
	if availability.multibuffer {
		register_action(e.editor_id, ActionBinding{ action_type: 'expand_excerpts_down', handler: 'expand_excerpts_down', policy: .direct }, mut cx)
	}
	// Source L524.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_diagnostic', handler: 'go_to_diagnostic', policy: .direct }, mut cx)
	// Source L525.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_prev_diagnostic', handler: 'go_to_prev_diagnostic', policy: .direct }, mut cx)
	// Source L526.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_next_hunk', handler: 'go_to_next_hunk', policy: .direct }, mut cx)
	// Source L527.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_prev_hunk', handler: 'go_to_prev_hunk', policy: .direct }, mut cx)
	// Source L528.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_next_document_highlight', handler: 'go_to_next_document_highlight', policy: .direct }, mut cx)
	// Source L529.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_prev_document_highlight', handler: 'go_to_prev_document_highlight', policy: .direct }, mut cx)
	// Source L531.
	if availability.lsp_data {
		register_action(e.editor_id, ActionBinding{ action_type: 'open_definition_locations', handler: 'open_definition_locations', policy: .direct }, mut cx)
	}
	// Source L533.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_definition', handler: 'go_to_definition', policy: .detach_log_error }, mut cx)
	// Source L538.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_definition_split', handler: 'go_to_definition_split', policy: .detach_log_error }, mut cx)
	// Source L543.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_declaration', handler: 'go_to_declaration', policy: .detach_log_error }, mut cx)
	// Source L548.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_declaration_split', handler: 'go_to_declaration_split', policy: .detach_log_error }, mut cx)
	// Source L553.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_implementation', handler: 'go_to_implementation', policy: .detach_log_error }, mut cx)
	// Source L558.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_implementation_split', handler: 'go_to_implementation_split', policy: .detach_log_error }, mut cx)
	// Source L563.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_type_definition', handler: 'go_to_type_definition', policy: .detach_log_error }, mut cx)
	// Source L568.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_type_definition_split', handler: 'go_to_type_definition_split', policy: .detach_log_error }, mut cx)
	// Source L573.
	register_action(e.editor_id, ActionBinding{ action_type: 'open_url', handler: 'open_url', policy: .direct }, mut cx)
	// Source L574.
	register_action(e.editor_id, ActionBinding{ action_type: 'open_selected_filename', handler: 'open_selected_filename', policy: .direct }, mut cx)
	// Source L575.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold', handler: 'fold', policy: .direct }, mut cx)
	// Source L576.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level', handler: 'fold_at_level', policy: .direct }, mut cx)
	// Source L577.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_1', handler: 'fold_at_level_1', policy: .direct }, mut cx)
	// Source L578.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_2', handler: 'fold_at_level_2', policy: .direct }, mut cx)
	// Source L579.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_3', handler: 'fold_at_level_3', policy: .direct }, mut cx)
	// Source L580.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_4', handler: 'fold_at_level_4', policy: .direct }, mut cx)
	// Source L581.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_5', handler: 'fold_at_level_5', policy: .direct }, mut cx)
	// Source L582.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_6', handler: 'fold_at_level_6', policy: .direct }, mut cx)
	// Source L583.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_7', handler: 'fold_at_level_7', policy: .direct }, mut cx)
	// Source L584.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_8', handler: 'fold_at_level_8', policy: .direct }, mut cx)
	// Source L585.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_level_9', handler: 'fold_at_level_9', policy: .direct }, mut cx)
	// Source L586.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_at_current_indentation_level', handler: 'fold_at_current_indentation_level', policy: .direct }, mut cx)
	// Source L587.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_all', handler: 'fold_all', policy: .direct }, mut cx)
	// Source L588.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_function_bodies', handler: 'fold_function_bodies', policy: .direct }, mut cx)
	// Source L589.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_recursive', handler: 'fold_recursive', policy: .direct }, mut cx)
	// Source L590.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_fold', handler: 'toggle_fold', policy: .direct }, mut cx)
	// Source L591.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_fold_recursive', handler: 'toggle_fold_recursive', policy: .direct }, mut cx)
	// Source L592.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_fold_all', handler: 'toggle_fold_all', policy: .direct }, mut cx)
	// Source L593.
	register_action(e.editor_id, ActionBinding{ action_type: 'unfold_lines', handler: 'unfold_lines', policy: .direct }, mut cx)
	// Source L594.
	register_action(e.editor_id, ActionBinding{ action_type: 'unfold_recursive', handler: 'unfold_recursive', policy: .direct }, mut cx)
	// Source L595.
	register_action(e.editor_id, ActionBinding{ action_type: 'unfold_all', handler: 'unfold_all', policy: .direct }, mut cx)
	// Source L596.
	register_action(e.editor_id, ActionBinding{ action_type: 'fold_selected_ranges', handler: 'fold_selected_ranges', policy: .direct }, mut cx)
	// Source L597.
	register_action(e.editor_id, ActionBinding{ action_type: 'set_mark', handler: 'set_mark', policy: .direct }, mut cx)
	// Source L598.
	register_action(e.editor_id, ActionBinding{ action_type: 'save_location', handler: 'save_location', policy: .direct }, mut cx)
	// Source L599.
	register_action(e.editor_id, ActionBinding{ action_type: 'swap_selection_ends', handler: 'swap_selection_ends', policy: .direct }, mut cx)
	// Source L600.
	register_action(e.editor_id, ActionBinding{ action_type: 'show_completions', handler: 'show_completions', policy: .direct }, mut cx)
	// Source L601.
	register_action(e.editor_id, ActionBinding{ action_type: 'show_word_completions', handler: 'show_word_completions', policy: .direct }, mut cx)
	// Source L602.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_code_actions', handler: 'toggle_code_actions', policy: .direct }, mut cx)
	// Source L603.
	register_action(e.editor_id, ActionBinding{ action_type: 'open_excerpts', handler: 'open_excerpts', policy: .direct }, mut cx)
	// Source L604.
	register_action(e.editor_id, ActionBinding{ action_type: 'open_excerpts_in_split', handler: 'open_excerpts_in_split', policy: .direct }, mut cx)
	// Source L605.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_soft_wrap', handler: 'toggle_soft_wrap', policy: .direct }, mut cx)
	// Source L606.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_tab_bar', handler: 'toggle_tab_bar', policy: .direct }, mut cx)
	// Source L607.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_breadcrumb', handler: 'toggle_breadcrumb', policy: .direct }, mut cx)
	// Source L608.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_line_numbers', handler: 'toggle_line_numbers', policy: .direct }, mut cx)
	// Source L609.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_relative_line_numbers', handler: 'toggle_relative_line_numbers', policy: .direct }, mut cx)
	// Source L610.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_indent_guides', handler: 'toggle_indent_guides', policy: .direct }, mut cx)
	// Source L611.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_inline_values', handler: 'toggle_inline_values', policy: .direct }, mut cx)
	// Source L612.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_edit_predictions', handler: 'toggle_edit_predictions', policy: .direct }, mut cx)
	// Source L614.
	if availability.lsp_data {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_inlay_hints', handler: 'toggle_inlay_hints', policy: .direct }, mut cx)
	}
	// Source L616.
	if availability.lsp_data && availability.can_accept_inlay_hint {
		register_action(e.editor_id, ActionBinding{ action_type: 'accept_inlay_hint', handler: 'accept_inlay_hint', policy: .direct }, mut cx)
	}
	// Source L618.
	if availability.lsp_data {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_code_lens_action', handler: 'toggle_code_lens_action', policy: .direct }, mut cx)
	}
	// Source L619.
	if availability.lsp_data {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_semantic_highlights', handler: 'toggle_semantic_highlights', policy: .direct }, mut cx)
	}
	// Source L620.
	if availability.lsp_data {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_diagnostics', handler: 'toggle_diagnostics', policy: .direct }, mut cx)
	}
	// Source L623.
	if availability.inline_diagnostics {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_inline_diagnostics', handler: 'toggle_inline_diagnostics', policy: .direct }, mut cx)
	}
	// Source L626.
	if availability.supports_minimap {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_minimap', handler: 'toggle_minimap', policy: .direct }, mut cx)
	}
	// Source L628.
	register_action(e.editor_id, ActionBinding{ action_type: 'hover_popover.hover', handler: 'hover_popover.hover', policy: .direct }, mut cx)
	// Source L629.
	register_action(e.editor_id, ActionBinding{ action_type: 'reveal_in_finder', handler: 'reveal_in_finder', policy: .direct }, mut cx)
	// Source L630.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy_path', handler: 'copy_path', policy: .direct }, mut cx)
	// Source L631.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy_relative_path', handler: 'copy_relative_path', policy: .direct }, mut cx)
	// Source L632.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy_file_name', handler: 'copy_file_name', policy: .direct }, mut cx)
	// Source L633.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy_file_name_without_extension', handler: 'copy_file_name_without_extension', policy: .direct }, mut cx)
	// Source L634.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy_highlight_json', handler: 'copy_highlight_json', policy: .direct }, mut cx)
	// Source L635.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy_permalink_to_line', handler: 'copy_permalink_to_line', policy: .direct }, mut cx)
	// Source L636.
	register_action(e.editor_id, ActionBinding{ action_type: 'open_permalink_to_line', handler: 'open_permalink_to_line', policy: .direct }, mut cx)
	// Source L637.
	register_action(e.editor_id, ActionBinding{ action_type: 'copy_file_location', handler: 'copy_file_location', policy: .direct }, mut cx)
	// Source L638.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_git_blame', handler: 'toggle_git_blame', policy: .direct }, mut cx)
	// Source L639.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_git_blame_inline', handler: 'toggle_git_blame_inline', policy: .direct }, mut cx)
	// Source L641.
	if availability.blame {
		register_action(e.editor_id, ActionBinding{ action_type: 'open_git_blame_commit', handler: 'open_git_blame_commit', policy: .direct }, mut cx)
	}
	// Source L645.
	if availability.blame && availability.blame_revision_target {
		register_action(e.editor_id, ActionBinding{ action_type: 'blame_revision', handler: 'blame_revision', policy: .direct }, mut cx)
	}
	// Source L650.
	if availability.blame && availability.blame_previous_revision_target {
		register_action(e.editor_id, ActionBinding{ action_type: 'blame_previous_revision', handler: 'blame_previous_revision', policy: .direct }, mut cx)
	}
	// Source L653.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_selected_diff_hunks', handler: 'toggle_selected_diff_hunks', policy: .direct }, mut cx)
	// Source L654.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_staged_selected_diff_hunks', handler: 'toggle_staged_selected_diff_hunks', policy: .direct }, mut cx)
	// Source L655.
	register_action(e.editor_id, ActionBinding{ action_type: 'stage_and_next', handler: 'stage_and_next', policy: .direct }, mut cx)
	// Source L656.
	register_action(e.editor_id, ActionBinding{ action_type: 'unstage_and_next', handler: 'unstage_and_next', policy: .direct }, mut cx)
	// Source L657.
	register_action(e.editor_id, ActionBinding{ action_type: 'expand_all_diff_hunks', handler: 'expand_all_diff_hunks', policy: .direct }, mut cx)
	// Source L658.
	register_action(e.editor_id, ActionBinding{ action_type: 'collapse_all_diff_hunks', handler: 'collapse_all_diff_hunks', policy: .direct }, mut cx)
	// Source L659.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_all_diff_hunks', handler: 'toggle_all_diff_hunks', policy: .direct }, mut cx)
	// Source L660.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_review_comments_expanded', handler: 'toggle_review_comments_expanded', policy: .direct }, mut cx)
	// Source L661.
	register_action(e.editor_id, ActionBinding{ action_type: 'submit_diff_review_comment_action', handler: 'submit_diff_review_comment_action', policy: .direct }, mut cx)
	// Source L662.
	register_action(e.editor_id, ActionBinding{ action_type: 'edit_review_comment', handler: 'edit_review_comment', policy: .direct }, mut cx)
	// Source L663.
	register_action(e.editor_id, ActionBinding{ action_type: 'delete_review_comment', handler: 'delete_review_comment', policy: .direct }, mut cx)
	// Source L664.
	register_action(e.editor_id, ActionBinding{ action_type: 'confirm_edit_review_comment_action', handler: 'confirm_edit_review_comment_action', policy: .direct }, mut cx)
	// Source L665.
	register_action(e.editor_id, ActionBinding{ action_type: 'cancel_edit_review_comment_action', handler: 'cancel_edit_review_comment_action', policy: .direct }, mut cx)
	// Source L666.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_previous_change', handler: 'go_to_previous_change', policy: .direct }, mut cx)
	// Source L667.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_next_change', handler: 'go_to_next_change', policy: .direct }, mut cx)
	// Source L668.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_prev_reference', handler: 'go_to_prev_reference', policy: .direct }, mut cx)
	// Source L669.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_next_reference', handler: 'go_to_next_reference', policy: .direct }, mut cx)
	// Source L670.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_previous_symbol', handler: 'go_to_previous_symbol', policy: .direct }, mut cx)
	// Source L671.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_next_symbol', handler: 'go_to_next_symbol', policy: .direct }, mut cx)
	// Source L672.
	register_action(e.editor_id, ActionBinding{ action_type: 'restart_language_server', handler: 'restart_language_server', policy: .direct }, mut cx)
	// Source L673.
	register_action(e.editor_id, ActionBinding{ action_type: 'stop_language_server', handler: 'stop_language_server', policy: .direct }, mut cx)
	// Source L674.
	register_action(e.editor_id, ActionBinding{ action_type: 'show_character_palette', handler: 'show_character_palette', policy: .direct }, mut cx)
	// Source L675.
	register_action(e.editor_id, ActionBinding{ action_type: 'compose_completion', handler: 'compose_completion', policy: .optional_notify }, mut cx)
	// Source L682.
	register_action(e.editor_id, ActionBinding{ action_type: 'find_all_references', handler: 'find_all_references', policy: .optional_log }, mut cx)
	// Source L689.
	register_action(e.editor_id, ActionBinding{ action_type: 'show_signature_help', handler: 'show_signature_help', policy: .direct }, mut cx)
	// Source L690.
	register_action(e.editor_id, ActionBinding{ action_type: 'signature_help_prev', handler: 'signature_help_prev', policy: .direct }, mut cx)
	// Source L691.
	register_action(e.editor_id, ActionBinding{ action_type: 'signature_help_next', handler: 'signature_help_next', policy: .direct }, mut cx)
	// Source L692.
	register_action(e.editor_id, ActionBinding{ action_type: 'show_edit_prediction', handler: 'show_edit_prediction', policy: .direct }, mut cx)
	// Source L693.
	register_action(e.editor_id, ActionBinding{ action_type: 'context_menu_first', handler: 'context_menu_first', policy: .direct }, mut cx)
	// Source L694.
	register_action(e.editor_id, ActionBinding{ action_type: 'context_menu_prev', handler: 'context_menu_prev', policy: .direct }, mut cx)
	// Source L695.
	register_action(e.editor_id, ActionBinding{ action_type: 'context_menu_next', handler: 'context_menu_next', policy: .direct }, mut cx)
	// Source L696.
	register_action(e.editor_id, ActionBinding{ action_type: 'context_menu_last', handler: 'context_menu_last', policy: .direct }, mut cx)
	// Source L697.
	register_action(e.editor_id, ActionBinding{ action_type: 'display_cursor_names', handler: 'display_cursor_names', policy: .direct }, mut cx)
	// Source L698.
	register_action(e.editor_id, ActionBinding{ action_type: 'open_active_item_in_terminal', handler: 'open_active_item_in_terminal', policy: .direct }, mut cx)
	// Source L699.
	register_action(e.editor_id, ActionBinding{ action_type: 'spawn_nearest_task', handler: 'spawn_nearest_task', policy: .direct }, mut cx)
	// Source L700.
	register_action(e.editor_id, ActionBinding{ action_type: 'open_selections_in_multibuffer', handler: 'open_selections_in_multibuffer', policy: .direct }, mut cx)
	// Source L701.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_bookmark', handler: 'toggle_bookmark', policy: .direct }, mut cx)
	// Source L702.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_bookmark_with_label', handler: 'toggle_bookmark_with_label', policy: .direct }, mut cx)
	// Source L703.
	register_action(e.editor_id, ActionBinding{ action_type: 'edit_bookmark', handler: 'edit_bookmark', policy: .direct }, mut cx)
	// Source L704.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_next_bookmark', handler: 'go_to_next_bookmark', policy: .direct }, mut cx)
	// Source L705.
	register_action(e.editor_id, ActionBinding{ action_type: 'go_to_previous_bookmark', handler: 'go_to_previous_bookmark', policy: .direct }, mut cx)
	// Source L706.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_breakpoint', handler: 'toggle_breakpoint', policy: .direct }, mut cx)
	// Source L707.
	register_action(e.editor_id, ActionBinding{ action_type: 'edit_log_breakpoint', handler: 'edit_log_breakpoint', policy: .direct }, mut cx)
	// Source L708.
	register_action(e.editor_id, ActionBinding{ action_type: 'enable_breakpoint', handler: 'enable_breakpoint', policy: .direct }, mut cx)
	// Source L709.
	register_action(e.editor_id, ActionBinding{ action_type: 'disable_breakpoint', handler: 'disable_breakpoint', policy: .direct }, mut cx)
	// Source L710.
	register_action(e.editor_id, ActionBinding{ action_type: 'toggle_read_only', handler: 'toggle_read_only', policy: .direct }, mut cx)
	// Source L711.
	register_action(e.editor_id, ActionBinding{ action_type: 'reload_file', handler: 'reload_file', policy: .direct }, mut cx)
	// Source L714.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'newline', handler: 'newline', policy: .direct }, mut cx)
	}
	// Source L715.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'newline_above', handler: 'newline_above', policy: .direct }, mut cx)
	}
	// Source L716.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'newline_below', handler: 'newline_below', policy: .direct }, mut cx)
	}
	// Source L717.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'backspace', handler: 'backspace', policy: .direct }, mut cx)
	}
	// Source L718.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'delete', handler: 'delete', policy: .direct }, mut cx)
	}
	// Source L719.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'tab', handler: 'tab', policy: .direct }, mut cx)
	}
	// Source L720.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'backtab', handler: 'backtab', policy: .direct }, mut cx)
	}
	// Source L721.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'indent', handler: 'indent', policy: .direct }, mut cx)
	}
	// Source L722.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'outdent', handler: 'outdent', policy: .direct }, mut cx)
	}
	// Source L723.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'autoindent', handler: 'autoindent', policy: .direct }, mut cx)
	}
	// Source L724.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'delete_line', handler: 'delete_line', policy: .direct }, mut cx)
	}
	// Source L725.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'join_lines', handler: 'join_lines', policy: .direct }, mut cx)
	}
	// Source L726.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'sort_lines_by_length', handler: 'sort_lines_by_length', policy: .direct }, mut cx)
	}
	// Source L727.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'sort_lines_case_sensitive', handler: 'sort_lines_case_sensitive', policy: .direct }, mut cx)
	}
	// Source L728.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'sort_lines_case_insensitive', handler: 'sort_lines_case_insensitive', policy: .direct }, mut cx)
	}
	// Source L729.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'unique_lines_case_insensitive', handler: 'unique_lines_case_insensitive', policy: .direct }, mut cx)
	}
	// Source L730.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'unique_lines_case_sensitive', handler: 'unique_lines_case_sensitive', policy: .direct }, mut cx)
	}
	// Source L731.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'reverse_lines', handler: 'reverse_lines', policy: .direct }, mut cx)
	}
	// Source L732.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'shuffle_lines', handler: 'shuffle_lines', policy: .direct }, mut cx)
	}
	// Source L733.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'rotate_selections_forward', handler: 'rotate_selections_forward', policy: .direct }, mut cx)
	}
	// Source L734.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'rotate_selections_backward', handler: 'rotate_selections_backward', policy: .direct }, mut cx)
	}
	// Source L735.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_indentation_to_spaces', handler: 'convert_indentation_to_spaces', policy: .direct }, mut cx)
	}
	// Source L736.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_indentation_to_tabs', handler: 'convert_indentation_to_tabs', policy: .direct }, mut cx)
	}
	// Source L737.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_upper_case', handler: 'convert_to_upper_case', policy: .direct }, mut cx)
	}
	// Source L738.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_lower_case', handler: 'convert_to_lower_case', policy: .direct }, mut cx)
	}
	// Source L739.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_title_case', handler: 'convert_to_title_case', policy: .direct }, mut cx)
	}
	// Source L740.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_snake_case', handler: 'convert_to_snake_case', policy: .direct }, mut cx)
	}
	// Source L741.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_kebab_case', handler: 'convert_to_kebab_case', policy: .direct }, mut cx)
	}
	// Source L742.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_upper_camel_case', handler: 'convert_to_upper_camel_case', policy: .direct }, mut cx)
	}
	// Source L743.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_lower_camel_case', handler: 'convert_to_lower_camel_case', policy: .direct }, mut cx)
	}
	// Source L744.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_opposite_case', handler: 'convert_to_opposite_case', policy: .direct }, mut cx)
	}
	// Source L745.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_sentence_case', handler: 'convert_to_sentence_case', policy: .direct }, mut cx)
	}
	// Source L746.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_case', handler: 'toggle_case', policy: .direct }, mut cx)
	}
	// Source L747.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_rot13', handler: 'convert_to_rot13', policy: .direct }, mut cx)
	}
	// Source L748.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_rot47', handler: 'convert_to_rot47', policy: .direct }, mut cx)
	}
	// Source L749.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_to_base64', handler: 'convert_to_base64', policy: .direct }, mut cx)
	}
	// Source L750.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'convert_from_base64', handler: 'convert_from_base64', policy: .direct }, mut cx)
	}
	// Source L751.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'delete_to_previous_word_start', handler: 'delete_to_previous_word_start', policy: .direct }, mut cx)
	}
	// Source L752.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'delete_to_previous_subword_start', handler: 'delete_to_previous_subword_start', policy: .direct }, mut cx)
	}
	// Source L753.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'delete_to_next_word_end', handler: 'delete_to_next_word_end', policy: .direct }, mut cx)
	}
	// Source L754.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'delete_to_next_subword_end', handler: 'delete_to_next_subword_end', policy: .direct }, mut cx)
	}
	// Source L755.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'delete_to_beginning_of_line', handler: 'delete_to_beginning_of_line', policy: .direct }, mut cx)
	}
	// Source L756.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'delete_to_end_of_line', handler: 'delete_to_end_of_line', policy: .direct }, mut cx)
	}
	// Source L757.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'cut_to_end_of_line', handler: 'cut_to_end_of_line', policy: .direct }, mut cx)
	}
	// Source L758.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'duplicate_line_up', handler: 'duplicate_line_up', policy: .direct }, mut cx)
	}
	// Source L759.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'duplicate_line_down', handler: 'duplicate_line_down', policy: .direct }, mut cx)
	}
	// Source L760.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'duplicate_selection', handler: 'duplicate_selection', policy: .direct }, mut cx)
	}
	// Source L761.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'move_line_up', handler: 'move_line_up', policy: .direct }, mut cx)
	}
	// Source L762.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'move_line_down', handler: 'move_line_down', policy: .direct }, mut cx)
	}
	// Source L763.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'transpose', handler: 'transpose', policy: .direct }, mut cx)
	}
	// Source L764.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'rewrap', handler: 'rewrap', policy: .rewrap }, mut cx)
	}
	// Source L767.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'cut', handler: 'cut', policy: .direct }, mut cx)
	}
	// Source L768.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'kill_ring_cut', handler: 'kill_ring_cut', policy: .direct }, mut cx)
	}
	// Source L769.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'kill_ring_yank', handler: 'kill_ring_yank', policy: .direct }, mut cx)
	}
	// Source L770.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'paste', handler: 'paste', policy: .direct }, mut cx)
	}
	// Source L771.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'undo', handler: 'undo', policy: .direct }, mut cx)
	}
	// Source L772.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'redo', handler: 'redo', policy: .direct }, mut cx)
	}
	// Source L773.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_comments', handler: 'toggle_comments', policy: .direct }, mut cx)
	}
	// Source L774.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_block_comments', handler: 'toggle_block_comments', policy: .direct }, mut cx)
	}
	// Source L775.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'toggle_markdown_block_quote', handler: 'toggle_markdown_block_quote', policy: .direct }, mut cx)
	}
	// Source L776.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'unwrap_syntax_node', handler: 'unwrap_syntax_node', policy: .direct }, mut cx)
	}
	// Source L777.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'accept_next_word_edit_prediction', handler: 'accept_next_word_edit_prediction', policy: .direct }, mut cx)
	}
	// Source L778.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'accept_next_line_edit_prediction', handler: 'accept_next_line_edit_prediction', policy: .direct }, mut cx)
	}
	// Source L779.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'accept_edit_prediction', handler: 'accept_edit_prediction', policy: .direct }, mut cx)
	}
	// Source L780.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'restore_file', handler: 'restore_file', policy: .direct }, mut cx)
	}
	// Source L781.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'git_restore', handler: 'git_restore', policy: .direct }, mut cx)
	}
	// Source L782.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'restore_and_next', handler: 'restore_and_next', policy: .direct }, mut cx)
	}
	// Source L783.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'apply_all_diff_hunks', handler: 'apply_all_diff_hunks', policy: .direct }, mut cx)
	}
	// Source L784.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'apply_selected_diff_hunks', handler: 'apply_selected_diff_hunks', policy: .direct }, mut cx)
	}
	// Source L785.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'insert_uuid_v4', handler: 'insert_uuid_v4', policy: .direct }, mut cx)
	}
	// Source L786.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'insert_uuid_v7', handler: 'insert_uuid_v7', policy: .direct }, mut cx)
	}
	// Source L787.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'align_selections', handler: 'align_selections', policy: .direct }, mut cx)
	}
	// Source L789.
	if !availability.read_only && availability.wrap_selections_in_tag {
		register_action(e.editor_id, ActionBinding{ action_type: 'wrap_selections_in_tag', handler: 'wrap_selections_in_tag', policy: .direct }, mut cx)
	}
	// Source L791.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'handle_input', handler: 'handle_input', policy: .handle_input }, mut cx)
	}
	// Source L801.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'format', handler: 'format', policy: .optional_notify }, mut cx)
	}
	// Source L809.
	if !availability.read_only && availability.can_format_selections {
		register_action(e.editor_id, ActionBinding{ action_type: 'format_selections', handler: 'format_selections', policy: .optional_notify }, mut cx)
	}
	// Source L817.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'organize_imports', handler: 'organize_imports', policy: .optional_notify }, mut cx)
	}
	// Source L824.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'confirm_completion', handler: 'confirm_completion', policy: .optional_notify }, mut cx)
	}
	// Source L831.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'confirm_completion_replace', handler: 'confirm_completion_replace', policy: .optional_notify }, mut cx)
	}
	// Source L838.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'confirm_completion_insert', handler: 'confirm_completion_insert', policy: .optional_notify }, mut cx)
	}
	// Source L845.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'confirm_code_action', handler: 'confirm_code_action', policy: .optional_notify }, mut cx)
	}
	// Source L852.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'rename', handler: 'rename', policy: .optional_notify }, mut cx)
	}
	// Source L859.
	if !availability.read_only {
		register_action(e.editor_id, ActionBinding{ action_type: 'confirm_rename', handler: 'confirm_rename', policy: .optional_notify }, mut cx)
	}
}
