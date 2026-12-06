// SPDX-License-Identifier: GPL-3.0-or-later
module editorsettingscore

import sync.arc

// This is resolved host input, not a new set of application defaults.
fn configured_content(git_diff bool, git_enabled ?GitEnabledSettings, cursor ?RawCursorShape,
 severity ?RawDiagnosticSeverity, highlight ?CurrentLineHighlight) SettingsContent {
 return SettingsContent{
  editor: EditorContent{
   cursor_blink: false
   cursor_shape: cursor
   cursor_animation: CursorAnimationSettingsContent{enabled: true}
   current_line_highlight: .gutter
   selection_highlight: true
   rounded_selection: false
   lsp_highlight_debounce: DelayMs(41)
   hover_popover_enabled: true
   hover_popover_delay: DelayMs(211)
   hover_popover_sticky: false
   hover_popover_hiding_delay: DelayMs(719)
   toolbar: ToolbarContent{breadcrumbs: true, quick_actions: false, selections_menu: true, agent_review: false, code_actions: true}
   scrollbar: ScrollbarContent{
    show: .system
    git_diff: git_diff
    selected_text: false
    selected_symbol: true
    search_results: false
    diagnostics: .warning
    cursors: true
    axes: ScrollbarAxesContent{horizontal: false, vertical: true}
   }
   minimap: MinimapContent{
    show: .never
    display_in: .active_editor
    thumb: .always
    thumb_border: .right_open
    current_line_highlight: highlight
    max_width_columns: non_zero_u32(137) or { panic(err) }
   }
   gutter: GutterContent{
    min_line_number_digits: uint(7)
    line_numbers: false
    runnables: true
    breakpoints: false
    bookmarks: true
    folds: false
    git_gutter_width: GitGutterWidth{kind: .custom, custom_pixels: 2.5}
   }
   scroll_beyond_last_line: .vertical_scroll_margin
   vertical_scroll_margin: f32(3.75)
   autoscroll_on_clicks: false
   horizontal_scroll_margin: f32(1.5)
   scroll_sensitivity: f32(0.25)
   mouse_wheel_zoom: true
   fast_scroll_sensitivity: f32(8.5)
   sticky_scroll: StickyScrollContent{enabled: true}
   relative_line_numbers: .wrapped
   seed_search_query_from_cursor: .selection
   use_smartcase_search: false
   multi_cursor_modifier: .cmd_or_ctrl
   redact_private_values: true
   expand_excerpt_lines: u32(37)
   excerpt_context_lines: u32(5)
   middle_click_paste: false
   double_click_in_multibuffer: .open
   search_wrap: true
   search: SearchSettingsContent{
    button: false, whole_word: true, case_sensitive: false, include_ignored: true,
    regex: false, center_on_match: true, search_on_type: false
   }
   auto_signature_help: false
   language_detection: true
   show_signature_help_after_edits: false
   go_to_definition_fallback: .find_all_references
   go_to_definition_scroll_strategy: .preserve
   lsp_results_location: .picker
   jupyter: JupyterContent{enabled: true}
   snippet_sort_order: .bottom
   diagnostics_max_severity: severity
   inline_code_actions: true
   drag_and_drop_selection: DragAndDropSelectionContent{enabled: false, delay: DelayMs(0)}
   code_lens: .menu
   lsp_document_colors: .border
   lsp_document_links: false
   minimum_contrast_for_highlights: MinimumContrast{value: 2.25}
   completion_menu_scrollbar: .never
   completion_detail_alignment: .left
   completion_menu_item_kind: .symbol
   diff_view_style: .split
   minimum_split_diff_width: f32(632.5)
  }
  git: GitContent{
   enabled: git_enabled
   commit_view: CommitViewSettingsContent{expand_description: false, expand_files: true}
   file_diff: FileDiffSettingsContent{show_full_file: false}
  }
 }
}

fn test_resolved_settings_preserve_values_and_nested_types() {
 content := configured_content(true, GitEnabledSettings{}, .hollow, .all, .line)
 settings := from_settings(&content)
 assert !settings.cursor_blink && (settings.cursor_shape or { panic('missing cursor') }) == .hollow
 assert settings.cursor_animation.enabled
 assert settings.current_line_highlight == .gutter && settings.selection_highlight && !settings.rounded_selection
 assert settings.lsp_highlight_debounce == DelayMs(41)
 assert settings.hover_popover_enabled && settings.hover_popover_delay == DelayMs(211)
 assert !settings.hover_popover_sticky && settings.hover_popover_hiding_delay == DelayMs(719)
 assert settings.toolbar.breadcrumbs && !settings.toolbar.quick_actions
 assert settings.toolbar.selections_menu && !settings.toolbar.agent_review && settings.toolbar.code_actions
 assert settings.scrollbar.show == .system && settings.scrollbar.git_diff
 assert !settings.scrollbar.selected_text && settings.scrollbar.selected_symbol
 assert !settings.scrollbar.search_results && settings.scrollbar.diagnostics == .warning && settings.scrollbar.cursors
 assert !settings.scrollbar.axes.horizontal && settings.scrollbar.axes.vertical
 assert settings.minimap.max_width_columns.get() == 137
 assert settings.minimap.thumb == .always && settings.minimap.thumb_border == .right_open
 assert (settings.minimap.current_line_highlight or { panic('missing highlight') }) == .line
 assert settings.gutter.min_line_number_digits == 7 && !settings.gutter.line_numbers && settings.gutter.runnables
 assert !settings.gutter.breakpoints && settings.gutter.bookmarks && !settings.gutter.folds
 assert settings.gutter.git_gutter_width.kind == .custom && settings.gutter.git_gutter_width.custom_pixels == 2.5
 assert settings.scroll_beyond_last_line == .vertical_scroll_margin && settings.vertical_scroll_margin == f64(f32(3.75))
 assert !settings.autoscroll_on_clicks && settings.horizontal_scroll_margin == 1.5
 assert settings.scroll_sensitivity == 0.25 && settings.mouse_wheel_zoom && settings.fast_scroll_sensitivity == 8.5
 assert settings.sticky_scroll.enabled && settings.relative_line_numbers == .wrapped
 assert settings.seed_search_query_from_cursor == .selection && !settings.use_smartcase_search
 assert settings.multi_cursor_modifier == .cmd_or_ctrl && settings.redact_private_values
 assert settings.expand_excerpt_lines == 37 && settings.excerpt_context_lines == 5 && !settings.middle_click_paste
 assert settings.double_click_in_multibuffer == .open && settings.search_wrap
 assert !settings.search.button && settings.search.whole_word && !settings.search.case_sensitive
 assert settings.search.include_ignored && !settings.search.regex && settings.search.center_on_match && !settings.search.search_on_type
 assert !settings.auto_signature_help && settings.language_detection && !settings.show_signature_help_after_edits
 assert settings.go_to_definition_fallback == .find_all_references && settings.go_to_definition_scroll_strategy == .preserve
 assert settings.lsp_results_location == .picker && settings.jupyter.enabled && settings.snippet_sort_order == .bottom
 assert (settings.diagnostics_max_severity or { panic('missing severity') }) == .hint && settings.inline_code_actions
 assert !settings.drag_and_drop_selection.enabled && settings.drag_and_drop_selection.delay == DelayMs(0)
 assert settings.code_lens == .menu && settings.lsp_document_colors == .border && !settings.lsp_document_links
 assert settings.minimum_contrast_for_highlights == 2.25 && settings.completion_menu_scrollbar == .never
 assert settings.completion_detail_alignment == .left && settings.completion_menu_item_kind == .symbol
 assert settings.diff_view_style == .split && settings.minimum_split_diff_width == 632.5
 assert !settings.commit_view.expand_description && settings.commit_view.expand_files && !settings.file_diff.show_full_file
 // The caller's owned input remains usable because from_settings only borrows it.
 assert !(content.editor.cursor_blink or { panic('missing cursor blink') })
}

fn test_git_diff_defaults_disable_flags_and_short_circuit() {
 cases := [GitEnabledSettings{}, GitEnabledSettings{disable_git: false, enable_status: false},
  GitEnabledSettings{disable_git: true, enable_diff: true}, GitEnabledSettings{enable_diff: false}]
 for i, flags in cases {
  content := configured_content(true, flags, none, none, none)
  settings := from_settings(&content)
  assert settings.scrollbar.git_diff == (i < 2)
 }
 // Missing git.enabled must not be inspected when the editor toggle is false.
 content := configured_content(false, none, none, none, none)
 settings := from_settings(&content)
 assert !settings.scrollbar.git_diff
 assert settings.cursor_shape == none && settings.diagnostics_max_severity == none
 assert settings.minimap.current_line_highlight == none
}

fn test_imported_enum_conversions_preserve_every_variant() {
 raw := [RawShowScrollbar.auto, .system, .always, .never]
 expected := [ShowScrollbar.auto, .system, .always, .never]
 for i, value in raw { assert ui_scrollbar_settings_from_raw(value) == expected[i] }
 cursors := [RawCursorShape.bar, .block, .underline, .hollow]
 shapes := [CursorShape.bar, .block, .underline, .hollow]
 for i, value in cursors { assert cursor_shape_from_raw(value) == shapes[i] }
 severities := [RawDiagnosticSeverity.off, .error, .warning, .info, .hint, .all]
 output := [DiagnosticSeverity.off, .error, .warning, .info, .hint, .hint]
 for i, value in severities { assert severity_from_raw(value) == output[i] }
}

fn test_minimap_copy_show_override_and_nonzero_invariant() {
 content := configured_content(false, none, none, none, .all)
 settings := from_settings(&content)
 original := settings.minimap
 override := original.with_show_override()
 assert !original.minimap_enabled() && original.on_active_editor()
 assert override.minimap_enabled() && override.on_active_editor()
 assert override.show == .always && original.show == .never
 assert override.thumb == original.thumb && override.thumb_border == original.thumb_border
 assert (override.current_line_highlight or { panic('missing highlight') }) == .all && override.max_width_columns.get() == 137
 if _ := non_zero_u32(0) { assert false } else { assert err.msg().contains('zero') }
 assert (non_zero_u32(0xffffffff) or { panic(err) }).get() == 0xffffffff
}

fn owned_app_weak() arc.Weak[EditorSettings] {
 content := configured_content(false, none, none, none, none)
 app := new_app(from_settings(&content))
 weak := app.settings.downgrade()
 assert jupyter_enabled(&app)
 assert EditorSettingsScrollbarProxy{}.visibility(&app) == .system
 assert app.settings().completion_menu_scrollbar == .never
 return weak
}

fn test_global_settings_borrows_and_last_owner_cleanup() {
 weak := owned_app_weak()
 assert weak.upgrade() == none
}

fn test_explicit_clone_and_rust_derived_defaults() {
 content := configured_content(false, none, none, none, none)
 settings := from_settings(&content)
 copy := settings.clone()
 assert settings.toolbar.breadcrumbs == copy.toolbar.breadcrumbs
 assert settings.jupyter.enabled == copy.jupyter.enabled
 assert DragAndDropSelection{}.delay == DelayMs(0) && !DragAndDropSelection{}.enabled
 assert SearchSettings{} == SearchSettings{button: false, whole_word: false, case_sensitive: false,
  include_ignored: false, regex: false, center_on_match: false, search_on_type: false}
}
