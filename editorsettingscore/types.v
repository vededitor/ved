// SPDX-License-Identifier: GPL-3.0-or-later
module editorsettingscore

pub struct EditorSettings implements Owned, IClone {
pub:
 cursor_blink bool @[required]
 cursor_shape ?CursorShape @[required]
 cursor_animation CursorAnimationSettings @[required]
 current_line_highlight CurrentLineHighlight @[required]
 selection_highlight bool @[required]
 rounded_selection bool @[required]
 lsp_highlight_debounce DelayMs @[required]
 hover_popover_enabled bool @[required]
 hover_popover_delay DelayMs @[required]
 hover_popover_sticky bool @[required]
 hover_popover_hiding_delay DelayMs @[required]
 toolbar Toolbar @[required]
 scrollbar Scrollbar @[required]
 minimap Minimap @[required]
 gutter Gutter @[required]
 scroll_beyond_last_line ScrollBeyondLastLine @[required]
 vertical_scroll_margin f64 @[required]
 autoscroll_on_clicks bool @[required]
 horizontal_scroll_margin f32 @[required]
 scroll_sensitivity f32 @[required]
 mouse_wheel_zoom bool @[required]
 fast_scroll_sensitivity f32 @[required]
 sticky_scroll StickyScroll @[required]
 relative_line_numbers RelativeLineNumbers @[required]
 seed_search_query_from_cursor SeedQuerySetting @[required]
 use_smartcase_search bool @[required]
 multi_cursor_modifier MultiCursorModifier @[required]
 redact_private_values bool @[required]
 expand_excerpt_lines u32 @[required]
 excerpt_context_lines u32 @[required]
 middle_click_paste bool @[required]
 double_click_in_multibuffer DoubleClickInMultibuffer @[required]
 search_wrap bool @[required]
 search SearchSettings @[required]
 auto_signature_help bool @[required]
 language_detection bool @[required]
 show_signature_help_after_edits bool @[required]
 go_to_definition_fallback GoToDefinitionFallback @[required]
 go_to_definition_scroll_strategy GoToDefinitionScrollStrategy @[required]
 lsp_results_location OpenResultsIn @[required]
 jupyter Jupyter @[required]
 snippet_sort_order SnippetSortOrder @[required]
 diagnostics_max_severity ?DiagnosticSeverity @[required]
 inline_code_actions bool @[required]
 drag_and_drop_selection DragAndDropSelection @[required]
 code_lens CodeLens @[required]
 lsp_document_colors DocumentColorsRenderMode @[required]
 lsp_document_links bool @[required]
 minimum_contrast_for_highlights f32 @[required]
 completion_menu_scrollbar ShowScrollbar @[required]
 completion_detail_alignment CompletionDetailAlignment @[required]
 completion_menu_item_kind CompletionMenuItemKind @[required]
 diff_view_style DiffViewStyle @[required]
 minimum_split_diff_width f32 @[required]
 commit_view CommitViewSettings @[required]
 file_diff FileDiffSettings @[required]
}

pub struct CursorAnimationSettings implements Copy, IClone {
pub:
 enabled bool @[required]
}

pub struct CommitViewSettings implements Copy, IClone {
pub:
 expand_description bool @[required]
 expand_files bool @[required]
}

pub struct FileDiffSettings implements Copy, IClone {
pub:
 show_full_file bool @[required]
}

pub struct Jupyter implements Owned, IClone {
pub:
 enabled bool @[required]
}

pub struct StickyScroll implements Copy, IClone {
pub:
 enabled bool @[required]
}

pub struct Toolbar implements Owned, IClone {
pub:
 breadcrumbs bool @[required]
 quick_actions bool @[required]
 selections_menu bool @[required]
 agent_review bool @[required]
 code_actions bool @[required]
}

pub struct Scrollbar implements Copy, IClone {
pub:
 show ShowScrollbar @[required]
 git_diff bool @[required]
 selected_text bool @[required]
 selected_symbol bool @[required]
 search_results bool @[required]
 diagnostics ScrollbarDiagnostics @[required]
 cursors bool @[required]
 axes ScrollbarAxes @[required]
}

pub struct Minimap implements Copy, IClone {
pub:
 show ShowMinimap @[required]
 display_in DisplayIn @[required]
 thumb MinimapThumb @[required]
 thumb_border MinimapThumbBorder @[required]
 current_line_highlight ?CurrentLineHighlight @[required]
 max_width_columns NonZeroU32 @[required]
}

pub struct Gutter implements Copy, IClone {
pub:
 min_line_number_digits uint @[required]
 line_numbers bool @[required]
 runnables bool @[required]
 breakpoints bool @[required]
 bookmarks bool @[required]
 folds bool @[required]
 git_gutter_width GitGutterWidth @[required]
}

pub struct ScrollbarAxes implements Copy, IClone {
pub:
 horizontal bool @[required]
 vertical bool @[required]
}

pub struct DragAndDropSelection implements Copy, IClone {
pub:
 enabled bool
 delay DelayMs
}

pub struct SearchSettings implements Copy, IClone {
pub:
 button bool
 whole_word bool
 case_sensitive bool
 include_ignored bool
 regex bool
 center_on_match bool
 search_on_type bool
}

pub struct EditorSettingsScrollbarProxy implements Owned {}
