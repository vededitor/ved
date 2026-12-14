// SPDX-License-Identifier: GPL-3.0-or-later
module editorsettingscore

pub fn (minimap Minimap) minimap_enabled() bool { return minimap.show != .never }
pub fn (minimap Minimap) on_active_editor() bool { return minimap.display_in == .active_editor }
pub fn (minimap Minimap) with_show_override() Minimap {
 return Minimap{show: .always, display_in: minimap.display_in, thumb: minimap.thumb, thumb_border: minimap.thumb_border, current_line_highlight: minimap.current_line_highlight, max_width_columns: minimap.max_width_columns}
}
pub fn jupyter_enabled(app &App) bool { return app.settings.get().jupyter.enabled }
pub fn (_ &EditorSettingsScrollbarProxy) visibility(app &App) ShowScrollbar { return app.settings.get().scrollbar.show }
pub fn ui_scrollbar_settings_from_raw(value RawShowScrollbar) ShowScrollbar {
 return match value { .auto { .auto } .system { .system } .always { .always } .never { .never } }
}
pub fn from_settings(content &SettingsContent) EditorSettings {
 editor := content.editor.clone()
 cursor_animation := editor.cursor_animation or { panic('missing cursor_animation') }
 scrollbar := editor.scrollbar or { panic('missing scrollbar') }
 minimap := editor.minimap or { panic('missing minimap') }
 gutter := editor.gutter or { panic('missing gutter') }
 axes := scrollbar.axes or { panic('missing scrollbar.axes') }
 toolbar := editor.toolbar or { panic('missing toolbar') }
 search := editor.search or { panic('missing search') }
 drag_and_drop_selection := editor.drag_and_drop_selection or { panic('missing drag_and_drop_selection') }
 sticky_scroll := editor.sticky_scroll or { panic('missing sticky_scroll') }
 git := if value := content.git { value.clone() } else { panic('missing git') }
 commit_view := git.commit_view or { panic('missing git.commit_view') }
 file_diff := git.file_diff or { panic('missing git.file_diff') }
 return EditorSettings{
  cursor_blink: (editor.cursor_blink or { panic('missing editor.cursor_blink') })
  cursor_shape: if value := editor.cursor_shape { ?CursorShape(cursor_shape_from_raw(value)) } else { none }
  cursor_animation: CursorAnimationSettings{
   enabled: (cursor_animation.enabled or { panic('missing cursor_animation.enabled') })
  }
  current_line_highlight: (editor.current_line_highlight or { panic('missing editor.current_line_highlight') })
  selection_highlight: (editor.selection_highlight or { panic('missing editor.selection_highlight') })
  rounded_selection: (editor.rounded_selection or { panic('missing editor.rounded_selection') })
  lsp_highlight_debounce: (editor.lsp_highlight_debounce or { panic('missing editor.lsp_highlight_debounce') })
  hover_popover_enabled: (editor.hover_popover_enabled or { panic('missing editor.hover_popover_enabled') })
  hover_popover_delay: (editor.hover_popover_delay or { panic('missing editor.hover_popover_delay') })
  hover_popover_sticky: (editor.hover_popover_sticky or { panic('missing editor.hover_popover_sticky') })
  hover_popover_hiding_delay: (editor.hover_popover_hiding_delay or { panic('missing editor.hover_popover_hiding_delay') })
  toolbar: Toolbar{
   breadcrumbs: (toolbar.breadcrumbs or { panic('missing toolbar.breadcrumbs') })
   quick_actions: (toolbar.quick_actions or { panic('missing toolbar.quick_actions') })
   selections_menu: (toolbar.selections_menu or { panic('missing toolbar.selections_menu') })
   agent_review: (toolbar.agent_review or { panic('missing toolbar.agent_review') })
   code_actions: (toolbar.code_actions or { panic('missing toolbar.code_actions') })
  }
  scrollbar: Scrollbar{
   show: ui_scrollbar_settings_from_raw(scrollbar.show or { panic('missing scrollbar.show') })
   git_diff: (scrollbar.git_diff or { panic('missing scrollbar.git_diff') }) && (git.enabled or { panic('missing git.enabled') }).is_git_diff_enabled()
   selected_text: (scrollbar.selected_text or { panic('missing scrollbar.selected_text') })
   selected_symbol: (scrollbar.selected_symbol or { panic('missing scrollbar.selected_symbol') })
   search_results: (scrollbar.search_results or { panic('missing scrollbar.search_results') })
   diagnostics: (scrollbar.diagnostics or { panic('missing scrollbar.diagnostics') })
   cursors: (scrollbar.cursors or { panic('missing scrollbar.cursors') })
   axes: ScrollbarAxes{
    horizontal: (axes.horizontal or { panic('missing axes.horizontal') })
    vertical: (axes.vertical or { panic('missing axes.vertical') })
   }
  }
  minimap: Minimap{
   show: (minimap.show or { panic('missing minimap.show') })
   display_in: (minimap.display_in or { panic('missing minimap.display_in') })
   thumb: (minimap.thumb or { panic('missing minimap.thumb') })
   thumb_border: (minimap.thumb_border or { panic('missing minimap.thumb_border') })
   current_line_highlight: minimap.current_line_highlight
   max_width_columns: (minimap.max_width_columns or { panic('missing minimap.max_width_columns') })
  }
  gutter: Gutter{
   min_line_number_digits: (gutter.min_line_number_digits or { panic('missing gutter.min_line_number_digits') })
   line_numbers: (gutter.line_numbers or { panic('missing gutter.line_numbers') })
   runnables: (gutter.runnables or { panic('missing gutter.runnables') })
   breakpoints: (gutter.breakpoints or { panic('missing gutter.breakpoints') })
   bookmarks: (gutter.bookmarks or { panic('missing gutter.bookmarks') })
   folds: (gutter.folds or { panic('missing gutter.folds') })
   git_gutter_width: (gutter.git_gutter_width or { panic('missing gutter.git_gutter_width') })
  }
  scroll_beyond_last_line: (editor.scroll_beyond_last_line or { panic('missing editor.scroll_beyond_last_line') })
  vertical_scroll_margin: f64(editor.vertical_scroll_margin or { panic('missing editor.vertical_scroll_margin') })
  autoscroll_on_clicks: (editor.autoscroll_on_clicks or { panic('missing editor.autoscroll_on_clicks') })
  horizontal_scroll_margin: (editor.horizontal_scroll_margin or { panic('missing editor.horizontal_scroll_margin') })
  scroll_sensitivity: (editor.scroll_sensitivity or { panic('missing editor.scroll_sensitivity') })
  mouse_wheel_zoom: (editor.mouse_wheel_zoom or { panic('missing editor.mouse_wheel_zoom') })
  fast_scroll_sensitivity: (editor.fast_scroll_sensitivity or { panic('missing editor.fast_scroll_sensitivity') })
  sticky_scroll: StickyScroll{
   enabled: (sticky_scroll.enabled or { panic('missing sticky_scroll.enabled') })
  }
  relative_line_numbers: (editor.relative_line_numbers or { panic('missing editor.relative_line_numbers') })
  seed_search_query_from_cursor: (editor.seed_search_query_from_cursor or { panic('missing editor.seed_search_query_from_cursor') })
  use_smartcase_search: (editor.use_smartcase_search or { panic('missing editor.use_smartcase_search') })
  multi_cursor_modifier: (editor.multi_cursor_modifier or { panic('missing editor.multi_cursor_modifier') })
  redact_private_values: (editor.redact_private_values or { panic('missing editor.redact_private_values') })
  expand_excerpt_lines: (editor.expand_excerpt_lines or { panic('missing editor.expand_excerpt_lines') })
  excerpt_context_lines: (editor.excerpt_context_lines or { panic('missing editor.excerpt_context_lines') })
  middle_click_paste: (editor.middle_click_paste or { panic('missing editor.middle_click_paste') })
  double_click_in_multibuffer: (editor.double_click_in_multibuffer or { panic('missing editor.double_click_in_multibuffer') })
  search_wrap: (editor.search_wrap or { panic('missing editor.search_wrap') })
  search: SearchSettings{
   button: (search.button or { panic('missing search.button') })
   whole_word: (search.whole_word or { panic('missing search.whole_word') })
   case_sensitive: (search.case_sensitive or { panic('missing search.case_sensitive') })
   include_ignored: (search.include_ignored or { panic('missing search.include_ignored') })
   regex: (search.regex or { panic('missing search.regex') })
   center_on_match: (search.center_on_match or { panic('missing search.center_on_match') })
   search_on_type: (search.search_on_type or { panic('missing search.search_on_type') })
  }
  auto_signature_help: (editor.auto_signature_help or { panic('missing editor.auto_signature_help') })
  language_detection: (editor.language_detection or { panic('missing editor.language_detection') })
  show_signature_help_after_edits: (editor.show_signature_help_after_edits or { panic('missing editor.show_signature_help_after_edits') })
  go_to_definition_fallback: (editor.go_to_definition_fallback or { panic('missing editor.go_to_definition_fallback') })
  go_to_definition_scroll_strategy: (editor.go_to_definition_scroll_strategy or { panic('missing editor.go_to_definition_scroll_strategy') })
  lsp_results_location: (editor.lsp_results_location or { panic('missing editor.lsp_results_location') })
  jupyter: Jupyter{enabled: ((editor.jupyter or { panic('missing jupyter') }).enabled or { panic('missing jupyter.enabled') })}
  snippet_sort_order: (editor.snippet_sort_order or { panic('missing editor.snippet_sort_order') })
  diagnostics_max_severity: if value := editor.diagnostics_max_severity { ?DiagnosticSeverity(severity_from_raw(value)) } else { none }
  inline_code_actions: (editor.inline_code_actions or { panic('missing editor.inline_code_actions') })
  drag_and_drop_selection: DragAndDropSelection{
   enabled: (drag_and_drop_selection.enabled or { panic('missing drag_and_drop_selection.enabled') })
   delay: (drag_and_drop_selection.delay or { panic('missing drag_and_drop_selection.delay') })
  }
  code_lens: (editor.code_lens or { panic('missing editor.code_lens') })
  lsp_document_colors: (editor.lsp_document_colors or { panic('missing editor.lsp_document_colors') })
  lsp_document_links: (editor.lsp_document_links or { panic('missing editor.lsp_document_links') })
  minimum_contrast_for_highlights: (editor.minimum_contrast_for_highlights or { panic('missing editor.minimum_contrast_for_highlights') }).value
  completion_menu_scrollbar: ui_scrollbar_settings_from_raw(editor.completion_menu_scrollbar or { panic('missing editor.completion_menu_scrollbar') })
  completion_detail_alignment: (editor.completion_detail_alignment or { panic('missing editor.completion_detail_alignment') })
  completion_menu_item_kind: (editor.completion_menu_item_kind or { panic('missing editor.completion_menu_item_kind') })
  diff_view_style: (editor.diff_view_style or { panic('missing editor.diff_view_style') })
  minimum_split_diff_width: (editor.minimum_split_diff_width or { panic('missing editor.minimum_split_diff_width') })
  commit_view: CommitViewSettings{
   expand_description: (commit_view.expand_description or { panic('missing commit_view.expand_description') })
   expand_files: (commit_view.expand_files or { panic('missing commit_view.expand_files') })
  }
  file_diff: FileDiffSettings{
   show_full_file: (file_diff.show_full_file or { panic('missing file_diff.show_full_file') })
  }
 }
}
