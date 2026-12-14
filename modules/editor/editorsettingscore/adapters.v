// SPDX-License-Identifier: GPL-3.0-or-later
module editorsettingscore

import sync.arc

pub enum RelativeLineNumbers { disabled enabled wrapped }
pub enum CompletionDetailAlignment { left right }
pub enum CompletionMenuItemKind { off symbol }
pub enum CodeLens { off on menu }
pub enum DocumentColorsRenderMode { none inlay border background }
pub enum CurrentLineHighlight { none gutter line all }
pub enum SeedQuerySetting { always selection never }
pub enum DoubleClickInMultibuffer { select open }
pub enum MinimapThumb { hover always }
pub enum MinimapThumbBorder { full left_open right_open left_only none }
pub enum ScrollbarDiagnostics { all information warning error none }
pub enum MultiCursorModifier { alt cmd_or_ctrl }
pub enum ScrollBeyondLastLine { off one_page vertical_scroll_margin }
pub enum CursorShape { bar block underline hollow }
pub enum GoToDefinitionFallback { none find_all_references }
pub enum OpenResultsIn { multi_buffer picker }
pub enum GoToDefinitionScrollStrategy { center minimum top preserve }
pub enum SnippetSortOrder { top inline bottom none }
pub enum DiffViewStyle { unified split }
pub enum ShowMinimap { auto always never }
pub enum DisplayIn { all_editors active_editor }
pub enum RawCursorShape { bar block underline hollow }
pub enum RawShowScrollbar { auto system always never }
pub enum ShowScrollbar { auto system always never }
pub enum RawDiagnosticSeverity { off error warning info hint all }
pub enum DiagnosticSeverity { off error warning info hint }
pub type DelayMs = u64
pub enum GutterWidthKind { default custom }
pub struct GitGutterWidth implements Copy, IClone { pub: kind GutterWidthKind custom_pixels f32 }
pub struct NonZeroU32 implements Copy, IClone { value u32 @[required] }
pub fn non_zero_u32(value u32) !NonZeroU32 { if value == 0 { return error('NonZeroU32 cannot contain zero') }; return NonZeroU32{value: value} }
pub fn (value NonZeroU32) get() u32 { return value.value }
pub struct MinimumContrast implements Copy, IClone { pub: value f32 }
pub struct GitEnabledSettings implements Copy, IClone { pub: disable_git ?bool enable_status ?bool enable_diff ?bool }
pub fn (settings GitEnabledSettings) is_git_diff_enabled() bool { return !(settings.disable_git or { false }) && (settings.enable_diff or { true }) }

pub struct EditorContent implements Owned, IClone {
pub:
 cursor_blink ?bool
 cursor_shape ?RawCursorShape
 cursor_animation ?CursorAnimationSettingsContent
 current_line_highlight ?CurrentLineHighlight
 selection_highlight ?bool
 rounded_selection ?bool
 lsp_highlight_debounce ?DelayMs
 hover_popover_enabled ?bool
 hover_popover_delay ?DelayMs
 hover_popover_sticky ?bool
 hover_popover_hiding_delay ?DelayMs
 toolbar ?ToolbarContent
 scrollbar ?ScrollbarContent
 minimap ?MinimapContent
 gutter ?GutterContent
 scroll_beyond_last_line ?ScrollBeyondLastLine
 vertical_scroll_margin ?f32
 autoscroll_on_clicks ?bool
 horizontal_scroll_margin ?f32
 scroll_sensitivity ?f32
 mouse_wheel_zoom ?bool
 fast_scroll_sensitivity ?f32
 sticky_scroll ?StickyScrollContent
 relative_line_numbers ?RelativeLineNumbers
 seed_search_query_from_cursor ?SeedQuerySetting
 use_smartcase_search ?bool
 multi_cursor_modifier ?MultiCursorModifier
 redact_private_values ?bool
 expand_excerpt_lines ?u32
 excerpt_context_lines ?u32
 middle_click_paste ?bool
 double_click_in_multibuffer ?DoubleClickInMultibuffer
 search_wrap ?bool
 search ?SearchSettingsContent
 auto_signature_help ?bool
 language_detection ?bool
 show_signature_help_after_edits ?bool
 go_to_definition_fallback ?GoToDefinitionFallback
 go_to_definition_scroll_strategy ?GoToDefinitionScrollStrategy
 lsp_results_location ?OpenResultsIn
 jupyter ?JupyterContent
 snippet_sort_order ?SnippetSortOrder
 diagnostics_max_severity ?RawDiagnosticSeverity
 inline_code_actions ?bool
 drag_and_drop_selection ?DragAndDropSelectionContent
 code_lens ?CodeLens
 lsp_document_colors ?DocumentColorsRenderMode
 lsp_document_links ?bool
 minimum_contrast_for_highlights ?MinimumContrast
 completion_menu_scrollbar ?RawShowScrollbar
 completion_detail_alignment ?CompletionDetailAlignment
 completion_menu_item_kind ?CompletionMenuItemKind
 diff_view_style ?DiffViewStyle
 minimum_split_diff_width ?f32
}

pub struct CursorAnimationSettingsContent implements Owned, IClone {
pub:
 enabled ?bool
}

pub struct CommitViewSettingsContent implements Owned, IClone {
pub:
 expand_description ?bool
 expand_files ?bool
}

pub struct FileDiffSettingsContent implements Owned, IClone {
pub:
 show_full_file ?bool
}

pub struct JupyterContent implements Owned, IClone {
pub:
 enabled ?bool
}

pub struct StickyScrollContent implements Owned, IClone {
pub:
 enabled ?bool
}

pub struct ToolbarContent implements Owned, IClone {
pub:
 breadcrumbs ?bool
 quick_actions ?bool
 selections_menu ?bool
 agent_review ?bool
 code_actions ?bool
}

pub struct ScrollbarContent implements Owned, IClone {
pub:
 show ?RawShowScrollbar
 git_diff ?bool
 selected_text ?bool
 selected_symbol ?bool
 search_results ?bool
 diagnostics ?ScrollbarDiagnostics
 cursors ?bool
 axes ?ScrollbarAxesContent
}

pub struct MinimapContent implements Owned, IClone {
pub:
 show ?ShowMinimap
 display_in ?DisplayIn
 thumb ?MinimapThumb
 thumb_border ?MinimapThumbBorder
 current_line_highlight ?CurrentLineHighlight
 max_width_columns ?NonZeroU32
}

pub struct GutterContent implements Owned, IClone {
pub:
 min_line_number_digits ?uint
 line_numbers ?bool
 runnables ?bool
 breakpoints ?bool
 bookmarks ?bool
 folds ?bool
 git_gutter_width ?GitGutterWidth
}

pub struct ScrollbarAxesContent implements Owned, IClone {
pub:
 horizontal ?bool
 vertical ?bool
}

pub struct DragAndDropSelectionContent implements Owned, IClone {
pub:
 enabled ?bool
 delay ?DelayMs
}

pub struct SearchSettingsContent implements Owned, IClone {
pub:
 button ?bool
 whole_word ?bool
 case_sensitive ?bool
 include_ignored ?bool
 regex ?bool
 center_on_match ?bool
 search_on_type ?bool
}
pub struct GitContent implements Owned, IClone {
pub:
 enabled ?GitEnabledSettings
 commit_view ?CommitViewSettingsContent
 file_diff ?FileDiffSettingsContent
}
pub struct SettingsContent implements Owned, IClone {
pub:
 editor EditorContent
 git ?GitContent
}
pub struct App implements Drop {
 settings arc.Arc[EditorSettings] @[required]
}
pub fn new_app(settings EditorSettings) App { return App{settings: arc.new(settings)} }
pub fn (mut app App) drop() { app.settings.drop() }
pub fn (app &'a App) settings['a]() &'a EditorSettings { return app.settings.get() }
pub fn cursor_shape_from_raw(value RawCursorShape) CursorShape {
 return match value { .bar { .bar } .block { .block } .underline { .underline } .hollow { .hollow } }
}
pub fn severity_from_raw(value RawDiagnosticSeverity) DiagnosticSeverity {
 return match value { .off { .off } .error { .error } .warning { .warning } .info { .info } .hint, .all { .hint } }
}
